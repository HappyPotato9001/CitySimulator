-- Pure unit tests for EnvironmentLightingRules: night/dusk/dawn visibility floors & fog tuning.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/EnvironmentLightingRules.luau"), {
	debugName = "EnvironmentLightingRules",
})()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Clock phase transitions
check("midday (14.5) has zero night factor", Rules.nightFactorFromClock(14.5) == 0)
check("midnight (0.0) has full night factor", Rules.nightFactorFromClock(0) == 1)
check(
	"late night (22.0) and pre-dawn (3.0) stay at full night factor",
	Rules.nightFactorFromClock(22) == 1 and Rules.nightFactorFromClock(3) == 1
)
local dusk = Rules.nightFactorFromClock(17.875)
check("dusk (17:52) ramps halfway (0.5) so sunset never turns pitch black", math.abs(dusk - 0.5) < 1e-6)
local dawn = Rules.nightFactorFromClock(6.125)
check("dawn (06:07) ramps smoothly down (0.5)", math.abs(dawn - 0.5) < 1e-6)

local clearAmb = { 90 / 255, 95 / 255, 110 / 255 }
local clearOut = { 120 / 255, 125 / 255, 135 / 255 }

-- Clear night stays clearly visible
local clearNight = Rules.computeLighting({
	dayPhase = 0,
	dayNightEnabled = true,
	weatherEnabled = true,
	weatherId = "Clear",
	baseBrightness = 2.2,
	baseAmbient = clearAmb,
	baseOutdoorAmbient = clearOut,
	baseFogEnd = 2000,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"clear night keeps brightness >= NIGHT_MIN_BRIGHTNESS, ambient lifted, and positive exposure",
	clearNight.brightness >= Rules.NIGHT_MIN_BRIGHTNESS
		and clearNight.ambient[1] >= Rules.NIGHT_MIN_AMBIENT[1] - 1e-6
		and clearNight.outdoorAmbient[3] >= Rules.NIGHT_MIN_OUTDOOR_AMBIENT[3] - 1e-6
		and clearNight.exposureCompensation == Rules.NIGHT_EXPOSURE_COMPENSATION
		and clearNight.fogEnd >= 2000
		and clearNight.fogColor[3] > clearNight.fogColor[1]
)

-- Night Fog / Storm keep visibility readable
local nightFog = Rules.computeLighting({
	dayPhase = 0.95,
	dayNightEnabled = true,
	weatherEnabled = true,
	weatherId = "Fog",
	baseBrightness = 1.4,
	baseAmbient = { 100 / 255, 105 / 255, 110 / 255 },
	baseOutdoorAmbient = { 130 / 255, 135 / 255, 140 / 255 },
	baseFogEnd = 650,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"night fog enforces NIGHT_MIN_FOG_END (>= 1600) and non-black fog color",
	nightFog.fogEnd >= 1600
		and nightFog.fogStart >= nightFog.fogEnd * 0.25
		and nightFog.brightness >= Rules.NIGHT_MIN_BRIGHTNESS
		and nightFog.fogColor[1] >= 0.25
)

local nightStorm = Rules.computeLighting({
	dayPhase = 0.05,
	dayNightEnabled = true,
	weatherEnabled = true,
	weatherId = "Storm",
	baseBrightness = 1.15,
	baseAmbient = { 72 / 255, 80 / 255, 96 / 255 },
	baseOutdoorAmbient = { 92 / 255, 102 / 255, 120 / 255 },
	baseFogEnd = 700,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"night storm clamps brightness, outdoor ambient, and fog visibility",
	nightStorm.brightness >= Rules.NIGHT_MIN_BRIGHTNESS
		and nightStorm.outdoorAmbient[2] >= Rules.NIGHT_MIN_OUTDOOR_AMBIENT[2] - 1e-6
		and nightStorm.fogEnd >= Rules.NIGHT_MIN_FOG_END
)

-- Dusk Fog (18:00, dayPhase = 0.75) catches the pre-NIGHT_START sunset gap
local duskFog = Rules.computeLighting({
	dayPhase = 0.75,
	dayNightEnabled = true,
	weatherEnabled = true,
	weatherId = "Fog",
	baseBrightness = 1.4,
	baseAmbient = { 100 / 255, 105 / 255, 110 / 255 },
	baseOutdoorAmbient = { 130 / 255, 135 / 255, 140 / 255 },
	baseFogEnd = 650,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"dusk (18:00) lifts lighting and fog before full night begins",
	duskFog.nightFactor > 0.5
		and duskFog.brightness > 1.4
		and duskFog.fogEnd > 750
		and duskFog.exposureCompensation > 0.1
)

-- Day Fog uses DAY_MIN_FOG_END and lighter mist color
local dayFog = Rules.computeLighting({
	dayPhase = 0.5,
	dayNightEnabled = true,
	weatherEnabled = true,
	weatherId = "Fog",
	baseBrightness = 1.4,
	baseAmbient = { 100 / 255, 105 / 255, 110 / 255 },
	baseOutdoorAmbient = { 130 / 255, 135 / 255, 140 / 255 },
	baseFogEnd = 280,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"daytime fog floors fogEnd at DAY_MIN_FOG_END (>= 1200) with bright mist color",
	dayFog.fogEnd >= 1200 and dayFog.fogColor[1] > 0.7 and dayFog.exposureCompensation == 0
)

-- Daytime lock keeps 14.5 ClockTime and 0 exposure
local dayLocked = Rules.computeLighting({
	dayPhase = 0.0,
	dayNightEnabled = false,
	weatherEnabled = false,
	weatherId = "Storm",
	baseBrightness = 1.15,
	baseAmbient = { 72 / 255, 80 / 255, 96 / 255 },
	baseOutdoorAmbient = { 92 / 255, 102 / 255, 120 / 255 },
	baseFogEnd = 700,
	clearBrightness = 2.2,
	clearAmbient = clearAmb,
	clearOutdoorAmbient = clearOut,
	clearFogEnd = 2000,
})
check(
	"daytime lock fixes ClockTime = 14.5 with clear brightness and zero exposure offset",
	dayLocked.clockTime == 14.5
		and dayLocked.brightness == 2.2
		and dayLocked.exposureCompensation == 0
		and dayLocked.fogEnd == 2000
)

print(string.format("EnvironmentLightingRules: %d checks passed", checks))
