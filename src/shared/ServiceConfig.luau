--!strict
--[[
	Phase 7 — public services, emergencies, districts, disasters, waste.
	All balance knobs live here.
]]

local ServiceConfig = {}

ServiceConfig.FOLDER_SERVICES = "PublicServices"
ServiceConfig.FOLDER_DISTRICTS = "Districts"
ServiceConfig.FOLDER_INCIDENTS = "Incidents"

----------------------------------------------------------------------
-- Service funding budgets (0.5–1.5 multiplier on base maintenance / effectiveness)
----------------------------------------------------------------------
ServiceConfig.BUDGET_MIN = 0.5
ServiceConfig.BUDGET_MAX = 1.5
ServiceConfig.BUDGET_DEFAULT = 1.0

export type ServiceBudgetKey = "Fire" | "Police" | "Healthcare" | "Education" | "Waste"

ServiceConfig.BUDGET_KEYS = { "Fire", "Police", "Healthcare", "Education", "Waste" } :: { ServiceBudgetKey }

----------------------------------------------------------------------
-- Civic building definitions
----------------------------------------------------------------------
export type CivicDef = {
	kind: string,
	displayName: string,
	category: ServiceBudgetKey,
	cost: number,
	maintenance: number, -- per tick at budget 1.0
	footprint: number, -- cells (1 = single tile)
	radius: number, -- coverage chebyshev cells
	capacity: number, -- engines / beds / students / waste tons
	staffRequired: number,
	color: Color3,
	height: number,
}

ServiceConfig.CIVIC = {
	FireStation = {
		kind = "FireStation",
		displayName = "Fire Station",
		category = "Fire",
		cost = 12_000,
		maintenance = 18,
		footprint = 1,
		radius = 12,
		capacity = 2, -- simultaneous responses
		staffRequired = 8,
		color = Color3.fromRGB(200, 70, 60),
		height = 10.5,
	},
	PoliceStation = {
		kind = "PoliceStation",
		displayName = "Police Station",
		category = "Police",
		cost = 10_000,
		maintenance = 16,
		footprint = 1,
		radius = 14,
		capacity = 2,
		staffRequired = 10,
		color = Color3.fromRGB(60, 90, 180),
		height = 11,
	},
	Clinic = {
		kind = "Clinic",
		displayName = "Clinic",
		category = "Healthcare",
		cost = 8_000,
		maintenance = 12,
		footprint = 1,
		radius = 10,
		capacity = 40, -- patient slots
		staffRequired = 6,
		color = Color3.fromRGB(80, 180, 160),
		height = 8.5,
	},
	Hospital = {
		kind = "Hospital",
		displayName = "Hospital",
		category = "Healthcare",
		cost = 28_000,
		maintenance = 35,
		footprint = 1,
		radius = 16,
		capacity = 120,
		staffRequired = 24,
		color = Color3.fromRGB(100, 200, 190),
		height = 22,
	},
	ElementarySchool = {
		kind = "ElementarySchool",
		displayName = "Elementary School",
		category = "Education",
		cost = 9_000,
		maintenance = 14,
		footprint = 1,
		radius = 10,
		capacity = 60,
		staffRequired = 8,
		color = Color3.fromRGB(220, 180, 70),
		height = 10,
	},
	HighSchool = {
		kind = "HighSchool",
		displayName = "High School",
		category = "Education",
		cost = 16_000,
		maintenance = 22,
		footprint = 1,
		radius = 12,
		capacity = 100,
		staffRequired = 14,
		color = Color3.fromRGB(200, 150, 50),
		height = 15,
	},
	University = {
		kind = "University",
		displayName = "University",
		category = "Education",
		cost = 40_000,
		maintenance = 45,
		footprint = 1,
		radius = 18,
		capacity = 200,
		staffRequired = 30,
		color = Color3.fromRGB(160, 100, 200),
		height = 24,
	},
	WasteDepot = {
		kind = "WasteDepot",
		displayName = "Waste Collection Depot",
		category = "Waste",
		cost = 7_500,
		maintenance = 10,
		footprint = 1,
		radius = 14,
		capacity = 80, -- processing per tick
		staffRequired = 6,
		color = Color3.fromRGB(110, 120, 90),
		height = 8,
	},
	RecyclingCenter = {
		kind = "RecyclingCenter",
		displayName = "Recycling Center",
		category = "Waste",
		cost = 14_000,
		maintenance = 16,
		footprint = 1,
		radius = 12,
		capacity = 60,
		staffRequired = 8,
		color = Color3.fromRGB(90, 150, 80),
		height = 11,
	},
	WastePlant = {
		kind = "WastePlant",
		displayName = "Waste Processing Plant",
		category = "Waste",
		cost = 32_000,
		maintenance = 28,
		footprint = 1,
		radius = 16,
		capacity = 200,
		staffRequired = 16,
		color = Color3.fromRGB(100, 110, 70),
		height = 16,
	},
}

ServiceConfig.PLACEABLE_ORDER = {
	"FireStation",
	"PoliceStation",
	"Clinic",
	"Hospital",
	"ElementarySchool",
	"HighSchool",
	"University",
	"WasteDepot",
	"RecyclingCenter",
	"WastePlant",
}

