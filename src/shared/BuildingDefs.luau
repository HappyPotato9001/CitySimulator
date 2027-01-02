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
		Color3.fromRGB(196, 178, 152), -- warm travertine limestone
		Color3.fromRGB(134, 158, 140), -- soft sage stucco
		Color3.fromRGB(184, 182, 174), -- coastal plaster
		Color3.fromRGB(168, 124, 106), -- terracotta clay
		Color3.fromRGB(116, 138, 156), -- slate blue clapboard
		Color3.fromRGB(188, 158, 128), -- warm cedar tan
		Color3.fromRGB(204, 188, 162), -- sandstone craftsman
		Color3.fromRGB(128, 144, 138), -- eucalyptus rowhouse
		Color3.fromRGB(162, 144, 152), -- dusty plum stone
		Color3.fromRGB(214, 206, 194), -- penthouse ivory
	},
	Commercial = {
		Color3.fromRGB(76, 114, 158), -- curtain-wall cobalt
		Color3.fromRGB(98, 134, 168), -- sky glass steel
		Color3.fromRGB(58, 74, 96), -- architectural gunmetal
		Color3.fromRGB(136, 158, 182), -- brushed aluminum blue
		Color3.fromRGB(48, 98, 134), -- deep harbor glass
		Color3.fromRGB(212, 208, 200), -- champagne limestone
		Color3.fromRGB(174, 128, 102), -- warm brick arcade
		Color3.fromRGB(74, 136, 132), -- sea-glass teal
		Color3.fromRGB(92, 112, 142), -- executive slate
		Color3.fromRGB(186, 200, 212), -- skyline pearl glass
	},
	Industrial = {
		Color3.fromRGB(154, 146, 124), -- warm architectural concrete
		Color3.fromRGB(116, 124, 132), -- galvanized steel
		Color3.fromRGB(168, 148, 108), -- ochre warehouse panel
		Color3.fromRGB(94, 102, 112), -- charcoal corrugated
		Color3.fromRGB(140, 118, 94), -- weathered timber/steel
		Color3.fromRGB(112, 122, 112), -- olive logistics siding
		Color3.fromRGB(134, 148, 134), -- eco-workshop sage
		Color3.fromRGB(142, 154, 168), -- cold-storage frost
		Color3.fromRGB(128, 96, 86), -- foundry rust brick
		Color3.fromRGB(108, 124, 138), -- automation alloy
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
