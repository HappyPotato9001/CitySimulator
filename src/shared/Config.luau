--!strict
--[[
	Central configuration for City Simulator.
	All costs, sizes, colors, and tunable gameplay values live here.
	Server never trusts client-supplied prices — it reads from this module.
]]

local Config = {}

----------------------------------------------------------------------
-- Map & Grid
----------------------------------------------------------------------
Config.GRID_SIZE = 32 -- studs per cell (1:1 standard R15 player scale, ~3.2 studs/m)
Config.MAP_CELLS = 405 -- cells per side (12,960 studs with GRID_SIZE 32; preserves map area)
Config.MAP_HEIGHT = 0 -- Y of build surface
Config.GROUND_THICKNESS = 2

----------------------------------------------------------------------
-- Economy / construction
----------------------------------------------------------------------
Config.STARTING_MONEY = 100_000
Config.ROAD_COST_PER_CELL = 100
Config.ZONE_COST_PER_CELL = 50
Config.BULLDOZE_ROAD_REFUND_PERCENT = 0.25
Config.BULLDOZE_ZONE_REFUND_PERCENT = 0
Config.BULLDOZE_BUILDING_REFUND_PERCENT = 0.10

----------------------------------------------------------------------
-- Tax rates (percent). Editable via budget UI; server clamps.
----------------------------------------------------------------------
Config.DEFAULT_TAX_RESIDENTIAL = 9 -- %
Config.DEFAULT_TAX_COMMERCIAL = 11
Config.DEFAULT_TAX_INDUSTRIAL = 10
Config.TAX_RATE_MIN = 0
Config.TAX_RATE_MAX = 20

-- Revenue per occupied unit per simulation tick at 10% tax baseline.
Config.TAX_PER_RESIDENT = 2.5
Config.TAX_PER_COMMERCIAL_JOB = 6.0
Config.TAX_PER_INDUSTRIAL_JOB = 5.0
-- Level multiplier: revenue *= 1 + (level-1) * this
Config.TAX_LEVEL_BONUS = 0.18

-- Recurring expenses per simulation tick
Config.ROAD_MAINTENANCE_PER_CELL = 0.35
Config.BUILDING_MAINTENANCE = {
	[1] = 1.5,
	[2] = 3.0,
	[3] = 5.5,
	[4] = 9.0,
	[5] = 14.0,
}

----------------------------------------------------------------------
-- Roads
----------------------------------------------------------------------
Config.ROAD_WIDTH = 28.8
Config.ROAD_HEIGHT = 0.4
Config.ROAD_Y_OFFSET = 0.2
Config.MAX_ROAD_LENGTH_CELLS = 64
Config.ROAD_COLOR = Color3.fromRGB(55, 55, 60)
Config.ROAD_INTERSECT_COLOR = Color3.fromRGB(70, 70, 78)
Config.PREVIEW_VALID_COLOR = Color3.fromRGB(80, 200, 120)
Config.PREVIEW_INVALID_COLOR = Color3.fromRGB(220, 70, 70)
Config.PREVIEW_TRANSPARENCY = 0.45

----------------------------------------------------------------------
-- Zoning
----------------------------------------------------------------------
Config.ZONE_HEIGHT = 0.15
Config.ZONE_Y_OFFSET = 0.08
Config.ZONE_TRANSPARENCY = 0.55
Config.MAX_ZONE_AREA_CELLS = 100

Config.ZONE_COLORS = {
	Residential = Color3.fromRGB(70, 180, 90),
	Commercial = Color3.fromRGB(70, 120, 220),
	Industrial = Color3.fromRGB(220, 180, 60),
}

Config.ZONE_COLORS_EMPTY = {
	Residential = Color3.fromRGB(50, 130, 65),
	Commercial = Color3.fromRGB(50, 90, 170),
	Industrial = Color3.fromRGB(170, 140, 45),
}

----------------------------------------------------------------------
-- Buildings (generated Parts) — levels 1..5
----------------------------------------------------------------------
Config.BUILDING_MAX_LEVEL = 5
Config.BUILDING_Y_OFFSET = 0.25
Config.BUILDING_GROW_MAX_PER_TICK = 6
Config.BUILDING_UPGRADE_MAX_PER_TICK = 4

