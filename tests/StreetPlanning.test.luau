local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local rules = require("../src/shared/StreetPlanningRules")

local function key(x, z)
	return x .. "," .. z
end

local degrees = { ["3,4"] = 1, ["6,4"] = 3, ["7,4"] = 2 }
local function degreeAt(x, z)
	return degrees[key(x, z)]
end
local x, z, label = rules.snap(2, 4, degreeAt)
assert(x == 3 and z == 4 and label == "Road end")
x, z, label = rules.snap(6, 3, degreeAt)
assert(x == 6 and z == 4 and label == "Intersection")
x, z, label = rules.snap(7, 3, degreeAt)
assert(x == 7 and z == 3 and label == nil)
assert(rules.approach(6, 4, 5, 4) == "West" and rules.approach(6, 4, 6, 5) == "South")

for _, example in
	{
		{ 6, 5, 90, false, 6, 0 },
		{ 6, -5, 45, false, 6, -6 },
		{ -7, 1, 45, true, -8, 0 },
		{ 3, 8, 0, true, 4, 8 },
		{ 5, 2, 0, false, 5, 2 },
		{ 0, 0, 90, false, 0, 0 },
	}
do
	local ex, ez = rules.endpoint(10, 10, 10 + example[1], 10 + example[2], example[3], example[4])
	assert(ex == 10 + example[5] and ez == 10 + example[6])
	local cells = rules.path(10, 10, ex, ez)
	assert(cells[#cells].x == ex and cells[#cells].z == ez)
	for i = 2, #cells do
		assert(math.abs(cells[i].x - cells[i - 1].x) + math.abs(cells[i].z - cells[i - 1].z) == 1)
	end
end
assert(rules.measure(2, 3, 5, 7, 4) == "20.0 m  ·  5.0 cells  ·  53°")

local roads = { ["4,4"] = "Street", ["9,9"] = "Pedestrian" }
local parking = {}
local city = rb.Instance.new("Folder")
local money = 1000
local clock = 1
local flags = { ENABLE_STREETS_PILOT = true, ENABLE_TRAINS = false }
local function hasRoad(cx, cz)
	return roads[key(cx, cz)] ~= nil
end

local shared = {
	Config = { MAP_HEIGHT = 0 },
	ReleaseConfig = flags,
	StreetPlanningRules = rules,
	Types = {},
	GridUtil = {
		cellKey = key,
		parseKey = function(value)
			local cx, cz = string.match(value, "^(%-?%d+),(%-?%d+)$")
			return tonumber(cx), tonumber(cz)
		end,
		inBounds = function(cx, cz)
			return cx >= 0 and cz >= 0 and cx < 20 and cz < 20
		end,
		neighbors4 = function(cx, cz)
			return { { x = cx + 1, z = cz }, { x = cx - 1, z = cz }, { x = cx, z = cz + 1 }, { x = cx, z = cz - 1 } }
		end,
		gridToWorld = function(cx, cz, y)
			return rb.Vector3.new(cx * 16, y, cz * 16)
		end,
	},
	RoadCatalog = {
		LIGHT_CYCLE_SECONDS = 8,
		LIGHT_YELLOW_SECONDS = 2,
		STOP_DWELL_SECONDS = 1,
		TRAFFIC_LIGHT_COST = 100,
		STOP_SIGN_COST = 50,
		get = function(road)
			return { allowsZoning = true, allowsVehicles = road == "Street", elevated = false }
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
local heartbeat
env.game = {
	GetService = function(_, name)
		if name == "RunService" then
			return {
				Heartbeat = {
					Connect = function(_, callback)
						heartbeat = callback
						return {}
					end,
				},
			}
		end
		return { Shared = shared }
	end,
}
env.script = {
	Parent = {
		MapService = {
			getCityFolder = function()
				return city
			end,
		},
		TerrainService = {
			getWorldY = function()
				return 0
			end,
		},
		GridService = {
			hasRoad = hasRoad,
			hasZone = function()
				return false
			end,
			hasBuilding = function()
				return false
			end,
			setParking = function(cx, cz, present)
				parking[key(cx, cz)] = if present then true else nil
			end,
			canPlaceZone = function()
				return true
			end,
			get = function(cx, cz)
				return { hasRoad = hasRoad(cx, cz) }
			end,
		},
		RoadService = {
			getRoadType = function(cx, cz)
				return roads[key(cx, cz)]
			end,
			getGraph = function()
				return roads
			end,
		},
		RoadNetworkService = {
			isIntersection = function(cell)
				return cell == "4,4"
			end,
			getDegree = function()
				return 1
			end,
		},
		EconomyService = {
			canAfford = function(cost)
				return money >= cost
			end,
			trySpend = function(cost)
				if cost > money then
					return false
				end
				money -= cost
				return true
			end,
			getMoney = function()
				return money
			end,
		},
	},
}

local lots = luau.load(fs.readFile("src/server/Services/LandscapingService.luau"), {
	environment = env,
	injectGlobals = true,
})()
assert(lots.reserveParking("4,4", "driver1"))
assert(not lots.reserveParking("4,4", "driver2"))
assert(not lots.placeTree({}, 8, 9, "ParkingLot").ok and money == 1000)
local used, spaces = lots.getParkingStats()
assert(used == 1 and spaces == 1, "A full curb creates a parking shortage")
local outsideShop = lots.placeTree({}, 5, 4, "ParkingLot")
assert(outsideShop.ok and outsideShop.cost == 450 and money == 550 and parking["5,4"])
used, spaces = lots.getParkingStats()
assert(used == 1 and spaces == 3, "Adding the lot opens two spaces in the same area")
assert(lots.reserveParking("5,4", "driver2") and lots.reserveParking("5,4", "driver3"))
assert(lots.canArriveAtParking("5,4", "driver2", "4,4") and not lots.availableParking("5,4"))
lots.releaseParking("driver3", true)
clock += 26
assert(lots.availableParking("5,4") and not lots.canArriveAtParking("5,4", "driver3", "4,4"))

roads["4,4"] = nil
assert(not lots.canArriveAtParking("5,4", "driver2", "4,4"))
used, spaces = lots.getParkingStats()
assert(used == 0 and spaces == 0 and parking["5,4"], "Closing the only access clears reservations and retains the lot")
roads["4,4"] = "Street"

assert(lots.placeTree({}, 12, 12).ok)
local saved = lots.exportState()
lots.restoreState(saved)
assert(parking["5,4"] and lots.hasTree(12, 12))
flags.ENABLE_STREETS_PILOT = false
assert(not lots.placeTree({}, 3, 4, "ParkingLot").ok)
lots.restoreState({ { x = 12, z = 12 } })
assert(lots.hasTree(12, 12) and next(parking) == nil and lots.placeTree({}, 13, 12).ok)

local controls = luau.load(fs.readFile("src/server/Services/TrafficControlService.luau"), {
	environment = env,
	injectGlobals = true,
})()
controls.init()
assert(controls.place({}, "StopSign", 4, 4).ok and controls.getStopDwell(4, 4) == 1)
assert(not controls.place({}, "TrafficLight", 4, 4).ok and controls.getStopDwell(4, 4) == 1)
flags.ENABLE_STREETS_PILOT = true
local replacement = controls.place({}, "TrafficLight", 4, 4)
assert(replacement.ok and replacement.cost == 100 and controls.getStopDwell(4, 4) == 0)
assert(controls.canProceed(4, 4, 4, 3) and not controls.canProceed(4, 4, 3, 4))
heartbeat(8)
assert(not controls.canProceed(4, 4, 4, 3) and not controls.canProceed(4, 4, 3, 4))
heartbeat(2)
assert(not controls.canProceed(4, 4, 4, 3) and controls.canProceed(4, 4, 3, 4))
local savedControls = controls.exportState()
controls.restore(savedControls)
assert(controls.getAt(4, 4).kind == "TrafficLight")
print(
	"Street planning: snaps, parking shortage and relief, closure, save reload, stop-to-signal change, and flag-off passed."
)
