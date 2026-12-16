-- Pure unit tests for RailSimulationRules: stopping distance, kinematics,
-- block reservations, deadlock breaker, timetables, crossing states, and caps.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/RailSimulationRules.luau"), { debugName = "RailSimulationRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Stopping distance & caps
check("stoppingDistance(16) == 16", Rules.stoppingDistance(16) == 16)
check("stoppingDistance(0) == 0", Rules.stoppingDistance(0) == 0)
check("stoppingDistance(NaN) == 0", Rules.stoppingDistance(0 / 0) == 0)
check("train caps match budget", Rules.MAX_TRAINS_NORMAL == 6 and Rules.MAX_TRAINS_LOW == 2)

-- Full accel -> cruise -> station stop convergence without overshoot
local pos, speed, arrived = 0, 0, false
local peakSpeed = 0
for _ = 1, 200 do
	pos, speed, arrived = Rules.stepKinematics(pos, speed, 100, 0.1)
	if speed > peakSpeed then
		peakSpeed = speed
	end
	assert(pos <= 100.0001 and speed >= 0, "Kinematics overshot or went negative")
	if arrived then
		break
	end
end
check("reaches cruise speed", peakSpeed > 15.9 and peakSpeed <= Rules.CRUISE_SPEED)
check("converges cleanly to station berth", arrived and pos == 100 and speed == 0)

-- Monotonic deceleration curve (no accel/brake oscillation)
local bPos, bSpeed, bArrived = 70, 16, false
local increasingDuringBrake = false
local prevSpd = bSpeed
for _ = 1, 80 do
	bPos, bSpeed, bArrived = Rules.stepKinematics(bPos, bSpeed, 100, 0.1)
	if bPos >= 84 and bSpeed > prevSpd + 1e-4 then
		increasingDuringBrake = true
	end
	prevSpd = bSpeed
	if bArrived then
		break
	end
end
check("braking approach is monotonic with no inch-worm oscillation", not increasingDuringBrake and bArrived)

-- Rigidly coupled car distances & safe travel bounds prevent stacking and inch-worming
check("CAR_SPACING >= 27 exceeds combined PowerCar + TrailerCar half-lengths", Rules.CAR_SPACING >= 27)
local minLead, maxLead, fits100 = Rules.travelBounds(100)
local _, _, fitsShort = Rules.travelBounds(30)
check("travelBounds accepts 100-stud route and rejects 30-stud route", fits100 and not fitsShort)
check(
	"travelBounds reserves space for trailer and lead wheelbases",
	minLead == Rules.CAR_SPACING + Rules.TRAILER_HALF_WHEELBASE and maxLead == 100 - Rules.LEAD_HALF_WHEELBASE
)
local l0, c0 = Rules.coupledCarDistances(0, 100)
local lMid, cMid = Rules.coupledCarDistances(55, 100)
local lEnd, cEnd = Rules.coupledCarDistances(120, 100)
check(
	"coupledCarDistances clamps lead inside [minLead, maxLead] and maintains exact CAR_SPACING",
	l0 == minLead
		and lEnd == maxLead
		and (l0 - c0) == Rules.CAR_SPACING
		and (lMid - cMid) == Rules.CAR_SPACING
		and (lEnd - cEnd) == Rules.CAR_SPACING
)
local sweepOk = true
for d = 0, 110, 2 do
	local ld, td = Rules.coupledCarDistances(d, 100)
	if math.abs((ld - td) - Rules.CAR_SPACING) > 1e-6 or td < Rules.TRAILER_HALF_WHEELBASE or ld > maxLead then
		sweepOk = false
		break
	end
end
check("coupledCarDistances sweep across full route has zero stacking/inch-worming", sweepOk)

