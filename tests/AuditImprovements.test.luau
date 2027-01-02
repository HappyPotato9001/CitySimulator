-- Pure Lune regression tests for server service improvements from the CS2-style audit.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local passed = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	passed += 1
	print("PASS " .. label)
end

local function makeLoader(sharedModules: { [string]: any }, workspaceRoot: any)
	return function(path: string, siblings: { [string]: any })
		local env = table.clone(roblox)
		env.require = assert
		env.workspace = workspaceRoot
		env.script = { Parent = siblings }
		env.game = {
			GetService = function(_, name)
				if name == "RunService" then
					return {
						IsStudio = function()
							return false
						end,
					}
				elseif name == "Players" then
					return {
						GetPlayers = function()
							return {}
						end,
						PlayerAdded = { Connect = function() end },
						PlayerRemoving = { Connect = function() end },
					}
				end
				return { Shared = sharedModules }
			end,
		}
		return luau.load(fs.readFile("src/" .. path .. ".luau"), {
			environment = env,
			injectGlobals = true,
			debugName = path,
		})()
	end
end

local shared: { [string]: any } = {}
local baseCity = roblox.Instance.new("Folder")
local loadShared = makeLoader(shared, baseCity)
for _, name in
	{
		"Types",
		"Config",
		"GridUtil",
		"ReleaseConfig",
		"RoadCatalog",
		"TrafficConfig",
		"ServiceConfig",
		"ServiceUpgradeRules",
		"EconomyConfig",
		"PlayerScaleRules",
		"SimulationConfig",
		"VisualConfig",
		"StreetPlanningRules",
		"CityDevelopmentRules",
		"CityProgressionRules",
		"RailSimulationRules",
		"Log",
	}
do
	shared[name] = loadShared("shared/" .. name, shared)
end

-- 1. RoadNetworkService.init() clears turn restrictions
do
	local rns = loadShared("server/Services/RoadNetworkService", {
		RoadService = {
			getGraph = function()
				return {}
			end,
			getCapacity = function()
				return 6
			end,
			getSpeedLimit = function()
				return 30
			end,
		},
	})
	rns.init()
	rns.setTurnRule(5, 5, "NoLeftTurns")
	check("RoadNetworkService records turn rule", rns.hasTurnRules() == true)
	rns.init()
	check("RoadNetworkService.init clears stale turn restrictions", rns.hasTurnRules() == false)
end