-- Capacity = residents (R) or job slots (C/I)
Config.BUILDING_LEVELS = {
	[1] = { sizeScale = 0.65, height = 12, capacity = 4, colorDarken = 0 },
	[2] = { sizeScale = 0.72, height = 22, capacity = 8, colorDarken = 0.05 },
	[3] = { sizeScale = 0.80, height = 34, capacity = 14, colorDarken = 0.10 },
	[4] = { sizeScale = 0.88, height = 52, capacity = 22, colorDarken = 0.15 },
	[5] = { sizeScale = 0.95, height = 76, capacity = 34, colorDarken = 0.22 },
}

Config.BUILDING_COLORS = {
	Residential = Color3.fromRGB(120, 200, 140),
	Commercial = Color3.fromRGB(100, 150, 230),
	Industrial = Color3.fromRGB(200, 170, 90),
}

Config.ABANDONED_COLOR = Color3.fromRGB(90, 85, 80)

-- Occupancy change per tick (fraction of capacity), scaled by conditions
Config.OCCUPANCY_FILL_RATE = 0.18
Config.OCCUPANCY_DRAIN_RATE = 0.12

-- Upgrade: accumulate progress 0→1 when demand/conditions good
Config.UPGRADE_PROGRESS_PER_TICK = 0.22
Config.UPGRADE_MIN_DEMAND = 45
Config.UPGRADE_MIN_HAPPINESS = 35
Config.UPGRADE_MIN_LAND_VALUE = 30

-- Abandonment: accumulate when bad conditions; recover when good
Config.ABANDON_PROGRESS_PER_TICK = 0.15
Config.ABANDON_RECOVER_PER_TICK = 0.20
Config.ABANDON_LOW_DEMAND = 20
Config.ABANDON_LOW_HAPPINESS = 25

-- New building growth: chance scaled by demand (demand/100)
Config.GROW_BASE_CHANCE = 0.35
Config.GROW_MIN_DEMAND = 25
Config.FIRST_HOME_MIN_DEMAND = 25

Config.STATUS_INDICATOR_SIZE = UDim2.fromOffset(28, 28)
Config.STATUS_COLORS = {
	NoRoad = Color3.fromRGB(255, 80, 80),
	NoPower = Color3.fromRGB(255, 220, 60),
	NoWater = Color3.fromRGB(80, 160, 255),
	NoSewage = Color3.fromRGB(160, 120, 70),
	NoDemand = Color3.fromRGB(180, 180, 180),
	Abandoned = Color3.fromRGB(120, 100, 90),
	Vacant = Color3.fromRGB(200, 200, 120),
	Ok = Color3.fromRGB(80, 220, 120),
}

----------------------------------------------------------------------
-- Workforce / employment
----------------------------------------------------------------------
-- Fraction of residential population that is available to work
Config.WORKFORCE_RATIO = 0.55
-- How job openings are split when allocating workers (weights)
Config.JOB_FILL_COMMERCIAL_WEIGHT = 1.0
Config.JOB_FILL_INDUSTRIAL_WEIGHT = 1.0

----------------------------------------------------------------------
-- Demand (0–100). See DemandService for formula explanation.
----------------------------------------------------------------------
Config.DEMAND_BASE = 40
Config.DEMAND_RES_HOUSING_WEIGHT = 45 -- shortage of vacant homes raises demand
Config.DEMAND_RES_VACANCY_PENALTY = 35 -- excess empty homes lowers demand
Config.DEMAND_RES_HAPPINESS_WEIGHT = 15
Config.DEMAND_RES_TAX_PENALTY = 1.2 -- per tax % point above 8

Config.DEMAND_COM_POP_WEIGHT = 40 -- population needing shops
Config.DEMAND_COM_VACANCY_PENALTY = 40 -- vacant shop jobs lower demand
Config.DEMAND_COM_WORKER_BONUS = 15 -- employed workers support shops
Config.DEMAND_COM_TAX_PENALTY = 1.0

Config.DEMAND_IND_JOB_NEED_WEIGHT = 40 -- unemployment with few vacancies → need jobs
Config.DEMAND_IND_VACANCY_PENALTY = 45 -- many vacant factory jobs → less demand for more industry
Config.DEMAND_IND_TAX_PENALTY = 1.0
-- Blend toward raw demand each tick to avoid wild oscillation (0–1)
Config.DEMAND_SMOOTHING = 0.35

