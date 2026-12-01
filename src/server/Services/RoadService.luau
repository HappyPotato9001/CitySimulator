--!strict
--[[
	Road placement, types, elevation, one-way graph, visuals (Phases 1 + 8).
	Still grid/cell based — multi-waypoint = chained straight segments.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)

local RoadService = {}

export type RoadCellMeta = {
	roadType: string,
	elevation: number, -- structural elevation (elevated roads); terrain adds separately
	oneWayDx: number, -- travel direction for one-way (0 if two-way)
	oneWayDz: number,
}

-- Undirected visual connectivity; directed travel uses getOutboundNeighbors
local graph: { [Types.CellKey]: { [Types.CellKey]: boolean } } = {}
local roadParts: { [Types.CellKey]: BasePart } = {}
local roadMeta: { [Types.CellKey]: RoadCellMeta } = {}
local markingParts: { [Types.CellKey]: BasePart } = {}
local edgeParts: { [Types.CellKey]: { BasePart } } = {}
local curbParts: { [Types.CellKey]: { BasePart } } = {}
local crosswalkParts: { [Types.CellKey]: { BasePart } } = {}
local supportParts: { [Types.CellKey]: BasePart } = {}
local activeRoadType: string = RoadCatalog.DEFAULT

local function clearPartList(map: { [Types.CellKey]: { BasePart } }, key: Types.CellKey)
	local list = map[key]
	if list then
		for _, p in list do
			p:Destroy()
		end
		map[key] = nil
	end
end

local function roadsFolder(): Folder
	return MapService.getFolder(Config.FOLDER_ROADS)
end

local function terrainY(x: number, z: number): number
	local ok, TerrainService = pcall(function()
		return require(script.Parent.TerrainService)
	end)
	if ok and TerrainService then
		return TerrainService.getWorldY(x, z)
	end
	return Config.MAP_HEIGHT
end

local function neighborCount(key: Types.CellKey): number
	local n = graph[key]
	if not n then
		return 0
	end
	local c = 0
	for _ in n do
		c += 1
	end
	return c
end

local function getMeta(key: Types.CellKey): RoadCellMeta
	local m = roadMeta[key]
	if m then
		return m
	end
	return {
		roadType = RoadCatalog.DEFAULT,
		elevation = 0,
		oneWayDx = 0,
		oneWayDz = 0,
	}
end

local function surfaceY(x: number, z: number, elevation: number): number
	return terrainY(x, z) + Config.ROAD_Y_OFFSET + elevation * RoadCatalog.ELEVATION_STEP
end

local function updateRoadVisual(x: number, z: number)
	local key = GridUtil.cellKey(x, z)
	local part = roadParts[key]
	if not part then
		return
	end
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)
	local degree = neighborCount(key)
	local width = Config.ROAD_WIDTH * def.widthScale
	local y = surfaceY(x, z, meta.elevation)

	if degree >= 3 then
		part.Color = def.color:Lerp(Config.ROAD_INTERSECT_COLOR, 0.35)
		part.Size = Vector3.new(
			Config.GRID_SIZE * 0.95 * def.widthScale,
			Config.ROAD_HEIGHT,
			Config.GRID_SIZE * 0.95 * def.widthScale
		)
	elseif degree == 2 then
		local neighbors = graph[key]
		local keys = {}
		for nk in neighbors do
			table.insert(keys, nk)
		end
		local ax, az = GridUtil.parseKey(keys[1])
		local bx, bz = GridUtil.parseKey(keys[2])
		local straight = (ax == bx) or (az == bz)
		if straight then
			part.Color = def.color
			if ax == bx then
				part.Size = Vector3.new(width, Config.ROAD_HEIGHT, Config.GRID_SIZE * 0.98)
			else
				part.Size = Vector3.new(Config.GRID_SIZE * 0.98, Config.ROAD_HEIGHT, width)
			end
		else
			part.Color = def.color:Lerp(Config.ROAD_INTERSECT_COLOR, 0.4)
			part.Size = Vector3.new(
				Config.GRID_SIZE * 0.9 * def.widthScale,
				Config.ROAD_HEIGHT,
				Config.GRID_SIZE * 0.9 * def.widthScale
			)
		end
	else
		part.Color = def.color
		part.Size = Vector3.new(width, Config.ROAD_HEIGHT, width)
	end
	part.Position = Vector3.new(GridUtil.gridToWorld(x, z, 0).X, y, GridUtil.gridToWorld(x, z, 0).Z)
	part:SetAttribute("RoadType", meta.roadType)
	part:SetAttribute("Elevation", meta.elevation)
	part:SetAttribute("SpeedLimit", def.speedLimit)
	part:SetAttribute("Capacity", def.capacity)

	-- Axis of a straight segment (nil at corners / stubs / intersections)
	local axisX = false
	local axisZ = false
	if degree == 2 then
		local neighbors = graph[key]
		local keys = {}
		for nk in neighbors do
			table.insert(keys, nk)
		end
		local ax, az = GridUtil.parseKey(keys[1])
		local bx, bz = GridUtil.parseKey(keys[2])
		if ax == bx then
			axisZ = true
		elseif az == bz then
			axisX = true
		end
	elseif degree == 1 then
		local neighbors = graph[key]
		for nk in neighbors do
			local nx, nz = GridUtil.parseKey(nk)
			if nx == x then
				axisZ = true
			elseif nz == z then
				axisX = true
			end
			break
		end
	end

	-- Center lane marking (dashed feel via shorter segment)
	local mark = markingParts[key]
	if def.lanes >= 2 and (axisX or axisZ) and degree <= 2 and def.id ~= "Pedestrian" then
		if not mark then
			mark = Instance.new("Part")
			mark.Name = "Marking"
			mark.Anchored = true
			mark.CanCollide = false
			mark.CanQuery = false
			mark.CastShadow = false
			mark.Material = Enum.Material.SmoothPlastic
			mark.Parent = roadsFolder()
			markingParts[key] = mark
		end
		mark.Color = if def.oneWay then Color3.fromRGB(80, 180, 255) else def.markingColor
		mark.Transparency = 0.2
		local markLen = Config.GRID_SIZE * 0.42
		if axisZ then
			mark.Size = Vector3.new(0.14, 0.05, markLen)
		else
			mark.Size = Vector3.new(markLen, 0.05, 0.14)
		end
		mark.Position = part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.55 + 0.02, 0)
	elseif mark then
		mark:Destroy()
		markingParts[key] = nil
	end

	-- Edge lines + curbs for urban roads (not pedestrian / highway-only)
	clearPartList(edgeParts, key)
	clearPartList(curbParts, key)
	local wantsCurb = def.allowsZoning and def.id ~= "Pedestrian" and meta.elevation <= 0
	if wantsCurb and (axisX or axisZ or degree >= 3) then
		local edges = {}
		local curbs = {}
		local half = (if axisZ or degree >= 3 then part.Size.X else part.Size.Z) * 0.5
		local along = Config.GRID_SIZE * 0.92
		local yMark = part.Position.Y + Config.ROAD_HEIGHT * 0.52
		local function addEdge(ox: number, oz: number, sx: number, sz: number)
			local e = Instance.new("Part")
			e.Name = "EdgeLine"
			e.Anchored = true
			e.CanCollide = false
			e.CanQuery = false
			e.CastShadow = false
			e.Material = Enum.Material.SmoothPlastic
			e.Color = Color3.fromRGB(230, 230, 235)
			e.Transparency = 0.35
			e.Size = Vector3.new(sx, 0.04, sz)
			e.Position = Vector3.new(part.Position.X + ox, yMark, part.Position.Z + oz)
			e.Parent = roadsFolder()
			table.insert(edges, e)
		end
		local function addCurb(ox: number, oz: number, sx: number, sz: number)
			local c = Instance.new("Part")
			c.Name = "Curb"
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CastShadow = false
			c.Material = Enum.Material.Concrete
			c.Color = Color3.fromRGB(145, 145, 150)
			c.Size = Vector3.new(sx, 0.22, sz)
			c.Position = Vector3.new(part.Position.X + ox, part.Position.Y + 0.08, part.Position.Z + oz)
			c.Parent = roadsFolder()
			table.insert(curbs, c)
		end
		if axisZ or degree >= 3 then
			local edgeOff = half * 0.92
			addEdge(-edgeOff, 0, 0.1, along)
			addEdge(edgeOff, 0, 0.1, along)
			if def.allowsPedestrians then
				addCurb(-half - 0.2, 0, 0.35, along)
				addCurb(half + 0.2, 0, 0.35, along)
			end
		end
		if axisX or degree >= 3 then
			local edgeOff = (if axisX then part.Size.Z else part.Size.Z) * 0.5 * 0.92
			addEdge(0, -edgeOff, along, 0.1)
			addEdge(0, edgeOff, along, 0.1)
			if def.allowsPedestrians and not axisZ then
				addCurb(0, -half - 0.2, along, 0.35)
				addCurb(0, half + 0.2, along, 0.35)
			end
		end
		edgeParts[key] = edges
		curbParts[key] = curbs
	end

	-- Crosswalk stripes at intersections
	clearPartList(crosswalkParts, key)
	if degree >= 3 and def.allowsPedestrians and def.id ~= "Pedestrian" then
		local stripes = {}
		local yCw = part.Position.Y + Config.ROAD_HEIGHT * 0.55 + 0.03
		for i = -2, 2 do
			local s = Instance.new("Part")
			s.Name = "Crosswalk"
			s.Anchored = true
			s.CanCollide = false
			s.CanQuery = false
			s.CastShadow = false
			s.Material = Enum.Material.SmoothPlastic
			s.Color = Color3.fromRGB(240, 240, 245)
			s.Transparency = 0.25
			s.Size = Vector3.new(Config.GRID_SIZE * 0.55, 0.04, 0.35)
			s.Position = Vector3.new(part.Position.X, yCw, part.Position.Z + i * 0.55)
			s.Parent = roadsFolder()
			table.insert(stripes, s)
		end
		crosswalkParts[key] = stripes
	end

	-- Elevated support pier
	local support = supportParts[key]
	if meta.elevation > 0 or def.elevated then
		if not support then
			support = Instance.new("Part")
			support.Name = "Support"
			support.Anchored = true
			support.CanCollide = false
			support.CanQuery = false
			support.Material = Enum.Material.Concrete
			support.Color = Color3.fromRGB(120, 120, 125)
			support.Parent = roadsFolder()
			supportParts[key] = support
		end
		local pierH = math.max(1, y - Config.MAP_HEIGHT - 0.5)
		support.Size = Vector3.new(0.8, pierH, 0.8)
		support.Position = Vector3.new(part.Position.X, Config.MAP_HEIGHT + pierH / 2, part.Position.Z)
	elseif support then
		support:Destroy()
		supportParts[key] = nil
	end
