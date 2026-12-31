--!strict
--[[
	Centralized vehicle simulation (Phase 4).
	One Heartbeat accumulator — no Script per vehicle.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StreetPlanningRules = require(ReplicatedStorage.Shared.StreetPlanningRules)
local Config = require(ReplicatedStorage.Shared.Config)
local okScaleRules, PlayerScaleRules = pcall(function()
	return require(ReplicatedStorage.Shared.PlayerScaleRules)
end)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Log = require(ReplicatedStorage.Shared.Log)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local okKinRules, VehicleKinematicsRules = pcall(function()
	return require(ReplicatedStorage.Shared.VehicleKinematicsRules)
end)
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
	trafficWait: string?,
	junctionWait: number?,
	localFreightAccess: ((Types.CellKey, Types.CellKey) -> boolean)?,
	boundedReroutes: number?,
	visualYaw: number?,
	steerAngle: number?,
	bodyPitch: number?,
	bodyRoll: number?,
	accelSigned: number?,
	isBraking: boolean?,
	emergencyKind: string?,
}

local tripObservers: { [string]: { (boolean) -> () } } = {}
local vehicles: { [string]: VehicleRecord } = {}
local nextId = 1
local waitSamples: { number } = {}
local waitSampleStart = 0
local turnDetours = 0
local turnFailures = 0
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

local function cellLaneOffset(x: number, z: number): number
	if RoadService.getLaneOffset then
		return RoadService.getLaneOffset(x, z)
	end
	return TrafficConfig.LANE_OFFSET
end

local function worldOnRoad(
	key: Types.CellKey,
	nextKey: Types.CellKey?,
	previousKey: Types.CellKey?,
	progress: number,
	next2Key: Types.CellKey?
): (Vector3, number)
	local x, z = GridUtil.parseKey(key)
	local from = GridUtil.gridToWorld(x, z, RoadService.getRoadSurfaceY(x, z))
	local target = nextKey or previousKey
	if not target then
		return from, 0
	end
	local nx, nz = GridUtil.parseKey(target)
	local to = GridUtil.gridToWorld(nx, nz, RoadService.getRoadSurfaceY(nx, nz))
	local p = math.clamp(progress, 0, 1)
	local curOffset = cellLaneOffset(x, z)

	-- Smooth corner turns inside intersections while preserving lane alignment on straight segments.
	if okScaleRules and PlayerScaleRules and nextKey and p < 0.5 and previousKey then
		local px, pz = GridUtil.parseKey(previousKey)
		local inDx, inDz = x - px, z - pz
		local outDx, outDz = nx - x, nz - z
		if
			(inDx ~= outDx or inDz ~= outDz)
			and math.abs(inDx) + math.abs(inDz) == 1
			and math.abs(outDx) + math.abs(outDz) == 1
		then
			local lx, lz, yaw =
				PlayerScaleRules.sampleTurnArc(inDx, inDz, outDx, outDz, p + 0.5, curOffset, Config.GRID_SIZE)
			return from + Vector3.new(lx, 0, lz), yaw
		end
	elseif okScaleRules and PlayerScaleRules and nextKey and p >= 0.5 and next2Key then
		local n2x, n2z = GridUtil.parseKey(next2Key)
		local inDx, inDz = nx - x, nz - z
		local outDx, outDz = n2x - nx, n2z - nz
		if
			(inDx ~= outDx or inDz ~= outDz)
			and math.abs(inDx) + math.abs(inDz) == 1
			and math.abs(outDx) + math.abs(outDz) == 1
		then
			local nxtOffset = cellLaneOffset(nx, nz)
			local lx, lz, yaw =
				PlayerScaleRules.sampleTurnArc(inDx, inDz, outDx, outDz, p - 0.5, nxtOffset, Config.GRID_SIZE)
			return to + Vector3.new(lx, 0, lz), yaw
		end
	end

	local pos = if nextKey then from:Lerp(to, p) else from
	local sign = if nextKey then 1 else -1
	local dx, dz = (nx - x) * sign, (nz - z) * sign
	local right = Vector3.new(-dz, 0, dx)
	local lane = if nextKey then curOffset * (1 - p) + cellLaneOffset(nx, nz) * p else curOffset
	return pos + right * lane, math.atan2(-dx, -dz)
end

local function acquireVisual(v: VehicleRecord, forceEmergency: boolean?, visualOverride: string?): Model?
	if activeVisualCount >= visualCap and not forceEmergency and not v.emergencyIncidentId then
		return nil
	end
	local cat = visualOverride
		or v.emergencyKind
		or (if forceEmergency or v.emergencyIncidentId then "Emergency" else v.category)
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
	model:SetAttribute("BodyStyle", cat)
	model:SetAttribute("Emergency", if forceEmergency or v.emergencyIncidentId then true else nil)
	model:SetAttribute("IncidentId", v.emergencyIncidentId)
	model:SetAttribute("RiderCitizenId", nil)
	if ReleaseConfig.ENABLE_VEHICLE_VISUALS and VehicleVisualKit.applyPaint then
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
	model:SetAttribute("RiderCitizenId", nil)
	v.model = nil
	v.visualWheelAngle = nil
	v.visualYaw = nil
	v.steerAngle = nil
	v.bodyPitch = nil
	v.bodyRoll = nil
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

local function updateVisual(v: VehicleRecord, interpSeconds: number?, frameDt: number?)
	if not v.model or not v.model.PrimaryPart then
		return
	end
	local cur = v.route[v.routeIndex]
	local nxt = v.route[v.routeIndex + 1]
	local renderProg = v.progress
	if v.status == "Moving" and nxt and interpSeconds and interpSeconds > 0 then
		renderProg = math.min(0.999, v.progress + (v.speed * interpSeconds) / Config.GRID_SIZE)
	end
	local pos, yaw = worldOnRoad(cur, nxt, v.route[v.routeIndex - 1], renderProg, v.route[v.routeIndex + 2])
	local clearance = if VehicleVisualKit.groundClearance
		then VehicleVisualKit.groundClearance(v.model.PrimaryPart.Size)
		else v.model.PrimaryPart.Size.Y / 2
	pos += Vector3.new(0, clearance, 0)

	local bodyStyle = v.visualCategory or v.category
	local dtVis = math.clamp(frameDt or (1 / TrafficConfig.VEHICLE_STEP_HZ), 1 / 120, 0.25)
	local targetSteer, targetPitch, targetRoll = 0, 0, 0
	if v.visualYaw ~= nil and v.status == "Moving" and okKinRules and VehicleKinematicsRules then
		targetSteer, targetPitch, targetRoll = VehicleKinematicsRules.computeMotionDynamics(
			v.visualYaw,
			yaw,
			dtVis,
			v.speed,
			v.accelSigned or 0,
			bodyStyle
		)
	elseif v.isBraking then
		targetPitch = -0.012
	end
	v.visualYaw = yaw
	local blend = math.clamp(dtVis * 12, 0.15, 1)
	local steer = (v.steerAngle or 0) + (targetSteer - (v.steerAngle or 0)) * blend
	local pitch = (v.bodyPitch or 0) + (targetPitch - (v.bodyPitch or 0)) * blend
	local roll = (v.bodyRoll or 0) + (targetRoll - (v.bodyRoll or 0)) * blend
	v.steerAngle = steer
	v.bodyPitch = pitch
	v.bodyRoll = roll

	local cf = CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, roll)
	local night: boolean? = nil
	local wheelAngle: number? = nil
	if ReleaseConfig.ENABLE_VEHICLE_VISUALS then
		night = EnvironmentService.isNight()
		wheelAngle = v.visualWheelAngle or 0
		if v.status ~= "Waiting" and v.status ~= "Dwell" and not lowDetailVisuals and v.visualWheelAngle ~= nil then
			local distance = (cf.Position - v.model:GetPivot().Position).Magnitude
			local radius = v.model.PrimaryPart.Size.X * 0.135
			wheelAngle = (wheelAngle - distance / radius) % (2 * math.pi)
		end
		v.visualWheelAngle = wheelAngle
	end
	v.model:PivotTo(cf)
	local turnSignal = 0
	if okKinRules and VehicleKinematicsRules and VehicleKinematicsRules.computeTurnSignal then
		local prevKey = v.route[v.routeIndex - 1]
		local afterKey = v.route[v.routeIndex + 2]
		if prevKey and cur and nxt and renderProg < 0.5 then
			local px, pz = GridUtil.parseKey(prevKey)
			local cx, cz = GridUtil.parseKey(cur)
			local nx, nz = GridUtil.parseKey(nxt)
			turnSignal = VehicleKinematicsRules.computeTurnSignal(cx - px, cz - pz, nx - cx, nz - cz)
		elseif cur and nxt and afterKey and renderProg >= 0.45 then
			local cx, cz = GridUtil.parseKey(cur)
			local nx, nz = GridUtil.parseKey(nxt)
			local ax, az = GridUtil.parseKey(afterKey)
			turnSignal = VehicleKinematicsRules.computeTurnSignal(nx - cx, nz - cz, ax - nx, az - nz)
		end
	end
	if VehicleVisualKit.layoutAnchored then
		VehicleVisualKit.layoutAnchored(
			v.model,
			cf,
			v.isBraking == true or v.status == "Waiting" or v.status == "Dwell",
			lowDetailVisuals,
			night,
			wheelAngle,
			steer,
			os.clock(),
			turnSignal
		)
	end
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
	if
		ReleaseConfig.ENABLE_STREETS_PILOT
		and not failed
		and v.spawnTime >= waitSampleStart
		and v.junctionWait
		and v.junctionWait > 0
	then
		table.insert(waitSamples, v.junctionWait)
		if #waitSamples > 32 then
			table.remove(waitSamples, 1)
		end
	end
	local callbacks = tripObservers[v.id]
	tripObservers[v.id] = nil
	if callbacks then
		for _, callback in callbacks do
			callback(not failed and v.routeIndex >= #v.route)
		end
	end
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
		localFreightAccess: ((Types.CellKey, Types.CellKey) -> boolean)?,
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
		speed = math.min(TrafficConfig.DEFAULT_SPEED_LIMIT * 0.45, 13),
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
		localFreightAccess = if opts then opts.localFreightAccess else nil,
	}
	local visualCat = if cat == "Car" and (nextId % 2 == 0) then "Compact" else cat
	v.model = acquireVisual(v, false, visualCat)
	occupy(startKey, id)
	updateVisual(v)
	vehicles[id] = v
	return id
