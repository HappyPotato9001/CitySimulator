local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local rules = require("../src/shared/CityTripRules")
local tick, citizens, state

local function start(home, destination, chains, carPath, busLegs, railRides, streets)
	local graph = {}
	for _, cells in chains do
		for i, x in cells do
			local key = x .. ",0"
			graph[key] = {}
			if i > 1 then
				graph[key][cells[i - 1] .. ",0"] = true
			end
			if i < #cells then
				graph[key][cells[i + 1] .. ",0"] = true
			end
		end
	end
	local city = rb.Instance.new("Folder")
	local clock = 10
	local beat
	state = { watchers = {}, roadRevision = 1, position = rb.Vector3.zero, parkingOpen = streets ~= "full" }
	local function observe(id, cb)
		local listeners = state.watchers[id] or {}
		table.insert(listeners, cb)
		state.watchers[id] = listeners
		return true
	end
	function state.arrive(id, ok)
		for _, cb in state.watchers[id] or {} do
			cb(ok)
		end
	end
	local function parse(k)
		local x, z = string.match(k, "^(%-?%d+),(%-?%d+)$")
		return tonumber(x), tonumber(z)
	end
	local shared = {
		ReleaseConfig = { ENABLE_NEIGHBORHOOD_PILOT = true, ENABLE_STREETS_PILOT = streets ~= nil },
		CityTripRules = rules,
		Config = { GRID_SIZE = 16 },
		PlayerScaleRules = require("../src/shared/PlayerScaleRules"),
		Types = {},
		GridUtil = {
			cellKey = function(x, z)
				return x .. "," .. z
			end,
			parseKey = parse,
			worldToGrid = function(p)
				return math.floor(p.X / 16 + 0.5), math.floor(p.Z / 16 + 0.5)
			end,
			gridToWorld = function(x, z, y)
				return rb.Vector3.new(x * 16, y, z * 16)
			end,
		},
		VisualConfig = { PED_MAX_MED = 2 },
		SimulationConfig = {
			FOLDER_PEDESTRIANS = "Pedestrians",
			PEDESTRIAN_SPEED = 8,
			PEDESTRIAN_SIZE = rb.Vector3.new(1.75, 4.15, 1.15),
			PEDESTRIAN_MAX_ACTIVE = 2,
			PEDESTRIAN_SPAWN_PER_TICK = 2,
			PEDESTRIAN_MIN_POPULATION = 8,
			PED_ROUTINE = { morning = { Home = 0, Shop = 10, Transit = 0 } },
		},
	}
	local modules = {
		MapService = {
			getCityFolder = function()
				return city
			end,
		},
		RoadService = {
			getGraph = function()
				return graph
			end,
			getAllRoadCells = function()
				return {}
			end,
			getPedestrianSurface = function(x, z)
				return if graph[x .. "," .. z] then rb.Vector3.new(x * 16, 0, z) else nil
			end,
			getSpeedLimit = function()
				return 60
			end,
		},
		RoadNetworkService = {
			getGraphVersion = function()
				return state.roadRevision
			end,
			findPathKeys = function()
				return carPath
			end,
			getSegmentStats = function()
				return { congestion = 0 }
			end,
		},
		LandscapingService = {
			availableParking = function(key)
				return state.parkingOpen and key == "8,1"
			end,
			getParkingAccess = function()
				return "8,0"
			end,
			reserveParking = function(key)
				state.reserved = key
				return state.parkingOpen
			end,
			canArriveAtParking = function()
				return state.parkingOpen
			end,
			releaseParking = function(_, parked)
				state.parked = parked
			end,
		},
		BuildingService = {
			getBuildings = function()
				return {
					{ x = home, z = 0, zoneType = "Residential", occupied = 4, operational = true },
					{ x = destination, z = 0, zoneType = "Commercial", level = 1, occupied = 2, operational = true },
				}
			end,
		},
		TransitService = {
			getCitizenBusLegs = function()
				return busLegs
			end,
		},
		RailSimulationService = {
			getCitizenRailRides = function()
				return railRides
			end,
		},
		TrafficSimulationService = {
			spawnVehicle = function()
				return "car1"
			end,
			watchCitizenVehicle = observe,
			getCitizenVehiclePosition = function()
				return state.position
			end,
		},
	}
	local env = table.clone(rb)
	env.os = {
		clock = function()
			return clock
		end,
	}
	env.require = assert
	env.script = { Parent = modules }
	env.game = {
		GetService = function(_, service)
			if service == "RunService" then
				return {
					Heartbeat = {
						Connect = function(_, callback)
							beat = callback
							return {}
						end,
					},
				}
			end
			return { Shared = shared }
		end,
	}
	citizens = luau.load(fs.readFile("src/server/Services/CitizenPresentationService.luau"), {
		debugName = "Neighborhood trip integration",
		environment = env,
		injectGlobals = true,
	})()
	tick = function(seconds)
		for _ = 1, math.ceil(seconds / 0.05) do
			clock += 0.05
			beat(0.05)
		end
	end
	citizens.init()
	tick(0.3)
	citizens.syncFromAggregates({ population = 24 })
