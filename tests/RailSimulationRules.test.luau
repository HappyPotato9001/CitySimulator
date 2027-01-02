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
	expProf.cruiseSpeed == 114
		and comProf.cruiseSpeed == 56
		and subProf.cruiseSpeed == 48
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
	"Freight profile (36 cruise / 26 curve / 8.0 accel / 14.0 brake) and trade bonus",
	frtProf.cruiseSpeed == 36
		and frtProf.curveSpeed == 26
		and frtProf.accel == 8.0
		and frtProf.brake == 14.0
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

-- Smooth door curve
check(
	"doorSlideCurve eases smoothly from 0 to 1 and handles NaN",
	Rules.doorSlideCurve(0) == 0
		and Rules.doorSlideCurve(1) == 1
		and math.abs(Rules.doorSlideCurve(0.5) - 0.5) < 1e-6
		and Rules.doorSlideCurve(0.25) < 0.25
		and Rules.doorSlideCurve(0.75) > 0.75
		and Rules.doorSlideCurve(0 / 0) == 0
)
local xC, zC = Rules.doorLeafOffsets(0, -1, -1.75, "Pocket", true)
local xL, zL = Rules.doorLeafOffsets(1, -1, -1.75, "Pocket", true)
local xR, zR = Rules.doorLeafOffsets(1, -1, 1.75, "Pocket", true)
local xP, zP = Rules.doorLeafOffsets(1, 1, 1.2, "Plug", false)
check(
	"doorLeafOffsets closes flush, parts symmetrically toward both sides, and shifts outward",
	xC == 0
		and zC == 0
		and xL < 0
		and xR < 0
		and math.abs(zL + 1.75) < 1e-6
		and math.abs(zR - 1.75) < 1e-6
		and xP > 0
		and math.abs(zP - 1.2) < 1e-6
)

-- Intermediate & terminal station stop resolution
local routeStops: { any } = {
	{ key = "1,1", name = "West", distance = 35.5, kind = "SmallHalt", platformSide = -1 },
	{ key = "5,1", name = "Midtown", distance = 120, kind = "SmallHalt", platformSide = 1 },
	{ key = "10,1", name = "East", distance = 220, kind = "Terminal", platformSide = 0 },
}
local s1, term1 = Rules.nextStationStop(35.5, 1, routeStops, "LOCAL", 35.5, 224, true)
assert(s1 ~= nil and s1.name == "Midtown" and not term1, "forward from West stops at Midtown (non-terminus)")
local s1Close, term1Close = Rules.nextStationStop(119.0, 1, routeStops, "LOCAL", 35.5, 224, true)
assert(
	s1Close ~= nil and s1Close.name == "Midtown" and not term1Close,
	"forward within 1 stud of Midtown still stops at Midtown"
)
local s2, term2 = Rules.nextStationStop(120, 1, routeStops, "LOCAL", 35.5, 224, true)
assert(s2 ~= nil and s2.name == "East" and term2, "forward from Midtown stops at East (terminus)")
local s3, term3 = Rules.nextStationStop(220, -1, routeStops, "LOCAL", 35.5, 224, true)
assert(s3 ~= nil and s3.name == "Midtown" and not term3, "reverse from East stops at Midtown (non-terminus)")
local s3Close, term3Close = Rules.nextStationStop(121.0, -1, routeStops, "LOCAL", 35.5, 224, true)
assert(
	s3Close ~= nil and s3Close.name == "Midtown" and not term3Close,
	"reverse within 1 stud of Midtown still stops at Midtown"
)
local s4, term4 = Rules.nextStationStop(120, -1, routeStops, "LOCAL", 35.5, 224, true)
assert(s4 ~= nil and s4.name == "West" and term4, "reverse from Midtown stops at West (terminus)")
local nearS, nearAbs, nearSigned = Rules.nearestStationStop(118, routeStops, 35.5, 224)
check(
	"nearestStationStop resolves closest berth and signed offset",
	nearS ~= nil and nearS.name == "Midtown" and math.abs(nearAbs - 2) < 1e-6 and math.abs(nearSigned + 2) < 1e-6
)
check("nextStationStop handles empty station list", Rules.nextStationStop(50, 1, {}, "LOCAL", 35.5, 224, true) == nil)