end

local function sameLaneGapStuds(v: VehicleRecord, cur: Types.CellKey, nxt: Types.CellKey, segLen: number): number
	local bestGap = math.huge
	local myLen = if VehicleVisualKit.bodySize then VehicleVisualKit.bodySize(v.visualCategory or v.category).Z else 8.2
	for id, other in vehicles do
		if id ~= v.id then
			local oCur = other.route[other.routeIndex]
			local oNxt = other.route[other.routeIndex + 1]
			local centerDist: number? = nil
			if oCur == cur and oNxt == nxt and other.progress > v.progress then
				centerDist = (other.progress - v.progress) * segLen
			elseif oCur == nxt and oNxt ~= cur then
				centerDist = (1 - v.progress + other.progress) * segLen
			end
			if centerDist then
				local oLen = if VehicleVisualKit.bodySize
					then VehicleVisualKit.bodySize(other.visualCategory or other.category).Z
					else 8.2
				local freeGap = centerDist - (myLen + oLen) * 0.5 - 2.4
				if freeGap < bestGap then
					bestGap = freeGap
				end
			end
		end
	end
	return bestGap
end

local function isCornerTransition(
	prevKey: Types.CellKey?,
	curKey: Types.CellKey,
	nxtKey: Types.CellKey?,
	n2Key: Types.CellKey?
): boolean
	if prevKey and nxtKey then
		local px, pz = GridUtil.parseKey(prevKey)
		local cx, cz = GridUtil.parseKey(curKey)
		local nx, nz = GridUtil.parseKey(nxtKey)
		if cx - px ~= nx - cx or cz - pz ~= nz - cz then
			return true
		end
	end
	if nxtKey and n2Key then
		local cx, cz = GridUtil.parseKey(curKey)
		local nx, nz = GridUtil.parseKey(nxtKey)
		local n2x, n2z = GridUtil.parseKey(n2Key)
		if nx - cx ~= n2x - nx or nz - cz ~= n2z - nz then
			return true
		end
	end
	return false
