--!strict
--[[
	Phase 16 — shared lightweight Part kits for AI traffic and playable cars.
	No MeshParts / invented asset IDs. Deterministic proportions by category.
]]

local VehicleVisualKit = {}

export type Category = "Car" | "Van" | "Truck" | "Bus" | "Emergency"

local SIZES: { [Category]: Vector3 } = {
	Car = Vector3.new(6.0, 3.6, 12.0),
	Van = Vector3.new(6.6, 4.8, 13.8),
	Truck = Vector3.new(7.2, 6.2, 18.0),
	Bus = Vector3.new(7.6, 6.8, 24.0),
	Emergency = Vector3.new(6.4, 4.2, 13.2),
}

function VehicleVisualKit.bodySize(category: string): Vector3
	return SIZES[category :: Category] or SIZES.Car
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	opts: { transparency: number?, collide: boolean?, shape: Enum.PartType? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = if opts and opts.collide then true else false
	p.CanQuery = false
	p.CastShadow = name == "Body" or name == "Chassis"
	p.Transparency = if opts and opts.transparency then opts.transparency else 0
	if opts and opts.shape then
		p.Shape = opts.shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

--- Builds cosmetic body/cabin/wheels/lights under model. Caller sets PrimaryPart and parents.
function VehicleVisualKit.assembleAnchored(model: Model, category: string, color: Color3): Part
	local size = VehicleVisualKit.bodySize(category)
	local body = part(model, "Body", size, color, Enum.Material.SmoothPlastic)
	body.CastShadow = true

	-- Cabin / glass
	local cabinH = if category == "Bus" or category == "Truck" then size.Y * 0.42 else size.Y * 0.55
	local cabin = part(
		model,
		"Cabin",
		Vector3.new(size.X * 0.88, cabinH, size.Z * (if category == "Bus" then 0.7 else 0.45)),
		Color3.fromRGB(50, 70, 95),
		Enum.Material.Glass,
		{ transparency = 0.4 }
	)
	cabin:SetAttribute("CabinOffsetZ", if category == "Bus" then -0.05 else -0.22)

	if category == "Truck" or category == "Bus" or category == "Van" then
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.92, size.Y * 0.45, size.Z * 0.22),
			color:Lerp(Color3.new(1, 1, 1), 0.15),
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.32)
	end

	if category == "Emergency" then
		local lightbar = part(
			model,
			"Lightbar",
			Vector3.new(size.X * 0.7, 0.22, 0.45),
			Color3.fromRGB(220, 40, 40),
			Enum.Material.Neon,
			{ transparency = 0.2 }
		)
		lightbar:SetAttribute("Lightbar", true)
	end

	-- Wheels
	for _, side in { -1, 1 } do
		local alongs = if category == "Bus" or category == "Truck" then { -0.32, 0, 0.32 } else { -0.3, 0.3 }
		for _, along in alongs do
			local wheel = part(
				model,
				"Wheel",
				Vector3.new(0.38, size.X * 0.16, size.X * 0.16),
				Color3.fromRGB(28, 28, 32),
				Enum.Material.SmoothPlastic,
				{ shape = Enum.PartType.Cylinder }
			)
			wheel:SetAttribute("WheelSide", side)
			wheel:SetAttribute("WheelAlong", along)
		end
	end

	local head = part(
		model,
		"Headlight",
		Vector3.new(size.X * 0.55, 0.16, 0.1),
		Color3.fromRGB(255, 245, 200),
		Enum.Material.Neon,
		{ transparency = 0.5 }
	)
	head:SetAttribute("Headlight", true)

	local tail = part(
		model,
		"Taillight",
		Vector3.new(size.X * 0.5, 0.14, 0.1),
		Color3.fromRGB(200, 40, 40),
		Enum.Material.Neon,
		{ transparency = 0.5 }
	)
	tail:SetAttribute("Taillight", true)

	-- Bumper accents
	part(model, "BumperF", Vector3.new(size.X * 0.95, 0.22, 0.18), Color3.fromRGB(40, 40, 45), Enum.Material.Metal):SetAttribute(
		"Bumper",
		1
	)
	part(model, "BumperR", Vector3.new(size.X * 0.95, 0.22, 0.18), Color3.fromRGB(40, 40, 45), Enum.Material.Metal):SetAttribute(
		"Bumper",
		-1
	)

	model.PrimaryPart = body
	return body
