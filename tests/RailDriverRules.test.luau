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
check("canBoard rejects when doors closed", not Rules.canBoard(false, 0, 0))

-- Master Controller notch & speedometer helpers
local tEB, bEB, lEB = Rules.notchToControls(-4)
check("notch -4 maps to EB full brake", tEB == 0 and bEB == 1 and lEB == "EB")
local tN, bN, lN = Rules.notchToControls(0)
check("notch 0 maps to Neutral", tN == 0 and bN == 0 and lN == "N")
local tP4, bP4, lP4 = Rules.notchToControls(4)
check("notch +4 maps to P4 full throttle", tP4 == 1 and bP4 == 0 and lP4 == "P4")
local tNan, bNan, lNan = Rules.notchToControls(0 / 0)
check("NaN notch safely clamps to N", tNan == 0 and bNan == 0 and lNan == "N")
check("speedToKmh converts cruise speed (16 -> 64 km/h)", Rules.speedToKmh(16) == 64 and Rules.speedToKmh(0 / 0) == 0)

print(string.format("RailDriverRules: %d checks passed", checks))