end

-- Vans keep their district delivery-hour rules. Only heavy through trucks
-- divert, and a business can still receive its own delivery on the last cell.
local function freightAllowed(key: Types.CellKey): boolean
	local DistrictService = require(script.Parent.DistrictService)
	local districtId = DistrictService.getDistrictIdAtKey(key)
	local district = if districtId then DistrictService.getDistrict(districtId) else nil
	local districtBan = district ~= nil and district.policies.HeavyTrafficBan == true
	local cityBan = require(script.Parent.EconomicPolicyService).isPolicyActive("heavy_traffic_ban")
	if not cityBan and not districtBan then
		return true
	end
	local x, z = GridUtil.parseKey(key)
	return require(ReplicatedStorage.Shared.CityDevelopmentRules).freightAllowed(
		RoadService.getRoadType(x, z),
		cityBan,
		districtBan
	)
end

local function stepVehicle(v: VehicleRecord, dt: number)
	if v.status == "Done" then
		destroyVehicle(v, false)
		return
	end

	if v.status == "Dwell" then
		v.speed = 0
		v.accelSigned = 0
		v.isBraking = true
		if v.trafficWait == "Stop sign" then
			v.junctionWait = (v.junctionWait or 0) + dt
		end
		v.dwellRemaining -= dt
		if v.dwellRemaining <= 0 then
			v.status = "Moving"
			v.isBraking = false
		else
			return
		end
	end

	local cur = v.route[v.routeIndex]
	local nxt = v.route[v.routeIndex + 1]
	if not nxt then
		-- Arrived
		v.speed = 0
		v.accelSigned = 0
		v.isBraking = true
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
			updateVisual(v, 0, dt)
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
	local access = v.localFreightAccess
	local approach = v.route[v.routeIndex - 1]
	local turnRestricted = ReleaseConfig.ENABLE_JUNCTION_RULES and not RoadNetworkService.canTurn(approach, cur, nxt)
	local freightLinkClosed = access ~= nil and not table.find(RoadNetworkService.getNeighbors(cur), nxt)
	local truck = v.category == "Truck"
	local truckRestricted = truck and nxt ~= v.destinationKey and not freightAllowed(nxt)
	if
		not RoadService.hasRoad(cx, cz)
		or not RoadService.hasRoad(nx, nz)
		or freightLinkClosed
		or turnRestricted
		or truckRestricted
	then
		local destKey = v.destinationKey
		local dx, dz = GridUtil.parseKey(destKey)
		local reroutes = v.boundedReroutes or 0
		local bounded = access ~= nil or turnRestricted == true or truck
		local alt = if not bounded or reroutes < 3
			then RoadNetworkService.findPath(cx, cz, dx, dz, approach, if truck then freightAllowed else nil)
			else nil
		if alt and #alt >= 2 and RoadService.hasRoad(cx, cz) then
			if turnRestricted then
				turnDetours += 1
			end
			if bounded then
				v.boundedReroutes = reroutes + 1
			end
			RoadNetworkService.releaseReservation(nxt, v.id)
			if approach then
				table.insert(alt, 1, approach)
			end
			v.route = alt
			v.routeIndex = if approach then 2 else 1
			v.progress = 0
			v.trafficWait = nil
			v._stopCleared = nil
			v.status = "Moving"
			updateVisual(v, 0, dt)
			return
		end
		if turnRestricted then
			turnFailures += 1
		end
		destroyVehicle(v, true)
		return
	end

	-- Waiting / kinematic stop-line braking for next cell capacity, intersections, & traffic control
	local segLen = Config.GRID_SIZE
	local bodyStyle = v.visualCategory or v.category
	local prof = if okKinRules and VehicleKinematicsRules
		then VehicleKinematicsRules.profileFor(bodyStyle)
		else { accel = 24, brake = 44, cornerFactor = 0.65, maxSteerRad = 0.40 }
	local distToStopLine = math.max(0, (0.85 - v.progress) * segLen)
	local approachBlocked = false

	v.trafficWait = nil
	if access and not access(cur, nxt) then
		v.status = "Waiting"
		v.speed = 0
		v.accelSigned = 0
		v.isBraking = true
		updateVisual(v, 0, dt)
		return
	end

	local okTC, TrafficControlService = pcall(function()
		return require(script.Parent.TrafficControlService)
	end)
	local signalRed = okTC and TrafficControlService and not TrafficControlService.canProceed(nx, nz, cx, cz)
	local stopSignDwell = if okTC and TrafficControlService then TrafficControlService.getStopDwell(nx, nz) else 0
	local needStopSign = stopSignDwell > 0 and v.dwellRemaining <= 0 and not v._stopCleared

	if v.progress >= 0.85 then
		if signalRed then
			v.trafficWait = "Red signal"
			v.junctionWait = (v.junctionWait or 0) + dt
			v.status = "Waiting"
			v.speed = 0
			v.accelSigned = 0
			v.isBraking = true
			updateVisual(v, 0, dt)
			return
		end
		if needStopSign then
			v.status = "Dwell"
			v.dwellRemaining = stopSignDwell
			v.trafficWait = "Stop sign"
			v._stopCleared = true
			v.speed = 0
			v.accelSigned = 0
			v.isBraking = true
			updateVisual(v, 0, dt)
			return
		end
		if not RoadNetworkService.canEnter(nxt, v.id) then
			v.trafficWait = if RoadNetworkService.hasCapacity(nxt) then "Junction occupied" else "Downstream full"
			if v.trafficWait == "Junction occupied" then
				v.junctionWait = (v.junctionWait or 0) + dt
			end
			v.status = "Waiting"
			v.speed = 0
			v.accelSigned = 0
			v.isBraking = true
			updateVisual(v, 0, dt)
			return
		end
	else
		v._stopCleared = nil
		if v.progress >= 0.2 and (signalRed or needStopSign or not RoadNetworkService.canEnter(nxt, v.id)) then
			approachBlocked = true
		end
	end

	local m = RoadNetworkService.getMetrics(cur)
	local speedLimit = if RoadService.getSpeedLimit
		then RoadService.getSpeedLimit(cx, cz)
		else TrafficConfig.DEFAULT_SPEED_LIMIT
	local desiredSpeed = if m then m.avgSpeed else speedLimit
	-- Smoothly decelerate into intersections / 90-degree corners
	local turningNow = isCornerTransition(approach, cur, nxt, v.route[v.routeIndex + 2])
	if turningNow and okKinRules and VehicleKinematicsRules and VehicleKinematicsRules.turnSpeedLimit then
		desiredSpeed = VehicleKinematicsRules.turnSpeedLimit(desiredSpeed, bodyStyle, true)
	elseif turningNow then
		desiredSpeed *= prof.cornerFactor
	elseif RoadNetworkService.getDegree(cur) >= 3 or RoadNetworkService.getDegree(nxt) >= 3 then
		desiredSpeed *= 0.72
	end
	local weatherMult = 1
	local okEnv, envSvc = pcall(function()
		return require(script.Parent.EnvironmentService)
	end)
	if okEnv and envSvc and envSvc.getRoadSpeedMult then
		weatherMult = envSvc.getRoadSpeedMult()
	end
	desiredSpeed *= (v.speedMult or 1) * weatherMult

	if approachBlocked then
		desiredSpeed = if okKinRules and VehicleKinematicsRules
			then VehicleKinematicsRules.computeStoppingTarget(desiredSpeed, distToStopLine, prof.brake)
			else math.min(desiredSpeed, math.sqrt(math.max(0, 2 * prof.brake * distToStopLine)))
	end
	local headwayGap = sameLaneGapStuds(v, cur, nxt, segLen)
	if headwayGap < math.huge then
		desiredSpeed = if okKinRules and VehicleKinematicsRules
			then VehicleKinematicsRules.computeStoppingTarget(desiredSpeed, headwayGap, prof.brake)
			else math.min(desiredSpeed, math.sqrt(math.max(0, 2 * prof.brake * math.max(0, headwayGap))))
	end

	local nextSpeed, isBraking, accelSigned
	if okKinRules and VehicleKinematicsRules then
		nextSpeed, isBraking, accelSigned = VehicleKinematicsRules.stepSpeed(v.speed, desiredSpeed, dt, bodyStyle)
	else
		nextSpeed = desiredSpeed
		isBraking = desiredSpeed <= 0.25
		accelSigned = 0
	end
	v.speed = nextSpeed
	v.accelSigned = accelSigned
	v.isBraking = isBraking
	v.status = if nextSpeed <= 0.15 and desiredSpeed <= 0.15 then "Waiting" else "Moving"

	local delta = (v.speed * dt) / segLen
	v.progress += delta

	if v.progress >= 1 then
		vacate(cur, v.id)
		v.routeIndex += 1
		v.progress = math.clamp(v.progress - 1, 0, 0.98)
		occupy(nxt, v.id)
		-- Bus dwell at stops — TransitService sets dwell via callback flag/attribute
		if v.isBus and (v.dwellNext or (v.model and v.model:GetAttribute("DwellNext") == true)) then
			v.dwellRemaining = TrafficConfig.BUS_DWELL_SECONDS
			v.status = "Dwell"
			v.speed = 0
			v.isBraking = true
			v.dwellNext = false
			if v.model then
				v.model:SetAttribute("DwellNext", false)
			end
		end
	end

	updateVisual(v, 0, dt)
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
	local path = RoadNetworkService.findPath(ox, oz, dx, dz, nil, if kind == "freight" then freightAllowed else nil)
	if not path or #path < 2 then
		failedTrips += 1
		return false
	end
	local id = TrafficSimulationService.spawnVehicle(path, kind)
	return id ~= nil