end

--- Refresh all painted surfaces when a pooled model is assigned a new vehicle.
function VehicleVisualKit.applyPaint(model: Model, vehicleId: string, color: Color3)
	local seed = 0
	for index = 1, #vehicleId do
		seed = (seed * 31 + string.byte(vehicleId, index)) % 97
	end
	local shade = (seed % 5 - 2) * 0.045
	local target = if shade >= 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	local paint = color:Lerp(target, math.abs(shade))
	local body = model.PrimaryPart
	if body then
		body.Color = paint
	end
	local cab = model:FindFirstChild("Cab")
	if cab and cab:IsA("BasePart") then
		cab.Color = paint:Lerp(Color3.new(1, 1, 1), 0.15)
	end
end

--- Toggles cosmetic wheel/bumper visibility for Low-tier LOD.
function VehicleVisualKit.setLowDetail(model: Model, lowDetail: boolean)
	if model:GetAttribute("LowDetail") == lowDetail then
		return
	end
	model:SetAttribute("LowDetail", lowDetail)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and (child.Name == "Wheel" or child:GetAttribute("Bumper") ~= nil) then
			child.Transparency = if lowDetail then 1 else 0
		end
	end
end

--- Positions child cosmetics relative to body CFrame (AI traffic).
function VehicleVisualKit.layoutAnchored(
	model: Model,
	cf: CFrame,
	waiting: boolean?,
	lowDetail: boolean?,
	night: boolean?,
	wheelAngle: number?
)
	local body = model.PrimaryPart
	if not body then
		return
	end
	local spin = if lowDetail then 0 else (os.clock() * 4) % (math.pi * 2)
	for _, child in model:GetChildren() do
		if not child:IsA("BasePart") or child == body then
			continue
		end
		if lowDetail and (child.Name == "Wheel" or child:GetAttribute("Bumper") ~= nil) then
			continue
		end
		if child.Name == "Cabin" then
			local oz = (child:GetAttribute("CabinOffsetZ") :: number?) or -0.2
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.28, body.Size.Z * oz)
		elseif child.Name == "Cab" then
			local oz = (child:GetAttribute("CabOffsetZ") :: number?) or -0.3
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.12, body.Size.Z * oz)
		elseif child.Name == "Wheel" then
			local side = child:GetAttribute("WheelSide") :: number
			local along = child:GetAttribute("WheelAlong") :: number
			child.CFrame = cf
				* CFrame.new(side * body.Size.X * 0.52, -body.Size.Y * 0.38, along * body.Size.Z)
				* (if wheelAngle ~= nil then CFrame.Angles(wheelAngle, 0, 0) else CFrame.Angles(spin, 0, math.rad(90)))
		elseif child:GetAttribute("Headlight") then
			child.CFrame = cf * CFrame.new(0, -body.Size.Y * 0.05, -body.Size.Z * 0.48)
			if night ~= nil then
				child.Material = if night then Enum.Material.Neon else Enum.Material.SmoothPlastic
				child.Transparency = if night then 0.12 else 0.45
			end
		elseif child:GetAttribute("Taillight") then
			child.CFrame = cf * CFrame.new(0, -body.Size.Y * 0.05, body.Size.Z * 0.48)
			child.Transparency = if waiting then 0.1 elseif night then 0.28 else 0.5
		elseif child:GetAttribute("Lightbar") then
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.55, 0)
		elseif child:GetAttribute("Bumper") then
			local dir = child:GetAttribute("Bumper") :: number
			child.CFrame = cf * CFrame.new(0, -body.Size.Y * 0.35, dir * body.Size.Z * 0.5)
		end
	end
end

return VehicleVisualKit