-- Atomic block reservation & release
local locks: { [string]: string } = {}
check("train A reserves B2 and B1 atomically", Rules.tryReserveBlocks(locks, "A", { "B2", "B1" }))
check("train B blocked on conflict (all-or-nothing)", not Rules.tryReserveBlocks(locks, "B", { "B3", "B1" }))
check("B3 stayed unreserved after failed reserve", locks.B3 == nil)
Rules.releaseBlocks(locks, "B", { "B1" })
check("other train cannot release A's lock", locks.B1 == "A")
Rules.releaseBlocks(locks, "A", { "B1" })
check("owner releases only specified block", locks.B1 == nil and locks.B2 == "A")

-- Deadlock breaker: single-pass, releases only unentered blocks of newest waiter
locks = { occA = "A", unA = "A", occB = "B", unB = "B" }
local victim = Rules.breakDeadlock({
	{ trainId = "A", waitedSeconds = 12, unenteredBlocks = { "unA" } },
	{ trainId = "B", waitedSeconds = 4, unenteredBlocks = { "unB" } },
}, locks)
check("deadlock breaker picks newest waiter", victim == "B")
check(
	"occupied blocks preserved; only victim unentered cleared",
	locks.occB == "B" and locks.unB == nil and locks.unA == "A"
)

-- Timetable pause/late behavior
check("on-time timetable honors headway", Rules.nextDepartureTime(10, 6, 30, 0) == 30)
check("late train gets next feasible departure without catching up", Rules.nextDepartureTime(50, 6, 30, 0) == 56)

-- Level crossing drain/hold transitions
check("crossing clear when no train", Rules.crossingState(false, true) == "Clear")
check("crossing drains road users before closing", Rules.crossingState(true, true) == "Draining")
check("crossing closes once road drained", Rules.crossingState(true, false) == "Closed")

-- Emergency brake, wheelset spin math, and curve bank limits
check("EMERGENCY_BRAKE is 1.6x service brake", math.abs(Rules.EMERGENCY_BRAKE - Rules.BRAKE * 1.6) < 1e-6)
check(
	"wheelSpinAngle scales linearly with distance and handles NaN",
	Rules.wheelSpinAngle(0) == 0
		and Rules.wheelSpinAngle(0 / 0) == 0
		and Rules.wheelSpinAngle(11) > Rules.wheelSpinAngle(5)
)
check("MAX_BANK_RAD matches 5 degrees", math.abs(Rules.MAX_BANK_RAD - math.rad(5)) < 1e-6)
check("DOOR_SLIDE_DURATION is 0.6s", math.abs(Rules.DOOR_SLIDE_DURATION - 0.6) < 1e-6)
local dProg = 0
for _ = 1, 6 do
	dProg = Rules.stepDoorProgress(dProg, true, 0.1)
end
check("stepDoorProgress reaches 1.0 in 0.6s when opening", math.abs(dProg - 1.0) < 1e-6)
for _ = 1, 6 do
	dProg = Rules.stepDoorProgress(dProg, false, 0.1)
end
check("stepDoorProgress returns to 0.0 in 0.6s when closing", math.abs(dProg) < 1e-6)

-- Schedule adherence (early hold, late MIN_DWELL recovery, and status formatting)
local earlyStatus, earlyDelay = Rules.scheduleStatus(20, 20)
local lateStatus, lateDelay = Rules.scheduleStatus(26.2, 20)
check(
	"scheduleStatus distinguishes On Time vs +Xs Late",
	earlyStatus == "On Time" and earlyDelay == 0 and lateStatus == "+6s Late" and lateDelay == 6
)
local holdEarly = Rules.resolveDwellDuration(18, 30, 6)
local trimLate = Rules.resolveDwellDuration(35, 30, 6)
check(
	"resolveDwellDuration holds early arrivals until schedule and trims late dwell to MIN_DWELL",
	holdEarly == 12 and trimLate == Rules.MIN_DWELL
)

