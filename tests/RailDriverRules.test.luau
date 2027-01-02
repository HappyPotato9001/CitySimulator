-- Pure unit tests for RailDriverRules: control validation, interlocks,
-- brake dominance, 1s deadman auto-brake, and boarding capacity.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/RailDriverRules.luau"), { debugName = "RailDriverRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Control validation
check("valid control accepted", (Rules.validateControl(1, 0, 0.5, 0, false, true, false)))
check("stale sequence rejected", not Rules.validateControl(5, 5, 0.5, 0, false, true, false))
check("NaN throttle rejected", not Rules.validateControl(2, 1, 0 / 0, 0, false, true, false))
check("out-of-range brake rejected", not Rules.validateControl(2, 1, 0, 1.5, false, true, false))
check("non-boolean flag rejected", not Rules.validateControl(2, 1, 0, 0, "yes", true, false))

-- Speed & safety interlocks
check("throttle accelerates", Rules.resolveEffectiveSpeed(0, 1, 0, 0.25, false, false, 0) == 1)
check("brake dominates throttle", Rules.resolveEffectiveSpeed(10, 1, 1, 0.25, false, false, 0) == 8)
check("red signal forces service brake", Rules.resolveEffectiveSpeed(10, 1, 0, 0.25, true, false, 0) == 8)
check("open doors force service brake", Rules.resolveEffectiveSpeed(10, 1, 0, 0.25, false, true, 0) == 8)
check("deadman timeout >= 1s applies brake", Rules.resolveEffectiveSpeed(10, 1, 0, 0.25, false, false, 1.0) == 8)

-- Boarding & door interlocks
check("canOpenDoors only when stopped at berth", Rules.canOpenDoors(0, true) and not Rules.canOpenDoors(5, true))
check("canBoard succeeds when doors open, stopped, under cap", (Rules.canBoard(true, 0, 3)))
check("canBoard rejects when car is full (4)", not Rules.canBoard(true, 0, 4))
check("canBoard rejects when moving", not Rules.canBoard(true, 2, 0))
local negOk, negMsg = Rules.canBoard(true, -5, 0)
check("canBoard rejects negative speed", not negOk and negMsg == "Train must be stopped to board")
check("canBoard rejects when doors closed", not Rules.canBoard(false, 0, 0))

-- Master Controller notch & speedometer helpers (One-Handle Mascon EB=-8 .. B7..B1 .. N=0 .. P1..P4)
local tEB, bEB, lEB = Rules.notchToControls(-8)
check("notch -8 maps to EB full brake", tEB == 0 and bEB == 1 and lEB == "EB")
local tB7, bB7, lB7 = Rules.notchToControls(-7)
local tB1, bB1, lB1 = Rules.notchToControls(-1)
check("service brakes B1..B7 scale monotonically", lB7 == "B7" and lB1 == "B1" and bB7 > bB1 and bB1 > 0)
local tN, bN, lN = Rules.notchToControls(0)
check("notch 0 maps to Neutral", tN == 0 and bN == 0 and lN == "N")
local tP4, bP4, lP4 = Rules.notchToControls(4)
check("notch +4 maps to P4 full throttle", tP4 == 1 and bP4 == 0 and lP4 == "P4")
local tNan, bNan, lNan = Rules.notchToControls(0 / 0)
check("NaN notch safely clamps to N", tNan == 0 and bNan == 0 and lNan == "N")
check(
	"stepMascon supports standard and inverted handles",
	Rules.stepMascon(0, 1, false) == 1 and Rules.stepMascon(0, 1, true) == -1
)
check(
	"speedToKmh converts 1:1 stud speeds to realistic km/h (1.55x)",
	Rules.speedToKmh(16) == 25
		and Rules.speedToKmh(52) == 81
		and Rules.speedToKmh(128) == 198
		and Rules.speedToKmh(0 / 0) == 0
)

-- Reverser zero-speed interlock & optional validateControl args
check(
	"validateControl accepts optional reverser and emergency flags",
	Rules.validateControl(2, 1, 0.5, 0, false, true, false, -1, false)
		and not Rules.validateControl(3, 1, 0.5, 0, false, true, false, 2, false)
)
local revMov, okMov = Rules.resolveReverser(1, -1, 4.0)
check("reverser locked while train is moving", revMov == 1 and not okMov)
local revStop, okStop = Rules.resolveReverser(1, -1, 0.02)
check("reverser switches cleanly when stopped", revStop == -1 and okStop)

