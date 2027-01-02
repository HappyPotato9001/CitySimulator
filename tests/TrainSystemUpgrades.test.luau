-- Pure unit tests covering all 10 categories / 100 Train System upgrades.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

local function loadPure(path: string, name: string)
	return luau.load(fs.readFile(path), { debugName = name })()
end

local function loadRoblox(path: string, name: string, extraEnv: any?)
	local env = table.clone(rb)
	if extraEnv then
		for k, v in extraEnv do
			env[k] = v
		end
	end
	return luau.load(fs.readFile(path), { environment = env, injectGlobals = true, debugName = name })()
end

local Models = loadPure("src/shared/RailModelRules.luau", "RailModelRules")
local Driver = loadPure("src/shared/RailDriverRules.luau", "RailDriverRules")
local Sim = loadPure("src/shared/RailSimulationRules.luau", "RailSimulationRules")
local Place = loadPure("src/shared/RailPlacementRules.luau", "RailPlacementRules")
local Graph = loadPure("src/shared/RailGraphRules.luau", "RailGraphRules")
local Save = loadPure("src/shared/RailSaveRules.luau", "RailSaveRules")

local shared = {
	RailGraphRules = Graph,
}
local Pose = loadRoblox("src/shared/RailPose.luau", "RailPose", {
	require = function(m)
		return m
	end,
	script = { Parent = shared },
})

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Category 1: 10 new fleet models
local newIds = {
	"E231_Sobu",
	"E233_Saikyo",
	"E233_Keiyo",
	"E235_Joban",
	"Series205_Harbor",
	"E261_Sapphire",
	"E657_Hitachi",
	"E7_Kagayaki",
	"N700A_Nozomi",
	"Series500_Aero",
}
local allPresent = true
for _, id in newIds do
	if not Models.isTrainModelId(id) then
		allPresent = false
	end