-- Authentic door & terminal turnaround state machine
local pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("Settling", 0.5, 0.25, true, 0, 6)
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase(pPhase, pTimer, 0.25, true, 0, 6)
check("Settling -> Boarding opens doors", pPhase == "Boarding" and pDoors and pStatus == "Boarding")
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("Boarding", 0.1, 0.2, true, 1.0, 6)
check(
	"Boarding -> DoorsClosing gives 2s warning",
	pPhase == "DoorsClosing" and pTimer == 2.0 and pStatus == "Doors Closing"
)
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("DoorsClosing", 0.1, 0.2, true, 0.5, 6)
check("DoorsClosing holds interlock while doorProgress > 0.02", pPhase == "DoorsClosing" and not pDoors)
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("DoorsClosing", 0.1, 0.2, true, 0.0, 6)
check(
	"DoorsClosing -> Confirming once doors physically closed",
	pPhase == "Confirming" and pTimer == 0.5 and not pDoors
)
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("Confirming", 0.1, 0.2, true, 0.0, 6)
check(
	"Confirming -> Turnaround at terminal pauses 2.0s for cab changeover",
	pPhase == "Turnaround" and pTimer == 2.0 and pStatus == "Cab Changeover"
)
pPhase, pTimer, pDoors, pStatus = Rules.stepDwellPhase("Turnaround", 0.1, 0.2, true, 0.0, 6)
check("Turnaround -> Ready departs cleanly", pPhase == "Ready" and pTimer == 0 and not pDoors)

-- 4-aspect Japanese signal speed steps & Local/Express patterns
check(
	"resolveSignalAspect maps CLEAR -> REDUCED -> CAUTION -> STOP monotonically",
	Rules.resolveSignalAspect(100, 16, false) == "CLEAR"
		and Rules.resolveSignalAspect(50, 16, false) == "REDUCED"
		and Rules.resolveSignalAspect(24, 16, false) == "CAUTION"
		and Rules.resolveSignalAspect(4, 16, false) == "STOP"
		and Rules.resolveSignalAspect(100, 16, true) == "STOP"
)
check(
	"signalSpeedLimit scales CLEAR(1.0) > REDUCED(0.75) > CAUTION(0.5) > STOP(0)",
	Rules.signalSpeedLimit("CLEAR", 16) == 16
		and Rules.signalSpeedLimit("REDUCED", 16) == 12
		and Rules.signalSpeedLimit("CAUTION", 16) == 8
		and Rules.signalSpeedLimit("STOP", 16) == 0
)
check(
	"shouldStopAtStation stops LOCAL everywhere and EXPRESS only at hubs/endpoints",
	Rules.shouldStopAtStation("LOCAL", "SmallHalt", false)
		and not Rules.shouldStopAtStation("EXPRESS", "SmallHalt", false)
		and Rules.shouldStopAtStation("EXPRESS", "ThroughStation", false)
		and Rules.shouldStopAtStation("EXPRESS", "Terminal", false)
		and Rules.shouldStopAtStation("EXPRESS", "SmallHalt", true)
)

-- Commuter vs Express vs Subway speed & curve profiles
local comProf = Rules.profileForType("Commuter")
local expProf = Rules.profileForType("Express")
local subProf = Rules.profileForType("Subway")
check(
	"Express > Commuter > Subway in top & curve speeds while Subway accelerates faster",
	expProf.cruiseSpeed == 76
		and comProf.cruiseSpeed == 40
		and subProf.cruiseSpeed == 34
		and expProf.curveSpeed > comProf.curveSpeed
		and comProf.curveSpeed > subProf.curveSpeed
		and subProf.accel > comProf.accel
)
for cars = 2, 4 do
	local lo, hi = Rules.consistBounds(200, cars)
	for frame = 0, 120 do
		local distances = Rules.consistCarDistances(lo + (hi - lo) * frame / 120, 200, cars)
		for i = 2, cars do
			assert(math.abs(distances[i - 1] - distances[i] - Rules.CAR_SPACING) < 1e-6)
		end
	end
