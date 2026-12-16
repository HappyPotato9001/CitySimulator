--!strict
--[[
	Declarative building visual / presentation definitions.
	Gameplay capacities remain in Config.BUILDING_LEVELS — this module is visuals + copy.
	Deterministic variant index: styleSeed % VARIANT_COUNT.
]]

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local BuildingDefs = {}

BuildingDefs.VARIANT_COUNT = 10

export type VisualFamily = {
	displayNames: { string }, -- picked by variant
	bodyMaterial: Enum.Material,
	accentMaterial: Enum.Material,
	windowColor: Color3,
	roofColor: Color3,
	foundationColor: Color3,
	hasBalconies: boolean,
	hasAwnings: boolean,
	hasRooftopGear: boolean,
	hasChimney: boolean,
	hasSignage: boolean,
	hasLoadingBay: boolean,
	hasSmokestack: boolean,
}

BuildingDefs.FAMILIES = {
	Residential = {
		displayNames = {
			"Detached House",
			"Townhouse",
			"Low-Rise Flat",
			"Mid-Rise Apartment",
			"High-Rise Tower",
			"Luxury Residence",
			"Craftsman Cottage",
			"Courtyard Rowhouse",
			"Terraced Apartments",
			"Penthouse Tower",
		},
		bodyMaterial = Enum.Material.Brick,
		accentMaterial = Enum.Material.Wood,
		windowColor = Color3.fromRGB(170, 210, 235),
		roofColor = Color3.fromRGB(90, 70, 65),
		foundationColor = Color3.fromRGB(100, 100, 105),
		hasBalconies = true,
		hasAwnings = false,
		hasRooftopGear = false,
		hasChimney = true,
		hasSignage = false,
		hasLoadingBay = false,
		hasSmokestack = false,
	},
	Commercial = {
		displayNames = {
			"Neighborhood Shop",
			"Cafe & Retail",
			"Commercial Strip",
			"Office Mid-Rise",
			"Glass Tower",
			"Hotel / Plaza",
			"Corner Bakery",
			"Boutique Arcade",
			"Tech Hub",
			"Skyline Plaza",
		},
		bodyMaterial = Enum.Material.SmoothPlastic,
		accentMaterial = Enum.Material.Metal,
		windowColor = Color3.fromRGB(200, 230, 255),
		roofColor = Color3.fromRGB(55, 60, 70),
		foundationColor = Color3.fromRGB(70, 75, 85),
		hasBalconies = false,
		hasAwnings = true,
		hasRooftopGear = true,
		hasChimney = false,
		hasSignage = true,
		hasLoadingBay = false,
		hasSmokestack = false,
	},
	Industrial = {
		displayNames = {
			"Light Workshop",
			"Warehouse",
			"Factory",
			"Distribution Hub",
			"Manufacturing Plant",
			"Logistics Depot",
			"Solar Workshop",
			"Cold Storage",
			"Foundry Annex",
			"Automation Plant",
		},
		bodyMaterial = Enum.Material.Metal,
		accentMaterial = Enum.Material.Concrete,
		windowColor = Color3.fromRGB(200, 185, 140),
		roofColor = Color3.fromRGB(80, 85, 90),
		foundationColor = Color3.fromRGB(90, 90, 90),
		hasBalconies = false,
		hasAwnings = false,
		hasRooftopGear = true,
		hasChimney = false,
		hasSignage = false,
		hasLoadingBay = true,
		hasSmokestack = true,
	},
}

BuildingDefs.PALETTE_SHIFTS = {
	Residential = {
		Color3.fromRGB(140, 110, 95),
		Color3.fromRGB(100, 140, 110),
		Color3.fromRGB(150, 150, 145),
		Color3.fromRGB(120, 95, 85),
		Color3.fromRGB(90, 120, 140),
		Color3.fromRGB(160, 130, 110),
		Color3.fromRGB(168, 148, 122),
		Color3.fromRGB(115, 132, 124),
		Color3.fromRGB(146, 124, 134),
		Color3.fromRGB(182, 174, 158),
	},
	Commercial = {
		Color3.fromRGB(70, 100, 150),
		Color3.fromRGB(90, 120, 160),
		Color3.fromRGB(55, 70, 95),
		Color3.fromRGB(120, 140, 170),
		Color3.fromRGB(40, 90, 130),
		Color3.fromRGB(200, 200, 205),
		Color3.fromRGB(158, 114, 92),
		Color3.fromRGB(78, 132, 128),
		Color3.fromRGB(96, 116, 148),
		Color3.fromRGB(172, 186, 198),
	},
	Industrial = {
		Color3.fromRGB(140, 130, 100),
		Color3.fromRGB(110, 115, 120),
		Color3.fromRGB(160, 140, 90),
		Color3.fromRGB(90, 95, 100),
		Color3.fromRGB(130, 110, 80),
		Color3.fromRGB(100, 105, 95),
		Color3.fromRGB(124, 136, 122),
		Color3.fromRGB(132, 142, 154),
		Color3.fromRGB(118, 92, 84),
		Color3.fromRGB(106, 118, 128),
	},
}

function BuildingDefs.variantIndex(seed: number): number
	return math.abs(math.floor(seed)) % BuildingDefs.VARIANT_COUNT
end

function BuildingDefs.displayName(zoneType: Types.ZoneType, seed: number, level: number): string
	local family = BuildingDefs.FAMILIES[zoneType]
	if not family then
		return zoneType
	end
	local name = family.displayNames[BuildingDefs.variantIndex(seed) + 1] or zoneType
	return string.format("%s · Lv.%d", name, level)
end

function BuildingDefs.bodyColor(zoneType: Types.ZoneType, seed: number, level: number, abandoned: boolean): Color3
	if abandoned then
		return Config.ABANDONED_COLOR
	end
	local palette = BuildingDefs.PALETTE_SHIFTS[zoneType]
	local base = if palette then palette[BuildingDefs.variantIndex(seed) + 1] else Config.BUILDING_COLORS[zoneType]
	local levelInfo = Config.BUILDING_LEVELS[level]
	local darken = if levelInfo then levelInfo.colorDarken else 0
	return Color3.new(
		math.clamp(base.R * (1 - darken), 0, 1),
		math.clamp(base.G * (1 - darken), 0, 1),
		math.clamp(base.B * (1 - darken), 0, 1)
	)
end

function BuildingDefs.statusExplanation(status: Types.BuildingStatus): string
	local map: { [Types.BuildingStatus]: string } = {
		Ok = "Operating normally.",
		NoRoad = "No adjacent road — connect a road to this lot.",
		NoPower = "Connected to power but under-supplied, or not connected. Build lines and plants.",
		NoWater = "Missing water service. Extend pipes from a tower or pump.",
		NoSewage = "Sewage not collected or treatment overloaded. Extend sewage network.",
		NoDemand = "Demand too low for this zone type right now.",
		Vacant = "Built but unoccupied.",
		Abandoned = "Conditions were poor for too long. Improve demand, happiness, and services.",
	}
	return map[status] or "Unknown status."
end

function BuildingDefs.stageLabel(level: number, status: Types.BuildingStatus, upgradeProgress: number): string
	if status == "Abandoned" then
		return "Distressed"
	end
	if level <= 1 and upgradeProgress < 0.15 then
		return "Newly built"
	elseif level <= 2 then
		return "Developing"
	elseif level <= 3 then
		return "Established"
	elseif level <= 4 then
		return "Upgrading"
	end
	return "Landmark density"
end

return BuildingDefs
