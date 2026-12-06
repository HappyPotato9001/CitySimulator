--!strict
--[[
	Phase 5 persistence configuration.
	Schema version must bump when the save blob shape changes.
]]

local SaveConfig = {}

SaveConfig.SCHEMA_VERSION = 6 -- v5: large buildings; v6: optional rail tracks/stations/lines
SaveConfig.LEGACY_SCHEMA_VERSION = 4 -- Saves without large buildings or rail remain v4.
SaveConfig.DATASTORE_NAME = "CitySimulator_City_v1"
SaveConfig.LOCK_STORE_NAME = "CitySimulator_Lock_v1"
SaveConfig.SLOT_INDEX_STORE_NAME = "CitySimulator_SlotIndex_v1"
SaveConfig.KEY_PREFIX = "u_" -- + UserId
SaveConfig.MAX_SAVE_BYTES = 4_194_304 -- Roblox DataStore per-key maximum
SaveConfig.SAVE_WARNING_BYTES = 3_670_016 -- warn at 87.5% to leave headroom

SaveConfig.AUTOSAVE_INTERVAL = 60 -- seconds
SaveConfig.MAX_RETRIES = 4
SaveConfig.RETRY_BASE_DELAY = 0.4
SaveConfig.RETRY_MAX_DELAY = 4
SaveConfig.LOCK_TTL_SECONDS = 90 -- refresh while owner online
SaveConfig.LOCK_HEARTBEAT = 30
SaveConfig.BIND_TO_CLOSE_BUDGET = 8 -- seconds max wait on shutdown
SaveConfig.MAX_ROADS = 20_000
SaveConfig.MAX_ZONES = 20_000
SaveConfig.MAX_BUILDINGS = 8_000
SaveConfig.MAX_CONDUITS = 20_000
SaveConfig.MAX_FACILITIES = 500
SaveConfig.MAX_BUS_STOPS = 200
SaveConfig.MAX_BUS_ROUTES = 50
SaveConfig.MAX_RAIL_SEGMENTS = 16_000
SaveConfig.MAX_RAIL_STATIONS = 128
SaveConfig.MAX_RAIL_LINES = 32
SaveConfig.MAX_CIVIC = 400
SaveConfig.MAX_DISTRICTS = 24
SaveConfig.MAX_TERRAIN_CELLS = 20_000
SaveConfig.MAX_TRAFFIC_CONTROLS = 500
SaveConfig.MAX_ATTRACTIONS = 200
SaveConfig.MAX_TRADE_GATES = 24
SaveConfig.MAX_MONEY = 1_000_000_000
SaveConfig.MIN_MONEY = 0

-- Studio without API Services: keep an in-memory fallback for local testing.
SaveConfig.ALLOW_MEMORY_FALLBACK = true

return SaveConfig
