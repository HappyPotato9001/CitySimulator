--!strict
--[[
	Phase 6 simulation tunables.
	Citizen agents are presentation-only; authoritative population lives on buildings.
	Do not bump SaveConfig.SCHEMA_VERSION for these — agents and events are transient.
]]

local PlayerScaleRules = require(script.Parent.PlayerScaleRules)

local SimulationConfig = {}

----------------------------------------------------------------------
-- Scheduler / history
----------------------------------------------------------------------
SimulationConfig.HISTORY_MAX_SAMPLES = 48 -- in-memory only; not saved
SimulationConfig.HISTORY_SAMPLE_EVERY_TICKS = 1

----------------------------------------------------------------------
-- Population / occupancy hysteresis
----------------------------------------------------------------------
-- Ticks of poor utilities before occupancy drain accelerates
SimulationConfig.UTILITY_OUTAGE_GRACE_TICKS = 3
-- Extra drain fraction of capacity per tick after grace (on top of OCCUPANCY_DRAIN_RATE)
SimulationConfig.UTILITY_OUTAGE_DRAIN_BONUS = 0.06
-- Land value / happiness soft weights for residential fill target (0–1 scale factors)
SimulationConfig.OCCUPANCY_LAND_VALUE_WEIGHT = 0.25
SimulationConfig.OCCUPANCY_ATTRACTIVENESS_FLOOR = 0.35

----------------------------------------------------------------------
-- Employment assignment smoothing (fraction of gap closed per tick)
----------------------------------------------------------------------
SimulationConfig.JOB_ASSIGN_SMOOTHING = 0.45

----------------------------------------------------------------------
-- Demand extras (added to Config demand model)
----------------------------------------------------------------------
SimulationConfig.DEMAND_UTILITY_PENALTY = 18 -- when power/water/sewage served share is low
SimulationConfig.DEMAND_ROAD_PENALTY = 12
SimulationConfig.DEMAND_CONGESTION_PENALTY = 10 -- commercial hurt by congestion
SimulationConfig.DEMAND_UNEMPLOYMENT_RES_PENALTY = 12
SimulationConfig.DEMAND_EDU_COM_BONUS = 12
SimulationConfig.DEMAND_EDU_IND_BONUS = 10

----------------------------------------------------------------------
-- Happiness extras
----------------------------------------------------------------------
SimulationConfig.HAPPINESS_CONGESTION_WEIGHT = 12
SimulationConfig.HAPPINESS_TRANSIT_WEIGHT = 8 -- bonus when transit routes exist & ridership

----------------------------------------------------------------------
-- Land value extras
----------------------------------------------------------------------
SimulationConfig.LAND_VALUE_TRANSIT_RADIUS = 4
SimulationConfig.LAND_VALUE_TRANSIT_BONUS = 12
SimulationConfig.LAND_VALUE_CONGESTION_PENALTY = 8

----------------------------------------------------------------------
-- City events
----------------------------------------------------------------------
SimulationConfig.EVENT_COOLDOWN_TICKS = 8 -- per event type key
SimulationConfig.EVENT_MAX_ACTIVE = 12
SimulationConfig.EVENT_POP_MILESTONE_STEP = 50
SimulationConfig.EVENT_UNEMPLOYMENT_RATIO = 0.35 -- of available workers
SimulationConfig.EVENT_DEFICIT_NET = -50
SimulationConfig.EVENT_CONGESTION_THRESHOLD = 70
SimulationConfig.EVENT_UTILITY_UNSUPPLIED_MIN = 3

----------------------------------------------------------------------
-- Visible pedestrians (presentation pool — not authoritative)
----------------------------------------------------------------------
SimulationConfig.PEDESTRIAN_MAX_ACTIVE = 40
SimulationConfig.PEDESTRIAN_SPAWN_PER_TICK = 6
SimulationConfig.PEDESTRIAN_LIFETIME_SECONDS = 55
SimulationConfig.PEDESTRIAN_SPEED = 6.0
SimulationConfig.PEDESTRIAN_SIZE = Vector3.new(
	PlayerScaleRules.CITIZEN_WIDTH,
	PlayerScaleRules.CITIZEN_BODY_HEIGHT,
	1.15 * PlayerScaleRules.PLAYER_CHARACTER_SCALE
)
SimulationConfig.PEDESTRIAN_COLOR = Color3.fromRGB(210, 185, 160)
SimulationConfig.PEDESTRIAN_Y = PlayerScaleRules.CITIZEN_BODY_HEIGHT / 2
SimulationConfig.PEDESTRIAN_SIDEWALK_OFFSET = 2.2 -- studs off road center toward sidewalk
SimulationConfig.FOLDER_PEDESTRIANS = "Pedestrians"
-- Only spawn if population >= this (avoids empty-city noise)
SimulationConfig.PEDESTRIAN_MIN_POPULATION = 8
-- Phase 11 — destination-aware presentation AI
SimulationConfig.PEDESTRIAN_PURPOSES = { "Home", "Work", "School", "Shop", "Transit", "Recreation" }
SimulationConfig.PEDESTRIAN_INSPECT_RANGE = 14

-- Phase 12 — dayPhase-weighted purpose preferences (weights relative)
-- dayPhase 0–1 from EnvironmentService (0≈midnight)
SimulationConfig.PED_ROUTINE = {
	-- Morning commute (0.22–0.40)
	morning = { Work = 5, School = 5, Transit = 3, Shop = 1, Home = 1, Recreation = 0.5 },
	-- Midday (0.40–0.58)
	midday = { Work = 3, School = 2, Shop = 3, Transit = 2, Recreation = 1, Home = 1 },
	-- Evening (0.58–0.78)
	evening = { Home = 3, Shop = 3, Recreation = 3, Transit = 2, Work = 1 },
	-- Night (else)
	night = { Home = 5, Recreation = 1, Transit = 1, Shop = 0.5, Work = 0.3 },
}

return SimulationConfig
