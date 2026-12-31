--!strict
--[[
	Phase 9 — regional connections + import/export against city resource stocks.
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
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local SupplyChainService = require(script.Parent.SupplyChainService)

local TradeService = {}

type Connection = {
	id: string,
	kind: string, -- Highway | RegionalRoad
	x: number,
	z: number,
	capacity: number,
	usage: number,
	operational: boolean,
	autoDetected: boolean,
	model: Model?,
}

local connections: { [string]: Connection } = {}
local nextId = 1
local autoTrade = EconomyConfig.DEFAULT_AUTO_TRADE
local lastImportCost = 0
local lastExportRevenue = 0
local lastImportUnits = 0
local lastExportUnits = 0
local importCostMult = 1
local capacityMult = 1
local freightRailBonus = 0

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(EconomyConfig.FOLDER_CONNECTIONS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = EconomyConfig.FOLDER_CONNECTIONS
	f.Parent = city
	return f
end

local function createVisual(c: Connection): Model
	local model = Instance.new("Model")
	model.Name = c.kind .. "_" .. c.id
	local groundY = Config.MAP_HEIGHT
	local pos = GridUtil.gridToWorld(c.x, c.z, groundY)

	local function gatePart(
		name: string,
		pSize: Vector3,
		pPos: Vector3,
		pCol: Color3,
		mat: Enum.Material,
		castShadow: boolean?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = if castShadow ~= nil then castShadow else true
		p.Material = mat
		p.Color = pCol
		p.Size = pSize
		p.CFrame = CFrame.new(pPos)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	-- Ground-level concrete/steel roadway apron (not floating)
	local pad = gatePart(
		"Pad",
		Vector3.new(Config.GRID_SIZE * 0.9, 0.12, Config.GRID_SIZE * 0.9),
		pos + Vector3.new(0, 0.06, 0),
		Color3.fromRGB(78, 86, 98),
		Enum.Material.Concrete,
		false
	)
	local steelCol = Color3.fromRGB(72, 82, 94)
	local yellowCol = Color3.fromRGB(232, 184, 52)
	local concreteCol = Color3.fromRGB(168, 172, 176)

	-- Twin gantry piers straddling the road + high-clearance overhead truss
	for _, sx in { -6.8, 6.8 } do
		gatePart(
			"GatePillar",
			Vector3.new(0.85, 9.0, 0.95),
			pos + Vector3.new(sx, 4.5, 0),
			steelCol,
			Enum.Material.Metal
		)
		gatePart(
			"PillarBase",
			Vector3.new(1.15, 0.9, 1.25),
			pos + Vector3.new(sx, 0.45, 0),
			yellowCol,
			Enum.Material.Concrete,
			false
		)
	end
	gatePart("GateGantry", Vector3.new(14.6, 0.85, 0.95), pos + Vector3.new(0, 8.7, 0), steelCol, Enum.Material.Metal)

	-- Roadside precast toll booth kiosk beside +X pier
	gatePart(
		"TollBooth",
		Vector3.new(2.2, 4.6, 2.8),
		pos + Vector3.new(6.8, 2.3, 1.4),
		concreteCol,
		Enum.Material.Concrete
	)
	gatePart(
		"BoothWindow",
		Vector3.new(0.14, 1.6, 1.8),
		pos + Vector3.new(5.68, 2.7, 1.4),
		Color3.fromRGB(172, 214, 232),
		Enum.Material.Glass,
		false
	)

	-- Overhead illuminated gantry board + readable regional badge
	local sign = gatePart(
		"Sign",
		Vector3.new(7.4, 1.8, 0.35),
		pos + Vector3.new(0, 8.7, 0.6),
		if c.operational then Color3.fromRGB(52, 168, 96) else Color3.fromRGB(180, 80, 70),
		Enum.Material.Neon,
		false
	)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.Parent = sign
	local sgLbl = Instance.new("TextLabel")
	sgLbl.Size = UDim2.fromScale(1, 1)
	sgLbl.BackgroundTransparency = 1
	sgLbl.TextColor3 = Color3.new(1, 1, 1)
	sgLbl.TextScaled = true
	sgLbl.Font = Enum.Font.GothamBold
	sgLbl.Text = if c.autoDetected then "REGIONAL HIGHWAY" else "TRADE GATE"
	sgLbl.Parent = sg

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(100, 24)
	bb.AlwaysOnTop = true
	bb.Adornee = sign
	bb.Parent = sign
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = if c.autoDetected then "Region ↕" else "Gate"
	label.Parent = bb

	model.PrimaryPart = pad
	model:SetAttribute("GridX", c.x)
	model:SetAttribute("GridZ", c.z)
	model:SetAttribute("ConnectionId", c.id)
	model.Parent = folder()
	return model
end

local function totalCapacity(): number
	local sum = 0
	for _, c in connections do
		if c.operational then
			sum += c.capacity
		end
	end
	return math.floor(sum * (capacityMult + freightRailBonus))
end

function TradeService.init()
	folder()
	connections = {}
	nextId = 1
	autoTrade = EconomyConfig.DEFAULT_AUTO_TRADE
	lastImportCost = 0
	lastExportRevenue = 0
	lastImportUnits = 0
	lastExportUnits = 0
	importCostMult = 1
	capacityMult = 1
	freightRailBonus = 0
	debugLog("[TradeService] Ready")
end

function TradeService.setFreightRailBonus(bonus: number)
	freightRailBonus = if typeof(bonus) == "number" and bonus == bonus then math.clamp(bonus, 0, 1.0) else 0
end

function TradeService.setModifiers(capMult: number?, importMult: number?)
	capacityMult = math.max(0.2, capMult or 1)
	importCostMult = math.max(0.5, importMult or 1)
end

function TradeService.setAutoTrade(enabled: boolean)
	autoTrade = enabled == true
end

function TradeService.getAutoTrade(): boolean
	return autoTrade
end

function TradeService.refreshEdgeConnections()
	if not EconomyConfig.AUTO_EDGE_CONNECTION then
		return
	end
	-- Remove previous auto-detected
	local toRemove = {}
	for id, c in connections do
		if c.autoDetected then
			table.insert(toRemove, id)
		end
	end
	for _, id in toRemove do
		local c = connections[id]
		if c and c.model then
			c.model:Destroy()
		end
		connections[id] = nil
	end

	local RoadService = require(script.Parent.RoadService)
	local depth = EconomyConfig.EDGE_SCAN_DEPTH
	local maxCells = Config.MAP_CELLS
	local candidates: { { x: number, z: number, kind: string } } = {}

	local function consider(x: number, z: number)
		if not GridService.hasRoad(x, z) then
			return
		end
		local rType = RoadService.getRoadType(x, z)
		local kind = if rType == "Highway"
				or rType == "Elevated"
				or rType == "Arterial"
			then "Highway"
			else "RegionalRoad"
		table.insert(candidates, { x = x, z = z, kind = kind })
	end

	for i = 0, maxCells - 1 do
		for d = 0, depth - 1 do
			consider(d, i)
			consider(maxCells - 1 - d, i)
			consider(i, d)
			consider(i, maxCells - 1 - d)
		end
	end

	-- Keep up to 4 strongest (prefer Highway)
	table.sort(candidates, function(a, b)
		local sa = if a.kind == "Highway" then 2 else 1
		local sb = if b.kind == "Highway" then 2 else 1
		return sa > sb
	end)
	local seen: { [string]: boolean } = {}
	local placed = 0
	for _, cand in candidates do
		if placed >= 4 then
			break
		end
		local key = cand.x .. "," .. cand.z
		if seen[key] then
			continue
		end
		seen[key] = true
		local id = "auto" .. tostring(nextId)
		nextId += 1
		local cap = EconomyConfig.CONNECTION_CAPACITY_BASE
			+ (if cand.kind == "Highway" then EconomyConfig.HIGHWAY_CAPACITY_BONUS else 0)
		local c: Connection = {
			id = id,
			kind = cand.kind,
			x = cand.x,
			z = cand.z,
			capacity = cap,
			usage = 0,
			operational = true,
			autoDetected = true,
			model = nil,
		}
		c.model = createVisual(c)
		connections[id] = c
		placed += 1
	end
end

function TradeService.placeConnection(_player: Player, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	local depth = EconomyConfig.EDGE_SCAN_DEPTH
	local maxCell = Config.MAP_CELLS - 1
	local nearEdge = x < depth or x > maxCell - depth or z < depth or z > maxCell - depth
	if not GridService.hasRoad(x, z) or not nearEdge then
		return { ok = false, message = "Place on a road near the map edge" }
	end
	for _, c in connections do
		if c.x == x and c.z == z then
			return { ok = false, message = "Connection already here" }
		end
	end
	local cost = EconomyConfig.CONNECTION_COST
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, "Regional connection") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	local RoadService = require(script.Parent.RoadService)
	local rType = RoadService.getRoadType(x, z)
	local kind = if rType == "Highway" or rType == "Elevated" then "Highway" else "RegionalRoad"
	local id = "gate" .. tostring(nextId)
	nextId += 1
	local c: Connection = {
		id = id,
		kind = kind,
		x = x,
		z = z,
		capacity = EconomyConfig.CONNECTION_CAPACITY_BASE
			+ (if kind == "Highway" then EconomyConfig.HIGHWAY_CAPACITY_BONUS else 0),
		usage = 0,
		operational = true,
		autoDetected = false,
		model = nil,
	}
	c.model = createVisual(c)
	connections[id] = c
	return { ok = true, message = "Regional connection opened", cost = cost, money = EconomyService.getMoney() }
end

function TradeService.getMaintenance(): number
	local n = 0
	for _, c in connections do
		if c.operational and not c.autoDetected then
			n += EconomyConfig.CONNECTION_MAINTENANCE
		elseif c.operational and c.autoDetected then
			n += EconomyConfig.CONNECTION_MAINTENANCE * 0.35
		end
	end
	return n
end

local AUTO_IMPORT_MIN_RESERVE = 250

--- Returns exportRevenue, importCost (applied once by EconomyService — do not mutate treasury here).
function TradeService.simulationTick(treasuryReserve: number?): (number, number)
	lastImportCost = 0
	lastExportRevenue = 0
	lastImportUnits = 0
	lastExportUnits = 0
	for _, c in connections do
		c.usage = 0
	end

	local cap = totalCapacity()
	if cap <= 0 then
		TradeService.refreshEdgeConnections()
		cap = totalCapacity()
	end
	if cap <= 0 or not autoTrade then
		return 0, 0
	end

	local remaining = math.min(cap, EconomyConfig.MAX_TRADE_PER_TICK)
	local treasury = EconomyService.getMoney()

	-- Exports first (surplus)
	for _, id in EconomyConfig.RESOURCE_ORDER do
		if remaining <= 0 then
			break
		end
		local def = EconomyConfig.RESOURCES[id]
		local stock = SupplyChainService.getStock(id)
		local surplus = stock - EconomyConfig.AUTO_EXPORT_THRESHOLD
		if surplus > 1 and def then
			local units = math.min(surplus, remaining)
			local taken = SupplyChainService.takeStock(id, units)
			local price = def.basePrice * def.exportMult
			local revenue = taken * price * (1 - EconomyConfig.TRADE_FEE)
			lastExportRevenue += revenue
			lastExportUnits += taken
			remaining -= taken
		end
	end

	-- Imports for shortages (keep a cash reserve so auto-imports cannot drain emergency funds)
	local reserve = if typeof(treasuryReserve) == "number" and treasuryReserve == treasuryReserve
		then math.max(0, treasuryReserve)
		else AUTO_IMPORT_MIN_RESERVE
	local affordable = math.max(0, treasury + lastExportRevenue - reserve)
	for _, id in EconomyConfig.RESOURCE_ORDER do
		if remaining <= 0 or affordable <= 0 then
			break
		end
		local def = EconomyConfig.RESOURCES[id]
		local stock = SupplyChainService.getStock(id)
		if stock < EconomyConfig.AUTO_IMPORT_THRESHOLD and def then
			local need = EconomyConfig.AUTO_IMPORT_THRESHOLD - stock
			local units = math.min(need, remaining)
			local price = def.basePrice * def.importMult * importCostMult
			local unitCost = price * (1 + EconomyConfig.TRADE_FEE)
			local maxUnits = math.floor(affordable / math.max(unitCost, 0.01))
			units = math.min(units, maxUnits)
			if units <= 0 then
				break
			end
			local cost = units * unitCost
			SupplyChainService.addStock(id, units)
			lastImportCost += cost
			lastImportUnits += units
			affordable -= cost
			remaining -= units
		end
	end

	local connCount = 0
	for _ in connections do
		connCount += 1
	end
	local used = lastImportUnits + lastExportUnits
	local perConn = if connCount > 0 then used / connCount else 0
	for _, c in connections do
		if c.operational then
			c.usage = math.min(c.capacity, perConn)
		end
	end

	return lastExportRevenue, lastImportCost
end

function TradeService.getStats(): Types.TradeStats
	local list = {}
	for _, c in connections do
		table.insert(list, {
			id = c.id,
			kind = c.kind,
			x = c.x,
			z = c.z,
			capacity = c.capacity,
			usage = math.floor(c.usage),
			operational = c.operational,
			autoDetected = c.autoDetected,
		})
	end
	return {
		connections = list,
		capacity = totalCapacity(),
		importCost = math.floor(lastImportCost * 100) / 100,
		exportRevenue = math.floor(lastExportRevenue * 100) / 100,
		importUnits = math.floor(lastImportUnits),
		exportUnits = math.floor(lastExportUnits),
		autoTrade = autoTrade,
		note = if totalCapacity() <= 0
			then "No regional connection — build highway to map edge or place a gate"
			else string.format("Trade capacity %d · auto %s", totalCapacity(), if autoTrade then "ON" else "OFF"),
	}
end

function TradeService.getLastExportRevenue(): number
	return lastExportRevenue
end

function TradeService.getLastImportCost(): number
	return lastImportCost
end

function TradeService.exportState(): { connections: { any }, autoTrade: boolean, nextId: number }
	local list = {}
	for _, c in connections do
		if not c.autoDetected then
			table.insert(list, {
				id = c.id,
				kind = c.kind,
				x = c.x,
				z = c.z,
				capacity = c.capacity,
			})
		end
	end
	return { connections = list, autoTrade = autoTrade, nextId = nextId }
end

function TradeService.restoreState(raw: any)
	TradeService.clearAll()
	if typeof(raw) ~= "table" then
		TradeService.refreshEdgeConnections()
		return
	end
	autoTrade = raw.autoTrade ~= false
	nextId = if typeof(raw.nextId) == "number" then math.max(1, math.floor(raw.nextId)) else 1
	if typeof(raw.connections) == "table" then
		for _, e in raw.connections do
			if typeof(e) == "table" and typeof(e.x) == "number" and typeof(e.z) == "number" then
				local c: Connection = {
					id = if typeof(e.id) == "string" then e.id else ("gate" .. tostring(nextId)),
					kind = if typeof(e.kind) == "string" then e.kind else "RegionalRoad",
					x = math.floor(e.x),
					z = math.floor(e.z),
					capacity = if typeof(e.capacity) == "number"
							and e.capacity == e.capacity
							and math.abs(e.capacity) ~= math.huge
							and e.capacity > 0
						then math.clamp(math.floor(e.capacity), 50, 2000)
						else EconomyConfig.CONNECTION_CAPACITY_BASE,
					usage = 0,
					operational = true,
					autoDetected = false,
					model = nil,
				}
				c.model = createVisual(c)
				connections[c.id] = c
				nextId += 1
			end
		end
	end
	TradeService.refreshEdgeConnections()
end

function TradeService.clearAll()
	for _, c in connections do
		if c.model then
			c.model:Destroy()
		end
	end
	connections = {}
end

function TradeService.getAt(x: number, z: number): Connection?
	for _, c in connections do
		if c.x == x and c.z == z then
			return c
		end
	end
	return nil
end

return TradeService
