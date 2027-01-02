--!strict
--[[
	Pure City Development Tree & Citywide Policies rules.
	Zero Roblox APIs so Lune can test directly.
]]

local CityDevelopmentRules = {}

export type DevBranch = "Transit" | "Utilities" | "Services" | "Economy"

export type DevNodeDef = {
	id: string,
	branch: DevBranch,
	title: string,
	description: string,
	costPoints: number,
	requires: { string },
}

export type CityPolicyDef = {
	id: string,
	title: string,
	description: string,
	upkeepFlat: number,
	upkeepPerRes: number,
}

export type AggregatedEffects = {
	transitMaintMult: number,
	utilityMaintMult: number,
	tradeCapMult: number,
	comTaxMult: number,
	indProdMult: number,
	ticketRevMult: number,
	serviceRadiusBonus: number,
	educationBonus: number,
	wasteGenMult: number,
	happinessDelta: number,
	demandResBonus: number,
	demandComBonus: number,
	upkeepFlat: number,
	upkeepPerRes: number,
}

-- Total cumulative Development Points earned at City Ranks 1..10
CityDevelopmentRules.DEV_POINTS_BY_LEVEL = { 0, 1, 2, 4, 6, 8, 11, 14, 17, 20 }

CityDevelopmentRules.NODES = {
	{
		id = "transit_priority",
		branch = "Transit",
		title = "Priority Bus Lanes",
		description = "Elevated track · −12% transit upkeep and +2 happiness.",
		costPoints = 1,
		requires = {},
	},
	{
		id = "transit_rail_logistics",
		branch = "Transit",
		title = "Intermodal Rail Freight",
		description = "Terminals and depots · +20% trade capacity and +10% industrial efficiency.",
		costPoints = 2,
		requires = { "transit_priority" },
	},
	{
		id = "util_smart_grid",
		branch = "Utilities",
		title = "Smart Grid Metering",
		description = "Large power plants · −12% power, water and sewage upkeep.",
		costPoints = 1,
		requires = {},
	},
	{
		id = "util_water_reclaim",
		branch = "Utilities",
		title = "Circular Water Recovery",
		description = "Sewage plants and recycling centers · −15% waste and −8% utility upkeep.",
		costPoints = 2,
		requires = { "util_smart_grid" },
	},
	{
		id = "svc_dispatch_net",
		branch = "Services",
		title = "Central Dispatch Network",
		description = "Hospitals, high schools and waste plants · +2 civic coverage radius.",
		costPoints = 1,
		requires = {},
	},
	{
		id = "svc_higher_ed",
		branch = "Services",
		title = "Higher Education Grants",
		description = "Universities and campuses · +10 education and +4 happiness.",
		costPoints = 2,
		requires = { "svc_dispatch_net" },
	},
	{
		id = "eco_small_biz",
		branch = "Economy",
		title = "Small Business Grants",
		description = "+8% commercial tax revenue and +4 commercial demand.",
		costPoints = 1,
		requires = {},
	},
	{
		id = "eco_green_industry",
		branch = "Economy",
		title = "Clean Tech Manufacturing",
		description = "+12% industrial production and +3 happiness.",
		costPoints = 2,
		requires = { "eco_small_biz" },
	},
	{
		id = "transit_signal_priority",
		branch = "Transit",
		title = "Smart Signal Timing",
		description = "-8% transit upkeep and +2 happiness.",
		costPoints = 3,
		requires = { "transit_rail_logistics" },
	},
	{
		id = "util_microgrid",
		branch = "Utilities",
		title = "Neighborhood Microgrids",
		description = "-10% utility maintenance and +2 happiness.",
		costPoints = 3,
		requires = { "util_water_reclaim" },
	},
	{
		id = "svc_community_care",
		branch = "Services",
		title = "Community Care Programs",
		description = "+1 service radius and +3 happiness.",
		costPoints = 3,
		requires = { "svc_higher_ed" },
	},
	{
		id = "eco_innovation_hub",
		branch = "Economy",
		title = "Innovation Hub",
		description = "+6% commercial tax and +4 commercial demand.",
		costPoints = 3,
		requires = { "eco_green_industry" },
	},
	{
		id = "transit_bullet_corridor",
		branch = "Transit",
		title = "High-Speed Rail Corridor",
		description = "-10% transit upkeep, +15% trade capacity, and +3 happiness.",
		costPoints = 3,
		requires = { "transit_signal_priority" },
	},
	{
		id = "util_geothermal_grid",
		branch = "Utilities",
		title = "Geothermal & Storage Grid",
		description = "-12% utility maintenance, -10% waste generation, and +3 happiness.",
		costPoints = 3,
		requires = { "util_microgrid" },
	},
	{
		id = "svc_smart_emergency",
		branch = "Services",
		title = "Predictive Emergency Dispatch",
		description = "+2 service radius, +8 city education bonus, and +3 happiness.",
		costPoints = 3,
		requires = { "svc_community_care" },
	},
	{
		id = "eco_financial_district",
		branch = "Economy",
		title = "Global Financial Hub",
		description = "+10% commercial tax, +8% industrial output, and +5 commercial demand.",
		costPoints = 3,
		requires = { "eco_innovation_hub" },
	},
} :: { DevNodeDef }