end

local function expect(substring)
	local citizen = citizens.getCitizenInfo("p1")
	assert(
		citizen and string.find(citizen.note, substring, 1, true),
		if citizen then citizen.note else "Citizen absent"
	)
end

start(0, 1, { { 0, 1 } }, nil, {}, {})
tick(0.5)
expect("Walking")
tick(2)
expect("Arrived")

start(0, 6, { { 0, 1, 2, 3, 4, 5, 6 } }, { "0,0", "1,0", "2,0", "3,0", "4,0", "5,0", "6,0" }, {}, {})
tick(0.5)
expect("Driving")
state.position = rb.Vector3.new(6 * 16, 0, 0)
tick(0.15)
state.arrive("car1", true)
tick(0.15)
expect("Arrived")

local bus = { id = "Feeder:1", first = "1,0", last = "20,0", seconds = 22, wait = 8, departure = nil }
local rail = {
	first = { queue = rb.Vector3.new(21 * 16, 0, 0) },
	last = { queue = rb.Vector3.new(40 * 16, 0, 0) },
	coach = {
		Parent = true,
		GetPivot = function()
			return rb.CFrame.new(21 * 16, 1, 0)
		end,
	},
	seconds = 10,
	wait = 6,
	lineId = "Town connector",
	openAt = nil,
}
start(0, 41, { { 0, 1 }, { 20, 21 }, { 40, 41 } }, nil, { bus }, { T1 = rail })
tick(3)
expect("Waiting for bus")
expect("Bus + train")
bus.departure = "bus1"
tick(0.5)
expect("Riding the bus")
state.position = rb.Vector3.new(20 * 16, 0, 0)
tick(0.25)
state.arrive("bus1", true)
tick(3)
expect("Waiting for train")
rail.openAt = 1
tick(0.5)
expect("Riding the train")
rail.openAt = nil
tick(1)
rail.openAt = 2
tick(3)
expect("Arrived")
assert(citizens.getRailRidership()["Town connector"] >= 1)

start(0, 1, { { 0, 1 } }, nil, {}, {})
tick(0.5)
state.roadRevision += 1
tick(0.4)
expect("Street network changed")

local shoppingStreet = { { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 } }
local toLot = { "0,0", "1,0", "2,0", "3,0", "4,0", "5,0", "6,0", "7,0", "8,0" }
start(0, 9, shoppingStreet, toLot, {}, {}, true)
tick(0.5)
expect("Driving")
assert(state.reserved == "8,1")
state.position = rb.Vector3.new(8 * 16, 0, 0)
tick(0.2)
state.arrive("car1", true)
tick(0.25)
expect("Walking")
tick(5)
expect("Arrived")
assert(state.parked and citizens.getStreetTripStats() >= 1)

start(0, 9, shoppingStreet, toLot, {}, {}, true)
tick(0.5)
expect("Driving")
state.parkingOpen = false
state.position = rb.Vector3.new(8 * 16, 0, 0)
tick(0.2)
state.arrive("car1", true)
tick(0.4)
expect("Parking access closed")
expect("Walking")
tick(3)
expect("Arrived")

start(0, 9, shoppingStreet, toLot, {}, {}, "full")
tick(0.5)
expect("Walking")
assert(not state.reserved)
print("Neighborhood trips: walking, driving, bus-to-train transfer, parking egress, and closure recovery passed.")
