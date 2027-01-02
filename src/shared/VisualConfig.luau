--!strict
--[[
	Phase 10 — visual style, day/night, weather, street furniture, quality caps.
	Cosmetic-first; gameplay impacts stay small and configurable.
]]

local VisualConfig = {}

----------------------------------------------------------------------
-- Quality / performance
----------------------------------------------------------------------
VisualConfig.QUALITY_LOW = 1
VisualConfig.QUALITY_MEDIUM = 2
VisualConfig.QUALITY_HIGH = 3
VisualConfig.DEFAULT_QUALITY = 2

VisualConfig.MAX_STREET_LIGHTS = 140
VisualConfig.MAX_STREET_TREES = 220
VisualConfig.MAX_BENCHES = 72
VisualConfig.FURNITURE_EVERY_N_CELLS = 2 -- denser streetscape for a livelier city
VisualConfig.TREE_EVERY_N_CELLS = 3
VisualConfig.LIGHT_EVERY_N_CELLS = 4

VisualConfig.PED_MAX_LOW = 18
VisualConfig.PED_MAX_MED = 52
VisualConfig.PED_MAX_HIGH = 70

VisualConfig.VEHICLE_VISUAL_LOW = 36
VisualConfig.VEHICLE_VISUAL_MED = 72
VisualConfig.VEHICLE_VISUAL_HIGH = 96

----------------------------------------------------------------------
-- Day / night (client Lighting driven from server clock fraction)
----------------------------------------------------------------------
-- One sim day advances day counter; we also track a continuous dayPhase 0–1
VisualConfig.DAY_SECONDS_REAL = 180 -- real seconds for full day cycle at sim speed 1
VisualConfig.NIGHT_START = 0.78 -- fraction of day (dusk)
VisualConfig.NIGHT_END = 0.22 -- dawn
VisualConfig.STREETLIGHT_ON_FROM = 0.72
VisualConfig.STREETLIGHT_ON_TO = 0.28
VisualConfig.WINDOW_GLOW_FROM = 0.7
VisualConfig.WINDOW_GLOW_TO = 0.32
VisualConfig.NIGHT_MIN_BRIGHTNESS = 1.8
VisualConfig.NIGHT_MIN_AMBIENT = Color3.fromRGB(122, 134, 154)
VisualConfig.NIGHT_MIN_OUTDOOR_AMBIENT = Color3.fromRGB(142, 158, 182)
VisualConfig.NIGHT_COLOR_SHIFT_TOP = Color3.fromRGB(175, 198, 238)
VisualConfig.NIGHT_MIN_FOG_END = 1600
VisualConfig.NIGHT_EXPOSURE_COMPENSATION = 0.25
VisualConfig.NIGHT_LIGHT_POOL_MED = 8
VisualConfig.NIGHT_LIGHT_POOL_HIGH = 14
VisualConfig.NIGHT_LIGHT_RADIUS = 90
VisualConfig.NIGHT_LIGHT_RANGE = 26
VisualConfig.NIGHT_LIGHT_BRIGHTNESS = 1.35
VisualConfig.STATION_NIGHT_GLOW_BRIGHTNESS = 1.6
VisualConfig.CROSSING_FLASHER_HZ = 1.8

----------------------------------------------------------------------
-- Weather
----------------------------------------------------------------------
export type WeatherId = "Clear" | "Cloudy" | "Rain" | "HeavyRain" | "Fog" | "Storm"

VisualConfig.WEATHER_ORDER = { "Clear", "Cloudy", "Rain", "HeavyRain", "Fog", "Storm" }

VisualConfig.WEATHER = {
	Clear = {
		id = "Clear",
		displayName = "Clear",
		weight = 40,
		minTicks = 4,
		maxTicks = 12,
		brightness = 2.2,
		ambient = Color3.fromRGB(90, 95, 110),
		outdoorAmbient = Color3.fromRGB(120, 125, 135),
		fogEnd = 4800,
		rainRate = 0,
		wind = 0.1,
		roadSpeedMult = 1,
		visibility = 1,
		tourismMult = 1.05,
		happinessDelta = 0,
	},
	Cloudy = {
		id = "Cloudy",
		displayName = "Cloudy",
		weight = 25,
		minTicks = 3,
		maxTicks = 10,
		brightness = 1.6,
		ambient = Color3.fromRGB(85, 90, 100),
		outdoorAmbient = Color3.fromRGB(100, 105, 115),
		fogEnd = 3000,
		rainRate = 0,
		wind = 0.25,
		roadSpeedMult = 0.98,
		visibility = 0.9,
		tourismMult = 0.95,
		happinessDelta = 0,
	},
	Rain = {
		id = "Rain",
		displayName = "Rain",
		weight = 15,
		minTicks = 3,
		maxTicks = 8,
		brightness = 1.3,
		ambient = Color3.fromRGB(70, 78, 90),
		outdoorAmbient = Color3.fromRGB(85, 95, 105),
		fogEnd = 900,
		rainRate = 40,
		wind = 0.4,
		roadSpeedMult = 0.88,
		visibility = 0.75,
		tourismMult = 0.85,
		happinessDelta = -1,
	},
	HeavyRain = {
		id = "HeavyRain",
		displayName = "Heavy Rain",
		weight = 8,
		minTicks = 2,
		maxTicks = 5,
		brightness = 1.25,
		ambient = Color3.fromRGB(78, 86, 100),
		outdoorAmbient = Color3.fromRGB(98, 108, 124),
		fogEnd = 750,
		rainRate = 90,
		wind = 0.6,
		roadSpeedMult = 0.78,
		visibility = 0.55,
		tourismMult = 0.7,
		happinessDelta = -2,
	},
	Fog = {
		id = "Fog",
		displayName = "Fog",
		weight = 8,
		minTicks = 2,
		maxTicks = 6,
		brightness = 1.4,
		ambient = Color3.fromRGB(100, 105, 110),
		outdoorAmbient = Color3.fromRGB(130, 135, 140),
		fogEnd = 650,
		rainRate = 0,
		wind = 0.05,
		roadSpeedMult = 0.85,
		visibility = 0.45,
		tourismMult = 0.8,
		happinessDelta = -1,
	},
	Storm = {
		id = "Storm",
		displayName = "Storm",
		weight = 4,
		minTicks = 2,
		maxTicks = 4,
		brightness = 1.15,
		ambient = Color3.fromRGB(72, 80, 96),
		outdoorAmbient = Color3.fromRGB(92, 102, 120),
		fogEnd = 700,
		rainRate = 120,
		wind = 0.85,
		roadSpeedMult = 0.7,
		visibility = 0.4,
		tourismMult = 0.55,
		happinessDelta = -4,
	},
} :: {
	[string]: {
		id: string,
		displayName: string,
		weight: number,
		minTicks: number,
		maxTicks: number,
		brightness: number,
		ambient: Color3,
		outdoorAmbient: Color3,
		fogEnd: number,
		rainRate: number,
		wind: number,
		roadSpeedMult: number,
		visibility: number,
		tourismMult: number,
		happinessDelta: number,
	},
}

