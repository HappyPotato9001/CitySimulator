local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local ServiceUpgradeRules = require("../src/shared/ServiceUpgradeRules")
local CitySeasonRules = require("../src/shared/CitySeasonRules")
local CityDevelopmentRules = require("../src/shared/CityDevelopmentRules")
local CityPulseRules = require("../src/shared/CityPulseRules")

-- 1. Modular Civic Service Upgrades across all 10 civic kinds
local civicKinds = {
	"FireStation",
	"PoliceStation",
	"Clinic",
	"Hospital",
	"ElementarySchool",
	"HighSchool",
	"University",
	"WasteDepot",
	"RecyclingCenter",
	"WastePlant",
}
for _, kind in civicKinds do
	local upgrades = ServiceUpgradeRules.getForKind(kind)
	assert(#upgrades == 2, kind .. " must define 2 modular upgrades")
	local hasWing, hasRoof = false, false
	local ids = {}
	for _, u in upgrades do
		assert(ServiceUpgradeRules.isValidForKind(kind, u.id), u.id .. " valid lookup")
		assert(u.cost > 0 and u.capacityDelta > 0 and u.radiusDelta > 0, u.id .. " grants positive bonuses")
		if u.slot == "wing" then
			hasWing = true
		elseif u.slot == "roof" then
			hasRoof = true
		end
		table.insert(ids, u.id)
	end
	assert(hasWing and hasRoof, kind .. " must have both wing and roof upgrades")
	-- Duplicate entries in installed list should not double-count
	local bonusesDup = ServiceUpgradeRules.computeBonuses(kind, { ids[1], ids[1], ids[2] })
	local bonusesSingle = ServiceUpgradeRules.computeBonuses(kind, ids)
	assert(
		bonusesDup.radiusBonus == bonusesSingle.radiusBonus
			and bonusesDup.capacityBonus == bonusesSingle.capacityBonus
			and bonusesDup.maintenanceBonus == bonusesSingle.maintenanceBonus,
		"duplicate upgrade ids should be deduplicated"
	)
end
assert(not ServiceUpgradeRules.isValidForKind("FireStation", "hospital_helipad"), "cross-kind upgrade rejected")

-- 2. 4-Season Climate & Temperature cycle
local spring = CitySeasonRules.resolveSeason(1, 0.58, "Clear")
local summer = CitySeasonRules.resolveSeason(16, 0.58, "Clear")
local autumn = CitySeasonRules.resolveSeason(31, 0.58, "Clear")
local winter = CitySeasonRules.resolveSeason(46, 0.05, "Storm")
local wrapSpring = CitySeasonRules.resolveSeason(61, 0.58, "Clear")
assert(spring.id == "Spring" and spring.dayInSeason == 1 and not spring.snowPrecip)
assert(summer.id == "Summer" and summer.tourismMult > 1.0 and not summer.snowPrecip)
assert(autumn.id == "Autumn" and autumn.dayInSeason == 1 and not autumn.snowPrecip)
assert(winter.id == "Winter" and winter.snowPrecip and winter.temperatureC < summer.temperatureC - 20)
local mildWinter = CitySeasonRules.resolveSeason(46, 0.08, "Clear")
assert(
	mildWinter.id == "Winter" and mildWinter.temperatureC > 2 and not mildWinter.snowPrecip,
	"Mild winter above 2C should not precipitate snow"
)
assert(wrapSpring.id == "Spring" and wrapSpring.dayInSeason == 1, "60-day year wraps back to Spring")
assert(
	CitySeasonRules.utilityDemandMultiplier("Winter") > 1
		and CitySeasonRules.utilityDemandMultiplier("Summer") > 1
		and CitySeasonRules.utilityDemandMultiplier("Spring") == 1
		and CitySeasonRules.utilityDemandMultiplier("Autumn") == 1,
	"Seasonal utilityDemandMultiplier elevates Winter/Summer and keeps Spring/Autumn at 1.0"
)
for _, seasonId in { "Spring", "Summer", "Autumn", "Winter" } do
	for _, wx in { "Clear", "Cloudy", "Rain", "Storm", "Fog" } do
		assert(CitySeasonRules.weatherWeightMultiplier(seasonId :: any, wx) > 0, "positive seasonal weather weight")
	end
end

-- 3. Development Tree & Citywide Policies
assert(CityDevelopmentRules.totalPointsForLevel(1) == 0)
assert(CityDevelopmentRules.totalPointsForLevel(2) == 1)
assert(CityDevelopmentRules.totalPointsForLevel(10) == 20)

local unlocked: { [string]: boolean } = {}
assert(CityDevelopmentRules.requiredNode("Track", 0) == nil)
assert(CityDevelopmentRules.requiredNode("Track", 1).id == "transit_priority")
assert(CityDevelopmentRules.requiredNode("Terminal").id == "transit_rail_logistics")
assert(CityDevelopmentRules.requiredNode("Depot", 1).id == "transit_rail_logistics")
assert(CityDevelopmentRules.requiredNode("Clinic") == nil)
assert(CityDevelopmentRules.requiredNode("UniversityCampus") == CityDevelopmentRules.requiredNode("University"))
assert(CityDevelopmentRules.requiredNode("LargePowerPlant").id == "util_smart_grid")
assert(CityDevelopmentRules.requiredNode("Hospital").id == "svc_dispatch_net")
local canTier2Early, errEarly = CityDevelopmentRules.canUnlock("transit_rail_logistics", 4, unlocked)
assert(not canTier2Early and errEarly ~= nil, "tier-2 node requires tier-1 prerequisite")

local canLowRank = CityDevelopmentRules.canUnlock("transit_priority", 1, unlocked)
assert(not canLowRank, "level 1 has 0 points")

local canTier1 = CityDevelopmentRules.canUnlock("transit_priority", 2, unlocked)
assert(canTier1, "level 2 unlocks tier-1 node (1 pt)")
unlocked.transit_priority = true
assert(CityDevelopmentRules.availablePoints(4, unlocked) == 3, "spending 1 pt at rank 4 leaves 3 pts")
assert(CityDevelopmentRules.canUnlock("transit_rail_logistics", 4, unlocked), "tier-2 unlocked after prereq + points")
unlocked.transit_rail_logistics = true

local eff = CityDevelopmentRules.aggregateEffects(unlocked, {
	free_public_transit = true,
	recycling_mandate = true,
	small_business_boost = true,
})
assert(eff.ticketRevMult == 0, "Free Public Transit removes ticket fares")
assert(eff.happinessDelta == 2 + 5 + 4, "happiness bonuses stack across nodes and policies")
assert(eff.upkeepFlat == 25 + 35, "flat policy upkeep sums cleanly")
assert(eff.wasteGenMult < 0.85, "recycling mandate lowers waste generation")
assert(eff.comTaxMult > 1.05, "small business policy boosts commercial tax")
assert(eff.tradeCapMult > 1.15, "rail logistics boosts trade capacity")

-- 4. Seasonal & Policy CityPulse posts
local winterPulse = CityPulseRules.generateFeed({
	population = 120,
	happiness = 72,
	seasonId = "Winter",
	temperatureC = -2,
	freeTransit = true,
	unlockedDevCount = 2,
}, 6)
local sawFreeTransit, sawWinter = false, false
for _, p in winterPulse do
	if p.tag == "#FreeTransit" then
		sawFreeTransit = true
	elseif p.tag == "#Winter" then
		sawWinter = true
	end
end
assert(sawFreeTransit and sawWinter, "CityPulse surfaces seasonal & policy reactions")

-- 5. SaveValidator round-trip & legacy migration for additive v4 fields
local shared = {}
for _, name in
	{
		"Types",
		"Config",
		"SaveConfig",
		"LocalEconomyRules",
		"JunctionRules",
		"ReleaseConfig",
		"UtilityConfig",
		"LargeBuildingRules",
		"EmergencyBondRules",
		"RailSaveRules",
		"ServiceUpgradeRules",
		"CityDevelopmentRules",
		"SaveValidator",
	}
do
	local source = fs.readFile("src/shared/" .. name .. ".luau")
	shared[name] = luau.load(source, {
		debugName = name,
		injectGlobals = true,
		environment = {
			script = { Parent = shared },
			require = function(module)
				return assert(module)
			end,
			UDim2 = roblox.UDim2,
			Color3 = roblox.Color3,
			Vector3 = roblox.Vector3,
			Vector2 = roblox.Vector2,
			Enum = roblox.Enum,
		},
	})()
end

local validator = shared.SaveValidator
local sample = validator.createEmpty(12345, "Skyline Test")
sample.services.civic = {
	{
		id = "svc1",
		kind = "FireStation",
		x = 10,
		z = 10,
		upgrades = { "fire_extra_garage", "invalid_upgrade_id", "fire_watchtower", "fire_extra_garage" },
	},
}
sample.economyPolicy = {
	specialization = "Balanced",
	cityPolicies = { free_public_transit = true, bogus_policy = true },
	unlockedNodes = { "transit_priority", "bogus_node", "transit_priority" },
	grantedRank = 4,
}
local validated, issues = validator.validate(sample)
assert(validated ~= nil, "CS2 save blob must validate cleanly: " .. table.concat(issues or {}, "; "))
assert(
	#validated.services.civic == 1 and #validated.services.civic[1].upgrades == 2,
	"civic upgrades deduplicated & filtered"
)
assert(validated.economyPolicy.cityPolicies.free_public_transit == true)
assert(validated.economyPolicy.cityPolicies.bogus_policy == nil)
assert(#validated.economyPolicy.unlockedNodes == 1 and validated.economyPolicy.unlockedNodes[1] == "transit_priority")
assert(validated.economyPolicy.grantedRank == 4)

-- Legacy blob missing new optional fields migrates cleanly at schema v4
local legacy = validator.createEmpty(12345, "Legacy City")
local legacyOk = validator.validate(legacy)
assert(legacyOk and legacyOk.schemaVersion == 4 and legacyOk.economyPolicy.cityPolicies == nil)

-- 6. Expanded tech tree (16 nodes / 4 tiers), 13 policies, and seasonal events
local SeasonalEventRules = require("../src/shared/SeasonalEventRules")
assert(#CityDevelopmentRules.NODES == 16 and #CityDevelopmentRules.POLICIES == 13, "expanded catalog sizes")
assert(CityDevelopmentRules.getPolicy("heavy_traffic_ban").upkeepFlat == 20)
local branchCosts: { [string]: number } = {}
for _, node in CityDevelopmentRules.NODES do
	branchCosts[node.branch] = (branchCosts[node.branch] or 0) + node.costPoints
	for _, req in node.requires do
		assert(CityDevelopmentRules.getNode(req) ~= nil, node.id .. " has a valid prerequisite")
	end
end
local maxTotal = CityDevelopmentRules.totalPointsForLevel(10)
local allCost = 0
for _, node in CityDevelopmentRules.NODES do
	allCost += node.costPoints
end
assert(allCost > maxTotal, "full 16-node tree offers strategic branch specialization tradeoffs")
for branch, cost in branchCosts do
	assert(cost <= maxTotal, branch .. " branch 4-tier path fits within rank 10 budget")
end

local tier4Unlocked = {
	transit_priority = true,
	transit_rail_logistics = true,
	transit_signal_priority = true,
	transit_bullet_corridor = true,
	util_smart_grid = true,
	util_water_reclaim = true,
	util_microgrid = true,
	util_geothermal_grid = true,
	svc_dispatch_net = true,
	svc_higher_ed = true,
	svc_community_care = true,
	svc_smart_emergency = true,
	eco_small_biz = true,
	eco_green_industry = true,
	eco_innovation_hub = true,
	eco_financial_district = true,
}
local deepEff = CityDevelopmentRules.aggregateEffects(tier4Unlocked, {
	parks_recreation = true,
	industrial_automation = true,
	telecommute_incentive = true,
	tourism_campaign = true,
})
assert(deepEff.upkeepFlat == 15 + 40 + 35 and deepEff.upkeepPerRes == 1, "new policy upkeep sums")
assert(deepEff.educationBonus >= 18 and deepEff.serviceRadiusBonus >= 5, "tier-4 services capstone stacks")
assert(deepEff.tradeCapMult > 1.35 and deepEff.utilityMaintMult < 0.7, "tier-4 transit/utility capstones apply")
assert(
	deepEff.comTaxMult > 1.3 and deepEff.demandComBonus >= 18 and deepEff.demandResBonus >= 4,
	"tier-4 eco + policies boost RCI"
)

assert(SeasonalEventRules.pick("Summer", 0.0).id == "Heatwave", "summer can roll heatwave")
assert(SeasonalEventRules.pick("Winter", 0.0).id == "ColdSnap", "winter can roll cold snap")
assert(SeasonalEventRules.EVENTS.Earthquake.happinessDelta < 0, "earthquake reduces city happiness")
assert(SeasonalEventRules.EVENTS.SpringFestival.happinessDelta > 0, "spring festival lifts happiness")
assert(SeasonalEventRules.EVENTS.AutumnHarvestFair.happinessDelta > 0, "autumn fair lifts happiness")
assert(SeasonalEventRules.EVENTS.HeavySnowstorm.happinessDelta < 0, "blizzard advisory lowers happiness")
assert(SeasonalEventRules.EVENTS.TechBoom.happinessDelta > 0, "tech boom lifts happiness")
do
	local springSet = {}
	for _, id in SeasonalEventRules.eligible("Spring") do
		springSet[id] = true
	end
	assert(
		springSet.SpringFestival and springSet.TechBoom and springSet.Blackout and not springSet.HeavySnowstorm,
		"Spring eligible events match season"
	)
	local winterSet = {}
	for _, id in SeasonalEventRules.eligible("Winter") do
		winterSet[id] = true
	end
	assert(winterSet.ColdSnap and winterSet.HeavySnowstorm and not winterSet.SpringFestival, "Winter includes blizzard")
end
assert(SeasonalEventRules.pick("Spring", 0.99) == nil, "no event on a high roll")

-- Live event CityPulse reactions (#CityEvent and #CityAlert)
local festPulse = CityPulseRules.generateFeed({
	population = 180,
	happiness = 72,
	activeEvent = "Spring Blossom Festival",
}, 6)
local sawFest = false
for _, p in festPulse do
	if p.tag == "#CityEvent" and p.mood == "positive" then
		sawFest = true
	end
end
assert(sawFest, "CityPulse reacts positively to festivals/fairs/booms")

local alertPulse = CityPulseRules.generateFeed({
	population = 180,
	happiness = 58,
	activeEvent = "Blizzard Advisory",
}, 6)
assert(
	#alertPulse >= 1 and alertPulse[1].tag == "#CityAlert" and alertPulse[1].mood == "warning",
	"CityPulse surfaces active hazard alert first"
)

-- 7. DemandService Land Value & Public Transit RCI synergy
local demandShared = {
	CityDemandRules = require("../src/shared/CityDemandRules"),
	Types = shared.Types,
	Config = shared.Config,
	EconomyConfig = luau.load(fs.readFile("src/shared/EconomyConfig.luau"), {
		debugName = "EconomyConfig",
		injectGlobals = true,
		environment = {
			script = { Parent = { Config = shared.Config } },
			require = assert,
			Color3 = roblox.Color3,
			Vector3 = roblox.Vector3,
		},
	})(),
	SimulationConfig = luau.load(fs.readFile("src/shared/SimulationConfig.luau"), {
		debugName = "SimulationConfig",
		injectGlobals = true,
		environment = {
			script = { Parent = { PlayerScaleRules = require("../src/shared/PlayerScaleRules") } },
			require = assert,
			Color3 = roblox.Color3,
			Vector3 = roblox.Vector3,
		},
	})(),
	Log = { debug = function() end },
}
local demandEnv = table.clone(roblox)
demandEnv.script = { Parent = demandShared }
demandEnv.require = assert
demandEnv.game = {
	GetService = function()
		return { Shared = demandShared }
	end,
}
local DemandService = luau.load(fs.readFile("src/server/Services/DemandService.luau"), {
	debugName = "DemandService",
	injectGlobals = true,
	environment = demandEnv,
})()
DemandService.init()
local sampleAgg = {
	population = 100,
	residentialCapacity = 105,
	residentialOccupied = 100,
	residentialVacant = 5,
	commercialJobCapacity = 40,
	commercialJobsFilled = 35,
	industrialJobCapacity = 40,
	industrialJobsFilled = 35,
	totalJobCapacity = 80,
	totalJobsFilled = 70,
	availableWorkers = 70,
	unemployment = 0,
	vacantJobs = 10,
	buildingCount = 12,
	roadAccessShare = 1,
}
local baseDemand = DemandService.compute(sampleAgg, 70, { residential = 9, commercial = 9, industrial = 9 }, {
	avgLandValue = 45,
	activeTransitRoutes = 0,
})
DemandService.init()
local synergyDemand = DemandService.compute(sampleAgg, 70, { residential = 9, commercial = 9, industrial = 9 }, {
	avgLandValue = 90,
	activeTransitRoutes = 4,
})
assert(
	synergyDemand.residential >= baseDemand.residential
		and synergyDemand.commercial >= baseDemand.commercial
		and synergyDemand.industrial >= baseDemand.industrial,
	"high land value and active transit boost R/C/I demand"
)
local synergyFactors = DemandService.getFactors()
local hasLv, hasTransit = false, false
for _, f in synergyFactors.commercial do
	if f.label == "Land value" and f.delta > 0 then
		hasLv = true
	elseif f.label == "Public transit" and f.delta > 0 then
		hasTransit = true
	end
end
assert(hasLv and hasTransit, "DemandService exposes positive Land value & Public transit breakdown factors")

DemandService.init()
local low = DemandService.compute(sampleAgg, 70, { residential = 0, commercial = 0, industrial = 0 })
DemandService.init()
local high = DemandService.compute(sampleAgg, 70, { residential = 20, commercial = 20, industrial = 20 })
for zone, score in low do
	assert(score > high[zone], "Taxes affect simulated growth for " .. zone)
end

-- 8. Expanded building variety (10 looks per zone)
local configMod = shared.Config
local buildingDefs = luau.load(fs.readFile("src/shared/BuildingDefs.luau"), {
	debugName = "BuildingDefs",
	injectGlobals = true,
	environment = {
		script = { Parent = { Config = configMod, Types = shared.Types } },
		require = function(module)
			return assert(module)
		end,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
	},
})()
assert(buildingDefs.VARIANT_COUNT == 10, "expanded building variants")
for _, z in { "Residential", "Commercial", "Industrial" } do
	assert(#buildingDefs.FAMILIES[z].displayNames == 10, z .. " has 10 display names")
	assert(#buildingDefs.PALETTE_SHIFTS[z] == 10, z .. " has 10 architectural colors")
end

-- 9. HappinessService Education & positive seasonal event factors
local HappinessService = luau.load(fs.readFile("src/server/Services/HappinessService.luau"), {
	debugName = "HappinessService",
	injectGlobals = true,
	environment = demandEnv,
})()
HappinessService.init()
sampleAgg.avgLandValue = 65
sampleAgg.abandonedCount = 0
local baseHappy = HappinessService.compute(sampleAgg, { residential = 9, commercial = 9, industrial = 9 }, 0, {}, {
	educationLevel = 20,
	weatherHappinessDelta = 0,
})
HappinessService.init()
local boostedHappy = HappinessService.compute(sampleAgg, { residential = 9, commercial = 9, industrial = 9 }, 0, {}, {
	educationLevel = 88,
	weatherHappinessDelta = 5,
	activeEvent = "Spring Blossom Festival",
	cleanliness = 85,
	crimeRisk = 40,
})
assert(boostedHappy > baseHappy, "strong education and festival event raise happiness")
local sawEduReason, sawEventReason = false, false
for _, r in HappinessService.getReasons() do
	if string.find(r, "Strong schools", 1, true) then
		sawEduReason = true
	elseif string.find(r, "Spring Blossom Festival boosting city morale", 1, true) then
		sawEventReason = true
	end
end
assert(sawEduReason and sawEventReason, "HappinessService records education and active festival reasons")
local sawEduFactor, sawCleanFactor, sawCrimeFactor, sawCombinedEnv = false, false, false, false
for _, f in HappinessService.getFactors() do
	if f.label == "Education" and f.delta > 0 then
		sawEduFactor = true
	elseif f.label == "Cleanliness" and f.delta > 0 then
		sawCleanFactor = true
	elseif f.label == "Crime" and f.delta < 0 then
		sawCrimeFactor = true
	elseif f.label == "Environment" then
		sawCombinedEnv = true
	end
end
assert(sawEduFactor, "HappinessService exposes positive Education breakdown factor")
assert(
	sawCleanFactor and sawCrimeFactor and not sawCombinedEnv,
	"HappinessService separates Cleanliness and Crime breakdown factors"
)

print(
	"CitySkylines2Mechanics: upgrades, 4 seasons, dev tree, policies, pulse, events, buildings, happiness, and save persistence passed"
)
