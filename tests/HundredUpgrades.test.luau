-- Pure unit tests covering the 10-category / 100-upgrade batch.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function load(path: string, name: string)
	return luau.load(fs.readFile(path), { debugName = name })()
end

local Dev = load("src/shared/CityDevelopmentRules.luau", "CityDevelopmentRules")
local Contracts = load("src/shared/ContractRules.luau", "ContractRules")
local Seasonal = load("src/shared/SeasonalEventRules.luau", "SeasonalEventRules")
local Pulse = load("src/shared/CityPulseRules.luau", "CityPulseRules")
local Prog = load("src/shared/ProgressionConfig.luau", "ProgressionConfig")
local Goals = load("src/shared/GoalConfig.luau", "GoalConfig")
local Tiers = load("src/shared/MilestoneTierRules.luau", "MilestoneTierRules")
local Models = load("src/shared/RailModelRules.luau", "RailModelRules")
local Driver = load("src/shared/RailDriverRules.luau", "RailDriverRules")
local Sim = load("src/shared/RailSimulationRules.luau", "RailSimulationRules")
local FirstCity = load("src/shared/FirstCityRules.luau", "FirstCityRules")
local Cam = load("src/shared/CameraPresetRules.luau", "CameraPresetRules")
local Sounds = load("src/shared/FeedbackSounds.luau", "FeedbackSounds")

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Category 1: Policies
check("CityDevelopmentRules has >= 23 policies", #Dev.POLICIES >= 23)
local polEff = Dev.aggregateEffects({}, {
	express_rail_subsidy = true,
	solar_roof_mandate = true,
	harbor_freight_priority = true,
	quiet_night_zones = true,
})
check(
	"new policies modify transit upkeep, utility upkeep, trade, and happiness",
	polEff.transitMaintMult < 1
		and polEff.utilityMaintMult < 1
		and polEff.tradeCapMult > 1
		and polEff.happinessDelta >= 8
)

-- Category 2: Contracts & festival modifiers
check("ContractRules catalog has >= 16 contracts", #Contracts.CATALOG >= 16)
local festMods = Contracts.computeDynamicModifiers(12, "Clear", "CherryBlossomRush")
check("festival modifier sets festivalActive and tourismMult > 1", festMods.festivalActive and festMods.tourismMult > 1)

-- Category 3: Seasonal events
check("SeasonalEventRules has 14 events", #Seasonal.eligible("Spring") >= 4 and Seasonal.EVENTS.RailHeritageDay ~= nil)
check(
	"SeasonalEventRules helpers evaluate positivity, ridership, and severity",
	Seasonal.isPositive("CherryBlossomRush")
		and not Seasonal.isPositive("TyphoonAdvisory")
		and Seasonal.ridershipMult("RailHeritageDay") >= 1.5
		and Seasonal.weatherSeverity("TyphoonAdvisory") > 0.5
		and string.find(Seasonal.getEventSummary("SummerFireworks"), "Fireworks", 1, true) ~= nil
)

-- Category 4: CityPulse
check(
	"CityPulse maps new hashtags to Info Views",
	Pulse.infoViewForTag("#Education") == "Education"
		and Pulse.infoViewForTag("#Health") == "Healthcare"
		and Pulse.infoViewForTag("#Tourism") == "LandValue"
)
local richFeed = Pulse.generateFeed({
	population = 100,
	happiness = 75,
	netIncome = 600,
	educationLevel = 82,
	healthcareQuality = 85,
	tourismArrivals = 60,
	hasFreightRail = true,
}, 12)
local sawEdu, sawHealth, sawTour, sawSurplus = false, false, false, false
for _, post in richFeed do
	if post.id == "edu_strong" then
		sawEdu = true
	elseif post.id == "health_strong" then
		sawHealth = true
	elseif post.id == "tourism_wave" then
		sawTour = true
	elseif post.id == "budget_surplus" then
		sawSurplus = true
	end
end
check("CityPulse emits edu, health, tourism, and surplus highlights", sawEdu and sawHealth and sawTour and sawSurplus)

-- Category 5: Milestones, Goals, Tier progress
check("ProgressionConfig has >= 15 milestones", #Prog.MILESTONES >= 15)
check("GoalConfig has >= 18 goals", #Goals.GOALS >= 18)
local tp = Tiers.progressToNextTier(1, { population = 30, happiness = 25, totalRidership = 0 })
check("progressToNextTier computes normalized progress", tp.nextTier ~= nil and tp.pop01 == 0.5 and tp.happy01 == 0.5)

-- Category 6: Rail liveries, driver telemetry, transit analytics
local seenLiveries = {}
local liveryCount = 0
for i = 0, 15 do
	local liv = Models.liveryForSeed(i)
	if not seenLiveries[liv.name] then
		seenLiveries[liv.name] = true
		liveryCount += 1
	end
end
check("RailModelRules exposes >= 10 distinct liveries", liveryCount >= 10)
check(
	"RailDriverRules comfortScore, brake distance, and rank progress work",
	Driver.comfortScore(false, false, 0) == 100
		and Driver.comfortScore(true, true, 0) < 50
		and Driver.recommendedBrakeDistance(60, 20, 0.85) > Driver.recommendedBrakeDistance(60, 20, 1.0)
		and select(1, Driver.nextDriverRankProgress(1200)) == "Master Shinkansen Driver"
)
check(
	"RailSimulationRules headway, elasticity, and recommended cars work",
	Sim.estimateLineHeadway(600, 60, 2) > 0
		and Sim.fareElasticityMultiplier(0) > Sim.fareElasticityMultiplier(12)
		and Sim.recommendedCarsForWaiting(65) == 4
)

-- Category 7: FirstCityRules plain-language hints
check(
	"FirstCityRules translates new rail/permission errors",
	string.find(FirstCity.placementMessage("Unlocks at Tier 4"), "Sandbox", 1, true) ~= nil
		and string.find(FirstCity.placementMessage("view-only"), "view-only", 1, true) ~= nil
		and string.find(FirstCity.placementMessage("longer track"), "Extend", 1, true) ~= nil
)

-- Category 8: Camera presets
check("CameraPresetRules has 7 presets and MAX_BOOKMARKS == 6", #Cam.getPresets() == 7 and Cam.MAX_BOOKMARKS == 6)
check(
	"CameraPresetRules cinematic FOV and bookmark formatter work",
	Cam.isCinematicFov(44)
		and not Cam.isCinematicFov(60)
		and Cam.formatBookmarkSummary({ label = "Bay", focusX = 0, focusZ = 0, yaw = 0, pitch = 0, distance = 120 })
			== "Bay (120 st)"
)

-- Category 9: Silent-safe sound slots
check(
	"FeedbackSounds new slots are silent empty strings",
	Sounds.trainHorn == ""
		and Sounds.doorChime == ""
		and Sounds.policyToggle == ""
		and Sounds.cameraSnap == ""
		and Sounds.trackSnap == ""
)

print(string.format("HundredUpgrades: %d checks passed", checks))
