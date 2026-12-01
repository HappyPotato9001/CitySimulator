--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GridService = require(script.Parent.GridService)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local FacadeStyle = require(ReplicatedStorage.Shared.FacadeStyle)

local Architecture = {}
local directions = { Vector3.zAxis, Vector3.xAxis, -Vector3.zAxis, -Vector3.xAxis }

local function roadDirection(x: number, z: number, footprint: number): Vector3
	for distance = 1, 4 do
		for _, direction in directions do
			for edge = 0, footprint - 1 do
				local tx = x
					+ (
						if direction.X == 0 then edge elseif direction.X > 0 then footprint - 1 + distance else -distance
					)
				local tz = z
					+ (
						if direction.Z == 0 then edge elseif direction.Z > 0 then footprint - 1 + distance else -distance
					)
				if GridUtil.inBounds(tx, tz) and GridService.hasRoad(tx, tz) then
					return direction
				end
			end
		end
	end
	return directions[1]
end

function Architecture.decorate(
	model: Model,
	body: BasePart,
	category: string,
	title: string,
	x: number,
	z: number,
	footprint: number,
	level: number,
	seed: number?,
	quality: number?,
	facing: Vector3?
)
	if not ReleaseConfig.ENABLE_BUILDING_REMAKE then
		return
	end
	local direction = facing or roadDirection(x, z, footprint)
	local front = CFrame.lookAlong(body.Position, direction)
	local width = if direction.X == 0 then body.Size.X else body.Size.Z
	local depth = if direction.X == 0 then body.Size.Z else body.Size.X
	local height = body.Size.Y
	local style = FacadeStyle.select(seed or (x * 73856093 + z * 19349663), category, level)
	local accent = body.Color:Lerp(Color3.fromRGB(220, 224, 220), 0.2 + style * 0.045)
	local dark = body.Color:Lerp(Color3.fromRGB(29, 40, 46), 0.65)
	local details = Instance.new("Folder")
	details.Name = "ArchitecturalDetails"
	details.Parent = model

	local function detail(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = front * offset
		part.Color = color
		part.Material = material
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = details
		return part
	end

	local facadeZ = -depth / 2 - 0.18
	detail(
		"Base course",
		Vector3.new(width, 0.16, 0.18),
		CFrame.new(0, -height / 2 + 0.12, facadeZ),
		dark,
		Enum.Material.Concrete
	)
	if category ~= "Park" then
		local entrance = model:FindFirstChild("Entrance")
		local entryHeight = if entrance and entrance:IsA("BasePart")
			then entrance.Size.Y
			else math.min(2.4, height * 0.5)
		detail(
			"Canopy",
			Vector3.new(width * 0.32, 0.16, 0.72),
			CFrame.new(0, -height / 2 + entryHeight + 0.45, facadeZ - 0.24),
			accent,
			Enum.Material.Metal
		)
		if category == "Industrial" then
			for bay = -1, 1 do
				detail(
					"Sawtooth",
					Vector3.new(width * 0.27, 0.24, depth * 0.75),
					CFrame.new(bay * width / 3, height / 2 + 0.85, 0) * CFrame.Angles(0, 0, math.rad(12)),
					dark,
					Enum.Material.Metal
				)
			end
		elseif category ~= "Residential" or level >= 3 then
			detail(
				"Cornice",
				Vector3.new(width, 0.2, 0.22),
				CFrame.new(0, height / 2 - 0.16, facadeZ),
				accent,
				Enum.Material.Metal
			)
		end
		if (quality or 2) > 1 then
			for _, side in { -1, 1 } do
				local bay = detail(
					"Glazed bay",
					Vector3.new(width * 0.16, math.min(height * 0.24, 1.5), 0.11),
					CFrame.new(side * width * 0.34, height * 0.12, facadeZ - 0.07),
					accent,
					Enum.Material.Glass
				)
				bay:SetAttribute("WindowGlow", true)
				bay:AddTag("CityWindowGlow")
			end
		end
		if category ~= "Residential" then
			local plaque = detail(
				"Street sign",
				Vector3.new(width * 0.42, 0.4, 0.08),
				CFrame.new(0, height / 2 - 0.48, facadeZ - 0.14),
				dark,
				Enum.Material.Metal
			)
			local surface = Instance.new("SurfaceGui")
			surface.Face = Enum.NormalId.Front
			surface.Parent = plaque
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextColor3 = Color3.fromRGB(239, 240, 232)
			label.TextScaled = true
			label.Text = title
			label.Parent = surface
		end
	end
	if RunService:IsStudio() then
		model:SetAttribute("RemakeDetailParts", #details:GetChildren())
	end
end

return Architecture