CityDevelopmentRules.POLICIES = {
	{
		id = "free_public_transit",
		title = "Free Public Transit",
		description = "Waive fares, attract more passengers and raise happiness by 5.",
		upkeepFlat = 0,
		upkeepPerRes = 0,
	},
	{
		id = "high_tech_housing",
		title = "High-Tech Residential",
		description = "$2 per home daily · +7 home value, +8 housing demand and +4 happiness.",
		upkeepFlat = 0,
		upkeepPerRes = 2,
	},
	{
		id = "heavy_traffic_ban",
		title = "Heavy Traffic Ban",
		description = "$20 daily · Route trucks off local streets. +3 home value and +2 happiness.",
		upkeepFlat = 20,
		upkeepPerRes = 0,
	},
	{
		id = "small_business_boost",
		title = "Small Business Enthusiast",
		description = "$35/tick city grant; boosts commercial tax (+10%) and commercial demand (+8).",
		upkeepFlat = 35,
		upkeepPerRes = 0,
	},
	{
		id = "recycling_mandate",
		title = "Citywide Recycling",
		description = "$25/tick sorting program; cuts waste generation (-20%) and lifts happiness (+4).",
		upkeepFlat = 25,
		upkeepPerRes = 0,
	},
	{
		id = "clean_air_ordinance",
		title = "Clean Air Ordinance",
		description = "Strict emissions rules (-8% industrial output) that raise happiness (+6).",
		upkeepFlat = 0,
		upkeepPerRes = 0,
	},
	{
		id = "green_spaces",
		title = "Green Spaces Program",
		description = "$20/tick landscaping budget; lifts happiness (+3) and residential demand (+3).",
		upkeepFlat = 20,
		upkeepPerRes = 0,
	},
	{
		id = "night_economy",
		title = "Night Economy",
		description = "$30/tick late-hours program; boosts commercial demand (+6) and tax (+5%).",
		upkeepFlat = 30,
		upkeepPerRes = 0,
	},
	{
		id = "energy_saver",
		title = "Energy Saver Rebates",
		description = "$1/tick per home; cuts utility maintenance (-10%).",
		upkeepFlat = 0,
		upkeepPerRes = 1,
	},
	{
		id = "parks_recreation",
		title = "Parks & Recreation Pass",
		description = "$15/tick park pass; lifts happiness (+5) and residential demand (+4).",
		upkeepFlat = 15,
		upkeepPerRes = 0,
	},
	{
		id = "industrial_automation",
		title = "Industrial Automation Grants",
		description = "$40/tick robotics program; +14% industrial output and +10% trade capacity.",
		upkeepFlat = 40,
		upkeepPerRes = 0,
	},
	{
		id = "telecommute_incentive",
		title = "Remote Work Incentives",
		description = "$1/tick per home; boosts commercial demand (+5) and happiness (+3).",
		upkeepFlat = 0,
		upkeepPerRes = 1,
	},
	{
		id = "tourism_campaign",
		title = "City Tourism Campaign",
		description = "$35/tick marketing drive; +8% commercial tax and +4 happiness.",
		upkeepFlat = 35,
		upkeepPerRes = 0,
	},
	{
		id = "express_rail_subsidy",
		title = "Express Rail Subsidy",
		description = "$25/tick; -10% transit upkeep and +4 commercial demand.",
		upkeepFlat = 25,
		upkeepPerRes = 0,
	},
	{
		id = "night_train_service",
		title = "Night Train Service",
		description = "$20/tick; +3 residential demand, +3 commercial demand, and +2 happiness.",
		upkeepFlat = 20,
		upkeepPerRes = 0,
	},
	{
		id = "solar_roof_mandate",
		title = "Solar Roof Mandate",
		description = "$1/tick per home; -12% utility upkeep and +3 happiness.",
		upkeepFlat = 0,
		upkeepPerRes = 1,
	},
	{
		id = "pedestrian_downtown",
		title = "Pedestrian Downtown",
		description = "$15/tick; +6 commercial demand, +4% commercial tax, and +4 happiness.",
		upkeepFlat = 15,
		upkeepPerRes = 0,
	},
	{
		id = "bike_lane_network",
		title = "Protected Bike Lanes",
		description = "$15/tick; +4 happiness and +3 residential demand.",
		upkeepFlat = 15,
		upkeepPerRes = 0,
	},
	{
		id = "smart_streetlights",
		title = "Smart LED Streetlights",
		description = "$10/tick; -6% utility upkeep and +2 happiness.",
		upkeepFlat = 10,
		upkeepPerRes = 0,
	},
	{
		id = "historic_preservation",
		title = "Historic Preservation",
		description = "$20/tick; +5 happiness and +5% commercial tax.",
		upkeepFlat = 20,
		upkeepPerRes = 0,
	},
	{
		id = "startup_incubator",
		title = "Startup Incubator",
		description = "$30/tick; +8% commercial tax and +6 commercial demand.",
		upkeepFlat = 30,
		upkeepPerRes = 0,
	},
	{
		id = "harbor_freight_priority",
		title = "Harbor Freight Priority",
		description = "$25/tick; +15% trade capacity and +8% industrial output.",
		upkeepFlat = 25,
		upkeepPerRes = 0,
	},
	{
		id = "quiet_night_zones",
		title = "Quiet Night Zones",
		description = "$10/tick; +5 happiness and +4 residential demand.",
		upkeepFlat = 10,
		upkeepPerRes = 0,
	},
} :: { CityPolicyDef }

