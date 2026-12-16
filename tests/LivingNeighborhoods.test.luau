local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

local routineRules = require("../src/shared/CitizenRoutineRules")
assert(routineRules.dwellDuration("Shop", 1) >= 12 and routineRules.dwellDuration("Work", 1) >= 18)
assert(string.find(routineRules.dwellLabel("Shop", "Market (5, 0)", 9.2), "Shopping at Market (5, 0)", 1, true))
assert(routineRules.nextPhase("Outbound", true) == "Dwelling")
assert(routineRules.nextPhase("Dwelling", true) == "Returning")
assert(routineRules.nextPhase("Returning", true) == "Complete")
assert(routineRules.nextPhase("Outbound", false) == "Complete")

local rules = require("../src/shared/CityTripRules")

local function runHarness(home, destination, chains, carPath, busLegs, railRides, livingEnabled, parkingLots, options)
	options = options or {}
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
	if options.shortcut then
		graph[home .. ",0"][destination .. ",0"] = true
		graph[destination .. ",0"][home .. ",0"] = true
	end
	local city = rb.Instance.new("Folder")
	local clock = 10
	local beat
	local state = {
		watchers = {},
		riders = {},
		position = rb.Vector3.zero,
		parkingOpen = parkingLots ~= nil,
		reserved = nil,
		released = false,
		graphVersion = 1,
		graph = graph,
		city = city,
	}
	local function parse(k)
		local x, z = string.match(k, "^(%-?%d+),(%-?%d+)$")
		return tonumber(x), tonumber(z)
	end
	local shared = {
		ReleaseConfig = {
			ENABLE_NEIGHBORHOOD_PILOT = true,
			ENABLE_STREETS_PILOT = parkingLots ~= nil or #busLegs > 0,
			ENABLE_LIVING_NEIGHBORHOODS = livingEnabled,
		},
		CityTripRules = rules,
		CitizenRoutineRules = routineRules,
		Config = { GRID_SIZE = 16 },
		PlayerScaleRules = require("../src/shared/PlayerScaleRules"),
		Types = {},
		ServiceConfig = {
			CIVIC = { ElementarySchool = { category = "Education", displayName = "Elementary School" } },
		},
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
		VisualConfig = { PED_MAX_MED = options.visibleCap or 2 },
		SimulationConfig = {
			FOLDER_PEDESTRIANS = "Pedestrians",
			PEDESTRIAN_SPEED = 8,
			PEDESTRIAN_SIZE = rb.Vector3.new(1.75, 4.15, 1.15),
			PEDESTRIAN_MAX_ACTIVE = options.visibleCap or 2,
			PEDESTRIAN_SPAWN_PER_TICK = 1,
			PEDESTRIAN_MIN_POPULATION = 8,
			PEDESTRIAN_LIFETIME_SECONDS = 25,
			PED_ROUTINE = {
				morning = {
					Home = 0,
					Shop = if options.visit then 0 else 10,
					School = if options.visit == "School" then 10 else 0,
					Recreation = if options.visit == "Recreation" then 10 else 0,
					Transit = 0,
				},
			},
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
				return state.graphVersion
			end,
			findPathKeys = function(fromKey, toKey)
				if not carPath then
					return nil
				end
				if fromKey == carPath[#carPath] then
					local rev = {}
					for i = #carPath, 1, -1 do
						table.insert(rev, carPath[i])
					end
					return rev
				end
				return carPath
			end,
			getSegmentStats = function()
				return { congestion = 0 }
			end,
		},
		LandscapingService = {
			availableParking = function(key)
				return state.parkingOpen and key == parkingLots
			end,
			getParkingAccess = function()
				return carPath and carPath[#carPath]
			end,
			getParkingBayWorldPoint = function(key)
				local px, pz = parse(key)
				return rb.Vector3.new(px * 16 - 2.8, 0.24, pz * 16)
			end,
			reserveParking = function(key)
				state.reserved = key
				return state.parkingOpen
			end,
			canArriveAtParking = function()
				return state.parkingOpen and state.reserved ~= nil
			end,
			releaseParking = function(_, parked)
				if not parked then
					state.reserved = nil
					state.released = true
				end
			end,
		},
		BuildingService = {
			getBuildings = function()
				return {
					{ x = home, z = -1, zoneType = "Residential", occupied = 4, operational = true },
					{
						x = destination,
						z = options.destinationZ or -1,
						zoneType = "Commercial",
						level = 1,
						occupied = if options.visit then 0 else 2,
						operational = true,
					},
				}
			end,
		},
		PublicServiceService = {
			getCivics = function()
				return if options.visit == "School"
					then { { kind = "ElementarySchool", x = destination, z = -1, operational = true } }
					else {}
			end,
		},
		TourismService = {
			getRecreationStops = function()
				return if options.visit == "Recreation"
					then { { label = "City Park", x = destination, z = -1 } }
					else {}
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
			spawnVehicle = function(path)
				return if path[1] == (carPath and carPath[#carPath]) then "car_return" else "car_out"
			end,
			watchCitizenVehicle = function(id, cb)
				state.watchers[id] = state.watchers[id] or {}
				table.insert(state.watchers[id], cb)
				return true
			end,
			getCitizenVehiclePosition = function()
				return state.position
			end,
			setCitizenRider = function(id, cid)
				state.riders[id] = cid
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
	local citizens = luau.load(fs.readFile("src/server/Services/CitizenPresentationService.luau"), {
		debugName = "LivingNeighborhoods",
		environment = env,
		injectGlobals = true,
	})()
	local function tick(seconds)
		for _ = 1, math.ceil(seconds / 0.05) do
			clock += 0.05
			beat(0.05)
		end
	end
	local function finishVehicle(id)
		for _, cb in state.watchers[id] or {} do
			cb(true)
		end
	end
	citizens.init()
	tick(0.3)
	citizens.syncFromAggregates({ population = options.population or 24 })
	return citizens, tick, state, finishVehicle
end

-- 1. Flag-off check: stops at "Arrived" without dwell or return trip
do
	local citizens, tick = runHarness(0, 1, { { 0, 1 } }, nil, {}, {}, false, nil)
	tick(0.5)
	local info = citizens.getCitizenInfo("p1")
	assert(info and string.find(info.note, "Walking", 1, true))
	tick(3.5)
	info = citizens.getCitizenInfo("p1")
	assert(info and string.find(info.note, "Arrived", 1, true), "flag-off stops at Arrived")
	assert(not string.find(info.note, "Shopping at", 1, true), "flag-off skips dwell")
end

-- 2. Flag-on walking routine: home -> walk to shop -> dwell -> return home
do
	local citizens, tick = runHarness(0, 1, { { 0, 1 } }, nil, {}, {}, true, nil)
	tick(0.4)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Walking", 1, true))
	tick(5.0)
	local dwellInfo = citizens.getCitizenInfo("p1")
	assert(dwellInfo and string.find(dwellInfo.note, "Shopping at", 1, true), "resident dwells at shop")
	assert(dwellInfo.purpose == "Shop")
	tick(12.5)
	local returnInfo = citizens.getCitizenInfo("p1")
	assert(returnInfo and returnInfo.purpose == "Home", "resident switches to return trip")
	assert(string.find(returnInfo.note, "Walking home", 1, true))
	tick(4.5)
	local homeInfo = citizens.getCitizenInfo("p1")
	assert(homeInfo and string.find(homeInfo.note, "Returned home", 1, true), "resident completes return trip")
end

-- 3. Flag-on Drive + Park -> Dwell -> Drive back home (parking held during dwell & released on return)
do
	local street = { { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 } }
	local toLot = { "0,0", "1,0", "2,0", "3,0", "4,0", "5,0", "6,0", "7,0", "8,0" }
	local citizens, tick, state, finishVehicle = runHarness(0, 9, street, toLot, {}, {}, true, "8,1")
	tick(2.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Driving", 1, true))
	assert(state.riders["car_out"] == "p1", "rider tracked on vehicle")
	assert(state.reserved == "8,1")
	state.position = rb.Vector3.new(8 * 16, 0, 0)
	tick(0.15)
	finishVehicle("car_out")
	tick(6.0)
	local dwellInfo = citizens.getCitizenInfo("p1")
	assert(dwellInfo and string.find(dwellInfo.note, "Shopping at", 1, true), "driver dwells after parking")
	assert(state.reserved == "8,1" and not state.released, "parking stays reserved while shopping")
	tick(13.5)
	assert(
		string.find(citizens.getCitizenInfo("p1").note, "Walking home", 1, true)
			or string.find(citizens.getCitizenInfo("p1").note, "Driving home", 1, true),
		"driver heads back to parked car"
	)
	tick(6.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Driving home", 1, true), "driver drives parked car home")
	assert(state.released, "parking released upon departure")
	finishVehicle("car_return")
	tick(2.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Returned home", 1, true))
end

-- 4. Flag-on Bus + Train transfer -> Dwell -> Return home + continuous tracking query
do
	local outBus = {
		id = "Feeder:out",
		first = "1,0",
		last = "20,0",
		seconds = 18,
		wait = 6,
		departure = "bus_out",
		boardPoint = rb.Vector3.new(16, 0, 2),
		alightPoint = rb.Vector3.new(20 * 16, 0, 2),
	}
	local inBus = {
		id = "Feeder:in",
		first = "20,0",
		last = "1,0",
		seconds = 18,
		wait = 6,
		departure = "bus_in",
		boardPoint = rb.Vector3.new(20 * 16, 0, 2),
		alightPoint = rb.Vector3.new(16, 0, 2),
	}
	local rail = {
		first = { queue = rb.Vector3.new(21 * 16, 0, 0) },
		last = { queue = rb.Vector3.new(40 * 16, 0, 0) },
		coach = {
			Parent = true,
			GetPivot = function()
				return rb.CFrame.new(25 * 16, 1, 0)
			end,
		},
		seconds = 10,
		wait = 4,
		lineId = "Express",
		openAt = nil,
	}
	local citizens, tick, state, finishVehicle = runHarness(
		0,
		41,
		{ { 0, 1 }, { 20, 21 }, { 40, 41 } },
		nil,
		{ outBus, inBus },
		{ T1 = rail },
		true,
		nil
	)
	tick(4.0)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Riding the bus", 1, true))
	-- Track inspectability while riding
	local fakeChar = rb.Instance.new("Model")
	local fakeRoot = rb.Instance.new("Part")
	fakeRoot.Name = "HumanoidRootPart"
	fakeRoot.CFrame = rb.CFrame.new(40, 2, 0)
	fakeRoot.Parent = fakeChar
	local tracked = citizens.queryCitizen({ Character = fakeChar }, "p1")
	assert(tracked.ok and tracked.citizen.id == "p1", "tracked citizen stays inspectable while riding")

	finishVehicle("bus_out")
	tick(3.5)
	rail.openAt = 1
	tick(0.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Riding the train", 1, true))
	rail.openAt = nil
	tick(0.5)
	rail.openAt = 2
	tick(4.0)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Shopping at", 1, true), "transit rider dwells at shop")
	tick(14.5)
	assert(
		string.find(citizens.getCitizenInfo("p1").note, "Walking home", 1, true)
			or string.find(citizens.getCitizenInfo("p1").note, "Waiting for train", 1, true)
			or string.find(citizens.getCitizenInfo("p1").note, "Riding the train", 1, true),
		"returns via train"
	)
	rail.openAt = 2
	tick(4.0)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Riding the train", 1, true))
	rail.openAt = 1
	tick(3.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Riding bus home", 1, true), "transfers back to feeder bus")
	finishVehicle("bus_in")
	tick(4.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Returned home", 1, true))
end

-- Nearby buildings can share a road cell and still generate a full walking trip.
do
	local citizens, tick = runHarness(0, 0, { { 0 } }, nil, {}, {}, true, nil, { destinationZ = 1 })
	tick(3.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Shopping at Shop (0, 1)", 1, true))
	tick(15.5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Returned home", 1, true))
end

for _, sample in
	{
		{ purpose = "School", activity = "Studying at Elementary School" },
		{ purpose = "Recreation", activity = "Relaxing at City Park" },
	}
do
	local citizens, tick = runHarness(0, 1, { { 0, 1 } }, nil, {}, {}, true, nil, { visit = sample.purpose })
	tick(5)
	local info = citizens.getCitizenInfo("p1")
	assert(info.purpose == sample.purpose)
	assert(string.find(info.note, sample.activity, 1, true))
end

do
	local citizens, tick = runHarness(0, 1, { { 0, 1 } }, nil, {}, {}, true, nil, { visit = "None" })
	tick(0.5)
	assert(citizens.getCitizenInfo("p1").purpose == "Stroll")
end

-- A changed connection sends the same resident along the refreshed walking route.
do
	local citizens, tick, state = runHarness(0, 2, { { 0, 1, 2 } }, nil, {}, {}, true, nil, { shortcut = true })
	tick(0.6)
	state.graph["0,0"]["2,0"] = nil
	state.graph["2,0"]["0,0"] = nil
	state.graphVersion += 1
	tick(0.4)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Street network changed.", 1, true))
	tick(6.0)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Shopping at Shop (2, -1)", 1, true))
end

do
	local citizens, tick, state = runHarness(0, 2, { { 0, 1, 2 } }, nil, {}, {}, true)
	tick(0.6)
	state.graph["0,0"] = {}
	state.graph["1,0"]["0,0"] = nil
	state.graphVersion += 1
	tick(0.4)
	local note = citizens.getCitizenInfo("p1").note
	assert(string.find(note, "Street network changed.", 1, true))
	assert(not string.find(note, "Walking", 1, true), "resident stops when disconnected")
end

-- Even the first occupied home generates a resident who walks along its own road.
do
	local citizens, tick, state = runHarness(
		0,
		1,
		{ { 0, 1 } },
		nil,
		{},
		{},
		true,
		nil,
		{ visit = "None", population = 1 }
	)
	tick(1.2)
	assert(citizens.getActiveCount() == 1 and citizens.getCitizenInfo("p1").purpose == "Stroll")
	local figure = state.city.Pedestrians.Citizen
	assert(figure.CFrame.Position.X > 4, "stroll uses the connected sidewalk")
end

-- Keep moving as path segments turn over instead of standing on each grid node.
do
	local _, tick, state = runHarness(0, 4, { { 0, 1, 2, 3, 4 } }, nil, {}, {}, true)
	local figure = state.city.Pedestrians.Citizen
	local samples = 0
	for _ = 1, 140 do
		local previous = figure.CFrame.Position.X
		tick(0.05)
		if previous > 12 and previous < 48 then
			assert(figure.CFrame.Position.X - previous > 0.1, "walker pauses at a waypoint")
			samples += 1
		end
	end
	assert(samples > 60, "movement check covers the sidewalk waypoints")
end

do
	local citizens, tick = runHarness(0, 1, { { 0, 1 } }, nil, {}, {}, true)
	tick(5)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Shopping at", 1, true))
	citizens.setPaused(true)
	tick(30)
	citizens.setPaused(false)
	tick(0.1)
	assert(
		string.find(citizens.getCitizenInfo("p1").note, "Shopping at", 1, true),
		"paused time cannot consume a visit"
	)
end

local longStreet = {}
for x = 0, 12 do
	table.insert(longStreet, x)
end

-- A bus that never shows up should send the rider along the connected walking path.
do
	local busLeg = { id = "shuttle:1", first = "0,0", last = "12,0", seconds = 4, wait = 2 }
	local citizens, tick = runHarness(0, 12, { longStreet }, nil, { busLeg }, {}, true)
	tick(2)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Waiting for bus", 1, true))
	tick(21)
	local note = citizens.getCitizenInfo("p1").note
	assert(string.find(note, "Walking", 1, true) and string.find(note, "The bus did not arrive", 1, true))
	tick(30)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Shopping at", 1, true))
end

-- Removing a train while a resident waits should use the sidewalk instead.
do
	local railFolder = rb.Instance.new("Folder")
	local coach = rb.Instance.new("Model")
	coach.Parent = railFolder
	local rides = {
		T1 = {
			coach = coach,
			first = { queue = rb.Vector3.zero },
			last = { queue = rb.Vector3.new(192, 0, 0) },
			seconds = 4,
			wait = 2,
		},
	}
	local citizens, tick = runHarness(0, 12, { longStreet }, nil, {}, rides, true)
	tick(2)
	assert(string.find(citizens.getCitizenInfo("p1").note, "Waiting for train", 1, true))
	rides.T1 = nil
	tick(0.6)
	local note = citizens.getCitizenInfo("p1").note
	assert(string.find(note, "Walking", 1, true) and string.find(note, "Train service removed", 1, true))
end

-- More affected trips than the per-update search budget recover over subsequent updates.
do
	local citizens, tick, state = runHarness(
		0,
		12,
		{ longStreet },
		nil,
		{},
		{},
		true,
		nil,
		{ population = 100, visibleCap = 6 }
	)
	for _ = 2, 6 do
		tick(1)
		citizens.syncFromAggregates({ population = 100 })
	end
	assert(citizens.getActiveCount() == 6)
	state.graphVersion += 1
	tick(0.8)
	for index = 1, 6 do
		local note = citizens.getCitizenInfo("p" .. index).note
		assert(string.find(note, "Walking", 1, true) and string.find(note, "Street network changed", 1, true))
	end
end

print(
	"LivingNeighborhoods: continuous walking, early residents, paused visits, parking, transit transfers and recovery passed."
)