-- Heavy-rail momentum, coasting resistance, EB override, ATP, and deadman
local spdAcc = Rules.stepTrainPhysics(0, 1.0, 0, 0.25, {})
local spdCoast = Rules.stepTrainPhysics(10, 0, 0, 0.25, {})
check(
	"power notch accelerates and coasting carries momentum with mild drag",
	spdAcc > 0 and spdAcc < 1.1 and spdCoast > 9.7 and spdCoast < 10
)
local spdEB, ebLatched = Rules.stepTrainPhysics(10, 1.0, 0, 0.25, { emergencyRequested = true })
check(
	"emergency brake decelerates at 1.6x service brake and overrides throttle",
	ebLatched and math.abs(spdEB - (10 - Rules.EMERGENCY_BRAKE * 0.25)) < 1e-4
)
local _, ebStill = Rules.stepTrainPhysics(0.1, 0, 1.0, 0.25, { emergencyLatched = true })
local spdEBRel, ebRel = Rules.stepTrainPhysics(0.02, 0, 0, 0.25, { emergencyLatched = true })
check("EB stays latched under brake and releases in Neutral once stopped", ebStill and spdEBRel == 0 and not ebRel)

local spdRed, _, atpRed = Rules.stepTrainPhysics(12, 1.0, 0, 0.25, { signalAspect = "RED" })
local spdYel, _, atpYel = Rules.stepTrainPhysics(14, 1.0, 0, 0.25, { signalAspect = "YELLOW" })
local spdReduced, _, atpReduced = Rules.stepTrainPhysics(20, 1.0, 0, 0.25, { signalAspect = "REDUCED" })
check(
	"ATP enforces RED stop, YELLOW (50%) and REDUCED (75%) speed steps",
	atpRed and spdRed < 12 and atpYel and spdYel < 14 and atpReduced and spdReduced >= 18 and spdReduced < 20
)

local spdDead, _, _, deadWarn = Rules.stepTrainPhysics(10, 1.0, 0, 0.25, { inputAge = 1.2 })
check("deadman timeout triggers warning and service brake", deadWarn and spdDead < 10)

local msgOk, isOk = Rules.stationStopFeedback(4, 2, 0)
local msgShort, isShort = Rules.stationStopFeedback(14, -14, 0)
local msgOver, isOver = Rules.stationStopFeedback(12, 12, 0)
check(
	"stationStopFeedback reports aligned, short, and overshot accurately",
	isOk
		and string.find(msgOk, "Aligned") ~= nil
		and not isShort
		and string.find(msgShort, "Short") ~= nil
		and not isOver
		and string.find(msgOver, "Overshot") ~= nil
)

local msgPerf, gPerf, dPerf = Rules.stopPositionGrade(1.2, 0)
local msgAln, gAln, dAln = Rules.stopPositionGrade(-4.5, 0)
local msgSh, gSh, dSh = Rules.stopPositionGrade(-10, 0)
local msgOv, gOv, dOv = Rules.stopPositionGrade(8, 0)
check(
	"stopPositionGrade distinguishes Perfect, Aligned, Short, and Overshot",
	gPerf == "Perfect"
		and dPerf
		and string.find(msgPerf, "Perfect") ~= nil
		and gAln == "Aligned"
		and dAln
		and string.find(msgAln, "Aligned") ~= nil
		and gSh == "Short"
		and not dSh
		and string.find(msgSh, "Short") ~= nil
		and gOv == "Overshot"
		and not dOv
		and string.find(msgOv, "Overshot") ~= nil
)

local expDriver = Rules.stepTrainPhysics(0, 1.0, 0, 0.2, { speedLimit = 52, accel = 10.5, brake = 13.0 })
local frtDriver = Rules.stepTrainPhysics(0, 1.0, 0, 0.2, { speedLimit = 14, accel = 2.8, brake = 5.5 })
check(
	"stepTrainPhysics honors per-type accel and speed limits under manual drive",
	expDriver > frtDriver * 3 and math.abs(expDriver - 10.5 * 0.2) < 1e-5 and math.abs(frtDriver - 2.8 * 0.2) < 1e-5
)

-- Grade-assisted/resisted braking and deadman EB latch interlock
local spdDown = Rules.stepTrainPhysics(20, 0, 1.0, 0.25, { gradeSlope = -0.5 })
local spdFlat = Rules.stepTrainPhysics(20, 0, 1.0, 0.25, { gradeSlope = 0 })
local spdUp = Rules.stepTrainPhysics(20, 0, 1.0, 0.25, { gradeSlope = 0.5 })
local _, _, atpDown = Rules.stepTrainPhysics(
	20,
	0,
	0,
	0.1,
	{ speedLimit = 30, signalAspect = "REDUCED", distToRed = 30, gradeSlope = -0.5 }
)
local _, _, atpUp = Rules.stepTrainPhysics(
	20,
	0,
	0,
	0.1,
	{ speedLimit = 30, signalAspect = "REDUCED", distToRed = 30, gradeSlope = 0.5 }
)
check(
	"braking on downhill grade retains more speed and triggers ATP stop earlier than uphill",
	spdDown > spdFlat and spdFlat > spdUp and atpDown and not atpUp
)