local NODE_BY_ID: { [string]: DevNodeDef } = {}
for _, node in CityDevelopmentRules.NODES do
	NODE_BY_ID[node.id] = node
end

local POLICY_BY_ID: { [string]: CityPolicyDef } = {}
for _, policy in CityDevelopmentRules.POLICIES do
	POLICY_BY_ID[policy.id] = policy
end

function CityDevelopmentRules.getNode(id: string): DevNodeDef?
	return NODE_BY_ID[id]
end

local constructionNodes: { [string]: string } = {
	Terminal = "transit_rail_logistics",
	Depot = "transit_rail_logistics",
	LargePowerPlant = "util_smart_grid",
	SewagePlant = "util_water_reclaim",
	RecyclingCenter = "util_water_reclaim",
	Hospital = "svc_dispatch_net",
	HighSchool = "svc_dispatch_net",
	WastePlant = "svc_dispatch_net",
	University = "svc_higher_ed",
	UniversityCampus = "svc_higher_ed",
}

function CityDevelopmentRules.requiredNode(kind: string, elevation: number?): DevNodeDef?
	local id = constructionNodes[kind]
	if id then
		return NODE_BY_ID[id]
	end
	return if elevation and elevation > 0 then NODE_BY_ID.transit_priority else nil
end

function CityDevelopmentRules.getPolicy(id: string): CityPolicyDef?
	return POLICY_BY_ID[id]
end