-- CS2 ticket fare elasticity, free transit policy, Express appeal, and capacity cap
check(
	"nextTicketPreset cycles 0 -> 4 -> 8 -> 12 -> 0",
	Rules.nextTicketPreset(0) == 4
		and Rules.nextTicketPreset(4) == 8
		and Rules.nextTicketPreset(8) == 12
		and Rules.nextTicketPreset(12) == 0
)
local freeRiders, freeRev = Rules.computeStationBoarding(200, 2, 8, true, false)
local stdRiders, stdRev = Rules.computeStationBoarding(200, 2, 4, false, false)
local highRiders, _ = Rules.computeStationBoarding(200, 2, 12, false, false)
local expRiders, _ = Rules.computeStationBoarding(200, 2, 4, false, true)
local capRiders, _ = Rules.computeStationBoarding(50000, 2, 0, false, true)
check(
	"computeStationBoarding models free-transit surge, fare elasticity, express appeal, and car capacity",
	freeRiders > stdRiders
		and freeRev == 0
		and stdRiders > highRiders
		and stdRev == stdRiders * 4
		and expRiders >= stdRiders
		and capRiders == 80
)

-- Solid train hull / wall collision classification & door collision threshold
check(
	"isSolidTrainPart enables collision on trailer walls, power car hulls, and freight cars",
	Rules.isSolidTrainPart("Floor")
		and Rules.isSolidTrainPart("RoofCap")
		and Rules.isSolidTrainPart("FrontBulkhead")
		and Rules.isSolidTrainPart("RearBulkhead")
		and Rules.isSolidTrainPart("LowerWallCenter")
		and Rules.isSolidTrainPart("UpperHeader")
		and Rules.isSolidTrainPart("CornerPillar")
		and Rules.isSolidTrainPart("WindowStrip")
		and Rules.isSolidTrainPart("Shell")
		and Rules.isSolidTrainPart("RearBody")
		and Rules.isSolidTrainPart("CabNose")
		and Rules.isSolidTrainPart("NoseCone")
		and Rules.isSolidTrainPart("Chassis")
		and Rules.isSolidTrainPart("CabHouse")
		and Rules.isSolidTrainPart("Deck")
		and Rules.isSolidTrainPart("CargoContainer")
)
check(
	"isSolidTrainPart leaves seats, decor, bogies, and animated doors non-solid by default",
	not Rules.isSolidTrainPart("Seat_L1")
		and not Rules.isSolidTrainPart("SeatBackrest")
		and not Rules.isSolidTrainPart("Wheelset")
		and not Rules.isSolidTrainPart("Bogie")
		and not Rules.isSolidTrainPart("DoorLeft_1A")
		and not Rules.isSolidTrainPart("DoorL")
		and not Rules.isSolidTrainPart("Headlamp")
)
check(
	"isDoorCollidable closes collision below 0.25 and opens it at >= 0.25",
	Rules.isDoorCollidable(0)
		and Rules.isDoorCollidable(0.24)
		and not Rules.isDoorCollidable(0.25)
		and not Rules.isDoorCollidable(1)
)

-- R1: Block indexing, aspect propagation (including loop wraparound), and two-train follow anti-collision
check(
	"blockIndexForDistance maps distances cleanly and guards invalid input",
	Rules.blockIndexForDistance(400, 100, 0) == 1
		and Rules.blockIndexForDistance(400, 100, 99) == 1
		and Rules.blockIndexForDistance(400, 100, 100) == 2
		and Rules.blockIndexForDistance(400, 100, 399) == 4
		and Rules.blockIndexForDistance(400, 100, 450) == 4
		and Rules.blockIndexForDistance(0, 100, 50) == 1
)