end

local function link(a: Types.CellKey, b: Types.CellKey)
	if not graph[a] then
		graph[a] = {}
	end
	if not graph[b] then
		graph[b] = {}
	end
	graph[a][b] = true
	graph[b][a] = true
end

local function unlink(a: Types.CellKey, b: Types.CellKey)
	if graph[a] then
		graph[a][b] = nil
	end
	if graph[b] then
		graph[b][a] = nil
	end
end

local function createRoadPart(x: number, z: number, meta: RoadCellMeta): BasePart
	local def = RoadCatalog.get(meta.roadType)
	local part = Instance.new("Part")
	part.Name = string.format("Road_%d_%d", x, z)
	part.Anchored = true
	part.CanCollide = true
	part.Material = if def.id == "Pedestrian" then Enum.Material.Cobblestone else Enum.Material.Asphalt
	part.Color = def.color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.new(Config.ROAD_WIDTH * def.widthScale, Config.ROAD_HEIGHT, Config.ROAD_WIDTH * def.widthScale)
	local y = surfaceY(x, z, meta.elevation)
	part.Position = Vector3.new(GridUtil.gridToWorld(x, z, 0).X, y, GridUtil.gridToWorld(x, z, 0).Z)
	part:SetAttribute("GridX", x)
	part:SetAttribute("GridZ", z)
	part:SetAttribute("IsRoad", true)
	part:SetAttribute("RoadType", meta.roadType)
	part.Parent = roadsFolder()
	return part
