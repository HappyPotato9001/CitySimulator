local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Rules = require("../src/shared/CameraPresetRules")
local Config = luau.load(fs.readFile("src/shared/Config.luau"), {
	environment = table.clone(roblox),
	injectGlobals = true,
	debugName = "Config",
})()

local presets = Rules.getPresets()
assert(#presets == 7, "Expected 7 camera presets")

local expectedIds = {
	Overview = true,
	Skyline = true,
	Street = true,
	TopDown = true,
	Railfan = true,
	Harbor = true,
	TransitHub = true,
}

for _, preset in presets do
	assert(expectedIds[preset.id] == true, "Unexpected preset id: " .. tostring(preset.id))
	expectedIds[preset.id] = nil
	assert(type(preset.label) == "string" and #preset.label > 0, "Preset label required")
	assert(type(preset.description) == "string" and #preset.description > 0, "Preset description required")
	assert(
		preset.pitchRad >= Config.CAMERA_MIN_PITCH and preset.pitchRad <= Config.CAMERA_MAX_PITCH,
		"Preset pitch out of Config bounds: " .. preset.id
	)
	assert(
		preset.distance >= Config.CAMERA_MIN_DISTANCE and preset.distance <= Config.CAMERA_MAX_DISTANCE,
		"Preset distance out of Config bounds: " .. preset.id
	)
	assert(preset.fov >= Rules.MIN_FOV and preset.fov <= Rules.MAX_FOV, "Preset FOV out of bounds: " .. preset.id)
end

assert(next(expectedIds) == nil, "Missing one or more expected preset IDs")
assert(Rules.getPreset("Unknown") == nil, "Unknown preset should return nil")
assert(Rules.getPreset("Skyline") ~= nil, "Skyline preset should be found")

-- FOV clamping & stepping
assert(Rules.clampFov(10) == Rules.MIN_FOV, "clampFov below min")
assert(Rules.clampFov(120) == Rules.MAX_FOV, "clampFov above max")
assert(Rules.clampFov(0 / 0) == Rules.DEFAULT_FOV, "clampFov NaN fallback")
assert(Rules.clampFov(math.huge) == Rules.DEFAULT_FOV, "clampFov Inf fallback")
assert(Rules.stepFov(32, -5) == Rules.MIN_FOV, "stepFov clamps at min")
assert(Rules.stepFov(82, 5) == Rules.MAX_FOV, "stepFov clamps at max")
assert(Rules.stepFov(58, -5) == 53, "stepFov steps down accurately")

-- Auto-orbit stepping
local yaw0 = 1.25
assert(Rules.stepAutoOrbit(yaw0, 0.5, false, true, false) == yaw0, "inactive photo mode does not orbit")
assert(Rules.stepAutoOrbit(yaw0, 0.5, true, false, false) == yaw0, "disabled orbit does not orbit")
assert(Rules.stepAutoOrbit(yaw0, 0.5, true, true, true) == yaw0, "reduced motion suppresses orbit")
assert(Rules.stepAutoOrbit(yaw0, 0, true, true, false) == yaw0, "zero dt does not orbit")
assert(Rules.stepAutoOrbit(yaw0, -1, true, true, false) == yaw0, "negative dt does not orbit")
assert(Rules.stepAutoOrbit(yaw0, 0 / 0, true, true, false) == yaw0, "NaN dt does not orbit")
local yaw1 = Rules.stepAutoOrbit(yaw0, 0.5, true, true, false, 0.2)
assert(math.abs(yaw1 - 1.35) < 1e-6, "active orbit advances yaw")

-- Bookmarks
assert(Rules.makeBookmark(0, 0, 0, 0, 0.5, 200, 58) == nil, "slot 0 rejected")
assert(Rules.makeBookmark(7, 0, 0, 0, 0.5, 200, 58) == nil, "slot 7 rejected")
assert(Rules.makeBookmark(1.5, 0, 0, 0, 0.5, 200, 58) == nil, "non-integer slot rejected")
assert(Rules.makeBookmark(1, 0 / 0, 0, 0, 0.5, 200, 58) == nil, "NaN focus rejected")
local bm = Rules.makeBookmark(2, 12, -34, 0.75, 0.6, 300, 120)
assert(bm ~= nil, "valid bookmark created")
assert(bm.label == "View 2" and bm.fov == Rules.MAX_FOV, "bookmark label and FOV clamp")

-- Postcard formatting
local cardFull = Rules.formatPostcard("  Harbor Bay  ", 1240, "Metropolis", "Autumn", 14.8)
assert(cardFull.title == "Harbor Bay", "trimmed city name")
assert(
	cardFull.subtitle == "1,240 residents · Metropolis · Autumn · Day 14",
	"full postcard subtitle: " .. cardFull.subtitle
)

local cardMinimal = Rules.formatPostcard("   ", 0, nil, "", 0)
assert(cardMinimal.title == "New City", "blank city name falls back to New City")
assert(cardMinimal.subtitle == "0 residents · Day 1", "minimal postcard subtitle: " .. cardMinimal.subtitle)

print("CameraPresetRules: presets, FOV, auto-orbit, bookmarks, and postcard checks passed")