local linearAspects = Rules.computeAspects({ [3] = true }, 4, false)
check(
	"computeAspects marks occupied RED, block behind YELLOW, rest GREEN",
	linearAspects[1] == "GREEN"
		and linearAspects[2] == "YELLOW"
		and linearAspects[3] == "RED"
		and linearAspects[4] == "GREEN"
)

local loopAspects = Rules.computeAspects({ [1] = true }, 4, true)
check(
	"computeAspects wraps YELLOW behind block 1 to block 4 on loop tracks",
	loopAspects[1] == "RED" and loopAspects[2] == "GREEN" and loopAspects[3] == "GREEN" and loopAspects[4] == "YELLOW"
)

check(
	"targetSpeedForAspect scales RED=0, YELLOW=0.5x, GREEN=1x",
	Rules.targetSpeedForAspect("RED", 60) == 0
		and Rules.targetSpeedForAspect("YELLOW", 60) == 30
		and Rules.targetSpeedForAspect("GREEN", 60) == 60
		and Rules.blockAspectToSignalAspect("RED") == "STOP"
		and Rules.blockAspectToSignalAspect("YELLOW") == "CAUTION"
		and Rules.blockAspectToSignalAspect("GREEN") == "CLEAR"
)

-- Two-train follow scenario on a 400-stud corridor (4 x 100-stud blocks)
do
	local polyLen = 400
	local bLen = 100
	local leadFront = 240 -- Lead train rear at ~212 (occupies block 3), stationary ahead
	local leadTail = leadFront - Rules.CAR_SPACING
	local followFront = 50
	local followSpeed = 40
	local overlapped = false
	for _ = 1, 150 do
		local occ = {}
		occ[Rules.blockIndexForDistance(polyLen, bLen, leadTail)] = true
		occ[Rules.blockIndexForDistance(polyLen, bLen, leadFront)] = true
		local aspects = Rules.computeAspects(occ, 4, false)
		local myB = Rules.blockIndexForDistance(polyLen, bLen, followFront)
		local nextB = math.min(4, myB + 1)
		local myAspect = aspects[myB]
		local stopTarget = if occ[nextB] then ((nextB - 1) * bLen - Rules.STOP_MARGIN) else polyLen
		local maxSpd = Rules.targetSpeedForAspect(myAspect, 56)
		followFront, followSpeed = Rules.stepKinematics(
			followFront,
			followSpeed,
			stopTarget,
			0.1,
			math.max(maxSpd, 10),
			Rules.TRAIN_PROFILES.Commuter
		)
		if followFront >= leadTail then
			overlapped = true
			break
		end
	end
	check(
		"two-train follow brakes at block boundary before RED block and never overlaps lead train",
		not overlapped and followFront < 200 and followSpeed <= 0.1
	)
end

-- R2: Headway spacing hold extension when gap ahead shrinks
check(
	"headwayHoldSeconds leaves dwell unchanged when gap >= idealGap or idealGap <= 0",
	Rules.headwayHoldSeconds(200, 160, 6) == 6
		and Rules.headwayHoldSeconds(160, 160, 6) == 6
		and Rules.headwayHoldSeconds(20, 0, 6) == 6
)
local shortGapHold = Rules.headwayHoldSeconds(40, 160, 6)
local zeroGapHold = Rules.headwayHoldSeconds(0, 160, 6)
check(
	"headwayHoldSeconds extends dwell monotonically when train ahead is close",
	shortGapHold > 6 and zeroGapHold > shortGapHold and zeroGapHold == 12
)

-- R5: Freight truck demand relief factor clamped to [0, 0.4]
check(
	"freightTruckRelief handles zero, negative, NaN, linear scaling, and 0.4 clamp",
	Rules.freightTruckRelief(0) == 0
		and Rules.freightTruckRelief(-2) == 0
		and Rules.freightTruckRelief(0 / 0) == 0
		and math.abs(Rules.freightTruckRelief(2) - 0.2) < 1e-6
		and math.abs(Rules.freightTruckRelief(10) - 0.4) < 1e-6
)