end

local function refreshAround(x: number, z: number)
	updateRoadVisual(x, z)
	for _, n in GridUtil.neighbors4(x, z) do
		if GridService.hasRoad(n.x, n.z) then
			updateRoadVisual(n.x, n.z)
		end
	end
end

function RoadService.init()
	table.clear(graph)
	table.clear(roadParts)
	table.clear(roadMeta)
	table.clear(markingParts)
	table.clear(edgeParts)
	table.clear(curbParts)
	table.clear(crosswalkParts)
	table.clear(supportParts)
	activeRoadType = RoadCatalog.DEFAULT
	print("[RoadService] Ready (Phase 16 road visuals)")
end

function RoadService.setActiveRoadType(id: string): boolean
	if RoadCatalog.TYPES[id] then
		activeRoadType = id
		return true
	end
	return false
end

function RoadService.getActiveRoadType(): string
	return activeRoadType
end

function RoadService.hasRoad(x: number, z: number): boolean
	return GridService.hasRoad(x, z)
end

function RoadService.getRoadType(x: number, z: number): string
	return getMeta(GridUtil.cellKey(x, z)).roadType
end

function RoadService.getMetaAt(x: number, z: number): RoadCellMeta?
	local key = GridUtil.cellKey(x, z)
	if not roadParts[key] then
		return nil
	end
	return getMeta(key)
