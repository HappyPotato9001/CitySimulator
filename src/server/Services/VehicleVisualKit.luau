--!strict
--[[
	Shared detailed Part kits for AI traffic, municipal emergency fleet
	(FireTruck, Police, Ambulance), and playable vehicles.
	Zero invented MeshPart/asset IDs; preserves exact lane & pavement wheel math.
]]

local VehicleVisualKit = {}

export type Category = "Compact" | "Car" | "Van" | "Truck" | "Bus" | "Emergency" | "FireTruck" | "Police" | "Ambulance"

local SIZES: { [Category]: Vector3 } = {
	Compact = Vector3.new(3.1, 1.95, 6.8),
	Car = Vector3.new(3.3, 2.0, 8.2),
	Van = Vector3.new(3.45, 2.65, 9.2),
	Truck = Vector3.new(3.55, 3.15, 11.4),
	Bus = Vector3.new(3.6, 3.45, 12.8),
	Emergency = Vector3.new(3.35, 2.1, 8.6),
	FireTruck = Vector3.new(3.55, 2.55, 12.2),
	Police = Vector3.new(3.35, 2.1, 8.6),
	Ambulance = Vector3.new(3.45, 2.85, 9.8),
}

local FIXED_LIVERY: { [string]: boolean } = {
	FireTruck = true,
	Police = true,
	Ambulance = true,
}

local CHROME = Color3.fromRGB(218, 224, 232)
local DARK_TRIM = Color3.fromRGB(36, 40, 46)
local ALUMINUM = Color3.fromRGB(186, 194, 202)
local FIRE_RED = Color3.fromRGB(204, 28, 28)
local FIRE_GOLD = Color3.fromRGB(246, 206, 48)
local POLICE_BLACK = Color3.fromRGB(26, 30, 38)
local PURE_WHITE = Color3.fromRGB(242, 244, 246)
local SIREN_RED_ON = Color3.fromRGB(255, 52, 52)
local SIREN_BLUE_ON = Color3.fromRGB(54, 146, 255)
local SIREN_WHITE_ON = Color3.fromRGB(255, 252, 240)
local SIREN_OFF = Color3.fromRGB(92, 42, 42)
local BRAKE_ON = Color3.fromRGB(255, 42, 42)
local BRAKE_IDLE = Color3.fromRGB(165, 32, 32)