local coverage, reduction = Rules.transitImpact(200, 100, 0, 20, 20, 0.35)
local _, between = Rules.transitImpact(200, 100, 0, 0, 20, 0.35)
local _, saturated = Rules.transitImpact(200, 500, 500, 500, 500, 0.35)
local _, empty = Rules.transitImpact(0, 0, 0, 10, 10, 0.35)
check(
	"Rail coverage and riders give continuous, capped relief without counting boardings twice",
	coverage == 50 and math.abs(reduction - 0.095) < 0.0001 and reduction == between and saturated == 0.5 and empty == 0
)
local served = Rules.servedStationKeys({
	{ key = "A", kind = "SmallHalt" },
	{ key = "B", kind = "SmallHalt" },
	{ key = "C", kind = "ThroughStation" },
	{ key = "D", kind = "SmallHalt" },
}, "EXPRESS")
check("Express coverage excludes skipped stops", served.A and not served.B and served.C and served.D)
local more, zero = Rules.computeStationBoarding(200, 2, 4, true, false, 1.5, true)
local fewer = Rules.computeStationBoarding(200, 2, 4, false, false, 0.5, false)
check(
	"District policy and transit budget change boarding and suppress fares",
	more > stdRiders and zero == 0 and fewer < stdRiders
)
local onTimeRiders, onTimeRev = Rules.computeStationBoarding(200, 2, 4, false, false, 1, false, 0)
local lateRiders, lateRev = Rules.computeStationBoarding(200, 2, 4, false, false, 1, false, 30)
check(
	"Schedule delay reduces station boarding and fare revenue smoothly",
	onTimeRiders == stdRiders and onTimeRev == stdRev and lateRiders < onTimeRiders and lateRev < onTimeRev
)

local platforms = {
	{ key = "A", name = "West", kind = "SmallHalt", distance = 25 },
	{ key = "B", name = "Birch", kind = "SmallHalt", distance = 165 },
	{ key = "C", name = "East", kind = "ThroughStation", distance = 305 },
}
local localCalls = Rules.stationCalls(platforms, "LOCAL", 25, 1, true, 20, 5, 4)
local expressCalls = Rules.stationCalls(platforms, "EXPRESS", 26, 1, false, 20, 5, 0)
local inbound = Rules.stationCalls(platforms, "LOCAL", 160, -1, false, 20, 5, 0)
check(
	"LED boards use route distance, dwell and true direction",
	localCalls.A.atBerth
		and localCalls.B.eta == 14
		and localCalls.C.eta == 30
		and localCalls.B.destination == "East"
		and not expressCalls.A
		and not expressCalls.B
		and expressCalls.C.eta == 20
		and inbound.A.destination == "West"
		and not inbound.C
		and not inbound.B
)
local boardCalls = {
	{ id = "c", route = "Line 1 East", eta = 40, delayed = false, text = "Later" },
	{ id = "a", route = "Line 2 West", eta = 5, delayed = false, text = "Other" },
	{ id = "b", route = "Line 1 East", eta = 15, delayed = false, text = "Soon" },
}
local header, first, second = Rules.platformRows(boardCalls, 0, "closed")
local otherHeader, otherFirst = Rules.platformRows(boardCalls, 5, "closed")
check(
	"LED rows page by line and direction, then sort arrivals",
	first == "1st  Soon"
		and second == "2nd  Later"
		and header == "Line 1 East · Doors closed"
		and otherHeader == "Line 2 West · Doors closed"
		and otherFirst == "1st  Other"
)
-- NaN fail-closed signal aspect, Express ETA factor, NaN stationCalls guard, deterministic shared berth order
check("resolveSignalAspect fails closed to STOP on NaN distance", Rules.resolveSignalAspect(0 / 0, 20, false) == "STOP")
local nanCalls = Rules.stationCalls(platforms, "LOCAL", 0 / 0, 1, false, 20, 5, 0)
check("stationCalls returns empty table on NaN distance", next(nanCalls) == nil)
local fastExpressCalls = Rules.stationCalls(platforms, "EXPRESS", 26, 1, false, 20, 5, 0, 0.85)
check(
	"stationCalls averageSpeedFactor=0.85 gives faster or equal Express ETA than default 0.7",
	fastExpressCalls.C ~= nil and expressCalls.C ~= nil and fastExpressCalls.C.eta <= expressCalls.C.eta
)
local berthAB = {
	{ id = "1", route = "Line 1 East", eta = 0, delayed = false, text = "Now 1" },
	{ id = "2", route = "Line 2 West", eta = 0, delayed = false, text = "Now 2" },
}
local berthBA = { berthAB[2], berthAB[1] }
local hAB, r1AB, r2AB = Rules.platformRows(berthAB, 0, "open")
local hBA, r1BA, r2BA = Rules.platformRows(berthBA, 0, "open")
check(
	"platformRows orders simultaneous berthed arrivals deterministically regardless of input order",
	hAB == hBA and r1AB == r1BA and r2AB == r2BA and hAB == "Line 1 East · Doors open"
)
boardCalls[1].eta = 0
local openHeader, boarding = Rules.platformRows(boardCalls, 5, "open")
check(
	"LED board prioritizes berthed service while doors are open",
	openHeader == "Line 1 East · Doors open" and boarding == "1st  Later"
)