function CityDevelopmentRules.totalPointsForLevel(level: number): number
	local clean = math.clamp(math.floor(level), 1, #CityDevelopmentRules.DEV_POINTS_BY_LEVEL)
	return CityDevelopmentRules.DEV_POINTS_BY_LEVEL[clean] or 0
end

function CityDevelopmentRules.spentPoints(unlockedMap: { [string]: boolean }?): number
	local spent = 0
	if unlockedMap then
		for id, active in unlockedMap do
			if active then
				local def = NODE_BY_ID[id]
				if def then
					spent += def.costPoints
				end
			end
		end
	end
	return spent
end

function CityDevelopmentRules.availablePoints(level: number, unlockedMap: { [string]: boolean }?): number
	local total = CityDevelopmentRules.totalPointsForLevel(level)
	local spent = CityDevelopmentRules.spentPoints(unlockedMap)
	return math.max(0, total - spent)
end

function CityDevelopmentRules.canUnlock(
	nodeId: string,
	level: number,
	unlockedMap: { [string]: boolean }?
): (boolean, string?)
	local def = NODE_BY_ID[nodeId]
	if not def then
		return false, "Unknown development node"
	end
	if unlockedMap and unlockedMap[nodeId] then
		return false, "Already unlocked"
	end
	for _, reqId in def.requires do
		if not unlockedMap or not unlockedMap[reqId] then
			local reqDef = NODE_BY_ID[reqId]
			local reqName = if reqDef then reqDef.title else reqId
			return false, "Requires " .. reqName
		end
	end
	local avail = CityDevelopmentRules.availablePoints(level, unlockedMap)
	if avail < def.costPoints then
		return false, string.format("Needs %d Development Points", def.costPoints)
	end
	return true, nil
end

function CityDevelopmentRules.freightAllowed(roadType: string, cityBan: boolean, districtBan: boolean): boolean
	if districtBan then
		return roadType == "Highway" or roadType == "Arterial" or roadType == "Elevated"
	end
	return not cityBan or roadType ~= "Local"
end

-- Local benefits apply once per residential building. A citywide program
-- already covers the same lot, so it supersedes the district program.
function CityDevelopmentRules.residentialPolicy(city: { [string]: boolean }, district: any): (number, number, number)
	local highTech = district and district.HighTechHousing and not city.high_tech_housing
	local quiet = district and district.HeavyTrafficBan and not city.heavy_traffic_ban
	local free = district and district.FreePublicTransit and not city.free_public_transit
	local value = (if highTech or city.high_tech_housing then 7 else 0)
		+ (if quiet or city.heavy_traffic_ban then 3 else 0)
	local upkeep = (if highTech then 2 else 0) + (if quiet then 1 else 0)
	local happiness = (if highTech then 4 else 0) + (if quiet then 2 else 0) + (if free then 5 else 0)
	return value, upkeep, happiness
end

function CityDevelopmentRules.aggregateEffects(
	unlockedMap: { [string]: boolean }?,
	activePolicies: { [string]: boolean }?
): AggregatedEffects
	local eff: AggregatedEffects = {
		transitMaintMult = 1,
		utilityMaintMult = 1,
		tradeCapMult = 1,
		comTaxMult = 1,
		indProdMult = 1,
		ticketRevMult = 1,
		serviceRadiusBonus = 0,
		educationBonus = 0,
		wasteGenMult = 1,
		happinessDelta = 0,
		demandResBonus = 0,
		demandComBonus = 0,
		upkeepFlat = 0,
		upkeepPerRes = 0,
	}

	if unlockedMap then
		if unlockedMap.transit_priority then
			eff.transitMaintMult *= 0.88
			eff.happinessDelta += 2
		end
		if unlockedMap.transit_rail_logistics then
			eff.tradeCapMult *= 1.2
			eff.indProdMult *= 1.1
		end
		if unlockedMap.util_smart_grid then
			eff.utilityMaintMult *= 0.88
		end
		if unlockedMap.util_water_reclaim then
			eff.wasteGenMult *= 0.85
			eff.utilityMaintMult *= 0.92
		end
		if unlockedMap.svc_dispatch_net then
			eff.serviceRadiusBonus += 2
		end
		if unlockedMap.svc_higher_ed then
			eff.educationBonus += 10
			eff.happinessDelta += 4
		end
		if unlockedMap.eco_small_biz then
			eff.comTaxMult *= 1.08
			eff.demandComBonus += 4
		end
		if unlockedMap.eco_green_industry then
			eff.indProdMult *= 1.12
			eff.happinessDelta += 3
		end
		if unlockedMap.transit_signal_priority then
			eff.transitMaintMult *= 0.92
			eff.happinessDelta += 2
		end
		if unlockedMap.util_microgrid then
			eff.utilityMaintMult *= 0.9
			eff.happinessDelta += 2
		end
		if unlockedMap.svc_community_care then
			eff.serviceRadiusBonus += 1
			eff.happinessDelta += 3
		end
		if unlockedMap.eco_innovation_hub then
			eff.comTaxMult *= 1.06
			eff.demandComBonus += 4
		end
		if unlockedMap.transit_bullet_corridor then
			eff.transitMaintMult *= 0.9
			eff.tradeCapMult *= 1.15
			eff.happinessDelta += 3
		end
		if unlockedMap.util_geothermal_grid then
			eff.utilityMaintMult *= 0.88
			eff.wasteGenMult *= 0.9
			eff.happinessDelta += 3
		end
		if unlockedMap.svc_smart_emergency then
			eff.serviceRadiusBonus += 2
			eff.educationBonus += 8
			eff.happinessDelta += 3
		end
		if unlockedMap.eco_financial_district then
			eff.comTaxMult *= 1.1
			eff.indProdMult *= 1.08
			eff.demandComBonus += 5
		end
	end

	if activePolicies then
		if activePolicies.heavy_traffic_ban then
			eff.happinessDelta += 2
			eff.upkeepFlat += 20
		end
		if activePolicies.free_public_transit then
			eff.ticketRevMult = 0
			eff.happinessDelta += 5
		end
		if activePolicies.high_tech_housing then
			eff.demandResBonus += 8
			eff.happinessDelta += 4
			eff.upkeepPerRes += 2
		end
		if activePolicies.small_business_boost then
			eff.comTaxMult *= 1.1
			eff.demandComBonus += 8
			eff.upkeepFlat += 35
		end
		if activePolicies.recycling_mandate then
			eff.wasteGenMult *= 0.8
			eff.happinessDelta += 4
			eff.upkeepFlat += 25
		end
		if activePolicies.clean_air_ordinance then
			eff.indProdMult *= 0.92
			eff.happinessDelta += 6
		end
		if activePolicies.green_spaces then
			eff.happinessDelta += 3
			eff.demandResBonus += 3
			eff.upkeepFlat += 20
		end
		if activePolicies.night_economy then
			eff.demandComBonus += 6
			eff.comTaxMult *= 1.05
			eff.upkeepFlat += 30
		end
		if activePolicies.energy_saver then
			eff.utilityMaintMult *= 0.9
			eff.upkeepPerRes += 1
		end
		if activePolicies.parks_recreation then
			eff.happinessDelta += 5
			eff.demandResBonus += 4
			eff.upkeepFlat += 15
		end
		if activePolicies.industrial_automation then
			eff.indProdMult *= 1.14
			eff.tradeCapMult *= 1.1
			eff.upkeepFlat += 40
		end
		if activePolicies.telecommute_incentive then
			eff.demandComBonus += 5
			eff.happinessDelta += 3
			eff.upkeepPerRes += 1
		end
		if activePolicies.tourism_campaign then
			eff.comTaxMult *= 1.08
			eff.happinessDelta += 4
			eff.upkeepFlat += 35
		end
		if activePolicies.express_rail_subsidy then
			eff.transitMaintMult *= 0.9
			eff.demandComBonus += 4
			eff.upkeepFlat += 25
		end
		if activePolicies.night_train_service then
			eff.demandResBonus += 3
			eff.demandComBonus += 3
			eff.happinessDelta += 2
			eff.upkeepFlat += 20
		end
		if activePolicies.solar_roof_mandate then
			eff.utilityMaintMult *= 0.88
			eff.happinessDelta += 3
			eff.upkeepPerRes += 1
		end
		if activePolicies.pedestrian_downtown then
			eff.demandComBonus += 6
			eff.comTaxMult *= 1.04
			eff.happinessDelta += 4
			eff.upkeepFlat += 15
		end
		if activePolicies.bike_lane_network then
			eff.happinessDelta += 4
			eff.demandResBonus += 3
			eff.upkeepFlat += 15
		end
		if activePolicies.smart_streetlights then
			eff.utilityMaintMult *= 0.94
			eff.happinessDelta += 2
			eff.upkeepFlat += 10
		end
		if activePolicies.historic_preservation then
			eff.happinessDelta += 5
			eff.comTaxMult *= 1.05
			eff.upkeepFlat += 20
		end
		if activePolicies.startup_incubator then
			eff.comTaxMult *= 1.08
			eff.demandComBonus += 6
			eff.upkeepFlat += 30
		end
		if activePolicies.harbor_freight_priority then
			eff.tradeCapMult *= 1.15
			eff.indProdMult *= 1.08
			eff.upkeepFlat += 25
		end
		if activePolicies.quiet_night_zones then
			eff.happinessDelta += 5
			eff.demandResBonus += 4
			eff.upkeepFlat += 10
		end
	end

	return eff
end

return table.freeze(CityDevelopmentRules)
