--!strict
--[[
	Phase 4 traffic & transit configuration.
	Speeds are studs/second. Capacities are vehicles per road cell.
	Trip rates are attempts per simulation tick (bounded).
]]

local TrafficConfig = {}

----------------------------------------------------------------------
-- Simulation cadence
----------------------------------------------------------------------
TrafficConfig.VEHICLE_STEP_HZ = 20 -- fixed-step vehicle updates per second
TrafficConfig.MAX_ACTIVE_VEHICLES = 96
TrafficConfig.MAX_PATHFINDS_PER_TICK = 12
TrafficConfig.MAX_TRIPS_PER_TICK = 8
TrafficConfig.PATH_CACHE_HINT = true -- RoadNetworkService caches paths until graph changes
TrafficConfig.METRICS_REFRESH_INTERVAL = 0.5 -- seconds between congestion metric rebuilds
TrafficConfig.DEBUG = false
TrafficConfig.DEBUG_LOG_INTERVAL = 5 -- seconds between debug summaries

----------------------------------------------------------------------
-- Road edges
----------------------------------------------------------------------
TrafficConfig.DEFAULT_SPEED_LIMIT = 46 -- studs/s along road centerline
TrafficConfig.CELL_CAPACITY = 2 -- vehicles that may occupy one road cell
TrafficConfig.INTERSECTION_CAPACITY = 1
TrafficConfig.CONGESTION_SPEED_FLOOR = 0.25 -- fraction of speed at full congestion
TrafficConfig.TURN_PENALTY = 0.35 -- A* cost add for direction changes
TrafficConfig.CONGESTION_COST_WEIGHT = 1.5 -- extra A* cost from congestion (0–1)

----------------------------------------------------------------------
-- Vehicle visuals / motion
----------------------------------------------------------------------
TrafficConfig.CAR_SIZE = Vector3.new(1.4, 0.7, 2.4)
TrafficConfig.VAN_SIZE = Vector3.new(1.6, 1.1, 2.8)
TrafficConfig.TRUCK_SIZE = Vector3.new(1.8, 1.4, 3.6)
TrafficConfig.BUS_SIZE = Vector3.new(2.0, 1.6, 5.2)
TrafficConfig.LANE_OFFSET = 5.0 -- lane center to the right of travel (fits 20-stud Standard road)
TrafficConfig.DESPAWN_GRACE = 0.5

TrafficConfig.CAR_COLORS = {
	Color3.fromRGB(220, 70, 70),
	Color3.fromRGB(70, 120, 220),
	Color3.fromRGB(240, 200, 60),
	Color3.fromRGB(90, 90, 95),
	Color3.fromRGB(240, 240, 245),
	Color3.fromRGB(50, 160, 90),
	Color3.fromRGB(36, 52, 82),
	Color3.fromRGB(142, 152, 164),
	Color3.fromRGB(128, 36, 44),
	Color3.fromRGB(214, 198, 172),
}
TrafficConfig.BUS_COLOR = Color3.fromRGB(40, 90, 180)
TrafficConfig.TRUCK_COLOR = Color3.fromRGB(180, 140, 60)
TrafficConfig.VAN_COLOR = Color3.fromRGB(160, 160, 170)

----------------------------------------------------------------------
-- Trip generation (per sim tick)
----------------------------------------------------------------------
-- Approximate private trips from city activity (not 1:1 with residents).
TrafficConfig.TRIPS_PER_100_RESIDENTS = 2.5
TrafficConfig.TRIPS_PER_100_COM_JOBS = 1.8
TrafficConfig.TRIPS_PER_100_IND_JOBS = 1.2
TrafficConfig.RUSH_HOUR_TRIP_MULT = 1.35
TrafficConfig.TRANSIT_DEMAND_REDUCTION = 0.35 -- fraction of private trips removed by ridership
TrafficConfig.MIN_TRIP_DISTANCE_CELLS = 3

----------------------------------------------------------------------
-- Congestion overlay
----------------------------------------------------------------------
TrafficConfig.OVERLAY_TRANSPARENCY = 0.35
TrafficConfig.CONGESTION_LOW = Color3.fromRGB(80, 180, 90)
TrafficConfig.CONGESTION_MED = Color3.fromRGB(230, 180, 50)
TrafficConfig.CONGESTION_HIGH = Color3.fromRGB(220, 70, 60)

----------------------------------------------------------------------
-- Bus stops & routes
----------------------------------------------------------------------
TrafficConfig.BUS_STOP_COST = 2_500
TrafficConfig.BUS_STOP_MAINTENANCE = 4 -- per stop per sim tick
TrafficConfig.BUS_STOP_REFUND = 0.20
TrafficConfig.BUS_STOP_COLOR = Color3.fromRGB(50, 110, 200)

TrafficConfig.ROUTE_CREATE_COST = 1_500 -- flat cost to create a named route
TrafficConfig.ROUTE_OPERATING_COST = 18 -- per active route per sim tick
TrafficConfig.ROUTE_BUS_COST = 6 -- per assigned bus per tick
TrafficConfig.DEFAULT_BUSES_PER_ROUTE = 2
TrafficConfig.MAX_BUSES_PER_ROUTE = 4
TrafficConfig.MAX_STOPS_PER_ROUTE = 16
TrafficConfig.BUS_DWELL_SECONDS = 2.5
TrafficConfig.TICKET_REVENUE_ENABLED = true
TrafficConfig.TICKET_REVENUE_PER_PASSENGER = 0.08 -- Phase 9: modest fare income from ridership

TrafficConfig.PASSENGERS_PER_STOP_BASE = 4
TrafficConfig.PASSENGERS_PER_NEARBY_RESIDENT = 0.08
TrafficConfig.PASSENGER_RADIUS_CELLS = 6
TrafficConfig.BUS_CAPACITY = 40
TrafficConfig.MAX_WAITING_PER_STOP = 60

----------------------------------------------------------------------
-- Folders
----------------------------------------------------------------------
TrafficConfig.FOLDER_VEHICLES = "Vehicles"
TrafficConfig.FOLDER_TRANSIT = "Transit"
TrafficConfig.FOLDER_BUS_STOPS = "BusStops"

return TrafficConfig
