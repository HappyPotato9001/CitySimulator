--!strict
--[[
	Building registry, visuals, occupancy, upgrades, and abandonment.
	Phase 2: gradual population/jobs, demand-gated growth, levels 1–5.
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

local CityLotRules = require(ReplicatedStorage.Shared.CityLotRules)
local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local LargeBuildingRules = require(ReplicatedStorage.Shared.LargeBuildingRules)

local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)
local BuildingVisualFactory = require(script.Parent.BuildingVisualFactory)

local BuildingService = {}
local FirstCityRules = require(ReplicatedStorage.Shared.FirstCityRules)

local buildings: { [string]: Types.BuildingData } = {}
local buildingsByCell: { [Types.CellKey]: string } = {}
local buildingModels: { [string]: Model } = {}
local nextId = 1

-- Cached demand/happiness for status checks during a tick
local cachedDemand: Types.DemandValues = {
	residential = Config.DEMAND_BASE,
	commercial = Config.DEMAND_BASE,
	industrial = Config.DEMAND_BASE,
}
local cachedHappiness = Config.HAPPINESS_BASE
-- Transient utility-outage stress (not saved) — hysteresis for occupancy drain
local utilityStressTicks: { [string]: number } = {}

local function buildingsFolder(): Folder
	return MapService.getFolder(Config.FOLDER_BUILDINGS)
end

local function demandFor(zoneType: Types.ZoneType): number
	if zoneType == "Residential" then
		return cachedDemand.residential
	elseif zoneType == "Commercial" then
		return cachedDemand.commercial
	end
	return cachedDemand.industrial
end

local function hasBuildingRoadAccess(data: Types.BuildingData): boolean
	if data.largeBuilding then
		return LargeBuildingRules.hasValidFrontage(
			data.x,
			data.z,
			data.largeBuilding.rotation,
			GridService.hasEligibleZoningRoad
		)
	end
	return GridService.hasRoadAccess(data.x, data.z)
end

local function statusLabel(status: Types.BuildingStatus): string
	if status == "NoRoad" then
		return "R"
	elseif status == "NoPower" then
		return "P"
	elseif status == "NoWater" then
		return "W"
	elseif status == "NoSewage" then
		return "S"
	elseif status == "NoDemand" then
		return "D"
	elseif status == "Abandoned" then
		return "A"
	elseif status == "Vacant" then
		return "V"
	end
	return "!"
end

local lotIndicators: { [Types.CellKey]: BillboardGui } = {}

local function updateLotIndicator(x: number, z: number, status: Types.BuildingStatus?)
	local key = GridUtil.cellKey(x, z)
	local existing = lotIndicators[key]
	if existing then
		existing:Destroy()
		lotIndicators[key] = nil
	end

	local zonesFolder = MapService.getFolder(Config.FOLDER_ZONES)
	local zonePart: Instance? = nil
	for _, child in zonesFolder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("GridX") == x and child:GetAttribute("GridZ") == z then
			zonePart = child
			break
		end
	end
	if zonePart and zonePart:IsA("BasePart") then
		local oldHatch = zonePart:FindFirstChild("GrowthHatch")
		if oldHatch then
			oldHatch:Destroy()
		end
		if not status then
			zonePart.Transparency = Config.ZONE_TRANSPARENCY
			zonePart:SetAttribute("GrowthReady", false)
			return
		elseif status == "Ok" then
			-- Grow-ready empty lot: brighter pad + thin hatch (CS2 "waiting to develop")
			zonePart.Transparency = math.max(0.28, Config.ZONE_TRANSPARENCY - 0.22)
			zonePart:SetAttribute("GrowthReady", true)
			local hatch = Instance.new("Part")
			hatch.Name = "GrowthHatch"
			hatch.Anchored = true
			hatch.CanCollide = false
			hatch.CanQuery = false
			hatch.CastShadow = false
			hatch.Material = Enum.Material.SmoothPlastic
			hatch.Color = zonePart.Color:Lerp(Color3.new(1, 1, 1), 0.35)
			hatch.Transparency = 0.4
			hatch.Size = Vector3.new(Config.GRID_SIZE * 0.22, 0.08, Config.GRID_SIZE * 0.72)
			hatch.CFrame = zonePart.CFrame * CFrame.new(0, 0.08, 0) * CFrame.Angles(0, math.rad(28), 0)
			hatch.Parent = zonePart
			return
		elseif status == "NoDemand" then
			-- Dim pad only — no [D] billboard (matches suppressed building NoDemand chrome)
			zonePart.Transparency = math.min(0.78, Config.ZONE_TRANSPARENCY + 0.18)
			zonePart:SetAttribute("GrowthReady", false)
			return
		else
			zonePart.Transparency = Config.ZONE_TRANSPARENCY
			zonePart:SetAttribute("GrowthReady", false)
		end
	elseif not status or status == "Ok" then
		return
	end

	if not zonePart or not zonePart:IsA("BasePart") or status == "Ok" or status == "NoDemand" then
		return
	end

	local bb = Instance.new("BillboardGui")
	bb.Name = "LotStatus"
	bb.MaxDistance = 95
	bb.Size = UDim2.fromOffset(22, 22)
	bb.StudsOffset = Vector3.new(0, 2.5, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = zonePart
	bb.Parent = zonePart

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Config.STATUS_COLORS[status] or Color3.new(1, 0, 0)
	label.BackgroundTransparency = 0.08
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.BorderSizePixel = 0
	label.Text = statusLabel(status)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.28, 0)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(16, 20, 26)
	stroke.Thickness = 1.5
	stroke.Parent = label
	label.Parent = bb
	lotIndicators[key] = bb
end

local function computeStatus(
	x: number,
	z: number,
	zoneType: Types.ZoneType?,
	current: Types.BuildingData?
): Types.BuildingStatus
	if current and current.largeBuilding then
		if not hasBuildingRoadAccess(current) then
			return "NoRoad"
		end
	elseif not GridService.hasRoadAccess(x, z) then
		return "NoRoad"
	end
	if current and current.status == "Abandoned" then
		-- Stay abandoned until recovery logic clears it
		return "Abandoned"
	end
	if zoneType then
		local d = demandFor(zoneType)
		if d < Config.GROW_MIN_DEMAND and (not current or current.occupied <= 0) then
			return "NoDemand"
		end
	end
	return "Ok"
end

local function rebuildVisual(data: Types.BuildingData)
	local existing = buildingModels[data.id]
	if existing then
		existing:Destroy()
		buildingModels[data.id] = nil
	end
	local model = BuildingVisualFactory.build(data)
	model.Parent = buildingsFolder()
	buildingModels[data.id] = model
end

local function syncModelAttributes(data: Types.BuildingData)
	local model = buildingModels[data.id]
	if not model then
		return
	end
	-- Lightweight status/tint update — full rebuild only on level/style changes
	BuildingVisualFactory.updateStatus(model, data)
end

function BuildingService.init()
	table.clear(buildings)
	table.clear(buildingsByCell)
	table.clear(buildingModels)
	table.clear(lotIndicators)
	nextId = 1
	cachedDemand = {
		residential = Config.DEMAND_BASE,
		commercial = Config.DEMAND_BASE,
		industrial = Config.DEMAND_BASE,
	}
	cachedHappiness = Config.HAPPINESS_BASE
	debugLog("[BuildingService] Ready")
end

function BuildingService.getNextId(): number
	return nextId
end

function BuildingService.setNextId(value: number)
	if typeof(value) == "number" and value == value and value >= 1 then
		nextId = math.floor(value)
	end
end

function BuildingService.setContext(demand: Types.DemandValues, happiness: number)
	cachedDemand = demand
	cachedHappiness = happiness
end

function BuildingService.getBuildingById(id: string): Types.BuildingData?
	return buildings[id]
end

function BuildingService.getBuildingModel(id: string): Model?
	return buildingModels[id]
end

local beforeDemolish: ((string) -> ())? = nil

function BuildingService.setBeforeDemolish(callback: (string) -> ())
	beforeDemolish = callback
end

function BuildingService.getBuildingAt(x: number, z: number): Types.BuildingData?
	local id = buildingsByCell[GridUtil.cellKey(x, z)]
	if not id then
		return nil
	end
	return buildings[id]
end

function BuildingService.hasRoadAccess(data: Types.BuildingData): boolean
	return hasBuildingRoadAccess(data)
end

function BuildingService.getBuildings(): { [string]: Types.BuildingData }
	return buildings
end

function BuildingService.getBuildingCount(): number
	local n = 0
	for _ in buildings do
		n += 1
	end
	return n
end

--- Aggregate city stats from the building registry (no Workspace scan).
function BuildingService.computeAggregates(): Types.CityAggregates
	local issues: { [string]: CityLotRules.ServiceIssue } = {}
	local agg: Types.CityAggregates = {
		serviceIssues = issues,
		population = 0,
		residentialCapacity = 0,
		residentialOccupied = 0,
		residentialVacant = 0,
		commercialJobCapacity = 0,
		commercialJobsFilled = 0,
		industrialJobCapacity = 0,
		industrialJobsFilled = 0,
		totalJobCapacity = 0,
		totalJobsFilled = 0,
		availableWorkers = 0,
		unemployment = 0,
		vacantJobs = 0,
		buildingCount = 0,
		residentialBuildings = 0,
		commercialBuildings = 0,
		industrialBuildings = 0,
		abandonedCount = 0,
		operationalCount = 0,
		avgLandValue = 0,
		roadAccessShare = 0,
		levelCounts = { [1] = 0, [2] = 0, [3] = 0, [4] = 0, [5] = 0 },
	}

	local landSum = 0
	local roadOk = 0

	for _, data in buildings do
		agg.buildingCount += 1
		landSum += data.landValue
		if data.level >= 1 and data.level <= 5 then
			agg.levelCounts[data.level] = (agg.levelCounts[data.level] or 0) + 1
		end
		if data.status == "Abandoned" then
			agg.abandonedCount += 1
		end
		if hasBuildingRoadAccess(data) then
			roadOk += 1
		else
			CityLotRules.recordIssue(issues, "Road", data.x, data.z, data.occupied, false)
		end
		local utility = data.utilities
		if utility then
			if utility.powerDemand > 0 and not utility.powerSupplied then
				CityLotRules.recordIssue(issues, "Power", data.x, data.z, data.occupied, utility.powerConnected)
			end
			if utility.waterDemand > 0 and not utility.waterSupplied then
				CityLotRules.recordIssue(issues, "Water", data.x, data.z, data.occupied, utility.waterConnected)
			end
			if utility.sewageOutput > 0 and not utility.sewageCollected then
				CityLotRules.recordIssue(issues, "Sewage", data.x, data.z, data.occupied, utility.sewageConnected)
			end
		end

		if data.zoneType == "Residential" then
			agg.residentialBuildings += 1
			agg.residentialCapacity += data.capacity
			if data.operational and data.status ~= "Abandoned" then
				agg.residentialOccupied += data.occupied
				agg.operationalCount += 1
			end
		elseif data.zoneType == "Commercial" then
			agg.commercialBuildings += 1
			agg.commercialJobCapacity += data.capacity
			if data.operational and data.status ~= "Abandoned" then
				local mult = if data.utilities then data.utilities.activityMultiplier else 1
				agg.commercialJobsFilled += math.floor(data.occupied * mult + 0.5)
				agg.operationalCount += 1
			end
		else
			agg.industrialBuildings += 1
			agg.industrialJobCapacity += data.capacity
			if data.operational and data.status ~= "Abandoned" then
				local mult = if data.utilities then data.utilities.activityMultiplier else 1
				agg.industrialJobsFilled += math.floor(data.occupied * mult + 0.5)
				agg.operationalCount += 1
			end
		end
	end

	agg.residentialVacant = math.max(0, agg.residentialCapacity - agg.residentialOccupied)
	agg.population = agg.residentialOccupied
	agg.totalJobCapacity = agg.commercialJobCapacity + agg.industrialJobCapacity
	agg.totalJobsFilled = agg.commercialJobsFilled + agg.industrialJobsFilled
	agg.availableWorkers = math.floor(agg.population * Config.WORKFORCE_RATIO)
	agg.unemployment = math.max(0, agg.availableWorkers - agg.totalJobsFilled)
	agg.vacantJobs = math.max(0, agg.totalJobCapacity - agg.totalJobsFilled)
	agg.avgLandValue = if agg.buildingCount > 0 then landSum / agg.buildingCount else Config.LAND_VALUE_BASE
	agg.roadAccessShare = if agg.buildingCount > 0 then roadOk / agg.buildingCount else 1

	return agg
end

--- Allocate workers into commercial/industrial buildings without exceeding capacity.
function BuildingService.allocateEmployment(availableWorkers: number)
	local comBuildings = {}
	local indBuildings = {}
	for _, data in buildings do
		if data.operational and data.status ~= "Abandoned" and data.status ~= "NoRoad" then
			if data.zoneType == "Commercial" then
				table.insert(comBuildings, data)
			elseif data.zoneType == "Industrial" then
				table.insert(indBuildings, data)
			end
		elseif data.zoneType ~= "Residential" then
			data.occupied = 0
		end
	end

	local comCap = 0
	local indCap = 0
	for _, b in comBuildings do
		comCap += b.capacity
	end
	for _, b in indBuildings do
		indCap += b.capacity
	end

	local totalCap = comCap + indCap
	local workersLeft = math.max(0, math.floor(availableWorkers))

	local comTarget = 0
	local indTarget = 0
	if totalCap > 0 and workersLeft > 0 then
		local comWeight = Config.JOB_FILL_COMMERCIAL_WEIGHT * comCap
		local indWeight = Config.JOB_FILL_INDUSTRIAL_WEIGHT * indCap
		local wsum = comWeight + indWeight
		comTarget = math.min(comCap, math.floor(workersLeft * (comWeight / wsum) + 0.5))
		indTarget = math.min(indCap, workersLeft - comTarget)
		-- If remainder, give to whichever still has room
		local used = comTarget + indTarget
		local rem = workersLeft - used
		if rem > 0 then
			local comRoom = comCap - comTarget
			local add = math.min(rem, comRoom)
			comTarget += add
			rem -= add
			indTarget = math.min(indCap, indTarget + rem)
		end
	end

	local smooth = SimulationConfig.JOB_ASSIGN_SMOOTHING
	local function fill(list: { Types.BuildingData }, target: number)
		if #list == 0 then
			return
		end
		if target <= 0 then
			for _, b in list do
				-- Smooth drain toward 0 (avoid flicker)
				local step = math.max(1, math.ceil(b.capacity * Config.OCCUPANCY_DRAIN_RATE))
				b.occupied = math.max(0, b.occupied - step)
			end
			return
		end
		local capSum = 0
		for _, b in list do
			capSum += b.capacity
		end
		local assignedIdeal = 0
		for i, b in list do
			local share = if capSum > 0 then b.capacity / capSum else 0
			local ideal = math.floor(target * share)
			if i == #list then
				ideal = target - assignedIdeal
			end
			ideal = math.clamp(ideal, 0, b.capacity)
			assignedIdeal += ideal
			local gap = ideal - b.occupied
			local move = math.floor(gap * smooth + (if gap > 0 then 0.5 else -0.5))
			if move == 0 and gap ~= 0 then
				move = if gap > 0 then 1 else -1
			end
			b.occupied = math.clamp(b.occupied + move, 0, b.capacity)
		end
	end

	fill(comBuildings, comTarget)
	fill(indBuildings, indTarget)
	for _, list in { comBuildings, indBuildings } do
		for _, b in list do
			if b.occupied == 0 and b.status == "Ok" then
				b.status = "Vacant"
				syncModelAttributes(b)
			elseif b.occupied > 0 and b.status == "Vacant" then
				b.status = "Ok"
				syncModelAttributes(b)
			end
		end
	end
end

local function recountToEconomy()
	local agg = BuildingService.computeAggregates()
	-- Re-allocate jobs from workforce before publishing
	BuildingService.allocateEmployment(agg.availableWorkers)
	agg = BuildingService.computeAggregates()
	EconomyService.setPopulation(agg.population)
	EconomyService.setJobs(agg.totalJobsFilled)
	return agg
end

function BuildingService.removeBuilding(x: number, z: number, doRefund: boolean): boolean
	local key = GridUtil.cellKey(x, z)
	local id = buildingsByCell[key]
	if not id then
		return false
	end
	local data = buildings[id]
	if not data then
		return false
	end
	local model = buildingModels[id]
	if beforeDemolish then
		beforeDemolish(id)
	end
	if model then
		model:Destroy()
	end
	buildings[id] = nil
	buildingModels[id] = nil
	local ZoningService = require(script.Parent.ZoningService)
	local occupiedCells = if data.largeBuilding
		then LargeBuildingRules.cells(data.x, data.z)
		else { { x = data.x, z = data.z } }
	for _, cell in occupiedCells do
		local cellKey = GridUtil.cellKey(cell.x, cell.z)
		buildingsByCell[cellKey] = nil
		GridService.setBuilding(cell.x, cell.z, nil)
		ZoningService.setBuildingId(cell.x, cell.z, nil)
	end

	if doRefund then
		local baseCost = if data.largeBuilding
			then LargeBuildingRules.constructionCost(Config.ZONE_COST_PER_CELL)
			else Config.ZONE_COST_PER_CELL
		local refund = LargeBuildingRules.demolitionRefund(baseCost, Config.BULLDOZE_BUILDING_REFUND_PERCENT)
		EconomyService.refund(refund, "Building demolition refund")
	end
	if data.largeBuilding then
		require(script.Parent.ConstructionHistoryService).clear()
	end

	recountToEconomy()
	for _, cell in occupiedCells do
		local zone = ZoningService.getZone(cell.x, cell.z)
		if zone then
			updateLotIndicator(cell.x, cell.z, computeStatus(cell.x, cell.z, zone.zoneType, nil))
		end
	end
	return true
end

function BuildingService.placeOfficeTower(_player: Player, x: number, z: number, rotation: number): Types.ActionResult
	if not ReleaseConfig.ENABLE_LARGE_BUILDINGS then
		return { ok = false, message = "Large buildings are not available yet" }
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" or typeof(rotation) ~= "number" or x % 1 ~= 0 or z % 1 ~= 0 then
		return { ok = false, message = "Invalid tower placement request" }
	end
	if not GridUtil.inBounds(x, z) or not LargeBuildingRules.isRotation(rotation) then
		return { ok = false, message = "Choose a valid tower position and rotation" }
	end
	local ZoningService = require(script.Parent.ZoningService)
	local function inspectCell(cellX: number, cellZ: number): LargeBuildingRules.CellState
		local occ = GridService.get(cellX, cellZ)
		local zone = ZoningService.getZone(cellX, cellZ)
		return {
			zoneType = if zone then zone.zoneType else nil,
			hasRoad = occ.hasRoad,
			hasBuilding = occ.buildingId ~= nil,
			hasUtility = occ.utilityConduit ~= nil or occ.utilityFacilityId ~= nil,
			hasBusStop = occ.busStopId ~= nil,
		}
	end
	local ok, reason = LargeBuildingRules.validatePlacement(
		x,
		z,
		rotation,
		Config.MAP_CELLS,
		inspectCell,
		GridService.hasEligibleZoningRoad
	)
	if not ok then
		return { ok = false, message = reason or "Invalid tower site" }
	end

	local level = Config.BUILDING_MAX_LEVEL
	local levelInfo = Config.BUILDING_LEVELS[level]
	local cost = LargeBuildingRules.constructionCost(Config.ZONE_COST_PER_CELL)
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	local id = string.format("b%d", nextId)
	local data: Types.BuildingData = {
		id = id,
		x = x,
		z = z,
		zoneType = "Commercial",
		level = level,
		capacity = levelInfo.capacity,
		occupied = 0,
		status = "Ok",
		upgradeProgress = 0,
		abandonmentProgress = 0,
		landValue = Config.LAND_VALUE_BASE,
		operational = true,
		styleSeed = x * 73856093 + z * 19349663 + nextId * 83492791,
		largeBuilding = { templateId = LargeBuildingRules.TEMPLATE_ID, rotation = rotation },
		utilities = {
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
		},
	}
	local buildOk, modelOrError = pcall(BuildingVisualFactory.build, data)
	if not buildOk then
		warn("[BuildingService] Office tower visual creation failed:", modelOrError)
		return { ok = false, message = "The tower could not be built here. No money was taken." }
	end
	local model = modelOrError :: Model
	if not EconomyService.trySpend(cost, "Office tower construction") then
		model:Destroy()
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	require(script.Parent.ConstructionHistoryService).clear()
	nextId += 1
	buildings[id] = data
	for _, cell in LargeBuildingRules.cells(x, z) do
		buildingsByCell[GridUtil.cellKey(cell.x, cell.z)] = id
		GridService.setBuilding(cell.x, cell.z, id)
		ZoningService.setBuildingId(cell.x, cell.z, id)
	end
	model.Parent = buildingsFolder()
	buildingModels[id] = model
	BuildingVisualFactory.updateStatus(model, data)
	recountToEconomy()
	return {
		ok = true,
		message = "Office tower placed. Jobs and occupancy use the city simulation.",
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

local function operationalZoneAt(x: number, z: number): string?
	local building = BuildingService.getBuildingAt(x, z)
	return if building and building.operational then building.zoneType else nil
end

function BuildingService.describeEmptyLot(x: number, z: number, zoneType: Types.ZoneType): string
	local status = computeStatus(x, z, zoneType, nil)
	if status == "NoRoad" then
		return "Needs road access. Build a side street next to this lot."
	end
	if status == "NoDemand" then
		return "Demand is low. Check the Demand panel before zoning more of this type."
	end
	local factor, reason = CityLotRules.neighborhoodGrowth(zoneType, x, z, operationalZoneAt)
	if reason then
		local qualifier = if zoneType == "Residential" then " after the first home" else ""
		return string.format("Eligible to grow. %s · %+.0f%% growth chance%s.", reason, (factor - 1) * 100, qualifier)
	end
	return "Eligible to grow. Keep the simulation running."
end

function BuildingService.spawnBuilding(
	x: number,
	z: number,
	zoneType: Types.ZoneType,
	level: number?
): Types.BuildingData?
	if GridService.hasBuilding(x, z) or GridService.hasRoad(x, z) then
		return nil
	end

	local status = computeStatus(x, z, zoneType, nil)
	if status == "NoRoad" then
		updateLotIndicator(x, z, status)
		return nil
	end
	if status == "NoDemand" then
		updateLotIndicator(x, z, status)
		return nil
	end

	level = level or 1
	local levelInfo = Config.BUILDING_LEVELS[level]
	if not levelInfo then
		return nil
	end

	local id = string.format("b%d", nextId)
	nextId += 1

	local data: Types.BuildingData = {
		id = id,
		x = x,
		z = z,
		zoneType = zoneType,
		level = level,
		capacity = levelInfo.capacity,
		occupied = 0, -- Phase 2: fill gradually
		status = "Ok",
		upgradeProgress = 0,
		abandonmentProgress = 0,
		landValue = Config.LAND_VALUE_BASE,
		operational = true,
		styleSeed = x * 73856093 + z * 19349663 + nextId * 83492791,
		utilities = {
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
		},
	}

	buildings[id] = data
	buildingsByCell[GridUtil.cellKey(x, z)] = id
	GridService.setBuilding(x, z, id)

	local ZoningService = require(script.Parent.ZoningService)
	ZoningService.setBuildingId(x, z, id)
	updateLotIndicator(x, z, nil)
	rebuildVisual(data)
	local model = buildingModels[id]
	if model then
		BuildingVisualFactory.playBirthEffect(model)
	end
	recountToEconomy()
	return data
end

function BuildingService.tryUpgrade(data: Types.BuildingData): boolean
	if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT and data.zoneType == "Residential" then
		local zoning = require(script.Parent.ZoningService)
		local lot = zoning.getZone(data.x, data.z)
		local limit = CityLotRules.levelLimit(if lot then lot.density else nil, true)
		if limit and data.level >= limit then
			return false
		end
	end
	if data.level >= Config.BUILDING_MAX_LEVEL then
		return false
	end
	if not data.operational or data.status == "Abandoned" or data.status == "NoRoad" then
		return false
	end
	if data.occupied < math.ceil(data.capacity * 0.5) then
		return false
	end
	if demandFor(data.zoneType) < Config.UPGRADE_MIN_DEMAND then
		return false
	end
	if cachedHappiness < Config.UPGRADE_MIN_HAPPINESS then
		return false
	end
	if data.landValue < Config.UPGRADE_MIN_LAND_VALUE then
		return false
	end

	-- Phase 7: service coverage gates (soft — slows upgrades when missing)
	local PublicServiceService = require(script.Parent.PublicServiceService)
	local serviceMult = 1
	if data.zoneType == "Residential" then
		local okH = PublicServiceService.isCovered("Healthcare", data.x, data.z)
		local okS = PublicServiceService.isCovered("Police", data.x, data.z)
			or PublicServiceService.isCovered("Fire", data.x, data.z)
		local okE = PublicServiceService.isCovered("Education", data.x, data.z)
		if not okH then
			serviceMult *= 0.7
		end
		if not okS then
			serviceMult *= 0.75
		end
		if not okE then
			serviceMult *= 0.85
		end
	elseif data.zoneType == "Commercial" then
		if PublicServiceService.getEducationLevel() < 35 then
			serviceMult *= 0.8
		end
		if not PublicServiceService.isCovered("Police", data.x, data.z) then
			serviceMult *= 0.85
		end
	else
		if PublicServiceService.getEducationLevel() < 30 then
			serviceMult *= 0.85
		end
	end
	if PublicServiceService.getCleanliness() < 40 then
		serviceMult *= 0.8
	end

	data.upgradeProgress += Config.UPGRADE_PROGRESS_PER_TICK * (demandFor(data.zoneType) / 100) * serviceMult
	if data.upgradeProgress < 1 then
		return false
	end

	data.upgradeProgress = 0
	local newLevel = data.level + 1
	local levelInfo = Config.BUILDING_LEVELS[newLevel]
	if not levelInfo then
		return false
	end
	data.level = newLevel
	data.capacity = levelInfo.capacity
	-- Keep occupied clamped
	data.occupied = math.min(data.occupied, data.capacity)
	rebuildVisual(data)
	return true
end

function BuildingService.refreshNearbyStatuses(cells: { Types.GridCoord })
	local ZoningService = require(script.Parent.ZoningService)
	local seen: { [Types.CellKey]: boolean } = {}

	local function consider(x: number, z: number)
		if not GridUtil.inBounds(x, z) then
			return
		end
		local key = GridUtil.cellKey(x, z)
		if seen[key] then
			return
		end
		seen[key] = true

		local bld = BuildingService.getBuildingAt(x, z)
		if bld then
			local prev = bld.status
			local status = computeStatus(x, z, bld.zoneType, bld)
			-- Losing road access while abandoned stays abandoned; gaining road can recover later
			if status == "NoRoad" then
				bld.status = "NoRoad"
				bld.operational = false
			elseif prev == "Abandoned" then
				bld.status = "Abandoned"
				bld.operational = false
			else
				bld.status = status
				bld.operational = status == "Ok" or status == "Vacant" or status == "NoDemand"
			end
			if prev ~= bld.status then
				if bld.status == "Abandoned" or prev == "Abandoned" or bld.status == "NoRoad" or prev == "NoRoad" then
					rebuildVisual(bld)
				else
					syncModelAttributes(bld)
				end
			end
			return
		end

		local zone = ZoningService.getZone(x, z)
		if zone and zone.buildingId == nil then
			updateLotIndicator(x, z, computeStatus(x, z, zone.zoneType, nil))
		end
	end

	for _, cell in cells do
		consider(cell.x, cell.z)
		for _, n in GridUtil.neighbors4(cell.x, cell.z) do
			consider(n.x, n.z)
		end
	end

	recountToEconomy()
end

--- Gradual residential occupancy + abandonment / recovery for all buildings.
function BuildingService.updateOccupancyAndAbandonment()
	for _, data in buildings do
		local roadOk = hasBuildingRoadAccess(data)
		local d = demandFor(data.zoneType)

		-- Status / abandonment
		if not roadOk then
			data.status = "NoRoad"
			data.operational = false
			data.abandonmentProgress = math.min(1, data.abandonmentProgress + Config.ABANDON_PROGRESS_PER_TICK)
			if data.abandonmentProgress >= 1 then
				data.status = "Abandoned"
			end
		elseif data.status == "Abandoned" or data.abandonmentProgress > 0 then
			if d >= Config.ABANDON_LOW_DEMAND and cachedHappiness >= Config.ABANDON_LOW_HAPPINESS then
				data.abandonmentProgress = math.max(0, data.abandonmentProgress - Config.ABANDON_RECOVER_PER_TICK)
				if data.abandonmentProgress <= 0 then
					data.status = "Ok"
					data.operational = true
					data.abandonmentProgress = 0
					rebuildVisual(data)
				end
			else
				data.abandonmentProgress =
					math.min(1, data.abandonmentProgress + Config.ABANDON_PROGRESS_PER_TICK * 0.5)
				data.status = "Abandoned"
				data.operational = false
			end
		elseif d < Config.ABANDON_LOW_DEMAND or cachedHappiness < Config.ABANDON_LOW_HAPPINESS then
			data.abandonmentProgress = math.min(1, data.abandonmentProgress + Config.ABANDON_PROGRESS_PER_TICK * 0.6)
			if data.abandonmentProgress >= 1 then
				data.status = "Abandoned"
				data.operational = false
				rebuildVisual(data)
			elseif d < Config.GROW_MIN_DEMAND then
				data.status = "NoDemand"
				data.operational = true
			else
				data.status = "Ok"
				data.operational = true
			end
		else
			data.abandonmentProgress = math.max(0, data.abandonmentProgress - Config.ABANDON_RECOVER_PER_TICK)
			data.status = "Ok"
			data.operational = true
		end

		-- Occupancy (residential = population; C/I jobs filled in allocateEmployment)
		if data.zoneType == "Residential" then
			local utilMult = if data.utilities then data.utilities.activityMultiplier else 1
			local stress = utilityStressTicks[data.id] or 0
			if utilMult < 0.55 and data.status ~= "Abandoned" then
				stress += 1
			else
				stress = math.max(0, stress - 1)
			end
			utilityStressTicks[data.id] = stress

			if data.status == "Abandoned" or data.status == "NoRoad" then
				local drain = math.max(1, math.ceil(data.capacity * Config.OCCUPANCY_DRAIN_RATE))
				data.occupied = math.max(0, data.occupied - drain)
			elseif data.operational then
				local targetRatio = math.clamp(d / 100, 0.15, 1)
				-- Happiness soft-caps fill
				targetRatio *= math.clamp(0.5 + cachedHappiness / 200, 0.5, 1)
				-- Land value attractiveness (floor + weighted land value)
				local lvNorm = math.clamp(data.landValue / 100, 0, 1)
				local w = SimulationConfig.OCCUPANCY_LAND_VALUE_WEIGHT
				local lvFactor = (1 - w) + w * lvNorm
				lvFactor = math.clamp(lvFactor, SimulationConfig.OCCUPANCY_ATTRACTIVENESS_FLOOR, 1)
				targetRatio *= lvFactor
				-- Utility stress: after grace, reduce target and accelerate drain
				if stress >= SimulationConfig.UTILITY_OUTAGE_GRACE_TICKS then
					targetRatio *= math.clamp(0.35 + utilMult * 0.65, 0.2, 1)
				else
					-- Grace period: mild slowdown only, no crash emptying
					targetRatio *= math.clamp(0.7 + utilMult * 0.3, 0.55, 1)
				end

				local target = math.floor(data.capacity * targetRatio)
				if data.occupied < target then
					local step = math.max(1, math.ceil(data.capacity * Config.OCCUPANCY_FILL_RATE))
					data.occupied = math.min(target, data.occupied + step)
				elseif data.occupied > target then
					local rate = Config.OCCUPANCY_DRAIN_RATE
					if stress >= SimulationConfig.UTILITY_OUTAGE_GRACE_TICKS then
						rate += SimulationConfig.UTILITY_OUTAGE_DRAIN_BONUS
					end
					local step = math.max(1, math.ceil(data.capacity * rate))
					data.occupied = math.max(target, data.occupied - step)
				end
			end
			data.occupied = math.clamp(data.occupied, 0, data.capacity)
			if data.occupied == 0 and data.status == "Ok" then
				data.status = "Vacant"
			end
		elseif data.status == "Abandoned" or data.status == "NoRoad" then
			data.occupied = 0
		elseif data.occupied == 0 and data.status == "Ok" then
			data.status = "Vacant"
		end

		syncModelAttributes(data)
	end
end

function BuildingService.processUpgrades()
	local upgraded = 0
	local list = {}
	for _, data in buildings do
		table.insert(list, data)
	end
	-- Prefer higher land value first
	table.sort(list, function(a, b)
		return a.landValue > b.landValue
	end)
	for _, data in list do
		if upgraded >= Config.BUILDING_UPGRADE_MAX_PER_TICK then
			break
		end
		if BuildingService.tryUpgrade(data) then
			upgraded += 1
		end
	end
	return upgraded
end

function BuildingService.getMaintenanceTotal(): number
	local total = 0
	for _, data in buildings do
		if data.status ~= "Abandoned" then
			local cost = Config.BUILDING_MAINTENANCE[data.level] or 0
			total += cost
		end
	end
	return total
end

--- Demand-gated new construction on empty zoned lots.
function BuildingService.growthTick()
	local ZoningService = require(script.Parent.ZoningService)
	local lots = ZoningService.getDevelopableLots()
	local homes = 0
	for _, building in buildings do
		if building.zoneType == "Residential" then
			homes += 1
			break
		end
	end

	for i = #lots, 2, -1 do
		local j = math.random(1, i)
		lots[i], lots[j] = lots[j], lots[i]
	end

	local grown = 0
	for _, lot in lots do
		local d = demandFor(lot.zoneType)
		local status = computeStatus(lot.x, lot.z, lot.zoneType, nil)
		if status == "NoRoad" then
			updateLotIndicator(lot.x, lot.z, status)
			continue
		end
		if d < Config.GROW_MIN_DEMAND then
			updateLotIndicator(lot.x, lot.z, "NoDemand")
			continue
		end
		updateLotIndicator(lot.x, lot.z, "Ok")

		if grown >= Config.BUILDING_GROW_MAX_PER_TICK then
			continue
		end

		local firstHome =
			FirstCityRules.firstHome(lot.zoneType == "Residential", homes, d, Config.FIRST_HOME_MIN_DEMAND)
		local chance = Config.GROW_BASE_CHANCE * (d / 100)
		if not firstHome then
			chance *= CityLotRules.neighborhoodGrowth(lot.zoneType, lot.x, lot.z, operationalZoneAt)
		end
		if firstHome or math.random() <= chance then
			local level = CityLotRules.initialLevel(lot.density, ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT)
			if BuildingService.spawnBuilding(lot.x, lot.z, lot.zoneType, level) then
				grown += 1
				if lot.zoneType == "Residential" then
					homes += 1
				end
			end
		end
	end

	BuildingService.processUpgrades()
end

--- Refresh status billboards after utility simulation updates statuses.
function BuildingService.syncUtilityVisuals()
	for _, data in buildings do
		syncModelAttributes(data)
	end
end

--- Average residential activity multiplier (for tax scaling during outages).
function BuildingService.getResidentialActivityFactor(): number
	local sum, n = 0, 0
	for _, data in buildings do
		if data.zoneType == "Residential" and data.occupied > 0 then
			local mult = if data.utilities then data.utilities.activityMultiplier else 1
			sum += mult * data.occupied
			n += data.occupied
		end
	end
	if n <= 0 then
		return 1
	end
	return sum / n
end

function BuildingService.exportBuildings(): {
	{
		id: string,
		x: number,
		z: number,
		zoneType: Types.ZoneType,
		level: number,
		capacity: number,
		occupied: number,
		status: Types.BuildingStatus,
		upgradeProgress: number,
		abandonmentProgress: number,
		landValue: number,
		operational: boolean,
		styleSeed: number?,
		largeBuilding: { templateId: string, rotation: number }?,
	}
}
	local list = {}
	for _, b in buildings do
		table.insert(list, {
			id = b.id,
			x = b.x,
			z = b.z,
			zoneType = b.zoneType,
			level = b.level,
			capacity = b.capacity,
			occupied = b.occupied,
			status = b.status,
			upgradeProgress = b.upgradeProgress,
			abandonmentProgress = b.abandonmentProgress,
			landValue = b.landValue,
			operational = b.operational,
			styleSeed = b.styleSeed,
			largeBuilding = if b.largeBuilding then table.clone(b.largeBuilding) else nil,
		})
	end
	return list
end

--- Restore a building without demand/cost checks (save load).
function BuildingService.restoreBuilding(raw: {
	id: string,
	x: number,
	z: number,
	zoneType: Types.ZoneType,
	level: number,
	capacity: number,
	occupied: number,
	status: Types.BuildingStatus,
	upgradeProgress: number,
	abandonmentProgress: number,
	landValue: number,
	operational: boolean,
	styleSeed: number?,
	largeBuilding: { templateId: string, rotation: number }?,
}): boolean
	local x, z = math.floor(raw.x), math.floor(raw.z)
	if not GridUtil.inBounds(x, z) then
		return false
	end
	if GridService.hasBuilding(x, z) or GridService.hasRoad(x, z) then
		return false
	end
	if raw.largeBuilding and not ReleaseConfig.ENABLE_LARGE_BUILDINGS then
		return false
	end
	local footprintCells = if raw.largeBuilding then LargeBuildingRules.cells(x, z) else { { x = x, z = z } }
	local ZoningService = require(script.Parent.ZoningService)
	if raw.largeBuilding then
		if
			raw.zoneType ~= "Commercial"
			or raw.largeBuilding.templateId ~= LargeBuildingRules.TEMPLATE_ID
			or not LargeBuildingRules.isRotation(raw.largeBuilding.rotation)
		then
			return false
		end
		for _, cell in footprintCells do
			local occ = GridService.get(cell.x, cell.z)
			local zone = ZoningService.getZone(cell.x, cell.z)
			if
				not GridUtil.inBounds(cell.x, cell.z)
				or occ.hasRoad
				or occ.buildingId
				or occ.utilityConduit
				or occ.utilityFacilityId
				or occ.busStopId
				or not zone
				or zone.zoneType ~= "Commercial"
			then
				return false
			end
		end
	end
	local level = math.clamp(math.floor(raw.level), 1, Config.BUILDING_MAX_LEVEL)
	local levelInfo = Config.BUILDING_LEVELS[level]
	if not levelInfo then
		return false
	end
	local id = raw.id
	if typeof(id) ~= "string" or id == "" or buildings[id] then
		id = string.format("b%d", nextId)
		nextId += 1
	else
		local num = tonumber(string.match(id, "^b(%d+)$"))
		if num and num >= nextId then
			nextId = num + 1
		end
	end

	local data: Types.BuildingData = {
		id = id,
		x = x,
		z = z,
		zoneType = raw.zoneType,
		level = level,
		capacity = math.max(1, math.floor(raw.capacity or levelInfo.capacity)),
		occupied = math.clamp(
			math.floor(raw.occupied or 0),
			0,
			math.max(1, math.floor(raw.capacity or levelInfo.capacity))
		),
		status = raw.status or "Ok",
		upgradeProgress = math.clamp(raw.upgradeProgress or 0, 0, 1),
		abandonmentProgress = math.clamp(raw.abandonmentProgress or 0, 0, 1),
		landValue = math.clamp(math.floor(raw.landValue or Config.LAND_VALUE_BASE), 0, 100),
		operational = raw.operational ~= false,
		styleSeed = raw.styleSeed or (x * 73856093 + z * 19349663),
		largeBuilding = if raw.largeBuilding
			then { templateId = raw.largeBuilding.templateId, rotation = raw.largeBuilding.rotation }
			else nil,
		utilities = {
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
		},
	}

	-- Ensure zone exists
	if raw.largeBuilding and not ZoningService.getZone(x, z) then
		return false
	elseif not ZoningService.getZone(x, z) then
		ZoningService.restoreZones({ { x = x, z = z, zoneType = raw.zoneType, buildingId = nil } })
	end

	buildings[id] = data
	for _, cell in footprintCells do
		buildingsByCell[GridUtil.cellKey(cell.x, cell.z)] = id
		GridService.setBuilding(cell.x, cell.z, id)
		ZoningService.setBuildingId(cell.x, cell.z, id)
	end
	rebuildVisual(data)
	return true
end

function BuildingService.clearUtilityStress()
	utilityStressTicks = {}
end

function BuildingService.clearAll()
	utilityStressTicks = {}
	local coords = {}
	for _, b in buildings do
		table.insert(coords, { x = b.x, z = b.z })
	end
	for _, c in coords do
		BuildingService.removeBuilding(c.x, c.z, false)
	end
	nextId = 1
end

return BuildingService
