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

-- Append consistent upkeep text to every civic upgrade description so civic
-- and utility extensions disclose ongoing costs in the same format.
for _, defs in UPGRADES_BY_KIND do
	for _, def in defs do
		def.description = string.format("%s +$%d daily upkeep at 100%% funding.", def.description, def.maintenanceDelta)
	end
end

-- Utility extensions share the civic purchase lifecycle. Their output goes
-- into the connected network, so neither slot creates disconnected coverage.
local utilitySlots: { [string]: { any } } = {
	SmallPowerPlant = { "Generator hall", "Solar canopy", 40, 20 },
	LargePowerPlant = { "Turbine hall", "Heat recovery unit", 120, 65 },
	Substation = { "Battery backup", "Solar inverter", 24, 12 },
	WaterTower = { "Auxiliary cistern", "Rain collector", 32, 18 },
	WaterPump = { "Pump annex", "Pressure tank", 60, 30 },
	SewageOutlet = { "Settling basin", "Screening unit", 30, 15 },
	SewagePlant = { "Treatment wing", "Oxygen compressor", 90, 55 },
}
for kind, slots in utilitySlots do
	local defs: { CivicUpgradeDef } = {}
	for i, slot in { "wing", "roof" } do
		local amount = slots[i + 2] :: number
		local upkeep = math.ceil(amount / 10)
		table.insert(defs, {
			id = kind .. "_" .. slot,
			kind = kind,
			name = slots[i] :: string,
			description = string.format("+%d capacity, +$%d daily upkeep at 100%% funding.", amount, upkeep),
			cost = 500 + amount * 55,
			maintenanceDelta = upkeep,
			capacityDelta = amount,
			radiusDelta = 0,
			slot = slot :: UpgradeSlot,
		})
	end
	UPGRADES_BY_KIND[kind] = defs
end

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

-- Saves store ownership, with a separate subset for paused modules.
function ServiceUpgradeRules.normalize(kind: string, owned: any, disabled: any): ({ string }?, { string }?)
	if typeof(owned) ~= "table" then
		return nil, nil
	end
	local valid, paused = {}, {}
	for _, def in UPGRADES_BY_KIND[kind] or {} do
		if table.find(owned, def.id) then
			table.insert(valid, def.id)
			if typeof(disabled) == "table" and table.find(disabled, def.id) then
				table.insert(paused, def.id)
			end
		end
	end
	return if #valid > 0 then valid else nil, if #paused > 0 then paused else nil
end

function ServiceUpgradeRules.plan(
	kind: string,
	owned: { string }?,
	disabled: { string }?,
	id: string,
	enabled: boolean
): (
	{ upgrades: { string }, disabledUpgrades: { string }?, cost: number, message: string }?,
	string?
)
	local def = ServiceUpgradeRules.getDef(kind, id)
	if not def then
		return nil, "Unavailable for this building"
	end
	local purchased = ServiceUpgradeRules.hasUpgrade(owned, id)
	local active = purchased and not ServiceUpgradeRules.hasUpgrade(disabled, id)
	if active == enabled then
		return nil, if enabled then "Already enabled" else "Already inactive"
	end
	local updated = if owned then table.clone(owned) else {}
	local paused = if disabled then table.clone(disabled) else {}
	if not purchased then
		table.insert(updated, id)
	elseif enabled then
		table.remove(paused, table.find(paused, id))
	else
		table.insert(paused, id)
	end
	return {
		upgrades = updated,
		disabledUpgrades = if #paused > 0 then paused else nil,
		cost = if purchased then 0 else def.cost,
		message = (if not purchased then "Installed " elseif enabled then "Enabled " else "Paused ") .. def.name,
	},
		nil
end

function ServiceUpgradeRules.computeBonuses(kind: string, installed: { string }?, disabled: { string }?): UpgradeBonuses
	local radiusBonus = 0
	local capacityBonus = 0
	local maintenanceBonus = 0
	if installed then
		local seen: { [string]: boolean } = {}
		for _, id in installed do
			if not seen[id] and not ServiceUpgradeRules.hasUpgrade(disabled, id) then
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

for _, list in UPGRADES_BY_KIND do
	for _, def in list do
		table.freeze(def)
	end
	table.freeze(list)
end

return table.freeze(ServiceUpgradeRules)