function VehicleVisualKit.bodySize(category: string): Vector3
	return SIZES[category :: Category] or SIZES.Car
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	opts: { transparency: number?, collide: boolean?, shape: Enum.PartType?, castShadow: boolean? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = if opts and opts.collide then true else false
	p.CanQuery = false
	p.CastShadow = if opts and opts.castShadow ~= nil then opts.castShadow else (name == "Body" or name == "Chassis")
	p.Transparency = if opts and opts.transparency then opts.transparency else 0
	if opts and opts.shape then
		p.Shape = opts.shape
	end
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function addRel(
	model: Model,
	name: string,
	size: Vector3,
	relOffset: Vector3,
	color: Color3,
	mat: Enum.Material,
	opts: { transparency: number?, detailTier: boolean?, rotDeg: Vector3?, baseTransp: number? }?
): Part
	local p = part(model, name, size, color, mat, {
		transparency = opts and opts.transparency,
		castShadow = false,
	})
	p:SetAttribute("RelOffset", relOffset)
	if opts and opts.rotDeg then
		p:SetAttribute("RelRotDeg", opts.rotDeg)
	end
	if opts and opts.detailTier then
		p:SetAttribute("DetailTier", true)
	end
	if opts and opts.baseTransp then
		p:SetAttribute("BaseTransparency", opts.baseTransp)
	end
	return p
end

local function addRelWedge(
	model: Model,
	name: string,
	size: Vector3,
	relOffset: Vector3,
	color: Color3,
	mat: Enum.Material,
	opts: { transparency: number?, detailTier: boolean?, rotDeg: Vector3?, baseTransp: number? }?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CastShadow = false
	p.Transparency = if opts and opts.transparency then opts.transparency else 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	p:SetAttribute("RelOffset", relOffset)
	if opts and opts.rotDeg then
		p:SetAttribute("RelRotDeg", opts.rotDeg)
	end
	if opts and opts.detailTier then
		p:SetAttribute("DetailTier", true)
	end
	if opts and opts.baseTransp then
		p:SetAttribute("BaseTransparency", opts.baseTransp)
	end
	return p
end

local function addEmergencyBeacon(model: Model, name: string, size: Vector3, relOffset: Vector3, activeColor: Color3)
	local p = addRel(model, name, size, relOffset, activeColor, Enum.Material.Neon, { transparency = 0.08 })
	p:SetAttribute("EmergencyFlash", name)
	p:SetAttribute("FlashOnColor", activeColor)
	return p
end

function VehicleVisualKit.groundClearance(size: Vector3): number
	return size.Y / 2 + size.X * 0.27 * 0.225
end

--- Builds detailed vehicle body/cabin/wheels/lights/cosmetics under model.
function VehicleVisualKit.assembleAnchored(model: Model, category: string, color: Color3): Part
	local size = VehicleVisualKit.bodySize(category)
	local bodyColor = if category == "FireTruck"
		then FIRE_RED
		elseif category == "Police" then POLICE_BLACK
		elseif category == "Ambulance" then PURE_WHITE
		elseif category == "Truck" then Color3.fromRGB(234, 236, 238)
		else color

	local body = part(model, "Body", size, bodyColor, Enum.Material.SmoothPlastic)
	body.CastShadow = true
	model:SetAttribute("Category", category)

	-- Shared cabin & roof proportions tuned per archetype
	local isCommercial = category == "Truck" or category == "Bus" or category == "FireTruck" or category == "Ambulance"
	local cabinH = if category == "Bus"
		then size.Y * 0.40
		elseif category == "Truck" or category == "FireTruck" then size.Y * 0.36
		elseif category == "Ambulance" then size.Y * 0.34
		else size.Y * 0.56
	local cabinLen = if category == "Bus"
		then size.Z * 0.86
		elseif category == "Van" then size.Z * 0.66
		elseif category == "Truck" then size.Z * 0.24
		elseif category == "FireTruck" then size.Z * 0.30
		elseif category == "Ambulance" then size.Z * 0.26
		elseif category == "Compact" then size.Z * 0.56
		else size.Z * 0.48
	local cabinZ = if category == "Bus"
		then -0.02
		elseif category == "Truck" or category == "FireTruck" or category == "Ambulance" then -0.31
		elseif category == "Van" then -0.08
		else -0.10

	local cabin = part(
		model,
		"Cabin",
		Vector3.new(size.X * 0.88, cabinH, cabinLen),
		Color3.fromRGB(58, 86, 114),
		Enum.Material.Glass,
		{ transparency = 0.50 }
	)
	cabin:SetAttribute("CabinOffsetZ", cabinZ)

	local roofColor = if category == "FireTruck" or category == "Police"
		then PURE_WHITE
		elseif category == "Ambulance" then PURE_WHITE
		else bodyColor:Lerp(Color3.new(1, 1, 1), 0.12)
	local roof = part(
		model,
		"RoofCap",
		Vector3.new(size.X * 0.86, 0.18, cabinLen * 0.95),
		roofColor,
		Enum.Material.SmoothPlastic
	)
	roof:SetAttribute("RoofOffsetZ", cabinZ)
	roof:SetAttribute("CabinH", cabinH)

	-- Interior seats + driver silhouette visible through cabin glass
	local seatMat = Color3.fromRGB(48, 52, 60)
	local driverSeat = part(model, "SeatDriver", Vector3.new(1.12, 0.88, 1.05), seatMat, Enum.Material.SmoothPlastic)
	driverSeat:SetAttribute("InteriorDetail", true)
	driverSeat:SetAttribute("SeatX", -0.22)
	driverSeat:SetAttribute("SeatZ", if isCommercial then -0.34 else -0.22)
	if category ~= "Truck" then
		local passSeat = part(model, "SeatPass", Vector3.new(1.12, 0.88, 1.05), seatMat, Enum.Material.SmoothPlastic)
		passSeat:SetAttribute("InteriorDetail", true)
		passSeat:SetAttribute("SeatX", 0.22)
		passSeat:SetAttribute("SeatZ", if isCommercial then -0.34 else -0.22)
	end
	if category == "Bus" then
		for i = 1, 3 do
			local zOff = -0.12 + (i - 1) * 0.24
			for _, side in { -0.24, 0.24 } do
				local bSeat =
					part(model, "BusSeat", Vector3.new(0.95, 0.85, 0.95), seatMat, Enum.Material.SmoothPlastic)
				bSeat:SetAttribute("InteriorDetail", true)
				bSeat:SetAttribute("SeatX", side)
				bSeat:SetAttribute("SeatZ", zOff)
			end
		end
	end

	local driverHead = part(
		model,
		"DriverHead",
		Vector3.new(0.84, 0.85, 0.84),
		Color3.fromRGB(187, 132, 99),
		Enum.Material.SmoothPlastic,
		{ shape = Enum.PartType.Ball }
	)
	driverHead:SetAttribute("Driver", true)
	local uniformCol = if category == "Police"
		then Color3.fromRGB(30, 44, 72)
		elseif category == "FireTruck" then Color3.fromRGB(40, 44, 52)
		else Color3.fromRGB(50, 75, 102)
	local driverBody = part(model, "DriverBody", Vector3.new(0.95, 0.72, 0.60), uniformCol, Enum.Material.SmoothPlastic)
	driverBody:SetAttribute("Driver", true)

	-- Category-specific rich architectural details
	if category == "FireTruck" then
		-- Crew cab lower fascia & white roof stripe
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.94, size.Y * 0.36, size.Z * 0.28),
			FIRE_RED,
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.33)
		for _, side in { -1, 1 } do
			-- Gold reflective safety band along the entire truck
			addRel(
				model,
				if side < 0 then "FireStripeL" else "FireStripeR",
				Vector3.new(0.08, 0.28, size.Z * 0.94),
				Vector3.new(side * (size.X * 0.505), -0.05, 0),
				FIRE_GOLD,
				Enum.Material.SmoothPlastic
			)
			-- Brushed aluminum roll-up side equipment lockers + midship pump panel
			addRel(
				model,
				if side < 0 then "PumpPanelL" else "PumpPanelR",
				Vector3.new(0.10, size.Y * 0.56, size.Z * 0.14),
				Vector3.new(side * (size.X * 0.495), 0.12, -0.08 * size.Z),
				ALUMINUM,
				Enum.Material.Metal,
				{ detailTier = true }
			)
			for _, lz in { 0.12, 0.31 } do
				addRel(
					model,
					if side < 0 then "LockerDoorL" else "LockerDoorR",
					Vector3.new(0.10, size.Y * 0.58, size.Z * 0.16),
					Vector3.new(side * (size.X * 0.495), 0.15, lz * size.Z),
					CHROME,
					Enum.Material.Metal,
					{ detailTier = true }
				)
			end
			-- Aerial extension ladder twin aluminum side rails resting on rooftop turntable
			addRel(
				model,
				if side < 0 then "LadderRailL" else "LadderRailR",
				Vector3.new(0.16, 0.28, size.Z * 0.78),
				Vector3.new(side * 0.58, size.Y * 0.64, size.Z * 0.02),
				CHROME,
				Enum.Material.Metal
			)
		end
		-- Aerial turntable + hose deck bed + chrome ladder rungs
		addRel(
			model,
			"LadderTurntable",
			Vector3.new(1.7, 0.32, 2.0),
			Vector3.new(0, size.Y * 0.54, size.Z * 0.34),
			DARK_TRIM,
			Enum.Material.Metal
		)
		addRel(
			model,
			"HoseDeck",
			Vector3.new(size.X * 0.72, 0.24, size.Z * 0.56),
			Vector3.new(0, size.Y * 0.51, size.Z * 0.18),
			Color3.fromRGB(196, 174, 118),
			Enum.Material.Fabric
		)
		for idx = -3, 3 do
			addRel(
				model,
				"LadderRung",
				Vector3.new(1.16, 0.12, 0.14),
				Vector3.new(0, size.Y * 0.64, size.Z * 0.02 + idx * 1.3),
				CHROME,
				Enum.Material.Metal,
				{ detailTier = true }
			)
		end
		-- Alternating red / white cab lightbar + front grille strobes + rear deck beacons
		addEmergencyBeacon(
			model,
			"FlashA",
			Vector3.new(size.X * 0.36, 0.26, 0.52),
			Vector3.new(-size.X * 0.21, size.Y * 0.48 + cabinH + 0.14, -size.Z * 0.32),
			SIREN_RED_ON
		)
		addEmergencyBeacon(
			model,
			"FlashB",
			Vector3.new(size.X * 0.36, 0.26, 0.52),
			Vector3.new(size.X * 0.21, size.Y * 0.48 + cabinH + 0.14, -size.Z * 0.32),
			SIREN_WHITE_ON
		)
		addEmergencyBeacon(
			model,
			"StrobeA",
			Vector3.new(0.28, 0.18, 0.14),
			Vector3.new(-size.X * 0.22, -size.Y * 0.06, -size.Z * 0.505),
			SIREN_RED_ON
		)
		addEmergencyBeacon(
			model,
			"StrobeB",
			Vector3.new(0.28, 0.18, 0.14),
			Vector3.new(size.X * 0.22, -size.Y * 0.06, -size.Z * 0.505),
			SIREN_WHITE_ON
		)
	elseif category == "Police" or category == "Emergency" then
		-- White patrol doors + front steel push bar + rear spoiler + red/blue lightbar
		for _, side in { -1, 1 } do
			addRel(
				model,
				if side < 0 then "PatrolDoorL" else "PatrolDoorR",
				Vector3.new(0.08, size.Y * 0.52, size.Z * 0.36),
				Vector3.new(side * (size.X * 0.502), 0.05, -0.02 * size.Z),
				PURE_WHITE,
				Enum.Material.SmoothPlastic
			)
		end
		addRel(
			model,
			"PushBar",
			Vector3.new(size.X * 0.58, size.Y * 0.34, 0.28),
			Vector3.new(0, -size.Y * 0.16, -size.Z * 0.52),
			DARK_TRIM,
			Enum.Material.Metal,
			{ detailTier = true }
		)
		addEmergencyBeacon(
			model,
			"FlashA",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(-size.X * 0.19, size.Y * 0.48 + cabinH + 0.16, -size.Z * 0.08),
			SIREN_RED_ON
		)
		addEmergencyBeacon(
			model,
			"FlashB",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(size.X * 0.19, size.Y * 0.48 + cabinH + 0.16, -size.Z * 0.08),
			SIREN_BLUE_ON
		)
	elseif category == "Ambulance" then
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.90, size.Y * 0.32, size.Z * 0.26),
			PURE_WHITE,
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.32)
		addRel(
			model,
			"MedBox",
			Vector3.new(size.X * 0.98, size.Y * 0.56, size.Z * 0.64),
			Vector3.new(0, size.Y * 0.30, size.Z * 0.16),
			PURE_WHITE,
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			addRel(
				model,
				if side < 0 then "MedStripeL" else "MedStripeR",
				Vector3.new(0.08, 0.34, size.Z * 0.92),
				Vector3.new(side * (size.X * 0.502), 0.02, 0.02 * size.Z),
				FIRE_RED,
				Enum.Material.SmoothPlastic
			)
			addRel(
				model,
				"CrossH",
				Vector3.new(0.08, 0.28, 1.05),
				Vector3.new(side * (size.X * 0.505), size.Y * 0.36, size.Z * 0.18),
				FIRE_RED,
				Enum.Material.SmoothPlastic
			)
			addRel(
				model,
				"CrossV",
				Vector3.new(0.08, 1.05, 0.28),
				Vector3.new(side * (size.X * 0.505), size.Y * 0.36, size.Z * 0.18),
				FIRE_RED,
				Enum.Material.SmoothPlastic
			)
		end
		addEmergencyBeacon(
			model,
			"FlashA",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(-size.X * 0.19, size.Y * 0.48 + cabinH + 0.16, -size.Z * 0.30),
			SIREN_RED_ON
		)
		addEmergencyBeacon(
			model,
			"FlashB",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(size.X * 0.19, size.Y * 0.48 + cabinH + 0.16, -size.Z * 0.30),
			SIREN_WHITE_ON
		)
	elseif category == "Truck" then
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.92, size.Y * 0.36, size.Z * 0.26),
			color:Lerp(Color3.new(1, 1, 1), 0.12),
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.34)
		addRel(
			model,
			"CargoBox",
			Vector3.new(size.X * 0.98, size.Y * 0.64, size.Z * 0.66),
			Vector3.new(0, size.Y * 0.24, size.Z * 0.16),
			Color3.fromRGB(238, 240, 244),
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			addRel(
				model,
				if side < 0 then "ExhaustL" else "ExhaustR",
				Vector3.new(0.18, size.Y * 0.62, 0.18),
				Vector3.new(side * (size.X * 0.46), size.Y * 0.34, -size.Z * 0.20),
				CHROME,
				Enum.Material.Metal,
				{ detailTier = true }
			)
		end
	elseif category == "Bus" then
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.94, size.Y * 0.34, size.Z * 0.24),
			color:Lerp(Color3.new(1, 1, 1), 0.14),
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.35)
		addRel(
			model,
			"BusDestSign",
			Vector3.new(size.X * 0.56, 0.32, 0.14),
			Vector3.new(0, size.Y * 0.48 + cabinH * 0.36, -size.Z * 0.44),
			Color3.fromRGB(255, 186, 52),
			Enum.Material.Neon
		)
		for _, rz in { -0.18, 0.22 } do
			addRel(
				model,
				"RoofAC",
				Vector3.new(size.X * 0.56, 0.28, 1.8),
				Vector3.new(0, size.Y * 0.48 + cabinH + 0.18, size.Z * rz),
				PURE_WHITE,
				Enum.Material.SmoothPlastic
			)
		end
		addRelWedge(
			model,
			"CabBrow",
			Vector3.new(size.X * 0.88, cabinH * 0.68, 0.55),
			Vector3.new(0, size.Y * 0.48, -size.Z * 0.47),
			Color3.fromRGB(58, 86, 114),
			Enum.Material.Glass,
			{ transparency = 0.46, baseTransp = 0.46, detailTier = true }
		)
	elseif category == "Van" then
		local cab = part(
			model,
			"Cab",
			Vector3.new(size.X * 0.90, size.Y * 0.32, size.Z * 0.22),
			color:Lerp(Color3.new(1, 1, 1), 0.12),
			Enum.Material.SmoothPlastic
		)
		cab:SetAttribute("CabOffsetZ", -0.34)
		addRelWedge(
			model,
			"WindshieldSlope",
			Vector3.new(size.X * 0.86, cabinH * 0.90, 0.85),
			Vector3.new(0, size.Y * 0.48, size.Z * cabinZ - cabinLen * 0.5 - 0.38),
			Color3.fromRGB(58, 86, 114),
			Enum.Material.Glass,
			{ transparency = 0.46, baseTransp = 0.46, detailTier = true }
		)
		for _, side in { -1, 1 } do
			addRel(
				model,
				if side < 0 then "RoofRackL" else "RoofRackR",
				Vector3.new(0.14, 0.16, size.Z * 0.56),
				Vector3.new(side * (size.X * 0.36), size.Y * 0.48 + cabinH + 0.14, -size.Z * 0.06),
				ALUMINUM,
				Enum.Material.Metal,
				{ detailTier = true }
			)
		end
	else
		-- Sedan / Compact sculpted hood & wing/trunk trim
		addRel(
			model,
			"HoodTrim",
			Vector3.new(size.X * 0.88, 0.14, size.Z * 0.24),
			Vector3.new(0, size.Y * 0.48, -size.Z * 0.36),
			color:Lerp(Color3.new(1, 1, 1), 0.08),
			Enum.Material.SmoothPlastic
		)
		addRel(
			model,
			"RoofSunroof",
			Vector3.new(size.X * 0.54, 0.07, cabinLen * 0.38),
			Vector3.new(0, size.Y * 0.48 + cabinH * 0.5 + 0.16, size.Z * cabinZ - 0.1),
			Color3.fromRGB(28, 40, 54),
			Enum.Material.Glass,
			{ transparency = 0.24, baseTransp = 0.24, detailTier = true }
		)
		if category == "Compact" then
			addRel(
				model,
				"RearSpoiler",
				Vector3.new(size.X * 0.80, 0.12, 0.42),
				Vector3.new(0, size.Y * 0.48 + cabinH + 0.12, size.Z * 0.20),
				DARK_TRIM,
				Enum.Material.SmoothPlastic,
				{ detailTier = true }
			)
		end
	end
	if category == "Car" or category == "Compact" or category == "Police" or category == "Emergency" then
		addRelWedge(
			model,
			"WindshieldSlope",
			Vector3.new(size.X * 0.85, cabinH * 0.92, 0.95),
			Vector3.new(0, size.Y * 0.48, size.Z * cabinZ - cabinLen * 0.5 - 0.44),
			Color3.fromRGB(54, 82, 110),
			Enum.Material.Glass,
			{ transparency = 0.46, baseTransp = 0.46, detailTier = true }
		)
		addRelWedge(
			model,
			"RearGlassSlope",
			Vector3.new(size.X * 0.84, cabinH * 0.88, 1.05),
			Vector3.new(0, size.Y * 0.48, size.Z * cabinZ + cabinLen * 0.5 + 0.48),
			Color3.fromRGB(54, 82, 110),
			Enum.Material.Glass,
			{ transparency = 0.46, baseTransp = 0.46, rotDeg = Vector3.new(0, 180, 0), detailTier = true }
		)
		addRel(
			model,
			"RearDiffuser",
			Vector3.new(size.X * 0.68, 0.20, 0.22),
			Vector3.new(0, -size.Y * 0.40, size.Z * 0.50),
			DARK_TRIM,
			Enum.Material.SmoothPlastic,
			{ detailTier = true }
		)
		addRel(
			model,
			"ExhaustTip",
			Vector3.new(0.20, 0.20, 0.42),
			Vector3.new(-size.X * 0.32, -size.Y * 0.42, size.Z * 0.49),
			CHROME,
			Enum.Material.Metal,
			{ detailTier = true }
		)
	end
	if category == "Truck" or category == "FireTruck" or category == "Ambulance" then
		addRelWedge(
			model,
			"CabBrow",
			Vector3.new(size.X * 0.86, cabinH * 0.72, 0.55),
			Vector3.new(0, size.Y * 0.48, size.Z * cabinZ - cabinLen * 0.5 - 0.26),
			Color3.fromRGB(54, 82, 110),
			Enum.Material.Glass,
			{ transparency = 0.46, baseTransp = 0.46, detailTier = true }
		)
	end
	addRel(
		model,
		"RearPlate",
		Vector3.new(0.76, 0.28, 0.06),
		Vector3.new(0, -size.Y * 0.14, size.Z * 0.504),
		PURE_WHITE,
		Enum.Material.SmoothPlastic,
		{ detailTier = true }
	)

	-- Wheels + matching spoked alloy wheel rims + wheel arch fenders
	local wheelAlongList = if category == "Bus"
			or category == "Truck"
			or category == "FireTruck"
		then { -0.33, 0.16, 0.35 }
		else { -0.31, 0.31 }
	local wheelDia = size.X * 0.27
	for _, side in { -1, 1 } do
		for idx, along in wheelAlongList do
			addRel(
				model,
				"WheelArch",
				Vector3.new(0.36, 0.18, wheelDia + 0.26),
				Vector3.new(side * (size.X * 0.49), -size.Y * 0.24, along * size.Z),
				DARK_TRIM,
				Enum.Material.SmoothPlastic,
				{ detailTier = true }
			)
			local wheel = part(
				model,
				"Wheel",
				Vector3.new(0.36, wheelDia, wheelDia),
				Color3.fromRGB(24, 26, 30),
				Enum.Material.Slate,
				{ shape = Enum.PartType.Cylinder }
			)
			wheel:SetAttribute("WheelSide", side)
			wheel:SetAttribute("WheelAlong", along)
			if idx == 1 then
				wheel:SetAttribute("WheelFront", true)
			end

			local rim = part(
				model,
				"WheelRim",
				Vector3.new(0.38, size.X * 0.155, size.X * 0.155),
				CHROME,
				Enum.Material.Metal,
				{ shape = Enum.PartType.Cylinder }
			)
			-- Only create the outward-facing SurfaceGui; inward face is occluded inside the chassis.
			local outwardFace = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right
			local rg = Instance.new("SurfaceGui")
			rg.Name = "RimSpokes"
			rg.Face = outwardFace
			rg.CanvasSize = Vector2.new(64, 64)
			rg.Parent = rim
			local sp1 = Instance.new("Frame")
			sp1.Size = UDim2.fromScale(0.16, 0.78)
			sp1.Position = UDim2.fromScale(0.42, 0.11)
			sp1.BackgroundColor3 = DARK_TRIM
			sp1.BorderSizePixel = 0
			sp1.Parent = rg
			local sp2 = Instance.new("Frame")
			sp2.Size = UDim2.fromScale(0.78, 0.16)
			sp2.Position = UDim2.fromScale(0.11, 0.42)
			sp2.BackgroundColor3 = DARK_TRIM
			sp2.BorderSizePixel = 0
			sp2.Parent = rg
			rim:SetAttribute("WheelSide", side)
			rim:SetAttribute("WheelAlong", along)
			if idx == 1 then
				rim:SetAttribute("WheelFront", true)
			end
		end
	end

	-- Mirrors, grille, plates, split headlights & brake/taillights
	for _, side in { -1, 1 } do
		addRel(
			model,
			"Mirror",
			Vector3.new(0.34, 0.18, 0.24),
			Vector3.new(side * (size.X * 0.54), size.Y * 0.28, -size.Z * 0.26),
			DARK_TRIM,
			Enum.Material.SmoothPlastic,
			{ detailTier = true }
		)

		local head = part(
			model,
			"Headlight",
			Vector3.new(size.X * 0.22, 0.20, 0.10),
			Color3.fromRGB(255, 245, 200),
			Enum.Material.Neon,
			{ transparency = 0.42 }
		)
		head:SetAttribute("Headlight", side)

		local tail = part(
			model,
			"Taillight",
			Vector3.new(size.X * 0.22, 0.18, 0.10),
			BRAKE_IDLE,
			Enum.Material.Neon,
			{ transparency = 0.45 }
		)
		tail:SetAttribute("Taillight", side)
	end

	local grilleCol = if category == "FireTruck" or category == "Ambulance" then CHROME else Color3.fromRGB(32, 34, 38)
	part(model, "Grille", Vector3.new(size.X * 0.48, 0.28, 0.12), grilleCol, Enum.Material.Metal):SetAttribute(
		"Grille",
		true
	)

	local bumpCol = if category == "FireTruck" then CHROME else Color3.fromRGB(40, 42, 46)
	part(
		model,
		"BumperF",
		Vector3.new(size.X * 0.98, 0.24, if category == "FireTruck" then 0.32 else 0.18),
		bumpCol,
		Enum.Material.Metal
	):SetAttribute("Bumper", 1)
	part(model, "BumperR", Vector3.new(size.X * 0.98, 0.24, 0.20), bumpCol, Enum.Material.Metal):SetAttribute(
		"Bumper",
		-1
	)

	-- Amber turn signals (rear corners), 3rd high-mount brake lamp (CHMSL), license plates, and exhaust pipe
	local turnDim = Color3.fromRGB(110, 74, 22)
	for _, side in { -1, 1 } do
		local sig = addRel(
			model,
			if side < 0 then "TurnSignalL" else "TurnSignalR",
			Vector3.new(size.X * 0.14, 0.15, 0.10),
			Vector3.new(side * size.X * 0.43, -size.Y * 0.05, size.Z * 0.495),
			turnDim,
			Enum.Material.SmoothPlastic,
			{ detailTier = true, transparency = 0.45 }
		)
		sig:SetAttribute("TurnSignal", side)
	end
	local chmsl = addRel(
		model,
		"CHMSL",
		Vector3.new(size.X * 0.30, 0.09, 0.10),
		Vector3.new(0, size.Y * 0.44, size.Z * 0.495),
		BRAKE_IDLE,
		Enum.Material.SmoothPlastic,
		{ detailTier = true, transparency = 0.55 }
	)
	chmsl:SetAttribute("BrakeLamp", true)

	local plateCol = Color3.fromRGB(238, 240, 244)
	addRel(
		model,
		"LicensePlateF",
		Vector3.new(size.X * 0.26, 0.18, 0.06),
		Vector3.new(0, -size.Y * 0.32, -size.Z * 0.505),
		plateCol,
		Enum.Material.SmoothPlastic,
		{ detailTier = true }
	)
	addRel(
		model,
		"LicensePlateR",
		Vector3.new(size.X * 0.26, 0.18, 0.06),
		Vector3.new(0, -size.Y * 0.32, size.Z * 0.505),
		plateCol,
		Enum.Material.SmoothPlastic,
		{ detailTier = true }
	)
	addRel(
		model,
		"ExhaustPipe",
		Vector3.new(0.45, 0.16, 0.16),
		Vector3.new(size.X * 0.28, -size.Y * 0.44, size.Z * 0.49),
		CHROME,
		Enum.Material.Metal,
		{ detailTier = true, rotDeg = Vector3.new(0, 90, 0) }
	)

	model.PrimaryPart = body
	return body
