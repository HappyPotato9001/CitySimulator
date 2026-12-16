--!strict
--[[
	Pure modular civic service building upgrades.
	Each civic kind supports two modular extensions ("wing" and "roof") that add
	capacity, coverage radius, and maintenance upkeep.
	Zero Roblox APIs so Lune can test directly.
]]

local ServiceUpgradeRules = {}

export type UpgradeSlot = "wing" | "roof"

export type CivicUpgradeDef = {
	id: string,
	kind: string,
	name: string,
	description: string,
	cost: number,
	maintenanceDelta: number,
	capacityDelta: number,
	radiusDelta: number,
	slot: UpgradeSlot,
}

export type UpgradeBonuses = {
	radiusBonus: number,
	capacityBonus: number,
	maintenanceBonus: number,
}

local UPGRADES_BY_KIND: { [string]: { CivicUpgradeDef } } = {
	FireStation = {
		{
			id = "fire_extra_garage",
			kind = "FireStation",
			name = "Extra Apparatus Bay",
			description = "+2 simultaneous fire responses and +3 coverage radius.",
			cost = 5000,
			maintenanceDelta = 6,
			capacityDelta = 2,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "fire_watchtower",
			kind = "FireStation",
			name = "Early Warning Watchtower",
			description = "+1 response slot and +4 coverage radius.",
			cost = 4500,
			maintenanceDelta = 4,
			capacityDelta = 1,
			radiusDelta = 4,
			slot = "roof",
		},
	},
	PoliceStation = {
		{
			id = "police_patrol_wing",
			kind = "PoliceStation",
			name = "Patrol Car Wing",
			description = "+2 dispatch units and +3 coverage radius.",
			cost = 4500,
			maintenanceDelta = 5,
			capacityDelta = 2,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "police_dispatch_mast",
			kind = "PoliceStation",
			name = "Radio Dispatch Mast",
			description = "+1 unit capacity and +4 coverage radius.",
			cost = 4000,
			maintenanceDelta = 4,
			capacityDelta = 1,
			radiusDelta = 4,
			slot = "roof",
		},
	},
	Clinic = {
		{
			id = "clinic_ambulance_bay",
			kind = "Clinic",
			name = "Ambulance Depot",
			description = "+35 patient beds and +3 coverage radius.",
			cost = 4000,
			maintenanceDelta = 5,
			capacityDelta = 35,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "clinic_extension",
			kind = "Clinic",
			name = "Urgent Care Ward",
			description = "+40 patient beds and +2 coverage radius.",
			cost = 4500,
			maintenanceDelta = 5,
			capacityDelta = 40,
			radiusDelta = 2,
			slot = "roof",
		},
	},
	Hospital = {
		{
			id = "hospital_trauma_wing",
			kind = "Hospital",
			name = "Trauma Wing Extension",
			description = "+90 patient beds and +4 coverage radius.",
			cost = 12000,
			maintenanceDelta = 12,
			capacityDelta = 90,
			radiusDelta = 4,
			slot = "wing",
		},
		{
			id = "hospital_helipad",
			kind = "Hospital",
			name = "Medevac Rooftop Helipad",
			description = "+50 patient beds and +5 coverage radius.",
			cost = 10000,
			maintenanceDelta = 10,
			capacityDelta = 50,
			radiusDelta = 5,
			slot = "roof",
		},
	},
	ElementarySchool = {
		{
			id = "elem_extension",
			kind = "ElementarySchool",
			name = "Classroom Wing",
			description = "+50 student seats and +3 coverage radius.",
			cost = 4000,
			maintenanceDelta = 5,
			capacityDelta = 50,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "elem_playground",
			kind = "ElementarySchool",
			name = "Rooftop Play Deck",
			description = "+25 student seats and +3 coverage radius.",
			cost = 3000,
			maintenanceDelta = 3,
			capacityDelta = 25,
			radiusDelta = 3,
			slot = "roof",
		},
	},
	HighSchool = {
		{
			id = "high_science_wing",
			kind = "HighSchool",
			name = "STEM Science Wing",
			description = "+80 student seats and +3 coverage radius.",
			cost = 6500,
			maintenanceDelta = 7,
			capacityDelta = 80,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "high_library",
			kind = "HighSchool",
			name = "Media Skylight Hall",
			description = "+45 student seats and +4 coverage radius.",
			cost = 5500,
			maintenanceDelta = 6,
			capacityDelta = 45,
			radiusDelta = 4,
			slot = "roof",
		},
	},
	University = {
		{
			id = "uni_research_wing",
			kind = "University",
			name = "Research Annex",
			description = "+140 student seats and +4 coverage radius.",
			cost = 15000,
			maintenanceDelta = 15,
			capacityDelta = 140,
			radiusDelta = 4,
			slot = "wing",
		},
		{
			id = "uni_observatory",
			kind = "University",
			name = "Observatory Dome",
			description = "+80 student seats and +5 coverage radius.",
			cost = 12000,
			maintenanceDelta = 12,
			capacityDelta = 80,
			radiusDelta = 5,
			slot = "roof",
		},
	},
	WasteDepot = {
		{
			id = "waste_extra_fleet",
			kind = "WasteDepot",
			name = "Extra Truck Bay",
			description = "+60 waste capacity and +3 coverage radius.",
			cost = 3500,
			maintenanceDelta = 4,
			capacityDelta = 60,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "waste_sorting",
			kind = "WasteDepot",
			name = "Automated Sorting Roof",
			description = "+45 waste capacity and +2 coverage radius.",
			cost = 4000,
			maintenanceDelta = 4,
			capacityDelta = 45,
			radiusDelta = 2,
			slot = "roof",
		},
	},
	RecyclingCenter = {
		{
			id = "recycle_press",
			kind = "RecyclingCenter",
			name = "Compactor Bay",
			description = "+55 recycling capacity and +3 coverage radius.",
			cost = 6000,
			maintenanceDelta = 6,
			capacityDelta = 55,
			radiusDelta = 3,
			slot = "wing",
		},
		{
			id = "recycle_solar",
			kind = "RecyclingCenter",
			name = "Solar Array Canopy",
			description = "+35 recycling capacity and +3 coverage radius.",
			cost = 5000,
			maintenanceDelta = 2,
			capacityDelta = 35,
			radiusDelta = 3,
			slot = "roof",
		},
	},
	WastePlant = {
		{
			id = "waste_furnace",
			kind = "WastePlant",
			name = "Secondary Furnace Wing",
			description = "+120 processing capacity and +4 coverage radius.",
			cost = 12000,
			maintenanceDelta = 10,
			capacityDelta = 120,
			radiusDelta = 4,
			slot = "wing",
		},
		{
			id = "waste_filter_stack",
			kind = "WastePlant",
			name = "HEPA Scrubber Stack",
			description = "+80 processing capacity and +4 coverage radius.",
			cost = 9000,
			maintenanceDelta = 7,
			capacityDelta = 80,
			radiusDelta = 4,
			slot = "roof",
		},
	},
}

