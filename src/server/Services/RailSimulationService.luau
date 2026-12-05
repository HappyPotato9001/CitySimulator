--!strict
--[[
	Server-authoritative transient train simulation, block locking, shuttle dwell,
	and compact state snapshot generation (no raw CFrame replication).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local RailSimulationService = {}

export type TrainState = "Dwelling" | "Running" | "Held" | "Stopped"

export type TrainRuntime = {
	id: string,
	lineId: string,
	trainType: RailSimulationRules.TrainType,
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

local trains: { [string]: TrainRuntime } = {}
local blockLocks: { [string]: string } = {}
local nextTrainSeq = 0
local shuttleConn: RBXScriptConnection? = nil
local shuttleModels: { Instance } = {}
local shuttleCars: { Model } = {}
local shuttleGangways: { BasePart } = {}
local activeShuttleId: string? = nil
local occupants: { [Player]: { trainId: string, diedConn: RBXScriptConnection? } } = {}
local activeDriver: Player? = nil
local lastDriverSeq = 0
local lastInputAt = 0
local lastHornAt = 0
local driverThrottle = 0
local driverBrake = 0
local driverLightsOn = true
local driverReverser = 1
local driverEmergencyRequested = false
local driverEmergencyLatched = false
local driverAtpActive = false
local driverDeadmanActive = false
local doorProgress = 1.0
local wheelDistance = 0
local activePoly: RailGraphRules.Polyline? = nil
local activePlatformSide = -1
local currentCurveLimit = RailDriverRules.CRUISE_SPEED
local safeEscapePos: Vector3? = nil
local hooksConnected = false
local simClock = 0
local lowQualityMode = false
local junctionAhead = false
local junctionPreferBranch = false
local junctionWorldPoints: { Vector3 } = {}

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

local function clearOccupantState(player: Player)
	local rec = occupants[player]
	if rec and rec.diedConn then
		rec.diedConn:Disconnect()
	end
	occupants[player] = nil
	player:SetAttribute("RidingTrainId", nil)
	player:SetAttribute("DrivingTrain", nil)
	player:SetAttribute("IsTrainDriver", nil)
	if activeDriver == player then
		activeDriver = nil
		lastDriverSeq = 0
		lastHornAt = 0
		driverThrottle = 0
		driverBrake = 0
		driverReverser = 1
		driverEmergencyRequested = false
		driverEmergencyLatched = false
		driverAtpActive = false
		driverDeadmanActive = false
	end
end

function RailSimulationService.exitPlayer(player: Player, _reason: string?)
	local rec = occupants[player]
	if not rec and player:GetAttribute("RidingTrainId") == nil then
		return
	end
	clearOccupantState(player)
	local char = player.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum and hum.SeatPart then
		local seat = hum.SeatPart
		hum.Sit = false
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		local ground = safeEscapePos or Vector3.new(0, 6, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = CFrame.new(ground + Vector3.new(0, 4, 0))
	end
end

local function evacuateAllOccupants()
	local list: { Player } = {}
	for player in occupants do
		table.insert(list, player)
	end
	for _, player in list do
		RailSimulationService.exitPlayer(player, "evacuate")
	end
end

local function stopShuttleLoop()
	evacuateAllOccupants()
	if shuttleConn then
		shuttleConn:Disconnect()
		shuttleConn = nil
	end
	for _, model in shuttleModels do
		model:Destroy()
	end
	shuttleModels = {}
	shuttleCars = {}
	shuttleGangways = {}
	activePoly = nil
	wheelDistance = 0
	doorProgress = 1.0
	junctionAhead = false
	junctionPreferBranch = false
	junctionWorldPoints = {}
	if activeShuttleId then
		RailSimulationService.despawnTrain(activeShuttleId)
		activeShuttleId = nil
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
	stopShuttleLoop()
	for id in trains do
		RailSimulationRules.releaseBlocks(blockLocks, id, nil)
	end
	trains = {}
	blockLocks = {}
	nextTrainSeq = 0
	simClock = 0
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

function RailSimulationService.spawnShuttle(
	lineId: string,
	routeLength: number,
	dwellSeconds: number?,
	trainType: RailSimulationRules.TrainType?,
	carCount: number?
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
	local startBlock = lineId .. ":0"
	if not RailSimulationRules.tryReserveBlocks(blockLocks, id, { startBlock }) then
		return nil
	end
	local resolvedType: RailSimulationRules.TrainType = if trainType == "Express"
		then "Express"
		elseif trainType == "Freight" then "Freight"
		else "Commuter"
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
		ownedBlocks = { startBlock },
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

function RailSimulationService.step(dt: number, simPaused: boolean)
	if not ReleaseConfig.ENABLE_TRAINS or simPaused then
		return
	end
	local clampedDt = math.clamp(dt, 0, 0.25)
	if clampedDt <= 0 then
		return
	end
	simClock += clampedDt
	for _, train in trains do
		local minLead, maxLead, fits = RailSimulationRules.consistBounds(train.routeLength, train.carCount)
		local profile = RailSimulationRules.profileForType(train.trainType)
		local curveLim = profile.cruiseSpeed
		local rawGrade = 0
		if activePoly then
			local _, _, cLim = RailGraphRules.sampleCurvatureAndBank(activePoly, train.distance)
			local _, g = RailGraphRules.sampleGrade(activePoly, train.distance)
			curveLim = if cLim < 16 then cLim else profile.cruiseSpeed
			rawGrade = g
		end
		currentCurveLimit = curveLim

		doorProgress = RailSimulationRules.stepDoorProgress(doorProgress, train.doorsOpen, clampedDt)

		if activeDriver and train.id == activeShuttleId then
			local age = os.clock() - lastInputAt
			local dirSign = if driverReverser == 0 then train.direction else driverReverser
			local targetDist = if dirSign >= 0 then maxLead else minLead
			local remDist = math.max(0, math.abs(targetDist - train.distance))
			local sigAspect = RailSimulationRules.resolveSignalAspect(remDist, train.speed, train.state == "Held")
			local activeLimit = math.min(curveLim, RailSimulationRules.signalSpeedLimit(sigAspect, curveLim))

			local nextSpd, ebLatched, atpAct, deadmanAct =
				RailDriverRules.stepTrainPhysics(train.speed, driverThrottle, driverBrake, clampedDt, {
					speedLimit = activeLimit,
					gradeSlope = rawGrade * dirSign,
					signalAspect = sigAspect,
					distToRed = remDist,
					doorsLocked = train.doorsOpen or doorProgress > 0.02,
					emergencyRequested = driverEmergencyRequested,
					emergencyLatched = driverEmergencyLatched,
					reverser = driverReverser,
					inputAge = age,
				})
			train.speed = nextSpd
			driverEmergencyLatched = ebLatched
			driverAtpActive = atpAct
			driverDeadmanActive = deadmanAct

			local nextDist = train.distance + nextSpd * clampedDt * dirSign
			wheelDistance += nextSpd * clampedDt * dirSign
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
				elseif doorProgress > 0.02 then "Doors Closing"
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
				doorProgress,
				train.boardDuration
			)
			train.dwellPhase = nextPhase
			train.dwellTimer = nextTimer
			train.doorsOpen = wantDoors
			train.dwellStatus = statusTxt
			if prevPhase ~= "DoorsClosing" and nextPhase == "DoorsClosing" then
				for _, m in shuttleModels do
					if m.Name == "RailPowerCar" then
						m:SetAttribute("TrainDoorBell", simClock)
					end
				end
			end
			if prevPhase ~= "Turnaround" and nextPhase == "Turnaround" then
				-- Flip travel direction during cab changeover so headlamps & tail lamps swap before departure.
				train.direction = -train.direction
			end
			if nextPhase == "Ready" then
				local targetBlock = train.lineId .. ":shuttle"
				if RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { targetBlock }) then
					train.doorsOpen = false
					train.state = "Running"
					train.dwellStatus = "Running"
					train.lastDeparture = simClock
					local schStatus = RailSimulationRules.scheduleStatus(simClock, train.scheduledDeparture)
					train.scheduleStatus = schStatus
					table.insert(train.ownedBlocks, targetBlock)
				else
					train.state = "Held"
					train.dwellStatus = "Held at Signal"
				end
			end
		elseif train.state == "Held" then
			train.speed = 0
			train.doorsOpen = false
			train.dwellStatus = "Held at Signal"
			local targetBlock = train.lineId .. ":shuttle"
			if RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { targetBlock }) then
				train.doorsOpen = false
				train.state = "Running"
				train.dwellStatus = "Running"
				train.lastDeparture = simClock
				table.insert(train.ownedBlocks, targetBlock)
			end
		elseif train.state == "Running" then
			if train.doorsOpen or doorProgress > 0.02 then
				train.speed = 0
			else
				local targetDist = if train.direction == 1 then maxLead else minLead
				local remDist = math.max(0, math.abs(targetDist - train.distance))
				local sigAspect = RailSimulationRules.resolveSignalAspect(remDist, train.speed, false)
				local speedLim = math.min(curveLim, RailSimulationRules.signalSpeedLimit(sigAspect, curveLim))
				local travelLen = if fits then math.max(0, maxLead - minLead) else 0
				local progress = if train.direction == 1 then (train.distance - minLead) else (maxLead - train.distance)
				local nextProg, nextSpd, arrived =
					RailSimulationRules.stepKinematics(progress, train.speed, travelLen, clampedDt, speedLim)
				train.speed = nextSpd
				train.dwellStatus = "Running"
				wheelDistance += nextSpd * clampedDt * train.direction
				train.distance = if train.direction == 1 then (minLead + nextProg) else (maxLead - nextProg)
				if arrived then
					local prevSched = train.scheduledDeparture
					local schedText = RailSimulationRules.scheduleStatus(simClock, prevSched)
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
					local keepBlock = if train.direction == 1 then train.lineId .. ":end" else train.lineId .. ":0"
					RailSimulationRules.releaseBlocks(blockLocks, train.id, nil)
					RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { keepBlock })
					train.ownedBlocks = { keepBlock }
				end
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
	if not ReleaseConfig.ENABLE_TRAINS or player ~= activeDriver or not activeShuttleId then
		return
	end
	local ok =
		RailDriverRules.validateControl(seq, lastDriverSeq, throttle, brake, doors, lights, horn, reverser, emergency)
	if not ok then
		return
	end
	lastDriverSeq = seq
	lastInputAt = os.clock()
	driverThrottle = throttle
	driverBrake = brake
	driverLightsOn = lights
	driverEmergencyRequested = (emergency == true)
	for _, model in shuttleModels do
		if model.Name == "RailPowerCar" then
			for _, desc in model:GetDescendants() do
				if desc:IsA("BasePart") and desc.Name == "Headlamp" then
					desc.Material = if lights then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
			end
		end
	end
	local train = trains[activeShuttleId]
	if train then
		if reverser ~= nil then
			local nextRev, revOk = RailDriverRules.resolveReverser(driverReverser, reverser, train.speed)
			if revOk then
				driverReverser = nextRev
				if nextRev ~= 0 then
					train.direction = nextRev
				end
			end
		end
		local minLead, maxLead = RailSimulationRules.consistBounds(train.routeLength, train.carCount)
		local atBerth = (train.distance - minLead) <= 6 or (maxLead - train.distance) <= 6
		if doors and RailDriverRules.canOpenDoors(train.speed, atBerth) then
			train.doorsOpen = true
		elseif not doors then
			train.doorsOpen = false
		end
	end
	if horn then
		local now = os.clock()
		if now - lastHornAt >= RailDriverRules.HORN_COOLDOWN then
			lastHornAt = now
			for _, model in shuttleModels do
				if model.Name == "RailPowerCar" then
					model:SetAttribute("HornPulse", now)
				end
			end
		end
	end
end

function RailSimulationService.boardPlayer(player: Player): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if occupants[player] then
		return { ok = true, message = "Already aboard train" }
	end
	local id = activeShuttleId
	local runtime = if id then trains[id] else nil
	local leadCar = shuttleCars[1]
	local coachCar = shuttleCars[2]
	if not id or not runtime or not leadCar or not leadCar.PrimaryPart then
		return { ok = false, message = "No active train nearby" }
	end
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end
	local leadDist = (hrp.Position - leadCar.PrimaryPart.Position).Magnitude
	local coachDist = if coachCar and coachCar.PrimaryPart
		then (hrp.Position - coachCar.PrimaryPart.Position).Magnitude
		else math.huge
	if math.min(leadDist, coachDist) > 28 then
		return { ok = false, message = "Walk closer to a stopped train to board" }
	end
	local passCount = 0
	for p in occupants do
		if p ~= activeDriver then
			passCount += 1
		end
	end
	local seatCheckCount = if activeDriver == nil then 0 else passCount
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
	occupants[player] = { trainId = id, diedConn = diedConn }
	player:SetAttribute("RidingTrainId", id)
	if activeDriver == nil then
		activeDriver = player
		lastDriverSeq = 0
		lastInputAt = os.clock()
		driverThrottle = 0
		driverBrake = 0
		driverLightsOn = true
		driverReverser = runtime.direction
		driverEmergencyRequested = false
		driverEmergencyLatched = false
		driverAtpActive = false
		driverDeadmanActive = false
		player:SetAttribute("DrivingTrain", true)
		player:SetAttribute("IsTrainDriver", true)
		return { ok = true, message = "Driving train — W/S notches, R reverser, V view, F exit" }
	end
	player:SetAttribute("IsTrainDriver", false)
	if hum then
		for idx = 2, #shuttleCars do
			local seated = false
			for _, desc in shuttleCars[idx]:GetDescendants() do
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
	if player ~= activeDriver then
		return { ok = false, message = "Only the active driver can throw a track switch" }
	end
	junctionPreferBranch = not junctionPreferBranch
	local label = if junctionPreferBranch then "Branch" else "Straight"
	return { ok = true, message = "Switch set to " .. label }
end

local function mountShuttle(
	poly: RailGraphRules.Polyline,
	escapePos: Vector3,
	dwell: number?,
	startLabel: string?,
	endLabel: string?,
	trainType: RailSimulationRules.TrainType?,
	junctionPts: { Vector3 }?,
	carCount: number?
): string?
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local _, _, polyFits = RailSimulationRules.consistBounds(poly.length, cars)
	if not polyFits then
		return nil
	end
	safeEscapePos = escapePos
	activePoly = poly
	wheelDistance = 0
	doorProgress = 1.0
	activePlatformSide = -1
	junctionAhead = false
	junctionPreferBranch = false
	junctionWorldPoints = junctionPts or {}
	local resolvedType: RailSimulationRules.TrainType = if trainType == "Express"
		then "Express"
		elseif trainType == "Freight" then "Freight"
		else "Commuter"
	local id = RailSimulationService.spawnShuttle("shuttle_1", poly.length, dwell or 8, resolvedType, cars)
	if not id then
		return nil
	end
	activeShuttleId = id

	local folder = ensureTrainsFolder()
	local leadCar = if resolvedType == "Freight"
		then RailModelKit.buildFreightLocomotive(1, "Medium")
		else RailModelKit.buildPowerCar(1, "Medium", resolvedType)
	leadCar.Parent = folder
	shuttleCars = { leadCar }
	shuttleModels = { leadCar }
	shuttleGangways = {}

	for carIdx = 2, cars do
		local trailingCar: Model
		if resolvedType == "Freight" then
			trailingCar = RailModelKit.buildContainerFlatcar(carIdx, "Medium", true)
		elseif carIdx == cars and cars >= 3 then
			trailingCar = RailModelKit.buildPowerCar(carIdx, "Medium", resolvedType)
			trailingCar:SetAttribute("ReverseOriented", true)
		else
			trailingCar = RailModelKit.buildTrailerCar(carIdx, "Medium", resolvedType)
		end
		trailingCar.Parent = folder
		table.insert(shuttleCars, trailingCar)
		table.insert(shuttleModels, trailingCar)

		local gw = Instance.new("Part")
		gw.Name = if carIdx == 2 then "Gangway" else "Gangway_" .. tostring(carIdx - 1)
		gw.Size = Vector3.new(3.8, 5.4, 3.6)
		gw.Color = Color3.fromRGB(36, 39, 46)
		gw.Material = Enum.Material.Fabric
		gw.Anchored = true
		gw.CanCollide = false
		gw.Parent = folder
		table.insert(shuttleGangways, gw)
		table.insert(shuttleModels, gw)
	end

	local coachCar = shuttleCars[2]
	for carIdx = 2, #shuttleCars do
		for _, desc in shuttleCars[carIdx]:GetDescendants() do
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
					if not runtime then
						occHum.Sit = false
						return
					end
					local passCount = 0
					for p in occupants do
						if p ~= activeDriver then
							passCount += 1
						end
					end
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

	local prompt: ProximityPrompt? = nil
	if leadCar.PrimaryPart then
		local pp = Instance.new("ProximityPrompt")
		pp.Name = "BoardTrainPrompt"
		pp.ActionText = "Drive Train"
		pp.ObjectText = if resolvedType == "Freight"
			then "Freight Locomotive"
			elseif resolvedType == "Express" then "Express Train"
			else "Commuter Train"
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
			RailSimulationService.boardPlayer(player)
		end)
		prompt = pp
	end

	local function carCFrame(dist: number, halfWheelbase: number): CFrame
		local clamped = math.clamp(dist, 0, poly.length)
		local cx, cz, dx, dz = RailGraphRules.sampleBogieChord(poly, clamped, halfWheelbase)
		local elevY, gradeSlope = RailGraphRules.sampleGrade(poly, clamped)
		local p = Vector3.new(cx, 5.65 + elevY, cz)
		local base = CFrame.lookAt(p, p + Vector3.new(dx, 0, dz), Vector3.yAxis)
		local pitch = math.asin(math.clamp(gradeSlope, -0.5, 0.5))
		return base * CFrame.Angles(pitch, 0, 0)
	end

	local function animateCarDetails(model: Model, carCf: CFrame, spinAngle: number)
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
						local openAmt = if dSide == activePlatformSide then doorProgress else 0
						local zSlide = (if bz < 0 then -1 else 1) * openAmt * 3.4
						local xRecess = -dSide * openAmt * 0.14
						desc.CFrame = carCf * CFrame.new(bx + xRecess, by, bz + zSlide)
						if string.find(desc.Name, "Glass") == nil then
							desc.CanCollide = (openAmt < 0.35)
						end
					end
				end
			end
		end
	end

	local lastLampDir = 0
	local function updateHeadlamps(dir: number, leadCf: CFrame)
		if dir == lastLampDir then
			return
		end
		lastLampDir = dir
		local warm = Color3.fromRGB(255, 240, 200)
		local tail = Color3.fromRGB(235, 65, 65)
		for _, desc in leadCar:GetDescendants() do
			if desc:IsA("BasePart") and desc.Name == "Headlamp" then
				local dot = (desc.Position - leadCf.Position):Dot(leadCf.LookVector) * dir
				desc.Color = if dot > 0 then warm else tail
			end
		end
	end

	local function positionShuttle()
		local runtime = trains[id]
		if not runtime then
			return
		end
		local carDists = RailSimulationRules.consistCarDistances(runtime.distance, poly.length, runtime.carCount)
		local leadDist = carDists[1]
		local spinAngle = RailSimulationRules.wheelSpinAngle(wheelDistance)
		local carCfs: { CFrame } = table.create(#shuttleCars)
		for carIdx, model in shuttleCars do
			local hwb = if carIdx == 1
				then RailSimulationRules.LEAD_HALF_WHEELBASE
				else RailSimulationRules.TRAILER_HALF_WHEELBASE
			local rawCf = carCFrame(carDists[carIdx] or leadDist, hwb)
			local cf = if model:GetAttribute("ReverseOriented") == true
				then rawCf * CFrame.Angles(0, math.pi, 0)
				else rawCf
			local offYAttr = model:GetAttribute("PrimaryOffsetY")
			local offY = if typeof(offYAttr) == "number" then offYAttr else 0
			model:PivotTo(cf * CFrame.new(0, offY, 0))
			animateCarDetails(model, cf, spinAngle)
			carCfs[carIdx] = cf
			if carIdx >= 2 and shuttleGangways[carIdx - 1] then
				local prevPos = carCfs[carIdx - 1].Position
				local sep = prevPos - cf.Position
				if sep.Magnitude > 0.1 then
					shuttleGangways[carIdx - 1].CFrame = CFrame.lookAt((prevPos + cf.Position) * 0.5, prevPos)
				end
			end
		end
		local leadCf = carCfs[1]
		local coachCf = carCfs[2] or leadCf
		local minLeadPos, maxLeadPos = RailSimulationRules.consistBounds(poly.length, runtime.carCount)
		local travelDir = if activeDriver
			then (if driverReverser == 0 then 1 else driverReverser)
			else runtime.direction
		local targetDist = if travelDir >= 0 then maxLeadPos else minLeadPos
		local remDist = math.max(0, math.abs(targetDist - leadDist))
		local distToStart = math.abs(leadDist - minLeadPos)
		local distToEnd = math.abs(maxLeadPos - leadDist)
		local nearestBerthDist = math.min(distToStart, distToEnd)
		local signedBerthOff = if distToEnd <= distToStart then (leadDist - maxLeadPos) else (minLeadPos - leadDist)
		local stopMsg, stopGrade = RailDriverRules.stopPositionGrade(signedBerthOff, runtime.speed)
		local _, stopAligned = RailDriverRules.stationStopFeedback(nearestBerthDist, signedBerthOff, runtime.speed)
		local signalAspect = RailSimulationRules.resolveSignalAspect(remDist, runtime.speed, runtime.state == "Held")
		local speedLim =
			math.min(currentCurveLimit, RailSimulationRules.signalSpeedLimit(signalAspect, currentCurveLimit))
		local nextStationName = if travelDir >= 0
			then (endLabel or "East Terminus")
			else (startLabel or "West Terminus")
		local departsIn = if runtime.scheduledDeparture
			then math.max(0, math.ceil(runtime.scheduledDeparture - simClock))
			else 0

		leadCar:SetAttribute("TrainSpeed", runtime.speed)
		leadCar:SetAttribute("TrainSpeedLimit", speedLim)
		leadCar:SetAttribute("TrainType", runtime.trainType)
		leadCar:SetAttribute("TrainLeadDist", leadDist)
		leadCar:SetAttribute("TrainRouteLength", poly.length)
		leadCar:SetAttribute(
			"TrainProgress",
			math.clamp((leadDist - minLeadPos) / math.max(1, maxLeadPos - minLeadPos), 0, 1)
		)
		leadCar:SetAttribute("TrainDoorSide", if activePlatformSide == -1 then "Left" else "Right")
		leadCar:SetAttribute("TrainStartLabel", startLabel or "West Terminus")
		leadCar:SetAttribute("TrainEndLabel", endLabel or "East Terminus")
		local nearJunc = false
		for _, jp in junctionWorldPoints do
			if (leadCf.Position - jp).Magnitude <= 40 then
				nearJunc = true
				break
			end
		end
		junctionAhead = nearJunc
		leadCar:SetAttribute("TrainJunctionAhead", junctionAhead)
		leadCar:SetAttribute("TrainJunctionBranch", if junctionPreferBranch then "Branch" else "Straight")
		leadCar:SetAttribute("TrainDirection", travelDir)
		leadCar:SetAttribute("TrainReverser", driverReverser)
		leadCar:SetAttribute("TrainDoorsOpen", runtime.doorsOpen)
		leadCar:SetAttribute("TrainDoorProgress", doorProgress)
		leadCar:SetAttribute("TrainState", runtime.state)
		leadCar:SetAttribute("TrainHasDriver", activeDriver ~= nil)
		leadCar:SetAttribute("TrainLightsOn", driverLightsOn)
		leadCar:SetAttribute("TrainName", "Express Shuttle")
		leadCar:SetAttribute("TrainNextStation", nextStationName)
		leadCar:SetAttribute("TrainNextDistance", remDist)
		leadCar:SetAttribute("TrainScheduleStatus", runtime.scheduleStatus)
		leadCar:SetAttribute("TrainDwellStatus", runtime.dwellStatus)
		leadCar:SetAttribute("TrainServicePattern", runtime.servicePattern)
		leadCar:SetAttribute("TrainDepartsIn", departsIn)
		leadCar:SetAttribute("TrainAtBerth", stopAligned)
		leadCar:SetAttribute("TrainStopOffset", signedBerthOff)
		leadCar:SetAttribute("TrainStopGrade", stopGrade)
		leadCar:SetAttribute("TrainStopStatus", stopMsg)
		leadCar:SetAttribute("TrainSignal", signalAspect)
		leadCar:SetAttribute("TrainAtpActive", driverAtpActive)
		leadCar:SetAttribute("TrainDeadmanWarn", driverDeadmanActive)
		leadCar:SetAttribute("TrainEmergencyLatched", driverEmergencyLatched)
		for _, desc in leadCar:GetDescendants() do
			if desc:IsA("BasePart") and desc.Name == "DestBoard" then
				setDestBoardText(
					desc,
					Enum.NormalId.Front,
					string.format("%s · %s", runtime.servicePattern, nextStationName)
				)
			end
		end
		local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
		local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
		if railFolder then
			local boardText = if runtime.state == "Dwelling"
				then string.format(
					"%s -> %s\n%s · %s · %02ds",
					runtime.servicePattern,
					nextStationName,
					runtime.scheduleStatus,
					runtime.dwellStatus,
					departsIn
				)
				else string.format("%s -> %s\n%s", runtime.servicePattern, nextStationName, runtime.scheduleStatus)
			for _, desc in railFolder:GetDescendants() do
				if desc:IsA("BasePart") and desc.Name == "DestBoard" and not desc:IsDescendantOf(leadCar) then
					setDestBoardText(desc, Enum.NormalId.Front, boardText)
				end
			end
		end
		updateHeadlamps(travelDir, leadCf)
		if prompt then
			prompt.ActionText = if activeDriver ~= nil then "Board Train" else "Drive Train"
			prompt.Enabled = runtime.doorsOpen and runtime.speed <= 0.1
		end
		local toUnregister: { Player } = {}
		for player in occupants do
			local char = player.Character
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
			if player == activeDriver then
				if hrp and hrp:IsA("BasePart") then
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.CFrame = leadCf * CFrame.new(0, -1, 0)
				end
			else
				local seatedInCoach = hum ~= nil and hum.SeatPart ~= nil and hum.SeatPart:IsDescendantOf(coachCar)
				if not seatedInCoach then
					if runtime.doorsOpen and runtime.speed <= 0.1 then
						if
							hrp
							and hrp:IsA("BasePart")
							and (hrp.Position - (coachCf * CFrame.new(0, -2.0, 0)).Position).Magnitude > 16
						then
							table.insert(toUnregister, player)
						end
					elseif hrp and hrp:IsA("BasePart") then
						hrp.AssemblyLinearVelocity = Vector3.zero
						hrp.CFrame = coachCf * CFrame.new(0, -2.0, 0)
					end
				end
			end
		end
		for _, player in toUnregister do
			clearOccupantState(player)
		end
	end

	positionShuttle()
	shuttleConn = RunService.Heartbeat:Connect(function(dt)
		RailSimulationService.step(dt, false)
		positionShuttle()
	end)
	return id
end

function RailSimulationService.syncShuttleForStations(
	stationList: { { anchorX: number, anchorZ: number, heading: number } },
	segmentList: { RailGraphRules.SegmentRef }?,
	trainType: RailSimulationRules.TrainType?,
	carCount: number?
)
	stopShuttleLoop()
	if not ReleaseConfig.ENABLE_TRAINS or #stationList < 2 or not segmentList or #segmentList == 0 then
		return
	end
	local s1, s2 = stationList[1], stationList[2]
	local function findPathBetweenStations(): { RailGraphRules.SegmentRef }?
		local fx1, fz1 = RailPlacementRules.headingVector(s1.heading)
		local fx2, fz2 = RailPlacementRules.headingVector(s2.heading)
		local probes1 = {
			{ x = s1.anchorX - fx1, z = s1.anchorZ - fz1 },
			{ x = s1.anchorX + fx1 * 6, z = s1.anchorZ + fz1 * 6 },
			{ x = s1.anchorX + fx1 * 14, z = s1.anchorZ + fz1 * 14 },
		}
		local probes2 = {
			{ x = s2.anchorX - fx2, z = s2.anchorZ - fz2 },
			{ x = s2.anchorX + fx2 * 6, z = s2.anchorZ + fz2 * 6 },
			{ x = s2.anchorX + fx2 * 14, z = s2.anchorZ + fz2 * 14 },
		}
		for _, p1 in probes1 do
			for _, p2 in probes2 do
				local found = RailGraphRules.findSegmentPath(segmentList, p1.x, p1.z, p2.x, p2.z, 4)
				if found and #found > 0 then
					return found
				end
			end
		end
		return nil
	end

	local path = findPathBetweenStations()
	if not path then
		-- Strict on-track invariant: never spawn a train across unconnected grass.
		return
	end

	local juncPts: { Vector3 } = {}
	for _, seg in path do
		local br = RailGraphRules.findJunctionBranches(segmentList, seg)
		if br.straight and br.branch then
			table.insert(juncPts, GridUtil.gridToWorld(seg.x, seg.z, 5.65))
		end
	end

	local halfMap = (Config.MAP_CELLS * Config.GRID_SIZE) * 0.5
	local rawPts = RailGraphRules.chainPoints(path, Config.GRID_SIZE, -halfMap, -halfMap)

	local poly = RailGraphRules.buildPolyline(rawPts)
	local s1Label = string.format("Station (%d,%d)", s1.anchorX, s1.anchorZ)
	local s2Label = string.format("Station (%d,%d)", s2.anchorX, s2.anchorZ)
	mountShuttle(
		poly,
		GridUtil.gridToWorld(s1.anchorX, s1.anchorZ, 2),
		8,
		s1Label,
		s2Label,
		trainType,
		juncPts,
		carCount
	)
end

function RailSimulationService.despawnAllTrains(): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	stopShuttleLoop()
	return { ok = true, message = "Trains despawned" }
end

function RailSimulationService.spawnPlayerTrain(
	x: number,
	z: number,
	stationList: {
		{
			anchorX: number,
			anchorZ: number,
			heading: number,
			kind: string?,
		}
	},
	segmentList: { RailGraphRules.SegmentRef },
	trainType: RailSimulationRules.TrainType?,
	carCount: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if RailSimulationService.getActiveCount() >= RailSimulationService.getMaxTrains() then
		return { ok = false, message = "Maximum active trains already running" }
	end

	local clickedStation: { anchorX: number, anchorZ: number, heading: number, kind: string? }? = nil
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

	local clickedSeg: RailGraphRules.SegmentRef? = nil
	local bestSegDist = 3
	for _, seg in segmentList do
		local d = math.abs(seg.x - x) + math.abs(seg.z - z)
		if d < bestSegDist then
			bestSegDist = d
			clickedSeg = seg
		end
	end

	if not clickedStation and not clickedSeg then
		return { ok = false, message = "Click a placed train station or rail track to spawn a train" }
	end

	if #stationList >= 2 then
		RailSimulationService.syncShuttleForStations(stationList, segmentList, trainType, carCount)
		if activeShuttleId then
			return { ok = true, message = "Train spawned at station — switch to Citizen (M) and press F to drive" }
		end
	end

	local halfMap = (Config.MAP_CELLS * Config.GRID_SIZE) * 0.5
	local rawPts: { RailGraphRules.Point2D } = {}
	local juncPts: { Vector3 } = {}
	local escapePos = GridUtil.gridToWorld(x, z, 2)

	if clickedSeg and #segmentList >= 2 then
		local chain: { RailGraphRules.SegmentRef } = { clickedSeg }
		local visited: { [RailGraphRules.SegmentRef]: boolean } = { [clickedSeg] = true }
		local cur = clickedSeg
		for _ = 1, 64 do
			local nextSeg: RailGraphRules.SegmentRef? = nil
			for _, cand in segmentList do
				if not visited[cand] and RailPlacementRules.areConnected(cur :: any, cand :: any) then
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
		-- Also extend backward from the clicked segment so clicking a mid-track cell includes the whole line.
		local backCur = chain[1]
		for _ = 1, 64 do
			local prevSeg: RailGraphRules.SegmentRef? = nil
			for _, cand in segmentList do
				if not visited[cand] and RailPlacementRules.areConnected(cand :: any, backCur :: any) then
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
			local br = RailGraphRules.findJunctionBranches(segmentList, seg)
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
		elseif clickedSeg then
			local fx, fz = RailPlacementRules.headingVector(clickedSeg.heading)
			local p1 = GridUtil.gridToWorld(clickedSeg.x - fx, clickedSeg.z - fz, 0)
			local p2 = GridUtil.gridToWorld(clickedSeg.x + fx * 2, clickedSeg.z + fz * 2, 0)
			poly = RailGraphRules.buildPolyline({
				{ x = p1.X, z = p1.Z },
				{ x = p2.X, z = p2.Z },
			})
		end
	end

	stopShuttleLoop()
	local label = if clickedStation
		then string.format(
			"%s (%d,%d)",
			clickedStation.kind or "Station",
			clickedStation.anchorX,
			clickedStation.anchorZ
		)
		else "Shuttle Line"
	local spawnedId = mountShuttle(poly, escapePos, 12, label, label, trainType, juncPts, cars)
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
	return { ok = true, message = "Train spawned — switch to Citizen (M) and click Drive Train or press F" }
end

return RailSimulationService
