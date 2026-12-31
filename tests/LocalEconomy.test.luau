-- Exercise production district, inventory, road routing and traffic logic together.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

local flags = { ENABLE_LOCAL_ECONOMY = true, ENABLE_STREETS_PILOT = true }
local config = { GRID_SIZE = 16, MAP_HEIGHT = 0, FOLDER_VEHICLES = "Vehicles" }
local shared = {
	Config = config,
	Types = {},
	ReleaseConfig = flags,
	Log = { debug = function() end },
	VisualConfig = {},
	LocalEconomyRules = require("../src/shared/LocalEconomyRules"),
	JunctionRules = require("../src/shared/JunctionRules"),
	StreetPlanningRules = require("../src/shared/StreetPlanningRules"),
	ServiceConfig = {
		FOLDER_DISTRICTS = "Districts",
		DISTRICT_COLORS = { rb.Color3.fromRGB(20, 129, 143) },
		MAX_DISTRICTS = 24,
		DISTRICT_PAINT_MAX = 80,
		MAX_DISTRICT_CELLS = 2000,
		TAX_POLICY_MIN = -5,
		TAX_POLICY_MAX = 5,
	},
}

local city = rb.Instance.new("Folder")
local roads, roadTypes = {}, {}
local buildings = {
	producer = { id = "producer", x = 1, z = 2, zoneType = "Industrial", occupied = 16, operational = true },
	shop = { id = "shop", x = 7, z = 2, zoneType = "Commercial", occupied = 5, operational = true },
	detached = { id = "detached", x = 3, z = 2, zoneType = "Residential", occupied = 3, operational = true },
	apartments = { id = "apartments", x = 4, z = 2, zoneType = "Residential", occupied = 12, operational = true },
}
local clock, phase = 0, 0.95
local heartbeat
local modules = {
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
	EconomyService = {
		canAfford = function()
			return true
		end,
		trySpend = function()
			return true
		end,
		getMoney = function()
			return 1000
		end,
	},
	EnvironmentService = {
		getDayPhase = function()
			return phase
		end,
	},
	BuildingService = {
		getBuildingById = function(id)
			return buildings[id]
		end,
	},
	VehicleVisualKit = { assembleAnchored = function() end, setLowDetail = function() end },
}

local env = table.clone(rb)
env.require = assert
env.game = {
	GetService = function(_, service)
		if service == "RunService" then
			return {
				Heartbeat = {
					Connect = function(_, callback)
						heartbeat = callback
						return {
							Disconnect = function()
								heartbeat = nil
							end,
						}
					end,
				},
			}
		end
		return { Shared = shared }
	end,
}
env.os = {
	clock = function()
		return clock
	end,
}

local function loadModules(folder, names, parent)
	env.script = { Parent = parent }
	for _, name in names do
		parent[name] = luau.load(fs.readFile("src/" .. folder .. "/" .. name .. ".luau"), {
			debugName = name,
			environment = env,
			injectGlobals = true,
		})()
	end
end

config.MAP_CELLS = 20
loadModules("shared", { "GridUtil", "RoadCatalog", "TrafficConfig" }, shared)
local key, parse = shared.GridUtil.cellKey, shared.GridUtil.parseKey

local function hasRoad(x, z)
	return roads[key(x, z)] ~= nil
end
modules.RoadService = {
	hasRoad = hasRoad,
	getGraph = function()
		return roads
	end,
	getRoadType = function(x, z)
		return roadTypes[key(x, z)]
	end,
}
modules.GridService = {
	hasRoad = hasRoad,
	hasZone = function()
		return false
	end,
	get = function(x, z)
		return { hasRoad = hasRoad(x, z) }
	end,
	setParking = function() end,
}

loadModules("server/Services", {
	"DistrictService",
	"RoadNetworkService",
	"TrafficSimulationService",
	"LandscapingService",
	"LocalEconomyService",
	"TrafficControlService",
}, modules)
local district = modules.DistrictService
local freight = modules.LocalEconomyService
local traffic = modules.TrafficSimulationService
local network = modules.RoadNetworkService
local parking = modules.LandscapingService

local function buildRoads()
	table.clear(roads)
	table.clear(roadTypes)
	for x = 1, 7 do
		roads[key(x, 3)] = {}
		roadTypes[key(x, 3)] = "Arterial"
	end
	for x = 2, 6 do
		roads[key(x, 4)] = {}
		roadTypes[key(x, 4)] = "Local"
	end
	for road, neighbors in roads do
		local x, z = parse(road)
		for _, cell in shared.GridUtil.neighbors4(x, z) do
			local neighbor = key(cell.x, cell.z)
			if roads[neighbor] then
				neighbors[neighbor] = true
			end
		end
	end
	network.init()
end