function ServiceUpgradeRules.getForKind(kind: string): { CivicUpgradeDef }
	local list = UPGRADES_BY_KIND[kind]
	if not list then
		return {}
	end
	return table.clone(list)
end

function ServiceUpgradeRules.getDef(kind: string, upgradeId: string): CivicUpgradeDef?
	local list = UPGRADES_BY_KIND[kind]
	if not list then
		return nil
	end
	for _, def in list do
		if def.id == upgradeId then
			return def
		end
	end
	return nil
end

function ServiceUpgradeRules.isValidForKind(kind: string, upgradeId: string): boolean
	return ServiceUpgradeRules.getDef(kind, upgradeId) ~= nil
end

function ServiceUpgradeRules.hasUpgrade(installed: { string }?, upgradeId: string): boolean
	if not installed then
		return false
	end
	for _, id in installed do
		if id == upgradeId then
			return true
		end
	end
	return false
end

function ServiceUpgradeRules.computeBonuses(kind: string, installed: { string }?): UpgradeBonuses
	local radiusBonus = 0
	local capacityBonus = 0
	local maintenanceBonus = 0
	if installed then
		local seen: { [string]: boolean } = {}
		for _, id in installed do
			if not seen[id] then
				seen[id] = true
				local def = ServiceUpgradeRules.getDef(kind, id)
				if def then
					radiusBonus += def.radiusDelta
					capacityBonus += def.capacityDelta
					maintenanceBonus += def.maintenanceDelta
				end
			end
		end
	end
	return {
		radiusBonus = radiusBonus,
		capacityBonus = capacityBonus,
		maintenanceBonus = maintenanceBonus,
	}
end

return table.freeze(ServiceUpgradeRules)
