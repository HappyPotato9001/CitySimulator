--!strict
--[[
	Phase 3 utilities: explicit Power / Water / Sewage networks.
	- Conduits + facilities form graphs (separate from roads).
	- Buildings tap a network if adjacent to any node in a connected component.
	- Allocation is deterministic (sorted by building id).
	- Dirty flag: rebuild connectivity only when structure changes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local okLog, Log = pcall(function()
	return require(ReplicatedStorage.Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)

local ServiceUpgradeRules = require(ReplicatedStorage.Shared.ServiceUpgradeRules)
local UtilityService = {}

export type FacilityData = {
	id: string,
	kind: Types.UtilityFacilityKind,
	network: Types.UtilityNetworkKind,
	originX: number,
	originZ: number,
	size: number,
	cells: { Types.GridCoord },
	production: number,
	upgrades: { string }?,
	disabledUpgrades: { string }?,
	maintenance: number,
	requiresPower: boolean,
	untreatedPenalty: boolean,
	operational: boolean, -- after tick (power for pumps etc.)
}

local remotes: any = nil
local facilities: { [string]: FacilityData } = {}
local facilitiesByCell: { [Types.CellKey]: string } = {}
local facilityModels: { [string]: Model } = {}
local nextFacilityId = 1

-- Conduit cells: network kind → set of cell keys
local conduits: { [Types.UtilityNetworkKind]: { [Types.CellKey]: boolean } } = {
	Power = {},
	Water = {},
	Sewage = {},
}
local conduitParts: { [Types.CellKey]: BasePart } = {}

-- Dirty / cached component assignment: cellKey → componentId per network
local dirty = true
local componentOf: { [Types.UtilityNetworkKind]: { [Types.CellKey]: number } } = {
	Power = {},
	Water = {},
	Sewage = {},
}
local nextComponentId = 1
local tapRadius: { [Types.UtilityNetworkKind]: number } = { Power = 1, Water = 1, Sewage = 1 }

local lastStats: Types.UtilityCityStats = {
	power = {
		generation = 0,
		demand = 0,
		supplied = 0,
		unsupplied = 0,
		connectedBuildings = 0,
		disconnectedBuildings = 0,
		facilityCount = 0,
		conduitCount = 0,
		maintenance = 0,
		utilization = 0,
	},
	water = {
		generation = 0,
		demand = 0,
		supplied = 0,
		unsupplied = 0,
		connectedBuildings = 0,
		disconnectedBuildings = 0,
		facilityCount = 0,
		conduitCount = 0,
		maintenance = 0,
		utilization = 0,
	},
	sewage = {
		generation = 0,
		demand = 0,
		supplied = 0,
		unsupplied = 0,
		connectedBuildings = 0,
		disconnectedBuildings = 0,
		facilityCount = 0,
		conduitCount = 0,
		maintenance = 0,
		utilization = 0,
		extra = 0,
	},
	alerts = {},
}

local lastAlertKeys: { [string]: boolean } = {}

local function networkFolder(kind: Types.UtilityNetworkKind): Folder
	local root = MapService.getFolder(Config.FOLDER_UTILITIES)
	local name = if kind == "Power"
		then UtilityConfig.FOLDER_POWER
		elseif kind == "Water" then UtilityConfig.FOLDER_WATER
		else UtilityConfig.FOLDER_SEWAGE
	local folder = root:FindFirstChild(name)
	assert(folder and folder:IsA("Folder"), "Missing utility folder " .. name)
	return folder
end

local function markDirty()
	dirty = true
end

local function emptyUtilityStatus(): Types.BuildingUtilityStatus
	return {
		powerConnected = false,
		powerSupplied = false,
		waterConnected = false,
		waterSupplied = false,
		sewageConnected = false,
		sewageCollected = false,
		powerDemand = 0,
		waterDemand = 0,
		sewageOutput = 0,
		activityMultiplier = 1,
	}
end

local function isNetworkNode(kind: Types.UtilityNetworkKind, x: number, z: number): boolean
	local occ = GridService.get(x, z)
	if occ.utilityConduit == kind then
		return true
	end
	if occ.utilityFacilityId then
		local f = facilities[occ.utilityFacilityId]
		if f and f.network == kind then
			return true
		end
	end
	return false
end

local function rebuildComponents()
	componentOf = { Power = {}, Water = {}, Sewage = {} }
	nextComponentId = 1

	for _, kind in { "Power", "Water", "Sewage" } :: { Types.UtilityNetworkKind } do
		local visited: { [Types.CellKey]: boolean } = {}
		local nodes: { Types.CellKey } = {}

		-- Collect all nodes (conduits + facility cells)
		for key in conduits[kind] do
			table.insert(nodes, key)
		end
		for _, fac in facilities do
			if fac.network == kind then
				for _, cell in fac.cells do
					table.insert(nodes, GridUtil.cellKey(cell.x, cell.z))
				end
			end
		end

		for _, startKey in nodes do
			if visited[startKey] then
				continue
			end
			local cid = nextComponentId
			nextComponentId += 1
			local queue = { startKey }
			visited[startKey] = true
			componentOf[kind][startKey] = cid
			local head = 1
			while head <= #queue do
				local key = queue[head]
				head += 1
				local x, z = GridUtil.parseKey(key)
				for _, n in GridUtil.neighbors4(x, z) do
					if GridUtil.inBounds(n.x, n.z) and isNetworkNode(kind, n.x, n.z) then
						local nk = GridUtil.cellKey(n.x, n.z)
						if not visited[nk] then
							visited[nk] = true
							componentOf[kind][nk] = cid
							table.insert(queue, nk)
						end
					end
				end
			end
		end
	end
	dirty = false
end

local function ensureComponents()
	if dirty then
		rebuildComponents()
	end
end

--- Component id for a building that taps adjacent network nodes (nil if disconnected).
local function buildingComponent(kind: Types.UtilityNetworkKind, bx: number, bz: number): number?
	ensureComponents()
	local best: number? = nil
	for _, n in GridUtil.neighbors4(bx, bz) do
		if GridUtil.inBounds(n.x, n.z) then
			local cid = componentOf[kind][GridUtil.cellKey(n.x, n.z)]
			if cid then
				if best == nil or cid < best then
					best = cid
				end
			end
		end
	end
	-- Also allow tap if facility/conduit on same cell (shouldn't for zone buildings)
	local selfCid = componentOf[kind][GridUtil.cellKey(bx, bz)]
	if selfCid then
		if best == nil or selfCid < best then
			best = selfCid
		end
	end
	-- Fully funded network crews can bridge one extra lot to the nearest
	-- conduit. Always prefer the existing local tap to avoid switching grids.
	if not best and tapRadius[kind] > 1 then
		for dx = -2, 2 do
			local dz = 2 - math.abs(dx)
			for _, offset in { -dz, dz } do
				local x, z = bx + dx, bz + offset
				if GridUtil.inBounds(x, z) then
					local cid = componentOf[kind][GridUtil.cellKey(x, z)]
					if cid and (not best or cid < best) then
						best = cid
					end
				end
			end
		end
	end
	return best
end

local function facilityComponent(fac: FacilityData): number?
	ensureComponents()
	for _, cell in fac.cells do
		local cid = componentOf[fac.network][GridUtil.cellKey(cell.x, cell.z)]
		if cid then
			return cid
		end
	end
	return nil
end

local function createConduitPart(kind: Types.UtilityNetworkKind, x: number, z: number): BasePart
	local color = if kind == "Power"
		then UtilityConfig.POWER_LINE_COLOR
		elseif kind == "Water" then UtilityConfig.WATER_PIPE_COLOR
		else UtilityConfig.SEWAGE_PIPE_COLOR

	local part = Instance.new("Part")
	part.Name = string.format("%sConduit_%d_%d", kind, x, z)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.CastShadow = false
	part.Material = Enum.Material.Metal
	part.Color = color
	part.Size = Vector3.new(Config.GRID_SIZE * 0.35, UtilityConfig.CONDUIT_HEIGHT, Config.GRID_SIZE * 0.95)
	part.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + UtilityConfig.CONDUIT_Y)
	part:SetAttribute("GridX", x)
	part:SetAttribute("GridZ", z)
	part:SetAttribute("UtilityConduit", kind)
	part.Parent = networkFolder(kind)
	return part
end

local function updateOutput(fac: FacilityData, multiplier: number)
	local def = UtilityConfig.FACILITIES[fac.kind]
	local bonus = ServiceUpgradeRules.computeBonuses(fac.kind, fac.upgrades, fac.disabledUpgrades)
	fac.production = (def.production + bonus.capacityBonus) * multiplier
	fac.maintenance = (def.maintenance + bonus.maintenanceBonus) * multiplier
end

local function createFacilityModel(fac: FacilityData): Model
	local budgets = require(script.Parent.PublicServiceService).getBudgets()
	updateOutput(fac, if fac.network == "Power" then budgets.Power else budgets.Water)
	local def = UtilityConfig.FACILITIES[fac.kind]
	local model = Instance.new("Model")
	model.Name = string.format("%s_%s", fac.kind, fac.id)

	local span = fac.size * Config.GRID_SIZE * 0.9
	local height = def.height
	local cx = fac.originX + (fac.size - 1) * 0.5
	local cz = fac.originZ + (fac.size - 1) * 0.5
	local center = GridUtil.gridToWorld(cx, cz, Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET + height / 2)

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = true
	body.Material = Enum.Material.Metal
	body.Color = def.color
	body.Size = Vector3.new(span, height, span)
	body.Position = center
	body:SetAttribute("GridX", fac.originX)
	body:SetAttribute("GridZ", fac.originZ)
	body:SetAttribute("FacilityId", fac.id)
	body:SetAttribute("FacilityKind", fac.kind)
	body:SetAttribute("Network", fac.network)
	body.Parent = model

	-- Accent stack / tank / chimney
	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Anchored = true
	accent.CanCollide = false
	accent.Material = Enum.Material.SmoothPlastic
	accent.Color = def.color:Lerp(Color3.new(1, 1, 1), 0.25)
	if fac.network == "Water" then
		accent.Shape = Enum.PartType.Cylinder
		accent.Size = Vector3.new(height * 0.4, span * 0.45, span * 0.45)
		accent.CFrame = CFrame.new(center + Vector3.new(0, height * 0.35, 0)) * CFrame.Angles(0, 0, math.rad(90))
	else
		accent.Size = Vector3.new(span * 0.25, height * 0.5, span * 0.25)
		accent.Position = center + Vector3.new(span * 0.25, height * 0.35, 0)
	end
	accent.Parent = model

	-- Base plinth
	local plinth = Instance.new("Part")
	plinth.Name = "Plinth"
	plinth.Anchored = true
	plinth.CanCollide = false
	plinth.Material = Enum.Material.Concrete
	plinth.Color = Color3.fromRGB(90, 90, 95)
	plinth.Size = Vector3.new(span * 1.1, 0.4, span * 1.1)
	plinth.Position = Vector3.new(center.X, Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET + 0.2, center.Z)
	plinth.Parent = model

	-- Fence / railing hint
	local rail = Instance.new("Part")
	rail.Name = "Rail"
	rail.Anchored = true
	rail.CanCollide = false
	rail.Material = Enum.Material.Metal
	rail.Color = Color3.fromRGB(60, 60, 65)
	rail.Size = Vector3.new(span * 1.05, 0.15, 0.1)
	rail.Position = center + Vector3.new(0, -height * 0.35, span * 0.52)
	rail.Parent = model

	if fac.network == "Power" and fac.production > 0 then
		local stack = Instance.new("Part")
		stack.Name = "Stack"
		stack.Anchored = true
		stack.CanCollide = false
		stack.Material = Enum.Material.Metal
		stack.Color = Color3.fromRGB(70, 70, 75)
		stack.Size = Vector3.new(span * 0.15, height * 0.7, span * 0.15)
		stack.Position = center + Vector3.new(-span * 0.3, height * 0.45, -span * 0.2)
		stack.Parent = model
	end

	for _, id in fac.upgrades or {} do
		local module = ServiceUpgradeRules.getDef(fac.kind, id)
		if module and not ServiceUpgradeRules.hasUpgrade(fac.disabledUpgrades, id) then
			local roof = module.slot == "roof"
			local annex = Instance.new("Part")
			annex.Name = "Upgrade_" .. id
			annex.Anchored = true
			annex.CanCollide = false
			annex.CanQuery = false
			annex.Material = Enum.Material.Metal
			annex.Color = if roof then Color3.fromRGB(49, 94, 125) else def.color:Lerp(Color3.new(1, 1, 1), 0.3)
			annex.Size = if roof
				then Vector3.new(span * 0.58, 1, span * 0.24)
				else Vector3.new(span * 0.25, height * 0.32, span * 0.44)
			annex.Position = center
				+ (
					if roof
						then Vector3.new(0, height * 0.5 + 0.55, span * 0.33)
						else Vector3.new(-span * 0.34, height * 0.55, span * 0.18)
				)
			annex.Parent = model
		end
	end

	model.PrimaryPart = body
	model:SetAttribute("FacilityId", fac.id)
	model:SetAttribute("FacilityKind", fac.kind)
	model:SetAttribute("Network", fac.network)
	model.Parent = networkFolder(fac.network)
	return model
end

function UtilityService.getFacility(id: string): FacilityData?
	return facilities[id]
end

function UtilityService.refreshFacility(id: string)
	local fac = facilities[id]
	if fac then
		local old = facilityModels[id]
		facilityModels[id] = createFacilityModel(fac)
		if old then
			old:Destroy()
		end
	end
end

local function footprintCells(ox: number, oz: number, size: number): { Types.GridCoord }
	local cells = {}
	for dx = 0, size - 1 do
		for dz = 0, size - 1 do
			table.insert(cells, { x = ox + dx, z = oz + dz })
		end
	end
	return cells
end

local utilityInitialized = false

function UtilityService.init(remoteMap: any?)
	remotes = remoteMap
	if utilityInitialized then
		return
	end
	utilityInitialized = true
	table.clear(facilities)
	table.clear(facilitiesByCell)
	table.clear(facilityModels)
	conduits = { Power = {}, Water = {}, Sewage = {} }
	table.clear(conduitParts)
	nextFacilityId = 1
	markDirty()
	lastAlertKeys = {}
	debugLog("[UtilityService] Ready (Power / Water / Sewage)")
end

function UtilityService.getStats(): Types.UtilityCityStats
	return lastStats
end

function UtilityService.getFacilityAt(x: number, z: number): FacilityData?
	local id = facilitiesByCell[GridUtil.cellKey(x, z)]
	if id then
		return facilities[id]
	end
	return nil
end

function UtilityService.getConduitAt(x: number, z: number): Types.UtilityNetworkKind?
	return GridService.get(x, z).utilityConduit
end

local function conduitCost(kind: Types.UtilityNetworkKind): number
	if kind == "Power" then
		return UtilityConfig.POWER_LINE_COST
	elseif kind == "Water" then
		return UtilityConfig.WATER_PIPE_COST
	end
	return UtilityConfig.SEWAGE_PIPE_COST
end

function UtilityService.placeConduitLine(
	player: Player,
	kind: Types.UtilityNetworkKind,
	startX: number,
	startZ: number,
	endX: number,
	endZ: number
): Types.ActionResult
	startX = math.floor(startX)
	startZ = math.floor(startZ)
	endX = math.floor(endX)
	endZ = math.floor(endZ)

	if kind ~= "Power" and kind ~= "Water" and kind ~= "Sewage" then
		return { ok = false, message = "Invalid utility network" }
	end
	if not GridUtil.inBounds(startX, startZ) or not GridUtil.inBounds(endX, endZ) then
		return { ok = false, message = "Out of bounds" }
	end

	local path = GridUtil.straightPath(startX, startZ, endX, endZ)
	if #path > UtilityConfig.MAX_CONDUIT_LENGTH then
		return { ok = false, message = "Conduit too long" }
	end

	local newCells = {}
	for _, cell in path do
		local occ = GridService.get(cell.x, cell.z)
		if occ.utilityConduit == kind then
			continue
		end
		local can, reason = GridService.canPlaceUtility(cell.x, cell.z)
		if not can then
			-- Allow overwriting empty zone
			if
				occ.zoneType
				and not occ.buildingId
				and not occ.hasRoad
				and not occ.utilityFacilityId
				and not occ.utilityConduit
			then
				table.insert(newCells, cell)
			else
				return { ok = false, message = reason or "Cannot place conduit", blockedX = cell.x, blockedZ = cell.z }
			end
		else
			table.insert(newCells, cell)
		end
	end

	if #newCells == 0 then
		return { ok = false, message = "No new conduit cells" }
	end

	local cost = #newCells * conduitCost(kind)
	if not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for conduit.", "error")
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, kind .. " conduit") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local ZoningService = require(script.Parent.ZoningService)
	for _, cell in newCells do
		if GridService.hasZone(cell.x, cell.z) then
			ZoningService.removeZone(cell.x, cell.z, false)
		end
		local key = GridUtil.cellKey(cell.x, cell.z)
		conduits[kind][key] = true
		GridService.setUtilityConduit(cell.x, cell.z, kind)
		conduitParts[key] = createConduitPart(kind, cell.x, cell.z)
	end
	markDirty()

	return {
		ok = true,
		message = string.format("Placed %d %s conduit cells", #newCells, kind),
		cost = cost,
		money = EconomyService.getMoney(),
		cellsPlaced = #newCells,
	}
end

function UtilityService.placeFacility(
	player: Player,
	kind: Types.UtilityFacilityKind,
	originX: number,
	originZ: number
): Types.ActionResult
	originX = math.floor(originX)
	originZ = math.floor(originZ)
	local lock = require(script.Parent.EconomicPolicyService).checkConstruction(kind)
	if lock then
		return { ok = false, message = lock }
	end
	local def = UtilityConfig.FACILITIES[kind]
	if not def then
		return { ok = false, message = "Unknown facility type" }
	end

	local cells = footprintCells(originX, originZ, def.size)
	for _, cell in cells do
		if not GridUtil.inBounds(cell.x, cell.z) then
			return { ok = false, message = "Facility out of bounds" }
		end
		local can, reason = GridService.canPlaceUtility(cell.x, cell.z)
		local occ = GridService.get(cell.x, cell.z)
		local clearZone = occ.zoneType
			and not occ.buildingId
			and not occ.hasRoad
			and not occ.utilityFacilityId
			and not occ.utilityConduit
		if not can and not clearZone then
			return { ok = false, message = reason or "Cannot place facility", blockedX = cell.x, blockedZ = cell.z }
		end
	end

	local cost = def.cost
	if not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for " .. def.displayName, "error")
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, def.displayName) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local ZoningService = require(script.Parent.ZoningService)
	local id = string.format("u%d", nextFacilityId)
	nextFacilityId += 1

	local fac: FacilityData = {
		id = id,
		kind = kind,
		network = def.network :: Types.UtilityNetworkKind,
		originX = originX,
		originZ = originZ,
		size = def.size,
		cells = cells,
		production = def.production,
		maintenance = def.maintenance,
		requiresPower = def.requiresPower == true,
		untreatedPenalty = def.untreatedPenalty == true,
		operational = true,
	}

	for _, cell in cells do
		if GridService.hasZone(cell.x, cell.z) then
			ZoningService.removeZone(cell.x, cell.z, false)
		end
		-- Remove conduit under facility footprint
		local key = GridUtil.cellKey(cell.x, cell.z)
		local existingConduit = GridService.get(cell.x, cell.z).utilityConduit
		if existingConduit then
			conduits[existingConduit][key] = nil
			local part = conduitParts[key]
			if part then
				part:Destroy()
				conduitParts[key] = nil
			end
			GridService.setUtilityConduit(cell.x, cell.z, nil)
		end
		GridService.setUtilityFacility(cell.x, cell.z, id)
		facilitiesByCell[key] = id
	end

	facilities[id] = fac
	facilityModels[id] = createFacilityModel(fac)
	markDirty()

	return {
		ok = true,
		message = "Built " .. def.displayName,
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function UtilityService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local occ = GridService.get(x, z)
	if occ.utilityFacilityId then
		local fac = facilities[occ.utilityFacilityId]
		if not fac then
			return { ok = false, message = "Missing facility data" }
		end
		local def = UtilityConfig.FACILITIES[fac.kind]
		for _, cell in fac.cells do
			local key = GridUtil.cellKey(cell.x, cell.z)
			GridService.setUtilityFacility(cell.x, cell.z, nil)
			facilitiesByCell[key] = nil
		end
		local model = facilityModels[fac.id]
		if model then
			model:Destroy()
		end
		facilityModels[fac.id] = nil
		facilities[fac.id] = nil
		if doRefund and def then
			EconomyService.refund(math.floor(def.cost * UtilityConfig.BULLDOZE_FACILITY_REFUND), "Facility demolition")
		end
		markDirty()
		return { ok = true, message = "Facility demolished", money = EconomyService.getMoney() }
	end

	if occ.utilityConduit then
		local kind = occ.utilityConduit
		local key = GridUtil.cellKey(x, z)
		conduits[kind][key] = nil
		GridService.setUtilityConduit(x, z, nil)
		local part = conduitParts[key]
		if part then
			part:Destroy()
			conduitParts[key] = nil
		end
		if doRefund then
			EconomyService.refund(
				math.floor(conduitCost(kind) * UtilityConfig.BULLDOZE_CONDUIT_REFUND),
				"Conduit demolition"
			)
		end
		markDirty()
		return { ok = true, message = kind .. " conduit removed", money = EconomyService.getMoney() }
	end

	return nil
end

local function buildingDemands(bld: Types.BuildingData): (number, number, number)
	local occ = if bld.operational and bld.status ~= "Abandoned" then bld.occupied else 0
	local level = bld.level
	local power, water, sewage = 0, 0, 0
	if bld.zoneType == "Residential" then
		power = occ * UtilityConfig.POWER_PER_RESIDENT + level * UtilityConfig.POWER_PER_LEVEL
		water = occ * UtilityConfig.WATER_PER_RESIDENT + level * UtilityConfig.WATER_PER_LEVEL
		sewage = occ * UtilityConfig.SEWAGE_PER_RESIDENT + level * UtilityConfig.SEWAGE_PER_LEVEL
	elseif bld.zoneType == "Commercial" then
		power = occ * UtilityConfig.POWER_PER_COM_JOB + level * UtilityConfig.POWER_PER_LEVEL
		water = occ * UtilityConfig.WATER_PER_COM_JOB + level * UtilityConfig.WATER_PER_LEVEL
		sewage = occ * UtilityConfig.SEWAGE_PER_COM_JOB + level * UtilityConfig.SEWAGE_PER_LEVEL
	else
		power = occ * UtilityConfig.POWER_PER_IND_JOB + level * UtilityConfig.POWER_PER_LEVEL
		water = occ * UtilityConfig.WATER_PER_IND_JOB + level * UtilityConfig.WATER_PER_LEVEL
		sewage = occ * UtilityConfig.SEWAGE_PER_IND_JOB + level * UtilityConfig.SEWAGE_PER_LEVEL
	end
	return power, water, sewage
end

local function allocate(
	consumers: { { id: string, demand: number, component: number } },
	generationByComponent: { [number]: number }
): { [string]: boolean }
	-- Sort by id for deterministic allocation
	table.sort(consumers, function(a, b)
		return a.id < b.id
	end)
	local remaining = table.clone(generationByComponent)
	local supplied: { [string]: boolean } = {}
	for _, c in consumers do
		local rem = remaining[c.component] or 0
		if rem + 1e-6 >= c.demand and c.demand > 0 then
			remaining[c.component] = rem - c.demand
			supplied[c.id] = true
		elseif c.demand <= 0 then
			supplied[c.id] = true
		else
			supplied[c.id] = false
		end
	end
	return supplied
end

local function pushAlert(alerts: { string }, key: string, message: string)
	-- Always include active alerts in the snapshot; notify clients only on first appearance.
	table.insert(alerts, message)
	if not lastAlertKeys[key] and remotes then
		EconomyService.notify(nil, message, "warning")
	end
	lastAlertKeys[key] = true
end

--- Main simulation step: update building utility status + return maintenance totals.
function UtilityService.simulationTick(buildings: { [string]: Types.BuildingData }): (number, number, number)
	ensureComponents()

	local budgets = require(script.Parent.PublicServiceService).getBudgets()
	local funding = { Power = budgets.Power, Water = budgets.Water, Sewage = budgets.Water }
	for kind, multiplier in funding do
		tapRadius[kind] = if multiplier >= 1.25 then 2 else 1
	end
	for _, fac in facilities do
		updateOutput(fac, funding[fac.network])
	end

	-- 1) Facility power status (pumps/plants that need power)
	local powerGenByComponent: { [number]: number } = {}
	for _, fac in facilities do
		if fac.network == "Power" and fac.production > 0 then
			local cid = facilityComponent(fac)
			if cid then
				powerGenByComponent[cid] = (powerGenByComponent[cid] or 0) + fac.production
				fac.operational = true
			else
				fac.operational = false
			end
		end
	end

	-- Pumping and treatment take their power before residential allocation.
	local facPowerConsumers = {}
	for _, fac in facilities do
		if fac.requiresPower then
			local cid = nil
			for _, cell in fac.cells do
				cid = buildingComponent("Power", cell.x, cell.z)
				if cid then
					break
				end
			end
			if cid then
				table.insert(facPowerConsumers, {
					id = fac.id,
					demand = 15, -- small parasitic load
					component = cid,
				})
			else
				fac.operational = false
			end
		end
	end
	local facPowerSupplied = allocate(facPowerConsumers, powerGenByComponent)
	for _, fac in facilities do
		if fac.requiresPower then
			fac.operational = facPowerSupplied[fac.id] == true
		end
	end
	-- Recompute remaining power gen after facility parasitic load
	for _, c in facPowerConsumers do
		if facPowerSupplied[c.id] then
			powerGenByComponent[c.component] = math.max(0, (powerGenByComponent[c.component] or 0) - c.demand)
		end
	end

	-- Water generation from operational facilities
	local waterGenByComponent: { [number]: number } = {}
	for _, fac in facilities do
		if fac.network == "Water" and fac.production > 0 then
			local ok = not fac.requiresPower or fac.operational
			local cid = facilityComponent(fac)
			if ok and cid then
				waterGenByComponent[cid] = (waterGenByComponent[cid] or 0) + fac.production
				fac.operational = true
			else
				fac.operational = false
			end
		end
	end

	-- Sewage treatment capacity
	local sewageCapByComponent: { [number]: number } = {}
	local untreatedComponents: { [number]: boolean } = {}
	for _, fac in facilities do
		if fac.network == "Sewage" and fac.production > 0 then
			local ok = not fac.requiresPower or fac.operational
			local cid = facilityComponent(fac)
			if ok and cid then
				sewageCapByComponent[cid] = (sewageCapByComponent[cid] or 0) + fac.production
				fac.operational = true
				if fac.untreatedPenalty then
					untreatedComponents[cid] = true
				end
			else
				fac.operational = false
			end
		end
	end

	local function countConduitsEarly(kind: Types.UtilityNetworkKind): number
		local n = 0
		for _ in conduits[kind] do
			n += 1
		end
		return n
	end
	local powerFacEarly, waterFacEarly, sewageFacEarly = 0, 0, 0
	for _, fac in facilities do
		if fac.network == "Power" then
			powerFacEarly += 1
		elseif fac.network == "Water" then
			waterFacEarly += 1
		else
			sewageFacEarly += 1
		end
	end
	-- Until the player builds that network, do not penalize buildings (Phase 1/2 playable).
	local powerRequired = powerFacEarly + countConduitsEarly("Power") > 0
	local waterRequired = waterFacEarly + countConduitsEarly("Water") > 0
	local sewageRequired = sewageFacEarly + countConduitsEarly("Sewage") > 0

	-- Building demands and connectivity
	local powerConsumers = {}
	local waterConsumers = {}
	local sewageConsumers = {}

	local powerConn, powerDisc = 0, 0
	local waterConn, waterDisc = 0, 0
	local sewageConn, sewageDisc = 0, 0
	local totalPowerDemand, totalWaterDemand, totalSewage = 0, 0, 0

	for _, bld in buildings do
		local util = bld.utilities or emptyUtilityStatus()
		local pDem, wDem, sOut = buildingDemands(bld)
		util.powerDemand = pDem
		util.waterDemand = wDem
		util.sewageOutput = sOut
		totalPowerDemand += pDem
		totalWaterDemand += wDem
		totalSewage += sOut

		local pComp = buildingComponent("Power", bld.x, bld.z)
		local wComp = buildingComponent("Water", bld.x, bld.z)
		local sComp = buildingComponent("Sewage", bld.x, bld.z)

		if powerRequired then
			util.powerConnected = pComp ~= nil
		else
			util.powerConnected = true
			pComp = nil
		end
		if waterRequired then
			util.waterConnected = wComp ~= nil
		else
			util.waterConnected = true
			wComp = nil
		end
		if sewageRequired then
			util.sewageConnected = sComp ~= nil
		else
			util.sewageConnected = true
			sComp = nil
		end

		if util.powerConnected then
			powerConn += 1
			if powerRequired and pDem > 0 and pComp then
				table.insert(powerConsumers, { id = bld.id, demand = pDem, component = pComp })
			end
		else
			powerDisc += 1
		end
		if util.waterConnected then
			waterConn += 1
			if waterRequired and wDem > 0 and wComp then
				table.insert(waterConsumers, { id = bld.id, demand = wDem, component = wComp })
			end
		else
			waterDisc += 1
		end
		if util.sewageConnected then
			sewageConn += 1
			if sewageRequired and sOut > 0 and sComp then
				table.insert(sewageConsumers, { id = bld.id, demand = sOut, component = sComp })
			end
		else
			sewageDisc += 1
		end

		bld.utilities = util
	end

	local powerSuppliedMap = allocate(powerConsumers, powerGenByComponent)
	local waterSuppliedMap = allocate(waterConsumers, waterGenByComponent)
	local sewageSuppliedMap = allocate(sewageConsumers, sewageCapByComponent)

	local powerSuppliedAmt, waterSuppliedAmt, sewageTreated = 0, 0, 0
	local untreatedSewage = 0

	for _, bld in buildings do
		local util = bld.utilities :: Types.BuildingUtilityStatus
		if not powerRequired then
			util.powerSupplied = true
		else
			util.powerSupplied = util.powerConnected and (util.powerDemand <= 0 or powerSuppliedMap[bld.id] == true)
		end
		if not waterRequired then
			util.waterSupplied = true
		else
			util.waterSupplied = util.waterConnected and (util.waterDemand <= 0 or waterSuppliedMap[bld.id] == true)
		end
		if not sewageRequired then
			util.sewageCollected = true
		else
			util.sewageCollected = util.sewageConnected
				and (util.sewageOutput <= 0 or sewageSuppliedMap[bld.id] == true)
		end

		if util.powerSupplied then
			powerSuppliedAmt += util.powerDemand
		end
		if util.waterSupplied then
			waterSuppliedAmt += util.waterDemand
		end
		if util.sewageCollected then
			sewageTreated += util.sewageOutput
			local sComp = buildingComponent("Sewage", bld.x, bld.z)
			if sComp and untreatedComponents[sComp] then
				untreatedSewage += util.sewageOutput
			end
		else
			if util.sewageConnected then
				untreatedSewage += util.sewageOutput
			end
		end

		-- Activity multiplier
		local mult = 1
		if not util.powerConnected or not util.powerSupplied then
			mult = math.min(mult, UtilityConfig.NO_POWER_ACTIVITY)
		end
		if not util.waterConnected or not util.waterSupplied then
			mult = math.min(mult, UtilityConfig.NO_WATER_ACTIVITY)
		end
		if not util.sewageConnected or not util.sewageCollected then
			mult = math.min(mult, UtilityConfig.NO_SEWAGE_ACTIVITY)
		end
		util.activityMultiplier = math.clamp(mult, 0, 1)
		bld.utilities = util

		-- Surface status for indicators (don't override Abandoned/NoRoad)
		if bld.status ~= "Abandoned" and bld.status ~= "NoRoad" and bld.status ~= "NoDemand" then
			if not util.powerConnected or not util.powerSupplied then
				bld.status = "NoPower"
			elseif not util.waterConnected or not util.waterSupplied then
				bld.status = "NoWater"
			elseif not util.sewageConnected or not util.sewageCollected then
				bld.status = "NoSewage"
			elseif bld.status == "NoPower" or bld.status == "NoWater" or bld.status == "NoSewage" then
				bld.status = if bld.occupied > 0 then "Ok" else "Vacant"
			end
		end
	end

	-- A conduit is live only when its own connected network has production.
	local production = { Power = powerGenByComponent, Water = waterGenByComponent, Sewage = sewageCapByComponent }
	local counts = { Power = 0, Water = 0, Sewage = 0 }
	for kind, network in conduits do
		for key in network do
			counts[kind] += 1
			local cid = componentOf[kind][key]
			local active = cid ~= nil and (production[kind][cid] or 0) > 0
			local part = conduitParts[key]
			if part and part:GetAttribute("FlowActive") ~= active then
				part:SetAttribute("FlowActive", active)
			end
		end
	end
	local powerMaint = counts.Power * UtilityConfig.CONDUIT_MAINTENANCE * funding.Power
	local waterMaint = counts.Water * UtilityConfig.CONDUIT_MAINTENANCE * funding.Water
	local sewageMaint = counts.Sewage * UtilityConfig.CONDUIT_MAINTENANCE * funding.Sewage
	local powerFac, waterFac, sewageFac = 0, 0, 0
	for _, fac in facilities do
		if fac.network == "Power" then
			powerMaint += fac.maintenance
			powerFac += 1
		elseif fac.network == "Water" then
			waterMaint += fac.maintenance
			waterFac += 1
		else
			sewageMaint += fac.maintenance
			sewageFac += 1
		end
	end

	local installedPower = 0
	for _, fac in facilities do
		if fac.network == "Power" and fac.production > 0 and facilityComponent(fac) then
			installedPower += fac.production
		end
	end

	local installedWater = 0
	for _, g in waterGenByComponent do
		installedWater += g
	end
	local installedSewage = 0
	for _, g in sewageCapByComponent do
		installedSewage += g
	end

	local alerts = {}
	local newKeys: { [string]: boolean } = {}
	local function alert(key: string, msg: string)
		newKeys[key] = true
		pushAlert(alerts, key, msg)
	end

	if powerRequired and totalPowerDemand > installedPower + 1e-3 and powerConn > 0 then
		alert("power_short", "Power shortage — generation below demand")
	end
	if powerDisc > 0 and powerFac + counts.Power > 0 then
		alert("power_disc", "Some buildings lack electricity connection")
	end
	if waterDisc > 0 and waterFac + counts.Water > 0 then
		alert("water_disc", "Some buildings lack water connection")
	end
	if sewageDisc > 0 and sewageFac + counts.Sewage > 0 then
		alert("sewage_disc", "Some buildings lack sewage connection")
	end
	if waterRequired and totalWaterDemand > installedWater + 1e-3 and waterConn > 0 then
		alert("water_short", "Water shortage — supply below demand")
	end
	if sewageRequired and totalSewage > installedSewage + 1e-3 and sewageConn > 0 then
		alert("sewage_over", "Sewage treatment overload")
	end
	if untreatedSewage > 1 then
		alert("sewage_untreated", "Untreated wastewater being discharged")
	end

	-- Clear stale alert keys
	for k in lastAlertKeys do
		if not newKeys[k] then
			lastAlertKeys[k] = nil
		end
	end
	lastAlertKeys = newKeys

	local function utilPct(sup: number, dem: number): number
		if dem <= 0 then
			return 100
		end
		return math.clamp(math.floor(100 * sup / dem + 0.5), 0, 100)
	end

	lastStats = {
		power = {
			generation = installedPower,
			demand = totalPowerDemand,
			supplied = powerSuppliedAmt,
			unsupplied = math.max(0, totalPowerDemand - powerSuppliedAmt),
			connectedBuildings = powerConn,
			disconnectedBuildings = powerDisc,
			facilityCount = powerFac,
			conduitCount = counts.Power,
			maintenance = powerMaint,
			utilization = utilPct(totalPowerDemand, installedPower),
		},
		water = {
			generation = installedWater,
			demand = totalWaterDemand,
			supplied = waterSuppliedAmt,
			unsupplied = math.max(0, totalWaterDemand - waterSuppliedAmt),
			connectedBuildings = waterConn,
			disconnectedBuildings = waterDisc,
			facilityCount = waterFac,
			conduitCount = counts.Water,
			maintenance = waterMaint,
			utilization = utilPct(totalWaterDemand, installedWater),
		},
		sewage = {
			generation = installedSewage, -- capacity
			demand = totalSewage,
			supplied = sewageTreated,
			unsupplied = math.max(0, totalSewage - sewageTreated),
			connectedBuildings = sewageConn,
			disconnectedBuildings = sewageDisc,
			facilityCount = sewageFac,
			conduitCount = counts.Sewage,
			maintenance = sewageMaint,
			utilization = utilPct(totalSewage, installedSewage),
			extra = untreatedSewage,
		},
		alerts = alerts,
	}

	return powerMaint, waterMaint, sewageMaint
end

function UtilityService.getHappinessPenalties(): (number, { string })
	local penalty = 0
	local reasons = {}
	local s = lastStats
	if s.power.demand > 0 and s.power.unsupplied > s.power.demand * 0.15 then
		penalty += UtilityConfig.HAPPINESS_POWER_PENALTY
		table.insert(reasons, "Power shortages")
	end
	if s.water.demand > 0 and s.water.unsupplied > s.water.demand * 0.15 then
		penalty += UtilityConfig.HAPPINESS_WATER_PENALTY
		table.insert(reasons, "Water shortages")
	end
	if s.sewage.demand > 0 and s.sewage.unsupplied > s.sewage.demand * 0.1 then
		penalty += UtilityConfig.HAPPINESS_SEWAGE_PENALTY
		table.insert(reasons, "Sewage system overloaded")
	end
	if (s.sewage.extra or 0) > 5 then
		penalty += UtilityConfig.HAPPINESS_UNTREATED_PENALTY
		table.insert(reasons, "Untreated wastewater")
	end
	return penalty, reasons
end

--- Overlay cell keys for client (connected conduits/facilities).
function UtilityService.getOverlayCells(
	kind: Types.UtilityNetworkKind
): { { x: number, z: number, connected: boolean } }
	ensureComponents()
	local result = {}
	for key in conduits[kind] do
		local x, z = GridUtil.parseKey(key)
		table.insert(result, { x = x, z = z, connected = componentOf[kind][key] ~= nil })
	end
	for _, fac in facilities do
		if fac.network == kind then
			for _, cell in fac.cells do
				local key = GridUtil.cellKey(cell.x, cell.z)
				table.insert(result, {
					x = cell.x,
					z = cell.z,
					connected = componentOf[kind][key] ~= nil,
				})
			end
		end
	end
	return result
end

function UtilityService.getNextFacilityId(): number
	return nextFacilityId
end

function UtilityService.setNextFacilityId(value: number)
	if typeof(value) == "number" and value >= 1 then
		nextFacilityId = math.floor(value)
	end
end

function UtilityService.exportState(): {
	conduits: {
		Power: { { x: number, z: number } },
		Water: { { x: number, z: number } },
		Sewage: { { x: number, z: number } },
	},
	facilities: {
		{
			id: string,
			kind: Types.UtilityFacilityKind,
			originX: number,
			originZ: number,
			upgrades: { string }?,
			disabledUpgrades: { string }?,
		}
	},
}
	local function listKind(kind: Types.UtilityNetworkKind): { { x: number, z: number } }
		local out = {}
		for key in conduits[kind] do
			local x, z = GridUtil.parseKey(key)
			table.insert(out, { x = x, z = z })
		end
		return out
	end
	local facs = {}
	for _, f in facilities do
		table.insert(facs, {
			id = f.id,
			kind = f.kind,
			originX = f.originX,
			originZ = f.originZ,
			upgrades = if f.upgrades then table.clone(f.upgrades) else nil,
			disabledUpgrades = if f.disabledUpgrades then table.clone(f.disabledUpgrades) else nil,
		})
	end
	return {
		conduits = {
			Power = listKind("Power"),
			Water = listKind("Water"),
			Sewage = listKind("Sewage"),
		},
		facilities = facs,
	}
end

function UtilityService.restoreConduit(kind: Types.UtilityNetworkKind, x: number, z: number): boolean
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return false
	end
	local key = GridUtil.cellKey(x, z)
	if conduits[kind][key] then
		return false
	end
	local occ = GridService.get(x, z)
	if occ.hasRoad or occ.buildingId or occ.utilityFacilityId then
		return false
	end
	if occ.utilityConduit then
		return false
	end
	conduits[kind][key] = true
	GridService.setUtilityConduit(x, z, kind)
	conduitParts[key] = createConduitPart(kind, x, z)
	markDirty()
	return true
end

function UtilityService.restoreFacility(raw: {
	id: string,
	kind: Types.UtilityFacilityKind,
	originX: number,
	originZ: number,
	upgrades: { string }?,
	disabledUpgrades: { string }?,
}): boolean
	local def = UtilityConfig.FACILITIES[raw.kind]
	if not def then
		return false
	end
	local originX, originZ = math.floor(raw.originX), math.floor(raw.originZ)
	local cells = footprintCells(originX, originZ, def.size)
	for _, cell in cells do
		if not GridUtil.inBounds(cell.x, cell.z) then
			return false
		end
		local occ = GridService.get(cell.x, cell.z)
		if occ.hasRoad or occ.buildingId or occ.utilityFacilityId then
			return false
		end
	end

	local id = raw.id
	if typeof(id) ~= "string" or id == "" or facilities[id] then
		id = string.format("u%d", nextFacilityId)
		nextFacilityId += 1
	else
		local num = tonumber(string.match(id, "^u(%d+)$"))
		if num and num >= nextFacilityId then
			nextFacilityId = num + 1
		end
	end

	local ZoningService = require(script.Parent.ZoningService)
	local upgrades, disabled = ServiceUpgradeRules.normalize(raw.kind, raw.upgrades, raw.disabledUpgrades)
	local fac: FacilityData = {
		id = id,
		kind = raw.kind,
		upgrades = upgrades,
		disabledUpgrades = disabled,
		network = def.network :: Types.UtilityNetworkKind,
		originX = originX,
		originZ = originZ,
		size = def.size,
		cells = cells,
		production = def.production,
		maintenance = def.maintenance,
		requiresPower = def.requiresPower == true,
		untreatedPenalty = def.untreatedPenalty == true,
		operational = true,
	}

	for _, cell in cells do
		if GridService.hasZone(cell.x, cell.z) then
			ZoningService.removeZone(cell.x, cell.z, false)
		end
		local key = GridUtil.cellKey(cell.x, cell.z)
		local existingConduit = GridService.get(cell.x, cell.z).utilityConduit
		if existingConduit then
			conduits[existingConduit][key] = nil
			local part = conduitParts[key]
			if part then
				part:Destroy()
				conduitParts[key] = nil
			end
			GridService.setUtilityConduit(cell.x, cell.z, nil)
		end
		GridService.setUtilityFacility(cell.x, cell.z, id)
		facilitiesByCell[key] = id
	end

	facilities[id] = fac
	facilityModels[id] = createFacilityModel(fac)
	markDirty()
	return true
end

function UtilityService.clearAll()
	local facIds = {}
	for id in facilities do
		table.insert(facIds, id)
	end
	for _, id in facIds do
		local fac = facilities[id]
		if fac then
			UtilityService.removeAt(fac.originX, fac.originZ, false)
		end
	end
	for _, set in conduits do
		local keys = {}
		for key in set do
			table.insert(keys, key)
		end
		for _, key in keys do
			local x, z = GridUtil.parseKey(key)
			UtilityService.removeAt(x, z, false)
		end
	end
	nextFacilityId = 1
	markDirty()
end

return UtilityService
