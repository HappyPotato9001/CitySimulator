--!strict
--[[
	Phase 3 utility configuration.
	Units are abstract "utility units per simulation tick" (same basis as EconomyService taxes).
	Roads do NOT carry electricity, water, or sewage — use explicit conduits.
]]

local UtilityConfig = {}

----------------------------------------------------------------------
-- Network conduit costs (per cell)
----------------------------------------------------------------------
UtilityConfig.POWER_LINE_COST = 80
UtilityConfig.WATER_PIPE_COST = 70
UtilityConfig.SEWAGE_PIPE_COST = 70
UtilityConfig.CONDUIT_MAINTENANCE = 0.15 -- per conduit cell per tick
UtilityConfig.MAX_CONDUIT_LENGTH = 64
UtilityConfig.BULLDOZE_CONDUIT_REFUND = 0.20

----------------------------------------------------------------------
-- Facility definitions
-- size = footprint in cells (square size x size)
-- production = units generated or treated per tick when operational
----------------------------------------------------------------------
UtilityConfig.FACILITIES = {
	SmallPowerPlant = {
		network = "Power",
		role = "Generator",
		displayName = "Small Power Plant",
		size = 1,
		cost = 8_000,
		maintenance = 25,
		production = 120, -- power units / tick
		color = Color3.fromRGB(220, 180, 60),
		height = 14,
	},
	LargePowerPlant = {
		network = "Power",
		role = "Generator",
		displayName = "Large Power Plant",
		size = 2,
		cost = 22_000,
		maintenance = 55,
		production = 400,
		color = Color3.fromRGB(230, 140, 40),
		height = 22,
	},
	Substation = {
		network = "Power",
		role = "Node", -- distribution only
		displayName = "Power Substation",
		size = 1,
		cost = 2_500,
		maintenance = 6,
		production = 0,
		color = Color3.fromRGB(180, 180, 90),
		height = 8,
	},
	WaterTower = {
		network = "Water",
		role = "Generator",
		displayName = "Water Tower",
		size = 1,
		cost = 5_000,
		maintenance = 12,
		production = 100,
		color = Color3.fromRGB(80, 150, 220),
		height = 18,
	},
	WaterPump = {
		network = "Water",
		role = "Generator",
		displayName = "Water Pump",
		size = 1,
		cost = 7_500,
		maintenance = 18,
		production = 180,
		requiresPower = true, -- needs electricity to operate
		color = Color3.fromRGB(60, 130, 200),
		height = 10,
	},
	SewageOutlet = {
		network = "Sewage",
		role = "Treatment",
		displayName = "Sewage Outlet",
		size = 1,
		cost = 4_000,
		maintenance = 10,
		production = 80, -- treatment capacity
		untreatedPenalty = true, -- counts as untreated discharge for happiness
		color = Color3.fromRGB(120, 100, 70),
		height = 6,
	},
	SewagePlant = {
		network = "Sewage",
		role = "Treatment",
		displayName = "Sewage Treatment Plant",
		size = 2,
		cost = 18_000,
		maintenance = 40,
		production = 320,
		requiresPower = true,
		untreatedPenalty = false,
		color = Color3.fromRGB(90, 140, 100),
		height = 12,
	},
}

UtilityConfig.BULLDOZE_FACILITY_REFUND = 0.15

----------------------------------------------------------------------
-- Building consumption / sewage generation (per tick)
-- Residential: per occupied resident
-- Commercial/Industrial: per filled job
-- Plus per-level baseline
----------------------------------------------------------------------
UtilityConfig.POWER_PER_RESIDENT = 0.8
UtilityConfig.POWER_PER_COM_JOB = 1.4
UtilityConfig.POWER_PER_IND_JOB = 2.2
UtilityConfig.POWER_PER_LEVEL = 1.5

UtilityConfig.WATER_PER_RESIDENT = 1.0
UtilityConfig.WATER_PER_COM_JOB = 0.9
UtilityConfig.WATER_PER_IND_JOB = 1.6
UtilityConfig.WATER_PER_LEVEL = 1.0

UtilityConfig.SEWAGE_PER_RESIDENT = 0.9
UtilityConfig.SEWAGE_PER_COM_JOB = 0.7
UtilityConfig.SEWAGE_PER_IND_JOB = 1.2
UtilityConfig.SEWAGE_PER_LEVEL = 0.8

----------------------------------------------------------------------
-- Shortage / recovery penalties
----------------------------------------------------------------------
-- Activity multiplier when missing a required utility (clamped)
UtilityConfig.NO_POWER_ACTIVITY = 0.25
UtilityConfig.NO_WATER_ACTIVITY = 0.40
UtilityConfig.NO_SEWAGE_ACTIVITY = 0.70
UtilityConfig.PARTIAL_SUPPLY_FLOOR = 0.35 -- minimum activity when connected but under-supplied

-- Happiness deductions (added as reasons; weights in HappinessService)
UtilityConfig.HAPPINESS_POWER_PENALTY = 12
UtilityConfig.HAPPINESS_WATER_PENALTY = 10
UtilityConfig.HAPPINESS_SEWAGE_PENALTY = 14
UtilityConfig.HAPPINESS_UNTREATED_PENALTY = 8

----------------------------------------------------------------------
-- Visuals
----------------------------------------------------------------------
UtilityConfig.POWER_LINE_COLOR = Color3.fromRGB(240, 200, 60)
UtilityConfig.WATER_PIPE_COLOR = Color3.fromRGB(70, 140, 220)
UtilityConfig.SEWAGE_PIPE_COLOR = Color3.fromRGB(140, 110, 70)
UtilityConfig.CONDUIT_HEIGHT = 0.35
UtilityConfig.CONDUIT_Y = 0.55
UtilityConfig.OVERLAY_TRANSPARENCY = 0.45

----------------------------------------------------------------------
-- Folders
----------------------------------------------------------------------
UtilityConfig.FOLDER_UTILITIES = "Utilities"
UtilityConfig.FOLDER_POWER = "Power"
UtilityConfig.FOLDER_WATER = "Water"
UtilityConfig.FOLDER_SEWAGE = "Sewage"

return UtilityConfig