-- safeApproachSpeed, configurable turnaroundPause, and stationPassSpeedLimit
local allApproachSafe = true
for _, prof in Rules.TRAIN_PROFILES do
	local safeV = Rules.safeApproachSpeed(prof.cruiseSpeed, 96, prof.brake)
	if safeV <= 0 or safeV > prof.cruiseSpeed or Rules.stoppingDistance(safeV, prof.brake) > 96.01 then
		allApproachSafe = false
		break
	end
end
check("safeApproachSpeed caps speed so stoppingDistance <= block length for all profiles", allApproachSafe)

local turnPhase4, turnTimer4 = Rules.stepDwellPhase("Confirming", 0.1, 0.2, true, 0, 6, 4.0)
local turnPhaseDef, turnTimerDef = Rules.stepDwellPhase("Confirming", 0.1, 0.2, true, 0, 6)
check(
	"stepDwellPhase honors optional turnaroundPause while preserving 2.0s default",
	turnPhase4 == "Turnaround"
		and math.abs(turnTimer4 - 4.0) < 1e-6
		and turnPhaseDef == "Turnaround"
		and math.abs(turnTimerDef - 2.0) < 1e-6
)

local expPassSmall = Rules.stationPassSpeedLimit("EXPRESS", "SmallHalt", false, 114)
local expPassHub = Rules.stationPassSpeedLimit("EXPRESS", "ThroughStation", false, 114)
local locPassSmall = Rules.stationPassSpeedLimit("LOCAL", "SmallHalt", false, 56)
check(
	"stationPassSpeedLimit restricts Express skips through SmallHalt to 60% cruise (68.4)",
	math.abs(expPassSmall - 68.4) < 1e-4 and expPassHub == 114 and locPassSmall == 56
)

check(
	"nextDepartureTime handles NaN lastDeparture and NaN headway safely",
	Rules.nextDepartureTime(10, 6, 30, 0 / 0) == 16 and Rules.nextDepartureTime(10, 6, 0 / 0, 5) == 16
)

-- Dynamic curve banking (superelevation)
check(
	"curve banking is zero when stopped or straight",
	Rules.computeCurveBankAngle(1, 0, 56) == 0 and Rules.computeCurveBankAngle(0, 40, 56) == 0
)
check(
	"curve banking guards NaN and Inf safely",
	Rules.computeCurveBankAngle(0 / 0, 40, 56) == 0 and Rules.computeCurveBankAngle(1, 40, 0) == 0
)
local bankSlow = Rules.computeCurveBankAngle(1, 28, 56)
local bankFast = Rules.computeCurveBankAngle(1, 56, 56)
local bankNeg = Rules.computeCurveBankAngle(-2, 120, 56)
check(
	"curve banking scales with speed squared and clamps to +-MAX_BANK_RAD",
	bankSlow > 0
		and math.abs(bankSlow - Rules.MAX_BANK_RAD * 0.25) < 1e-5
		and math.abs(bankFast - Rules.MAX_BANK_RAD) < 1e-5
		and math.abs(bankNeg + Rules.MAX_BANK_RAD) < 1e-5
)