end

function RoadService.getGraph(): { [Types.CellKey]: { [Types.CellKey]: boolean } }
	return graph
end

--- Directed outbound neighbors respecting one-way and elevation slope.
function RoadService.getOutboundNeighbors(key: Types.CellKey): { Types.CellKey }
	local result = {}
	local neighbors = graph[key]
	if not neighbors then
		return result
	end
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)
	if not def.allowsVehicles then
		return result
	end
	local x, z = GridUtil.parseKey(key)
	for nk in neighbors do
		local nx, nz = GridUtil.parseKey(nk)
		local nMeta = getMeta(nk)
		local nDef = RoadCatalog.get(nMeta.roadType)
		if not nDef.allowsVehicles then
			continue
		end
		-- Elevation step limit
		if math.abs(meta.elevation - nMeta.elevation) > RoadCatalog.MAX_SLOPE_DELTA then
			continue
		end
		-- Terrain height slope
		local th = terrainY(x, z)
		local nth = terrainY(nx, nz)
		if math.abs(th - nth) > RoadCatalog.ELEVATION_STEP * 1.2 and meta.elevation == 0 and nMeta.elevation == 0 then
			-- steep natural slope without elevated road — still allow but pathfinding costs more
		end
		if meta.oneWayDx ~= 0 or meta.oneWayDz ~= 0 then
			local dx, dz = nx - x, nz - z
			if dx ~= meta.oneWayDx or dz ~= meta.oneWayDz then
				-- Allow if neighbor is not continuing the one-way (incoming from sides at intersections: only forward)
				continue
			end
		end
		-- Entering a one-way from wrong direction
		if nMeta.oneWayDx ~= 0 or nMeta.oneWayDz ~= 0 then
			local dx, dz = nx - x, nz - z
			-- Travel into n is along (dx,dz); one-way on n means you must leave n in (oneWayDx, oneWayDz)
			-- Entering is OK from any side; leaving is constrained when departing n
		end
		table.insert(result, nk)
	end
	return result
end

function RoadService.areConnected(ax: number, az: number, bx: number, bz: number): boolean
	local startKey = GridUtil.cellKey(ax, az)
	local goalKey = GridUtil.cellKey(bx, bz)
	if not graph[startKey] or not graph[goalKey] then
		return false
	end
	if startKey == goalKey then
		return true
	end
	local visited: { [Types.CellKey]: boolean } = {}
	local queue: { Types.CellKey } = { startKey }
	visited[startKey] = true
	local head = 1
	while head <= #queue do
		local current = queue[head]
		head += 1
		for _, nk in RoadService.getOutboundNeighbors(current) do
			if nk == goalKey then
				return true
			end
			if not visited[nk] then
				visited[nk] = true
				table.insert(queue, nk)
			end
		end
		-- Also undirected fallback for connectivity checks (utilities)
		local undirected = graph[current]
		if undirected then
			for nk in undirected do
				if not visited[nk] then
					visited[nk] = true
					table.insert(queue, nk)
				end
			end
		end
	end
	return visited[goalKey] == true
end

