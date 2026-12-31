--!strict
--[[
	Navigable road graph + A* pathfinding for Phase 4 traffic.
	Builds on RoadService adjacency; tracks per-cell traffic metrics.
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

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local RoadService = require(script.Parent.RoadService)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)

local RoadNetworkService = {}

export type NodeMetrics = {
	vehicleCount: number,
	capacity: number,
	congestion: number, -- 0–100
	avgSpeed: number,
	reservation: string?, -- vehicle id holding intersection
}

local metrics: { [Types.CellKey]: NodeMetrics } = {}
local graphVersion = 0
local pathCache: { [string]: { Types.CellKey } } = {}
local pathFailCache: { [string]: boolean } = {}
local pathCacheVersion = -1
local restrictions: { [Types.CellKey]: string } = {}

local function ensureMetrics(key: Types.CellKey): NodeMetrics
	local m = metrics[key]
	local x, z = GridUtil.parseKey(key)
	local capacity = TrafficConfig.CELL_CAPACITY
	local speedLimit = TrafficConfig.DEFAULT_SPEED_LIMIT
	if RoadService.getCapacity then
		capacity = math.max(1, RoadService.getCapacity(x, z))
	end
	if RoadService.getSpeedLimit then
		speedLimit = RoadService.getSpeedLimit(x, z)
	end
	local degree = RoadNetworkService.getDegree(key)
	if degree >= 3 then
		capacity = math.min(capacity, TrafficConfig.INTERSECTION_CAPACITY + 1)
	end
	if not m then
		m = {
			vehicleCount = 0,
			capacity = capacity,
			congestion = 0,
			avgSpeed = speedLimit,
			reservation = nil,
		}
		metrics[key] = m
	else
		m.capacity = capacity
		if m.vehicleCount == 0 then
			m.avgSpeed = speedLimit
		end
	end
	return m
end

local function heuristic(a: Types.CellKey, b: Types.CellKey): number
	local ax, az = GridUtil.parseKey(a)
	local bx, bz = GridUtil.parseKey(b)
	return (math.abs(ax - bx) + math.abs(az - bz)) * Config.GRID_SIZE
end

local function edgeCost(fromKey: Types.CellKey, toKey: Types.CellKey, prevKey: Types.CellKey?): number
	local base = Config.GRID_SIZE
	local m = ensureMetrics(toKey)
	local tx, tz = GridUtil.parseKey(toKey)
	local speedLimit = if RoadService.getSpeedLimit
		then RoadService.getSpeedLimit(tx, tz)
		else TrafficConfig.DEFAULT_SPEED_LIMIT
	local congestionFactor = 1 + (m.congestion / 100) * TrafficConfig.CONGESTION_COST_WEIGHT
	local turn = 0
	if prevKey then
		local px, pz = GridUtil.parseKey(prevKey)
		local fx, fz = GridUtil.parseKey(fromKey)
		local dx1, dz1 = fx - px, fz - pz
		local dx2, dz2 = tx - fx, tz - fz
		if dx1 ~= dx2 or dz1 ~= dz2 then
			turn = TrafficConfig.TURN_PENALTY * Config.GRID_SIZE
		end
	end
	local speed = math.max(m.avgSpeed, speedLimit * TrafficConfig.CONGESTION_SPEED_FLOOR)
	local timeCost = base / speed
	return timeCost * congestionFactor + turn / speedLimit
end

function RoadNetworkService.init()
	table.clear(metrics)
	table.clear(pathCache)
	table.clear(pathFailCache)
	table.clear(restrictions)
	graphVersion = 0
	pathCacheVersion = -1
	debugLog("[RoadNetworkService] Ready")
end

function RoadNetworkService.notifyGraphChanged()
	graphVersion += 1
	table.clear(pathCache)
	table.clear(pathFailCache)
	pathCacheVersion = graphVersion
	local g = RoadService.getGraph()
	for key in metrics do
		if not g[key] then
			metrics[key] = nil
		end
	end
end

function RoadNetworkService.getGraphVersion(): number
	return graphVersion
end

function RoadNetworkService.getNeighbors(key: Types.CellKey): { Types.CellKey }
	if RoadService.getOutboundNeighbors then
		local list = RoadService.getOutboundNeighbors(key)
		table.sort(list)
		return list
	end
	local g = RoadService.getGraph()
	local n = g[key]
	local list = {}
	if n then
		for nk in n do
			table.insert(list, nk)
		end
	end
	table.sort(list)
	return list
end

function RoadNetworkService.getDegree(key: Types.CellKey): number
	return #RoadNetworkService.getNeighbors(key)
end

function RoadNetworkService.isIntersection(key: Types.CellKey): boolean
	return RoadNetworkService.getDegree(key) >= 3
end

function RoadNetworkService.canPostTurnRule(key: Types.CellKey): boolean
	local neighbors = RoadService.getGraph()[key]
	if not neighbors then
		return false
	end
	local legs = 0
	local outbound = RoadNetworkService.getNeighbors(key)
	for cell in neighbors do
		if table.find(outbound, cell) or table.find(RoadNetworkService.getNeighbors(cell), key) then
			legs += 1
		end
	end
	return legs >= 3
end

function RoadNetworkService.setTurnRule(key: Types.CellKey, restriction: string?)
	if restrictions[key] ~= restriction then
		restrictions[key] = restriction
		RoadNetworkService.notifyGraphChanged()
	end
end

function RoadNetworkService.clearTurnRules()
	if next(restrictions) then
		table.clear(restrictions)
		RoadNetworkService.notifyGraphChanged()
	end
end

function RoadNetworkService.canTurn(from: Types.CellKey?, at: Types.CellKey, to: Types.CellKey): boolean
	local restriction = restrictions[at]
	if not ReleaseConfig.ENABLE_JUNCTION_RULES or not restriction or not from then
		return true
	end
	local JunctionRules = require(ReplicatedStorage.Shared.JunctionRules)
	local x, z = GridUtil.parseKey(at)
	local fromX, fromZ = GridUtil.parseKey(from)
	local toX, toZ = GridUtil.parseKey(to)
	return JunctionRules.allows(restriction :: JunctionRules.Restriction, x - fromX, z - fromZ, toX - x, toZ - z)
end

function RoadNetworkService.hasTurnRules(): boolean
	return ReleaseConfig.ENABLE_JUNCTION_RULES == true and next(restrictions) ~= nil
end

function RoadNetworkService.getMetrics(key: Types.CellKey): NodeMetrics?
	local g = RoadService.getGraph()
	if not g[key] then
		return nil
	end
	return ensureMetrics(key)
end

function RoadNetworkService.setVehicleCount(key: Types.CellKey, count: number)
	local m = ensureMetrics(key)
	m.vehicleCount = math.max(0, count)
	local util = if m.capacity > 0 then m.vehicleCount / m.capacity else 0
	m.congestion = math.clamp(math.floor(util * 100 + 0.5), 0, 100)
	local x, z = GridUtil.parseKey(key)
	local speedLimit = if RoadService.getSpeedLimit
		then RoadService.getSpeedLimit(x, z)
		else TrafficConfig.DEFAULT_SPEED_LIMIT
	local floor = TrafficConfig.CONGESTION_SPEED_FLOOR
	local t = math.clamp(util, 0, 1.5)
	-- Congestion slows relative to THIS road's limit (highways stay faster than locals)
	m.avgSpeed = speedLimit * math.max(floor, 1 - t * (1 - floor))
end

function RoadNetworkService.tryReserveIntersection(key: Types.CellKey, vehicleId: string): boolean
	if not RoadNetworkService.isIntersection(key) then
		return true
	end
	local m = ensureMetrics(key)
	if m.reservation == nil or m.reservation == vehicleId then
		m.reservation = vehicleId
		return true
	end
	return false
end

function RoadNetworkService.releaseReservation(key: Types.CellKey, vehicleId: string)
	local m = metrics[key]
	if m and m.reservation == vehicleId then
		m.reservation = nil
	end
end

function RoadNetworkService.releaseAllForVehicle(vehicleId: string)
	for _, m in metrics do
		if m.reservation == vehicleId then
			m.reservation = nil
		end
	end
end

function RoadNetworkService.canEnter(key: Types.CellKey, vehicleId: string): boolean
	local g = RoadService.getGraph()
	if not g[key] then
		return false
	end
	local m = ensureMetrics(key)
	if RoadNetworkService.isIntersection(key) then
		return RoadNetworkService.tryReserveIntersection(key, vehicleId)
	end
	return m.vehicleCount < m.capacity
end

--- Soft capacity check (caller tracks occupancy separately).
function RoadNetworkService.hasCapacity(key: Types.CellKey): boolean
	local m = ensureMetrics(key)
	return m.vehicleCount < m.capacity
end

--- A* shortest path. Returns ordered cell keys including start and goal, or nil.
function RoadNetworkService.findPath(
	startX: number,
	startZ: number,
	goalX: number,
	goalZ: number,
	approach: Types.CellKey?,
	canPass: ((Types.CellKey) -> boolean)?
): { Types.CellKey }?
	local startKey = GridUtil.cellKey(startX, startZ)
	local goalKey = GridUtil.cellKey(goalX, goalZ)
	local g = RoadService.getGraph()
	if not g[startKey] or not g[goalKey] then
		return nil
	end
	if startKey == goalKey then
		return { startKey }
	end

	local directional = RoadNetworkService.hasTurnRules()
	local startState = if directional then (approach or "") .. ">" .. startKey else startKey
	local cacheKey = startState .. ">" .. goalKey
	-- District policies change without rebuilding the graph. Never share
	-- restricted paths (or failures) with ordinary cars and buses.
	if not canPass and pathCacheVersion == graphVersion then
		if pathFailCache[cacheKey] then
			return nil
		end
		local cached = pathCache[cacheKey]
		if cached then
			return table.clone(cached)
		end
	end

	local open: { Types.CellKey } = { startState }
	local cameFrom: { [Types.CellKey]: Types.CellKey } = {}
	local cellAt: { [Types.CellKey]: Types.CellKey } = { [startState] = startKey }
	local distanceScale = if directional or canPass then 1 / 64 else 1
	local gScore: { [Types.CellKey]: number } = { [startState] = 0 }
	local fScore: { [Types.CellKey]: number } = { [startState] = heuristic(startKey, goalKey) * distanceScale }
	local inOpen: { [Types.CellKey]: boolean } = { [startState] = true }
	local closed: { [Types.CellKey]: boolean } = {}

	local iterations = 0
	local maxIter = 8000

	while #open > 0 do
		iterations += 1
		if iterations > maxIter then
			if not canPass then
				pathFailCache[cacheKey] = true
				pathCacheVersion = graphVersion
			end
			return nil
		end

		local bestIdx = 1
		local bestF = fScore[open[1]] or math.huge
		for i = 2, #open do
			local f = fScore[open[i]] or math.huge
			if f < bestF then
				bestF = f
				bestIdx = i
			end
		end
		local current = open[bestIdx]
		local currentCell = cellAt[current]
		table.remove(open, bestIdx)
		inOpen[current] = nil

		if currentCell == goalKey then
			local path = { currentCell }
			while cameFrom[current] do
				current = cameFrom[current]
				table.insert(path, 1, cellAt[current])
			end
			if not canPass then
				pathCache[cacheKey] = path
				pathCacheVersion = graphVersion
			end
			return table.clone(path)
		end

		closed[current] = true
		local neighbors = RoadNetworkService.getNeighbors(currentCell)
		local prev = if cameFrom[current] then cellAt[cameFrom[current]] else approach
		for _, nk in neighbors do
			local candidate = if directional then currentCell .. ">" .. nk else nk
			local uTurn = directional and prev == nk and #neighbors > 1
			if
				not closed[candidate]
				and not uTurn
				and (not canPass or nk == goalKey or canPass(nk))
				and (not directional or RoadNetworkService.canTurn(prev, currentCell, nk))
			then
				local tentative = (gScore[current] or math.huge) + edgeCost(currentCell, nk, prev)
				if tentative < (gScore[candidate] or math.huge) then
					cameFrom[candidate] = current
					cellAt[candidate] = nk
					gScore[candidate] = tentative
					fScore[candidate] = tentative + heuristic(nk, goalKey) * distanceScale
					if not inOpen[candidate] then
						inOpen[candidate] = true
						table.insert(open, candidate)
					end
				end
			end
		end
	end

	if not canPass then
		pathFailCache[cacheKey] = true
		pathCacheVersion = graphVersion
	end
	return nil
end

function RoadNetworkService.findPathKeys(startKey: Types.CellKey, goalKey: Types.CellKey): { Types.CellKey }?
	local sx, sz = GridUtil.parseKey(startKey)
	local gx, gz = GridUtil.parseKey(goalKey)
	return RoadNetworkService.findPath(sx, sz, gx, gz)
end

function RoadNetworkService.nearestRoad(x: number, z: number): (number?, number?)
	if RoadService.hasRoad(x, z) then
		return x, z
	end
	for _, n in GridUtil.neighbors4(x, z) do
		if GridUtil.inBounds(n.x, n.z) and RoadService.hasRoad(n.x, n.z) then
			return n.x, n.z
		end
	end
	for r = 2, 3 do
		for dx = -r, r do
			for dz = -r, r do
				if math.abs(dx) == r or math.abs(dz) == r then
					local nx, nz = x + dx, z + dz
					if GridUtil.inBounds(nx, nz) and RoadService.hasRoad(nx, nz) then
						return nx, nz
					end
				end
			end
		end
	end
	return nil, nil
end

function RoadNetworkService.getSegmentStats(x: number, z: number): Types.RoadSegmentStats?
	local key = GridUtil.cellKey(x, z)
	if not RoadService.hasRoad(x, z) then
		return nil
	end
	local m = ensureMetrics(key)
	local degree = RoadNetworkService.getDegree(key)
	local util = if m.capacity > 0 then math.clamp(math.floor(100 * m.vehicleCount / m.capacity + 0.5), 0, 100) else 0
	local speedLimit = if RoadService.getSpeedLimit
		then RoadService.getSpeedLimit(x, z)
		else TrafficConfig.DEFAULT_SPEED_LIMIT
	return {
		x = x,
		z = z,
		vehicleCount = m.vehicleCount,
		capacity = m.capacity,
		utilization = util,
		congestion = m.congestion,
		avgSpeed = math.floor(m.avgSpeed * 10) / 10,
		speedLimit = speedLimit,
		degree = degree,
	}
end

function RoadNetworkService.getCongestedCount(threshold: number?): number
	local t = threshold or 60
	local n = 0
	local g = RoadService.getGraph()
	for key, m in metrics do
		if g[key] and m.congestion >= t then
			n += 1
		end
	end
	return n
end

function RoadNetworkService.getOverallCongestion(): number
	local sum, count = 0, 0
	local g = RoadService.getGraph()
	for key, m in metrics do
		if g[key] then
			sum += m.congestion
			count += 1
		end
	end
	if count == 0 then
		return 0
	end
	return math.clamp(math.floor(sum / count + 0.5), 0, 100)
end

function RoadNetworkService.getOverlayData(queues: { [string]: number }?): {
	{
		x: number,
		z: number,
		congestion: number,
		avgSpeed: number,
		speedLimit: number,
		waiting: number?,
	}
}
	local list = {}
	local g = RoadService.getGraph()
	for key in g do
		local m = ensureMetrics(key)
		if m.vehicleCount > 0 or m.congestion > 5 or (queues and queues[key]) then
			local x, z = GridUtil.parseKey(key)
			local speedLimit = if RoadService.getSpeedLimit
				then RoadService.getSpeedLimit(x, z)
				else TrafficConfig.DEFAULT_SPEED_LIMIT
			table.insert(list, {
				x = x,
				z = z,
				congestion = m.congestion,
				avgSpeed = m.avgSpeed,
				speedLimit = speedLimit,
				waiting = if queues then queues[key] else nil,
			})
		end
	end
	return list
end

function RoadNetworkService.validateGraph(): { string }
	local issues = {}
	local g = RoadService.getGraph()
	for key, neighbors in g do
		local x, z = GridUtil.parseKey(key)
		if not RoadService.hasRoad(x, z) then
			table.insert(issues, "Graph node without road: " .. key)
		end
		for nk in neighbors do
			local nx, nz = GridUtil.parseKey(nk)
			if not RoadService.hasRoad(nx, nz) then
				table.insert(issues, "Edge to missing road: " .. key .. "->" .. nk)
			end
			-- One-way roads intentionally produce directed (asymmetric) edges
		end
	end
	return issues
end

function RoadNetworkService.getOverlayDataRich(): {
	{
		x: number,
		z: number,
		congestion: number,
		avgSpeed: number,
		speedLimit: number,
		utilization: number,
		roadType: string?,
	}
}
	local list = {}
	local g = RoadService.getGraph()
	for key in g do
		local m = ensureMetrics(key)
		local x, z = GridUtil.parseKey(key)
		local speedLimit = if RoadService.getSpeedLimit
			then RoadService.getSpeedLimit(x, z)
			else TrafficConfig.DEFAULT_SPEED_LIMIT
		table.insert(list, {
			x = x,
			z = z,
			congestion = m.congestion,
			avgSpeed = m.avgSpeed,
			speedLimit = speedLimit,
			utilization = if m.capacity > 0
				then math.clamp(math.floor(100 * m.vehicleCount / m.capacity + 0.5), 0, 100)
				else 0,
			roadType = if RoadService.getRoadType then RoadService.getRoadType(x, z) else nil,
		})
	end
	return list
end

return RoadNetworkService