end
local stoppedPos, stoppedSpeed = Rules.stepKinematics(20, 0, 80, 0.1, 0)
check("zero speed limit holds a stationary train", stoppedPos == 20 and stoppedSpeed == 0)

for name, profile in Rules.TRAIN_PROFILES do
	local p, v, reached = 0, 0, false
	p, v = Rules.stepKinematics(p, v, 200, 0.1, profile.cruiseSpeed, profile)
	check(name .. " pulls away at its service acceleration", math.abs(v - profile.accel * 0.1) < 1e-6)
	for _ = 1, 600 do
		local before = v
		p, v, reached = Rules.stepKinematics(p, v, 200, 0.1, profile.cruiseSpeed, profile)
		if reached then
			break
		end
		assert(before - v <= profile.brake * 0.1 + 1e-6)
	end
	check(name .. " stops at the berth", reached and p == 200 and v == 0)
end

local sm1 = Rules.smoothVisualDistance(100, 100, 24, 1, 1 / 60)
local smSnap = Rules.smoothVisualDistance(50, 100, 24, 1, 1 / 60)
check(
	"smoothVisualDistance advances smoothly at 60 FPS and snaps large desync > 12 studs",
	sm1 > 100.3 and sm1 < 100.6 and smSnap == 100
)

-- Multi-car consist geometry, Freight profile, and Freight trade bonus
local b3Min, b3Max, b3Fits = Rules.consistBounds(120, 3)
local _, _, b4TooShort = Rules.consistBounds(90, 4)
local b4Min, b4Max, b4Fits = Rules.consistBounds(140, 4)
check(
	"consistBounds accounts for 3-car and 4-car consist lengths safely",
	b3Fits and b3Min == 63.5 and b3Max == 114 and not b4TooShort and b4Fits and b4Min == 91.5 and b4Max == 134
)
local dists4 = Rules.consistCarDistances(120, 140, 4)
check(
	"consistCarDistances spaces all 4 cars cleanly by CAR_SPACING (28)",
	#dists4 == 4 and dists4[1] == 120 and dists4[2] == 92 and dists4[3] == 64 and dists4[4] == 36
)
local frtProf = Rules.profileForType("Freight")
check(
	"Freight profile (24 cruise / 18 curve / 5.5 accel / 10.0 brake) and trade bonus",
	frtProf.cruiseSpeed == 24
		and frtProf.curveSpeed == 18
		and frtProf.accel == 5.5
		and frtProf.brake == 10.0
		and Rules.freightTradeBonus(0) == 0
		and math.abs(Rules.freightTradeBonus(1) - 0.25) < 1e-6
)

-- Multi-train spatial block quantization and track-corridor separation
check(
	"spatialBlockId is deterministic, separates elevation levels, and sanitizes NaN",
	Rules.spatialBlockId(33, 2, -5) == Rules.spatialBlockId(40, 4, -2)
		and Rules.spatialBlockId(33, 2, 0) ~= Rules.spatialBlockId(33, 14, 0)
		and Rules.spatialBlockId(0 / 0, 2, 0) == "b:0,0,0"
)
local leadP = { x = 0, y = 2, z = 0 }
local leadF = { x = 0, y = 0, z = 1 }
check(
	"computeSeparationDistance returns exact bumper gap ahead and ignores parallel, elevated, or trailing trains",
	math.abs(Rules.computeSeparationDistance(leadP, leadF, { { x = 1, y = 2, z = 78 } }) - 50) < 1e-6
		and Rules.computeSeparationDistance(leadP, leadF, { { x = 16, y = 2, z = 60 } }) == math.huge
		and Rules.computeSeparationDistance(leadP, leadF, { { x = 0, y = 14, z = 60 } }) == math.huge
		and Rules.computeSeparationDistance(leadP, leadF, { { x = 0, y = 2, z = -30 } }) == math.huge
)

print(string.format("RailSimulationRules: %d checks passed", checks))