-- 2. RoadService.upgradeRoad refreshes transit & furniture, and reverseOneWay flips direction
do
	local city = roblox.Instance.new("Folder")
	local roadsOnGrid: { [string]: boolean } = {}
	local transitChanged = 0
	local furnitureDirty = 0
	local graphVersion = 0
	local cash = 100_000
	local siblings: { [string]: any } = {
		MapService = {
			getCityFolder = function()
				return city
			end,
			getFolder = function(name)
				local f = city:FindFirstChild(name)
				if not f then
					f = roblox.Instance.new("Folder")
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
		GridService = {
			hasRoad = function(x, z)
				return roadsOnGrid[shared.GridUtil.cellKey(x, z)] == true
			end,
			canPlaceRoad = function()
				return true
			end,
			setRoad = function(x, z, v)
				roadsOnGrid[shared.GridUtil.cellKey(x, z)] = if v then true else nil
			end,
			hasZone = function()
				return false
			end,
			hasBuilding = function()
				return false
			end,
			get = function()
				return {}
			end,
		},
		ZoningService = {
			getZone = function()
				return nil
			end,
			removeZone = function() end,
		},
		BuildingService = {
			refreshNearbyStatuses = function() end,
		},
		EconomyService = {
			canAfford = function(c)
				return cash >= c
			end,
			trySpend = function(c)
				cash -= c
				return true
			end,
			refund = function(c)
				cash += c
			end,
			getMoney = function()
				return cash
			end,
			notify = function() end,
		},
		RoadNetworkService = {
			notifyGraphChanged = function()
				graphVersion += 1
			end,
		},
		TransitService = {
			onRoadChanged = function()
				transitChanged += 1
			end,
		},
		StreetFurnitureService = {
			markDirty = function()
				furnitureDirty += 1
			end,
		},
		TrafficControlService = {
			removeTurnRule = function() end,
			removeAt = function() end,
		},
		TrafficSimulationService = {
			onRoadRemoved = function() end,
		},
	}
	local roadSvc = makeLoader(shared, city)("server/Services/RoadService", siblings)
	roadSvc.init()
	roadSvc.restoreRoadCell(10, 10, "Local", 0, 0, 0)
	roadSvc.restoreRoadCell(11, 10, "Local", 0, 0, 0)
	transitChanged, furnitureDirty = 0, 0
	local upRes = roadSvc.upgradeRoad(nil :: any, 10, 10, "OneWay")
	check(
		"RoadService.upgradeRoad marks StreetFurnitureService dirty and notifies TransitService",
		upRes.ok == true and transitChanged == 1 and furnitureDirty == 1
	)
	local outBefore = roadSvc.getOutboundNeighbors(shared.GridUtil.cellKey(10, 10))
	check("OneWay upgrade infers outbound neighbor deterministically", #outBefore == 1 and outBefore[1] == "11,10")
	local verBefore = graphVersion
	local revRes = roadSvc.reverseOneWay(10, 10)
	local outAfter = roadSvc.getOutboundNeighbors(shared.GridUtil.cellKey(10, 10))
	check(
		"RoadService.reverseOneWay flips travel direction and bumps road graph",
		revRes.ok == true and graphVersion > verBefore and #outAfter == 0
	)
	local notOneWay = roadSvc.reverseOneWay(11, 10)
	check("RoadService.reverseOneWay rejects non-one-way roads", notOneWay.ok == false)

	-- directedOnly BFS enforces one-way travel while default keeps undirected utility connectivity
	check(
		"RoadService.areConnected(directedOnly=true) enforces one-way direction",
		roadSvc.areConnected(10, 10, 11, 10, true) == false
			and roadSvc.areConnected(11, 10, 10, 10, true) == true
			and roadSvc.areConnected(10, 10, 11, 10) == true
	)

	-- Elevation upgrade re-syncs MAX_SLOPE_DELTA graph links
	roadSvc.restoreRoadCell(20, 20, "Standard", 0, 0, 0)
	roadSvc.restoreRoadCell(21, 20, "Elevated", 2, 0, 0)
	local gPre = roadSvc.getGraph()
	check("Ground (0) and elev-2 road start unlinked", not (gPre["20,20"] and gPre["20,20"]["21,20"]))
	local elevUp = roadSvc.upgradeRoad(nil :: any, 20, 20, "Elevated")
	local gPost = roadSvc.getGraph()
	check(
		"RoadService.upgradeRoad to Elevated re-links adjacent elev-2 road",
		elevUp.ok == true and gPost["20,20"] ~= nil and gPost["20,20"]["21,20"] == true
	)

	-- clearAll batches graph notifications into a single notifyGraphChanged call
	local verBeforeClear = graphVersion
	roadSvc.clearAll()
	check(
		"RoadService.clearAll removes all cells and fires notifyGraphChanged once",
		roadSvc.getRoadCount() == 0 and graphVersion == verBeforeClear + 1
	)
end

-- 2b. StreetPlanningRules.isOneWayValid pure cardinal validator
do
	local SPR = shared.StreetPlanningRules
	check(
		"StreetPlanningRules.isOneWayValid accepts cardinal unit vectors and rejects invalid ones",
		SPR.isOneWayValid(1, 0)
			and SPR.isOneWayValid(0, -1)
			and not SPR.isOneWayValid(0, 0)
			and not SPR.isOneWayValid(1, 1)
			and not SPR.isOneWayValid(2, 0)
			and not SPR.isOneWayValid(0 / 0, 1)
	)
end

-- 3. StreetFurnitureService skips degree >= 3 intersections
do
	local city = roblox.Instance.new("Folder")
	local fFolder = roblox.Instance.new("Folder")
	fFolder.Name = shared.VisualConfig.FOLDER_FURNITURE
	fFolder.Parent = city
	-- 4-way intersection at (5,5) with arms along x=5 and z=5
	local graph: { [string]: { [string]: boolean } } = {
		["5,5"] = { ["4,5"] = true, ["6,5"] = true, ["5,4"] = true, ["5,6"] = true },
		["4,5"] = { ["5,5"] = true },
		["6,5"] = { ["5,5"] = true },
		["5,4"] = { ["5,5"] = true },
		["5,6"] = { ["5,5"] = true },
	}
	local sf = makeLoader(shared, city)("server/Services/StreetFurnitureService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
		},
		RoadService = {
			getAllRoadCells = function()
				return { { x = 5, z = 5 } }
			end,
			getGraph = function()
				return graph
			end,
			getRoadType = function()
				return "Standard"
			end,
			getPedestrianSurface = function(x, z)
				return shared.GridUtil.gridToWorld(x, z, 0) + roblox.Vector3.new(6, 0.25, 0)
			end,
		},
	})
	sf.rebuild()
	check("StreetFurnitureService places zero props on 4-way intersection cell", #fFolder:GetChildren() == 0)
end

-- 4. EconomicPolicyService.setTaxRates strictly guards non-number/NaN/inf inputs
do
	local savedRates = nil
	local policySvc = loadShared("server/Services/EconomicPolicyService", {
		EconomyService = {
			setTaxRates = function(r, c, i)
				savedRates = { r, c, i }
				return true, "ok", { residential = r, commercial = c, industrial = i }
			end,
		},
	})
	for _, bad in { "10", nil, math.huge, -math.huge, 0 / 0, 10.5, -1, 21 } do
		local okCall, okRes = pcall(policySvc.setTaxRates, bad :: any, 10, 10)
		assert(okCall and okRes == false, "Expected safe false rejection for rate=" .. tostring(bad))
	end
	local okValid = policySvc.setTaxRates(8, 10, 12)
	check(
		"EconomicPolicyService.setTaxRates rejects malformed inputs without throwing and accepts valid ints",
		okValid == true and savedRates ~= nil and savedRates[1] == 8
	)
	policySvc.restoreState({ grantedRank = 0 / 0 })
	check("EconomicPolicyService.restoreState sanitizes NaN grantedRank to 1", policySvc.getSnapshot().grantedRank == 1)
end

-- 4b. SupplyChainService.addStock ignores negative/NaN amounts
do
	local scSvc = loadShared("server/Services/SupplyChainService", {})
	scSvc.init()
	local beforeRaw = scSvc.getStock("Raw")
	scSvc.addStock("Raw", 25)
	local afterAdd = scSvc.getStock("Raw")
	scSvc.addStock("Raw", -50)
	scSvc.addStock("Raw", 0 / 0)
	scSvc.addStock("Raw", math.huge)
	check(
		"SupplyChainService.addStock adds positive stock and ignores negative/NaN/inf",
		afterAdd == beforeRaw + 25 and scSvc.getStock("Raw") == afterAdd
	)
end

-- 5. TradeService auto-import respects emergency cash reserve
do
	local city = roblox.Instance.new("Folder")
	local treasury = 200
	local stock: { [string]: number } = { Raw = 0, Materials = 0, Food = 0, Goods = 0, Consumer = 0 }
	local tradeSvc = makeLoader(shared, city)("server/Services/TradeService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
			getFolder = function(name)
				local f = roblox.Instance.new("Folder")
				f.Name = name
				f.Parent = city
				return f
			end,
		},
		TerrainService = {
			getWorldY = function()
				return 0
			end,
		},
		GridService = {
			hasRoad = function(x, z)
				return x == 0 and z == 10
			end,
		},
		RoadService = {
			getAllRoadCells = function()
				return { { x = 0, z = 10 } }
			end,
			getRoadType = function()
				return "Highway"
			end,
			getRoadSurfaceY = function()
				return 0
			end,
		},
		EconomyService = {
			getMoney = function()
				return treasury
			end,
			canAfford = function(c)
				return treasury >= c
			end,
			trySpend = function(c)
				treasury -= c
				return true
			end,
		},
		SupplyChainService = {
			getStock = function(id)
				return stock[id] or 0
			end,
			takeStock = function()
				return 0
			end,
			addStock = function(id, amt)
				stock[id] = (stock[id] or 0) + amt
			end,
		},
	})
	tradeSvc.init()
	tradeSvc.refreshEdgeConnections()
	local _, impLow = tradeSvc.simulationTick()
	check("TradeService auto-import spends $0 when treasury ($200) is below $250 reserve", impLow == 0)
	treasury = 500
	local _, impMid = tradeSvc.simulationTick()
	check("TradeService auto-import preserves $250 reserve when treasury is $500", impMid > 0 and impMid <= 250)

	tradeSvc.restoreState({
		connections = {
			{ id = "g1", kind = "RegionalRoad", x = 0, z = 10, capacity = -500 },
			{ id = "g2", kind = "RegionalRoad", x = 0, z = 11, capacity = 0 / 0 },
		},
	})
	local tStats = tradeSvc.getStats()
	local g1Cap, g2Cap = nil, nil
	for _, conn in tStats.connections do
		if conn.id == "g1" then
			g1Cap = conn.capacity
		elseif conn.id == "g2" then
			g2Cap = conn.capacity
		end
	end
	check(
		"TradeService.restoreState sanitizes negative/NaN gate capacities to positive finite totals",
		g1Cap == shared.EconomyConfig.CONNECTION_CAPACITY_BASE
			and g2Cap == shared.EconomyConfig.CONNECTION_CAPACITY_BASE
			and tStats.capacity == tStats.capacity
			and tStats.capacity >= shared.EconomyConfig.CONNECTION_CAPACITY_BASE * 2
	)
