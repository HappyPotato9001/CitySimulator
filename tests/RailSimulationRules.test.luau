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

print(string.format("RailSimulationRules: %d checks passed", checks))
