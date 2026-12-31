local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local serde = require("@lune/serde")

rb.implementProperty("Model", "Destroying", function()
	return { Connect = function() end }
end)

local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

-- 1. default.project.json Lighting & StarterPlayer settings
do
	local proj = serde.decode("json", fs.readFile("default.project.json"))
	local lighting = proj.tree.Lighting["$properties"]
	local starterPlayer = proj.tree.StarterPlayer["$properties"]
	check(lighting.Technology == "ShadowMap", "Lighting uses ShadowMap")
	check(starterPlayer.CameraMinZoomDistance <= 8, "StarterPlayer CameraMinZoomDistance fits scaled character")
end

-- 2. TransitService bus stop shelter clearance & upgrades
local Scale = require("../src/shared/PlayerScaleRules")
local shared = {
	PlayerScaleRules = Scale,
	ReleaseConfig = { ENABLE_TRAINS = true },
}
local city = rb.Instance.new("Folder")
local money = 500_000
local services = {
	GridService = {
		hasRoad = function(x, z)
			return (x == 10 and z == 11) or (x == 1 and z == 11)
		end,
		hasZone = function()
			return false
		end,
		hasBuilding = function()
			return false
		end,
		canPlace = function()
			return true
		end,
		canPlaceZone = function()
			return true
		end,
		setParking = function() end,
		canPlaceBusStop = function()
			return true
		end,
		setBusStop = function() end,
		inBounds = function()
			return true
		end,
	},
	RoadService = {
		getRoadType = function()
			return "Standard"
		end,
		getRoadSurfaceY = function()
			return 0
		end,
		getPedestrianSurface = function()
			return nil
		end,
	},
	RoadNetworkService = {
		nearestRoad = function()
			return 10, 11
		end,
	},
	TrafficSimulationService = {},
	BuildingService = {
		refreshNearbyStatuses = function() end,
	},
	MapService = {
		getCityFolder = function()
			return city
		end,
		getFolder = function(name)
			local f = city:FindFirstChild(name)
			if not f then
				f = rb.Instance.new("Folder")
				f.Name = name
				f.Parent = city
			end
			return f
		end,
	},
	TerrainService = {
		getWorldY = function()
			return 0
		end,
	},
	EconomyService = {
		canAfford = function(cost)
			return money >= cost
		end,
		trySpend = function(cost)
			money -= cost
			return true
		end,
		refund = function(cost)
			money += cost
		end,
		getMoney = function()
			return money
		end,
	},
	SupplyChainService = {
		getStats = function()
			return { shortages = 0 }
		end,
	},
}

local function load(path, siblings)
	local env = table.clone(rb)
	env.require = assert
	env.workspace = city
	env.script = { Parent = siblings }
	env.game = {
		GetService = function(_, name)
			if name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
				}
			end
			return { Shared = shared }
		end,
	}
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = env,
		injectGlobals = true,
		debugName = path,
	})()
end

for _, mod in
	{
		"Types",
		"Config",
		"GridUtil",
		"RoadCatalog",
		"RailSimulationRules",
		"ReleaseConfig",
		"TrafficConfig",
		"EconomyConfig",
		"StreetPlanningRules",
		"GameplayModeConfig",
		"VehicleKinematicsRules",
		"Log",
	}
do
	shared[mod] = load("shared/" .. mod, shared)
end

for _, srv in { "TransitService", "TradeService", "LandscapingService", "PlayableVehicleService" } do
	services[srv] = load("server/Services/" .. srv, services)
end