end

-- 6. TransitService validates duplicate stops before charging & splits shared stop waiting pools
do
	local city = roblox.Instance.new("Folder")
	local cash = 50_000
	local spawned = 0
	local transitSvc = makeLoader(shared, city)("server/Services/TransitService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
			getFolder = function(name)
				local f = city:FindFirstChild(name)
				if not f then
					f = roblox.Instance.new("Folder")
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
		GridService = {
			canPlaceBusStop = function()
				return true
			end,
			setBusStop = function() end,
			hasRoad = function()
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
			nearestRoad = function(x, z)
				return x, z + 1
			end,
			findPath = function(x1, z1, x2, z2)
				return {
					shared.GridUtil.cellKey(x1, z1),
					shared.GridUtil.cellKey(x2, z2),
				}
			end,
		},
		TrafficSimulationService = {
			spawnVehicle = function()
				spawned += 1
				return "bus" .. tostring(spawned)
			end,
			setBusDwellFlag = function() end,
			getVehicle = function()
				return {}
			end,
			despawnVehicle = function() end,
		},
		BuildingService = {
			getBuildings = function()
				return {
					b1 = { id = "b1", x = 2, z = 2, zoneType = "Residential", occupied = 40, operational = true },
				}
			end,
		},
		DistrictService = {
			getDistrictAt = function()
				return nil
			end,
		},
		EconomicPolicyService = {
			isPolicyActive = function()
				return false
			end,
		},
		PublicServiceService = {
			getBudgets = function()
				return { Transit = 1 }
			end,
		},
		EconomyService = {
			canAfford = function(c)
				return cash >= c
			end,
			trySpend = function(c)
				cash -= c
				return true
			end,
			refund = function(c)
				cash += c
			end,
			getMoney = function()
				return cash
			end,
			notify = function() end,
		},
	})
	transitSvc.init()
	assert(transitSvc.placeBusStop(nil :: any, 2, 2).ok)
	assert(transitSvc.placeBusStop(nil :: any, 4, 2).ok)
	assert(transitSvc.placeBusStop(nil :: any, 6, 2).ok)
	local moneyBefore = cash
	local badRoute = transitSvc.createRoute(nil :: any, { "S1", "S1" }, "SelfLoop", 1)
	check(
		"TransitService.createRoute rejects duplicate consecutive stop before charging",
		badRoute.ok == false
			and cash == moneyBefore
			and string.find(badRoute.message, "repeat the same stop", 1, true) ~= nil
	)
	local badWrap = transitSvc.createRoute(nil :: any, { "S1", "S2", "S1" }, "WrapDup", 1)
	check(
		"TransitService.createRoute rejects wrap-around duplicate stop",
		badWrap.ok == false
			and cash == moneyBefore
			and string.find(badWrap.message, "repeat the same stop", 1, true) ~= nil
	)

	assert(transitSvc.createRoute(nil :: any, { "S1", "S2" }, "LineA", 1).ok)
	assert(transitSvc.createRoute(nil :: any, { "S1", "S3" }, "LineB", 1).ok)
	local _, _, served = transitSvc.simulationTick()
	-- S1 is shared by LineA and LineB; total riders boarded across both routes must be > 0 and never exceed available pool
	local stats = transitSvc.getRouteInfos()
	local totalRouteRidership = 0
	for _, info in stats do
		totalRouteRidership += info.ridership
	end
	check(
		"TransitService shared stop waiting pool is split cleanly without double-counting",
		served > 0 and served == totalRouteRidership and served <= 8
	)
	-- getRouteInfos exposes capacity and headwaySeconds (2-bus route halves headway & doubles capacity)
	assert(transitSvc.createRoute(nil :: any, { "S1", "S2" }, "LineA2", 2).ok)
	local routeInfos = transitSvc.getRouteInfos()
	local oneBus, twoBus = nil, nil
	for _, info in routeInfos do
		if info.name == "LineA" then
			oneBus = info
		elseif info.name == "LineA2" then
			twoBus = info
		end
	end
	check(
		"TransitService.getRouteInfos exposes bus capacity and headwaySeconds scaling with fleet size",
		oneBus ~= nil
			and twoBus ~= nil
			and oneBus.capacity ~= nil
			and twoBus.capacity == oneBus.capacity * 2
			and oneBus.headwaySeconds ~= nil
			and twoBus.headwaySeconds ~= nil
			and twoBus.headwaySeconds < oneBus.headwaySeconds
	)