end

--- Refresh all painted surfaces when a pooled model is assigned a new vehicle.
function VehicleVisualKit.applyPaint(model: Model, vehicleId: string, color: Color3)
	local bodyStyle = model:GetAttribute("BodyStyle")
	if typeof(bodyStyle) == "string" and FIXED_LIVERY[bodyStyle] then
		return
	end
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
	local roof = model:FindFirstChild("RoofCap")
	if roof and roof:IsA("BasePart") then
		roof.Color = paint:Lerp(Color3.new(1, 1, 1), 0.1)
	end
	local hood = model:FindFirstChild("HoodTrim")
	if hood and hood:IsA("BasePart") then
		hood.Color = paint:Lerp(Color3.new(1, 1, 1), 0.08)
	end
end

--- Toggles cosmetic wheel/bumper/interior/trim visibility for Low-tier LOD.
function VehicleVisualKit.setLowDetail(model: Model, lowDetail: boolean)
	if model:GetAttribute("LowDetail") == lowDetail then
		return
	end
	model:SetAttribute("LowDetail", lowDetail)
	for _, child in model:GetChildren() do
		if
			child:IsA("BasePart")
			and (
				child.Name == "Wheel"
				or child.Name == "WheelRim"
				or child:GetAttribute("Bumper") ~= nil
				or child:GetAttribute("InteriorDetail") == true
				or child:GetAttribute("Grille") == true
				or child:GetAttribute("DetailTier") == true
			)
		then
			child.Transparency = if lowDetail then 1 else (child:GetAttribute("BaseTransparency") :: number?) or 0
		end
	end