-- Animated level crossing barrier & lamps
local openRad = Rules.crossingGateAngle(0)
local midRad = Rules.crossingGateAngle(0.5)
local closedRad = Rules.crossingGateAngle(1)
check(
	"crossingGateAngle smoothly lowers from 78 deg open to 0 deg closed and guards NaN",
	math.abs(openRad - Rules.CROSSING_GATE_OPEN_RAD) < 1e-5
		and midRad > 0
		and midRad < openRad
		and math.abs(closedRad) < 1e-5
		and math.abs(Rules.crossingGateAngle(0 / 0) - Rules.CROSSING_GATE_OPEN_RAD) < 1e-5
)
local lOff, rOff = Rules.crossingLampPhase(0.1, false)
local lA, rA = Rules.crossingLampPhase(0.1, true)
local lB, rB = Rules.crossingLampPhase(0.6, true)
check(
	"crossingLampPhase turns off when inactive and alternates at 2 Hz when active",
	not lOff and not rOff and lA ~= rA and lB ~= rB and lA ~= lB
)

-- JR-style multi-unit coupling & uncoupling
local okC, msgC = Rules.canCoupleTrains("Express", 2, 0, "Express", 2, 0, 22, 400)
local okFast = Rules.canCoupleTrains("Express", 2, 8, "Express", 2, 0, 22, 400)
local okFar = Rules.canCoupleTrains("Express", 2, 0, "Express", 2, 0, 60, 400)
local okMix = Rules.canCoupleTrains("Express", 2, 0, "Freight", 2, 0, 22, 400)
local okCap = Rules.canCoupleTrains("Commuter", 4, 0, "Commuter", 5, 0, 22, 600)
local okShort = Rules.canCoupleTrains("Commuter", 4, 0, "Commuter", 4, 0, 22, 120)
local okNan = Rules.canCoupleTrains("Commuter", 2, 0 / 0, "Commuter", 2, 0, 22, 400)
check(
	"canCoupleTrains enforces compatibility, speed, gap, 8-car limit, route length, and NaN safety",
	okC
		and msgC == "Ready to couple"
		and not okFast
		and not okFar
		and not okMix
		and not okCap
		and not okShort
		and not okNan
)

local profA = { cruiseSpeed = 128, curveSpeed = 76, accel = 27, brake = 36 }
local profB = { cruiseSpeed = 120, curveSpeed = 72, accel = 25.5, brake = 34 }
local coupled = Rules.coupledProfile(profA, profB)
check(
	"coupledProfile takes conservative minimum of both units",
	coupled.cruiseSpeed == 120 and coupled.curveSpeed == 72 and coupled.accel == 25.5 and coupled.brake == 34
)

local okUnc, msgUnc = Rules.canUncoupleConsist(2, 0)
local okSingle = Rules.canUncoupleConsist(1, 0)
local okMoving = Rules.canUncoupleConsist(2, 2.5)
check(
	"canUncoupleConsist requires >= 2 units and full stop",
	okUnc and msgUnc == "Ready to uncouple" and not okSingle and not okMoving
)

local min8, max8, fits8 = Rules.consistBounds(400, 8)
local dists8 = Rules.consistCarDistances(max8, 400, 8)
check(
	"consistBounds and consistCarDistances support 8-car coupled formations",
	fits8 and max8 > min8 and #dists8 == 8 and dists8[1] > dists8[8]
)

print(string.format("RailSimulationRules: %d checks passed", checks))