end

-- 7. PublicServiceService fixes crime unemployment scaling, immediate operational update, and standby upkeep
do
	local city = roblox.Instance.new("Folder")
	local pubSvc = makeLoader(shared, city)("server/Services/PublicServiceService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
			getFolder = function(name)
				local f = roblox.Instance.new("Folder")
				f.Name = name
				f.Parent = city
				return f
			end,
		},
		TerrainService = {
			getWorldY = function()
				return 0
			end,
		},
		GridService = {
			hasRoad = function()
				return true
			end,
			hasRoadAccess = function()
				return true
			end,
			canPlace = function()
				return true
			end,
			setBuilding = function() end,
			get = function()
				return {}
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
				return 100_000
			end,
		},
		EconomicPolicyService = {
			checkConstruction = function()
				return nil
			end,
		},
		UtilityService = {
			getFacility = function()
				return nil
			end,
		},
		Architecture = {
			roadDirection = function()
				return roblox.Vector3.new(0, 0, 1)
			end,
			addEntrance = function() end,
			decorate = function() end,
			destroy = function() end,
		},
	})
	pubSvc.init()
	assert(pubSvc.restoreCivic({ id = "pol1", kind = "PoliceStation", x = 10, z = 10 }))
	local agg = {
		population = 100,
		availableWorkers = 100,
		unemployment = 10, -- 10% unemployment
		totalJobsFilled = 90,
	} :: any
	local bldMap = {
		b1 = { id = "b1", x = 10, z = 11, zoneType = "Residential", operational = true },
	} :: any
	for _ = 1, 20 do
		pubSvc.simulationTick(agg, bldMap, 70, 0, 0)
	end
	check(
		"PublicServiceService crimeRisk at 10% unemployment + full police stays well below 95",
		pubSvc.getCrimeRisk() < 40
	)
	-- Drop Police budget below 0.65 -> operational flips false and coverage drops on the SAME tick
	pubSvc.setBudget("Police", 0.5)
	local stats = pubSvc.simulationTick(agg, bldMap, 70, 0, 0)
	local policeMaint = pubSvc.getMaintenanceByCategory().Police
	check(
		"Underfunded civic station loses coverage on same tick and pays 25% standby upkeep",
		stats.policeCoverageShare == 0
			and policeMaint > 0
			and policeMaint < shared.ServiceConfig.CIVIC.PoliceStation.maintenance
	)

	-- Fire coverage happiness penalty uses ServiceConfig.HAPPINESS_FIRE_RISK_WEIGHT when fireCoverageShare < 0.5
	local penNoFire, reasonsNoFire = pubSvc.getHappinessPenalties()
	local hasFireReason = false
	for _, r in reasonsNoFire do
		if string.find(r, "fire", 1, true) then
			hasFireReason = true
		end
	end
	assert(pubSvc.restoreCivic({ id = "fire1", kind = "FireStation", x = 10, z = 12 }))
	local baseFireEff = pubSvc.getEffectiveness("Fire")
	local upgFire = pubSvc.upgradeCivic(nil :: any, "fire1", "fire_extra_garage", true)
	local boostedFireEff = pubSvc.getEffectiveness("Fire")
	check(
		"PublicServiceService.getEffectiveness scales up with modular capacity upgrades",
		upgFire.ok == true and boostedFireEff > baseFireEff
	)
	pubSvc.simulationTick(agg, bldMap, 70, 0, 0)
	local penWithFire = pubSvc.getHappinessPenalties()
	check(
		"PublicServiceService.getHappinessPenalties applies fire coverage weight and clears with FireStation",
		hasFireReason and penNoFire > penWithFire
	)

	-- Empty city healthcareQuality stays lower without clinics than with a clinic
	pubSvc.clearAll()
	local emptyAgg = { population = 0, availableWorkers = 0, unemployment = 0, totalJobsFilled = 0 } :: any
	for _ = 1, 10 do
		pubSvc.simulationTick(emptyAgg, {}, 60, 0, 0)
	end
	local healthNoClinic = pubSvc.getHealthcareQuality()
	assert(pubSvc.restoreCivic({ id = "cl1", kind = "Clinic", x = 10, z = 10 }))
	for _ = 1, 10 do
		pubSvc.simulationTick(emptyAgg, {}, 60, 0, 0)
	end
	check(
		"Building a Clinic raises healthcareQuality above neutral empty-city baseline",
		pubSvc.getHealthcareQuality() > healthNoClinic + 10
	)
	local okBud = pubSvc.setBudget("Fire", 1.25)
	check(
		"PublicServiceService.setBudget immediately syncs getStats().budgets",
		okBud and math.abs((pubSvc.getStats().budgets.Fire or 0) - 1.25) < 1e-4
	)