----------------------------------------------------------------------
-- Incidents
----------------------------------------------------------------------
ServiceConfig.FIRE_BASE_CHANCE = 0.012 -- per eligible building per tick
ServiceConfig.FIRE_DENSITY_BONUS = 0.008
ServiceConfig.FIRE_INDUSTRIAL_MULT = 1.6
ServiceConfig.FIRE_COOLDOWN_TICKS = 20
ServiceConfig.FIRE_MAX_ACTIVE = 4
ServiceConfig.FIRE_DAMAGE_PER_TICK = 0.12 -- abandonment progress
ServiceConfig.FIRE_BASE_EXTINGUISH_TICKS = 4
ServiceConfig.FIRE_RESPONSE_SPEED_BONUS = 1.4

ServiceConfig.CRIME_BASE_CHANCE = 0.01
ServiceConfig.CRIME_UNEMPLOYMENT_WEIGHT = 0.4
ServiceConfig.CRIME_HAPPINESS_WEIGHT = 0.35
ServiceConfig.CRIME_COOLDOWN_TICKS = 12
ServiceConfig.CRIME_MAX_ACTIVE = 5
ServiceConfig.CRIME_RESOLVE_TICKS = 3
ServiceConfig.CRIME_HAPPINESS_PENALTY = 4

ServiceConfig.HEALTH_INCIDENT_CHANCE = 0.008
ServiceConfig.HEALTH_COOLDOWN_TICKS = 10
ServiceConfig.HEALTH_MAX_ACTIVE = 3
ServiceConfig.HEALTH_RESOLVE_TICKS = 3

----------------------------------------------------------------------
-- Healthcare / education / waste city metrics
----------------------------------------------------------------------
ServiceConfig.HEALTH_NEED_PER_POP = 0.08 -- demand units per resident
ServiceConfig.EDU_NEED_PER_POP = 0.12
ServiceConfig.WASTE_PER_RESIDENT = 0.35
ServiceConfig.WASTE_PER_JOB = 0.15
ServiceConfig.RECYCLE_EFFICIENCY = 0.45 -- fraction diverted at recycling centers
ServiceConfig.CLEANLINESS_SMOOTHING = 0.3
ServiceConfig.EDUCATION_SMOOTHING = 0.25
ServiceConfig.HEALTHCARE_SMOOTHING = 0.25

-- Happiness penalties when coverage/quality is low (0–100 city scores)
ServiceConfig.HAPPINESS_HEALTH_WEIGHT = 10
ServiceConfig.HAPPINESS_EDU_WEIGHT = 8
ServiceConfig.HAPPINESS_WASTE_WEIGHT = 10
ServiceConfig.HAPPINESS_CRIME_WEIGHT = 8
ServiceConfig.HAPPINESS_FIRE_RISK_WEIGHT = 4

-- Commercial/industrial demand bonus from education (0–100 edu score)
ServiceConfig.DEMAND_EDU_COM_BONUS = 12
ServiceConfig.DEMAND_EDU_IND_BONUS = 10

-- Upgrade gates from services
ServiceConfig.UPGRADE_MIN_HEALTH_COVERAGE = 0.25
ServiceConfig.UPGRADE_MIN_SAFETY_COVERAGE = 0.2
ServiceConfig.UPGRADE_MIN_EDU_COVERAGE = 0.15

----------------------------------------------------------------------
-- Districts
----------------------------------------------------------------------
ServiceConfig.MAX_DISTRICTS = 24
ServiceConfig.MAX_DISTRICT_CELLS = 2_000
ServiceConfig.DISTRICT_PAINT_MAX = 80 -- cells per paint stroke
ServiceConfig.TAX_POLICY_MIN = -5 -- percentage points
ServiceConfig.TAX_POLICY_MAX = 5
ServiceConfig.DISTRICT_COLORS = {
	Color3.fromRGB(72, 148, 210),
	Color3.fromRGB(72, 190, 120),
	Color3.fromRGB(220, 160, 70),
	Color3.fromRGB(180, 100, 200),
	Color3.fromRGB(90, 180, 180),
	Color3.fromRGB(200, 100, 100),
}

----------------------------------------------------------------------
-- Disasters (optional, controlled)
----------------------------------------------------------------------
ServiceConfig.DISASTERS_ENABLED = true
ServiceConfig.EARLY_DISASTER_GRACE_DAYS = 120
ServiceConfig.DISASTER_COOLDOWN_TICKS = 40
ServiceConfig.STORM_CHANCE = 0.04
ServiceConfig.STORM_DURATION_TICKS = 3
ServiceConfig.STORM_POWER_OUTAGE_CHANCE = 0.35
ServiceConfig.MAJOR_FIRE_CHANCE = 0.02 -- rare citywide event spawn attempt
ServiceConfig.FLOOD_CHANCE = 0.025
ServiceConfig.FLOOD_RADIUS = 4

----------------------------------------------------------------------
-- Emergency vehicle visuals
----------------------------------------------------------------------
ServiceConfig.FIRE_ENGINE_COLOR = Color3.fromRGB(220, 50, 40)
ServiceConfig.POLICE_CAR_COLOR = Color3.fromRGB(40, 60, 140)
ServiceConfig.AMBULANCE_COLOR = Color3.fromRGB(240, 240, 245)
ServiceConfig.WASTE_TRUCK_COLOR = Color3.fromRGB(80, 100, 70)

return ServiceConfig