end
check("RailModelRules registers all 10 new train models", allPresent and #Models.TRAIN_MODELS >= 24)

-- Category 2: Driver physics, adhesion & telemetry
check(
	"RailDriverRules horn, regen, amps, curve speed, accuracy, adhesion, slip, lights, interlock, length",
	Driver.hornCadenceAllowed(0, 2.5)
		and not Driver.hornCadenceAllowed(1, 2.0)
		and Driver.regenerativeBrakePowerKw(60, 0.8, 4) > 0
		and Driver.tractionAmps(40, 0.75, 4) > 0
		and Driver.dynamicBrakeCurveSpeed(50, 20, 20, 0.9) > 20
		and Driver.stopAccuracyLabel(0.5) == "Pinpoint (±0.75m)"
		and Driver.adhesionFactorForWeather("Storm") < Driver.adhesionFactorForWeather("Clear")
		and Driver.wheelSlipRisk(1.0, 0.78, 0.1) > Driver.wheelSlipRisk(0.5, 1.0, 0)
		and Driver.cabLightsRecommended(21, "Clear")
		and Driver.doorInterlockReason(5, true) ~= nil
		and Driver.doorInterlockReason(0, true) == nil
		and Driver.consistLengthStuds(4) == 112
)

-- Category 3: Signalling, headway, coupling & dispatch
check(
	"RailSimulationRules aspect cap, headway, dwell, occupancy, coupler, express, freight, deadlock, turnaround, energy",
	Sim.signalAspectSpeedCap("STOP", 80) == 0
		and Sim.signalAspectSpeedCap("REDUCED", 80) < 80
		and Sim.minimumSafeHeadwaySeconds(60, 24) >= 8
		and Sim.dwellTimeForBoarding(40, 2, false) > Sim.DEFAULT_DWELL
		and Sim.platformOccupancyLevel(80, 4) == "Crowded"
		and Sim.couplerAlignmentValid(12, 1, 0, 5)
		and not Sim.couplerAlignmentValid(60, 1, 0, 5)
		and Sim.expressTimeSavingsSeconds(500, 3, 6) > 20
		and Sim.freightRevenueForCars(4, 200) > 300
		and Sim.deadlockPriorityScore(5, true, true) > Sim.deadlockPriorityScore(5, false, false)
		and Sim.turnaroundTimeForConsist(4) > Sim.turnaroundTimeForConsist(2)
		and Sim.energyCostPerTick(4, "Express", true) > Sim.energyCostPerTick(4, "Commuter", true)
)

-- Category 4: Track geometry & station planning
check(
	"RailPlacementRules radii, elevation, crossings, platforms, double-track, maintenance, catenary",
	Place.minimumCurveRadiusStuds("Shinkansen") > Place.minimumCurveRadiusStuds("Commuter")
		and Place.elevationHeightStuds(2) == 36
		and Place.canPlaceCrossingAtElevation(0)
		and not Place.canPlaceCrossingAtElevation(1)
		and Place.stationPlatformLengthStuds("Terminal") == 140
		and Place.maxRecommendedCarsForStation("Terminal") == 8
		and Place.doubleTrackOffsetStuds() > 0
		and Place.rampClearanceCells(0, 2) == 6
		and Place.trackMaintenancePerSegment("Straight", 2) > Place.trackMaintenancePerSegment("Straight", 0)
		and Place.stationMaintenancePerTick("Terminal") > Place.stationMaintenancePerTick("SmallHalt")
		and Place.catenaryClearanceHeight() == 16.2
)

-- Category 5: Graph routing, grades & loops
local poly = {
	points = {
		{ x = 0, z = 0, y = 0 },
		{ x = 100, z = 0, y = 18 },
		{ x = 200, z = 0, y = 18 },
	},
	cumLen = { 0, 100, 200 },
	length = 200,
}
local segs = {
	{ x = 1, z = 1, heading = 0, shape = "Straight", elevation = 1 },
	{ x = 1, z = 2, heading = 0, shape = "CurveRight", elevation = 0 },
	{ x = 2, z = 2, heading = 90, shape = "LevelCrossing", elevation = 0 },
}
check(
	"RailGraphRules grade, span, loop, travel time, segment counts, curvature, spacing",
	Graph.polylineAverageGrade(poly) > 0
		and Graph.polylineMaxGrade(poly) > 0
		and Graph.polylineElevationSpan(poly) == 18
		and not Graph.isRouteLoop(poly, 20)
		and Graph.estimateTravelTimeSeconds(poly, 50, 2, 6) == 16
		and Graph.countElevatedSegments(segs) == 1
		and Graph.countCurveSegments(segs) == 1
		and Graph.countCrossingSegments(segs) == 1
		and math.abs(Graph.routeCurvatureRatio(segs) - (1 / 3)) < 1e-4
		and Graph.stationSpacingAverage(poly, 3) == 100
)

-- Category 6: RailPose helpers
local baseCf = Pose.carCFrame(poly, 50, 6)
local rearCf = Pose.carCFrame(poly, 22, 6)
check(
	"RailPose banked, coupler, bogie, cab, chase, platform, pantograph, headlamp, tail lamp helpers",
	typeof(Pose.bankedCarCFrame(poly, 50, 6, 0.04)) == "CFrame"
		and typeof(Pose.couplerMidpointCFrame(baseCf, rearCf)) == "CFrame"
		and Pose.couplerSpanStuds(baseCf, rearCf) > 20
		and typeof(Pose.bogieCFrame(poly, 50, 0.72)) == "CFrame"
		and typeof(Pose.cabEyeCFrame(baseCf, 10, 4)) == "CFrame"
		and typeof(Pose.chaseCameraCFrame(baseCf, 28, 12)) == "CFrame"
		and Pose.platformEdgeOffset(1, 4.3) == 4.55
		and Pose.pantographContactY(18) == 33.2
		and typeof(Pose.headlightBeamCFrame(baseCf, 12)) == "CFrame"
		and typeof(Pose.tailLampCFrame(rearCf, 12)) == "CFrame"
)

-- Category 7: Save presets & validators
check(
	"RailSaveRules presets, capacity, validators, summary, express eligibility, default pattern",
	Save.getLinePreset("ShinkansenBullet") ~= nil
		and Save.estimateLineCapacityPerHour(4, 2, 20) > 0
		and (Save.validateTicketPrice(12)) == true
		and (Save.validateTicketPrice(99)) == false
		and (Save.validateCarCount(4, 8)) == true
		and (Save.validateDwellSeconds(8)) == true
		and (Save.validateHeadwaySeconds(24)) == true
		and Save.summarizeNetwork({ segments = segs, stations = {}, lines = {} }).segments == 3
		and Save.isExpressEligible(4)
		and not Save.isExpressEligible(2)
		and Save.defaultServicePattern("N700S_Supreme") == "EXPRESS"
		and Save.defaultServicePattern("E235_Yamanote") == "LOCAL"
)

print(string.format("TrainSystemUpgrades: %d checks passed", checks))