end

--- Positions child cosmetics relative to body CFrame (AI traffic & emergency vehicles).
function VehicleVisualKit.layoutAnchored(
	model: Model,
	cf: CFrame,
	waiting: boolean?,
	lowDetail: boolean?,
	night: boolean?,
	wheelAngle: number?,
	steerAngle: number?,
	flashPhase: number?,
	turnSignal: number?
)
	local body = model.PrimaryPart
	if not body then
		return
	end
	local spin = if lowDetail or waiting == true then 0 else (os.clock() * 4) % (math.pi * 2)
	local frontSteer = steerAngle or 0
	local clockNow = flashPhase or os.clock()
	local phaseTick = math.floor(clockNow * 5) % 2 == 0
	local sigDir = turnSignal or 0
	local blinkOn = sigDir ~= 0 and math.floor(clockNow * 3.2) % 2 == 0
	local blinkLeft = sigDir < 0 and blinkOn
	local blinkRight = sigDir > 0 and blinkOn
	local turnOnCol = Color3.fromRGB(255, 178, 28)
	local turnOffCol = Color3.fromRGB(110, 74, 22)

	for _, child in model:GetChildren() do
		if not child:IsA("BasePart") or child == body then
			continue
		end
		if
			lowDetail
			and (
				child.Name == "Wheel"
				or child.Name == "WheelRim"
				or child:GetAttribute("Bumper") ~= nil
				or child:GetAttribute("InteriorDetail") == true
				or child:GetAttribute("Grille") == true
				or child:GetAttribute("DetailTier") == true
			)
		then
			continue
		end
		local flashTag = child:GetAttribute("EmergencyFlash")
		local relOff = child:GetAttribute("RelOffset")
		if typeof(relOff) == "Vector3" then
			local rot = child:GetAttribute("RelRotDeg")
			local relCf = if typeof(rot) == "Vector3"
				then CFrame.new(relOff) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
				else CFrame.new(relOff)
			child.CFrame = cf * relCf
			if typeof(flashTag) == "string" then
				local isGroupA = flashTag == "FlashA" or flashTag == "StrobeB"
				local activeNow = (isGroupA and phaseTick) or (not isGroupA and not phaseTick)
				local onColor = child:GetAttribute("FlashOnColor")
				child.Material = if activeNow then Enum.Material.Neon else Enum.Material.SmoothPlastic
				child.Transparency = if activeNow then 0.04 else 0.55
				if typeof(onColor) == "Color3" then
					child.Color = if activeNow then onColor else SIREN_OFF
				end
			elseif typeof(child:GetAttribute("TurnSignal")) == "number" then
				local tSide = child:GetAttribute("TurnSignal") :: number
				local activeNow = if tSide < 0 then blinkLeft else blinkRight
				child.Color = if activeNow then turnOnCol else turnOffCol
				child.Material = if activeNow then Enum.Material.Neon else Enum.Material.SmoothPlastic
				child.Transparency = if activeNow then 0.04 else 0.52
			elseif child:GetAttribute("BrakeLamp") == true then
				local brakingNow = waiting == true
				child.Color = if brakingNow then BRAKE_ON else BRAKE_IDLE
				child.Material = if brakingNow then Enum.Material.Neon else Enum.Material.SmoothPlastic
				child.Transparency = if brakingNow then 0.04 else 0.55
			end
		elseif child:GetAttribute("Driver") then
			local category = model:GetAttribute("Category")
			local commercial = category == "Truck"
				or category == "Bus"
				or category == "FireTruck"
				or category == "Ambulance"
			child.CFrame = cf
				* CFrame.new(
					-body.Size.X * 0.22,
					body.Size.Y * (if child.Name == "DriverHead" then (if commercial then 0.56 else 0.61) else 0.33),
					body.Size.Z * (if commercial then -0.33 else -0.22)
				)
			child.Transparency = if lowDetail then 1 else 0
		elseif child:GetAttribute("InteriorDetail") then
			local sx = (child:GetAttribute("SeatX") :: number?) or 0
			local sz = (child:GetAttribute("SeatZ") :: number?) or 0
			child.CFrame = cf * CFrame.new(body.Size.X * sx, body.Size.Y * 0.28, body.Size.Z * sz)
			child.Transparency = if lowDetail then 1 else 0
		elseif child.Name == "Cabin" then
			local oz = (child:GetAttribute("CabinOffsetZ") :: number?) or -0.1
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.48, body.Size.Z * oz)
		elseif child.Name == "RoofCap" then
			local oz = (child:GetAttribute("RoofOffsetZ") :: number?) or -0.1
			local ch = (child:GetAttribute("CabinH") :: number?) or body.Size.Y * 0.5
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.48 + ch * 0.5 + 0.08, body.Size.Z * oz)
		elseif child.Name == "Cab" then
			local oz = (child:GetAttribute("CabOffsetZ") :: number?) or -0.3
			child.CFrame = cf * CFrame.new(0, body.Size.Y * 0.12, body.Size.Z * oz)
		elseif child.Name == "Wheel" or child.Name == "WheelRim" then
			local side = child:GetAttribute("WheelSide") :: number
			local along = child:GetAttribute("WheelAlong") :: number
			local yaw = if child:GetAttribute("WheelFront") == true then frontSteer else 0
			local roll = if wheelAngle ~= nil then wheelAngle else spin
			local wheelDia = body.Size.X * 0.27
			child.CFrame = cf
				* CFrame.new(side * (body.Size.X - 0.36) / 2, -body.Size.Y / 2 + wheelDia * 0.275, along * body.Size.Z)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.Angles(roll, 0, 0)
		elseif child:GetAttribute("Headlight") then
			local side = child:GetAttribute("Headlight")
			local xOff = if typeof(side) == "number" then side * body.Size.X * 0.34 else 0
			child.CFrame = cf * CFrame.new(xOff, -body.Size.Y * 0.05, -body.Size.Z * 0.49)
			if night ~= nil then
				child.Material = if night then Enum.Material.Neon else Enum.Material.SmoothPlastic
				child.Transparency = if night then 0.08 else 0.42
			end
		elseif child:GetAttribute("Taillight") then
			local side = child:GetAttribute("Taillight")
			local xOff = if typeof(side) == "number" then side * body.Size.X * 0.34 else 0
			child.CFrame = cf * CFrame.new(xOff, -body.Size.Y * 0.05, body.Size.Z * 0.49)
			local brakingNow = waiting == true
			child.Color = if brakingNow then BRAKE_ON else BRAKE_IDLE
			child.Material = if brakingNow or night == true then Enum.Material.Neon else Enum.Material.SmoothPlastic
			child.Transparency = if brakingNow then 0.04 elseif night then 0.24 else 0.48
		elseif child:GetAttribute("Grille") then
			child.CFrame = cf * CFrame.new(0, -body.Size.Y * 0.1, -body.Size.Z * 0.49)
		elseif child:GetAttribute("Bumper") then
			local dir = child:GetAttribute("Bumper") :: number
			child.CFrame = cf * CFrame.new(0, -body.Size.Y * 0.35, dir * body.Size.Z * 0.5)
		end
	end
end

return VehicleVisualKit