local function placeSingleRoad(
	x: number,
	z: number,
	roadType: string?,
	oneWayDx: number?,
	oneWayDz: number?,
	elevation: number?
): boolean
	local ok, _reason = GridService.canPlaceRoad(x, z)
	if not ok then
		if GridService.hasRoad(x, z) then
			return false
		end
		return false
	end

	if GridService.hasZone(x, z) then
		local ZoningService = require(script.Parent.ZoningService)
		ZoningService.removeZone(x, z, false)
	end

	local rType = roadType or activeRoadType
	local def = RoadCatalog.get(rType)
	local elev = elevation or (if def.elevated then 1 else 0)
	local meta: RoadCellMeta = {
		roadType = def.id,
		elevation = elev,
		oneWayDx = if def.oneWay then (oneWayDx or 0) else 0,
		oneWayDz = if def.oneWay then (oneWayDz or 0) else 0,
	}

	local key = GridUtil.cellKey(x, z)
	GridService.setRoad(x, z, true)
	graph[key] = graph[key] or {}
	roadMeta[key] = meta
	roadParts[key] = createRoadPart(x, z, meta)

	for _, n in GridUtil.neighbors4(x, z) do
		if GridUtil.inBounds(n.x, n.z) and GridService.hasRoad(n.x, n.z) then
			local nMeta = getMeta(GridUtil.cellKey(n.x, n.z))
			if math.abs(nMeta.elevation - meta.elevation) <= RoadCatalog.MAX_SLOPE_DELTA then
				link(key, GridUtil.cellKey(n.x, n.z))
			end
		end
	end

	refreshAround(x, z)
	return true
end

local function cellsFromWaypoints(waypoints: { { x: number, z: number } }): { Types.GridCoord }
	local cells = {}
	local seen: { [Types.CellKey]: boolean } = {}
	for i = 1, #waypoints - 1 do
		local a = waypoints[i]
		local b = waypoints[i + 1]
		local path = GridUtil.straightPath(a.x, a.z, b.x, b.z)
		for _, cell in path do
			local key = GridUtil.cellKey(cell.x, cell.z)
			if not seen[key] then
				seen[key] = true
				table.insert(cells, cell)
			end
		end
	end
	return cells
end

