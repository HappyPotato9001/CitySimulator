--!strict
--[[
	Phase 6F / 11 — limited visible pedestrian agents (presentation only).
	Does NOT drive population, economy, or employment.
	Destination-aware hops between home / work / shop / transit / recreation cells.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local CityTripRules = require(ReplicatedStorage.Shared.CityTripRules)
local okRoutineRules, CitizenRoutineRules = pcall(function()
	return require(ReplicatedStorage.Shared.CitizenRoutineRules)
end)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local RoadService = require(script.Parent.RoadService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local RailSimulationService = require(script.Parent.RailSimulationService)
local BuildingService = require(script.Parent.BuildingService)

local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local CitizenPresentationService = {}

type Dest = { x: number, z: number, purpose: string, label: string? }

local qualityCapOverride: number? = nil
local lowQualityMode = false
local moveAccum = 0
local cachedDests: { Dest } = {}
local destDirty = true
local lastDestRebuild = 0

type RailLeg = { trainId: string, origin: number, destination: Types.CellKey, stage: "Waiting" | "Boarding" | "Riding" }
type JourneyLeg = {
	kind: "Walk" | "Drive" | "Bus" | "Train",
	points: { Vector3 }?,
	path: { Types.CellKey }?,
	service: string?,
	start: number?,
	parkingKey: string?,
	boardPoint: Vector3?,
	alightPoint: Vector3?,
	expectedWait: number?,
}
type ReplanRequest = { reason: string, parkingKey: string?, service: string?, skipDrive: boolean? }
type Journey = {
	legs: { JourneyLeg },
	index: number,
	reason: string,
	status: string,
	destination: string?,
	vehicle: string?,
	result: boolean?,
	boarded: boolean?,
	finished: boolean?,
	parkingOwner: string?,
	parkingRetry: boolean?,
	pendingReplan: ReplanRequest?,
	excludedServices: { [string]: boolean }?,
	waitSeconds: number?,
	mode: CityTripRules.Mode?,
	started: number?,
	pausedSeconds: number?,
	origin: Types.CellKey?,
	goal: Types.CellKey?,
	phase: string?,
	dwellUntil: number?,
	homeCell: { x: number, z: number }?,
	destCell: { x: number, z: number }?,
	homeRoad: Types.CellKey?,
	destRoad: Types.CellKey?,
	homeFrontage: Vector3?,
	destFrontage: Vector3?,
	parkedKey: string?,
	parkedAccess: Types.CellKey?,
}
type TripChoice = { estimate: CityTripRules.Estimate, legs: { JourneyLeg } }
type PedRecord = {
	journey: Journey?,
	id: string,
	part: Part,
	waypoints: { Vector3 },
	rail: RailLeg?,
	stride: number,
	from: Vector3,
	to: Vector3,
	t: number,
	speed: number,
	aliveUntil: number,
	inUse: boolean,
	purpose: string,
	mood: number, -- 0–100 presentation score derived from city happiness snapshot
	displayName: string,
}

local FIRST_NAMES = {
	"Alex",
	"Jordan",
	"Sam",
	"Casey",
	"Riley",
	"Morgan",
	"Taylor",
	"Quinn",
	"Avery",
	"Jamie",
	"Cameron",
	"Reese",
	"Parker",
	"Drew",
	"Skyler",
}

local pool: { PedRecord } = {}
local activeCount = 0
local nextId = 1
local connection: RBXScriptConnection? = nil
local pausedAt: number? = nil
local lastSpawnClock = 0
local cityMood = 55
local railRides: { [string]: RailSimulationService.CitizenRailRide } = {}
local railPoll = 0
local roadRevision = 0
type BusLeg = {
	id: string,
	first: Types.CellKey,
	last: Types.CellKey,
	seconds: number,
	wait: number,
	scheduledWait: number?,
	departure: string?,
	boardPoint: Vector3?,
	alightPoint: Vector3?,
}
local busLegs: { BusLeg } = {}
local parkingSequence = 0
local tripSamples: { { mode: string, seconds: number } } = {}
local streetSampleStart = 0
local completedRailTrips: { [string]: number } = {}

local function livingRoutinesEnabled(): boolean
	return ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT == true
		and ReleaseConfig.ENABLE_LIVING_NEIGHBORHOODS == true
		and okRoutineRules
		and CitizenRoutineRules ~= nil
end

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(SimulationConfig.FOLDER_PEDESTRIANS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = SimulationConfig.FOLDER_PEDESTRIANS
	f.Parent = city
	return f
end

local function roadPoint(x: number, z: number): Vector3?
	return RoadService.getPedestrianSurface(x, z)
end

local function syncAttributes(ped: PedRecord)
	ped.part:SetAttribute("CitizenId", ped.id)
	ped.part:SetAttribute("Purpose", ped.purpose)
	ped.part:SetAttribute("Mood", math.floor(ped.mood + 0.5))
	ped.part:SetAttribute("DisplayName", ped.displayName)
	ped.part:SetAttribute("Inspectable", true)
end

local function poseFigure(part: BasePart, pose: CFrame, stride: number?)
	part.CFrame = pose
	local figScale = (part.Size.X / PlayerScaleRules.CITIZEN_WIDTH) * PlayerScaleRules.PLAYER_CHARACTER_SCALE
	local bodyBottom = -part.Size.Y / 2
	local gait = if stride then math.sin(stride) * 0.5 else 0
	for _, child in part:GetChildren() do
		if not child:IsA("BasePart") then
			continue
		end
		if child.Name == "Head" then
			child.CFrame = pose * CFrame.new(0, (part.Size.Y + child.Size.Y) / 2, 0)
		elseif child.Name == "Jacket" then
			child.CFrame = pose * CFrame.new(0, bodyBottom + 3.0 * figScale, 0)
		else
			local side = if string.sub(child.Name, -1) == "L" then -1 else 1
			local arm = string.sub(child.Name, 1, 3) == "Arm"
			local swing = gait * side * (if arm then -1 else 1)
			child.CFrame = pose
				* CFrame.new(
					(if arm then 0.92 else 0.36) * figScale * side,
					bodyBottom + (if arm then 3.35 else 1.98) * figScale,
					0
				)
				* CFrame.Angles(swing, 0, 0)
				* CFrame.new(0, -child.Size.Y / 2, 0)
		end
	end
end

local function showFigure(part: BasePart, visible: boolean, inspectable: boolean)
	part.Transparency = 1
	part.CanQuery = inspectable
	for _, child in part:GetChildren() do
		if child:IsA("BasePart") then
			child.Transparency = if visible then 0 else 1
		end
	end
end

local function createFigure(parent: Instance, scale: number, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "Citizen"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true -- allow citizen inspect raycasts
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = Vector3.new(
		SimulationConfig.PEDESTRIAN_SIZE.X * scale,
		SimulationConfig.PEDESTRIAN_SIZE.Y * scale,
		SimulationConfig.PEDESTRIAN_SIZE.Z * scale
	)
	part.Parent = parent

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.CanCollide = false
	head.CanQuery = false
	head.CastShadow = false
	head.Shape = Enum.PartType.Ball
	head.Material = Enum.Material.SmoothPlastic
	head.Color = Color3.fromRGB(220, 185, 155)
	head.Size = Vector3.one * PlayerScaleRules.CITIZEN_HEAD_HEIGHT * scale
	head.Parent = part

	local torso = Instance.new("Part")
	local limbScale = scale * PlayerScaleRules.PLAYER_CHARACTER_SCALE
	torso.Size = Vector3.new(1.37, 2.1, 0.83) * limbScale
	torso.Anchored = true
	torso.CanCollide = false
	torso.CanTouch = false
	torso.CanQuery = false
	torso.Color = color
	-- The torso is attached at the body reference point, above the legs.
	torso.Name = "Jacket"
	torso.Parent = part
	for _, side in { "L", "R" } do
		for _, kind in { "Arm", "Leg" } do
			local limb = Instance.new("Part")
			limb.Name = kind .. side
			limb.Size = (if kind == "Arm" then Vector3.new(0.43, 1.8, 0.51) else Vector3.new(0.64, 1.98, 0.68))
				* limbScale
			limb.Anchored = true
			limb.CanCollide = false
			limb.CanTouch = false
			limb.CanQuery = false
			limb.Color = if kind == "Arm" then color else Color3.fromRGB(43, 47, 57)
			limb.Parent = part
		end
	end
	part.Transparency = 1
	part.CanTouch = false

	return part
end

function CitizenPresentationService.addInteriorFigure(parent: Instance, position: Vector3)
	local figure = createFigure(parent, 1, Color3.fromRGB(76, 109, 133))
	figure.Name = "Interior citizen"
	showFigure(figure, true, false)
	poseFigure(figure, CFrame.new(position), nil)
end

local function acquire(): PedRecord?
	for _, ped in pool do
		if not ped.inUse then
			return ped
		end
	end
	if #pool >= SimulationConfig.PEDESTRIAN_MAX_ACTIVE then
		return nil
	end
	local hues = {
		Color3.fromRGB(70, 110, 180),
		Color3.fromRGB(180, 90, 90),
		Color3.fromRGB(60, 140, 90),
		Color3.fromRGB(160, 130, 70),
		Color3.fromRGB(120, 90, 150),
		Color3.fromRGB(50, 50, 55),
		Color3.fromRGB(200, 180, 140),
	}
	local scale = 0.9 + ((nextId % 5) * 0.04)
	local part = createFigure(folder(), scale, hues[(nextId % #hues) + 1])
	showFigure(part, false, false)

	local ped: PedRecord = {
		id = string.format("p%d", nextId),
		part = part,
		waypoints = {},
		rail = nil,
		stride = 0,
		from = Vector3.zero,
		to = Vector3.zero,
		t = 0,
		speed = SimulationConfig.PEDESTRIAN_SPEED * (0.85 + (nextId % 4) * 0.08),
		aliveUntil = 0,
		inUse = false,
		purpose = "Home",
		mood = cityMood,
		displayName = FIRST_NAMES[(nextId % #FIRST_NAMES) + 1] .. " #" .. tostring(nextId),
	}
	nextId += 1
	table.insert(pool, ped)
	return ped
end

local function release(ped: PedRecord)
	if ped.inUse then
		activeCount = math.max(0, activeCount - 1)
	end
	ped.inUse = false
	ped.rail = nil
	local journey = ped.journey
	if journey and journey.vehicle then
		local okTraffic, TrafficSimulationService = pcall(function()
			return require(script.Parent.TrafficSimulationService)
		end)
		if okTraffic and TrafficSimulationService and TrafficSimulationService.setCitizenRider then
			TrafficSimulationService.setCitizenRider(journey.vehicle, nil)
		end
	end
	if journey and journey.parkingOwner then
		if ReleaseConfig.ENABLE_STREETS_PILOT then
			local landscaping = require(script.Parent.LandscapingService)
			landscaping.releaseParking(journey.parkingOwner, journey.status == "Arrived")
		end
	end
	ped.journey = nil
	table.clear(ped.waypoints)
	showFigure(ped.part, false, false)
end

function CitizenPresentationService.markDestinationsDirty()
	destDirty = true
end

local function collectDestinations(): { Dest }
	local now = os.clock()
	if not destDirty and (now - lastDestRebuild) < 2.0 then
		return cachedDests
	end
	destDirty = false
	lastDestRebuild = now
	local dests: { Dest } = {}
	for _, b in BuildingService.getBuildings() do
		if b.operational and b.occupied > 0 then
			local purpose = "Recreation"
			if b.zoneType == "Residential" then
				purpose = "Home"
			elseif b.zoneType == "Commercial" then
				purpose = if b.level >= 3 then "Work" else "Shop"
			elseif b.zoneType == "Industrial" then
				purpose = "Work"
			end
			local label = if purpose == "Work" then "Workplace" else nil
			table.insert(dests, { x = b.x, z = b.z, purpose = purpose, label = label })
		end
	end
	if livingRoutinesEnabled() then
		local okServices, publicServices = pcall(function()
			return require(script.Parent.PublicServiceService)
		end)
		if okServices then
			local civicDefs = require(ReplicatedStorage.Shared.ServiceConfig).CIVIC
			for _, civic in publicServices.getCivics() do
				local def = civicDefs[civic.kind]
				if civic.operational and def and def.category == "Education" then
					table.insert(dests, { x = civic.x, z = civic.z, purpose = "School", label = def.displayName })
				end
			end
		end
		local okTourism, tourism = pcall(function()
			return require(script.Parent.TourismService)
		end)
		if okTourism then
			for _, stop in tourism.getRecreationStops() do
				table.insert(dests, { x = stop.x, z = stop.z, purpose = "Recreation", label = stop.label })
			end
		end
	end
	-- Transit / sidewalk activity from roads (sparse)
	local roads = RoadService.getAllRoadCells()
	if #roads > 0 then
		local step = math.max(1, math.floor(#roads / 40))
		for i = 1, #roads, step do
			local c = roads[i]
			table.insert(dests, { x = c.x, z = c.z, purpose = "Transit" })
		end
	end
	cachedDests = dests
	return dests
end

local function routineWeights(): { [string]: number }
	local phase = 0.35
	local okE, EnvironmentService = pcall(function()
		return require(script.Parent.EnvironmentService)
	end)
	if okE and EnvironmentService and EnvironmentService.getDayPhase then
		phase = EnvironmentService.getDayPhase()
	end
	local tableWeights = SimulationConfig.PED_ROUTINE
	if phase >= 0.22 and phase < 0.40 then
		return tableWeights.morning
	elseif phase >= 0.40 and phase < 0.58 then
		return tableWeights.midday
	elseif phase >= 0.58 and phase < 0.78 then
		return tableWeights.evening
	end
	return tableWeights.night
end

local function pickDest(exclude: Dest?, visitOnly: boolean?): Dest?
	local dests = collectDestinations()
	if #dests == 0 then
		return nil
	end
	local weights = routineWeights()
	local total = 0
	local scored: { { d: Dest, w: number } } = {}
	for _, d in dests do
		local sameLot = exclude ~= nil and d.x == exclude.x and d.z == exclude.z
		if visitOnly and (sameLot or d.purpose == "Home" or d.purpose == "Transit") then
			continue
		end
		local w = weights[d.purpose] or (if visitOnly then 0 else 1)
		if w <= 0 then
			continue
		end
		if sameLot then
			w *= 0.15
		end
		total += w
		table.insert(scored, { d = d, w = w })
	end
	if total <= 0 then
		return if visitOnly then nil else dests[1]
	end
	local r = math.random() * total
	for _, s in scored do
		r -= s.w
		if r <= 0 then
			return s.d
		end
	end
	return scored[#scored].d
end

local function accessRoad(x: number, z: number, radius: number): Types.CellKey?
	for distance = 0, radius do
		for dx = -distance, distance do
			local dz = distance - math.abs(dx)
			for _, sign in { 1, -1 } do
				local px, pz = x + dx, z + dz * sign
				if roadPoint(px, pz) then
					return GridUtil.cellKey(px, pz)
				end
			end
		end
	end
	return nil
end

local function walkingRoute(startKey: Types.CellKey, endKey: Types.CellKey): { Vector3 }?
	local graph = RoadService.getGraph()
	local keys = { startKey }
	local previous: { [Types.CellKey]: Types.CellKey } = { [startKey] = startKey }
	local cursor = 1
	while cursor <= #keys and cursor <= 150 do
		local key = keys[cursor]
		if key == endKey then
			local route: { Vector3 } = {}
			while true do
				local x, z = GridUtil.parseKey(key)
				local point = roadPoint(x, z)
				if not point then
					return nil
				end
				table.insert(route, 1, point)
				if key == startKey then
					return route
				end
				key = previous[key]
			end
		end
		for neighbor in graph[key] or {} do
			if not previous[neighbor] then
				local x, z = GridUtil.parseKey(neighbor)
				if roadPoint(x, z) then
					previous[neighbor] = key
					table.insert(keys, neighbor)
				end
			end
		end
		cursor += 1
	end
	return nil
end

local function beginWalk(ped: PedRecord, from: Vector3, route: { Vector3 })
	ped.from = from
	ped.to = table.remove(route, 1) or from
	ped.waypoints = route
	ped.t = 0
end

local function nextWalk(ped: PedRecord): boolean
	local point = table.remove(ped.waypoints, 1)
	if not point then
		return false
	end
	ped.from = ped.to
	ped.to = point
	ped.t = 0
	return true
end

local function advanceWalk(ped: PedRecord, dt: number): boolean
	local remaining = ped.speed * math.min(dt, 0.25)
	local position = ped.from:Lerp(ped.to, ped.t)
	local heading: Vector3? = nil
	local walking = false
	for _ = 1, 12 do
		local offset = ped.to - ped.from
		local length = offset.Magnitude
		local left = length * (1 - ped.t)
		local step = math.min(remaining, left)
		if step > 0 then
			ped.t = if step >= left then 1 else ped.t + step / length
			position = ped.from:Lerp(ped.to, ped.t)
			heading = Vector3.new(offset.X, 0, offset.Z)
			ped.stride += step * 2.1
			remaining -= step
		end
		if ped.t < 1 and left > step then
			walking = true
			break
		end
		walking = nextWalk(ped)
		if not walking then
			ped.t = 1
			break
		end
	end
	if heading then
		local center = position + Vector3.new(0, ped.part.Size.Y / 2, 0)
		local pose = if heading.Magnitude > 0.01
			then CFrame.lookAlong(center, heading)
			else CFrame.new(center) * ped.part.CFrame.Rotation
		poseFigure(ped.part, pose, if walking then ped.stride else nil)
	end
	return walking
end

local function spawnLegacyPedestrian(strollHome: Dest?)
	local a = strollHome or pickDest(nil)
	local b = if strollHome then a else pickDest(a)
	if not a or not b then
		return
	end
	local from = accessRoad(a.x, a.z, 1)
	local to = accessRoad(b.x, b.z, 1)
	if not from or not to then
		return
	end
	if strollHome then
		for neighbor in RoadService.getGraph()[from] or {} do
			local x, z = GridUtil.parseKey(neighbor)
			if roadPoint(x, z) then
				to = neighbor
				break
			end
		end
	end

	local rail: RailLeg? = nil
	local route: { Vector3 }? = nil
	if not strollHome and activeCount % 3 == 1 then
		local assigned: { [string]: number } = {}
		for _, ped in pool do
			if ped.rail then
				assigned[ped.rail.trainId] = (assigned[ped.rail.trainId] or 0) + 1
			end
		end
		for trainId, ride in railRides do
			if (assigned[trainId] or 0) >= 3 then
				continue
			end
			for index, stop in { ride.first, ride.last } do
				local opposite = if index == 1 then ride.last else ride.first
				local ox, oz = GridUtil.worldToGrid(opposite.queue)
				local sx, sz = GridUtil.worldToGrid(stop.queue)
				local startDistance = math.abs(sx - a.x) + math.abs(sz - a.z)
				local destinationDistance = math.abs(ox - b.x) + math.abs(oz - b.z)
				local direct = math.abs(a.x - b.x) + math.abs(a.z - b.z)
				if startDistance + destinationDistance >= direct or destinationDistance > 12 then
					continue
				end
				local stopRoad = accessRoad(sx, sz, 4)
				if stopRoad then
					route = walkingRoute(from, stopRoad)
					if route then
						table.insert(route, stop.queue)
						rail = { trainId = trainId, stage = "Waiting", origin = index, destination = to }
						break
					end
				end
			end
			if rail then
				break
			end
		end
	end
	route = route or walkingRoute(from, to)
	if not route then
		return
	end
	if #route == 1 then
		local nx, nz = GridUtil.parseKey(from)
		local center = GridUtil.gridToWorld(nx, nz, route[1].Y)
		local axis = if math.abs(center.X - route[1].X) > math.abs(center.Z - route[1].Z)
			then Vector3.zAxis
			else Vector3.xAxis
		table.insert(route, route[1] + axis * 3)
		table.insert(route, route[1])
	elseif strollHome then
		for index = #route - 1, 1, -1 do
			table.insert(route, route[index])
		end
	end

	local ped = acquire()
	if not ped then
		return
	end
	ped.inUse = true
	ped.rail = rail
	ped.stride = 0
	ped.purpose = if rail then "Transit" elseif strollHome then "Stroll" else b.purpose
	ped.mood = math.clamp(cityMood + (math.random() - 0.5) * 20, 10, 100)
	ped.aliveUntil = os.clock() + (if rail then 240 else SimulationConfig.PEDESTRIAN_LIFETIME_SECONDS)
	local departure = table.remove(route, 1) :: Vector3
	beginWalk(ped, departure, route)
	poseFigure(ped.part, CFrame.new(departure + Vector3.new(0, ped.part.Size.Y / 2, 0)), nil)
	showFigure(ped.part, true, true)
	syncAttributes(ped)
	activeCount += 1
end

local function distanceOf(route: { Vector3 }): number
	local total = 0
	for index = 2, #route do
		total += (route[index] - route[index - 1]).Magnitude
	end
	return total
end

local function nearestWalkKey(point: Vector3, radius: number): Types.CellKey?
	local x, z = GridUtil.worldToGrid(point)
	return accessRoad(x, z, radius)
end

local function planJourney(
	from: Types.CellKey,
	to: Types.CellKey,
	skipDrive: boolean?,
	excludedParking: string?,
	excludedServices: { [string]: boolean }?
): (Journey?, string)
	local choices: { TripChoice } = {}
	local function add(mode: CityTripRules.Mode, travel: number, wait: number, legs: { JourneyLeg })
		table.insert(choices, { estimate = { mode = mode, travel = travel, wait = wait }, legs = legs })
	end
	local walk = walkingRoute(from, to)
	if walk then
		add("Walk", distanceOf(walk) / SimulationConfig.PEDESTRIAN_SPEED, 0, { { kind = "Walk", points = walk } })
	end
	local function offerDrive(destination: Types.CellKey, parkingKey: string?, egress: { Vector3 }?)
		local car = RoadNetworkService.findPathKeys(from, destination)
		if not car or #car <= 1 or #car > 160 then
			return
		end
		local seconds = 0
		for index = 1, #car - 1 do
			local x, z = GridUtil.parseKey(car[index])
			local stats = RoadNetworkService.getSegmentStats(x, z)
			local delay = if stats then 1 + stats.congestion / 100 else 1
			seconds += Config.GRID_SIZE * delay / math.max(8, RoadService.getSpeedLimit(x, z))
		end
		local legs: { JourneyLeg } = { { kind = "Drive", path = table.clone(car), parkingKey = parkingKey } }
		if egress and #egress > 0 then
			seconds += distanceOf(egress) / SimulationConfig.PEDESTRIAN_SPEED
			table.insert(legs, { kind = "Walk", points = egress })
		end
		add("Drive", seconds, 6, legs)
	end
	if not skipDrive then
		if ReleaseConfig.ENABLE_STREETS_PILOT then
			local landscaping = require(script.Parent.LandscapingService)
			local x, z = GridUtil.parseKey(to)
			local searched = 0
			for radius = 0, 3 do
				for dx = -radius, radius do
					for _, sign in { 1, -1 } do
						local dz = (radius - math.abs(dx)) * sign
						if dz == 0 and sign == -1 then
							continue
						end
						local px, pz = x + dx, z + dz
						local key = GridUtil.cellKey(px, pz)
						if key == excludedParking or searched >= 6 or not landscaping.availableParking(key) then
							continue
						end
						local access = if roadPoint(px, pz) then key else landscaping.getParkingAccess(px, pz)
						local egress = if access then walkingRoute(access, to) else nil
						if access and egress and #egress <= 10 then
							searched += 1
							if access ~= key then
								local surface = egress[1]
								if surface then
									local center = GridUtil.gridToWorld(px, pz, surface.Y)
									table.insert(egress, 1, center)
								end
							end
							offerDrive(access, key, egress)
						end
					end
				end
			end
		else
			offerDrive(to, nil, nil)
		end
	end
	local buses: { BusLeg } = {}
	for _, bus in busLegs do
		if not excludedServices or not excludedServices["Bus:" .. bus.id] then
			table.insert(buses, bus)
		end
	end
	local function busRide(bus: BusLeg): JourneyLeg
		return {
			kind = "Bus",
			service = bus.id,
			alightPoint = bus.alightPoint,
			expectedWait = bus.scheduledWait or bus.wait,
		}
	end
	local walkCache: { [string]: { Vector3 } | boolean } = {}
	local walkBudget = 24
	local function localWalk(a: Types.CellKey, b: Types.CellKey): { Vector3 }?
		local ax, az = GridUtil.parseKey(a)
		local bx, bz = GridUtil.parseKey(b)
		if math.abs(ax - bx) + math.abs(az - bz) > 7 then
			return nil
		end
		local key = a .. ">" .. b
		local cached = walkCache[key]
		if cached ~= nil then
			return if typeof(cached) == "table" then table.clone(cached) else nil
		end
		if walkBudget <= 0 then
			return nil
		end
		walkBudget -= 1
		local points = walkingRoute(a, b)
		walkCache[key] = if points and #points <= 12 then points else false
		return if points and #points <= 12 then table.clone(points) else nil
	end
	local busAccess: { [string]: { Vector3 } } = {}
	for _, bus in buses do
		local access = localWalk(from, bus.first)
		if not access then
			continue
		end
		busAccess[bus.id] = access
		local egress = localWalk(bus.last, to)
		if egress then
			local feeder = table.clone(access)
			if bus.boardPoint then
				table.insert(feeder, bus.boardPoint)
			end
			local egressWalk = table.clone(egress)
			if bus.alightPoint then
				table.insert(egressWalk, 1, bus.alightPoint)
			end
			add(
				"Bus",
				(distanceOf(feeder) + distanceOf(egressWalk)) / SimulationConfig.PEDESTRIAN_SPEED + bus.seconds,
				bus.wait,
				{
					{ kind = "Walk", points = feeder },
					busRide(bus),
					{ kind = "Walk", points = egressWalk },
				}
			)
		end
	end
	for trainId, ride in railRides do
		if excludedServices and excludedServices["Train:" .. trainId] then
			continue
		end
		for origin, station in { ride.first, ride.last } do
			local destination = if origin == 1 then ride.last else ride.first
			local entrance = nearestWalkKey(station.queue, 4)
			local exit = nearestWalkKey(destination.queue, 4)
			if not entrance or not exit then
				continue
			end
			local egress = localWalk(exit, to)
			local trainLeg: JourneyLeg = { kind = "Train", service = trainId, start = origin, expectedWait = ride.wait }
			local access = localWalk(from, entrance)
			local railWait = if ride.openAt == origin then 0 else ride.wait
			if access and egress then
				local accessPts = table.clone(access)
				table.insert(accessPts, station.queue)
				add(
					"Train",
					ride.seconds + (distanceOf(accessPts) + distanceOf(egress)) / SimulationConfig.PEDESTRIAN_SPEED,
					railWait,
					{
						{ kind = "Walk", points = accessPts },
						trainLeg,
						{ kind = "Walk", points = egress },
					}
				)
			end
			if egress then
				for _, bus in buses do
					local feeder = busAccess[bus.id]
					local transfer = if feeder then localWalk(bus.last, entrance) else nil
					if feeder and transfer then
						local feederPts = table.clone(feeder)
						if bus.boardPoint then
							table.insert(feederPts, bus.boardPoint)
						end
						local transferPts = table.clone(transfer)
						if bus.alightPoint then
							table.insert(transferPts, 1, bus.alightPoint)
						end
						table.insert(transferPts, station.queue)
						add(
							"Bus + train",
							bus.seconds
								+ ride.seconds
								+ (distanceOf(feederPts) + distanceOf(transferPts) + distanceOf(egress))
									/ SimulationConfig.PEDESTRIAN_SPEED,
							bus.wait + railWait,
							{
								{ kind = "Walk", points = feederPts },
								busRide(bus),
								{ kind = "Walk", points = transferPts },
								trainLeg,
								{ kind = "Walk", points = egress },
							}
						)
					end
				end
			end
			if access then
				for _, bus in buses do
					local transfer = localWalk(exit, bus.first)
					local lastMile = if transfer then localWalk(bus.last, to) else nil
					if transfer and lastMile then
						local accessPts = table.clone(access)
						table.insert(accessPts, station.queue)
						local transferPts = table.clone(transfer)
						if bus.boardPoint then
							table.insert(transferPts, bus.boardPoint)
						end
						local lastPts = table.clone(lastMile)
						if bus.alightPoint then
							table.insert(lastPts, 1, bus.alightPoint)
						end
						add(
							"Train + bus",
							ride.seconds
								+ bus.seconds
								+ (distanceOf(accessPts) + distanceOf(transferPts) + distanceOf(lastPts))
									/ SimulationConfig.PEDESTRIAN_SPEED,
							railWait + bus.wait,
							{
								{ kind = "Walk", points = accessPts },
								trainLeg,
								{ kind = "Walk", points = transferPts },
								busRide(bus),
								{ kind = "Walk", points = lastPts },
							}
						)
					end
				end
			end
		end
	end
	local estimates: { CityTripRules.Estimate } = {}
	for _, choice in choices do
		table.insert(estimates, choice.estimate)
	end
	local choice, reason = CityTripRules.best(estimates)
	if not choice then
		return nil, reason
	end
	return {
		legs = choices[choice].legs,
		index = 0,
		reason = reason,
		status = "Planning",
		mode = choices[choice].estimate.mode,
		started = os.clock(),
		origin = from,
		goal = to,
	},
		reason
end

local function appendFrontage(journey: Journey, road: Types.CellKey, frontage: Vector3?)
	if not frontage then
		return
	end
	local final = journey.legs[#journey.legs]
	if final and final.kind == "Walk" and final.points then
		final.points = table.clone(final.points)
		table.insert(final.points, frontage)
	else
		local x, z = GridUtil.parseKey(road)
		local approach = roadPoint(x, z)
		if approach then
			table.insert(journey.legs, { kind = "Walk", points = { approach, frontage } })
		end
	end
end

local function spawnOne()
	if not ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then
		spawnLegacyPedestrian()
		return
	end
	local living = livingRoutinesEnabled()
	local home: Dest? = nil
	local homes = 0
	for _, candidate in collectDestinations() do
		if candidate.purpose == "Home" then
			homes += 1
			if math.random(homes) == 1 then
				home = candidate
			end
		end
	end
	if not home then
		return
	end
	local destination = pickDest(home, living)
	if not living and (not destination or destination.purpose == "Home" or destination.purpose == "Transit") then
		for _, candidate in collectDestinations() do
			if candidate.purpose == "Shop" or candidate.purpose == "Work" then
				destination = candidate
				break
			end
		end
	end
	if not destination then
		if living then
			spawnLegacyPedestrian(home)
		end
		return
	end
	local from = accessRoad(home.x, home.z, 1)
	local to = accessRoad(destination.x, destination.z, 1)
	if not from or not to or (from == to and not living) then
		return
	end
	local hx, hz = GridUtil.parseKey(from)
	local point = roadPoint(hx, hz)
	if not point then
		return
	end
	local ped = acquire()
	if not ped then
		return
	end
	local homeFrontage: Vector3? = nil
	if living and (hx ~= home.x or hz ~= home.z) then
		local lotCenter = GridUtil.gridToWorld(home.x, home.z, point.Y)
		local facing = Vector3.new(hx - home.x, 0, hz - home.z)
		homeFrontage = lotCenter + facing.Unit * (Config.GRID_SIZE * 0.5 - 0.55)
	end
	local journey, reason = planJourney(from, to)
	local destFrontage: Vector3? = nil
	if journey then
		local dx, dz = GridUtil.parseKey(to)
		local approach = roadPoint(dx, dz)
		if approach and (dx ~= destination.x or dz ~= destination.z) then
			local lotCenter = GridUtil.gridToWorld(destination.x, destination.z, approach.Y)
			-- Stop on the public side of the frontage instead of walking through the model.
			local facing = Vector3.new(dx - destination.x, 0, dz - destination.z)
			destFrontage = lotCenter + facing.Unit * (Config.GRID_SIZE * 0.5 - 0.55)
			appendFrontage(journey, to, destFrontage)
		end
		if living and homeFrontage then
			local first = journey.legs[1]
			if first and first.kind == "Walk" and first.points then
				first.points = table.clone(first.points)
				table.insert(first.points, 1, point)
			else
				table.insert(journey.legs, 1, { kind = "Walk", points = { homeFrontage, point } })
			end
		end
		if living then
			journey.phase = "Outbound"
			journey.homeCell = { x = home.x, z = home.z }
			journey.destCell = { x = destination.x, z = destination.z }
			journey.homeRoad = from
			journey.destRoad = to
			journey.homeFrontage = homeFrontage
			journey.destFrontage = destFrontage
		end
		journey.destination =
			string.format("%s (%d, %d)", destination.label or destination.purpose, destination.x, destination.z)
	end
	local spawnPos = if living and journey and homeFrontage then homeFrontage else point
	ped.journey = journey or { legs = {}, index = 0, reason = reason, status = "No route", finished = true }
	ped.inUse = true
	ped.rail = nil
	ped.stride = 0
	ped.mood = math.clamp(cityMood + (math.random() - 0.5) * 20, 10, 100)
	ped.purpose = destination.purpose
	ped.aliveUntil = os.clock() + (if journey then 450 else 8)
	ped.from, ped.to = spawnPos, spawnPos
	ped.t = 1
	poseFigure(ped.part, CFrame.new(spawnPos + Vector3.new(0, ped.part.Size.Y / 2, 0)), nil)
	showFigure(ped.part, true, true)
	syncAttributes(ped)
	activeCount += 1
end

local function followCoach(ped: PedRecord, coach: Model)
	local index = tonumber(string.sub(ped.id, 2)) or 0
	poseFigure(ped.part, coach:GetPivot() * CFrame.new(0, ped.part.Size.Y / 2 + 0.2, (index % 5 - 2) * 1.75), nil)
end

local function beginDwell(ped: PedRecord, journey: Journey)
	local seed = tonumber(string.sub(ped.id, 2)) or 0
	local dwellSecs = CitizenRoutineRules.dwellDuration(ped.purpose, seed)
	journey.phase = "Dwelling"
	journey.dwellUntil = os.clock() + dwellSecs
	journey.status = CitizenRoutineRules.dwellLabel(ped.purpose, journey.destination or "Destination", dwellSecs)
	ped.aliveUntil = math.max(ped.aliveUntil, os.clock() + dwellSecs + 240)
	showFigure(ped.part, true, true)
	syncAttributes(ped)
end

local function planReturnJourney(ped: PedRecord, journey: Journey)
	local destRoad = journey.destRoad
	local homeRoad = journey.homeRoad
	if not destRoad or not homeRoad then
		journey.phase = "Complete"
		journey.finished = true
		journey.status = "Arrived"
		ped.aliveUntil = os.clock() + 6
		return
	end
	ped.purpose = "Home"
	syncAttributes(ped)

	local returnJourney: Journey? = nil
	local reason = ""
	-- Reuse parked car when available so driving+parking citizens drive their car back home.
	if journey.parkedKey and journey.parkedAccess and journey.parkingOwner then
		local landscaping = require(script.Parent.LandscapingService)
		if landscaping.canArriveAtParking(journey.parkedKey, journey.parkingOwner, journey.parkedAccess) then
			local egress = walkingRoute(destRoad, journey.parkedAccess)
			local driveHome = RoadNetworkService.findPathKeys(journey.parkedAccess, homeRoad)
			if egress and driveHome and #driveHome >= 2 then
				local walkToCar = table.clone(egress)
				if landscaping.getParkingBayWorldPoint then
					local bayPt =
						landscaping.getParkingBayWorldPoint(journey.parkedKey, tonumber(string.sub(ped.id, 2)))
					if bayPt then
						table.insert(walkToCar, bayPt)
					end
				end
				returnJourney = {
					legs = {
						{ kind = "Walk", points = walkToCar },
						{ kind = "Drive", path = table.clone(driveHome), parkingKey = journey.parkedKey },
					},
					index = 0,
					reason = "Returning home in parked car.",
					status = "Planning",
					mode = "Drive",
					started = os.clock(),
					origin = destRoad,
					goal = homeRoad,
					parkingOwner = journey.parkingOwner,
				}
				journey.parkingOwner = nil
			end
		end
	end

	if not returnJourney then
		if journey.parkingOwner then
			require(script.Parent.LandscapingService).releaseParking(journey.parkingOwner, false)
			journey.parkingOwner = nil
		end
		returnJourney, reason = planJourney(destRoad, homeRoad, true)
	end

	if not returnJourney then
		journey.phase = "Complete"
		journey.finished = true
		journey.status = "At destination (no return route)"
		journey.reason = reason
		ped.aliveUntil = os.clock() + 8
		return
	end

	appendFrontage(returnJourney, homeRoad, journey.homeFrontage)
	if journey.homeCell then
		returnJourney.destination = string.format("Home (%d, %d)", journey.homeCell.x, journey.homeCell.z)
	else
		returnJourney.destination = "Home"
	end
	returnJourney.phase = "Returning"
	returnJourney.homeCell = journey.homeCell
	returnJourney.destCell = journey.destCell
	returnJourney.homeRoad = homeRoad
	returnJourney.destRoad = destRoad
	returnJourney.homeFrontage = journey.homeFrontage
	returnJourney.destFrontage = journey.destFrontage
	ped.journey = returnJourney
	ped.aliveUntil = os.clock() + 360
end

local function finishJourney(ped: PedRecord, journey: Journey, message: string)
	if journey.vehicle then
		local okTraffic, TrafficSimulationService = pcall(function()
			return require(script.Parent.TrafficSimulationService)
		end)
		if okTraffic and TrafficSimulationService and TrafficSimulationService.setCitizenRider then
			TrafficSimulationService.setCitizenRider(journey.vehicle, nil)
		end
	end
	if
		ReleaseConfig.ENABLE_STREETS_PILOT
		and message == "Arrived"
		and journey.mode
		and journey.started
		and journey.started >= streetSampleStart
	then
		table.insert(tripSamples, {
			mode = journey.mode,
			seconds = os.clock() - journey.started - (journey.pausedSeconds or 0),
		})
		if #tripSamples > 32 then
			table.remove(tripSamples, 1)
		end
	end
	if livingRoutinesEnabled() and message == "Arrived" and journey.phase == "Outbound" and journey.homeRoad then
		beginDwell(ped, journey)
		return
	end
	if journey.parkingOwner then
		require(script.Parent.LandscapingService).releaseParking(journey.parkingOwner, message == "Arrived")
		journey.parkingOwner = nil
	end
	journey.phase = "Complete"
	journey.finished = true
	journey.status = message
	ped.aliveUntil = os.clock() + 6
	showFigure(ped.part, true, true)
end

local function nextJourneyLeg(ped: PedRecord, journey: Journey)
	journey.index += 1
	journey.vehicle = nil
	journey.result = nil
	journey.boarded = nil
	journey.waitSeconds = nil
	local leg = journey.legs[journey.index]
	if not leg then
		if journey.phase == "Returning" then
			journey.phase = "Complete"
			journey.finished = true
			journey.status = "Returned home"
			if journey.parkingOwner then
				require(script.Parent.LandscapingService).releaseParking(journey.parkingOwner, false)
				journey.parkingOwner = nil
			end
			ped.aliveUntil = os.clock() + 5
			showFigure(ped.part, true, true)
			return
		end
		finishJourney(ped, journey, "Arrived")
	elseif leg.kind == "Walk" then
		journey.status = if journey.phase == "Returning" then "Walking home" else "Walking"
		local position = ped.part.CFrame.Position - Vector3.new(0, ped.part.Size.Y / 2, 0)
		beginWalk(ped, position, table.clone(leg.points or {}))
		showFigure(ped.part, true, true)
	else
		journey.status = if leg.kind == "Drive" then "Starting car" else "Waiting for " .. string.lower(leg.kind)
	end
end

local function requestReplan(ped: PedRecord, journey: Journey, request: ReplanRequest)
	if not journey.goal or not (ReleaseConfig.ENABLE_STREETS_PILOT or livingRoutinesEnabled()) then
		finishJourney(ped, journey, request.reason)
		return
	end
	journey.pendingReplan = request
	journey.status = "Replanning"
end

local function replanJourney(ped: PedRecord, journey: Journey, request: ReplanRequest)
	journey.pendingReplan = nil
	if journey.goal then
		if journey.vehicle then
			local traffic = require(script.Parent.TrafficSimulationService)
			if traffic.setCitizenRider then
				traffic.setCitizenRider(journey.vehicle, nil)
			end
			journey.vehicle = nil
		end
		if journey.parkingOwner then
			require(script.Parent.LandscapingService).releaseParking(journey.parkingOwner)
			journey.parkingOwner = nil
		end
		local from = nearestWalkKey(ped.part.CFrame.Position, 2)
		if from then
			local excluded = journey.excludedServices or {}
			if request.service then
				excluded[request.service] = true
			end
			local replacement, reason = planJourney(
				from,
				journey.goal,
				request.skipDrive or (request.parkingKey ~= nil and journey.parkingRetry == true),
				request.parkingKey,
				excluded
			)
			if replacement then
				replacement.destination = journey.destination
				replacement.started = journey.started
				replacement.pausedSeconds = journey.pausedSeconds
				replacement.parkingRetry = request.parkingKey ~= nil or journey.parkingRetry
				replacement.excludedServices = excluded
				replacement.phase = journey.phase
				replacement.homeCell = journey.homeCell
				replacement.destCell = journey.destCell
				replacement.homeRoad = journey.homeRoad
				replacement.destRoad = journey.destRoad
				replacement.homeFrontage = journey.homeFrontage
				replacement.destFrontage = journey.destFrontage
				local frontage = if journey.phase == "Returning" then journey.homeFrontage else journey.destFrontage
				appendFrontage(replacement, journey.goal, frontage)
				replacement.reason = request.reason .. " " .. replacement.reason
				replacement.status = "Replanning"
				ped.journey = replacement
				return
			end
			journey.reason = reason
		end
	end
	finishJourney(ped, journey, request.reason)
end

local function recoverRide(ped: PedRecord, journey: Journey, leg: JourneyLeg, reason: string)
	if livingRoutinesEnabled() and leg.service then
		requestReplan(ped, journey, { reason = reason, service = leg.kind .. ":" .. leg.service, skipDrive = true })
	else
		finishJourney(ped, journey, reason)
	end
end

local function exceededWait(journey: Journey, leg: JourneyLeg, dt: number): boolean
	journey.waitSeconds = (journey.waitSeconds or 0) + dt
	return journey.waitSeconds >= math.clamp((leg.expectedWait or 0) * 2 + 12, 20, 180)
end

local function stepJourneyRide(ped: PedRecord, journey: Journey, leg: JourneyLeg, dt: number)
	if leg.kind == "Train" then
		local ride = if leg.service then railRides[leg.service] else nil
		if not ride or not ride.coach.Parent then
			recoverRide(ped, journey, leg, "Train service removed.")
		elseif journey.boarded then
			local destination = if leg.start == 1 then 2 else 1
			if ride.openAt == destination then
				local key = ride.lineId or "Shuttle"
				completedRailTrips[key] = (completedRailTrips[key] or 0) + 1
				local stop = if destination == 1 then ride.first else ride.last
				poseFigure(ped.part, CFrame.new(stop.queue + Vector3.new(0, ped.part.Size.Y / 2, 0)), nil)
				nextJourneyLeg(ped, journey)
			else
				followCoach(ped, ride.coach)
			end
		elseif ride.openAt == leg.start then
			journey.boarded = true
			journey.status = "Riding the train"
			followCoach(ped, ride.coach)
		elseif livingRoutinesEnabled() and exceededWait(journey, leg, dt) then
			recoverRide(ped, journey, leg, "The train did not arrive.")
		end
		return
	end
	local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
	if journey.result ~= nil then
		if journey.vehicle and TrafficSimulationService.setCitizenRider then
			TrafficSimulationService.setCitizenRider(journey.vehicle, nil)
		end
		if journey.result then
			local walk = journey.legs[journey.index + 1]
			local access = if leg.path then leg.path[#leg.path] else nil
			if
				leg.parkingKey
				and journey.parkingOwner
				and journey.phase ~= "Returning"
				and access
				and not require(script.Parent.LandscapingService).canArriveAtParking(
					leg.parkingKey,
					journey.parkingOwner,
					access
				)
			then
				requestReplan(
					ped,
					journey,
					{ reason = "Parking access closed during the drive.", parkingKey = leg.parkingKey }
				)
				return
			end
			if leg.kind == "Drive" and leg.parkingKey and journey.phase ~= "Returning" then
				journey.parkedKey = leg.parkingKey
				journey.parkedAccess = access
			end
			if leg.kind == "Drive" and leg.parkingKey and walk and walk.points and walk.points[1] then
				local bayPt = nil
				local landscaping = require(script.Parent.LandscapingService)
				if livingRoutinesEnabled() and landscaping.getParkingBayWorldPoint and journey.phase ~= "Returning" then
					bayPt = landscaping.getParkingBayWorldPoint(leg.parkingKey, tonumber(string.sub(ped.id, 2)))
				end
				poseFigure(
					ped.part,
					CFrame.new((bayPt or walk.points[1]) + Vector3.new(0, ped.part.Size.Y / 2, 0)),
					nil
				)
			elseif leg.kind == "Bus" and leg.alightPoint then
				poseFigure(ped.part, CFrame.new(leg.alightPoint + Vector3.new(0, ped.part.Size.Y / 2, 0)), nil)
			end
			nextJourneyLeg(ped, journey)
		else
			if leg.kind == "Bus" and livingRoutinesEnabled() then
				recoverRide(ped, journey, leg, "The bus could not reach the next stop.")
			else
				requestReplan(ped, journey, { reason = "Road connection lost.", skipDrive = true })
			end
		end
		return
	end
	if journey.vehicle then
		local point = TrafficSimulationService.getCitizenVehiclePosition(journey.vehicle)
		if point then
			-- The car/bus model draws its occupants. Retain the inspectable trip at the vehicle.
			poseFigure(ped.part, CFrame.new(point + Vector3.new(0, 2, 0)), nil)
		else
			if leg.kind == "Bus" then
				recoverRide(ped, journey, leg, "Bus unavailable.")
			else
				requestReplan(ped, journey, { reason = "Car unavailable.", skipDrive = true })
			end
		end
		return
	end
	local vehicle: string? = nil
	if leg.kind == "Drive" then
		if journey.phase == "Returning" and journey.parkingOwner then
			-- Returning driver pulls out of their parked bay cleanly, freeing the space.
			require(script.Parent.LandscapingService).releaseParking(journey.parkingOwner, false)
			journey.parkingOwner = nil
		elseif leg.parkingKey and not journey.parkingOwner then
			parkingSequence += 1
			local owner = "citizen-trip-" .. tostring(parkingSequence)
			local landscaping = require(script.Parent.LandscapingService)
			if not landscaping.reserveParking(leg.parkingKey, owner) then
				requestReplan(
					ped,
					journey,
					{ reason = "Parking filled before departure.", parkingKey = leg.parkingKey }
				)
				return
			end
			journey.parkingOwner = owner
		end
		vehicle = if leg.path then TrafficSimulationService.spawnVehicle(table.clone(leg.path), "car") else nil
		if not vehicle then
			requestReplan(ped, journey, { reason = "Road is too busy to start this drive.", skipDrive = true })
			return
		end
	else
		local found = false
		for _, bus in busLegs do
			if bus.id == leg.service then
				found = true
				vehicle = bus.departure
				break
			end
		end
		if not found then
			recoverRide(ped, journey, leg, "Bus route unavailable.")
			return
		end
	end
	if
		vehicle
		and TrafficSimulationService.watchCitizenVehicle(vehicle, function(arrived)
			journey.result = arrived
		end)
	then
		journey.vehicle = vehicle
		journey.status = if leg.kind == "Drive"
			then (if journey.phase == "Returning" then "Driving home" else "Driving")
			else (if journey.phase == "Returning" then "Riding bus home" else "Riding the bus")
		if TrafficSimulationService.setCitizenRider then
			TrafficSimulationService.setCitizenRider(vehicle, ped.id)
		end
		showFigure(ped.part, false, true)
	elseif leg.kind == "Bus" and livingRoutinesEnabled() and exceededWait(journey, leg, dt) then
		recoverRide(ped, journey, leg, "The bus did not arrive with space.")
	end
end

local function stepPedestrian(ped: PedRecord, dt: number)
	local journey = ped.journey
	if journey then
		if journey.finished then
			return
		end
		local leg = journey.legs[journey.index]
		if not leg then
			nextJourneyLeg(ped, journey)
			return
		end
		if leg.kind ~= "Walk" then
			stepJourneyRide(ped, journey, leg, dt)
			return
		end
	end
	local leg = ped.rail
	local ride = if leg then railRides[leg.trainId] else nil
	if leg and (not ride or not ride.coach.Parent) then
		release(ped)
		return
	end
	if leg and ride and leg.stage == "Riding" then
		local destination = if leg.origin == 1 then 2 else 1
		if ride.openAt == destination then
			local stop = if destination == 1 then ride.first else ride.last
			local x, z = GridUtil.worldToGrid(stop.queue)
			local exitRoad = accessRoad(x, z, 4)
			local route = { stop.queue }
			if exitRoad then
				local onward = walkingRoute(exitRoad, leg.destination)
				if onward then
					for _, point in onward do
						table.insert(route, point)
					end
				end
			end
			ped.rail = nil
			ped.aliveUntil = os.clock() + SimulationConfig.PEDESTRIAN_LIFETIME_SECONDS
			beginWalk(ped, stop.door, route)
		else
			followCoach(ped, ride.coach)
			return
		end
	end
	if leg and ride and leg.stage == "Boarding" and ride.openAt ~= leg.origin then
		local origin = if leg.origin == 1 then ride.first else ride.last
		leg.stage = "Waiting"
		beginWalk(ped, ped.from:Lerp(ped.to, ped.t), { origin.queue })
	end
	if advanceWalk(ped, dt) then
		return
	end
	if journey then
		nextJourneyLeg(ped, journey)
		return
	end
	if leg and ride then
		if leg.stage == "Boarding" then
			leg.stage = "Riding"
			ped.aliveUntil = math.huge
		elseif ride.openAt == leg.origin then
			local stop = if leg.origin == 1 then ride.first else ride.last
			leg.stage = "Boarding"
			beginWalk(ped, ped.to, { stop.door })
		end
	else
		release(ped)
	end
end

function CitizenPresentationService.init()
	folder()
	if connection then
		return
	end
	moveAccum = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		moveAccum += dt
		railPoll += dt
		if railPoll >= 0.25 then
			railPoll = 0
			railRides = RailSimulationService.getCitizenRailRides()
			if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then
				local TransitService = require(script.Parent.TransitService)
				busLegs = TransitService.getCitizenBusLegs()
			end
			local revision = RoadNetworkService.getGraphVersion()
			if revision ~= roadRevision then
				roadRevision = revision
				for _, ped in pool do
					if ped.inUse and (not ped.rail or ped.rail.stage ~= "Riding") then
						local journey = ped.journey
						if journey then
							if
								journey.finished
								or journey.vehicle
								or journey.boarded
								or journey.phase == "Dwelling"
								or journey.pendingReplan
							then
								continue
							end
							if livingRoutinesEnabled() and journey.phase then
								requestReplan(ped, journey, { reason = "Street network changed.", skipDrive = true })
							else
								finishJourney(
									ped,
									journey,
									"Street network changed. A new trip will use the updated routes."
								)
							end
						else
							release(ped)
						end
					end
				end
			end
		end
		if moveAccum < (if lowQualityMode then 0.1 else 0.05) then
			return
		end
		local stepDt = moveAccum
		moveAccum = 0
		if pausedAt then
			-- Trains keep their own operating clock. Keep onboard figures with them.
			for _, ped in pool do
				local leg = ped.rail
				local journey = ped.journey
				local current = if journey and journey.boarded then journey.legs[journey.index] else nil
				local trainId = if leg and leg.stage == "Riding"
					then leg.trainId
					elseif current and current.kind == "Train" then current.service
					else nil
				if ped.inUse and trainId then
					local ride = railRides[trainId]
					if ride and ride.coach.Parent then
						followCoach(ped, ride.coach)
					else
						release(ped)
					end
				end
			end
			return
		end
		local now = os.clock()
		local routinePlanBudget = if okRoutineRules and CitizenRoutineRules
			then CitizenRoutineRules.MAX_ROUTINE_PLANS_PER_TICK
			else 4
		for _, ped in pool do
			if ped.inUse then
				local journey = ped.journey
				if journey and journey.pendingReplan then
					if routinePlanBudget > 0 then
						routinePlanBudget -= 1
						replanJourney(ped, journey, journey.pendingReplan)
					end
				elseif journey and journey.phase == "Dwelling" then
					local remaining = (journey.dwellUntil or 0) - now
					if remaining > 0 then
						journey.status =
							CitizenRoutineRules.dwellLabel(ped.purpose, journey.destination or "Destination", remaining)
					elseif routinePlanBudget > 0 then
						routinePlanBudget -= 1
						planReturnJourney(ped, journey)
					end
				elseif now >= ped.aliveUntil then
					if ped.journey and not ped.journey.finished then
						finishJourney(ped, ped.journey, "Trip timed out waiting for a connection")
					else
						release(ped)
					end
				else
					stepPedestrian(ped, stepDt)
				end
			end
		end
	end)
	debugLog("[CitizenPresentationService] Destination-aware pedestrian pool ready")
end

function CitizenPresentationService.setPaused(p: boolean)
	if p then
		pausedAt = pausedAt or os.clock()
		return
	end
	if not pausedAt then
		return
	end
	local duration = os.clock() - pausedAt
	pausedAt = nil
	for _, ped in pool do
		if not ped.inUse then
			continue
		end
		ped.aliveUntil += duration
		local journey = ped.journey
		if journey then
			journey.pausedSeconds = (journey.pausedSeconds or 0) + duration
			if journey.dwellUntil then
				journey.dwellUntil += duration
			end
		end
	end
end

function CitizenPresentationService.setQuality(quality: number)
	local q = math.clamp(math.floor(quality), 1, 3)
	lowQualityMode = q <= 1
	if q <= 1 then
		qualityCapOverride = VisualConfig.PED_MAX_LOW
	elseif q >= 3 then
		qualityCapOverride = VisualConfig.PED_MAX_HIGH
	else
		qualityCapOverride = VisualConfig.PED_MAX_MED
	end
end

function CitizenPresentationService.syncFromAggregates(agg: Types.CityAggregates)
	if pausedAt then
		return
	end
	destDirty = true
	local okH, HappinessService = pcall(function()
		return require(script.Parent.HappinessService)
	end)
	if okH and HappinessService and HappinessService.get then
		cityMood = HappinessService.get()
	end
	local minimum = if livingRoutinesEnabled() then 1 else SimulationConfig.PEDESTRIAN_MIN_POPULATION
	if agg.population < minimum then
		for _, ped in pool do
			if ped.inUse then
				release(ped)
			end
		end
		return
	end
	local qualityCap = qualityCapOverride or VisualConfig.PED_MAX_MED
	local firstResidents = if agg.population < SimulationConfig.PEDESTRIAN_MIN_POPULATION then 1 else 2
	local target = math.clamp(
		math.floor(agg.population / 12),
		firstResidents,
		math.min(SimulationConfig.PEDESTRIAN_MAX_ACTIVE, qualityCap)
	)
	local now = os.clock()
	if now - lastSpawnClock < 0.8 then
		return
	end
	lastSpawnClock = now
	local spawned = 0
	while activeCount < target and spawned < SimulationConfig.PEDESTRIAN_SPAWN_PER_TICK do
		spawnOne()
		spawned += 1
	end
	if activeCount > target then
		for _, ped in pool do
			if activeCount <= target then
				break
			end
			if ped.inUse then
				release(ped)
			end
		end
	end
end

function CitizenPresentationService.getStreetTripStats(): (number, number, { string })
	local total = 0
	local modes: { [string]: number } = {}
	for _, sample in tripSamples do
		total += sample.seconds
		modes[sample.mode] = (modes[sample.mode] or 0) + 1
	end
	local labels = {}
	for mode, count in modes do
		table.insert(labels, mode .. " " .. tostring(count))
	end
	table.sort(labels)
	return #tripSamples, if #tripSamples > 0 then total / #tripSamples else 0, labels
end

function CitizenPresentationService.resetStreetTripSamples()
	table.clear(tripSamples)
	streetSampleStart = os.clock()
end

function CitizenPresentationService.getRailConnections(): { { x: number, z: number } }
	local stations = {}
	for _, ride in railRides do
		for _, stop in { ride.first, ride.last } do
			local x, z = GridUtil.worldToGrid(stop.queue)
			table.insert(stations, { x = x, z = z })
		end
	end
	return stations
end

function CitizenPresentationService.getRailDiagnostics(station: Model?): { string }
	local lines: { string } = {}
	local reported: { [string]: boolean } = {}
	for trainId, ride in railRides do
		if
			station
			and not ride.first.platform:IsDescendantOf(station)
			and not ride.last.platform:IsDescendantOf(station)
		then
			continue
		end
		local key = ride.lineId or "Shuttle"
		if reported[key] then
			continue
		end
		reported[key] = true
		local riders = completedRailTrips[key] or 0
		local residents, destinations = 0, 0
		for _, building in BuildingService.getBuildings() do
			if not building.operational or building.occupied <= 0 then
				continue
			end
			for _, stop in { ride.first, ride.last } do
				local x, z = GridUtil.worldToGrid(stop.queue)
				if math.abs(building.x - x) + math.abs(building.z - z) <= 12 then
					if building.zoneType == "Residential" then
						residents += building.occupied
					else
						destinations += building.occupied
					end
					break
				end
			end
		end
		local detail = if not nearestWalkKey(ride.first.queue, 4) or not nearestWalkKey(ride.last.queue, 4)
			then "Add a sidewalk connection at the platforms."
			elseif riders == 0 and residents == 0 then "No occupied housing near either station."
			elseif riders == 0 and destinations == 0 then "No occupied shops or job sites near either station."
			elseif riders == 0 then "No completed sample trips yet. Compare access walks and waiting time."
			else "Sample riders this session: " .. tostring(riders)
		table.insert(lines, string.format("%s · %s", ride.lineId or ("Shuttle " .. trainId), detail))
	end
	table.sort(lines)
	return lines
end

function CitizenPresentationService.getRailRidership(): { [string]: number }
	return table.clone(completedRailTrips)
end

function CitizenPresentationService.clearAll()
	for _, ped in pool do
		release(ped)
		ped.part:Destroy()
	end
	pool = {}
	table.clear(railRides)
	table.clear(completedRailTrips)
	table.clear(tripSamples)
	table.clear(busLegs)
	activeCount = 0
end

function CitizenPresentationService.getActiveCount(): number
	return activeCount
end

function CitizenPresentationService.getCitizenInfo(citizenId: string): {
	id: string,
	displayName: string,
	purpose: string,
	mood: number,
	note: string,
}?
	for _, ped in pool do
		if ped.inUse and ped.id == citizenId then
			local note = "Walking through the city."
			if ped.journey then
				note = ped.journey.status .. " · " .. ped.journey.reason
				if ped.journey.destination then
					note ..= "\n" .. ped.journey.destination
				end
			elseif ped.purpose == "Home" then
				note = "Heading home. Residential demand shapes housing growth."
			elseif ped.purpose == "Work" then
				note = "Commuting to work. Jobs come from commercial/industrial occupancy."
			elseif ped.purpose == "Shop" then
				note = "Visiting shops. Commercial activity needs customers & power."
			elseif ped.purpose == "Transit" then
				note = if not ped.rail
					then "Walking to or from a transit stop."
					elseif ped.rail.stage == "Riding" then "Riding the train."
					else "Heading to the train or waiting to board."
			elseif ped.purpose == "Recreation" then
				note = "Out for leisure. Parks & happiness improve retention."
			elseif ped.purpose == "Stroll" then
				note = "Out for a walk near home."
			end
			return {
				id = ped.id,
				displayName = ped.displayName,
				purpose = ped.purpose,
				mood = math.floor(ped.mood + 0.5),
				note = note,
			}
		end
	end
	return nil
end

function CitizenPresentationService.findNearestCitizen(worldPos: Vector3, maxDist: number): string?
	local bestId: string? = nil
	local bestD = maxDist
	for _, ped in pool do
		if ped.inUse then
			local d = (ped.part.CFrame.Position - worldPos).Magnitude
			if d < bestD then
				bestD = d
				bestId = ped.id
			end
		end
	end
	return bestId
end

function CitizenPresentationService.queryCitizen(player: Player, citizenId: any): Types.ActionResult
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end
	local targetId = citizenId
	local tracked = targetId ~= nil
	if targetId == nil then
		targetId = CitizenPresentationService.findNearestCitizen(root.CFrame.Position, 32)
	end
	if typeof(targetId) ~= "string" or #targetId > 32 then
		return { ok = false, message = "No citizen nearby" }
	end
	local citizen = CitizenPresentationService.getCitizenInfo(targetId)
	if not citizen then
		return { ok = false, message = "That citizen is no longer nearby" }
	end
	local foundPart: BasePart? = nil
	for _, ped in pool do
		if ped.inUse and ped.id == targetId then
			foundPart = ped.part
			break
		end
	end
	local maxRange = if tracked then 180 else 32
	if not foundPart or (foundPart.CFrame.Position - root.CFrame.Position).Magnitude > maxRange then
		return { ok = false, message = "Move closer to inspect this citizen" }
	end
	return { ok = true, citizen = citizen } :: any
end

return CitizenPresentationService
