--!strict
--[[
	Bus stops, routes, ridership estimates, and bus fleet (Phase 4).
	Buses use TrafficSimulationService — no Script per bus.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local RoadService = require(script.Parent.RoadService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
local BuildingService = require(script.Parent.BuildingService)

local TransitService = {}

type BusStop = {
	id: string,
	x: number,
	z: number,
	roadX: number,
	roadZ: number,
	waiting: number,
	model: Model?,
}

type BusRoute = {
	id: string,
	name: string,
	stopIds: { string },
	busCount: number,
	valid: boolean,
	status: string,
	ridership: number,
	pathSegments: { { Types.CellKey } }, -- path between stop i and i+1 (and last→first)
	activeBusIds: { string },
	nextStopIndex: { [string]: number }, -- busId → stop index heading toward
}

local stops: { [string]: BusStop } = {}
local stopsByCell: { [Types.CellKey]: string } = {}
local routes: { [string]: BusRoute } = {}
local nextStopId = 1
local nextRouteId = 1
local remotes: any = nil
local lastPassengersServedTick = 0
local lastOperatingCost = 0
local lastTicketRevenue = 0

local function transitFolder(): Folder
	return MapService.getFolder(Config.FOLDER_TRANSIT)
end

local function stopsFolder(): Folder
	local root = transitFolder()
	local existing = root:FindFirstChild(TrafficConfig.FOLDER_BUS_STOPS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = TrafficConfig.FOLDER_BUS_STOPS
	f.Parent = root
	return f
end

local function createStopModel(stop: BusStop): Model
	local model = Instance.new("Model")
	model.Name = "BusStop_" .. stop.id

	local pole = Instance.new("Part")
	pole.Name = "Pole"
	pole.Anchored = true
	pole.CanCollide = false
	pole.Material = Enum.Material.Metal
	pole.Color = TrafficConfig.BUS_STOP_COLOR
	pole.Size = Vector3.new(0.35, TrafficConfig.BUS_STOP_SIZE.Y, 0.35)
	pole.Position = GridUtil.gridToWorld(stop.x, stop.z, Config.MAP_HEIGHT + pole.Size.Y / 2 + 0.1)
	pole:SetAttribute("GridX", stop.x)
	pole:SetAttribute("GridZ", stop.z)
	pole:SetAttribute("BusStopId", stop.id)
	pole.Parent = model

	local sign = Instance.new("Part")
	sign.Name = "Sign"
	sign.Anchored = true
	sign.CanCollide = false
	sign.Material = Enum.Material.SmoothPlastic
	sign.Color = Color3.fromRGB(240, 240, 245)
	sign.Size = Vector3.new(TrafficConfig.BUS_STOP_SIZE.X, 0.8, 0.15)
	sign.Position = pole.Position + Vector3.new(0, pole.Size.Y * 0.35, 0)
	sign.Parent = model

	local board = Instance.new("Part")
	board.Name = "Shelter"
	board.Anchored = true
	board.CanCollide = false
	board.Material = Enum.Material.Glass
	board.Transparency = 0.4
	board.Color = Color3.fromRGB(140, 180, 220)
	board.Size = Vector3.new(TrafficConfig.BUS_STOP_SIZE.X * 0.7, 1.6, 0.2)
	board.Position = pole.Position + Vector3.new(0.6, 0, 0)
	board.Parent = model

	model.PrimaryPart = pole
	model:SetAttribute("BusStopId", stop.id)
	model.Parent = stopsFolder()
	return model
end

local function findAdjacentRoad(x: number, z: number): (number?, number?)
	return RoadNetworkService.nearestRoad(x, z)
end

function TransitService.init(remoteMap: any?)
	remotes = remoteMap
	table.clear(stops)
	table.clear(stopsByCell)
	table.clear(routes)
	nextStopId = 1
	nextRouteId = 1
	lastPassengersServedTick = 0
	lastOperatingCost = 0
	lastTicketRevenue = 0
	print("[TransitService] Ready (bus stops & routes)")
end

function TransitService.getStopAt(x: number, z: number): BusStop?
	local id = stopsByCell[GridUtil.cellKey(x, z)]
	if id then
		return stops[id]
	end
	return nil
end

function TransitService.placeBusStop(player: Player, x: number, z: number): Types.ActionResult
	x = math.floor(x)
	z = math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end

	local can, reason = GridService.canPlaceBusStop(x, z)
	if not can then
		return { ok = false, message = reason or "Cannot place bus stop" }
	end

	local rx, rz = findAdjacentRoad(x, z)
	if not rx or not rz then
		return { ok = false, message = "Bus stop must be adjacent to a road" }
	end

	local cost = TrafficConfig.BUS_STOP_COST
	if not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for bus stop.", "error")
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, "Bus stop") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local id = "S" .. tostring(nextStopId)
	nextStopId += 1
	local stop: BusStop = {
		id = id,
		x = x,
		z = z,
		roadX = rx,
		roadZ = rz,
		waiting = 0,
		model = nil,
	}
	stop.model = createStopModel(stop)
	stops[id] = stop
	stopsByCell[GridUtil.cellKey(x, z)] = id
	GridService.setBusStop(x, z, id)

	return {
		ok = true,
		message = "Bus stop placed",
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function TransitService.removeBusStop(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local stop = TransitService.getStopAt(x, z)
	if not stop then
		return nil
	end

	-- Invalidate routes using this stop
	for _, route in routes do
		for _, sid in route.stopIds do
			if sid == stop.id then
				route.valid = false
				route.status = "Needs repair — stop removed"
				TransitService._despawnRouteBuses(route)
				break
			end
		end
	end

	if stop.model then
		stop.model:Destroy()
	end
	stops[stop.id] = nil
	stopsByCell[GridUtil.cellKey(x, z)] = nil
	GridService.setBusStop(x, z, nil)

	if doRefund then
		local refund = math.floor(TrafficConfig.BUS_STOP_COST * TrafficConfig.BUS_STOP_REFUND)
		EconomyService.refund(refund, "Bus stop demolition")
	end

	return { ok = true, message = "Bus stop removed", money = EconomyService.getMoney() }
end

function TransitService._despawnRouteBuses(route: BusRoute)
	for _, busId in route.activeBusIds do
		TrafficSimulationService.despawnVehicle(busId, true)
	end
	table.clear(route.activeBusIds)
	table.clear(route.nextStopIndex)
end

local function rebuildRoutePaths(route: BusRoute): boolean
	table.clear(route.pathSegments)
	if #route.stopIds < 2 then
		route.valid = false
		route.status = "Need at least 2 stops"
		return false
	end

	local ordered = {}
	for _, sid in route.stopIds do
		local stop = stops[sid]
		if not stop then
			route.valid = false
			route.status = "Missing stop"
			return false
		end
		table.insert(ordered, stop)
	end

	-- Paths between consecutive stops + loop back
	for i = 1, #ordered do
		local a = ordered[i]
		local b = ordered[if i < #ordered then i + 1 else 1]
		local path = RoadNetworkService.findPath(a.roadX, a.roadZ, b.roadX, b.roadZ)
		if not path or #path < 2 then
			route.valid = false
			route.status = string.format("No road path between stops %d and %d", i, if i < #ordered then i + 1 else 1)
			return false
		end
		table.insert(route.pathSegments, path)
	end

	route.valid = true
	route.status = "Operating"
	return true
end

function TransitService.createRoute(player: Player, stopIdList: any, name: any, busCount: any): Types.ActionResult
	if typeof(stopIdList) ~= "table" then
		return { ok = false, message = "Invalid stop list" }
	end
	local ids: { string } = {}
	for _, sid in stopIdList do
		if typeof(sid) ~= "string" then
			return { ok = false, message = "Invalid stop id" }
		end
		if not stops[sid] then
			return { ok = false, message = "Unknown bus stop: " .. sid }
		end
		table.insert(ids, sid)
	end
	if #ids < 2 then
		return { ok = false, message = "Route needs at least 2 stops" }
	end
	if #ids > TrafficConfig.MAX_STOPS_PER_ROUTE then
		return { ok = false, message = "Too many stops" }
	end

	local count = if typeof(busCount) == "number" then math.floor(busCount) else TrafficConfig.DEFAULT_BUSES_PER_ROUTE
	count = math.clamp(count, 1, TrafficConfig.MAX_BUSES_PER_ROUTE)
	local routeName = if typeof(name) == "string" and name ~= "" then name else ("Route " .. tostring(nextRouteId))

	local cost = TrafficConfig.ROUTE_CREATE_COST
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, "Bus route") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local id = "R" .. tostring(nextRouteId)
	nextRouteId += 1
	local route: BusRoute = {
		id = id,
		name = routeName,
		stopIds = ids,
		busCount = count,
		valid = false,
		status = "Validating",
		ridership = 0,
		pathSegments = {},
		activeBusIds = {},
		nextStopIndex = {},
	}
	routes[id] = route

	if not rebuildRoutePaths(route) then
		-- Keep route but mark invalid; still charged create cost
		EconomyService.notify(player, route.status, "warning")
		return {
			ok = true,
			message = "Route created but invalid: " .. route.status,
			cost = cost,
			money = EconomyService.getMoney(),
		}
	end

	TransitService._spawnBusesForRoute(route)
	EconomyService.notify(player, "Bus route " .. routeName .. " operating.", "success")
	return {
		ok = true,
		message = "Route created",
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function TransitService.deleteRoute(player: Player, routeId: any): Types.ActionResult
	if typeof(routeId) ~= "string" or not routes[routeId] then
		return { ok = false, message = "Unknown route" }
	end
	local route = routes[routeId]
	TransitService._despawnRouteBuses(route)
	routes[routeId] = nil
	EconomyService.notify(player, "Bus route deleted.", "info")
	return { ok = true, message = "Route deleted" }
end

function TransitService._spawnBusesForRoute(route: BusRoute)
	if not route.valid then
		return
	end
	TransitService._despawnRouteBuses(route)

	for i = 1, route.busCount do
		local segIndex = ((i - 1) % #route.pathSegments) + 1
		local path = route.pathSegments[segIndex]
		if path then
			local busId = TrafficSimulationService.spawnVehicle(table.clone(path), "bus", {
				isBus = true,
				routeId = route.id,
				passengers = 0,
			})
			if busId then
				table.insert(route.activeBusIds, busId)
				route.nextStopIndex[busId] = segIndex
				TrafficSimulationService.setBusDwellFlag(busId)
			end
		end
	end
end

function TransitService.onRoadChanged()
	for _, route in routes do
		if rebuildRoutePaths(route) then
			-- Respawn if buses died
			local alive = 0
			for _, busId in route.activeBusIds do
				if TrafficSimulationService.getVehicle(busId) then
					alive += 1
				end
			end
			if alive < route.busCount then
				TransitService._spawnBusesForRoute(route)
			end
		else
			TransitService._despawnRouteBuses(route)
		end
	end
end

local function estimateStopDemand(stop: BusStop): number
	local demand = TrafficConfig.PASSENGERS_PER_STOP_BASE
	local r = TrafficConfig.PASSENGER_RADIUS_CELLS
	for _, bld in BuildingService.getBuildings() do
		local dx = math.abs(bld.x - stop.x)
		local dz = math.abs(bld.z - stop.z)
		if dx <= r and dz <= r and bld.operational then
			if bld.zoneType == "Residential" then
				demand += bld.occupied * TrafficConfig.PASSENGERS_PER_NEARBY_RESIDENT
			elseif bld.zoneType == "Commercial" or bld.zoneType == "Industrial" then
				demand += bld.occupied * TrafficConfig.PASSENGERS_PER_NEARBY_RESIDENT * 0.6
			end
		end
	end
	return math.min(demand, TrafficConfig.MAX_WAITING_PER_STOP)
end

--- Called each sim tick: ridership, costs, respawn buses that finished a segment.
function TransitService.simulationTick(): (number, number, number)
	-- operatingCost, ticketRevenue, passengersServedThisTick
	local operating = 0
	local tickets = 0
	local served = 0

	-- Update waiting at stops
	local totalWaiting = 0
	for _, stop in stops do
		local target = estimateStopDemand(stop)
		-- Approach target gradually
		stop.waiting = math.clamp(stop.waiting * 0.7 + target * 0.3, 0, TrafficConfig.MAX_WAITING_PER_STOP)
		totalWaiting += stop.waiting
	end

	for _, route in routes do
		if route.valid then
			operating += TrafficConfig.ROUTE_OPERATING_COST
			operating += route.busCount * TrafficConfig.ROUTE_BUS_COST

			-- Board passengers onto active buses / mark served
			local routeWaiting = 0
			for _, sid in route.stopIds do
				local s = stops[sid]
				if s then
					routeWaiting += s.waiting
				end
			end
			local capacity = route.busCount * TrafficConfig.BUS_CAPACITY
			local DistrictService = require(script.Parent.DistrictService)
			local transitBoost = 1 + math.min(0.25, DistrictService.getTransitPriorityRoutesBonus() * 0.08)
			local boarded = math.min(routeWaiting * 0.35 * transitBoost, capacity)
			route.ridership = math.floor(boarded + 0.5)
			served += route.ridership

			-- Reduce waiting
			local share = if #route.stopIds > 0 then boarded / #route.stopIds else 0
			for _, sid in route.stopIds do
				local s = stops[sid]
				if s then
					s.waiting = math.max(0, s.waiting - share)
				end
			end

			if TrafficConfig.TICKET_REVENUE_ENABLED then
				tickets += route.ridership * TrafficConfig.TICKET_REVENUE_PER_PASSENGER
			end

			-- Respawn finished buses on next segment
			local stillActive = {}
			for _, busId in route.activeBusIds do
				local v = TrafficSimulationService.getVehicle(busId)
				if v then
					table.insert(stillActive, busId)
				else
					-- Finished segment — spawn next
					local prevIdx = route.nextStopIndex[busId] or 1
					local nextIdx = (prevIdx % #route.pathSegments) + 1
					local path = route.pathSegments[nextIdx]
					if path then
						local newId = TrafficSimulationService.spawnVehicle(table.clone(path), "bus", {
							isBus = true,
							routeId = route.id,
							passengers = math.floor(route.ridership / math.max(route.busCount, 1)),
						})
						if newId then
							table.insert(stillActive, newId)
							route.nextStopIndex[newId] = nextIdx
							TrafficSimulationService.setBusDwellFlag(newId)
						end
					end
					route.nextStopIndex[busId] = nil
				end
			end
			route.activeBusIds = stillActive

			-- Top up fleet if short
			if #route.activeBusIds < route.busCount then
				TransitService._spawnBusesForRoute(route)
			end
		end
	end

	operating += (function()
		local n = 0
		for _ in stops do
			n += 1
		end
		return n * TrafficConfig.BUS_STOP_MAINTENANCE
	end)()

	lastOperatingCost = operating
	lastTicketRevenue = tickets
	lastPassengersServedTick = served
	return operating, tickets, served
end

function TransitService.getRouteInfos(): { Types.BusRouteInfo }
	local list = {}
	for _, route in routes do
		local waiting = 0
		for _, sid in route.stopIds do
			local s = stops[sid]
			if s then
				waiting += s.waiting
			end
		end
		table.insert(list, {
			id = route.id,
			name = route.name,
			stopIds = table.clone(route.stopIds),
			busCount = route.busCount,
			valid = route.valid,
			status = route.status,
			ridership = route.ridership,
			waiting = math.floor(waiting + 0.5),
		})
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

function TransitService.getStatsExtras(): (number, number, number, number)
	-- activeRoutes, waiting, operatingCost, passengersThisTick
	local active = 0
	local waiting = 0
	for _, route in routes do
		if route.valid then
			active += 1
		end
	end
	for _, stop in stops do
		waiting += stop.waiting
	end
	return active, math.floor(waiting + 0.5), lastOperatingCost, lastPassengersServedTick
end

function TransitService.getStopCount(): number
	local n = 0
	for _ in stops do
		n += 1
	end
	return n
end

--- Chebyshev distance check for land-value / accessibility bonuses.
function TransitService.hasStopNear(x: number, z: number, radius: number): boolean
	for _, stop in stops do
		local dx = math.abs(stop.x - x)
		local dz = math.abs(stop.z - z)
		if math.max(dx, dz) <= radius then
			return true
		end
	end
	return false
end

function TransitService.getCounters(): (number, number)
	return nextStopId, nextRouteId
end

function TransitService.setCounters(stopId: number, routeId: number)
	if typeof(stopId) == "number" and stopId >= 1 then
		nextStopId = math.floor(stopId)
	end
	if typeof(routeId) == "number" and routeId >= 1 then
		nextRouteId = math.floor(routeId)
	end
end

function TransitService.exportState(): {
	stops: { { id: string, x: number, z: number, roadX: number, roadZ: number } },
	routes: { { id: string, name: string, stopIds: { string }, busCount: number } },
}
	local stopList = {}
	for _, s in stops do
		table.insert(stopList, {
			id = s.id,
			x = s.x,
			z = s.z,
			roadX = s.roadX,
			roadZ = s.roadZ,
		})
	end
	local routeList = {}
	for _, r in routes do
		table.insert(routeList, {
			id = r.id,
			name = r.name,
			stopIds = table.clone(r.stopIds),
			busCount = r.busCount,
		})
	end
	return { stops = stopList, routes = routeList }
end

function TransitService.restoreStop(raw: { id: string, x: number, z: number, roadX: number, roadZ: number }): boolean
	local x, z = math.floor(raw.x), math.floor(raw.z)
	if not GridUtil.inBounds(x, z) then
		return false
	end
	if TransitService.getStopAt(x, z) then
		return false
	end
	local can = GridService.canPlaceBusStop(x, z)
	if not can then
		return false
	end
	local rx, rz = raw.roadX, raw.roadZ
	if not RoadService.hasRoad(rx, rz) then
		local nrx, nrz = findAdjacentRoad(x, z)
		if not nrx then
			return false
		end
		rx, rz = nrx, nrz
	end
	local id = raw.id
	if typeof(id) ~= "string" or id == "" or stops[id] then
		id = "S" .. tostring(nextStopId)
		nextStopId += 1
	else
		local num = tonumber(string.match(id, "^S(%d+)$"))
		if num and num >= nextStopId then
			nextStopId = num + 1
		end
	end
	local stop: BusStop = {
		id = id,
		x = x,
		z = z,
		roadX = rx,
		roadZ = rz,
		waiting = 0,
		model = nil,
	}
	stop.model = createStopModel(stop)
	stops[id] = stop
	stopsByCell[GridUtil.cellKey(x, z)] = id
	GridService.setBusStop(x, z, id)
	return true
end

function TransitService.restoreRoute(raw: { id: string, name: string, stopIds: { string }, busCount: number }): boolean
	if typeof(raw.stopIds) ~= "table" or #raw.stopIds < 2 then
		return false
	end
	for _, sid in raw.stopIds do
		if not stops[sid] then
			return false
		end
	end
	local id = raw.id
	if typeof(id) ~= "string" or id == "" or routes[id] then
		id = "R" .. tostring(nextRouteId)
		nextRouteId += 1
	else
		local num = tonumber(string.match(id, "^R(%d+)$"))
		if num and num >= nextRouteId then
			nextRouteId = num + 1
		end
	end
	local count = math.clamp(
		math.floor(raw.busCount or TrafficConfig.DEFAULT_BUSES_PER_ROUTE),
		1,
		TrafficConfig.MAX_BUSES_PER_ROUTE
	)
	local route: BusRoute = {
		id = id,
		name = if typeof(raw.name) == "string" and raw.name ~= "" then raw.name else ("Route " .. id),
		stopIds = table.clone(raw.stopIds),
		busCount = count,
		valid = false,
		status = "Validating",
		ridership = 0,
		pathSegments = {},
		activeBusIds = {},
		nextStopIndex = {},
	}
	routes[id] = route
	if rebuildRoutePaths(route) then
		TransitService._spawnBusesForRoute(route)
		return true
	end
	return true -- kept as invalid route needing repair
end

function TransitService.clearAll()
	for _, route in routes do
		TransitService._despawnRouteBuses(route)
	end
	table.clear(routes)
	local stopCoords = {}
	for _, s in stops do
		table.insert(stopCoords, { x = s.x, z = s.z })
	end
	for _, c in stopCoords do
		TransitService.removeBusStop(c.x, c.z, false)
	end
	nextStopId = 1
	nextRouteId = 1
end

return TransitService