do
	services.TransitService.init()
	local res = services.TransitService.placeBusStop(nil, 10, 10)
	check(res.ok == true, "Bus stop places cleanly")
	local busStops = city:FindFirstChild(shared.Config.FOLDER_TRANSIT)
		:FindFirstChild(shared.TrafficConfig.FOLDER_BUS_STOPS)
	local stop = busStops and busStops:GetChildren()[1]
	check(stop ~= nil, "Bus stop model built")
	local wind = stop:FindFirstChild("Windbreak")
	local canopy = stop:FindFirstChild("Canopy")
	check(wind ~= nil and canopy ~= nil, "Bus stop builds Windbreak and Canopy")
	local windTop = wind.CFrame.Position.Y + wind.Size.Y * 0.5
	local canopyBot = canopy.CFrame.Position.Y - canopy.Size.Y * 0.5
	check(windTop <= canopyBot + 1e-4, "Bus stop Windbreak does not clip through Canopy")
	check(
		stop:FindFirstChild("BenchBack")
			and stop:FindFirstChild("CanopyLight")
			and stop:FindFirstChild("RouteMapDisplay")
			and stop:FindFirstChild("TactileStrip"),
		"Bus stop builds backrest, canopy light, route map & tactile strip"
	)
end

-- 3. TradeService Regional Gate grounded & gantry architecture
do
	services.TradeService.init()
	local moneyBefore = money
	local centerRes = services.TradeService.placeConnection(nil, 10, 11)
	check(centerRes.ok == false and money == moneyBefore, "Trade connection rejects non-edge road without charging")
	local res = services.TradeService.placeConnection(nil, 1, 11)
	check(res.ok == true, "Trade connection places on road near map edge")
	local connFolder = city:FindFirstChild(shared.EconomyConfig.FOLDER_CONNECTIONS)
	local gate = connFolder and connFolder:GetChildren()[1]
	check(gate ~= nil, "Regional trade gate built")
	local pad = gate:FindFirstChild("Pad")
	check(
		pad ~= nil and math.abs(pad.CFrame.Position.Y - shared.Config.MAP_HEIGHT) <= 0.2,
		"Trade pad sits flush on ground"
	)
	check(
		gate:FindFirstChild("GatePillar") and gate:FindFirstChild("GateGantry") and gate:FindFirstChild("TollBooth"),
		"Trade gate builds gantry piers, truss & toll booth"
	)
end

-- 4. LandscapingService tree varieties & upgraded parking lot
do
	services.LandscapingService.init()
	services.LandscapingService.restoreState({
		{ x = 1, z = 1, kind = "Tree" },
		{ x = 2, z = 2, kind = "Tree" },
		{ x = 3, z = 3, kind = "Tree" },
		{ x = 10, z = 10, kind = "ParkingLot" },
	})
	local land = city:FindFirstChild("Landscaping")
	local treePartsTotal = 0
	for _, ch in land:GetChildren() do
		if string.sub(ch.Name, 1, 5) == "Tree_" then
			treePartsTotal += #ch:GetChildren()
		end
	end
	check(treePartsTotal >= 15, "Three trees have multi-part trunks & layered canopies")
	local lot = land:FindFirstChild("ParkingLot_" .. shared.GridUtil.cellKey(10, 10))
	check(
		lot and lot:FindFirstChild("LotCurb") and lot:FindFirstChild("ParkingSign") and lot:FindFirstChild("LotLamp"),
		"ParkingLot builds perimeter curbs, P sign & lamp"
	)
end

-- 5. PlayableVehicleService Garage canopy, 3-bar Helipad 'H' & Runway markings
do
	services.PlayableVehicleService.createAviationPads()
	local av = city:FindFirstChild(shared.GameplayModeConfig.FOLDER_AVIATION)
	check(
		av
			and av:FindFirstChild("GarageRoof")
			and av:FindFirstChild("GaragePillar")
			and av:FindFirstChild("ToolCabinet"),
		"City Garage builds roof canopy, pillars & tool cabinets"
	)
	check(
		av:FindFirstChild("HBarLeft")
			and av:FindFirstChild("HBarRight")
			and av:FindFirstChild("HBarMid")
			and av:FindFirstChild("HelipadLight")
			and av:FindFirstChild("Windsock"),
		"Helipad builds true 3-bar H, perimeter lights & windsock"
	)
	check(
		av:FindFirstChild("RunwayThreshold") and av:FindFirstChild("RunwayEdgeLight"),
		"Runway builds threshold keys & edge guidance lights"
	)
end

print(string.format("WorldInfrastructurePolish: %d world polish checks passed.", passed))