end

-- 8. DistrictService incremental plates, unified transparency, and scaled recycling bonus
do
	local city = roblox.Instance.new("Folder")
	local distSvc = makeLoader(shared, city)("server/Services/DistrictService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
		},
	})
	distSvc.init()
	assert(distSvc.createDistrict("Small", 1).ok)
	local smallId = assert(distSvc.getActivePaintId(1))
	assert(distSvc.paintCells({ { x = 2, z = 2 } }, false, 1).ok)
	local distFolder = assert(city:FindFirstChild(shared.ServiceConfig.FOLDER_DISTRICTS))
	local firstPlate = distFolder:GetChildren()[1]
	assert(firstPlate ~= nil)
	local initialTransp = firstPlate.Transparency
	assert(distSvc.paintCells({ { x = 3, z = 2 } }, false, 1).ok)
	check(
		"DistrictService.paintCells updates incrementally without recreating untouched plates",
		firstPlate.Parent == distFolder
	)
	distSvc.setBoundariesVisible(false)
	distSvc.setBoundariesVisible(true)
	check(
		"DistrictService.setBoundariesVisible(true) matches freshly painted plate transparency",
		math.abs(firstPlate.Transparency - initialTransp) < 1e-5
	)

	assert(distSvc.setPolicies(smallId, { RecyclingPriority = true }).ok)
	local smallBonus = distSvc.getRecyclingPriorityBonus()
	assert(distSvc.createDistrict("FullNeighborhood", 2).ok)
	local bigId = assert(distSvc.getActivePaintId(2))
	local twentyFiveCells = {}
	for x = 10, 14 do
		for z = 10, 14 do
			table.insert(twentyFiveCells, { x = x, z = z })
		end
	end
	assert(distSvc.paintCells(twentyFiveCells, false, 2).ok)
	assert(distSvc.setPolicies(bigId, { RecyclingPriority = true }).ok)
	local combinedBonus = distSvc.getRecyclingPriorityBonus()
	check(
		"DistrictService.getRecyclingPriorityBonus scales small vs 25-cell neighborhoods cleanly",
		smallBonus < 0.02 and math.abs((combinedBonus - smallBonus) - 0.08) < 1e-4
	)

	-- District color recycling after delete & whitespace trimming in renameDistrict
	distSvc.clearAll()
	assert(distSvc.createDistrict("One", 1).ok)
	local id1 = assert(distSvc.getActivePaintId(1))
	assert(distSvc.createDistrict("Two", 2).ok)
	assert(distSvc.createDistrict("Three", 3).ok)
	assert(distSvc.deleteDistrict(id1).ok)
	assert(distSvc.createDistrict("Four", 4).ok)
	local id4 = assert(distSvc.getActivePaintId(4))
	check(
		"DistrictService.createDistrict recycles freed palette colorIndex without duplicates",
		distSvc.getDistrict(id4).colorIndex == 1
	)
	check(
		"DistrictService.renameDistrict rejects whitespace-only names",
		distSvc.renameDistrict(id4, "   ").ok == false
	)
	check(
		"DistrictService.renameDistrict trims surrounding whitespace",
		distSvc.renameDistrict(id4, "  Harbor  ").ok == true and distSvc.getDistrict(id4).name == "Harbor"
	)
