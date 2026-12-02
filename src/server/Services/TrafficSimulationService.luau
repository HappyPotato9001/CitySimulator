--!strict
--[[
	Centralized vehicle simulation (Phase 4).
	One Heartbeat accumulator — no Script per vehicle.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Log = require(ReplicatedStorage.Shared.Log)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local EnvironmentService = require(script.Parent.EnvironmentService)
local MapService = require(script.Parent.MapService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local RoadService = require(script.Parent.RoadService)
local BuildingService = require(script.Parent.BuildingService)
local VehicleVisualKit = require(script.Parent.VehicleVisualKit)

local TrafficSimulationService = {}

type VehicleRecord = {
	id: string,
	category: Types.VehicleCategory,
	route: { Types.CellKey },
	routeIndex: number, -- index of current cell in route
	progress: number, -- 0–1 along current segment toward next
	speed: number,
	destinationKey: Types.CellKey,
	spawnTime: number,
	model: Model?,
	status: "Moving" | "Waiting" | "Dwell" | "Done",
	dwellRemaining: number,
	isBus: boolean,
	routeId: string?, -- bus route id if bus
	passengers: number,
	color: Color3,
	emergencyIncidentId: string?,
	arrived: boolean?,
	speedMult: number?,
	visualWheelAngle: number?,
	_stopCleared: boolean?,
	dwellNext: boolean?,
	visualCategory: string?,
}

local vehicles: { [string]: VehicleRecord } = {}
local nextId = 1
local accumulator = 0
local lastDebug = 0
local completedTrips = 0
local failedTrips = 0
local passengersServedTotal = 0
local pathfindBudget = 0
local running = false
local connection: RBXScriptConnection? = nil
local cellOccupancy: { [Types.CellKey]: { [string]: boolean } } = {}
local paused = false
local visualCap = TrafficConfig.MAX_ACTIVE_VEHICLES
local lowDetailVisuals = false
local activeVisualCount = 0
local modelPool: { [string]: { Model } } = {}

local function vehiclesFolder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(Config.FOLDER_VEHICLES)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = Config.FOLDER_VEHICLES
	f.Parent = city
	return f
end

local function worldOnRoad(
	key: Types.CellKey,
	nextKey: Types.CellKey?,
	progress: number,
	lane: number
): (Vector3, number)
	local x, z = GridUtil.parseKey(key)
	local y = Config.MAP_HEIGHT + TrafficConfig.VEHICLE_Y
	local from = GridUtil.gridToWorld(x, z, y)
	if not nextKey or progress <= 0 then
		return from, 0
	end
	local nx, nz = GridUtil.parseKey(nextKey)
	local to = GridUtil.gridToWorld(nx, nz, y)
	local pos = from:Lerp(to, math.clamp(progress, 0, 1))
	local dir = (to - from)
	local yaw = 0
	if dir.Magnitude > 0.01 then
		yaw = math.atan2(-dir.X, -dir.Z)
		-- Lane offset perpendicular
		local right = Vector3.new(-dir.Z, 0, dir.X).Unit
		pos = pos + right * (TrafficConfig.LANE_OFFSET * lane)
	end
	return pos, yaw
end

local function acquireVisual(v: VehicleRecord, forceEmergency: boolean?): Model?
	if activeVisualCount >= visualCap and not forceEmergency and not v.emergencyIncidentId then
		return nil
	end
	local cat = if forceEmergency or v.emergencyIncidentId then "Emergency" else v.category
	local bucket = modelPool[cat]
	local model: Model? = if bucket and #bucket > 0 then table.remove(bucket) else nil
	if not model then
		model = Instance.new("Model")
		VehicleVisualKit.assembleAnchored(model, cat, v.color)
	end
	assert(model, "Vehicle model expected")
	model.Name = "Vehicle_" .. v.id
	model:SetAttribute("VehicleId", v.id)
	model:SetAttribute("Category", v.category)
	model:SetAttribute("Emergency", if forceEmergency or v.emergencyIncidentId then true else nil)
	model:SetAttribute("IncidentId", v.emergencyIncidentId)
	if ReleaseConfig.ENABLE_VEHICLE_VISUALS then
		VehicleVisualKit.applyPaint(model, v.id, v.color)
	elseif model.PrimaryPart then
		model.PrimaryPart.Color = v.color
	end
	VehicleVisualKit.setLowDetail(model, lowDetailVisuals)
	v.visualCategory = cat
	activeVisualCount += 1
	model.Parent = vehiclesFolder()
	return model
end

local function releaseVisual(v: VehicleRecord)
	local model = v.model
	if not model then
		return
	end
	v.model = nil
	v.visualWheelAngle = nil
	activeVisualCount = math.max(0, activeVisualCount - 1)
	local cat = v.visualCategory or v.category
	v.visualCategory = nil
	local bucket = modelPool[cat]
	if not bucket then
		bucket = {}
		modelPool[cat] = bucket
	end
	if #bucket < TrafficConfig.MAX_ACTIVE_VEHICLES then
		model.Parent = nil
		table.insert(bucket, model)
	else
		model:Destroy()
	end
end

local function updateVisual(v: VehicleRecord)
	if not v.model or not v.model.PrimaryPart then
		return
	end
	local cur = v.route[v.routeIndex]
	local nxt = v.route[v.routeIndex + 1]
	local lane = if v.isBus then -1 else 1
	local pos, yaw = worldOnRoad(cur, nxt, v.progress, lane)
	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
	local night: boolean? = nil
	local wheelAngle: number? = nil
	if ReleaseConfig.ENABLE_VEHICLE_VISUALS then
		night = EnvironmentService.isNight()
		wheelAngle = v.visualWheelAngle or 0
		if v.status ~= "Waiting" and v.status ~= "Dwell" and not lowDetailVisuals and v.visualWheelAngle ~= nil then
			local distance = (cf.Position - v.model:GetPivot().Position).Magnitude
			local radius = v.model.PrimaryPart.Size.X * 0.08
			wheelAngle = (wheelAngle - distance / radius) % (2 * math.pi)
		end
		v.visualWheelAngle = wheelAngle
	end
	v.model:PivotTo(cf)
	VehicleVisualKit.layoutAnchored(
		v.model,
		cf,
		v.status == "Waiting" or v.status == "Dwell",
		lowDetailVisuals,
		night,
		wheelAngle
	)
end

local function occupy(key: Types.CellKey, id: string)
	if not cellOccupancy[key] then
		cellOccupancy[key] = {}
	end
	cellOccupancy[key][id] = true
	local count = 0
	for _ in cellOccupancy[key] do
		count += 1
	end
	RoadNetworkService.setVehicleCount(key, count)
end

local function vacate(key: Types.CellKey, id: string)
	local set = cellOccupancy[key]
	if set then
		set[id] = nil
		local count = 0
		for _ in set do
			count += 1
		end
		if count == 0 then
			cellOccupancy[key] = nil
		end
		RoadNetworkService.setVehicleCount(key, count)
	end
	RoadNetworkService.releaseReservation(key, id)
end

local function destroyVehicle(v: VehicleRecord, failed: boolean)
	local cur = v.route[v.routeIndex]
	if cur then
		vacate(cur, v.id)
	end
	RoadNetworkService.releaseAllForVehicle(v.id)
	releaseVisual(v)
	vehicles[v.id] = nil
	if failed then
		failedTrips += 1
	else
		completedTrips += 1
		if v.passengers > 0 then
			passengersServedTotal += v.passengers
		end
	end
end

local function countVehicles(): number
	local n = 0
	for _ in vehicles do
		n += 1
	end
	return n
end

local function pickCategory(kind: string): (Types.VehicleCategory, Color3)
	if kind == "freight" then
		return "Truck", TrafficConfig.TRUCK_COLOR
	elseif kind == "delivery" then
		return "Van", TrafficConfig.VAN_COLOR
	elseif kind == "bus" then
		return "Bus", TrafficConfig.BUS_COLOR
	end
	local colors = TrafficConfig.CAR_COLORS
	return "Car", colors[math.random(1, #colors)]
end

function TrafficSimulationService.spawnVehicle(
	path: { Types.CellKey },
	categoryHint: string?,
	opts: {
		isBus: boolean?,
		routeId: string?,
		passengers: number?,
		dwell: number?,
	}?
): string?
	if #path < 2 then
		return nil
	end
	if countVehicles() >= TrafficConfig.MAX_ACTIVE_VEHICLES then
		return nil
	end
	local startKey = path[1]
	if not RoadNetworkService.hasCapacity(startKey) and not (opts and opts.isBus) then
		return nil
	end

	local cat, color = pickCategory(categoryHint or "car")
	if opts and opts.isBus then
		cat = "Bus"
		color = TrafficConfig.BUS_COLOR
	end

	local id = "V" .. tostring(nextId)
	nextId += 1

	local v: VehicleRecord = {
		id = id,
		category = cat,
		route = path,
		routeIndex = 1,
		progress = 0,
		speed = TrafficConfig.DEFAULT_SPEED_LIMIT,
		destinationKey = path[#path],
		spawnTime = os.clock(),
		model = nil,
		status = "Moving",
		dwellRemaining = 0,
		isBus = if opts then opts.isBus == true else false,
		routeId = if opts then opts.routeId else nil,
		passengers = if opts then (opts.passengers or 0) else 0,
		color = color,
		emergencyIncidentId = nil,
		arrived = false,
		speedMult = 1,
	}
	v.model = acquireVisual(v)
	occupy(startKey, id)
	updateVisual(v)
	vehicles[id] = v
	return id
end

local function stepVehicle(v: VehicleRecord, dt: number)
	if v.status == "Done" then
		destroyVehicle(v, false)
		return
	end

	if v.status == "Dwell" then
		v.dwellRemaining -= dt
		if v.dwellRemaining <= 0 then
			v.status = "Moving"
		else
			return
		end
	end

	local cur = v.route[v.routeIndex]
	local nxt = v.route[v.routeIndex + 1]
	if not nxt then
		-- Arrived
		if v.emergencyIncidentId and not v.arrived then
			v.arrived = true
			v.status = "Dwell"
			v.dwellRemaining = 4
			local ok, IncidentService = pcall(function()
				return require(script.Parent.IncidentService)
			end)
			if ok and IncidentService then
				IncidentService.onEmergencyArrived(v.emergencyIncidentId)
			end
			updateVisual(v)
			return
		end
		if v.isBus and v.dwellRemaining <= 0 then
			-- Bus loop handled by TransitService respawn; mark done
			v.status = "Done"
			destroyVehicle(v, false)
			return
		end
		v.status = "Done"
		destroyVehicle(v, false)
		return
	end

	-- Validate roads still exist — try one repath to destination before failing
	local cx, cz = GridUtil.parseKey(cur)
	local nx, nz = GridUtil.parseKey(nxt)
	if not RoadService.hasRoad(cx, cz) or not RoadService.hasRoad(nx, nz) then
		local destKey = v.destinationKey
		local dx, dz = GridUtil.parseKey(destKey)
		local alt = RoadNetworkService.findPath(cx, cz, dx, dz)
		if alt and #alt >= 2 and RoadService.hasRoad(cx, cz) then
			vacate(cur, v.id)
			v.route = alt
			v.routeIndex = 1
			v.progress = 0
			occupy(alt[1], v.id)
			v.status = "Moving"
			updateVisual(v)
			return
		end
		destroyVehicle(v, true)
		return
	end

	-- Waiting for next cell capacity / intersection / traffic control
	if v.progress >= 0.85 then
		if not RoadNetworkService.canEnter(nxt, v.id) then
			v.status = "Waiting"
			updateVisual(v)
			return
		end
		local okTC, TrafficControlService = pcall(function()
			return require(script.Parent.TrafficControlService)
		end)
		if okTC and TrafficControlService then
			if not TrafficControlService.canProceed(nx, nz, cx, cz) then
				v.status = "Waiting"
				updateVisual(v)
				return
			end
			local dwell = TrafficControlService.getStopDwell(nx, nz)
			if dwell > 0 and v.dwellRemaining <= 0 and not v._stopCleared then
				v.status = "Dwell"
				v.dwellRemaining = dwell
				v._stopCleared = true
				updateVisual(v)
				return
			end
		end
	else
		v._stopCleared = nil
	end

	local m = RoadNetworkService.getMetrics(cur)
	local speedLimit = if RoadService.getSpeedLimit
		then RoadService.getSpeedLimit(cx, cz)
		else TrafficConfig.DEFAULT_SPEED_LIMIT
	local speed = if m then m.avgSpeed else speedLimit
	-- Slow near intersections / turns
	if RoadNetworkService.getDegree(cur) >= 3 or RoadNetworkService.getDegree(nxt) >= 3 then
		speed *= 0.65
	end
	local weatherMult = 1
	local okEnv, EnvironmentService = pcall(function()
		return require(script.Parent.EnvironmentService)
	end)
	if okEnv and EnvironmentService and EnvironmentService.getRoadSpeedMult then
		weatherMult = EnvironmentService.getRoadSpeedMult()
	end
	v.speed = speed * (v.speedMult or 1) * weatherMult
	v.status = "Moving"

	local segLen = Config.GRID_SIZE
	local delta = (v.speed * dt) / segLen
	v.progress += delta

	if v.progress >= 1 then
		vacate(cur, v.id)
		v.routeIndex += 1
		v.progress = 0
		occupy(nxt, v.id)
		-- Bus dwell at stops — TransitService sets dwell via callback flag/attribute
		if v.isBus and (v.dwellNext or (v.model and v.model:GetAttribute("DwellNext") == true)) then
			v.dwellRemaining = TrafficConfig.BUS_DWELL_SECONDS
			v.status = "Dwell"
			v.dwellNext = false
			if v.model then
				v.model:SetAttribute("DwellNext", false)
			end
		end
	end

	updateVisual(v)
end

local function stepAll(dt: number)
	-- Snapshot ids to allow mutation during iteration
	local ids = {}
	for id in vehicles do
		table.insert(ids, id)
	end
	table.sort(ids)
	for _, id in ids do
		local v = vehicles[id]
		if v then
			stepVehicle(v, dt)
		end
	end
end

local function collectDestinations(): {
	residential: { Types.BuildingData },
	commercial: { Types.BuildingData },
	industrial: { Types.BuildingData },
}
	local res, com, ind = {}, {}, {}
	for _, bld in BuildingService.getBuildings() do
		if bld.operational and bld.status ~= "Abandoned" and bld.occupied > 0 then
			if bld.zoneType == "Residential" then
				table.insert(res, bld)
			elseif bld.zoneType == "Commercial" then
				table.insert(com, bld)
			else
				table.insert(ind, bld)
			end
		end
	end
	return { residential = res, commercial = com, industrial = ind }
end

local function tryTrip(origin: Types.BuildingData, dest: Types.BuildingData, kind: string): boolean
	if pathfindBudget <= 0 then
		return false
	end
	pathfindBudget -= 1

	local ox, oz = RoadNetworkService.nearestRoad(origin.x, origin.z)
	local dx, dz = RoadNetworkService.nearestRoad(dest.x, dest.z)
	if not ox or not oz or not dx or not dz then
		return false
	end
	local dist = math.abs(ox - dx) + math.abs(oz - dz)
	if dist < TrafficConfig.MIN_TRIP_DISTANCE_CELLS then
		return false
	end
	local path = RoadNetworkService.findPath(ox, oz, dx, dz)
	if not path or #path < 2 then
		failedTrips += 1
		return false
	end
	local id = TrafficSimulationService.spawnVehicle(path, kind)
	return id ~= nil
end

function TrafficSimulationService.generateTrips(agg: Types.CityAggregates, transitServedHint: number?)
	pathfindBudget = TrafficConfig.MAX_PATHFINDS_PER_TICK
	if countVehicles() >= TrafficConfig.MAX_ACTIVE_VEHICLES then
		return
	end

	local dests = collectDestinations()
	local pop = agg.population
	local comJobs = agg.commercialJobsFilled
	local indJobs = agg.industrialJobsFilled

	local reduction = 0
	if transitServedHint and transitServedHint > 0 then
		reduction = math.min(0.5, transitServedHint * TrafficConfig.TRANSIT_DEMAND_REDUCTION / math.max(pop, 1))
	end

	local want = math.floor(
		(pop / 100) * TrafficConfig.TRIPS_PER_100_RESIDENTS * (1 - reduction)
			+ (comJobs / 100) * TrafficConfig.TRIPS_PER_100_COM_JOBS
			+ (indJobs / 100) * TrafficConfig.TRIPS_PER_100_IND_JOBS
	)
	want = math.clamp(want, 0, TrafficConfig.MAX_TRIPS_PER_TICK)

	local spawned = 0
	local function pick(list: { Types.BuildingData }): Types.BuildingData?
		if #list == 0 then
			return nil
		end
		return list[math.random(1, #list)]
	end

	for _ = 1, want do
		if countVehicles() >= TrafficConfig.MAX_ACTIVE_VEHICLES or pathfindBudget <= 0 then
			break
		end
		local roll = math.random()
		if roll < 0.45 and #dests.residential > 0 and #dests.commercial > 0 then
			local a, b = pick(dests.residential), pick(dests.commercial)
			if a and b and tryTrip(a, b, "car") then
				spawned += 1
			end
		elseif roll < 0.75 and #dests.residential > 0 and (#dests.commercial > 0 or #dests.industrial > 0) then
			local a = pick(dests.residential)
			local b = pick(if #dests.industrial > 0 and math.random() < 0.4 then dests.industrial else dests.commercial)
			if a and b and tryTrip(a, b, "car") then
				spawned += 1
			end
		elseif roll < 0.9 and #dests.commercial > 0 then
			local a, b = pick(dests.commercial), pick(dests.residential)
			if a and b and tryTrip(a, b, "delivery") then
				spawned += 1
			end
		elseif #dests.industrial > 0 and #dests.commercial > 0 then
			local a, b = pick(dests.industrial), pick(dests.commercial)
			if a and b and tryTrip(a, b, "freight") then
				spawned += 1
			end
		end
	end

	if TrafficConfig.DEBUG and os.clock() - lastDebug > TrafficConfig.DEBUG_LOG_INTERVAL then
		lastDebug = os.clock()
		Log.debug(
			string.format(
				"[Traffic] active=%d spawned=%d completed=%d failed=%d cong=%d",
				countVehicles(),
				spawned,
				completedTrips,
				failedTrips,
				RoadNetworkService.getOverallCongestion()
			)
		)
	end
end

function TrafficSimulationService.onRoadRemoved(x: number, z: number)
	local key = GridUtil.cellKey(x, z)
	local toKill = {}
	for id, v in vehicles do
		for _, rk in v.route do
			if rk == key then
				table.insert(toKill, id)
				break
			end
		end
	end
	for _, id in toKill do
		local v = vehicles[id]
		if v then
			destroyVehicle(v, true)
		end
	end
	RoadNetworkService.notifyGraphChanged()
end

function TrafficSimulationService.getStats(): Types.TrafficCityStats
	local active = countVehicles()
	local busFleet = 0
	local speedSum = 0
	for _, v in vehicles do
		if v.isBus then
			busFleet += 1
		end
		speedSum += v.speed
	end
	local avgSpeed = if active > 0 then speedSum / active else TrafficConfig.DEFAULT_SPEED_LIMIT
	return {
		activeVehicles = active,
		completedTrips = completedTrips,
		failedTrips = failedTrips,
		avgSpeed = math.floor(avgSpeed * 10) / 10,
		congestedSegments = RoadNetworkService.getCongestedCount(60),
		overallCongestion = RoadNetworkService.getOverallCongestion(),
		busFleet = busFleet,
		activeRoutes = 0, -- filled by TransitService merge
		passengersServed = passengersServedTotal,
		passengersWaiting = 0,
		transitOperatingCost = 0,
		alerts = {},
	}
end

function TrafficSimulationService.getVehicle(id: string): VehicleRecord?
	return vehicles[id]
end

function TrafficSimulationService.setBusDwellFlag(vehicleId: string)
	local v = vehicles[vehicleId]
	if v then
		v.dwellNext = true
		if v.model then
			v.model:SetAttribute("DwellNext", true)
		end
	end
end

--- Spawn fire/police/ambulance along an existing road path.
function TrafficSimulationService.spawnEmergency(
	path: { Types.CellKey },
	_hint: string,
	color: Color3,
	incidentId: string
): string?
	local id = TrafficSimulationService.spawnVehicle(path, "car", nil)
	if not id then
		return nil
	end
	local v = vehicles[id]
	if not v then
		return nil
	end
	v.color = color
	v.emergencyIncidentId = incidentId
	v.speedMult = 1.35
	if v.model then
		releaseVisual(v)
	end
	v.model = acquireVisual(v, true)
	updateVisual(v)
	return id
end

function TrafficSimulationService.hasArrived(vehicleId: string): boolean
	local v = vehicles[vehicleId]
	if not v then
		return true -- despawned after dwell counts as arrived
	end
	return v.arrived == true
end

function TrafficSimulationService.despawnVehicle(id: string, failed: boolean?)
	local v = vehicles[id]
	if v then
		destroyVehicle(v, failed == true)
	end
end

function TrafficSimulationService.getActiveCount(): number
	return countVehicles()
end

function TrafficSimulationService.setPaused(p: boolean)
	paused = p
end

function TrafficSimulationService.setQuality(quality: number)
	local q = math.clamp(math.floor(quality), 1, 3)
	lowDetailVisuals = q <= 1
	visualCap = if q <= 1
		then VisualConfig.VEHICLE_VISUAL_LOW
		elseif q >= 3 then VisualConfig.VEHICLE_VISUAL_HIGH
		else VisualConfig.VEHICLE_VISUAL_MED
	for _, v in vehicles do
		if v.model then
			if activeVisualCount > visualCap and not v.emergencyIncidentId then
				releaseVisual(v)
			else
				VehicleVisualKit.setLowDetail(v.model, lowDetailVisuals)
			end
		end
	end
end

function TrafficSimulationService.getActiveVisualCount(): number
	return activeVisualCount
end

function TrafficSimulationService.init()
	if running then
		return
	end
	running = true
	table.clear(vehicles)
	table.clear(cellOccupancy)
	nextId = 1
	completedTrips = 0
	failedTrips = 0
	passengersServedTotal = 0
	accumulator = 0

	local step = 1 / TrafficConfig.VEHICLE_STEP_HZ
	connection = RunService.Heartbeat:Connect(function(dt)
		if paused then
			return
		end
		accumulator += dt
		-- Cap catch-up to avoid spiral
		local guard = 0
		while accumulator >= step and guard < 3 do
			accumulator -= step
			stepAll(step)
			guard += 1
		end
		if accumulator > step * 3 then
			accumulator = 0
		end
	end)

	print("[TrafficSimulationService] Ready (centralized vehicles)")
end

function TrafficSimulationService.shutdown()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	running = false
	paused = true
	for id, v in vehicles do
		destroyVehicle(v, true)
	end
	for _, bucket in modelPool do
		for _, model in bucket do
			model:Destroy()
		end
	end
	table.clear(modelPool)
	activeVisualCount = 0
	table.clear(vehicles)
	table.clear(cellOccupancy)
end

return TrafficSimulationService
