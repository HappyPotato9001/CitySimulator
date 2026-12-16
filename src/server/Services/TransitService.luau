--!strict
--[[
	Bus stops, routes, ridership estimates, and bus fleet (Phase 4).
	Buses use TrafficSimulationService — no Script per bus.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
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
local lastPassengersServedTick = 0
local lastOperatingCost = 0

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

	local y = RoadService.getRoadSurfaceY(stop.x, stop.z)
	local center = GridUtil.gridToWorld(stop.x, stop.z, y)
	local dx, dz = stop.roadX - stop.x, stop.roadZ - stop.z
	local facing = if math.abs(dx) > math.abs(dz)
		then Vector3.new(math.sign(dx), 0, 0)
		else Vector3.new(0, 0, if dz == 0 then 1 else math.sign(dz))
	local frame = CFrame.lookAlong(center, facing)
	local metal, concrete = Enum.Material.Metal, Enum.Material.Concrete
	local steel = Color3.fromRGB(62, 69, 78)
	local roofY = PlayerScaleRules.BUS_SHELTER_HEADROOM

	local function add(
		name: string,
		size: Vector3,
		offset: Vector3,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = frame * CFrame.new(offset)
		part.Anchored = true
		part.CanCollide = solid
		part.CanQuery = solid or name == "Pole"
		part.CanTouch = false
		part.Color = color
		part.Material = material
		part.Parent = model
		return part
	end
	add(
		"Boarding pad",
		Vector3.new(12, 0.18, 10),
		Vector3.new(0, 0.09, -2.8),
		Color3.fromRGB(156, 155, 150),
		concrete,
		true
	)
	add("Canopy", Vector3.new(9.4, 0.28, 4.5), Vector3.new(0, roofY + 0.14, 0), steel, metal, true)
	for _, x in { -4.35, 4.35 } do
		add("Canopy post", Vector3.new(0.25, roofY, 0.25), Vector3.new(x, roofY / 2, 1.9), steel, metal, true)
	end
	local windbreakH = math.max(2.4, roofY - 0.7)
	local glass = add(
		"Windbreak",
		Vector3.new(8.4, windbreakH, 0.15),
		Vector3.new(0, 0.45 + windbreakH * 0.5, 1.94),
		Color3.fromRGB(154, 191, 207),
		Enum.Material.Glass,
		true
	)
	glass.Transparency = 0.55
	local canopyLight = add(
		"CanopyLight",
		Vector3.new(6.8, 0.12, 0.35),
		Vector3.new(0, roofY - 0.08, 0.2),
		Color3.fromRGB(255, 234, 182),
		Enum.Material.Neon,
		false
	)
	canopyLight:AddTag("CityStreetLight")
	add(
		"TactileStrip",
		Vector3.new(11.6, 0.06, 0.65),
		Vector3.new(0, 0.2, -7.2),
		Color3.fromRGB(235, 194, 52),
		concrete,
		false
	)
	add(
		"Waiting bench",
		Vector3.new(5, 0.25, 1.55),
		Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT + 0.18, 0.95),
		Color3.fromRGB(142, 92, 54),
		Enum.Material.Wood,
		true
	)
	add(
		"BenchBack",
		Vector3.new(5, 0.85, 0.18),
		Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT + 0.72, 1.65),
		Color3.fromRGB(142, 92, 54),
		Enum.Material.Wood,
		false
	)
	for _, x in { -1.8, 1.8 } do
		add(
			"Bench leg",
			Vector3.new(0.28, PlayerScaleRules.BENCH_HEIGHT, 0.85),
			Vector3.new(x, PlayerScaleRules.BENCH_HEIGHT / 2 + 0.18, 0.95),
			steel,
			metal,
			false
		)
	end
	local mapBox = add(
		"RouteMapDisplay",
		Vector3.new(0.26, 2.4, 1.7),
		Vector3.new(-4.35, 2.8, 0.7),
		Color3.fromRGB(36, 46, 58),
		metal,
		false
	)
	local mapScreen = Instance.new("Part")
	mapScreen.Name = "RouteMapScreen"
	mapScreen.Anchored = true
	mapScreen.CanCollide = false
	mapScreen.CanQuery = false
	mapScreen.Material = Enum.Material.Neon
	mapScreen.Color = Color3.fromRGB(214, 232, 242)
	mapScreen.Size = Vector3.new(0.08, 1.9, 1.35)
	mapScreen.CFrame = mapBox.CFrame * CFrame.new(0.14, 0, 0)
	mapScreen.Parent = model
	add("TrashBin", Vector3.new(0.9, 1.6, 0.9), Vector3.new(4.35, 0.98, 0.9), Color3.fromRGB(68, 76, 84), metal, false)
	local pole = add("Pole", Vector3.new(0.24, 7.25, 0.24), Vector3.new(5.15, 3.625, -1.8), steel, metal, false)
	pole:SetAttribute("GridX", stop.x)
	pole:SetAttribute("GridZ", stop.z)
	pole:SetAttribute("BusStopId", stop.id)
	local sign = add(
		"Bus sign",
		Vector3.new(1.65, 0.85, 0.17),
		Vector3.new(5.15, 6.65, -1.96),
		TrafficConfig.BUS_STOP_COLOR,
		metal,
		false
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 0.3
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "BUS"
	label.Parent = gui

	model.PrimaryPart = pole
	model:SetAttribute("BusStopId", stop.id)
	model.Parent = stopsFolder()
	return model
end

local function findAdjacentRoad(x: number, z: number): (number?, number?)
	return RoadNetworkService.nearestRoad(x, z)
end

function TransitService.init(_remoteMap: any?)
	table.clear(stops)
	table.clear(stopsByCell)
	table.clear(routes)
	nextStopId = 1
	nextRouteId = 1
	lastPassengersServedTick = 0
	lastOperatingCost = 0
	debugLog("[TransitService] Ready (bus stops & routes)")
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
			if RoadNetworkService.hasTurnRules() then
				route.status ..= ". Check road connections and turn rules."
			end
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

local function spawnBusLeg(route: BusRoute, index: number): string?
	local path = route.pathSegments[index]
	if not path then
		return nil
	end
	local id = TrafficSimulationService.spawnVehicle(table.clone(path), "bus", {
		isBus = true,
		routeId = route.id,
		passengers = math.floor(route.ridership / math.max(route.busCount, 1)),
	})
	if id then
		route.nextStopIndex[id] = index
		TrafficSimulationService.setBusDwellFlag(id)
	end
	return id
end

local function fillBusFleet(route: BusRoute)
	for i = #route.activeBusIds + 1, route.busCount do
		local index = (i - 1) % #route.pathSegments + 1
		local id = spawnBusLeg(route, index)
		if not id then
			break
		end
		table.insert(route.activeBusIds, id)
	end
end

function TransitService._spawnBusesForRoute(route: BusRoute)
	if not route.valid or #route.pathSegments == 0 then
		return
	end
	TransitService._despawnRouteBuses(route)
	fillBusFleet(route)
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
					local newId = spawnBusLeg(route, nextIdx)
					if newId then
						table.insert(stillActive, newId)
					end
					route.nextStopIndex[busId] = nil
				end
			end
			route.activeBusIds = stillActive

			-- Top up fleet if short
			if #route.activeBusIds < route.busCount then
				fillBusFleet(route)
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
	lastPassengersServedTick = served
	return operating, tickets, served
end

export type CitizenBusLeg = {
	id: string,
	routeName: string,
	first: Types.CellKey,
	last: Types.CellKey,
	seconds: number,
	wait: number,
	scheduledWait: number,
	departure: string?,
	boardPoint: Vector3?,
	alightPoint: Vector3?,
}

function TransitService.getCitizenBusLegs(): { CitizenBusLeg }
	local legs: { CitizenBusLeg } = {}
	for _, route in routes do
		if not route.valid or #route.activeBusIds == 0 then
			continue
		end
		local cycleSeconds = 0
		for _, path in route.pathSegments do
			cycleSeconds += math.max(0, #path - 1) * Config.GRID_SIZE / 18 + TrafficConfig.BUS_DWELL_SECONDS
		end
		local scheduledWait = cycleSeconds / (2 * #route.activeBusIds) + 3
		for index, path in route.pathSegments do
			local first, last = path[1], path[#path]
			if not first or not last or first == last then
				continue
			end
			local firstStop = stops[route.stopIds[index]]
			local nextIndex = (index % #route.stopIds) + 1
			local lastStop = stops[route.stopIds[nextIndex]]
			local function stopPadPoint(stop: BusStop?): Vector3?
				local pad = if stop and stop.model then stop.model:FindFirstChild("Boarding pad") else nil
				if pad and pad:IsA("BasePart") then
					return pad.Position + Vector3.new(0, pad.Size.Y / 2, 0)
				end
				return nil
			end
			local id: string? = nil
			for _, vehicleId in route.activeBusIds do
				local bus = TrafficSimulationService.getVehicle(vehicleId)
				if
					bus
					and route.nextStopIndex[vehicleId] == index
					and bus.routeIndex == 1
					and bus.status == "Dwell"
				then
					id = vehicleId
					break
				end
			end
			table.insert(legs, {
				id = route.id .. ":" .. tostring(index),
				routeName = route.name,
				first = first,
				last = last,
				seconds = (#path - 1) * Config.GRID_SIZE / 18,
				wait = if id then 0 else scheduledWait,
				scheduledWait = scheduledWait,
				departure = id,
				boardPoint = stopPadPoint(firstStop),
				alightPoint = stopPadPoint(lastStop),
			})
			if #legs >= 32 then
				return legs
			end
		end
	end
	return legs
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
			activeBuses = #route.activeBusIds,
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
function TransitService.getServedStops(): { { x: number, z: number } }
	local result = {}
	local seen: { [string]: boolean } = {}
	for _, route in routes do
		if not route.valid or #route.activeBusIds == 0 then
			continue
		end
		for _, id in route.stopIds do
			local stop = stops[id]
			if stop and not seen[id] then
				seen[id] = true
				table.insert(result, { x = stop.x, z = stop.z })
			end
		end
	end
	return result
end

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
