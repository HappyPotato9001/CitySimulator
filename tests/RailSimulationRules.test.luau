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
check("train caps match budget", Rules.MAX_TRAINS_NORMAL == 2 and Rules.MAX_TRAINS_LOW == 1)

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

print(string.format("RailSimulationRules: %d checks passed", checks))