end

function TrafficSimulationService.generateTrips(
	agg: Types.CityAggregates,
	transitServedHint: number?,
	transitReduction: number?
)
	pathfindBudget = TrafficConfig.MAX_PATHFINDS_PER_TICK
	if countVehicles() >= TrafficConfig.MAX_ACTIVE_VEHICLES then
		return
	end

	local dests = collectDestinations()
	local pop = agg.population
	local comJobs = agg.commercialJobsFilled
	local indJobs = agg.industrialJobsFilled

	local reduction = 0
	if transitReduction then
		reduction = math.clamp(transitReduction, 0, 0.5)
	elseif transitServedHint and transitServedHint > 0 then
		reduction = math.min(0.5, transitServedHint * TrafficConfig.TRANSIT_DEMAND_REDUCTION / math.max(pop, 1))
	end
	local freightRelief = 0
	local okRailSim, RailSimulationService = pcall(function()
		return require(script.Parent.RailSimulationService)
	end)
	if okRailSim and RailSimulationService and RailSimulationService.getFreightRelief then
		freightRelief = math.clamp(RailSimulationService.getFreightRelief(), 0, 0.4)
	end

	local want = math.floor(
		(pop / 100) * TrafficConfig.TRIPS_PER_100_RESIDENTS * (1 - reduction)
			+ (comJobs / 100) * TrafficConfig.TRIPS_PER_100_COM_JOBS
			+ (indJobs / 100) * TrafficConfig.TRIPS_PER_100_IND_JOBS * (1 - freightRelief)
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
		elseif #dests.industrial > 0 and #dests.commercial > 0 and math.random() >= freightRelief then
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
		if v.localFreightAccess and v.route[v.routeIndex] ~= key then
			-- Let freight try its remaining route against the updated road graph.
			continue
		end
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

-- Count vehicles that are actually held at each junction, once per snapshot.
function TrafficSimulationService.junctionQueues(): { [string]: number }
	local queues: { [string]: number } = {}
	for _, vehicle in vehicles do
		if vehicle.trafficWait then
			local current = vehicle.route[vehicle.routeIndex]
			local ahead = vehicle.route[vehicle.routeIndex + 1]
			local key = if current
					and vehicle.trafficWait == "Downstream full"
					and RoadNetworkService.isIntersection(current)
				then current
				else ahead
			if key and RoadNetworkService.isIntersection(key) then
				queues[key] = (queues[key] or 0) + 1
			end
		end
	end
	return queues
end

function TrafficSimulationService.getStreetQueues(x: number?, z: number?): ({ string }, number, number)
	local counts: { [string]: number } = {}
	local waiting = 0
	for _, vehicle in vehicles do
		local reason = vehicle.trafficWait
		local nextKey = vehicle.route[vehicle.routeIndex + 1]
		local current = vehicle.route[vehicle.routeIndex]
		if reason and nextKey and current then
			local nx, nz = GridUtil.parseKey(nextKey)
			local cx, cz = GridUtil.parseKey(current)
			local entering = (not x or nx == x) and (not z or nz == z)
			local leaving = reason == "Downstream full"
				and x == cx
				and z == cz
				and RoadNetworkService.isIntersection(current)
			if entering or leaving then
				waiting += 1
				local label = if leaving
					then string.format("Exit to (%d, %d) · %s", nx, nz, reason)
					else string.format(
						"(%d, %d) %s · %s",
						nx,
						nz,
						StreetPlanningRules.approach(nx, nz, cx, cz),
						reason
					)
				counts[label] = (counts[label] or 0) + 1
			end
		end
	end
	local labels = {}
	for label in counts do
		table.insert(labels, label)
	end
	table.sort(labels, function(a, b)
		return if counts[a] == counts[b] then a < b else counts[a] > counts[b]
	end)
	for index, label in labels do
		labels[index] = tostring(counts[label]) .. " waiting · " .. label
	end
	local seconds = 0
	for _, sample in waitSamples do
		seconds += sample
	end
	return { table.unpack(labels, 1, math.min(#labels, 5)) },
		waiting,
		if #waitSamples > 0 then seconds / #waitSamples else 0
end

function TrafficSimulationService.resetStreetWaitSamples()
	table.clear(waitSamples)
	waitSampleStart = os.clock()
	turnDetours, turnFailures = 0, 0
end

function TrafficSimulationService.getTurnOutcomes(): (number, number)
	return turnDetours, turnFailures
end

function TrafficSimulationService.getVehicle(id: string): VehicleRecord?
	return vehicles[id]
end

function TrafficSimulationService.setBusDwellFlag(vehicleId: string)
	local vehicle = vehicles[vehicleId]
	if vehicle and vehicle.isBus and vehicle.routeIndex == 1 then
		vehicle.status = "Dwell"
		vehicle.dwellRemaining = TrafficConfig.BUS_DWELL_SECONDS
	end
end

function TrafficSimulationService.watchCitizenVehicle(vehicleId: string, callback: (boolean) -> ()): boolean
	if not vehicles[vehicleId] then
		return false
	end
	local callbacks = tripObservers[vehicleId]
	if not callbacks then
		callbacks = {}
		tripObservers[vehicleId] = callbacks
	end
	if #callbacks >= 4 then
		return false
	end
	table.insert(callbacks, callback)
	return true
end

function TrafficSimulationService.getCitizenVehiclePosition(vehicleId: string): Vector3?
	local v = vehicles[vehicleId]
	if not v then
		return nil
	end
	local pos, yaw = worldOnRoad(
		v.route[v.routeIndex],
		v.route[v.routeIndex + 1],
		v.route[v.routeIndex - 1],
		v.progress,
		v.route[v.routeIndex + 2]
	)
	return (CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * CFrame.new(-1, 0, -2)).Position
end

function TrafficSimulationService.setCitizenRider(vehicleId: string, citizenId: string?)
	local v = vehicles[vehicleId]
	if v and v.model then
		v.model:SetAttribute("RiderCitizenId", citizenId)
	end
end

function TrafficSimulationService.spawnEmergency(
	path: { Types.CellKey },
	hint: string,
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
	local emergencyKind = if hint == "fire"
		then "FireTruck"
		elseif hint == "police" then "Police"
		elseif hint == "ambulance" then "Ambulance"
		else "Emergency"
	v.color = color
	v.emergencyIncidentId = incidentId
	v.emergencyKind = emergencyKind
	v.speedMult = if emergencyKind == "FireTruck"
		then 1.30
		elseif emergencyKind == "Police" then 1.48
		elseif emergencyKind == "Ambulance" then 1.38
		else 1.35
	if v.model then
		releaseVisual(v)
	end
	v.model = acquireVisual(v, true, emergencyKind)
	updateVisual(v, 0)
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
		-- Cap catch-up to avoid spiral while interpolating visuals every frame
		local guard = 0
		while accumulator >= step and guard < 4 do
			accumulator -= step
			stepAll(step)
			guard += 1
		end
		if accumulator > step * 3 then
			accumulator = 0
		end
		for _, v in vehicles do
			if v.model then
				updateVisual(v, accumulator, dt)
			end
		end
	end)

	Log.debug("[TrafficSimulationService] Ready (centralized vehicles)")
end

function TrafficSimulationService.shutdown()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	running = false
	paused = true
	for _id, v in vehicles do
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
	table.clear(waitSamples)
	turnDetours, turnFailures = 0, 0
end

return TrafficSimulationService