function RoadService.placeRoad(
	player: Player,
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	roadType: string?,
	waypoints: { { x: number, z: number } }?
): Types.ActionResult
	startX = math.floor(startX)
	startZ = math.floor(startZ)
	endX = math.floor(endX)
	endZ = math.floor(endZ)

	local path: { Types.GridCoord }
	if typeof(waypoints) == "table" and #waypoints >= 2 then
		if #waypoints > 32 then
			return { ok = false, message = "Too many road waypoints" }
		end
		local pts = {}
		for _, w in waypoints do
			if typeof(w) ~= "table" or typeof(w.x) ~= "number" or typeof(w.z) ~= "number" then
				return { ok = false, message = "Invalid road waypoint" }
			end
			local wx, wz = math.floor(w.x), math.floor(w.z)
			if not GridUtil.inBounds(wx, wz) then
				return { ok = false, message = "Road waypoint out of bounds" }
			end
			table.insert(pts, { x = wx, z = wz })
		end
		if #pts < 2 then
			return { ok = false, message = "Need at least 2 waypoints" }
		end
		path = cellsFromWaypoints(pts)
	else
		if not GridUtil.inBounds(startX, startZ) or not GridUtil.inBounds(endX, endZ) then
			return { ok = false, message = "Road path out of bounds" }
		end
		path = GridUtil.straightPath(startX, startZ, endX, endZ)
	end

	if #path > Config.MAX_ROAD_LENGTH_CELLS then
		return {
			ok = false,
			message = string.format("Road too long (max %d cells)", Config.MAX_ROAD_LENGTH_CELLS),
		}
	end
	if #path < 1 then
		return { ok = false, message = "Empty path" }
	end

	local rType = if roadType and RoadCatalog.TYPES[roadType] then roadType else activeRoadType
	local def = RoadCatalog.get(rType)

	-- One-way direction from first→last of overall stroke
	local owDx, owDz = 0, 0
	if def.oneWay and #path >= 2 then
		local a, b = path[1], path[#path]
		local dx, dz = b.x - a.x, b.z - a.z
		if math.abs(dx) >= math.abs(dz) then
			owDx = if dx >= 0 then 1 else -1
			owDz = 0
		else
			owDx = 0
			owDz = if dz >= 0 then 1 else -1
		end
	end

	local newCells = {}
	for _, cell in path do
		if not GridUtil.inBounds(cell.x, cell.z) then
			return { ok = false, message = "Path out of bounds" }
		end
		local can, reason = GridService.canPlaceRoad(cell.x, cell.z)
		if can then
			table.insert(newCells, cell)
		elseif not GridService.hasRoad(cell.x, cell.z) then
			return { ok = false, message = reason or "Cannot place road", blockedX = cell.x, blockedZ = cell.z }
		end
	end

	if #newCells == 0 then
		return { ok = false, message = "No new road cells to place" }
	end

	local cost = #newCells * def.costPerCell
	if not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for road.", "error")
		return { ok = false, message = "Insufficient funds", cost = cost, money = EconomyService.getMoney() }
	end
	if not EconomyService.trySpend(cost, def.displayName .. " construction") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local elev = if def.elevated then 1 else 0
	local placed = 0
	local placedCells = {}
	for _, cell in newCells do
		if placeSingleRoad(cell.x, cell.z, rType, owDx, owDz, elev) then
			placed += 1
			table.insert(placedCells, { x = cell.x, z = cell.z })
		end
	end

	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses(path)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local TransitService = require(script.Parent.TransitService)
	TransitService.onRoadChanged()
	local okF, StreetFurnitureService = pcall(function()
		return require(script.Parent.StreetFurnitureService)
	end)
	if okF and StreetFurnitureService then
		StreetFurnitureService.markDirty()
	end

	local okH, ConstructionHistoryService = pcall(function()
		return require(script.Parent.ConstructionHistoryService)
	end)
	if okH and ConstructionHistoryService and ConstructionHistoryService.recordRoadPlace then
		ConstructionHistoryService.recordRoadPlace(placedCells, rType, cost)
	end

	return {
		ok = true,
		message = string.format("Placed %d × %s", placed, def.displayName),
		cost = cost,
		money = EconomyService.getMoney(),
		cellsPlaced = placed,
	}
end

--- Place a single road cell without charging (undo/redo / restore helper).
function RoadService.restoreRoadCell(x: number, z: number, roadType: string, elevation: number?)
	placeSingleRoad(x, z, roadType, 0, 0, elevation or 0)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
end

function RoadService.upgradeRoad(player: Player, x: number, z: number, toType: string): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "No road here" }
	end
	local key = GridUtil.cellKey(x, z)
	local meta = getMeta(key)
	if not RoadCatalog.canUpgrade(meta.roadType, toType) then
		return { ok = false, message = "Cannot upgrade to that type" }
	end
	local cost = RoadCatalog.upgradeCost(meta.roadType, toType)
	if not cost then
		return { ok = false, message = "Invalid upgrade" }
	end
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, "Road upgrade") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local def = RoadCatalog.get(toType)
	meta.roadType = def.id
	if def.elevated then
		meta.elevation = math.max(meta.elevation, 1)
	end
	if not def.oneWay then
		meta.oneWayDx = 0
		meta.oneWayDz = 0
	elseif meta.oneWayDx == 0 and meta.oneWayDz == 0 then
		-- Infer from neighbors
		local neighbors = graph[key]
		if neighbors then
			for nk in neighbors do
				local nx, nz = GridUtil.parseKey(nk)
				local dx, dz = nx - x, nz - z
				if math.abs(dx) + math.abs(dz) == 1 then
					meta.oneWayDx = dx
					meta.oneWayDz = dz
					break
				end
			end
		end
	end
	roadMeta[key] = meta
	refreshAround(x, z)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	return {
		ok = true,
		message = "Upgraded to " .. def.displayName,
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function RoadService.refreshElevation(x: number, z: number)
	if GridService.hasRoad(x, z) then
		updateRoadVisual(x, z)
	end
end

function RoadService.removeRoad(x: number, z: number, doRefund: boolean): Types.ActionResult
	x = math.floor(x)
	z = math.floor(z)
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "No road here" }
	end

	local key = GridUtil.cellKey(x, z)
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)

	local neighbors = graph[key]
	local neighborList: { Types.GridCoord } = {}
	if neighbors then
		for nk in neighbors do
			unlink(key, nk)
			local nx, nz = GridUtil.parseKey(nk)
			table.insert(neighborList, { x = nx, z = nz })
		end
	end
	graph[key] = nil
	roadMeta[key] = nil

	local part = roadParts[key]
	if part then
		part:Destroy()
		roadParts[key] = nil
	end
	if markingParts[key] then
		markingParts[key]:Destroy()
		markingParts[key] = nil
	end
	clearPartList(edgeParts, key)
	clearPartList(curbParts, key)
	clearPartList(crosswalkParts, key)
	if supportParts[key] then
		supportParts[key]:Destroy()
		supportParts[key] = nil
	end
	GridService.setRoad(x, z, false)

	for _, n in neighborList do
		updateRoadVisual(n.x, n.z)
	end

	if doRefund then
		local refund = math.floor(def.costPerCell * Config.BULLDOZE_ROAD_REFUND_PERCENT)
		EconomyService.refund(refund, "Road demolition refund")
	end

	-- Warn about buildings losing access (don't auto-delete)
	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses({ { x = x, z = z } })
	local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
	TrafficSimulationService.onRoadRemoved(x, z)
	local TransitService = require(script.Parent.TransitService)
	TransitService.onRoadChanged()
	local TrafficControlService = require(script.Parent.TrafficControlService)
	TrafficControlService.removeAt(x, z, false)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local okF, StreetFurnitureService = pcall(function()
		return require(script.Parent.StreetFurnitureService)
	end)
	if okF and StreetFurnitureService then
		StreetFurnitureService.markDirty()
	end

	return { ok = true, message = "Road removed", money = EconomyService.getMoney() }
end

function RoadService.getAllRoadCells(): { Types.GridCoord }
	local list = {}
	for key in roadParts do
		local x, z = GridUtil.parseKey(key)
		table.insert(list, { x = x, z = z })
	end
	return list
end

function RoadService.getRoadCount(): number
	local n = 0
	for _ in roadParts do
		n += 1
	end
	return n
end

function RoadService.getMaintenanceTotal(): number
	local sum = 0
	for key, meta in roadMeta do
		local def = RoadCatalog.get(meta.roadType)
		sum += def.maintenancePerCell
	end
	-- Fallback for roads without meta
	for key in roadParts do
		if not roadMeta[key] then
			sum += Config.ROAD_MAINTENANCE_PER_CELL
		end
	end
	return sum
end

function RoadService.getCapacity(x: number, z: number): number
	local def = RoadCatalog.get(getMeta(GridUtil.cellKey(x, z)).roadType)
	return def.capacity
end

function RoadService.getSpeedLimit(x: number, z: number): number
	local def = RoadCatalog.get(getMeta(GridUtil.cellKey(x, z)).roadType)
	return def.speedLimit
end

function RoadService.exportRoads(): {
	{
		x: number,
		z: number,
		roadType: string?,
		elevation: number?,
		oneWayDx: number?,
		oneWayDz: number?,
	}
}
	local list = {}
	for key in roadParts do
		local x, z = GridUtil.parseKey(key)
		local meta = getMeta(key)
		table.insert(list, {
			x = x,
			z = z,
			roadType = meta.roadType,
			elevation = meta.elevation,
			oneWayDx = meta.oneWayDx,
			oneWayDz = meta.oneWayDz,
		})
	end
	return list
end

function RoadService.restoreRoads(cells: { any })
	for _, cell in cells do
		local x, z = math.floor(cell.x), math.floor(cell.z)
		if GridUtil.inBounds(x, z) and not GridService.hasRoad(x, z) then
			local rType = if typeof(cell.roadType) == "string" then cell.roadType else RoadCatalog.DEFAULT
			local elev = if typeof(cell.elevation) == "number" then cell.elevation else 0
			local odx = if typeof(cell.oneWayDx) == "number" then cell.oneWayDx else 0
			local odz = if typeof(cell.oneWayDz) == "number" then cell.oneWayDz else 0
			placeSingleRoad(x, z, rType, odx, odz, elev)
		end
	end
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
end

function RoadService.clearAll()
	local keys = {}
	for key in roadParts do
		table.insert(keys, key)
	end
	for _, key in keys do
		local x, z = GridUtil.parseKey(key)
		RoadService.removeRoad(x, z, false)
	end
end

return RoadService
