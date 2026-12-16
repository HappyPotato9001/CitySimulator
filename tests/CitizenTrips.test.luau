-- Headless trip lifecycle against deterministic road geometry and train doors.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local scale = require("../src/shared/PlayerScaleRules")
local city = rb.Instance.new("Folder")
local beat
local graphVersion = 1
local now = 100
local randomIndex = 0
local fakeMath = table.clone(math)
local rolls = { 0, 0.999, 0.5 }
fakeMath.random = function()
	randomIndex += 1
	return rolls[(randomIndex - 1) % #rolls + 1]
end
local trainPose = rb.CFrame.new(0, 1.4, 3)
local ride = {
	coach = {
		Parent = city,
		GetPivot = function()
			return trainPose
		end,
	},
	first = { queue = rb.Vector3.new(2, 0, 4), door = rb.Vector3.new(2, 0, 2) },
	last = { queue = rb.Vector3.new(112, 0, 4), door = rb.Vector3.new(112, 0, 2) },
	openAt = nil,
}
local rides = { t1 = ride }
local cityRoads = {}
local graph = {}
for x = 0, 7 do
	local key = x .. ",0"
	graph[key] = {}
	if x > 0 then
		graph[key][(x - 1) .. ",0"] = true
	end
	if x < 7 then
		graph[key][(x + 1) .. ",0"] = true
	end
	table.insert(cityRoads, { x = x, z = 0 })
end
local deps = {
	MapService = {
		getCityFolder = function()
			return city
		end,
	},
	RoadService = {
		getGraph = function()
			return graph
		end,
		getPedestrianSurface = function(x, z)
			return if graph[x .. "," .. z] then rb.Vector3.new(x * 16, 0, z) else nil
		end,
		getAllRoadCells = function()
			return cityRoads
		end,
	},
	RoadNetworkService = {
		getGraphVersion = function()
			return graphVersion
		end,
	},
	RailSimulationService = {
		getCitizenRailRides = function()
			return rides
		end,
	},
	BuildingService = {
		getBuildings = function()
			return {}
		end,
	},
}
local weights = { Transit = 1 }
local shared = {
	Config = { GRID_SIZE = 16 },
	PlayerScaleRules = scale,
	ReleaseConfig = { ENABLE_NEIGHBORHOOD_PILOT = false },
	CityTripRules = require("../src/shared/CityTripRules"),
	SimulationConfig = {
		FOLDER_PEDESTRIANS = "Pedestrians",
		PEDESTRIAN_SPEED = 7.5,
		PEDESTRIAN_SIZE = rb.Vector3.new(1.75, 4.15, 1.15),
		PEDESTRIAN_MAX_ACTIVE = 8,
		PEDESTRIAN_MIN_POPULATION = 8,
		PEDESTRIAN_SPAWN_PER_TICK = 6,
		PEDESTRIAN_LIFETIME_SECONDS = 55,
		PED_ROUTINE = { daytime = weights, night = weights },
	},
	VisualConfig = { PED_MAX_MED = 8 },
	Types = {},
	GridUtil = {
		worldToGrid = function(v)
			return math.floor(v.X / 16 + 0.5), 0
		end,
		cellKey = function(x, z)
			return x .. "," .. z
		end,
		parseKey = function(k)
			local x, z = string.match(k, "^(-?%d+),(-?%d+)$")
			return tonumber(x), tonumber(z)
		end,
		gridToWorld = function(x, z, y)
			return rb.Vector3.new(x * 16, y, z * 16)
		end,
	},
}
-- Default day phase is morning in the production service.
shared.SimulationConfig.PED_ROUTINE.morning = weights
local env = table.clone(rb)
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
env.require = assert
env.script = { Parent = deps }
env.os = {
	clock = function()
		return now
	end,
}
env.math = fakeMath
local citizens = luau.load(fs.readFile("src/server/Services/CitizenPresentationService.luau"), {
	debugName = "CitizenPresentationService",
	environment = env,
	injectGlobals = true,
})()
local function tick(seconds)
	for _ = 1, math.ceil(seconds / 0.05) do
		now += 0.05
		beat(0.05)
	end
end

citizens.init()
tick(0.3)
citizens.syncFromAggregates({ population = 24 })
assert(citizens.getActiveCount() == 2, "a populated city creates walking citizens")
local figures = city:FindFirstChild("Pedestrians"):GetChildren()
local passenger = figures[2]
local id = passenger:GetAttribute("CitizenId")
tick(2)
assert(not string.find(citizens.getCitizenInfo(id).note, "Riding"), "closed doors keep the passenger waiting")
ride.openAt = 1
tick(1)
assert(citizens.getCitizenInfo(id).note == "Riding the train.", "citizen boards when their station's doors open")
ride.openAt = nil
trainPose = rb.CFrame.new(112, 1.4, 3)
tick(0.5)
assert(passenger.CFrame.X > 100, "rider moves with the train")
graphVersion += 1
tick(0.3)
assert(citizens.getActiveCount() == 1, "road edits clear invalid walks but retain onboard passengers")
ride.openAt = 2
tick(0.3)
assert(citizens.getCitizenInfo(id).note ~= "Riding the train.", "passenger exits at the opposite station")
tick(2)
assert(citizens.getActiveCount() == 0, "passenger walks away and returns to the pool")
citizens.clearAll()
assert(#city:FindFirstChild("Pedestrians"):GetChildren() == 0)
print("Citizen trips passed: walking, waiting, boarding, riding, unloading, and cleanup")