VisualConfig.WEATHER_TRANSITION_SECONDS = 8
VisualConfig.MANUAL_WEATHER_OVERRIDE = nil :: string? -- set via remote for testing

----------------------------------------------------------------------
-- District architectural themes
----------------------------------------------------------------------
export type ArchThemeId = "Suburban" | "Traditional" | "Modern" | "Downtown" | "Industrial" | "HighStreet" | "Historic"

VisualConfig.ARCH_THEMES = {
	Suburban = {
		id = "Suburban",
		displayName = "Suburban",
		heightScale = 0.85,
		saturation = 0.92,
		windowDensity = 0.9,
		preferBrick = true,
		streetTrees = true,
		streetBenches = false,
		description = "Lower profiles, greener streets, brick homes.",
	},
	Traditional = {
		id = "Traditional",
		displayName = "Traditional",
		heightScale = 0.95,
		saturation = 0.88,
		windowDensity = 1,
		preferBrick = true,
		streetTrees = true,
		streetBenches = true,
		description = "Classic masonry, modest detailing.",
	},
	Modern = {
		id = "Modern",
		displayName = "Modern",
		heightScale = 1.05,
		saturation = 0.75,
		windowDensity = 1.25,
		preferBrick = false,
		streetTrees = true,
		streetBenches = true,
		description = "Glass-heavy facades and clean lines.",
	},
	Downtown = {
		id = "Downtown",
		displayName = "Downtown",
		heightScale = 1.2,
		saturation = 0.7,
		windowDensity = 1.35,
		preferBrick = false,
		streetTrees = false,
		streetBenches = true,
		description = "Taller masses, denser windows, urban furniture.",
	},
	Industrial = {
		id = "Industrial",
		displayName = "Industrial",
		heightScale = 1.0,
		saturation = 0.65,
		windowDensity = 0.7,
		preferBrick = false,
		streetTrees = false,
		streetBenches = false,
		description = "Utilitarian metal and concrete streetscape.",
	},
	HighStreet = {
		id = "HighStreet",
		displayName = "High Street",
		heightScale = 1.0,
		saturation = 0.95,
		windowDensity = 1.15,
		preferBrick = true,
		streetTrees = true,
		streetBenches = true,
		description = "Active storefronts and pedestrian amenities.",
	},
	Historic = {
		id = "Historic",
		displayName = "Historic",
		heightScale = 0.9,
		saturation = 0.85,
		windowDensity = 0.95,
		preferBrick = true,
		streetTrees = true,
		streetBenches = true,
		description = "Warm tones, traditional roofs, tree-lined streets.",
	},
} :: {
	[string]: {
		id: string,
		displayName: string,
		heightScale: number,
		saturation: number,
		windowDensity: number,
		preferBrick: boolean,
		streetTrees: boolean,
		streetBenches: boolean,
		description: string,
	},
}

VisualConfig.DEFAULT_ARCH_THEME = "Traditional"

----------------------------------------------------------------------
-- Street furniture
----------------------------------------------------------------------
VisualConfig.FOLDER_FURNITURE = "StreetFurniture"
VisualConfig.SIDEWALK_WIDTH = 1.15
VisualConfig.SIDEWALK_COLOR = Color3.fromRGB(145, 145, 148)
VisualConfig.CURB_COLOR = Color3.fromRGB(110, 110, 115)
VisualConfig.TREE_TRUNK = Color3.fromRGB(90, 65, 45)
VisualConfig.TREE_FOLIAGE = Color3.fromRGB(55, 120, 60)
VisualConfig.LAMP_POLE = Color3.fromRGB(55, 55, 60)
VisualConfig.LAMP_GLOW = Color3.fromRGB(255, 230, 170)
VisualConfig.BENCH_COLOR = Color3.fromRGB(100, 75, 55)
VisualConfig.CROSSWALK_COLOR = Color3.fromRGB(230, 230, 235)

----------------------------------------------------------------------
-- Audio (optional asset IDs — empty = silent, game still runs)
----------------------------------------------------------------------
VisualConfig.AUDIO = {
	ambientCity = "", -- rbxassetid://... when available
	ambientRain = "",
	ambientBirds = "",
	volume = 0.25,
}

----------------------------------------------------------------------
-- Folders
----------------------------------------------------------------------
VisualConfig.FOLDER_ENVIRONMENT = "EnvironmentFX"

return VisualConfig
