--!strict
--[[
	Server-authoritative multi-train simulation, spatial block locking, headway
	separation, deadlock relief, and per-consist driver/passenger management.
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailPose = require(ReplicatedStorage.Shared.RailPose)
local RailSaveRules = require(ReplicatedStorage.Shared.RailSaveRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local RailStationKit = require(script.Parent.RailStationKit)

local RailSimulationService = {}

export type TrainState = "Dwelling" | "Running" | "Held" | "Stopped"

export type TrainRuntime = {
	id: string,
	lineId: string,
	trainType: RailSimulationRules.TrainType,
	trainModelId: string?,
	profile: RailSimulationRules.TrainProfile,
	carCount: number,
	distance: number,
	speed: number,
	direction: number, -- 1 forward, -1 reverse
	routeLength: number,
	dwellSeconds: number,
	dwellTimer: number,
	boardDuration: number,
	dwellPhase: RailSimulationRules.DwellPhase,
	dwellStatus: string,
	scheduleStatus: string,
	scheduledDeparture: number?,
	lastDeparture: number?,
	servicePattern: RailSimulationRules.ServicePattern,
	state: TrainState,
	doorsOpen: boolean,
	ownedBlocks: { string },
}

export type TrainSnapshot = {
	id: string,
	lineId: string,
	distance: number,
	speed: number,
	direction: number,
	state: TrainState,
	doorsOpen: boolean,
}

type StationEntry = {
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string?,
}

type TrainConsist = {
	id: string,
	folder: Folder,
	poly: RailGraphRules.Polyline,
	escapePos: Vector3,
	startLabel: string,
	endLabel: string,
	cars: { Model },
	gangways: { BasePart },
	allModels: { Instance },
	boards: { BasePart },
	prompts: { ProximityPrompt },
	junctionWorldPoints: { Vector3 },
	junctionAhead: boolean,
	junctionPreferBranch: boolean,
	activePlatformSide: number,
	doorProgress: number,
	currentCurveLimit: number,
	signalAspect: RailSimulationRules.SignalAspect,
	distToObstacle: number,
	heldSeconds: number,
	blockedByOpposing: boolean,
	lastLampDir: number,
	lastLampLights: boolean?,
	sourceLineId: string?,
	isPlayerSpawned: boolean,
	routeSegmentKeys: { string },
	routeStationKeys: { string },
	driver: Player?,
	lastDriverSeq: number,
	lastInputAt: number,
	lastHornAt: number,
	driverThrottle: number,
	driverBrake: number,
	driverLightsOn: boolean,
	driverReverser: number,
	driverEmergencyRequested: boolean,
	driverEmergencyLatched: boolean,
	driverAtpActive: boolean,
	driverDeadmanActive: boolean,
}

local trains: { [string]: TrainRuntime } = {}
local consists: { [string]: TrainConsist } = {}
local blockLocks: { [string]: string } = {}
local occupants: { [Player]: { trainId: string, diedConn: RBXScriptConnection? } } = {}
local simConn: RBXScriptConnection? = nil
local nextTrainSeq = 0
local hooksConnected = false
local simClock = 0
local boardSyncAccum = 0
local lowQualityMode = false
local citizenPlatforms: { BasePart } = {}
local stationDoorProgress: { [Model]: number } = {}

local function findStationWorldCenter(stnModel: Model): Vector3
	local ax = stnModel:GetAttribute("StationAnchorX")
	local az = stnModel:GetAttribute("StationAnchorZ")
	local heading = stnModel:GetAttribute("RailHeading")
	if typeof(ax) == "number" and typeof(az) == "number" and typeof(heading) == "number" then
		local px, pz, py = RailPlacementRules.placementAnchor(ax, az, heading, "Station")
		return GridUtil.gridToWorld(px, pz, py)
	end
	return stnModel:GetPivot().Position
end

local function segKey(x: number, z: number, heading: number): string
	return string.format("%d,%d,%d", x, z, heading)
end

local function stationKey(x: number, z: number): string
	return string.format("%d,%d", x, z)
end

local function setDestBoardText(part: BasePart, face: Enum.NormalId, text: string)
	if part:GetAttribute("BoardText") == text then
		return
	end
	part:SetAttribute("BoardText", text)
	local sg = part:FindFirstChild("BoardGui")
	if not sg or not sg:IsA("SurfaceGui") then
		local created = Instance.new("SurfaceGui")
		created.Name = "BoardGui"
		created.Face = face
		created.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		created.PixelsPerStud = 36
		created.Parent = part
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Text"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(22, 24, 28)
		lbl.BackgroundTransparency = 0.1
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = Color3.fromRGB(245, 178, 56)
		lbl.Parent = created
		sg = created
	end
	local lbl = (sg :: Instance):FindFirstChild("Text")
	if lbl and lbl:IsA("TextLabel") then
		lbl.Text = text
	end
end

local function syncFreightBonus()
	local freightCount = 0
	for _, t in trains do
		if t.trainType == "Freight" then
			freightCount += 1
		end
	end
	local bonus = RailSimulationRules.freightTradeBonus(freightCount)
	local okTrade, TradeService = pcall(function()
		return require(script.Parent.TradeService)
	end)
	if okTrade and TradeService and TradeService.setFreightRailBonus then
		TradeService.setFreightRailBonus(bonus)
	end
end

local function awardStationFare(train: TrainRuntime)
	if train.trainType == "Freight" or train.routeLength < 90 then
		return
	end
	local pop = 0
	local okBld, BuildingService = pcall(function()
		return require(script.Parent.BuildingService)
	end)
	if okBld and BuildingService and BuildingService.computeAggregates then
		local agg = BuildingService.computeAggregates()
		pop = math.max(0, math.floor(agg.population or 0))
	end
	local fare = math.clamp(math.floor(40 + train.carCount * 25 + pop * 1.5), 60, 1200)
	local okEcon, EconomyService = pcall(function()
		return require(script.Parent.EconomyService)
	end)
	if okEcon and EconomyService and EconomyService.addMoney then
		EconomyService.addMoney(fare, "Rail ticket fares")
	end
end

local function countConsistPassengers(consist: TrainConsist): number
	local passCount = 0
	for p, occ in occupants do
		if occ.trainId == consist.id and p ~= consist.driver then
			passCount += 1
		end
	end
	return passCount
end

local function resetConsistDriverState(consist: TrainConsist)
	consist.driver = nil
	consist.lastDriverSeq = 0
	consist.lastHornAt = 0
	consist.driverThrottle = 0
	consist.driverBrake = 0
	consist.driverReverser = 1
	consist.driverEmergencyRequested = false
	consist.driverEmergencyLatched = false
	consist.driverAtpActive = false
	consist.driverDeadmanActive = false
end

local function clearOccupantState(player: Player)
	local rec = occupants[player]
	if rec and rec.diedConn then
		rec.diedConn:Disconnect()
	end
	occupants[player] = nil
	player:SetAttribute("RidingTrainId", nil)
	player:SetAttribute("DrivingTrain", nil)
	player:SetAttribute("IsTrainDriver", nil)
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		hrp.Anchored = false
	end
	if rec then
		local consist = consists[rec.trainId]
		if consist and consist.driver == player then
			resetConsistDriverState(consist)
		end
	end
	for _, consist in consists do
		if consist.driver == player then
			resetConsistDriverState(consist)
		end
	end
end

local function resolveTrainExitCFrame(consist: TrainConsist, exitCar: Model, char: Model?): CFrame?
	if not exitCar.PrimaryPart then
		return nil
	end
	local offYAttr = exitCar:GetAttribute("PrimaryOffsetY")
	local offY = if typeof(offYAttr) == "number" then offYAttr else 0
	local carCf = exitCar.PrimaryPart.CFrame * CFrame.new(0, -offY, 0)
	local preferredSide = if exitCar:GetAttribute("ReverseOriented") == true
		then -consist.activePlatformSide
		else consist.activePlatformSide
	local filter: { Instance } = {}
	for _, active in consists do
		for _, inst in active.allModels do
			table.insert(filter, inst)
		end
	end
	if char then
		table.insert(filter, char)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	local lateralOffsets = {
		preferredSide * 7.2,
		-preferredSide * 7.2,
		preferredSide * 9.5,
		-preferredSide * 9.5,
	}
	for _, lateral in lateralOffsets do
		local rayOrigin = (carCf * CFrame.new(lateral, 0.5, 0)).Position
		local result = Workspace:Raycast(rayOrigin, Vector3.new(0, -140, 0), params)
		if result then
			local landPos = result.Position + Vector3.new(0, 3.2, 0)
			return CFrame.lookAt(landPos, Vector3.new(carCf.Position.X, landPos.Y, carCf.Position.Z))
		end
	end
	return nil
end

function RailSimulationService.exitPlayer(player: Player, reason: string?)
	local rec = occupants[player]
	if not rec and player:GetAttribute("RidingTrainId") == nil then
		return
	end
	local trainIdAttr = player:GetAttribute("RidingTrainId")
	local trainId = if rec then rec.trainId elseif typeof(trainIdAttr) == "string" then trainIdAttr else nil
	local consist = if trainId then consists[trainId] else nil
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	local runtime = if trainId then trains[trainId] else nil
	local fallbackEscape = if consist then consist.escapePos else Vector3.new(0, 6, 0)
	local exitCar: Model? = nil
	if consist then
		local wasDriver = (consist.driver == player)
		if wasDriver then
			local travelDir = if consist.driverReverser ~= 0
				then consist.driverReverser
				else (if runtime then runtime.direction else 1)
			local useRear = travelDir < 0 and #consist.cars >= 2 and (not runtime or runtime.trainType ~= "Freight")
			exitCar = if useRear then consist.cars[#consist.cars] else consist.cars[1]
		else
			if hum and hum.SeatPart then
				for _, car in consist.cars do
					if hum.SeatPart:IsDescendantOf(car) then
						exitCar = car
						break
					end
				end
			end
			if not exitCar then
				exitCar = consist.cars[2] or consist.cars[1]
			end
		end
	end
	clearOccupantState(player)
	if hum and hum.SeatPart then
		local seat = hum.SeatPart
		hum.Sit = false
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
	if reason == "died" or reason == "disconnect" then
		return
	end
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		local targetCf = if consist and exitCar then resolveTrainExitCFrame(consist, exitCar, char) else nil
		if not targetCf then
			targetCf = CFrame.new(fallbackEscape + Vector3.new(0, 4, 0))
		end
		hrp.Anchored = false
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.CFrame = targetCf
	end
end

local function evacuateConsist(trainId: string)
	local list: { Player } = {}
	for player, rec in occupants do
		if rec.trainId == trainId then
			table.insert(list, player)
		end
	end
	for _, player in list do
		RailSimulationService.exitPlayer(player, "evacuate")
	end
end

local function despawnConsist(trainId: string)
	evacuateConsist(trainId)
	local consist = consists[trainId]
	if consist then
		consists[trainId] = nil
		consist.folder:Destroy()
	end
	RailSimulationService.despawnTrain(trainId)
	if next(consists) == nil and simConn then
		simConn:Disconnect()
		simConn = nil
	end
end

local function ensureTrainsFolder(): Folder
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local rail = parent:FindFirstChild("Rail")
	if not rail then
		local r = Instance.new("Folder")
		r.Name = "Rail"
		r.Parent = parent
		rail = r
	end
	local trainsFolder = (rail :: Instance):FindFirstChild("Trains")
	if trainsFolder and trainsFolder:IsA("Folder") then
		return trainsFolder
	end
	local created = Instance.new("Folder")
	created.Name = "Trains"
	created.Parent = rail
	return created
end

function RailSimulationService.init()
	if not hooksConnected then
		hooksConnected = true
		Players.PlayerRemoving:Connect(function(player)
			RailSimulationService.exitPlayer(player, "disconnect")
		end)
		game:BindToClose(function()
			RailSimulationService.clearAll()
		end)
	end
	RailSimulationService.clearAll()
end

function RailSimulationService.clearAll()
	table.clear(stationDoorProgress)
	local ids: { string } = {}
	for id in consists do
		table.insert(ids, id)
	end
	for _, id in ids do
		despawnConsist(id)
	end
	if simConn then
		simConn:Disconnect()
		simConn = nil
	end
	local leftoverPlayers: { Player } = {}
	for player in occupants do
		table.insert(leftoverPlayers, player)
	end
	for _, player in leftoverPlayers do
		clearOccupantState(player)
	end
	for id in trains do
		RailSimulationRules.releaseBlocks(blockLocks, id, nil)
	end
	trains = {}
	consists = {}
	blockLocks = {}
	nextTrainSeq = 0
	table.clear(citizenPlatforms)
	simClock = 0
	boardSyncAccum = 0
end

function RailSimulationService.setQuality(q: number)
	lowQualityMode = (q == 1)
end

function RailSimulationService.getMaxTrains(): number
	return if lowQualityMode then RailSimulationRules.MAX_TRAINS_LOW else RailSimulationRules.MAX_TRAINS_NORMAL
end

function RailSimulationService.getActiveCount(): number
	local count = 0
	for _ in trains do
		count += 1
	end
	return count
end

function RailSimulationService.getLineTrainCount(lineId: string): number
	local count = 0
	for _, consist in consists do
		if consist.sourceLineId == lineId then
			count += 1
		end
	end
	return count
end

function RailSimulationService.despawnLineTrains(lineId: string)
	local ids: { string } = {}
	for id, consist in consists do
		if consist.sourceLineId == lineId then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		despawnConsist(id)
	end
end

function RailSimulationService.spawnShuttle(
	lineId: string,
	routeLength: number,
	dwellSeconds: number?,
	trainType: RailSimulationRules.TrainType?,
	carCount: number?,
	trainModelId: string?,
	initialBlocks: { string }?
): string?
	if not ReleaseConfig.ENABLE_TRAINS then
		return nil
	end
	if RailSimulationService.getActiveCount() >= RailSimulationService.getMaxTrains() then
		return nil
	end
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local minLead, _, fits = RailSimulationRules.consistBounds(routeLength, cars)
	if typeof(routeLength) ~= "number" or routeLength ~= routeLength or not fits then
		return nil
	end
	nextTrainSeq += 1
	local id = "train_" .. tostring(nextTrainSeq)
	local startBlocks = initialBlocks or { lineId .. ":" .. id }
	if not RailSimulationRules.tryReserveBlocks(blockLocks, id, startBlocks) then
		return nil
	end
	-- Legacy Express requests select the N700S. Untyped passenger requests select the E235.
	local entry = if trainModelId
		then RailModelRules.getTrainModel(trainModelId)
		elseif trainType == "Subway" or trainType == "Freight" then nil
		elseif trainType == "Express" then RailModelRules.getTrainModel("N700S_Supreme")
		else RailModelRules.getTrainModel(nil)
	local resolvedType: RailSimulationRules.TrainType = if entry
		then (if entry.category == "Commuter" then "Commuter" else "Express")
		elseif trainType == "Subway" then "Subway"
		else "Freight"
	local profile = RailSimulationRules.profileForType(resolvedType)
	if entry then
		profile = {
			cruiseSpeed = entry.maxSpeed,
			accel = entry.accel,
			curveSpeed = math.min(profile.curveSpeed, entry.maxSpeed * 0.72),
			brake = math.max(profile.brake, entry.maxSpeed * 0.34),
		}
	end
	local dwell = math.clamp(dwellSeconds or RailSimulationRules.DEFAULT_DWELL, 3, 30)
	local servicePattern: RailSimulationRules.ServicePattern = if resolvedType == "Express"
			or string.find(string.lower(lineId), "express") ~= nil
		then "EXPRESS"
		else "LOCAL"
	local boardDur = math.max(1.0, dwell - RailSimulationRules.DOOR_CLOSE_WARN_TIME)
	trains[id] = {
		id = id,
		lineId = lineId,
		trainType = resolvedType,
		trainModelId = if entry then entry.id else nil,
		profile = profile,
		carCount = cars,
		distance = minLead,
		speed = 0,
		direction = 1,
		routeLength = routeLength,
		dwellSeconds = dwell,
		dwellTimer = boardDur,
		boardDuration = dwell,
		dwellPhase = "Boarding",
		dwellStatus = "Boarding",
		scheduleStatus = "On Time",
		scheduledDeparture = simClock + dwell,
		lastDeparture = nil,
		servicePattern = servicePattern,
		state = "Dwelling",
		doorsOpen = true,
		ownedBlocks = table.clone(startBlocks),
	}
	syncFreightBonus()
	return id
end

function RailSimulationService.despawnTrain(trainId: string)
	if trains[trainId] then
		RailSimulationRules.releaseBlocks(blockLocks, trainId, nil)
		trains[trainId] = nil
		syncFreightBonus()
	end
end

local function samplePolyPoint3(poly: RailGraphRules.Polyline, distance: number): RailSimulationRules.Point3
	local x, z = RailGraphRules.samplePolyline(poly, distance)
	local y = RailGraphRules.sampleGrade(poly, distance)
	return { x = x, y = y + 5.65, z = z }
end

local function updateTrainHeadlamps(consist: TrainConsist, dir: number, lightsOn: boolean)
	if dir == consist.lastLampDir and lightsOn == consist.lastLampLights then
		return
	end
	consist.lastLampDir = dir
	consist.lastLampLights = lightsOn
	local warm = Color3.fromRGB(255, 240, 200)
	local tail = Color3.fromRGB(235, 65, 65)
	for _, model in consist.cars do
		local orientation = if model:GetAttribute("ReverseOriented") then -1 else 1
		for _, desc in model:GetDescendants() do
			if
				desc:IsA("BasePart")
				and (desc.Name == "Headlamp" or desc.Name == "TailLamp" or desc.Name == "DitchLight")
			then
				local endSignAttr = desc:GetAttribute("EndSign")
				local facing = if typeof(endSignAttr) == "number"
					then -endSignAttr
					else (desc.Position - model:GetPivot().Position):Dot(model:GetPivot().LookVector)
				local isFront = facing * orientation * dir > 0
				desc.Color = if isFront then warm else tail
				desc.Material = if lightsOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
				local spot = desc:FindFirstChildOfClass("SpotLight")
				if spot then
					spot.Enabled = lightsOn and isFront
				end
			elseif desc:IsA("PointLight") and desc.Name == "CabinLight" then
				desc.Enabled = lightsOn
			end
		end
	end
end

export type CitizenRailStop = { platform: BasePart, queue: Vector3, door: Vector3, side: number }
export type CitizenRailRide = {
	lineId: string?,
	seconds: number,
	wait: number,
	coach: Model,
	first: CitizenRailStop,
	last: CitizenRailStop,
	openAt: number?,
}

local function platformAt(coachPose: CFrame): CitizenRailStop?
	local best: CitizenRailStop? = nil
	local bestGap = 18
	for _, platform in citizenPlatforms do
		if platform.Parent == nil then
			continue
		end
		local side = if (platform.Position - coachPose.Position):Dot(coachPose.RightVector) < 0 then -1 else 1
		for _, doorZ in { -6.85, 6.85 } do
			local door = coachPose:PointToWorldSpace(Vector3.new(side * 4.3, -3.85, doorZ))
			local localDoor = platform.CFrame:PointToObjectSpace(door)
			local queue = platform.CFrame:PointToWorldSpace(
				Vector3.new(
					math.clamp(localDoor.X, -platform.Size.X / 2 + 1.2, platform.Size.X / 2 - 1.2),
					platform.Size.Y / 2,
					math.clamp(localDoor.Z, -platform.Size.Z / 2 + 1.2, platform.Size.Z / 2 - 1.2)
				)
			)
			local gap = (door - queue).Magnitude
			if gap < bestGap and math.abs(door.Y - queue.Y) < 2.5 then
				bestGap = gap
				best = { platform = platform, queue = queue, door = door, side = side }
			end
		end
	end
	return best
end

function RailSimulationService.getCitizenRailRides(): { [string]: CitizenRailRide }
	local rides: { [string]: CitizenRailRide } = {}
	if not ReleaseConfig.ENABLE_TRAINS or next(consists) == nil then
		return rides
	end
	for id, consist in consists do
		local train = trains[id]
		local coach = consist.cars[2]
		if not train or train.trainType == "Freight" or not coach or not coach:FindFirstChild("Floor") then
			continue
		end
		local low, high = RailSimulationRules.consistBounds(consist.poly.length, train.carCount)
		local first = platformAt(
			RailPose.carCFrame(
				consist.poly,
				low - RailSimulationRules.CAR_SPACING,
				RailSimulationRules.TRAILER_HALF_WHEELBASE
			)
		)
		local last = platformAt(
			RailPose.carCFrame(
				consist.poly,
				high - RailSimulationRules.CAR_SPACING,
				RailSimulationRules.TRAILER_HALF_WHEELBASE
			)
		)
		if first and last and first.platform.Parent ~= last.platform.Parent then
			local openAt: number? = nil
			if train.speed <= 0.05 then
				local endpoint = if math.abs(train.distance - low) <= 0.25
					then 1
					elseif math.abs(train.distance - high) <= 0.25 then 2
					else nil
				if endpoint then
					consist.activePlatformSide = if endpoint == 1 then first.side else last.side
					if train.doorsOpen and consist.doorProgress >= 0.8 then
						openAt = endpoint
					end
				end
			end
			rides[id] = {
				coach = coach,
				first = first,
				last = last,
				openAt = openAt,
				lineId = consist.sourceLineId,
				seconds = (high - low) / math.max(8, train.profile.cruiseSpeed * 0.7),
				wait = math.min(75, (high - low) / math.max(8, train.profile.cruiseSpeed * 0.7) + train.dwellSeconds),
			}
		end
	end
	return rides
end

local function animateCarDetails(
	model: Model,
	carCf: CFrame,
	spinAngle: number,
	trainSpeed: number,
	activePlatformSide: number,
	doorProgress: number
)
	local isRev = model:GetAttribute("ReverseOriented") == true
	local targetSide = if isRev then -activePlatformSide else activePlatformSide
	local isTrailer = model.Name == "RailTrailerCar" and model:GetAttribute("TrainStyle") ~= "Freight"
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "Wheelset" then
				local by = desc:GetAttribute("BaseY")
				local bz = desc:GetAttribute("BaseZ")
				if typeof(by) == "number" and typeof(bz) == "number" then
					desc.CFrame = carCf * CFrame.new(0, by, bz) * CFrame.Angles(spinAngle, 0, 0)
				end
			elseif string.sub(desc.Name, 1, 4) == "Door" then
				local dSide = desc:GetAttribute("DoorSide")
				local bx = desc:GetAttribute("BaseX")
				local by = desc:GetAttribute("BaseY")
				local bz = desc:GetAttribute("BaseZ")
				if
					typeof(dSide) == "number"
					and typeof(bx) == "number"
					and typeof(by) == "number"
					and typeof(bz) == "number"
				then
					local openAmt = if dSide == targetSide then doorProgress else 0
					local slideAttr = desc:GetAttribute("SlideDelta")
					local zSlide = if typeof(slideAttr) == "number"
						then openAmt * slideAttr
						else (if bz < 0 then -1 else 1) * openAmt * 3.4
					local xRecess = -dSide * openAmt * 0.14
					desc.CFrame = carCf * CFrame.new(bx + xRecess, by, bz + zSlide)
					if
						isTrailer
						and (string.sub(desc.Name, 1, 9) == "DoorLeft_" or string.sub(desc.Name, 1, 10) == "DoorRight_")
					then
						desc.CanCollide = (openAmt < 0.35 and trainSpeed <= 0.25)
					end
				end
			end
		end
	end
end

local function positionConsist(consist: TrainConsist)
	local id = consist.id
	local runtime = trains[id]
	if not runtime then
		return
	end
	local poly = consist.poly
	local carDists = RailSimulationRules.consistCarDistances(runtime.distance, poly.length, runtime.carCount)
	local leadDist = carDists[1]
	local spinAngle = if lowQualityMode then 0 else RailSimulationRules.wheelSpinAngle(leadDist)
	local carCfs: { CFrame } = table.create(#consist.cars)
	for carIdx, model in consist.cars do
		local hwb = if carIdx == 1
			then RailSimulationRules.LEAD_HALF_WHEELBASE
			else RailSimulationRules.TRAILER_HALF_WHEELBASE
		local rawCf = RailPose.carCFrame(poly, carDists[carIdx] or leadDist, hwb)
		local cf = if model:GetAttribute("ReverseOriented") == true then rawCf * CFrame.Angles(0, math.pi, 0) else rawCf
		local offYAttr = model:GetAttribute("PrimaryOffsetY")
		local offY = if typeof(offYAttr) == "number" then offYAttr else 0
		model:PivotTo(cf * CFrame.new(0, offY, 0))
		animateCarDetails(model, cf, spinAngle, runtime.speed, consist.activePlatformSide, consist.doorProgress)
		carCfs[carIdx] = cf
		if carIdx >= 2 and consist.gangways[carIdx - 1] then
			local gw = consist.gangways[carIdx - 1]
			local prevPos = carCfs[carIdx - 1].Position
			local sep = prevPos - cf.Position
			if sep.Magnitude > 0.1 then
				local offGw = gw:GetAttribute("GangwayOffsetY")
				local gwY = if typeof(offGw) == "number" then offGw else 0
				gw.CFrame = CFrame.lookAt((prevPos + cf.Position) * 0.5, prevPos) * CFrame.new(0, gwY, 0)
			end
		end
	end
	local leadCar = consist.cars[1]
	local leadCf = carCfs[1]
	local coachCf = carCfs[2] or leadCf
	local minLeadPos, maxLeadPos = RailSimulationRules.consistBounds(poly.length, runtime.carCount)
	local travelDir = if consist.driver
		then (if consist.driverReverser == 0 then 1 else consist.driverReverser)
		else runtime.direction
	local targetDist = if travelDir >= 0 then maxLeadPos else minLeadPos
	local remDist = math.max(0, math.abs(targetDist - leadDist))
	local distToStart = math.abs(leadDist - minLeadPos)
	local distToEnd = math.abs(maxLeadPos - leadDist)
	local nearestBerthDist = math.min(distToStart, distToEnd)
	local signedBerthOff = if distToEnd <= distToStart then (leadDist - maxLeadPos) else (minLeadPos - leadDist)
	local stopMsg, stopGrade = RailDriverRules.stopPositionGrade(signedBerthOff, runtime.speed)
	local _, stopAligned = RailDriverRules.stationStopFeedback(nearestBerthDist, signedBerthOff, runtime.speed)
	local signalAspect = consist.signalAspect
	local speedLim = math.min(
		consist.currentCurveLimit,
		RailSimulationRules.signalSpeedLimit(signalAspect, consist.currentCurveLimit)
	)
	local nextStationName = if travelDir >= 0 then consist.endLabel else consist.startLabel
	local departsIn = if runtime.scheduledDeparture
		then math.max(0, math.ceil(runtime.scheduledDeparture - simClock))
		else 0

	leadCar:SetAttribute("TrainId", id)
	leadCar:SetAttribute("TrainSpeed", runtime.speed)
	leadCar:SetAttribute("TrainSpeedLimit", speedLim)
	leadCar:SetAttribute("TrainType", runtime.trainType)
	leadCar:SetAttribute("TrainLeadDist", leadDist)
	leadCar:SetAttribute("TrainSnapshotTime", Workspace:GetServerTimeNow())
	leadCar:SetAttribute("TrainRouteLength", poly.length)
	leadCar:SetAttribute(
		"TrainProgress",
		math.clamp((leadDist - minLeadPos) / math.max(1, maxLeadPos - minLeadPos), 0, 1)
	)
	leadCar:SetAttribute("TrainDoorSide", if consist.activePlatformSide == -1 then "Left" else "Right")
	leadCar:SetAttribute("TrainStartLabel", consist.startLabel)
	leadCar:SetAttribute("TrainEndLabel", consist.endLabel)
	local nearJunc = false
	for _, jp in consist.junctionWorldPoints do
		if (leadCf.Position - jp).Magnitude <= 40 then
			nearJunc = true
			break
		end
	end
	consist.junctionAhead = nearJunc
	leadCar:SetAttribute("TrainJunctionAhead", consist.junctionAhead)
	leadCar:SetAttribute("TrainJunctionBranch", if consist.junctionPreferBranch then "Branch" else "Straight")
	leadCar:SetAttribute("TrainDirection", travelDir)
	leadCar:SetAttribute("TrainReverser", consist.driverReverser)
	leadCar:SetAttribute("TrainDoorsOpen", runtime.doorsOpen)
	leadCar:SetAttribute("TrainDoorProgress", consist.doorProgress)
	leadCar:SetAttribute("TrainState", runtime.state)
	leadCar:SetAttribute("TrainHasDriver", consist.driver ~= nil)
	leadCar:SetAttribute("TrainLightsOn", consist.driverLightsOn)
	leadCar:SetAttribute("TrainNextStation", nextStationName)
	leadCar:SetAttribute("TrainNextDistance", math.min(remDist, consist.distToObstacle))
	leadCar:SetAttribute("TrainScheduleStatus", runtime.scheduleStatus)
	leadCar:SetAttribute("TrainDwellStatus", runtime.dwellStatus)
	leadCar:SetAttribute("TrainServicePattern", runtime.servicePattern)
	leadCar:SetAttribute("TrainDepartsIn", departsIn)
	leadCar:SetAttribute("TrainAtBerth", stopAligned)
	leadCar:SetAttribute("TrainStopOffset", signedBerthOff)
	leadCar:SetAttribute("TrainStopGrade", stopGrade)
	leadCar:SetAttribute("TrainStopStatus", stopMsg)
	leadCar:SetAttribute("TrainSignal", signalAspect)
	leadCar:SetAttribute("TrainAtpActive", consist.driverAtpActive)
	leadCar:SetAttribute("TrainDeadmanWarn", consist.driverDeadmanActive)
	leadCar:SetAttribute("TrainEmergencyLatched", consist.driverEmergencyLatched)

	local entry = if runtime.trainModelId then RailModelRules.getTrainModel(runtime.trainModelId) else nil
	local boardLine = if runtime.trainType == "Freight"
		then string.format("FREIGHT · +25%% TRADE · %s", nextStationName)
		else string.format("%s · %s", if entry then entry.destLabel else runtime.servicePattern, nextStationName)
	for _, board in consist.boards do
		setDestBoardText(board, Enum.NormalId.Front, boardLine)
	end

	local lightsWanted = if consist.driver then consist.driverLightsOn else true
	updateTrainHeadlamps(consist, travelDir, lightsWanted)
	for idx, pp in consist.prompts do
		pp.ActionText = if idx == 1
			then (if consist.driver ~= nil then "Board Train" else "Drive Train")
			else "Board Coach"
		pp.Enabled = runtime.doorsOpen and runtime.speed <= 0.1
	end

	local activeCabCf = leadCf
	if travelDir < 0 then
		local rearModel = consist.cars[#consist.cars]
		local rearCf = carCfs[#carCfs]
		if #consist.cars >= 2 and runtime.trainType ~= "Freight" and rearModel and rearCf then
			activeCabCf = if rearModel:GetAttribute("ReverseOriented") == true
				then rearCf
				else rearCf * CFrame.Angles(0, math.pi, 0)
		else
			activeCabCf = leadCf * CFrame.Angles(0, math.pi, 0)
		end
	end

	local toUnregister: { Player } = {}
	for player, occ in occupants do
		if occ.trainId == id then
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if player == consist.driver then
				if hrp and hrp:IsA("BasePart") then
					hrp.Anchored = true
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
					hrp.CFrame = activeCabCf * CFrame.new(0, -1, 0)
				end
			else
				local seatedInCoach = false
				if hum ~= nil and hum.SeatPart ~= nil then
					for _, car in consist.cars do
						if hum.SeatPart:IsDescendantOf(car) then
							seatedInCoach = true
							break
						end
					end
				end
				if seatedInCoach then
					if hrp and hrp:IsA("BasePart") then
						hrp.Anchored = false
					end
				else
					if runtime.doorsOpen and runtime.speed <= 0.1 then
						if hrp and hrp:IsA("BasePart") then
							hrp.Anchored = false
							if (hrp.Position - (coachCf * CFrame.new(0, -2.0, 0)).Position).Magnitude > 16 then
								table.insert(toUnregister, player)
							end
						end
					elseif hrp and hrp:IsA("BasePart") then
						hrp.Anchored = true
						hrp.AssemblyLinearVelocity = Vector3.zero
						hrp.AssemblyAngularVelocity = Vector3.zero
						hrp.CFrame = coachCf * CFrame.new(0, -2.0, 0)
					end
				end
			end
		end
	end
	for _, player in toUnregister do
		clearOccupantState(player)
	end
end

local function updateStationHomeDoors(dt: number)
	local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
	if not railFolder then
		table.clear(stationDoorProgress)
		return
	end
	for _, child in railFolder:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 4) == "stn:" then
			local stnPos = findStationWorldCenter(child)
			local targetOpen = 0
			for _, consist in consists do
				local rt = trains[consist.id]
				if rt and (rt.doorsOpen or consist.doorProgress > 0.02) then
					local nearStation = false
					for _, car in consist.cars do
						if car.PrimaryPart then
							local dx = car.PrimaryPart.Position.X - stnPos.X
							local dz = car.PrimaryPart.Position.Z - stnPos.Z
							if dx * dx + dz * dz <= 78 * 78 then
								nearStation = true
								break
							end
						end
					end
					if nearStation then
						local p = if rt.doorsOpen then math.max(consist.doorProgress, 0.05) else consist.doorProgress
						if p > targetOpen then
							targetOpen = p
						end
					end
				end
			end
			local cur = stationDoorProgress[child] or 0
			local nextProg = cur
			if cur < targetOpen then
				nextProg = math.min(targetOpen, cur + dt / 0.85)
			elseif cur > targetOpen then
				nextProg = math.max(targetOpen, cur - dt / 0.85)
			end
			if math.abs(nextProg - cur) > 1e-4 then
				stationDoorProgress[child] = if nextProg <= 1e-4 and targetOpen <= 0 then nil else nextProg
				RailStationKit.setHomeDoorsProgress(child, nextProg)
			end
		end
	end
end

local function refreshExternalStationBoards()
	local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
	if not railFolder then
		return
	end
	local clockText = RailStationKit.formatClockTime(Lighting.ClockTime)
	local trainsFolder = railFolder:FindFirstChild("Trains")

	for _, stnModel in railFolder:GetChildren() do
		if stnModel:IsA("Model") and string.sub(stnModel.Name, 1, 4) == "stn:" then
			local stnPos = findStationWorldCenter(stnModel)
			local arrivals: { { eta: number, boarding: boolean, text: string } } = {}
			for _, consist in consists do
				local rt = trains[consist.id]
				if rt then
					local bestDist = math.huge
					for _, car in consist.cars do
						if car.PrimaryPart then
							local dx = car.PrimaryPart.Position.X - stnPos.X
							local dz = car.PrimaryPart.Position.Z - stnPos.Z
							local d = math.sqrt(dx * dx + dz * dz)
							if d < bestDist then
								bestDist = d
							end
						end
					end
					local travelDir = if consist.driver
						then (if consist.driverReverser == 0 then 1 else consist.driverReverser)
						else rt.direction
					local destName = if travelDir >= 0 then consist.endLabel else consist.startLabel
					local modelEntry = if rt.trainModelId then RailModelRules.getTrainModel(rt.trainModelId) else nil
					local modelTag = if modelEntry then modelEntry.displayName else rt.trainType
					local atPlatform = bestDist <= 78
					local isBoarding = atPlatform and (rt.state == "Dwelling" or rt.doorsOpen)
					local departsIn = if rt.scheduledDeparture
						then math.max(0, math.ceil(rt.scheduledDeparture - simClock))
						else 0
					local eta = if isBoarding
						then 0
						else math.max(
							1,
							math.ceil(
								bestDist / math.max(12, if rt.speed > 1 then rt.speed else rt.profile.cruiseSpeed * 0.7)
							)
						)
					local statusStr = if isBoarding
						then string.format("BOARDING (%02ds)", departsIn)
						elseif bestDist <= 150 then string.format("ARRIVING (%ds)", eta)
						else string.format("In %ds", eta)
					local lineTxt =
						string.format("%s · %s -> %s  |  %s", rt.servicePattern, modelTag, destName, statusStr)
					table.insert(arrivals, {
						eta = eta,
						boarding = isBoarding,
						text = lineTxt,
					})
				end
			end
			table.sort(arrivals, function(a, b)
				if a.boarding ~= b.boarding then
					return a.boarding
				end
				return a.eta < b.eta
			end)
			local row1 = if arrivals[1]
				then "1st  " .. arrivals[1].text
				else "1st  Service Ready  |  Connect 2 stations or spawn a train"
			local row2 = if arrivals[2]
				then "2nd  " .. arrivals[2].text
				else "Stand behind yellow line · Home doors operate automatically"
			RailStationKit.updateStationDisplay(stnModel, clockText, row1, row2)

			local legacyText = clockText .. " · " .. row1
			for _, desc in stnModel:GetDescendants() do
				if desc:IsA("BasePart") and desc.Name == "DestBoard" then
					setDestBoardText(desc, Enum.NormalId.Front, legacyText)
				end
			end
		end
	end

	-- Keep non-station external DestBoards (if any) updated as before.
	for _, desc in railFolder:GetDescendants() do
		if
			desc:IsA("BasePart")
			and desc.Name == "DestBoard"
			and (not trainsFolder or not desc:IsDescendantOf(trainsFolder))
			and desc.Parent
			and not (desc.Parent:IsA("Model") and string.sub(desc.Parent.Name, 1, 4) == "stn:")
		then
			local bestConsist: TrainConsist? = nil
			local bestDist = math.huge
			for _, consist in consists do
				local lead = consist.cars[1]
				if lead and lead.PrimaryPart then
					local d = (lead.PrimaryPart.Position - desc.Position).Magnitude
					if d < bestDist then
						bestDist = d
						bestConsist = consist
					end
				end
			end
			if bestConsist and trains[bestConsist.id] then
				local runtime = trains[bestConsist.id]
				local travelDir = if bestConsist.driver
					then (if bestConsist.driverReverser == 0 then 1 else bestConsist.driverReverser)
					else runtime.direction
				local nextStationName = if travelDir >= 0 then bestConsist.endLabel else bestConsist.startLabel
				setDestBoardText(
					desc,
					Enum.NormalId.Front,
					string.format("%s · %s -> %s", clockText, runtime.servicePattern, nextStationName)
				)
			end
		end
	end
end

local function positionAllConsists()
	for _, consist in consists do
		positionConsist(consist)
	end
end

local function ensureSimLoop()
	if simConn then
		return
	end
	simConn = RunService.Heartbeat:Connect(function(dt)
		RailSimulationService.step(dt, false)
		positionAllConsists()
		updateStationHomeDoors(math.clamp(dt, 0, 0.25))
		boardSyncAccum += dt
		if boardSyncAccum >= 0.5 then
			boardSyncAccum = 0
			refreshExternalStationBoards()
		end
	end)
end

function RailSimulationService.step(dt: number, simPaused: boolean)
	if not ReleaseConfig.ENABLE_TRAINS or simPaused then
		return
	end
	local clampedDt = math.clamp(dt, 0, 0.25)
	if clampedDt <= 0 then
		return
	end
	simClock += clampedDt

	-- Pass 1: Sample all active consists' car world positions and occupied spatial blocks.
	local carWorldPositions: { [string]: { RailSimulationRules.Point3 } } = {}
	local leadPosById: { [string]: RailSimulationRules.Point3 } = {}
	local leadFwdById: { [string]: RailSimulationRules.Point3 } = {}
	local occupiedBlocksById: { [string]: { string } } = {}
	for id, consist in consists do
		local train = trains[id]
		if train then
			local carDists =
				RailSimulationRules.consistCarDistances(train.distance, consist.poly.length, train.carCount)
			local pts: { RailSimulationRules.Point3 } = table.create(#carDists)
			local occMap: { [string]: boolean } = {}
			local occList: { string } = {}
			for i, d in carDists do
				local pt = samplePolyPoint3(consist.poly, d)
				pts[i] = pt
				local bId = RailSimulationRules.spatialBlockId(pt.x, pt.y, pt.z)
				if not occMap[bId] then
					occMap[bId] = true
					table.insert(occList, bId)
				end
			end
			carWorldPositions[id] = pts
			local dirSign = if consist.driver
				then (if consist.driverReverser == 0 then train.direction else consist.driverReverser)
				else train.direction
			local activeEndDist = if dirSign >= 0 then carDists[1] else carDists[#carDists]
			local ex, ez, ux, uz = RailGraphRules.samplePolyline(consist.poly, activeEndDist)
			local ey = RailGraphRules.sampleGrade(consist.poly, activeEndDist)
			leadPosById[id] = { x = ex, y = ey + 5.65, z = ez }
			leadFwdById[id] = { x = ux * dirSign, y = 0, z = uz * dirSign }
			occupiedBlocksById[id] = occList
		end
	end

	-- Pass 2: Signal resolution, headway braking, and per-train kinematics.
	local waitingList: { RailSimulationRules.WaitingTrain } = {}
	local waitingById: { [string]: TrainConsist } = {}
	for id, train in trains do
		local minLead, maxLead, fits = RailSimulationRules.consistBounds(train.routeLength, train.carCount)
		local profile = train.profile
		local consist = consists[id]

		if consist then
			local dirSign = if consist.driver
				then (if consist.driverReverser == 0 then train.direction else consist.driverReverser)
				else train.direction
			local _, _, cLim = RailGraphRules.sampleCurvatureAndBank(consist.poly, train.distance)
			local _, g = RailGraphRules.sampleGrade(consist.poly, train.distance)
			local curveLim = if cLim < 16 then profile.curveSpeed else profile.cruiseSpeed
			consist.currentCurveLimit = curveLim
			consist.doorProgress =
				RailSimulationRules.stepDoorProgress(consist.doorProgress, train.doorsOpen, clampedDt)

			local otherPositions: { RailSimulationRules.Point3 } = {}
			local opposedNearby = false
			local myPos = leadPosById[id]
			local myFwd = leadFwdById[id]
			local myFwdMag = math.sqrt(myFwd.x * myFwd.x + myFwd.z * myFwd.z)
			for otherId, pts in carWorldPositions do
				if otherId ~= id then
					for _, pt in pts do
						table.insert(otherPositions, pt)
					end
					local otherPos = leadPosById[otherId]
					local otherFwd = leadFwdById[otherId]
					local otherTrain = trains[otherId]
					if otherPos and otherFwd and otherTrain and myPos and myFwdMag > 1e-4 then
						local dBetween = math.sqrt((otherPos.x - myPos.x) ^ 2 + (otherPos.z - myPos.z) ^ 2)
						local oMag = math.sqrt(otherFwd.x * otherFwd.x + otherFwd.z * otherFwd.z)
						if
							math.abs(otherPos.y - myPos.y) <= 7
							and dBetween <= (RailSimulationRules.SAFE_HEADWAY_GAP + 45)
							and oMag > 1e-4
						then
							local dot = (myFwd.x * otherFwd.x + myFwd.z * otherFwd.z) / (myFwdMag * oMag)
							if dot < -0.5 and otherTrain.speed <= 0.25 then
								opposedNearby = true
							end
						end
					end
				end
			end
			consist.blockedByOpposing = opposedNearby

			local aheadGap = RailSimulationRules.computeSeparationDistance(myPos, myFwd, otherPositions)
			local targetDist = if dirSign >= 0 then maxLead else minLead
			local remDist = math.max(0, math.abs(targetDist - train.distance))
			local stopDist = RailSimulationRules.stoppingDistance(train.speed, profile.brake)
			local lookDist = math.clamp(train.distance + dirSign * math.min(64, stopDist + 28), minLead, maxLead)
			local lookPt = samplePolyPoint3(consist.poly, lookDist)
			local lookBlock = RailSimulationRules.spatialBlockId(lookPt.x, lookPt.y, lookPt.z)

			local occupiedSet: { [string]: boolean } = {}
			local occBlocks = occupiedBlocksById[id] or {}
			for _, b in occBlocks do
				occupiedSet[b] = true
			end
			local keepBlocks: { string } = {}
			local releaseList: { string } = {}
			for _, owned in train.ownedBlocks do
				if occupiedSet[owned] or owned == lookBlock then
					table.insert(keepBlocks, owned)
				else
					table.insert(releaseList, owned)
				end
			end
			if #releaseList > 0 then
				RailSimulationRules.releaseBlocks(blockLocks, id, releaseList)
			end
			train.ownedBlocks = keepBlocks
			RailSimulationRules.tryReserveBlocks(blockLocks, id, occBlocks)
			for _, b in occBlocks do
				if not table.find(train.ownedBlocks, b) then
					table.insert(train.ownedBlocks, b)
				end
			end
			local lookBlocked = false
			if not occupiedSet[lookBlock] then
				if RailSimulationRules.tryReserveBlocks(blockLocks, id, { lookBlock }) then
					if not table.find(train.ownedBlocks, lookBlock) then
						table.insert(train.ownedBlocks, lookBlock)
					end
				else
					lookBlocked = true
				end
			end

			local blockHeld = lookBlocked or (aheadGap <= RailSimulationRules.SAFE_HEADWAY_GAP)
			local effectiveObstacle = math.min(remDist, aheadGap)
			local sigAspect =
				RailSimulationRules.resolveSignalAspect(effectiveObstacle, train.speed, blockHeld, profile.brake)
			consist.distToObstacle = effectiveObstacle
			consist.signalAspect = sigAspect

			if blockHeld and train.speed <= 0.1 and not consist.driver and train.state ~= "Dwelling" then
				consist.heldSeconds += clampedDt
				table.insert(waitingList, {
					trainId = id,
					waitedSeconds = consist.heldSeconds,
					unenteredBlocks = { lookBlock },
				})
				waitingById[id] = consist
			else
				consist.heldSeconds = 0
			end

			if consist.driver then
				local age = os.clock() - consist.lastInputAt
				local nextSpd, ebLatched, atpAct, deadmanAct = RailDriverRules.stepTrainPhysics(
					train.speed,
					consist.driverThrottle,
					consist.driverBrake,
					clampedDt,
					{
						speedLimit = curveLim,
						accel = profile.accel,
						brake = profile.brake,
						gradeSlope = g * dirSign,
						signalAspect = sigAspect,
						distToRed = effectiveObstacle,
						doorsLocked = train.doorsOpen or consist.doorProgress > 0.02,
						emergencyRequested = consist.driverEmergencyRequested,
						emergencyLatched = consist.driverEmergencyLatched,
						reverser = consist.driverReverser,
						inputAge = age,
					}
				)
				if aheadGap <= 4 then
					nextSpd = 0
				end
				train.speed = nextSpd
				consist.driverEmergencyLatched = ebLatched
				consist.driverAtpActive = atpAct
				consist.driverDeadmanActive = deadmanAct

				local nextDist = train.distance + nextSpd * clampedDt * dirSign
				if nextDist >= maxLead then
					train.distance = maxLead
					train.speed = 0
				elseif nextDist <= minLead then
					train.distance = minLead
					train.speed = 0
				else
					train.distance = nextDist
				end
				train.dwellStatus = if train.doorsOpen
					then "Boarding"
					elseif consist.doorProgress > 0.02 then "Doors Closing"
					elseif nextSpd > 0.05 then "Running"
					else "Stopped"
				train.state = if nextSpd > 0.05 then "Running" else "Dwelling"
			elseif train.state == "Dwelling" then
				train.speed = 0
				local prevPhase = train.dwellPhase
				local nextPhase, nextTimer, wantDoors, statusTxt = RailSimulationRules.stepDwellPhase(
					train.dwellPhase,
					train.dwellTimer,
					clampedDt,
					true,
					consist.doorProgress,
					train.boardDuration
				)
				train.dwellPhase = nextPhase
				train.dwellTimer = nextTimer
				train.doorsOpen = wantDoors
				train.dwellStatus = statusTxt
				if prevPhase ~= "DoorsClosing" and nextPhase == "DoorsClosing" then
					for _, m in consist.cars do
						if m.Name == "RailPowerCar" then
							m:SetAttribute("TrainDoorBell", simClock)
						end
					end
				end
				if prevPhase ~= "Turnaround" and nextPhase == "Turnaround" then
					train.direction = -train.direction
				end
				if nextPhase == "Ready" then
					if not blockHeld then
						train.doorsOpen = false
						train.state = "Running"
						train.dwellStatus = "Running"
						train.lastDeparture = simClock
						train.scheduleStatus = RailSimulationRules.scheduleStatus(simClock, train.scheduledDeparture)
					else
						train.state = "Held"
						train.dwellStatus = "Held at Signal"
					end
				end
			elseif train.state == "Held" then
				train.speed = 0
				train.doorsOpen = false
				train.dwellStatus = "Held at Signal"
				if not blockHeld then
					train.state = "Running"
					train.dwellStatus = "Running"
					train.lastDeparture = simClock
					consist.heldSeconds = 0
				elseif consist.heldSeconds >= 5.0 and consist.blockedByOpposing then
					train.direction = -train.direction
					consist.heldSeconds = 0
				end
			elseif train.state == "Running" then
				if train.doorsOpen or consist.doorProgress > 0.02 then
					train.speed = 0
				else
					local travelLen = if fits then math.max(0, maxLead - minLead) else 0
					local progress = if train.direction == 1
						then (train.distance - minLead)
						else (maxLead - train.distance)
					local sigLimit = RailSimulationRules.signalSpeedLimit(sigAspect, curveLim)
					local safeGapLimit = math.max(0, aheadGap - RailSimulationRules.STOP_MARGIN)
					local stopTarget = math.min(travelLen, progress + safeGapLimit)
					local nextProg, nextSpd, reachedStop = RailSimulationRules.stepKinematics(
						progress,
						train.speed,
						stopTarget,
						clampedDt,
						sigLimit,
						profile
					)
					train.speed = nextSpd
					train.distance = if train.direction == 1 then (minLead + nextProg) else (maxLead - nextProg)
					if reachedStop and (travelLen - nextProg) <= 0.05 then
						awardStationFare(train)
						local schedText = RailSimulationRules.scheduleStatus(simClock, train.scheduledDeparture)
						train.scheduleStatus = schedText
						local nextSched = RailSimulationRules.nextDepartureTime(
							simClock,
							train.dwellSeconds,
							train.dwellSeconds * 2,
							train.lastDeparture
						)
						train.scheduledDeparture = nextSched
						train.boardDuration =
							RailSimulationRules.resolveDwellDuration(simClock, nextSched, train.dwellSeconds)
						train.state = "Dwelling"
						train.dwellPhase = "Settling"
						train.dwellTimer = RailSimulationRules.ARRIVE_SETTLE_TIME
						train.doorsOpen = false
						train.dwellStatus = "Arriving"
					elseif reachedStop or (blockHeld and nextSpd <= 0.05) then
						train.speed = 0
						train.state = "Held"
						train.dwellStatus = "Held at Signal"
					else
						train.dwellStatus = "Running"
					end
				end
			end
		else
			-- Headless simulation fallback (trains without mounted world consist).
			local curveLim = profile.cruiseSpeed
			if train.state == "Dwelling" then
				train.speed = 0
				local nextPhase, nextTimer, wantDoors, statusTxt = RailSimulationRules.stepDwellPhase(
					train.dwellPhase,
					train.dwellTimer,
					clampedDt,
					true,
					if train.doorsOpen then 1 else 0,
					train.boardDuration
				)
				train.dwellPhase = nextPhase
				train.dwellTimer = nextTimer
				train.doorsOpen = wantDoors
				train.dwellStatus = statusTxt
				if nextPhase == "Ready" then
					train.doorsOpen = false
					train.state = "Running"
					train.lastDeparture = simClock
				end
			elseif train.state == "Running" then
				local travelLen = if fits then math.max(0, maxLead - minLead) else 0
				local progress = if train.direction == 1 then (train.distance - minLead) else (maxLead - train.distance)
				local nextProg, nextSpd, arrived =
					RailSimulationRules.stepKinematics(progress, train.speed, travelLen, clampedDt, curveLim, profile)
				train.speed = nextSpd
				train.distance = if train.direction == 1 then (minLead + nextProg) else (maxLead - nextProg)
				if arrived then
					train.state = "Dwelling"
					train.dwellPhase = "Settling"
					train.dwellTimer = RailSimulationRules.ARRIVE_SETTLE_TIME
					train.doorsOpen = false
				end
			end
		end
	end

	-- Pass 3: Deterministic deadlock breaker if 2+ AI trains hold each other at blocks.
	if #waitingList >= 2 then
		local victimId = RailSimulationRules.breakDeadlock(waitingList, blockLocks)
		if victimId and waitingById[victimId] and trains[victimId] then
			local vConsist = waitingById[victimId]
			if vConsist.blockedByOpposing then
				trains[victimId].direction = -trains[victimId].direction
				vConsist.heldSeconds = 0
			end
		end
	end
end

function RailSimulationService.getSnapshots(): { TrainSnapshot }
	local out: { TrainSnapshot } = {}
	if not ReleaseConfig.ENABLE_TRAINS then
		return out
	end
	for _, train in trains do
		table.insert(out, {
			id = train.id,
			lineId = train.lineId,
			distance = train.distance,
			speed = train.speed,
			direction = train.direction,
			state = train.state,
			doorsOpen = train.doorsOpen,
		})
	end
	return out
end

function RailSimulationService.handleControl(
	player: Player,
	seq: any,
	throttle: any,
	brake: any,
	doors: any,
	lights: any,
	horn: any,
	reverser: any,
	emergency: any
)
	if not ReleaseConfig.ENABLE_TRAINS then
		return
	end
	local occ = occupants[player]
	local consist = if occ then consists[occ.trainId] else nil
	if not consist or consist.driver ~= player then
		return
	end
	local ok = RailDriverRules.validateControl(
		seq,
		consist.lastDriverSeq,
		throttle,
		brake,
		doors,
		lights,
		horn,
		reverser,
		emergency
	)
	if not ok then
		return
	end
	consist.lastDriverSeq = seq
	consist.lastInputAt = os.clock()
	consist.driverThrottle = throttle
	consist.driverBrake = brake
	consist.driverLightsOn = lights
	consist.driverEmergencyRequested = (emergency == true)
	local train = trains[consist.id]
	if train then
		if reverser ~= nil then
			local nextRev, revOk = RailDriverRules.resolveReverser(consist.driverReverser, reverser, train.speed)
			if revOk then
				consist.driverReverser = nextRev
				if nextRev ~= 0 then
					train.direction = nextRev
				end
			end
		end
		local minLead, maxLead = RailSimulationRules.consistBounds(train.routeLength, train.carCount)
		local atBerth = (train.distance - minLead) <= 6 or (maxLead - train.distance) <= 6
		if not atBerth and consist.cars[1] and consist.cars[1].PrimaryPart then
			local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
			local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
			if railFolder then
				local leadPos = consist.cars[1].PrimaryPart.Position
				for _, child in railFolder:GetChildren() do
					if child:IsA("Model") and string.sub(child.Name, 1, 4) == "stn:" then
						local stnPos = findStationWorldCenter(child)
						if (leadPos.X - stnPos.X) ^ 2 + (leadPos.Z - stnPos.Z) ^ 2 <= 78 * 78 then
							atBerth = true
							break
						end
					end
				end
			end
		end
		if doors and RailDriverRules.canOpenDoors(train.speed, atBerth) then
			train.doorsOpen = true
		elseif not doors then
			train.doorsOpen = false
		end
	end
	local activeDir = if train then train.direction else 1
	updateTrainHeadlamps(consist, activeDir, lights == true)
	for _, model in consist.cars do
		for _, desc in model:GetDescendants() do
			if desc:IsA("PointLight") and desc.Name == "CabinLight" then
				desc.Enabled = (lights == true)
			end
		end
	end
	if horn then
		local now = os.clock()
		if now - consist.lastHornAt >= RailDriverRules.HORN_COOLDOWN then
			consist.lastHornAt = now
			for _, model in consist.cars do
				if model.Name == "RailPowerCar" then
					model:SetAttribute("HornPulse", now)
				end
			end
		end
	end
end

function RailSimulationService.boardPlayer(
	player: Player,
	preferPassenger: boolean?,
	targetTrainId: string?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if occupants[player] then
		return { ok = true, message = "Already aboard train" }
	end
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end

	local chosenConsist: TrainConsist? = nil
	local minDist = math.huge
	if targetTrainId and consists[targetTrainId] then
		local cand = consists[targetTrainId]
		for _, car in cand.cars do
			if car.PrimaryPart then
				local d = (hrp.Position - car.PrimaryPart.Position).Magnitude
				if d < minDist then
					minDist = d
				end
			end
		end
		chosenConsist = cand
	else
		for _, cand in consists do
			for _, car in cand.cars do
				if car.PrimaryPart then
					local d = (hrp.Position - car.PrimaryPart.Position).Magnitude
					if d < minDist then
						minDist = d
						chosenConsist = cand
					end
				end
			end
		end
	end

	local runtime = if chosenConsist then trains[chosenConsist.id] else nil
	if not chosenConsist or not runtime then
		return { ok = false, message = "No active train nearby" }
	end
	if minDist > 28 then
		return { ok = false, message = "Walk closer to a stopped train to board" }
	end
	if runtime.trainType == "Freight" and chosenConsist.driver ~= nil then
		return { ok = false, message = "Freight cars carry cargo only — cab already occupied" }
	end
	local passCount = countConsistPassengers(chosenConsist)
	local wantDriver = chosenConsist.driver == nil and preferPassenger ~= true
	local seatCheckCount = if wantDriver then 0 else passCount
	local canBoard, reason = RailDriverRules.canBoard(runtime.doorsOpen, runtime.speed, seatCheckCount)
	if not canBoard then
		return { ok = false, message = reason }
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local diedConn = if hum
		then hum.Died:Connect(function()
			RailSimulationService.exitPlayer(player, "died")
		end)
		else nil
	local id = chosenConsist.id
	occupants[player] = { trainId = id, diedConn = diedConn }
	player:SetAttribute("RidingTrainId", id)
	if wantDriver then
		chosenConsist.driver = player
		chosenConsist.lastDriverSeq = 0
		chosenConsist.lastInputAt = os.clock()
		chosenConsist.driverThrottle = 0
		chosenConsist.driverBrake = 0
		chosenConsist.driverLightsOn = true
		chosenConsist.driverReverser = runtime.direction
		chosenConsist.driverEmergencyRequested = false
		chosenConsist.driverEmergencyLatched = false
		chosenConsist.driverAtpActive = false
		chosenConsist.driverDeadmanActive = false
		hrp.Anchored = true
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		player:SetAttribute("DrivingTrain", true)
		player:SetAttribute("IsTrainDriver", true)
		return { ok = true, message = "Driving train — W/S notches, R swap cab, V view, F exit" }
	end
	player:SetAttribute("IsTrainDriver", false)
	if hum then
		for idx = 2, #chosenConsist.cars do
			local seated = false
			for _, desc in chosenConsist.cars[idx]:GetDescendants() do
				if desc:IsA("Seat") and desc.Occupant == nil then
					desc:Sit(hum)
					seated = true
					break
				end
			end
			if seated then
				break
			end
		end
	end
	return { ok = true, message = "Boarded train as passenger" }
end

function RailSimulationService.toggleJunction(player: Player): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local occ = occupants[player]
	local consist = if occ then consists[occ.trainId] else nil
	if not consist or consist.driver ~= player then
		return { ok = false, message = "Only the active driver can throw a track switch" }
	end
	consist.junctionPreferBranch = not consist.junctionPreferBranch
	local label = if consist.junctionPreferBranch then "Branch" else "Straight"
	return { ok = true, message = "Switch set to " .. label }
end

local function isSpawnPositionClear(poly: RailGraphRules.Polyline, leadDist: number, cars: number): boolean
	local dists = RailSimulationRules.consistCarDistances(leadDist, poly.length, cars)
	local candidatePts: { RailSimulationRules.Point3 } = table.create(#dists)
	for i, d in dists do
		candidatePts[i] = samplePolyPoint3(poly, d)
	end
	for _, existing in consists do
		for _, car in existing.cars do
			if car.PrimaryPart then
				local p = car.PrimaryPart.Position
				for _, cp in candidatePts do
					if math.abs(cp.y - p.Y) <= 7 then
						local horiz = math.sqrt((cp.x - p.X) ^ 2 + (cp.z - p.Z) ^ 2)
						if horiz < 30 then
							return false
						end
					end
				end
			end
		end
	end
	return true
end

local function findClearSpawnDistance(poly: RailGraphRules.Polyline, cars: number, candidates: { number }): number?
	local minLead, maxLead, fits = RailSimulationRules.consistBounds(poly.length, cars)
	if not fits then
		return nil
	end
	for _, raw in candidates do
		local d = math.clamp(raw, minLead, maxLead)
		if isSpawnPositionClear(poly, d, cars) then
			return d
		end
	end
	return nil
end

local function mountConsist(
	poly: RailGraphRules.Polyline,
	escapePos: Vector3,
	dwell: number?,
	startLabel: string?,
	endLabel: string?,
	trainType: RailSimulationRules.TrainType?,
	junctionPts: { Vector3 }?,
	carCount: number?,
	spawnDistance: number?,
	trainModelId: string?,
	sourceLineId: string?,
	isPlayerSpawned: boolean?,
	routeSegKeys: { string }?,
	routeStnKeys: { string }?
): string?
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local minLead, maxLead, polyFits = RailSimulationRules.consistBounds(poly.length, cars)
	if not polyFits then
		return nil
	end
	local initialDist = math.clamp(spawnDistance or minLead, minLead, maxLead)
	local initialDists = RailSimulationRules.consistCarDistances(initialDist, poly.length, cars)
	local blockMap: { [string]: boolean } = {}
	local initialBlocks: { string } = {}
	for _, d in initialDists do
		local pt = samplePolyPoint3(poly, d)
		local bId = RailSimulationRules.spatialBlockId(pt.x, pt.y, pt.z)
		if not blockMap[bId] then
			blockMap[bId] = true
			table.insert(initialBlocks, bId)
		end
	end

	local lineKey = sourceLineId or "shuttle"
	local id = RailSimulationService.spawnShuttle(
		lineKey,
		poly.length,
		dwell or 8,
		trainType,
		cars,
		trainModelId,
		initialBlocks
	)
	if not id then
		return nil
	end
	trains[id].distance = initialDist

	local resolvedType = trains[id].trainType
	local modelId = trains[id].trainModelId
	local entry = if modelId then RailModelRules.getTrainModel(modelId) else nil
	local displayName = if entry then entry.displayName else RailModelRules.DISPLAY_NAMES[resolvedType]

	local trainsRoot = ensureTrainsFolder()
	local consistFolder = Instance.new("Folder")
	consistFolder.Name = id
	consistFolder:SetAttribute("TrainId", id)
	consistFolder.Parent = trainsRoot

	local modelTier: RailModelRules.QualityTier = if lowQualityMode then "Low" else "High"
	local leadCar = if resolvedType == "Freight"
		then RailModelKit.buildFreightLocomotive(1, modelTier)
		else RailModelKit.buildPowerCar(1, modelTier, resolvedType, modelId)
	local route = Instance.new("StringValue")
	route.Name = "TrainRoute"
	route.Value = HttpService:JSONEncode(poly.points)
	route.Parent = leadCar
	leadCar:SetAttribute("TrainId", id)
	leadCar:SetAttribute("TrainName", displayName)
	leadCar:SetAttribute("TrainModelId", modelId)
	leadCar:SetAttribute("ConsistIndex", 1)
	leadCar:SetAttribute("ConsistSize", cars)
	leadCar.Parent = consistFolder

	local carList: { Model } = { leadCar }
	local allModels: { Instance } = { leadCar }
	local gangwayList: { BasePart } = {}

	for carIdx = 2, cars do
		local trailingCar: Model
		if resolvedType == "Freight" then
			trailingCar = RailModelKit.buildContainerFlatcar(carIdx, modelTier, true)
		elseif carIdx == cars and cars >= 3 then
			trailingCar = RailModelKit.buildPowerCar(1, modelTier, resolvedType, modelId)
			trailingCar:SetAttribute("ReverseOriented", true)
		else
			local isTail = (cars == 2 and carIdx == cars)
			trailingCar = RailModelKit.buildTrailerCar(1, modelTier, resolvedType, isTail, modelId)
		end
		trailingCar:SetAttribute("TrainId", id)
		trailingCar:SetAttribute("ConsistIndex", carIdx)
		trailingCar.Parent = consistFolder
		table.insert(carList, trailingCar)
		table.insert(allModels, trailingCar)

		local gw = Instance.new("Part")
		if resolvedType == "Freight" then
			gw.Name = if carIdx == 2 then "Gangway" else "CouplerBar_" .. tostring(carIdx - 1)
			gw.Size = Vector3.new(0.85, 0.5, 4.6)
			gw.Color = Color3.fromRGB(118, 130, 140)
			gw.Material = Enum.Material.Metal
			gw:SetAttribute("GangwayOffsetY", -4.2)
		else
			local gwBodyH = if resolvedType == "Express" then 7.3 elseif resolvedType == "Subway" then 7.8 else 8.4
			local gwBodyY = -4.25 + gwBodyH * 0.5
			gw.Name = if carIdx == 2 then "Gangway" else "Gangway_" .. tostring(carIdx - 1)
			gw.Size = Vector3.new(5.8, gwBodyH - 1.1, 4.4)
			gw.Color = Color3.fromRGB(46, 50, 58)
			gw.Material = Enum.Material.Fabric
			gw:SetAttribute("GangwayOffsetY", gwBodyY + 0.1)
			for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
				local gui = Instance.new("SurfaceGui")
				gui.Name = "Pleats"
				gui.Face = face
				gui.CanvasSize = Vector2.new(128, 128)
				gui.LightInfluence = 1
				gui.Parent = gw
				for pleat = 0, 4 do
					local bar = Instance.new("Frame")
					bar.BorderSizePixel = 0
					bar.Position = UDim2.fromScale(pleat / 5, 0)
					bar.Size = UDim2.fromScale(0.10, 1)
					bar.BackgroundColor3 = Color3.fromRGB(28, 31, 36)
					bar.Parent = gui
				end
			end
		end
		gw.Anchored = true
		gw.CanCollide = false
		gw:SetAttribute("GangwayIndex", carIdx - 1)
		gw.Parent = consistFolder
		table.insert(gangwayList, gw)
		table.insert(allModels, gw)
	end

	local trainBoards: { BasePart } = {}
	for _, model in carList do
		local isTrailer = model.Name == "RailTrailerCar" and model:GetAttribute("TrainStyle") ~= "Freight"
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				if part.Name == "DestBoard" then
					table.insert(trainBoards, part)
				end
				part.Anchored = true
				part.CanCollide = isTrailer and part.Name == "Floor"
			end
		end
	end

	local consist: TrainConsist = {
		id = id,
		folder = consistFolder,
		poly = poly,
		escapePos = escapePos,
		startLabel = startLabel or "West Terminus",
		endLabel = endLabel or "East Terminus",
		cars = carList,
		gangways = gangwayList,
		allModels = allModels,
		boards = trainBoards,
		prompts = {},
		junctionWorldPoints = junctionPts or {},
		junctionAhead = false,
		junctionPreferBranch = false,
		activePlatformSide = -1,
		doorProgress = 1.0,
		currentCurveLimit = trains[id].profile.cruiseSpeed,
		signalAspect = "CLEAR",
		distToObstacle = poly.length,
		heldSeconds = 0,
		blockedByOpposing = false,
		lastLampDir = 0,
		lastLampLights = nil,
		sourceLineId = sourceLineId,
		isPlayerSpawned = isPlayerSpawned == true,
		routeSegmentKeys = routeSegKeys or {},
		routeStationKeys = routeStnKeys or {},
		driver = nil,
		lastDriverSeq = 0,
		lastInputAt = 0,
		lastHornAt = 0,
		driverThrottle = 0,
		driverBrake = 0,
		driverLightsOn = true,
		driverReverser = 1,
		driverEmergencyRequested = false,
		driverEmergencyLatched = false,
		driverAtpActive = false,
		driverDeadmanActive = false,
	}

	for carIdx = 2, #carList do
		for _, desc in carList[carIdx]:GetDescendants() do
			if desc:IsA("Seat") then
				desc:GetPropertyChangedSignal("Occupant"):Connect(function()
					local occHum = desc.Occupant
					if not occHum then
						return
					end
					local plr = Players:GetPlayerFromCharacter(occHum.Parent)
					if not plr or occupants[plr] then
						return
					end
					local runtime = trains[id]
					if not runtime or not consists[id] then
						occHum.Sit = false
						return
					end
					local passCount = countConsistPassengers(consists[id])
					local ok = RailDriverRules.canBoard(runtime.doorsOpen, runtime.speed, passCount)
					if not ok then
						occHum.Sit = false
						return
					end
					local diedConn = occHum.Died:Connect(function()
						RailSimulationService.exitPlayer(plr, "died")
					end)
					occupants[plr] = { trainId = id, diedConn = diedConn }
					plr:SetAttribute("RidingTrainId", id)
					plr:SetAttribute("IsTrainDriver", false)
				end)
			end
		end
	end

	if leadCar.PrimaryPart then
		local pp = Instance.new("ProximityPrompt")
		pp.Name = "BoardTrainPrompt"
		pp.ActionText = "Drive Train"
		pp.ObjectText = displayName
		pp.KeyboardKeyCode = Enum.KeyCode.F
		pp.GamepadKeyCode = Enum.KeyCode.ButtonX
		pp.MaxActivationDistance = 14
		pp.RequiresLineOfSight = false
		pp.Parent = leadCar.PrimaryPart
		pp.Triggered:Connect(function(player)
			if occupants[player] then
				RailSimulationService.exitPlayer(player, "prompt")
				return
			end
			RailSimulationService.boardPlayer(player, false, id)
		end)
		table.insert(consist.prompts, pp)
	end
	if resolvedType ~= "Freight" then
		for carIdx = 2, #carList do
			local car = carList[carIdx]
			if car.Name == "RailTrailerCar" and car.PrimaryPart then
				local pp = Instance.new("ProximityPrompt")
				pp.Name = "BoardCoachPrompt"
				pp.ActionText = "Board Coach"
				pp.ObjectText = displayName .. " Coach"
				pp.KeyboardKeyCode = Enum.KeyCode.F
				pp.GamepadKeyCode = Enum.KeyCode.ButtonX
				pp.MaxActivationDistance = 14
				pp.RequiresLineOfSight = false
				pp.Parent = car.PrimaryPart
				pp.Triggered:Connect(function(player)
					if occupants[player] then
						RailSimulationService.exitPlayer(player, "prompt")
						return
					end
					RailSimulationService.boardPlayer(player, true, id)
				end)
				table.insert(consist.prompts, pp)
			end
		end
	end

	consists[id] = consist
	positionConsist(consist)
	ensureSimLoop()
	return id
end

local function stationProbesFor(stn: StationEntry): { { x: number, z: number } }
	local fx, fz = RailPlacementRules.headingVector(stn.heading)
	return {
		{ x = stn.anchorX + fx * 6, z = stn.anchorZ + fz * 6 },
		{ x = stn.anchorX - fx, z = stn.anchorZ - fz },
		{ x = stn.anchorX + fx * 14, z = stn.anchorZ + fz * 14 },
	}
end

local function findPathBetweenStationPair(
	s1: StationEntry,
	s2: StationEntry,
	effectiveSegments: { RailGraphRules.SegmentRef }
): { RailGraphRules.SegmentRef }?
	for _, p1 in stationProbesFor(s1) do
		for _, p2 in stationProbesFor(s2) do
			local found = RailGraphRules.findSegmentPath(effectiveSegments, p1.x, p1.z, p2.x, p2.z, 4)
			if found and #found > 0 then
				return found
			end
		end
	end
	return nil
end

local function buildRouteFromSegmentPath(
	path: { RailGraphRules.SegmentRef },
	effectiveSegments: { RailGraphRules.SegmentRef },
	realSegKeySet: { [string]: boolean }?
): (RailGraphRules.Polyline, { Vector3 }, { string })
	local juncPts: { Vector3 } = {}
	local segKeys: { string } = {}
	for _, seg in path do
		local sk = segKey(seg.x, seg.z, seg.heading)
		if not realSegKeySet or realSegKeySet[sk] then
			table.insert(segKeys, sk)
		end
		local br = RailGraphRules.findJunctionBranches(effectiveSegments, seg)
		if br.straight and br.branch then
			table.insert(juncPts, GridUtil.gridToWorld(seg.x, seg.z, 5.65))
		end
	end
	local halfMap = (Config.MAP_CELLS * Config.GRID_SIZE) * 0.5
	local rawPts = RailGraphRules.chainPoints(path, Config.GRID_SIZE, -halfMap, -halfMap)
	return RailGraphRules.buildPolyline(rawPts), juncPts, segKeys
end

function RailSimulationService.syncNetwork(
	stationList: { StationEntry },
	segmentList: { RailGraphRules.SegmentRef }?,
	lineList: { RailSaveRules.RailLineSave }?,
	pruneBroken: boolean?
)
	if not ReleaseConfig.ENABLE_TRAINS then
		RailSimulationService.clearAll()
		return
	end
	table.clear(citizenPlatforms)
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local rail = if city then city:FindFirstChild("Rail") else nil
	if rail then
		for _, station in stationList do
			local model = rail:FindFirstChild("stn:" .. stationKey(station.anchorX, station.anchorZ))
			if model then
				for _, name in { "Platform", "PlatformEast" } do
					local platform = model:FindFirstChild(name)
					if platform and platform:IsA("BasePart") then
						table.insert(citizenPlatforms, platform)
					end
				end
			end
		end
	end
	local segs = segmentList or {}
	local realSegKeySet: { [string]: boolean } = {}
	for _, seg in segs do
		realSegKeySet[segKey(seg.x, seg.z, seg.heading)] = true
	end
	local effectiveSegs = RailGraphRules.augmentWithStations(segs, stationList)

	-- When demolishing track or stations, remove only consists whose route depended on deleted pieces.
	if pruneBroken then
		local liveSegs: { [string]: boolean } = {}
		for _, seg in segs do
			liveSegs[segKey(seg.x, seg.z, seg.heading)] = true
		end
		local liveStns: { [string]: boolean } = {}
		for _, stn in stationList do
			liveStns[stationKey(stn.anchorX, stn.anchorZ)] = true
		end
		local brokenIds: { string } = {}
		for id, consist in consists do
			local broken = false
			for _, sk in consist.routeSegmentKeys do
				if not liveSegs[sk] then
					broken = true
					break
				end
			end
			if not broken then
				for _, stnKey in consist.routeStationKeys do
					if not liveStns[stnKey] then
						broken = true
						break
					end
				end
			end
			if broken then
				table.insert(brokenIds, id)
			end
		end
		for _, id in brokenIds do
			despawnConsist(id)
		end
	end

	local lines = lineList or {}
	local stationByKey: { [string]: StationEntry } = {}
	for _, stn in stationList do
		stationByKey[stationKey(stn.anchorX, stn.anchorZ)] = stn
	end

	if #lines > 0 then
		-- Drop default auto shuttle or removed lines once explicit lines exist.
		local activeLineSet: { [string]: RailSaveRules.RailLineSave } = {}
		for _, line in lines do
			activeLineSet[line.id] = line
		end
		local staleIds: { string } = {}
		for id, consist in consists do
			if not consist.isPlayerSpawned then
				if not consist.sourceLineId or not activeLineSet[consist.sourceLineId] then
					table.insert(staleIds, id)
				end
			end
		end
		for _, id in staleIds do
			despawnConsist(id)
		end

		for _, line in lines do
			local fullPath: { RailGraphRules.SegmentRef } = {}
			local stnKeys: { string } = {}
			local connected = #line.stopAnchors >= 2 and #segs > 0
			for idx, stop in line.stopAnchors do
				local sk = stationKey(stop.x, stop.z)
				table.insert(stnKeys, sk)
				if idx < #line.stopAnchors then
					local nextStop = line.stopAnchors[idx + 1]
					local sA = stationByKey[sk]
					local sB = stationByKey[stationKey(nextStop.x, nextStop.z)]
					local leg = if sA and sB then findPathBetweenStationPair(sA, sB, effectiveSegs) else nil
					if not leg or #leg == 0 then
						connected = false
						break
					end
					for _, seg in leg do
						if fullPath[#fullPath] ~= seg then
							table.insert(fullPath, seg)
						end
					end
				end
			end
			if connected and #fullPath > 0 then
				local poly, juncPts, segKeys = buildRouteFromSegmentPath(fullPath, effectiveSegs, realSegKeySet)
				local firstStop = line.stopAnchors[1]
				local lastStop = line.stopAnchors[#line.stopAnchors]
				local s1Label = string.format("Station (%d,%d)", firstStop.x, firstStop.z)
				local s2Label = string.format("Station (%d,%d)", lastStop.x, lastStop.z)
				local escapePos = GridUtil.gridToWorld(firstStop.x, firstStop.z, 2)
				local minLead, maxLead, fits = RailSimulationRules.consistBounds(poly.length, 2)
				if fits then
					while
						RailSimulationService.getLineTrainCount(line.id) < line.trainCount
						and RailSimulationService.getActiveCount() < RailSimulationService.getMaxTrains()
					do
						local curOnLine = RailSimulationService.getLineTrainCount(line.id)
						local spawnCandidates = if curOnLine == 0
							then { minLead, (minLead + maxLead) * 0.5, maxLead }
							else { maxLead, (minLead + maxLead) * 0.5, minLead }
						local clearDist = findClearSpawnDistance(poly, 2, spawnCandidates)
						if not clearDist then
							break
						end
						local spawnedId = mountConsist(
							poly,
							escapePos,
							line.dwellSeconds,
							s1Label,
							s2Label,
							"Commuter",
							juncPts,
							2,
							clearDist,
							nil,
							line.id,
							false,
							segKeys,
							stnKeys
						)
						if not spawnedId then
							break
						end
						if curOnLine % 2 == 1 and trains[spawnedId] then
							trains[spawnedId].direction = -1
						end
					end
				end
			end
		end
	else
		-- Preserve zero-config default shuttle when no lines exist and no train is active yet.
		if RailSimulationService.getActiveCount() == 0 and #stationList >= 2 and #segs > 0 then
			local s1, s2 = stationList[1], stationList[2]
			local path = findPathBetweenStationPair(s1, s2, effectiveSegs)
			if path and #path > 0 then
				local poly, juncPts, segKeys = buildRouteFromSegmentPath(path, effectiveSegs, realSegKeySet)
				local s1Label = string.format("Station (%d,%d)", s1.anchorX, s1.anchorZ)
				local s2Label = string.format("Station (%d,%d)", s2.anchorX, s2.anchorZ)
				local stnKeys = {
					stationKey(s1.anchorX, s1.anchorZ),
					stationKey(s2.anchorX, s2.anchorZ),
				}
				mountConsist(
					poly,
					GridUtil.gridToWorld(s1.anchorX, s1.anchorZ, 2),
					8,
					s1Label,
					s2Label,
					"Commuter",
					juncPts,
					2,
					nil,
					nil,
					nil,
					false,
					segKeys,
					stnKeys
				)
			end
		end
	end
end

function RailSimulationService.syncShuttleForStations(
	stationList: { StationEntry },
	segmentList: { RailGraphRules.SegmentRef }?,
	_trainType: RailSimulationRules.TrainType?,
	_carCount: number?
)
	RailSimulationService.syncNetwork(stationList, segmentList, nil, false)
end

function RailSimulationService.despawnAllTrains(): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local ids: { string } = {}
	for id in consists do
		table.insert(ids, id)
	end
	for _, id in ids do
		despawnConsist(id)
	end
	for id in trains do
		RailSimulationService.despawnTrain(id)
	end
	return { ok = true, message = "Trains despawned" }
end

function RailSimulationService.spawnPlayerTrain(
	x: number,
	z: number,
	stationList: { StationEntry },
	segmentList: { RailGraphRules.SegmentRef },
	trainType: RailSimulationRules.TrainType?,
	carCount: number?,
	point: Vector2?,
	trainModelId: string?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if RailSimulationService.getActiveCount() >= RailSimulationService.getMaxTrains() then
		return {
			ok = false,
			message = string.format(
				"Maximum active trains running (%d/%d) — despawn one first",
				RailSimulationService.getActiveCount(),
				RailSimulationService.getMaxTrains()
			),
		}
	end

	local clickedStation: StationEntry? = nil
	for _, stn in stationList do
		local fp = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, stn.kind or "SmallHalt")
		for _, c in fp do
			if c.x == x and c.z == z then
				clickedStation = stn
				break
			end
		end
		if clickedStation then
			break
		end
	end

	local realSegKeySet: { [string]: boolean } = {}
	for _, seg in segmentList do
		realSegKeySet[segKey(seg.x, seg.z, seg.heading)] = true
	end
	local effectiveSegments = RailGraphRules.augmentWithStations(segmentList, stationList)

	local clickedSeg: RailGraphRules.SegmentRef? = nil
	local bestSegDist = math.huge
	for _, seg in effectiveSegments do
		local d = math.abs(seg.x - x) + math.abs(seg.z - z)
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		local onCurve = (seg.shape == "CurveLeft" or seg.shape == "CurveRight") and x == seg.x + fx and z == seg.z + fz
		if (d == 0 or onCurve) and d < bestSegDist then
			bestSegDist = d
			clickedSeg = seg
		end
	end
	if not clickedSeg and not clickedStation then
		local nearDist = math.huge
		for _, seg in effectiveSegments do
			local d = math.abs(seg.x - x) + math.abs(seg.z - z)
			if d <= 1 and d < nearDist then
				nearDist = d
				clickedSeg = seg
			end
		end
	end
	if not clickedSeg and clickedStation then
		for _, probe in stationProbesFor(clickedStation) do
			for _, seg in effectiveSegments do
				if math.abs(seg.x - probe.x) + math.abs(seg.z - probe.z) <= 2 then
					clickedSeg = seg
					break
				end
			end
			if clickedSeg then
				break
			end
		end
	end

	if not clickedStation and not clickedSeg then
		return { ok = false, message = "Click a placed train station or rail track to spawn a train" }
	end

	local halfMap = (Config.MAP_CELLS * Config.GRID_SIZE) * 0.5
	local rawPts: { RailGraphRules.Point2D } = {}
	local juncPts: { Vector3 } = {}
	local segKeys: { string } = {}
	local stnKeys: { string } = {}
	if clickedStation then
		table.insert(stnKeys, stationKey(clickedStation.anchorX, clickedStation.anchorZ))
	end
	local escapePos = GridUtil.gridToWorld(x, z, 2)

	local function isSegLinked(a: RailGraphRules.SegmentRef, b: RailGraphRules.SegmentRef): boolean
		if RailPlacementRules.areConnected(a :: any, b :: any) then
			return true
		end
		if
			(a.shape == "Straight" or a.shape == "LevelCrossing")
			and (b.shape == "Straight" or b.shape == "LevelCrossing")
			and math.abs(a.heading - b.heading) == 180
		then
			local ax, az = RailPlacementRules.nextCell(a.x, a.z, a.heading, a.shape)
			if ax == b.x and az == b.z then
				return true
			end
			local fx, fz = RailPlacementRules.headingVector(a.heading)
			if a.x - fx == b.x and a.z - fz == b.z then
				return true
			end
		end
		return false
	end

	if clickedSeg then
		local chain: { RailGraphRules.SegmentRef } = { clickedSeg }
		local visited: { [RailGraphRules.SegmentRef]: boolean } = { [clickedSeg] = true }
		local cur = clickedSeg
		for _ = 1, #effectiveSegments do
			local nextSeg: RailGraphRules.SegmentRef? = nil
			for _, cand in effectiveSegments do
				if not visited[cand] and isSegLinked(cur, cand) then
					nextSeg = cand
					break
				end
			end
			if not nextSeg then
				break
			end
			visited[nextSeg] = true
			table.insert(chain, nextSeg)
			cur = nextSeg
		end
		local backCur = chain[1]
		for _ = 1, #effectiveSegments do
			local prevSeg: RailGraphRules.SegmentRef? = nil
			for _, cand in effectiveSegments do
				if not visited[cand] and isSegLinked(cand, backCur) then
					prevSeg = cand
					break
				end
			end
			if not prevSeg then
				break
			end
			visited[prevSeg] = true
			table.insert(chain, 1, prevSeg)
			backCur = prevSeg
		end
		for _, seg in chain do
			local sk = segKey(seg.x, seg.z, seg.heading)
			if realSegKeySet[sk] then
				table.insert(segKeys, sk)
			end
			local br = RailGraphRules.findJunctionBranches(effectiveSegments, seg)
			if br.straight and br.branch then
				table.insert(juncPts, GridUtil.gridToWorld(seg.x, seg.z, 5.65))
			end
		end
		rawPts = RailGraphRules.chainPoints(chain, Config.GRID_SIZE, -halfMap, -halfMap)
		escapePos = GridUtil.gridToWorld(clickedSeg.x, clickedSeg.z, 2)
	end

	local poly = RailGraphRules.buildPolyline(rawPts)
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local _, _, polyFits = RailSimulationRules.consistBounds(poly.length, cars)
	if not polyFits then
		if clickedStation then
			poly = RailGraphRules.buildPolyline(
				RailGraphRules.stationCenterlinePoints(
					clickedStation.anchorX,
					clickedStation.anchorZ,
					clickedStation.heading,
					RailPlacementRules.SMALL_HALT_LENGTH,
					Config.GRID_SIZE,
					-halfMap,
					-halfMap
				)
			)
			escapePos = GridUtil.gridToWorld(clickedStation.anchorX, clickedStation.anchorZ, 2)
		end
	end

	local minLead, maxLead, fits = RailSimulationRules.consistBounds(poly.length, cars)
	if not fits then
		return { ok = false, message = string.format("Build a longer connected track for a %d-car train", cars) }
	end
	local click = GridUtil.gridToWorld(x, z, 0)
	local distance =
		RailGraphRules.closestDistance(poly, if point then point.X else click.X, if point then point.Y else click.Z)
	-- Face the other way near a buffer if that keeps the cab closer to the click.
	local reverseDistance = poly.length - distance
	if
		math.abs(reverseDistance - math.clamp(reverseDistance, minLead, maxLead))
		< math.abs(distance - math.clamp(distance, minLead, maxLead))
	then
		local reversed = {}
		for i = #poly.points, 1, -1 do
			table.insert(reversed, poly.points[i])
		end
		poly = RailGraphRules.buildPolyline(reversed)
		distance = reverseDistance
	end

	local clearDist = findClearSpawnDistance(poly, cars, {
		distance,
		distance + 40,
		distance - 40,
		distance + 80,
		distance - 80,
	})
	if not clearDist then
		return {
			ok = false,
			message = "Track section is occupied by another train — click an open stretch",
		}
	end

	local label = if clickedStation
		then string.format(
			"%s (%d,%d)",
			clickedStation.kind or "Station",
			clickedStation.anchorX,
			clickedStation.anchorZ
		)
		else "Shuttle Line"
	local spawnedId = mountConsist(
		poly,
		escapePos,
		12,
		label,
		label,
		trainType,
		juncPts,
		cars,
		clearDist,
		trainModelId,
		nil,
		true,
		segKeys,
		stnKeys
	)
	if not spawnedId then
		return {
			ok = false,
			message = string.format("Build a longer track before spawning a %d-car train", cars),
		}
	end
	if trains[spawnedId] then
		trains[spawnedId].doorsOpen = true
		trains[spawnedId].dwellTimer = 12
	end
	return {
		ok = true,
		message = string.format(
			"Train spawned (%d/%d active) — switch to Citizen (M) and click Drive Train or press F",
			RailSimulationService.getActiveCount(),
			RailSimulationService.getMaxTrains()
		),
	}
end

return RailSimulationService