local function closeRoad(x, z)
	local cell = key(x, z)
	for neighbor in roads[cell] do
		roads[neighbor][cell] = nil
	end
	roads[cell] = nil
	traffic.onRoadRemoved(x, z)
end

local function advance(seconds)
	for _ = 1, math.floor(seconds * 10) do
		clock += 0.1
		heartbeat(0.1)
	end
end

local function step()
	return freight.step(buildings, { { x = 3, z = 1 } })
end

local function conserved()
	local totals = freight.getLedger()
	assert(totals.stock + totals.inTransit + totals.sold + totals.retired == totals.opening + totals.produced)
	return totals
end

assert(district.createDistrict("Market", 5).ok)
assert(district.createDistrict("Depot", 6).ok)
local market = assert(district.getActivePaintId(5))
local depot = assert(district.getActivePaintId(6))
local painted = {}
for x = 3, 7 do
	for z = 2, 3 do
		table.insert(painted, { x = x, z = z })
	end
end
assert(district.paintCells(painted, false, 5).cellsPlaced == #painted)
assert(district.paintCells({ { x = 1, z = 2 } }, false, 6).ok)
assert(district.getDistrictAt(7, 2).id == market and district.getDistrictAt(1, 2).id == depot)
assert(district.setPolicies(market, { RecyclingPriority = true }).ok)
assert(district.setPolicies(market, { DaytimeDeliveries = true, ClearCurbParking = true }).ok)
assert(not district.setPolicies(market, { ClearCurbParking = "true" }).ok)
assert(not district.setPolicies(market, { HighTechHousing = true, ResTaxAdj = 7 }).ok)
assert(not district.getDistrict(market).policies.HighTechHousing)
assert(district.setPolicies(market, { HighTechHousing = true, FreePublicTransit = true, HeavyTrafficBan = true }).ok)
assert(district.getDistrict(market).policies.HeavyTrafficBan)
assert(district.setPolicies(market, { HeavyTrafficBan = false }).ok)
assert(not district.getDistrict(market).policies.HeavyTrafficBan)

buildRoads()
do
	local direct = assert(network.findPath(1, 3, 7, 3))
	assert(table.find(direct, "4,3"))
	local diverted = assert(network.findPath(1, 3, 7, 3, nil, function(k)
		return k ~= "4,3"
	end))
	assert(not table.find(diverted, "4,3") and table.find(diverted, "4,4"))
	assert(not network.findPath(1, 3, 7, 3, nil, function()
		return false
	end))
	assert(table.find(network.findPath(1, 3, 7, 3), "4,3"), "Truck detours must not poison car routes")
end
traffic.init()
assert(not parking.availableParking("7,3"))
assert(parking.placeTree({}, 7, 4, "ParkingLot").ok and parking.availableParking("7,4"))
step()
step()
local before = freight.getDistrictEconomy()[market]
assert(before.occupiedHomes == 2 and before.residents == 15 and before.servedHomes == 2)
assert(
	before.jobs == 5 and before.reading.stock == 0 and before.reading.lowShops == 1 and before.reading.waitTicks == 2
)
assert(string.find(freight.getShopGoods("shop").problem, "policy is holding dispatch", 1, true))
assert(conserved().dispatched == 0)

assert(district.setPolicies(market, { DaytimeDeliveries = false }).ok)
assert(district.getDistrict(market).policies.RecyclingPriority)
freight.markChange(market)
assert(freight.getDistrictEconomy()[market].collecting)
step()
local cargo = conserved()
assert(cargo.inTransit == 8 and cargo.trucks == 1)
assert(freight.exportState()[1].units == 12, "Save records in-flight units back at the producer")
assert(traffic.spawnVehicle({ "5,3", "6,3", "7,3" }, "car"))
assert(network.getSegmentStats(5, 3).vehicleCount > 0)
advance(18)
assert(conserved().delivered == 8 and conserved().returned == 0)
step()
local after = freight.getDistrictEconomy()[market]
assert(after.before.stock == 0 and after.reading.stock == 7 and after.reading.lowShops == 0)
assert(after.before.waitTicks == 2 and after.reading.waitTicks == 0 and after.unitsSoldLastTick == 1)
print("Market after opening delivery hours: 0 → 7 stock, 2 → 0 ticks waiting, 1 unit sold.")

assert(district.setPolicies(market, { ClearCurbParking = false }).ok)
freight.markChange(market)
step()
local curb = freight.getDistrictEconomy()[market]
assert(curb.before.curbSpaces == 0 and curb.reading.curbSpaces == 5 and parking.availableParking("7,3"))

local function restartWithProducerStock()
	traffic.shutdown()
	buildRoads()
	freight.restoreState({ { id = "producer", units = 8 } })
	traffic.init()
	traffic.setPaused(false)
end

restartWithProducerStock()
step()
assert(conserved().inTransit == 8)
closeRoad(4, 3)
advance(18)
assert(conserved().delivered == 8 and conserved().returned == 0, "Delivery found a detour around the closure")
step()
assert(freight.getShopGoods("shop").before.stock == 0)

restartWithProducerStock()
step()
assert(conserved().inTransit == 8)
closeRoad(4, 3)
closeRoad(4, 4)
advance(18)
assert(conserved().returned == 8 and conserved().delivered == 0 and conserved().inTransit == 0)
step()
assert(string.find(freight.getShopGoods("shop").problem, "No open route", 1, true))

restartWithProducerStock()
phase = 0.5
assert(district.setPolicies(market, { DaytimeDeliveries = true }).ok)
step()
phase = 0.95
advance(14)
step()
assert(conserved().inTransit == 8 and string.find(freight.getShopGoods("shop").problem, "held at a daylight", 1, true))
phase = 0.3
advance(18)
assert(conserved().delivered == 8)

local savedDistricts = district.exportState()
local savedStock = freight.exportState()
district.restoreDistricts(savedDistricts)
freight.restoreState(savedStock)
assert(district.getDistrictAt(7, 2).policies.DaytimeDeliveries)
assert(district.getDistrictAt(7, 2).policies.FreePublicTransit)
assert(district.getDistrictAt(7, 2).policies.HighTechHousing)
assert(conserved().opening > 0)
assert(district.setPolicies(market, { ClearCurbParking = true }).ok and not parking.availableParking("7,3"))
flags.ENABLE_LOCAL_ECONOMY = false
assert(not district.setPolicies(market, { DaytimeDeliveries = false }).ok)
phase = 0.95
assert(parking.availableParking("7,3"))
assert(step() == 0 and freight.getLedger().produced == 0 and freight.getLedger().dispatched == 0)
print("Local economy: district metrics, two policies, truck entry, failure conservation, reload and flag-off passed.")

traffic.shutdown()
table.clear(roads)
roads["4,5"] = { ["5,5"] = true }
roads["5,5"] = { ["4,5"] = true, ["5,4"] = true, ["6,5"] = true }
roads["5,4"] = { ["5,5"] = true, ["6,4"] = true }
roads["6,4"] = { ["5,4"] = true, ["6,5"] = true }
roads["6,5"] = { ["5,5"] = true, ["6,4"] = true }
network.init()
traffic.init()
traffic.setPaused(false)
flags.ENABLE_JUNCTION_RULES = true
local controls = modules.TrafficControlService
local direct = network.findPathKeys("4,5", "5,4")
assert(table.concat(direct, ";") == "4,5;5,5;5,4")
local firstCar = assert(traffic.spawnVehicle(direct, "car"))
local arrived = false
assert(traffic.watchCitizenVehicle(firstCar, function(ok)
	arrived = ok
end))
assert(controls.place({}, "StopSign", 5, 5).ok)
assert(not controls.place({}, "NoLeftTurns", 4, 5).ok)
assert(controls.place({}, "NoLeftTurns", 5, 5).turnRuleChanged)
assert(controls.getAt(5, 5).kind == "StopSign")
local detour = network.findPathKeys("4,5", "5,4")
assert(table.concat(detour, ";") == "4,5;5,5;6,5;6,4;5,4")
assert(not network.canTurn("4,5", "5,5", "5,4"))
assert(network.canTurn("6,5", "5,5", "5,4"))
advance(20)
local rerouted, failed = traffic.getTurnOutcomes()
assert(arrived and rerouted == 1 and failed == 0, "An in-flight route follows the rule and completes by detour")

closeRoad(6, 4)
roads["6,5"]["5,5"] = nil
network.notifyGraphChanged()
assert(network.findPathKeys("4,5", "5,4") == nil, "A turn ban can disconnect a trip when its detour closes")
local savedControls = controls.exportState()
controls.restore(savedControls)
assert(controls.getAt(5, 5).kind == "StopSign" and controls.getTurnRule(5, 5) == "NoLeftTurns")
assert(network.findPathKeys("4,5", "5,4") == nil)
assert(controls.place({}, "AllTurns", 5, 5).turnRuleChanged)
assert(#network.findPathKeys("4,5", "5,4") == 3)
assert(controls.place({}, "NoRightTurns", 5, 5).ok)
assert(network.findPathKeys("5,4", "4,5") == nil)
flags.ENABLE_JUNCTION_RULES = false
controls.restore(savedControls)
assert(#network.findPathKeys("4,5", "5,4") == 3 and controls.getTurnRule(5, 5) == "NoLeftTurns")
assert(not controls.place({}, "NoRightTurns", 5, 5).ok)
print(
	"Junction turns: direct 2 links → detour 4 links; in-flight reroute, disconnected trip, save reload and flag-off passed."
)