----------------------------------------------------------------------
-- Happiness (0–100)
----------------------------------------------------------------------
Config.HAPPINESS_BASE = 55
Config.HAPPINESS_EMPLOYMENT_WEIGHT = 25
Config.HAPPINESS_HOUSING_WEIGHT = 20
Config.HAPPINESS_TAX_WEIGHT = 20 -- high taxes hurt
Config.HAPPINESS_LAND_VALUE_WEIGHT = 10
Config.HAPPINESS_ROAD_ACCESS_WEIGHT = 10 -- share of buildings with road access
Config.HAPPINESS_SMOOTHING = 0.35 -- blend toward new value each tick (gradual)
Config.HAPPINESS_IDEAL_TAX = 9 -- average tax % that feels "fair"

----------------------------------------------------------------------
-- Land value (0–100)
----------------------------------------------------------------------
Config.LAND_VALUE_BASE = 25
Config.LAND_VALUE_ROAD_BONUS = 20
Config.LAND_VALUE_NEIGHBOR_RADIUS = 3 -- cells
Config.LAND_VALUE_NEIGHBOR_DEV_BONUS = 4 -- per developed neighbor (capped)
Config.LAND_VALUE_NEIGHBOR_CAP = 30
Config.LAND_VALUE_HAPPINESS_WEIGHT = 0.25
Config.LAND_VALUE_MIXED_USE_BONUS = 8 -- different zone type nearby
Config.LAND_VALUE_ABANDONED_PENALTY = 15
Config.LAND_VALUE_UPDATE_EVERY_N_TICKS = 1 -- Phase 2: every tick is fine at city scale

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------
Config.CAMERA_MIN_DISTANCE = 80
Config.CAMERA_MAX_DISTANCE = 4800
Config.CAMERA_DEFAULT_DISTANCE = 640
Config.CAMERA_MIN_PITCH = math.rad(20)
Config.CAMERA_MAX_PITCH = math.rad(80)
Config.CAMERA_DEFAULT_PITCH = math.rad(45)
Config.CAMERA_STREET_PITCH = math.rad(32) -- auto-tilt when zoomed in (CS2 street feel)
Config.CAMERA_PAN_SPEED = 1.15
Config.CAMERA_ZOOM_SPEED = 36
Config.CAMERA_ROTATE_SPEED = 0.005
Config.CAMERA_EDGE_PAN_MARGIN = 24
Config.CAMERA_EDGE_PAN_SPEED = 240
Config.CAMERA_BOUNDS_PADDING = 160
Config.CAMERA_SMOOTHING = 12
Config.CAMERA_ZOOM_SMOOTHING = 10
Config.CAMERA_FOV_NEAR = 68 -- close / street
Config.CAMERA_FOV_FAR = 52 -- bird's-eye
Config.CAMERA_AUTO_TILT_STRENGTH = 0.22 -- soft CS2 zoom tilt; orbit drag still wins

----------------------------------------------------------------------
-- Simulation
----------------------------------------------------------------------
Config.SIM_TICK_INTERVAL = 5
Config.DEFAULT_SIM_SPEED = 1
Config.DAYS_PER_TICK = 1

----------------------------------------------------------------------
-- UI (prefer Shared.Theme; these remain for legacy references)
----------------------------------------------------------------------
Config.UI_TOPBAR_HEIGHT = 48
Config.UI_TOOLBAR_HEIGHT = 88
Config.UI_PANEL_WIDTH = 312
Config.UI_BG = Color3.fromRGB(18, 20, 24)
Config.UI_BG_ALT = Color3.fromRGB(36, 41, 52)
Config.UI_ACCENT = Color3.fromRGB(72, 148, 210)
Config.UI_TEXT = Color3.fromRGB(236, 240, 246)
Config.UI_TEXT_DIM = Color3.fromRGB(148, 158, 174)
Config.UI_DANGER = Color3.fromRGB(220, 78, 78)
Config.UI_SUCCESS = Color3.fromRGB(72, 190, 120)
Config.UI_SOUNDS_DEFAULT = false

----------------------------------------------------------------------
-- Folders / naming
----------------------------------------------------------------------
Config.FOLDER_CITY = "City"
Config.FOLDER_ROADS = "Roads"
Config.FOLDER_ZONES = "Zones"
Config.FOLDER_BUILDINGS = "Buildings"
Config.FOLDER_PREVIEW = "PlacementPreview"
Config.FOLDER_GROUND = "Ground"
Config.FOLDER_UTILITIES = "Utilities"
Config.FOLDER_VEHICLES = "Vehicles"
Config.FOLDER_TRANSIT = "Transit"

return Config