local _, ebHeldDeadman, _, deadmanFlag =
	Rules.stepTrainPhysics(0, 0, 0, 0.1, { emergencyLatched = true, inputAge = 2.0 })
local _, ebClearedActive = Rules.stepTrainPhysics(0, 0, 0, 0.1, { emergencyLatched = true, inputAge = 0.1 })
check(
	"EB remains latched while deadman timeout is active and releases once driver resumes input",
	deadmanFlag and ebHeldDeadman and not ebClearedActive
)

local nanSpd = Rules.stepTrainPhysics(10, 1, 0, 0 / 0)
local nanEff = Rules.resolveEffectiveSpeed(10, 1, 0, 0 / 0, false, false, 0)
check("NaN dt holds speed safely in stepTrainPhysics and resolveEffectiveSpeed", nanSpd == 10 and nanEff == 10)

-- ATO Cruise Control notch selection
check("computeAtoNotch accelerates when well below limit", Rules.computeAtoNotch(0, 40, 200) == 4)
check("computeAtoNotch coasts when matching speed limit", Rules.computeAtoNotch(40, 40, 200) == 0)
check("computeAtoNotch brakes when above speed limit without EB", Rules.computeAtoNotch(52, 40, 200) == -5)
check("computeAtoNotch decelerates approaching a station stop", Rules.computeAtoNotch(35, 56, 25) < 0)
check("computeAtoNotch guards NaN safely", Rules.computeAtoNotch(0 / 0, 40, 100) == 0)

-- Approach bar zones & labels
local appCruise = Rules.approachBarState(180, 30)
local appBrake = Rules.approachBarState(70, 35)
local appFinal = Rules.approachBarState(18.4, 10)
local appStop = Rules.approachBarState(1.2, 0)
check(
	"approachBarState classifies CRUISE, BRAKE, FINAL, and STOP zones accurately",
	appCruise.zone == "CRUISE"
		and appBrake.zone == "BRAKE"
		and appFinal.zone == "FINAL"
		and appFinal.label == "18.4m"
		and appStop.zone == "STOP"
		and appStop.label == "STOP"
)

-- Precision stop bonus & streak scaling
local b1, s1 = Rules.precisionStopBonus(100, "Perfect", 0)
local b2, s2 = Rules.precisionStopBonus(100, "Perfect", s1)
local bCap, sCap = Rules.precisionStopBonus(100, "Perfect", 8)
local bReset, sReset = Rules.precisionStopBonus(100, "Aligned", sCap)
check(
	"precisionStopBonus grants +25% up to +50% on consecutive Perfect stops and resets otherwise",
	b1 == 125 - 100 and s1 == 1 and b2 == 30 and s2 == 2 and bCap == 50 and sCap == 9 and bReset == 0 and sReset == 0
)

-- Driver rank & arrival scorecard grading
check(
	"driverRankForXp promotes through Trainee -> Conductor -> Express Engineer -> Master Shinkansen Driver",
	Rules.driverRankForXp(0) == "Trainee"
		and Rules.driverRankForXp(150) == "Conductor"
		and Rules.driverRankForXp(500) == "Express Engineer"
		and Rules.driverRankForXp(1200) == "Master Shinkansen Driver"
)

local clearCard = Rules.gradeStationArrival({
	berthErrorStuds = 0.4,
	berthGrade = "Perfect",
	hardBrakeUsed = false,
	emergencyUsed = false,
	onTime = true,
	hazardousWeather = false,
	weatherBonusMult = 1.0,
	baseFare = 100,
	streak = 0,
})
check(
	"gradeStationArrival awards smooth + on-time bonus and 80% city share",
	clearCard.smoothBraking
		and clearCard.onTime
		and not clearCard.weatherBonus
		and clearCard.cashBonus == 60
		and clearCard.cityShareBonus == 48
		and clearCard.driverXp == 60
		and clearCard.nextStreak == 1
)

local stormCard = Rules.gradeStationArrival({
	berthErrorStuds = 0.3,
	berthGrade = "Perfect",
	hardBrakeUsed = false,
	emergencyUsed = false,
	onTime = true,
	hazardousWeather = true,
	weatherBonusMult = 1.35,
	baseFare = 100,
	streak = 0,
})
check(
	"gradeStationArrival multiplies cash and XP in hazardous weather when smooth and on time",
	stormCard.weatherBonus and stormCard.cashBonus > clearCard.cashBonus and stormCard.driverXp > clearCard.driverXp
)

print(string.format("RailDriverRules: %d checks passed", checks))
