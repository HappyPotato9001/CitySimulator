-- Pure unit tests for tactile train cab camera feel (pitch impulse & rail-joint suspension).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Driver = luau.load(fs.readFile("src/shared/RailDriverRules.luau"), { debugName = "RailDriverRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Cab pitch impulse
check("acceleration produces subtle positive squat pitch", Driver.computeCabPitchRad(16, false, false) > 0)
check(
	"acceleration pitch clamps cleanly under extreme accel",
	Driver.computeCabPitchRad(500, false, false) <= math.rad(0.56)
)
check("braking produces negative nose-dip pitch", Driver.computeCabPitchRad(-18, false, false) < 0)
check("hard braking pitches deeper than coasting", Driver.computeCabPitchRad(-24, true, false) < -math.rad(0.4))
check("emergency brake yields strongest nose-dip", Driver.computeCabPitchRad(-30, true, true) == -math.rad(1.45))
check("NaN acceleration returns 0 pitch", Driver.computeCabPitchRad(0 / 0, false, false) == 0)

-- Distance-driven rail-joint suspension
local b0, s0, r0 = Driver.computeRailJointSuspension(50, 0)
check("stopped train has zero suspension movement", b0 == 0 and s0 == 0 and r0 == 0)

local bCruise, sCruise, rCruise = Driver.computeRailJointSuspension(7, 56)
local bFast, sFast, rFast = Driver.computeRailJointSuspension(7, 114)
check(
	"suspension scales up smoothly with speed and remains bounded",
	(math.abs(bCruise) + math.abs(sCruise) + math.abs(rCruise)) > 0
		and math.abs(bFast) <= 0.04
		and math.abs(sFast) <= 0.025
		and math.abs(rFast) <= math.rad(0.35)
)

local bn, sn, rn = Driver.computeRailJointSuspension(0 / 0, 0 / 0)
check("NaN suspension inputs sanitize to zero", bn == 0 and sn == 0 and rn == 0)

print(string.format("TrainFeelAndModels: %d checks passed", checks))