end

-- 9. LandValueService deterministic worst-case corner congestion & distance-2 industrial pollution
do
	local lvSvc = loadShared("server/Services/LandValueService", {
		GridService = {
			hasRoad = function()
				return false
			end,
			hasRoadAccess = function()
				return true
			end,
		},
		TransitService = {
			hasStopNear = function()
				return false
			end,
		},
		RoadNetworkService = {
			getSegmentStats = function(x, z)
				if x == 11 and z == 10 then
					return { congestion = 20 }
				elseif x == 10 and z == 11 then
					return { congestion = 80 }
				elseif x == 20 and z == 21 then
					return { congestion = 20 }
				elseif x == 21 and z == 20 then
					return { congestion = 80 }
				end
				return nil
			end,
		},
		TourismService = {
			getAttractivenessNear = function()
				return 0
			end,
		},
		EconomicPolicyService = {
			getModifiers = function()
				return { pollutionHint = 0 }
			end,
			residentialPolicy = function()
				return 0
			end,
		},
		DistrictService = {
			getDistrictAt = function()
				return nil
			end,
		},
	})
	local bA: any = { id = "a", x = 10, z = 10, zoneType = "Residential", landValue = 50 }
	local bB: any = { id = "b", x = 20, z = 20, zoneType = "Residential", landValue = 50 }
	local ind: any = { id = "i", x = 12, z = 10, zoneType = "Industrial", landValue = 50 } -- Chebyshev dist 2 from bA
	local map: { [string]: any } = { a = bA, b = bB, i = ind }
	lvSvc.updateAll(map, 60, function(x, z)
		for _, b in map do
			if b.x == x and b.z == z then
				return b
			end
		end
		return nil
	end, 0)
	check(
		"LandValueService corner congestion is deterministic (dist-2 industry adds 0.04 pollution)",
		math.abs((bA.pollutionScore or 0) - 0.04) < 1e-4 and (bB.pollutionScore or 0) == 0
	)
	-- Now remove industry so bA and bB have identical environment except swapped road neighbors (20 vs 80)
	map.i = nil
	lvSvc.updateAll(map, 60, function()
		return nil
	end, 0)
	check("LandValueService gives identical land value to swapped-order corner lots", bA.landValue == bB.landValue)
end

-- 11. DistrictService.restoreDistricts deduplicates overlapping cells
do
	local city = roblox.Instance.new("Folder")
	local distSvc = makeLoader(shared, city)("server/Services/DistrictService", {
		MapService = {
			getCityFolder = function()
				return city
			end,
		},
	})
	distSvc.restoreDistricts({
		{
			id = "dist1",
			name = "North",
			colorIndex = 1,
			cells = { { x = 5, z = 5 }, { x = 5, z = 5 }, { x = 6, z = 5 } },
			policies = {} :: any,
		},
		{
			id = "dist2",
			name = "South",
			colorIndex = 2,
			cells = { { x = 5, z = 5 }, { x = 7, z = 5 } },
			policies = {} :: any,
		},
	})
	local d1 = distSvc.getDistrict("dist1")
	local d2 = distSvc.getDistrict("dist2")
	check(
		"DistrictService.restoreDistricts deduplicates cells within and across districts",
		d1 ~= nil
			and d2 ~= nil
			and #d1.cells == 2
			and #d2.cells == 1
			and distSvc.getDistrictIdAtKey(shared.GridUtil.cellKey(5, 5)) == "dist1"
	)
end

print(string.format("AuditImprovements: %d server regression checks passed.", passed))
