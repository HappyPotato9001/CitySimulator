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
local ContractRules = require(ReplicatedStorage.Shared.ContractRules)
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
	ticketPrice: number,
	passengersOnboard: number,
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

type CoupledUnitMeta = {
	carCount: number,
	trainType: RailSimulationRules.TrainType,
	trainModelId: string?,
	displayName: string,
	profile: RailSimulationRules.TrainProfile,
	ticketPrice: number,
	sourceLineId: string?,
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
	blockAspect: RailSimulationRules.BlockAspect,
	signalKey: string?,
	distToObstacle: number,
	heldSeconds: number,
	lastLampDir: number,
	lastLampLights: boolean?,
	sourceLineId: string?,
	isPlayerSpawned: boolean,
	routeSegmentKeys: { string },
	routeStationKeys: { string },
	stationStops: { RailSimulationRules.StationStop },
	dwellingAtTerminus: boolean,
	currentStationName: string?,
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
	stopStreak: number,
	lastStopBonus: number,
	lastGradedStopKey: string?,
	coupledUnits: { CoupledUnitMeta },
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
local cachedStations: { StationEntry } = {}
local stationPairProgress: { [Model]: number } = {}
local stationApproaching: { [Model]: boolean } = {}
local crossingGateProgress: { [Model]: number } = {}
local carAnimCache: { [Model]: { wheels: { BasePart }, doors: { BasePart } } } = {}
local crossingPartCache: { [Model]: { lamps: { BasePart }, gates: { BasePart } } } = {}

local function setAttrIfChanged(inst: Instance, key: string, value: any)
	if inst:GetAttribute(key) ~= value then
		inst:SetAttribute(key, value)
	end
end
local lineStats: { [string]: { ridership: number, revenue: number } } = {}
local stationLastServed: { [string]: number } = {}
local stationRidership: { [string]: number } = {}
local passengerBoardings = 0
local tickRailFareRevenue = 0
local tickDriverBonusRevenue = 0
local totalRidershipLifetime = 0
local totalDriverStopsLifetime = 0
local cachedRemotesFolder: Instance? = nil

local function fireRailRemote(name: string, target: Player?, payload: any)
	if not cachedRemotesFolder then
		local okFind, found = pcall(function()
			return ReplicatedStorage:FindFirstChild("CityRemotes")
		end)
		cachedRemotesFolder = if okFind then found else nil
	end
	if not cachedRemotesFolder then
		return
	end
	local ev = cachedRemotesFolder:FindFirstChild(name)
	if ev and ev:IsA("RemoteEvent") then
		if target then
			ev:FireClient(target, payload)
		else
			ev:FireAllClients(payload)
		end
	end
end

local function computeDynamicRailModifiers(): ContractRules.DynamicModifiers
	if not ReleaseConfig.ENABLE_CONTRACTS_AND_RUSH_HOUR then
		return {
			rushHourActive = false,
			rushHourLabel = nil,
			festivalActive = false,
			festivalLabel = nil,
			boardingMult = 1.0,
			fareMult = 1.0,
			tourismMult = 1.0,
			brakeGripMult = 1.0,
			weatherBonusMult = 1.0,
			hazardousWeather = false,
		}
	end
	local hour = 12
	local weatherId = "Clear"
	local activeEventId: string? = nil
	pcall(function()
		local EnvironmentService = require(script.Parent.EnvironmentService)
		if EnvironmentService and EnvironmentService.getSnapshot then
			local snap = EnvironmentService.getSnapshot()
			hour = (snap.dayPhase or 0.5) * 24
			weatherId = snap.weatherId or "Clear"
		end
	end)
	pcall(function()
		local DisasterService = require(script.Parent.DisasterService)
		if DisasterService and DisasterService.getActive then
			activeEventId = DisasterService.getActive()
		end
	end)
	local mods = ContractRules.computeDynamicModifiers(hour, weatherId, activeEventId)
	local weatherGrip = RailDriverRules.adhesionFactorForWeather(activeEventId or weatherId)
	mods.brakeGripMult = math.min(mods.brakeGripMult, weatherGrip)
	return mods
end

local function updatePlayerCityRole(player: Player, isDriving: boolean)
	if isDriving then
		player:SetAttribute("CityRole", "Train Engineer")
		return
	end
	local role = "Passenger"
	pcall(function()
		local SaveDataService = require(script.Parent.SaveDataService)
		if SaveDataService.isOwner(player) then
			role = "Mayor"
		elseif SaveDataService.areGuestsAllowedToBuild() then
			role = "Planner"
		end
	end)
	player:SetAttribute("CityRole", role)
end
local turnoutStands: { [string]: { model: Model, center: Vector3 } } = {}
local trackAspects: { [Model]: RailSimulationRules.BlockAspect } = {}
local blockSignallingHeads: {
	[string]: {
		blockCount: number,
		folder: Folder,
		heads: { { blockIdx: number, model: Model, tracks: { Model } } },
	},
} =
	{}

local function findStationWorldCenter(stnModel: Model): Vector3
	local berthPos = stnModel:GetAttribute("BerthWorldPos")
	if typeof(berthPos) == "Vector3" then
		return berthPos
	end
	local ax = stnModel:GetAttribute("StationAnchorX")
	local az = stnModel:GetAttribute("StationAnchorZ")
	local heading = stnModel:GetAttribute("RailHeading")
	if typeof(ax) == "number" and typeof(az) == "number" and typeof(heading) == "number" then
		local px, pz, py = RailPlacementRules.placementAnchor(ax, az, heading, "Station")
		return GridUtil.gridToWorld(px, pz, py)
	end
	return stnModel:GetPivot().Position
end

local function stationBerthWorldPos(stn: StationEntry, stnModel: Model?): Vector3
	if stnModel then
		local berthPos = stnModel:GetAttribute("BerthWorldPos")
		if typeof(berthPos) == "Vector3" then
			return berthPos
		end
	end
	local px, pz = RailPlacementRules.placementAnchor(stn.anchorX, stn.anchorZ, stn.heading, "Station")
	local baseCf = CFrame.new(GridUtil.gridToWorld(px, pz, 0)) * CFrame.Angles(0, -math.rad(stn.heading), 0)
	local berthZ = if stn.kind == "Terminal" then 20 else 0
	return (baseCf * CFrame.new(0, 0, berthZ)).Position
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

function RailSimulationService.getFreightRelief(): number
	if not ReleaseConfig.ENABLE_TRAINS then
		return 0
	end
	local freightCount = 0
	for _, t in trains do
		if t.trainType == "Freight" then
			freightCount += 1
		end
	end
	return RailSimulationRules.freightTruckRelief(freightCount)
end

local function awardFreightCompletion(train: TrainRuntime)
	if train.trainType ~= "Freight" or train.routeLength < 90 then
		return
	end
	local units = 4 * math.max(1, train.carCount - 1)
	pcall(function()
		local SupplyChainService = require(script.Parent.SupplyChainService)
		if SupplyChainService and SupplyChainService.addStock then
			SupplyChainService.addStock("Goods", units)
		end
	end)
	local payout = math.min(600, 120 * math.max(1, train.carCount - 1))
	local rec = lineStats[train.lineId]
	if not rec then
		rec = { ridership = 0, revenue = 0 }
		lineStats[train.lineId] = rec
	end
	rec.revenue += payout
	pcall(function()
		local EconomyService = require(script.Parent.EconomyService)
		if EconomyService and EconomyService.addMoney then
			EconomyService.addMoney(payout, "Freight rail delivery")
		end
	end)
end

local function awardStationFare(train: TrainRuntime, stop: RailSimulationRules.StationStop)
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
	local freeTransit = false
	local priority = false
	local budget = 1
	pcall(function()
		local x, z = GridUtil.parseKey(stop.key)
		local district = require(script.Parent.DistrictService).getDistrictAt(x, z)
		priority = if district then district.policies.TransitPriority else false
		budget = require(script.Parent.PublicServiceService).getBudgets().Transit or 1
		local EconomicPolicyService = require(script.Parent.EconomicPolicyService)
		freeTransit = (district ~= nil and district.policies.FreePublicTransit == true)
			or EconomicPolicyService.isPolicyActive("free_public_transit") == true
	end)
	local _, delaySec = RailSimulationRules.scheduleStatus(simClock, train.scheduledDeparture)
	local dynMods = computeDynamicRailModifiers()
	local riders, revenue = RailSimulationRules.computeStationBoarding(
		pop,
		train.carCount,
		train.ticketPrice,
		freeTransit,
		train.servicePattern == "EXPRESS",
		budget,
		priority,
		delaySec
	)
	riders = math.floor(riders * dynMods.boardingMult + 0.5)
	if not freeTransit then
		revenue = math.floor(revenue * dynMods.fareMult + 0.5)
	end
	stationLastServed[stop.key] = simClock
	stationRidership[stop.key] = (stationRidership[stop.key] or 0) + riders
	passengerBoardings += riders
	totalRidershipLifetime += riders
	pcall(function()
		local SaveDataService = require(script.Parent.SaveDataService)
		if SaveDataService and SaveDataService.addTotalRidership then
			SaveDataService.addTotalRidership(riders)
		end
	end)
	train.passengersOnboard = riders
	local rec = lineStats[train.lineId]
	if not rec then
		rec = { ridership = 0, revenue = 0 }
		lineStats[train.lineId] = rec
	end
	rec.ridership += riders
	rec.revenue += revenue
	if revenue > 0 then
		tickRailFareRevenue += revenue
		local okEcon, EconomyService = pcall(function()
			return require(script.Parent.EconomyService)
		end)
		if okEcon and EconomyService and EconomyService.addMoney then
			EconomyService.addMoney(revenue, "Rail ticket fares")
		end
		fireRailRemote("FloatingPayout", nil, {
			amount = revenue,
			riders = riders,
			stationName = stop.name,
			kind = "RailFare",
		})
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
	consist.heldSeconds = 0
	consist.stopStreak = 0
	consist.lastStopBonus = 0
	consist.lastGradedStopKey = nil
	local rt = trains[consist.id]
	if rt then
		rt.doorsOpen = false
		if rt.state == "Stopped" or rt.state == "Held" then
			rt.state = "Running"
		end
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
	updatePlayerCityRole(player, false)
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
		if result and (carCf.Position.Y - result.Position.Y) <= 12 then
			local landPos = result.Position + Vector3.new(0, 3.2, 0)
			return CFrame.lookAt(landPos, Vector3.new(carCf.Position.X, landPos.Y, carCf.Position.Z))
		end
	end
	-- Anti-trapping fallback for elevated viaducts/bridges over empty air
	if consist.escapePos then
		local esc = consist.escapePos + Vector3.new(0, 3.5, 0)
		return CFrame.new(esc)
	end
	return nil
end

local computeRouteStationStops: (RailGraphRules.Polyline, { StationEntry }, number, { string }?) -> { RailSimulationRules.StationStop }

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
	local wasDriver = false
	local exitDriverDir: number? = nil
	if consist then
		wasDriver = (consist.driver == player)
		if wasDriver then
			local travelDir = if consist.driverReverser ~= 0
				then consist.driverReverser
				else (if runtime then runtime.direction else 1)
			exitDriverDir = if consist.driverReverser ~= 0 then consist.driverReverser else nil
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
	if wasDriver and consist and runtime then
		if exitDriverDir ~= nil then
			runtime.direction = exitDriverDir
		end
		runtime.doorsOpen = false
		runtime.state = "Running"
		runtime.dwellPhase = "Ready"
		runtime.dwellTimer = 0
		runtime.dwellStatus = "Running"
		consist.heldSeconds = 0
		consist.stationStops = computeRouteStationStops(
			consist.poly,
			cachedStations,
			runtime.carCount,
			if consist.sourceLineId then consist.routeStationKeys else nil
		)
	end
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
		hrp.CFrame = targetCf
		hrp.Anchored = false
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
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

local function clearChainSignals()
	for _, entry in blockSignallingHeads do
		entry.folder:Destroy()
	end
	table.clear(blockSignallingHeads)
	for track in trackAspects do
		if track.Parent then
			track:SetAttribute("BlockAspect", nil)
		end
	end
	table.clear(trackAspects)
end

local function despawnConsist(trainId: string)
	evacuateConsist(trainId)
	local consist = consists[trainId]
	if consist then
		for _, car in consist.cars do
			carAnimCache[car] = nil
		end
		consists[trainId] = nil
		consist.folder:Destroy()
	end
	RailSimulationService.despawnTrain(trainId)
	if next(consists) == nil and simConn then
		simConn:Disconnect()
		simConn = nil
		clearChainSignals()
		for _, stand in turnoutStands do
			RailModelKit.setTurnoutStand(stand.model, false)
		end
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

local function ensureSignalsFolder(): Folder
	local trainsFolder = ensureTrainsFolder()
	local rail = trainsFolder.Parent :: Instance
	local sigFolder = rail:FindFirstChild("Signals")
	if sigFolder and sigFolder:IsA("Folder") then
		return sigFolder
	end
	local created = Instance.new("Folder")
	created.Name = "Signals"
	created.Parent = rail
	return created
end

local function syncTurnouts(segments: { RailGraphRules.SegmentRef }, effective: { RailGraphRules.SegmentRef })
	local byCell: { [string]: { RailGraphRules.SegmentRef } } = {}
	for _, seg in effective do
		local cell = stationKey(seg.x, seg.z)
		byCell[cell] = byCell[cell] or {}
		table.insert(byCell[cell], seg)
	end
	local active: { [string]: boolean } = {}
	for _, seg in segments do
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		local nearby = {}
		for offset = -1, 1 do
			local key = stationKey(seg.x + fx - fz * offset, seg.z + fz + fx * offset)
			for _, candidate in byCell[key] or {} do
				if (candidate.elevation or 0) == (seg.elevation or 0) then
					table.insert(nearby, candidate)
				end
			end
		end
		local branches = RailGraphRules.findJunctionBranches(nearby, seg)
		if branches.straight and branches.branch then
			local key = segKey(seg.x, seg.z, seg.heading)
			local left = branches.branch.shape == "CurveLeft"
			active[key] = true
			local existing = turnoutStands[key]
			local center =
				GridUtil.gridToWorld(seg.x, seg.z, RailPlacementRules.elevationHeight(seg.elevation or 0) + 5.65)
			if
				existing
				and existing.model.Parent
				and existing.center == center
				and existing.model:GetAttribute("BranchLeft") == left
			then
				continue
			end
			if existing then
				existing.model:Destroy()
			end
			local stand = RailModelKit.buildTurnoutStand(left)
			local frame = CFrame.lookAlong(center, Vector3.new(fx, 0, fz))
			stand:PivotTo(frame * CFrame.new(if left then 6.1 else -6.1, -3.7, -4))
			stand:SetAttribute("JunctionKey", key)
			stand.Parent = ensureSignalsFolder()
			turnoutStands[key] = { model = stand, center = center }
		end
	end
	for key, stand in turnoutStands do
		if not active[key] then
			stand.model:Destroy()
			turnoutStands[key] = nil
		end
	end
	for _, consist in consists do
		table.clear(consist.junctionWorldPoints)
		for _, key in consist.routeSegmentKeys do
			if turnoutStands[key] then
				table.insert(consist.junctionWorldPoints, turnoutStands[key].center)
			end
		end
	end
end

local function chainKeyForConsist(consist: TrainConsist): string
	if consist.signalKey then
		return consist.signalKey
	end
	if #consist.routeSegmentKeys > 0 then
		local sorted = table.clone(consist.routeSegmentKeys)
		table.sort(sorted)
		consist.signalKey = table.concat(sorted, "|")
		return consist.signalKey
	end
	local a, b = consist.poly.points[1], consist.poly.points[#consist.poly.points]
	if a.x > b.x or (a.x == b.x and a.z > b.z) then
		a, b = b, a
	end
	consist.signalKey = string.format("route:%.1f,%.1f:%.1f,%.1f:%.1f", a.x, a.z, b.x, b.z, consist.poly.length)
	return consist.signalKey
end

local function isPolylineLoop(poly: RailGraphRules.Polyline): boolean
	local n = #poly.points
	if n < 3 then
		return false
	end
	local p0 = poly.points[1]
	local p1 = poly.points[n]
	local dx = p1.x - p0.x
	local dz = p1.z - p0.z
	return dx * dx + dz * dz <= 16 * 16
end

local function syncChainSignalHeads(chainKey: string, ref: TrainConsist, blockCount: number, blockLen: number): boolean
	local refPoly = ref.poly
	local existing = blockSignallingHeads[chainKey]
	if existing and existing.blockCount == blockCount and existing.folder.Parent ~= nil then
		return false
	end
	if existing then
		existing.folder:Destroy()
		blockSignallingHeads[chainKey] = nil
	end
	local root = ensureSignalsFolder()
	local folder = Instance.new("Folder")
	folder.Name = "ChainSignals"
	folder:SetAttribute("ChainKey", chainKey)
	folder.Parent = root

	local heads: { { blockIdx: number, model: Model, tracks: { Model } } } = {}
	for b = 1, blockCount do
		local d = math.clamp((b - 1) * blockLen + 6, 4, math.max(4, refPoly.length - 4))
		local sx, sz, ux, uz = RailGraphRules.samplePolyline(refPoly, d)
		local sy = RailGraphRules.sampleGrade(refPoly, d)
		local fwd = Vector3.new(ux, 0, uz)
		local right = Vector3.new(-uz, 0, ux)
		local worldPos = Vector3.new(sx, sy, sz) + right * 5.2
		local headModel = RailModelKit.buildSignalHead("GREEN")
		headModel.Name = "Signal_" .. tostring(b)
		headModel:SetAttribute("BlockIndex", b)
		headModel:PivotTo(CFrame.lookAt(worldPos, worldPos + fwd) * CFrame.new(0, 4.6, 0))
		headModel.Parent = folder
		table.insert(heads, { blockIdx = b, model = headModel, tracks = {} })
	end
	local rail = root.Parent
	for _, key in ref.routeSegmentKeys do
		local track = if rail then rail:FindFirstChild("seg:" .. key) else nil
		if track and track:IsA("Model") then
			local pos = track:GetPivot().Position
			local distance = RailGraphRules.closestDistance(refPoly, pos.X, pos.Z)
			local index = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, distance)
			table.insert(heads[index].tracks, track)
		end
	end
	blockSignallingHeads[chainKey] = {
		blockCount = blockCount,
		folder = folder,
		heads = heads,
	}
	return true
end

local function publishTrackAspects()
	-- Overlapping service patterns can share track. Show the most restrictive
	-- aspect there, updating replicated attributes only when a block changes.
	local nextAspects: { [Model]: RailSimulationRules.BlockAspect } = {}
	for _, entry in blockSignallingHeads do
		for _, head in entry.heads do
			local aspect = head.model:GetAttribute("BlockAspect")
			for _, track in head.tracks do
				if track.Parent and (not nextAspects[track] or aspect == "RED" or nextAspects[track] == "GREEN") then
					nextAspects[track] = aspect
				end
			end
		end
	end
	for track in trackAspects do
		if not nextAspects[track] and track.Parent then
			track:SetAttribute("BlockAspect", nil)
		end
	end
	for track, aspect in nextAspects do
		if trackAspects[track] ~= aspect then
			track:SetAttribute("BlockAspect", aspect)
		end
	end
	trackAspects = nextAspects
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

function computeRouteStationStops(
	poly: RailGraphRules.Polyline,
	stationList: { StationEntry },
	carCount: number,
	scheduledStops: { string }?
): { RailSimulationRules.StationStop }
	local minLead, maxLead = RailSimulationRules.consistBounds(poly.length, carCount)
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local rail = if city then city:FindFirstChild("Rail") else nil
	local rawStops: { RailSimulationRules.StationStop } = {}

	for _, stn in stationList do
		local key = stationKey(stn.anchorX, stn.anchorZ)
		if scheduledStops and not table.find(scheduledStops, key) then
			continue
		end
		local stnModel = if rail then rail:FindFirstChild("stn:" .. key) else nil
		local stnModelTyped: Model? = if stnModel and stnModel:IsA("Model") then stnModel else nil
		local center = stationBerthWorldPos(stn, stnModelTyped)

		local rawDist = RailGraphRules.closestDistance(poly, center.X, center.Z)
		local sx, sz, ux, uz = RailGraphRules.samplePolyline(poly, rawDist)
		local lateral = math.sqrt((center.X - sx) ^ 2 + (center.Z - sz) ^ 2)
		if lateral <= 28 then
			local platformSide = -1
			if stnModel and stnModel:IsA("Model") then
				local rx, rz = -uz, ux
				local hasLeft, hasRight = false, false
				for _, pName in { "Platform", "PlatformEast" } do
					local plat = stnModel:FindFirstChild(pName)
					if plat and plat:IsA("BasePart") then
						local sideDot = (plat.Position.X - sx) * rx + (plat.Position.Z - sz) * rz
						if sideDot < -1 then
							hasLeft = true
						elseif sideDot > 1 then
							hasRight = true
						end
					end
				end
				if hasLeft and hasRight then
					platformSide = 0
				elseif hasRight then
					platformSide = 1
				elseif hasLeft then
					platformSide = -1
				end
			end

			local stnNameAttr = if stnModel then stnModel:GetAttribute("StationLabel") else nil
			local stnName = if typeof(stnNameAttr) == "string" and stnNameAttr ~= ""
				then stnNameAttr
				else string.format("Station (%d,%d)", stn.anchorX, stn.anchorZ)
			local consistHalfSpan = ((math.max(1, carCount) - 1) * RailSimulationRules.CAR_SPACING) * 0.5
			table.insert(rawStops, {
				key = key,
				name = stnName,
				distance = math.clamp(rawDist + consistHalfSpan, minLead, maxLead),
				kind = stn.kind or "SmallHalt",
				platformSide = platformSide,
			})
		end
	end

	table.sort(rawStops, function(a, b)
		return a.distance < b.distance
	end)

	local deduped: { RailSimulationRules.StationStop } = {}
	for _, stop in rawStops do
		local prev = deduped[#deduped]
		if not prev or math.abs(stop.distance - prev.distance) > 12 then
			table.insert(deduped, stop)
		end
	end
	return deduped
end

function RailSimulationService.clearAll()
	table.clear(stationPairProgress)
	table.clear(stationApproaching)
	table.clear(crossingGateProgress)
	table.clear(carAnimCache)
	table.clear(crossingPartCache)
	table.clear(cachedStations)
	table.clear(lineStats)
	table.clear(stationLastServed)
	table.clear(stationRidership)
	passengerBoardings = 0
	tickRailFareRevenue = 0
	tickDriverBonusRevenue = 0
	totalRidershipLifetime = 0
	totalDriverStopsLifetime = 0
	for _, stand in turnoutStands do
		stand.model:Destroy()
	end
	table.clear(turnoutStands)
	clearChainSignals()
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
	return 0
end

function RailSimulationService.getActiveCount(): number
	local count = 0
	for _ in trains do
		count += 1
	end
	return count
end

function RailSimulationService.drainTickRevenue(): (number, number)
	local fares = tickRailFareRevenue
	local bonuses = tickDriverBonusRevenue
	tickRailFareRevenue = 0
	tickDriverBonusRevenue = 0
	return fares, bonuses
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

function RailSimulationService.isLineDriven(lineId: string): boolean
	for _, consist in consists do
		if consist.sourceLineId == lineId and consist.driver then
			return true
		end
	end
	return false
end

function RailSimulationService.despawnLineTrains(lineId: string, keepStats: boolean?)
	local ids: { string } = {}
	for id, consist in consists do
		if consist.sourceLineId == lineId then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		despawnConsist(id)
	end
	if not keepStats then
		lineStats[lineId] = nil
	end
end

function RailSimulationService.getLineStats(lineId: string): {
	ridership: number,
	revenue: number,
	onboard: number,
	statusSummary: string,
}
	local rec = lineStats[lineId]
	local onboard = 0
	local stateCounts: { [string]: number } = {}
	local statusList: { string } = {}
	for id, consist in consists do
		if consist.sourceLineId == lineId then
			local rt = trains[id]
			if rt then
				onboard += rt.passengersOnboard
				local stLabel = if rt.dwellStatus ~= "" then rt.dwellStatus else rt.state
				stateCounts[stLabel] = (stateCounts[stLabel] or 0) + 1
			end
		end
	end
	for label, cnt in stateCounts do
		table.insert(statusList, if cnt > 1 then string.format("%dx %s", cnt, label) else label)
	end
	table.sort(statusList)
	return {
		ridership = if rec then rec.ridership else 0,
		revenue = if rec then rec.revenue else 0,
		onboard = onboard,
		statusSummary = if #statusList > 0 then table.concat(statusList, " · ") else "Idle",
	}
end

local function stationWaiting(key: string, pop: number): number
	local lastServed = stationLastServed[key]
	local elapsed = if lastServed ~= nil then math.max(0, simClock - lastServed) else 8
	local growth = math.clamp(elapsed / 8, 0.25, 2.5)
	local base = 2 + pop * 0.035
	return math.clamp(math.floor(base * growth + 0.5), 0, 120)
end

function RailSimulationService.getStationWaiting(anchorX: number, anchorZ: number): number
	if not ReleaseConfig.ENABLE_TRAINS then
		return 0
	end
	local key = string.format("%d,%d", anchorX, anchorZ)
	local pop = 0
	local okBld, BuildingService = pcall(function()
		return require(script.Parent.BuildingService)
	end)
	if okBld and BuildingService and BuildingService.computeAggregates then
		local agg = BuildingService.computeAggregates()
		pop = math.max(0, math.floor(agg.population or 0))
	end
	return stationWaiting(key, pop)
end

function RailSimulationService.getProgressionStats(): {
	totalRidership: number,
	totalDriverStops: number,
	maxWaitingCommuters: number,
	hasFreight: boolean,
}
	local hasFreight = false
	for _, rt in trains do
		if rt.trainType == "Freight" then
			hasFreight = true
			break
		end
	end
	local maxWaiting = 0
	local pop = 0
	pcall(function()
		local BuildingService = require(script.Parent.BuildingService)
		if BuildingService and BuildingService.computeAggregates then
			pop = math.max(0, math.floor(BuildingService.computeAggregates().population or 0))
		end
	end)
	for stnKey in stationLastServed do
		local w = stationWaiting(stnKey, pop)
		if w > maxWaiting then
			maxWaiting = w
		end
	end
	return {
		totalRidership = totalRidershipLifetime,
		totalDriverStops = totalDriverStopsLifetime,
		maxWaitingCommuters = maxWaiting,
		hasFreight = hasFreight,
	}
end

function RailSimulationService.getLinePerformanceSummary(): { { lineId: string, ridership: number, revenue: number } }
	local out = {}
	for lineId, rec in lineStats do
		table.insert(out, {
			lineId = lineId,
			ridership = rec.ridership,
			revenue = rec.revenue,
		})
	end
	table.sort(out, function(a, b)
		if a.revenue ~= b.revenue then
			return a.revenue > b.revenue
		end
		return a.lineId < b.lineId
	end)
	return out
end

function RailSimulationService.getNetworkTelemetry(): {
	activeTrains: number,
	totalRidership: number,
	totalDriverStops: number,
	maxWaitingCommuters: number,
	lineCount: number,
	hasFreight: boolean,
}
	local stats = RailSimulationService.getProgressionStats()
	local lineCount = 0
	for _ in lineStats do
		lineCount += 1
	end
	return {
		activeTrains = RailSimulationService.getActiveCount(),
		totalRidership = stats.totalRidership,
		totalDriverStops = stats.totalDriverStops,
		maxWaitingCommuters = stats.maxWaitingCommuters,
		lineCount = lineCount,
		hasFreight = stats.hasFreight,
	}
end

-- Publish a city-tick snapshot and update world overlays from the same set of stops.
function RailSimulationService.getTransitSnapshot(pop: number, radius: number)
	local served: { [string]: boolean } = {}
	local lines: { [string]: boolean } = {}
	local onboard, active, waiting = 0, 0, 0
	for id, consist in consists do
		local rt = trains[id]
		if not rt or rt.trainType == "Freight" or #consist.stationStops < 2 then
			continue
		end
		for key in RailSimulationRules.servedStationKeys(consist.stationStops, rt.servicePattern) do
			served[key] = true
		end
		onboard += rt.passengersOnboard
		if not lines[rt.lineId] then
			lines[rt.lineId] = true
			active += 1
		end
	end
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local rail = if city then city:FindFirstChild("Rail") else nil
	local stops = {}
	for _, station in cachedStations do
		local key = stationKey(station.anchorX, station.anchorZ)
		local count = if served[key] then stationWaiting(key, pop) else 0
		local model = if rail then rail:FindFirstChild("stn:" .. key) else nil
		if model and model:IsA("Model") then
			model:SetAttribute("StationWaiting", count)
			model:SetAttribute("StationServed", served[key] == true)
			model:SetAttribute("StationRadius", radius)
			model:SetAttribute("StationRidership", stationRidership[key] or 0)
		end
		if served[key] then
			local x, z =
				GridUtil.worldToGrid(stationBerthWorldPos(station, if model and model:IsA("Model") then model else nil))
			table.insert(stops, { x = x, z = z })
			waiting += count
		end
	end
	return { stops = stops, active = active, waiting = waiting, onboard = onboard, boardings = passengerBoardings }
end

function RailSimulationService.spawnShuttle(
	lineId: string,
	routeLength: number,
	dwellSeconds: number?,
	trainType: RailSimulationRules.TrainType?,
	carCount: number?,
	trainModelId: string?,
	initialBlocks: { string }?,
	ticketPrice: number?
): string?
	if not ReleaseConfig.ENABLE_TRAINS then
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
			brake = math.max(profile.brake, entry.maxSpeed * 0.36),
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
		scheduledDeparture = simClock + dwell + RailSimulationRules.DEPART_CONFIRM_TIME,
		lastDeparture = nil,
		servicePattern = servicePattern,
		state = "Dwelling",
		doorsOpen = true,
		ticketPrice = math.clamp(
			math.floor(ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE),
			RailSimulationRules.MIN_TICKET_PRICE,
			RailSimulationRules.MAX_TICKET_PRICE
		),
		passengersOnboard = 0,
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
	local dim = Color3.fromRGB(38, 42, 48)
	local totalCars = #consist.cars
	for carIdx, model in consist.cars do
		local isInnerCoupledCar = totalCars >= 3 and carIdx > 1 and carIdx < totalCars
		local orientation = if model:GetAttribute("ReverseOriented") then -1 else 1
		for _, desc in model:GetDescendants() do
			if
				desc:IsA("BasePart")
				and (desc.Name == "Headlamp" or desc.Name == "TailLamp" or desc.Name == "DitchLight")
			then
				if isInnerCoupledCar then
					desc.Color = dim
					desc.Material = Enum.Material.SmoothPlastic
					local spot = desc:FindFirstChildOfClass("SpotLight")
					if spot then
						spot.Enabled = false
					end
				else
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
		local firstDist = if #consist.stationStops >= 1 then consist.stationStops[1].distance else low
		local lastDist = if #consist.stationStops >= 2
			then consist.stationStops[#consist.stationStops].distance
			else high
		local first = platformAt(
			RailPose.carCFrame(
				consist.poly,
				firstDist - RailSimulationRules.CAR_SPACING,
				RailSimulationRules.TRAILER_HALF_WHEELBASE
			)
		)
		local last = platformAt(
			RailPose.carCFrame(
				consist.poly,
				lastDist - RailSimulationRules.CAR_SPACING,
				RailSimulationRules.TRAILER_HALF_WHEELBASE
			)
		)
		if first and last and first.platform.Parent ~= last.platform.Parent then
			local openAt: number? = nil
			if train.speed <= 0.05 then
				local endpoint = if math.abs(train.distance - firstDist) <= 0.25
					then 1
					elseif math.abs(train.distance - lastDist) <= 0.25 then 2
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
	_trainSpeed: number,
	activePlatformSide: number,
	doorProgress: number
)
	local isRev = model:GetAttribute("ReverseOriented") == true
	local targetSide = if activePlatformSide == 0 then 0 elseif isRev then -activePlatformSide else activePlatformSide
	local isTrailer = model.Name == "RailTrailerCar" and model:GetAttribute("TrainStyle") ~= "Freight"
	local cached = carAnimCache[model]
	if not cached then
		local wheels: { BasePart } = {}
		local doors: { BasePart } = {}
		for _, desc in model:GetDescendants() do
			if desc:IsA("BasePart") then
				if desc.Name == "Wheelset" then
					table.insert(wheels, desc)
				elseif string.sub(desc.Name, 1, 4) == "Door" then
					table.insert(doors, desc)
				end
			end
		end
		cached = { wheels = wheels, doors = doors }
		carAnimCache[model] = cached
	end
	for _, desc in cached.wheels do
		local by = desc:GetAttribute("BaseY")
		local bz = desc:GetAttribute("BaseZ")
		if typeof(by) == "number" and typeof(bz) == "number" then
			desc.CFrame = carCf * CFrame.new(0, by, bz) * CFrame.Angles(spinAngle, 0, 0)
		end
	end
	for _, desc in cached.doors do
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
			local openThisSide = (targetSide == 0) or (dSide == targetSide)
			local openAmt = if openThisSide then doorProgress else 0
			local slideAttr = desc:GetAttribute("SlideDelta")
			local slideDelta = if typeof(slideAttr) == "number" then slideAttr else (if bz < 0 then -1 else 1) * 1.75
			local doorModeAttr = desc:GetAttribute("DoorMode")
			local doorMode = if typeof(doorModeAttr) == "string" then doorModeAttr else nil
			local xShift, zSlide = RailSimulationRules.doorLeafOffsets(openAmt, dSide, slideDelta, doorMode, isTrailer)
			desc.CFrame = carCf * CFrame.new(bx + xShift, by, bz + zSlide)
			if
				isTrailer
				and (
					string.sub(desc.Name, 1, 9) == "DoorLeft_"
					or string.sub(desc.Name, 1, 10) == "DoorRight_"
					or string.sub(desc.Name, 1, 10) == "DoorGlass_"
				)
			then
				desc.CanCollide = RailSimulationRules.isDoorCollidable(openAmt)
			end
		end
	end
end

local function coupledFormationLabel(units: { CoupledUnitMeta }, totalCars: number): string
	if #units < 2 then
		return ""
	end
	local names: { string } = {}
	for _, u in units do
		local short = if u.trainModelId
			then (string.split(u.trainModelId, "_")[1] or u.displayName)
			else (string.split(u.displayName, " · ")[1] or u.displayName)
		table.insert(names, short)
	end
	return string.format("%s · %d-car", table.concat(names, " + "), totalCars)
end

local function samePolylineRoute(a: RailGraphRules.Polyline, b: RailGraphRules.Polyline): boolean
	if math.abs(a.length - b.length) > 4 or #a.points == 0 or #b.points == 0 then
		return false
	end
	local ax0, az0 = a.points[1].x, a.points[1].z
	local ax1, az1 = a.points[#a.points].x, a.points[#a.points].z
	local bx0, bz0 = b.points[1].x, b.points[1].z
	local bx1, bz1 = b.points[#b.points].x, b.points[#b.points].z
	local dStart = math.sqrt((ax0 - bx0) ^ 2 + (az0 - bz0) ^ 2)
	local dEnd = math.sqrt((ax1 - bx1) ^ 2 + (az1 - bz1) ^ 2)
	if dStart <= 8 and dEnd <= 8 then
		return true
	end
	local dRevStart = math.sqrt((ax0 - bx1) ^ 2 + (az0 - bz1) ^ 2)
	local dRevEnd = math.sqrt((ax1 - bx0) ^ 2 + (az1 - bz0) ^ 2)
	return dRevStart <= 8 and dRevEnd <= 8
end

local function findNearbyCouplableConsist(consist: TrainConsist): (TrainConsist?, number)
	local best: TrainConsist? = nil
	local bestGap = math.huge
	local endsA = { consist.cars[1], consist.cars[#consist.cars] }
	for otherId, other in consists do
		if otherId ~= consist.id and samePolylineRoute(consist.poly, other.poly) and #other.cars > 0 then
			local endsB = { other.cars[1], other.cars[#other.cars] }
			for _, carA in endsA do
				local pA = if carA and carA.PrimaryPart then carA.PrimaryPart.Position else nil
				if pA then
					for _, carB in endsB do
						local pB = if carB and carB.PrimaryPart then carB.PrimaryPart.Position else nil
						if pB and math.abs(pA.Y - pB.Y) <= 6 then
							local gap = (pA - pB).Magnitude
							if gap <= RailSimulationRules.COUPLE_MAX_GAP_STUDS and gap < bestGap then
								bestGap = gap
								best = other
							end
						end
					end
				end
			end
		end
	end
	return best, bestGap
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
	local bankProfile = RailSimulationRules.TRAIN_PROFILES[runtime.trainType]
		or RailSimulationRules.TRAIN_PROFILES.Commuter
	local carCfs: { CFrame } = table.create(#consist.cars)
	for carIdx, model in consist.cars do
		local hwb = if carIdx == 1
			then RailSimulationRules.LEAD_HALF_WHEELBASE
			else RailSimulationRules.TRAILER_HALF_WHEELBASE
		local curD = carDists[carIdx] or leadDist
		local rawCf = RailPose.carCFrame(poly, curD, hwb)
		if not lowQualityMode and runtime.speed > 1 and poly.length > 8 then
			local _, _, px, pz = RailGraphRules.samplePolyline(poly, math.max(0, curD - 4))
			local _, _, nx, nz = RailGraphRules.samplePolyline(poly, math.min(poly.length, curD + 4))
			local crossY = pz * nx - px * nz
			local signedCurv = math.clamp(crossY * 6, -1, 1)
			local bankRad =
				RailSimulationRules.computeCurveBankAngle(signedCurv, runtime.speed, bankProfile.cruiseSpeed)
			if math.abs(bankRad) > 1e-4 then
				rawCf = rawCf * CFrame.Angles(0, 0, bankRad)
			end
		end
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
	local nearStop, nearStopAbs, nearStopSigned =
		RailSimulationRules.nearestStationStop(leadDist, consist.stationStops, minLeadPos, maxLeadPos)
	local nearestBerthDist = if nearStop then nearStopAbs else math.min(distToStart, distToEnd)
	local signedBerthOff = if nearStop
		then nearStopSigned
		elseif distToEnd <= distToStart then (leadDist - maxLeadPos)
		else (minLeadPos - leadDist)
	local stopMsg, stopGrade = RailDriverRules.stopPositionGrade(signedBerthOff, runtime.speed)
	local _, stopAligned = RailDriverRules.stationStopFeedback(nearestBerthDist, signedBerthOff, runtime.speed)
	if consist.driver then
		if runtime.speed > 1.5 then
			consist.lastGradedStopKey = nil
		elseif nearStop and runtime.speed <= 0.05 and consist.lastGradedStopKey ~= nearStop.key then
			consist.lastGradedStopKey = nearStop.key
			totalDriverStopsLifetime += 1
			local baseFare = math.max(8, runtime.carCount * math.max(4, runtime.ticketPrice) * 3)
			local dynMods = computeDynamicRailModifiers()
			local onTime = runtime.scheduleStatus ~= "LATE"
			local hardBrake = consist.driverBrake >= 0.65
			local scorecard = RailDriverRules.gradeStationArrival({
				berthErrorStuds = signedBerthOff,
				berthGrade = stopGrade,
				hardBrakeUsed = hardBrake,
				emergencyUsed = consist.driverEmergencyLatched,
				onTime = onTime,
				hazardousWeather = dynMods.hazardousWeather,
				weatherBonusMult = dynMods.weatherBonusMult,
				baseFare = baseFare,
				streak = consist.stopStreak,
			})
			consist.stopStreak = scorecard.nextStreak
			consist.lastStopBonus = scorecard.cityShareBonus
			if scorecard.cityShareBonus > 0 then
				tickDriverBonusRevenue += scorecard.cityShareBonus
				local okEcon, EconomyService = pcall(function()
					return require(script.Parent.EconomyService)
				end)
				if okEcon and EconomyService and EconomyService.addMoney then
					EconomyService.addMoney(scorecard.cityShareBonus, "Driver stop bonus (80% city share)")
				end
			end
			local driver = consist.driver
			local driverXpTotal = 0
			pcall(function()
				local ContractService = require(script.Parent.ContractService)
				if ContractService then
					if driver and ContractService.awardDriverXp then
						ContractService.awardDriverXp(driver, scorecard.driverXp)
						driverXpTotal = ContractService.getDriverXp(driver)
					end
					if ContractService.recordDriverStop then
						ContractService.recordDriverStop(driver, scorecard, dynMods.hazardousWeather)
					end
				end
			end)
			if ReleaseConfig.ENABLE_DRIVER_SCORECARD and driver then
				fireRailRemote("DriverScorecard", driver, {
					stationName = nearStop.name,
					berthErrorStuds = scorecard.berthErrorStuds,
					berthGrade = scorecard.berthGrade,
					smoothBraking = scorecard.smoothBraking,
					onTime = scorecard.onTime,
					weatherBonus = scorecard.weatherBonus,
					cashBonus = scorecard.cityShareBonus,
					driverXp = scorecard.driverXp,
					driverRankTitle = RailDriverRules.driverRankForXp(driverXpTotal),
					streak = scorecard.nextStreak,
				})
			end
		end
	end
	local signalAspect = consist.signalAspect
	local speedLim = math.min(
		consist.currentCurveLimit,
		RailSimulationRules.signalSpeedLimit(signalAspect, consist.currentCurveLimit)
	)
	local upcomingStop = RailSimulationRules.nextStationStop(
		leadDist,
		travelDir,
		consist.stationStops,
		runtime.servicePattern,
		minLeadPos,
		maxLeadPos
	)
	local nextStationName = if upcomingStop
		then upcomingStop.name
		elseif consist.currentStationName and runtime.state == "Dwelling" then consist.currentStationName
		elseif travelDir >= 0 then consist.endLabel
		else consist.startLabel
	local departsIn = if runtime.scheduledDeparture
		then math.max(0, math.ceil(runtime.scheduledDeparture - simClock))
		else 0

	leadCar:SetAttribute("TrainId", id)
	setAttrIfChanged(leadCar, "TrainLineId", consist.sourceLineId)
	leadCar:SetAttribute("TrainSpeed", runtime.speed)
	setAttrIfChanged(leadCar, "TrainSpeedLimit", speedLim)
	setAttrIfChanged(leadCar, "TrainType", runtime.trainType)
	leadCar:SetAttribute("TrainLeadDist", leadDist)
	leadCar:SetAttribute("TrainSnapshotTime", Workspace:GetServerTimeNow())
	setAttrIfChanged(leadCar, "TrainRouteLength", poly.length)
	setAttrIfChanged(
		leadCar,
		"TrainProgress",
		math.clamp((leadDist - minLeadPos) / math.max(1, maxLeadPos - minLeadPos), 0, 1)
	)
	setAttrIfChanged(
		leadCar,
		"TrainDoorSide",
		if consist.activePlatformSide == 0 then "Both" elseif consist.activePlatformSide == -1 then "Left" else "Right"
	)
	setAttrIfChanged(leadCar, "TrainStartLabel", consist.startLabel)
	setAttrIfChanged(leadCar, "TrainEndLabel", consist.endLabel)
	local nearJunc = false
	for _, jp in consist.junctionWorldPoints do
		if (carCfs[if travelDir >= 0 then 1 else #carCfs].Position - jp).Magnitude <= 64 then
			nearJunc = true
			break
		end
	end
	consist.junctionAhead = nearJunc
	setAttrIfChanged(leadCar, "TrainJunctionAhead", consist.junctionAhead)
	setAttrIfChanged(leadCar, "TrainJunctionBranch", if consist.junctionPreferBranch then "Branch" else "Straight")
	setAttrIfChanged(leadCar, "TrainDirection", travelDir)
	setAttrIfChanged(leadCar, "TrainReverser", consist.driverReverser)
	setAttrIfChanged(leadCar, "TrainDoorsOpen", runtime.doorsOpen)
	setAttrIfChanged(leadCar, "TrainDoorProgress", consist.doorProgress)
	setAttrIfChanged(leadCar, "TrainState", runtime.state)
	setAttrIfChanged(leadCar, "TrainHasDriver", consist.driver ~= nil)
	setAttrIfChanged(leadCar, "TrainLightsOn", consist.driverLightsOn)
	setAttrIfChanged(leadCar, "TrainNextStation", nextStationName)
	setAttrIfChanged(
		leadCar,
		"TrainNextDistance",
		if upcomingStop then math.abs(upcomingStop.distance - leadDist) else remDist
	)
	setAttrIfChanged(leadCar, "TrainScheduleStatus", runtime.scheduleStatus)
	setAttrIfChanged(leadCar, "TrainDwellStatus", runtime.dwellStatus)
	setAttrIfChanged(leadCar, "TrainServicePattern", runtime.servicePattern)
	setAttrIfChanged(leadCar, "TrainDepartsIn", departsIn)
	setAttrIfChanged(leadCar, "TrainAtBerth", stopAligned)
	setAttrIfChanged(leadCar, "TrainStopOffset", signedBerthOff)
	setAttrIfChanged(leadCar, "TrainStopGrade", stopGrade)
	setAttrIfChanged(leadCar, "TrainStopStatus", stopMsg)
	setAttrIfChanged(leadCar, "TrainStopStreak", consist.stopStreak)
	setAttrIfChanged(leadCar, "TrainLastStopBonus", consist.lastStopBonus)
	setAttrIfChanged(
		leadCar,
		"TrainBrakingHard",
		runtime.speed > 4 and (consist.driverEmergencyLatched or consist.driverBrake >= 0.6)
	)
	setAttrIfChanged(leadCar, "TrainSignal", signalAspect)
	if leadCar:GetAttribute("TrainBlockAspect") ~= consist.blockAspect then
		for _, car in consist.cars do
			car:SetAttribute("TrainBlockAspect", consist.blockAspect)
		end
	end
	setAttrIfChanged(leadCar, "TrainAtpActive", consist.driverAtpActive)
	setAttrIfChanged(leadCar, "TrainDeadmanWarn", consist.driverDeadmanActive)
	setAttrIfChanged(leadCar, "TrainEmergencyLatched", consist.driverEmergencyLatched)
	setAttrIfChanged(leadCar, "TrainPassengers", runtime.passengersOnboard)
	local nearOther: TrainConsist? = nil
	local nearGap = math.huge
	if consist.driver then
		nearOther, nearGap = findNearbyCouplableConsist(consist)
	end
	local otherRt = if nearOther then trains[nearOther.id] else nil
	local canCoupleNow = nearOther ~= nil
		and nearOther.driver == nil
		and otherRt ~= nil
		and (
			RailSimulationRules.canCoupleTrains(
				runtime.trainType,
				#consist.cars,
				runtime.speed,
				otherRt.trainType,
				#nearOther.cars,
				otherRt.speed,
				nearGap,
				poly.length
			)
		)
	local linkedLabel = coupledFormationLabel(consist.coupledUnits, #consist.cars)
	setAttrIfChanged(leadCar, "TrainCoupled", #consist.coupledUnits >= 2)
	setAttrIfChanged(leadCar, "TrainCoupledCount", #consist.coupledUnits)
	setAttrIfChanged(leadCar, "TrainCanCouple", canCoupleNow)
	setAttrIfChanged(leadCar, "TrainCoupledLabel", linkedLabel)
	local stopFracsKey = tostring(#consist.stationStops) .. ":" .. tostring(math.floor(poly.length))
	if leadCar:GetAttribute("TrainStopFractionsKey") ~= stopFracsKey then
		local stopFracs: { string } = {}
		for _, stop in consist.stationStops do
			local frac = math.clamp((stop.distance - minLeadPos) / math.max(1, maxLeadPos - minLeadPos), 0, 1)
			table.insert(stopFracs, string.format("%.3f", frac))
		end
		leadCar:SetAttribute("TrainStopFractions", table.concat(stopFracs, ","))
		leadCar:SetAttribute("TrainStopFractionsKey", stopFracsKey)
	end

	local entry = if runtime.trainModelId then RailModelRules.getTrainModel(runtime.trainModelId) else nil
	local rawBoardLine = if runtime.trainType == "Freight"
		then string.format("FREIGHT · +25%% TRADE · %s", nextStationName)
		else string.format("%s · %s", if entry then entry.destLabel else runtime.servicePattern, nextStationName)
	local boardLine = if #consist.coupledUnits >= 2 then ("LINKED · " .. rawBoardLine) else rawBoardLine
	if leadCar:GetAttribute("TrainBoardText") ~= boardLine then
		leadCar:SetAttribute("TrainBoardText", boardLine)
		for _, board in consist.boards do
			setDestBoardText(board, Enum.NormalId.Front, boardLine)
		end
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

local function collectActiveTrainDoorPositions(): { { pos: Vector3, progress: number } }
	local out: { { pos: Vector3, progress: number } } = {}
	for _, consist in consists do
		local rt = trains[consist.id]
		if rt and rt.trainType ~= "Freight" and rt.speed <= 1.0 and (rt.doorsOpen or consist.doorProgress > 0.02) then
			local openProg = if rt.doorsOpen then math.max(consist.doorProgress, 0.05) else consist.doorProgress
			for _, car in consist.cars do
				local prim = car.PrimaryPart
				if prim then
					local offYAttr = car:GetAttribute("PrimaryOffsetY")
					local offY = if typeof(offYAttr) == "number" then offYAttr else 0
					local carCf = prim.CFrame * CFrame.new(0, -offY, 0)
					local isRev = car:GetAttribute("ReverseOriented") == true
					local targetSide = if consist.activePlatformSide == 0
						then 0
						elseif isRev then -consist.activePlatformSide
						else consist.activePlatformSide
					local seenDoorways: { [string]: boolean } = {}
					for _, desc in car:GetDescendants() do
						if
							desc:IsA("BasePart")
							and (
								desc.Name == "Door"
								or desc.Name == "DoorL"
								or desc.Name == "DoorR"
								or string.sub(desc.Name, 1, 9) == "DoorLeft_"
								or string.sub(desc.Name, 1, 10) == "DoorRight_"
							)
						then
							local dSide = desc:GetAttribute("DoorSide")
							local bx = desc:GetAttribute("BaseX")
							local bz = desc:GetAttribute("BaseZ")
							local centerZAttr = desc:GetAttribute("DoorCenterZ")
							local doorCenterZ = if typeof(centerZAttr) == "number" then centerZAttr else bz
							if
								typeof(dSide) == "number"
								and typeof(bx) == "number"
								and typeof(doorCenterZ) == "number"
								and (targetSide == 0 or dSide == targetSide)
							then
								local dKey = string.format("%d:%.2f", dSide, doorCenterZ)
								if not seenDoorways[dKey] then
									seenDoorways[dKey] = true
									local doorWorld = carCf * Vector3.new(bx, 0, doorCenterZ)
									table.insert(out, { pos = doorWorld, progress = openProg })
								end
							end
						end
					end
				end
			end
		end
	end
	return out
end

local function updateStationHomeDoors(dt: number)
	local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
	if not railFolder then
		table.clear(stationPairProgress)
		table.clear(stationApproaching)
		return
	end
	for pairModel in stationPairProgress do
		if pairModel.Parent == nil then
			stationPairProgress[pairModel] = nil
		end
	end
	local activeDoors = collectActiveTrainDoorPositions()
	for _, child in railFolder:GetChildren() do
		if child:IsA("Model") and string.sub(child.Name, 1, 4) == "stn:" then
			local stnPos = findStationWorldCenter(child)
			local approaching = false
			for _, consist in consists do
				local rt = trains[consist.id]
				if rt then
					for _, car in consist.cars do
						if car.PrimaryPart then
							local dx = car.PrimaryPart.Position.X - stnPos.X
							local dz = car.PrimaryPart.Position.Z - stnPos.Z
							if dx * dx + dz * dz <= 135 * 135 and (rt.speed > 0.5 or rt.state == "Dwelling") then
								approaching = true
								break
							end
						end
					end
				end
				if approaching then
					break
				end
			end
			local upgrade = child:FindFirstChild("StationUpgrade")
			local homeDoors = if upgrade then upgrade:FindFirstChild("HomeDoors") else nil
			local pairMap: { [Model]: number } = {}
			local anyChanged = false
			if homeDoors then
				for _, pairModel in homeDoors:GetChildren() do
					if pairModel:IsA("Model") then
						local doorPosAttr = pairModel:GetAttribute("DoorWorldPos")
						local doorPos: Vector3? = if typeof(doorPosAttr) == "Vector3" then doorPosAttr else nil
						if not doorPos then
							local lamp = pairModel:FindFirstChild("HomeDoorLamp")
							if lamp and lamp:IsA("BasePart") then
								doorPos = lamp.Position
							end
						end
						local targetOpen = 0
						if doorPos then
							for _, td in activeDoors do
								local dx = td.pos.X - doorPos.X
								local dz = td.pos.Z - doorPos.Z
								if dx * dx + dz * dz <= 4.5 * 4.5 and td.progress > targetOpen then
									targetOpen = td.progress
								end
							end
						end
						local cur = stationPairProgress[pairModel] or 0
						local nextProg = cur
						if cur < targetOpen then
							nextProg = math.min(targetOpen, cur + dt / 0.6)
						elseif cur > targetOpen then
							nextProg = math.max(targetOpen, cur - dt / 0.6)
						end
						if math.abs(nextProg - cur) > 1e-4 then
							anyChanged = true
						end
						stationPairProgress[pairModel] = if nextProg <= 1e-4 and targetOpen <= 0 then nil else nextProg
						pairMap[pairModel] = nextProg
					end
				end
			end
			local prevApp = stationApproaching[child] == true
			if anyChanged or prevApp ~= approaching then
				stationApproaching[child] = if approaching then true else nil
				RailStationKit.setHomeDoorsProgress(child, 0, approaching, pairMap)
			end
		end
	end
end

local function updateLevelCrossings(dt: number)
	local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
	if not railFolder then
		return
	end
	local lampOn = Color3.fromRGB(255, 42, 42)
	local lampOff = Color3.fromRGB(64, 18, 18)
	local trainPositions: { Vector3 } = {}
	for _, consist in consists do
		for _, car in consist.cars do
			if car.PrimaryPart then
				table.insert(trainPositions, car.PrimaryPart.Position)
			end
		end
	end
	local approachDist = RailSimulationRules.CROSSING_APPROACH_DIST
	for _, child in railFolder:GetChildren() do
		if child:IsA("Model") and child.Name == "RailLevelCrossing" and child.PrimaryPart then
			local apronCf = child.PrimaryPart.CFrame
			local crossPos = apronCf.Position
			local active = false
			for _, tPos in trainPositions do
				local dx = tPos.X - crossPos.X
				local dz = tPos.Z - crossPos.Z
				if (dx * dx + dz * dz) <= (approachDist * approachDist) then
					active = true
					break
				end
			end
			local prev = crossingGateProgress[child] or 0
			local nextProg = if active then math.min(1, prev + dt * 0.85) else math.max(0, prev - dt * 0.65)
			crossingGateProgress[child] = if nextProg <= 1e-4 and not active then nil else nextProg
			local lampsActive = nextProg > 0.02
			local lampLeftOn, lampRightOn = RailSimulationRules.crossingLampPhase(simClock, lampsActive)
			local gateRad = RailSimulationRules.crossingGateAngle(nextProg)
			local moved = math.abs(nextProg - prev) > 1e-4 or lampsActive
			if moved then
				local cached = crossingPartCache[child]
				if not cached then
					local lamps: { BasePart } = {}
					local gates: { BasePart } = {}
					for _, desc in child:GetDescendants() do
						if desc:IsA("BasePart") then
							local side = desc:GetAttribute("CrossingSide")
							if typeof(side) == "number" then
								if desc.Name == "StopLamp" then
									table.insert(lamps, desc)
								elseif desc.Name == "GateArm" or desc.Name == "GateTip" or desc.Name == "PedGate" then
									table.insert(gates, desc)
								end
							end
						end
					end
					cached = { lamps = lamps, gates = gates }
					crossingPartCache[child] = cached
				end
				for _, desc in cached.lamps do
					local side = desc:GetAttribute("CrossingSide") :: number
					local lit = if side < 0 then lampLeftOn else lampRightOn
					desc.Color = if lit then lampOn else lampOff
					desc.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
				end
				for _, desc in cached.gates do
					local side = desc:GetAttribute("CrossingSide") :: number
					local px = desc:GetAttribute("PivotX")
					local py = desc:GetAttribute("PivotY")
					local pz = desc:GetAttribute("PivotZ")
					local basePos = desc:GetAttribute("BaseLocalPos")
					if
						typeof(px) == "number"
						and typeof(py) == "number"
						and typeof(pz) == "number"
						and typeof(basePos) == "Vector3"
					then
						local pivot = Vector3.new(px, py, pz)
						local offset = basePos - pivot
						desc.CFrame = apronCf
							* CFrame.new(pivot)
							* CFrame.Angles(0, 0, side * gateRad)
							* CFrame.new(offset)
					end
				end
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
	local arrivals: { [string]: { RailSimulationRules.BoardArrival } } = {}
	for id, consist in consists do
		local rt = trains[id]
		if not rt or rt.trainType == "Freight" then
			continue
		end
		local dir = if consist.driver and consist.driverReverser ~= 0 then consist.driverReverser else rt.direction
		local waiting = rt.state == "Dwelling" or rt.state == "Held"
		local depart = if waiting
				and rt.scheduledDeparture
				and not consist.driver
			then math.max(0, math.ceil(rt.scheduledDeparture - simClock))
			else 0
		local calls = RailSimulationRules.stationCalls(
			consist.stationStops,
			rt.servicePattern,
			rt.distance,
			dir,
			waiting,
			rt.profile.cruiseSpeed,
			rt.dwellSeconds,
			depart,
			if rt.servicePattern == "EXPRESS" then 0.85 else 0.7
		)
		local held = rt.state == "Held"
		local punctuality = if held
			then "Signal delay"
			elseif consist.driver then "Manual"
			elseif waiting then RailSimulationRules.scheduleStatus(simClock, rt.scheduledDeparture)
			else rt.scheduleStatus
		local line = if string.match(rt.lineId, "^Line %d+$") then rt.lineId else "Shuttle"
		for key, call in calls do
			local status = if call.atBerth then rt.dwellStatus else string.format("~%ds", call.eta)
			if call.atBerth and depart > 0 then
				status ..= string.format(" %ds", depart)
			end
			arrivals[key] = arrivals[key] or {}
			table.insert(arrivals[key], {
				id = id,
				route = line .. " → " .. call.destination,
				eta = call.eta,
				delayed = held,
				text = string.format("%s %dc · %s · %s", rt.servicePattern, rt.carCount, status, punctuality),
			})
		end
	end

	for _, stnModel in railFolder:GetChildren() do
		if stnModel:IsA("Model") and string.sub(stnModel.Name, 1, 4) == "stn:" then
			local key = string.sub(stnModel.Name, 5)
			local doors = stnModel:GetAttribute("PlatformDoors") or "closed"
			local header, row1, row2 = RailSimulationRules.platformRows(arrivals[key] or {}, simClock, doors)
			RailStationKit.updateStationDisplay(stnModel, clockText, row1, row2, header)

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
		updateLevelCrossings(math.clamp(dt, 0, 0.25))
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

	-- Pass 1: Sample all active consists' car world positions and occupied blocks.
	local carWorldPositions: { [string]: { RailSimulationRules.Point3 } } = {}
	local leadPosById: { [string]: RailSimulationRules.Point3 } = {}
	local leadFwdById: { [string]: RailSimulationRules.Point3 } = {}
	local occupiedBlocksById: { [string]: { string } } = {}
	local chainGroups: { [string]: { string } } = {}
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

			local cKey = chainKeyForConsist(consist)
			if not chainGroups[cKey] then
				chainGroups[cKey] = { id }
			else
				table.insert(chainGroups[cKey], id)
			end
		end
	end

	-- Pass 1b: Chain-level block signal occupancy and wayside signal aspect sync.
	local signalsChanged = false
	for staleKey, staleEntry in blockSignallingHeads do
		if not chainGroups[staleKey] then
			staleEntry.folder:Destroy()
			blockSignallingHeads[staleKey] = nil
			signalsChanged = true
		end
	end

	local chainSignalLimitById: {
		[string]: {
			aspect: RailSimulationRules.BlockAspect,
			stopDist: number,
			blocker: string?,
			rearGap: number,
		},
	} =
		{}
	local blockLen = RailSimulationRules.SIGNAL_BLOCK_LENGTH
	for cKey, groupIds in chainGroups do
		local refConsist = consists[groupIds[1]]
		for _, gid in groupIds do
			local c = consists[gid]
			if c and c.poly.length > refConsist.poly.length then
				refConsist = c
			end
		end
		local refPoly = refConsist.poly
		local blockCount = math.max(1, math.ceil(refPoly.length / blockLen))
		local loop = isPolylineLoop(refPoly)
		if syncChainSignalHeads(cKey, refConsist, blockCount, blockLen) then
			signalsChanged = true
		end

		local spans: { [string]: { first: number, last: number } } = {}
		local chainOccupied: { [number]: boolean } = {}
		for _, gid in groupIds do
			local c = consists[gid]
			local rt = trains[gid]
			local pts = carWorldPositions[gid]
			if c and rt and pts then
				local first, last = math.huge, 0
				for _, pt in pts do
					local refD = RailGraphRules.closestDistance(refPoly, pt.x, pt.z)
					first, last = math.min(first, refD), math.max(last, refD)
				end
				spans[gid] = { first = first, last = last }
				local minB = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, first)
				local maxB = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, last)
				for b = minB, maxB do
					chainOccupied[b] = true
				end
			end
		end

		local globalAspects = RailSimulationRules.computeAspects(chainOccupied, blockCount, loop)
		local sigEntry = blockSignallingHeads[cKey]
		if sigEntry then
			for _, head in sigEntry.heads do
				local aspect = globalAspects[head.blockIdx] or "GREEN"
				if head.model:GetAttribute("BlockAspect") ~= aspect then
					RailModelKit.setSignalAspect(head.model, aspect)
					signalsChanged = true
				end
			end
		end

		for _, gid in groupIds do
			local frontPos = leadPosById[gid]
			local frontFwd = leadFwdById[gid]
			if frontPos and frontFwd then
				local frontRefD = RailGraphRules.closestDistance(refPoly, frontPos.x, frontPos.z)
				local _, _, rux, ruz = RailGraphRules.samplePolyline(refPoly, frontRefD)
				local refDir = if (frontFwd.x * rux + frontFwd.z * ruz) >= 0 then 1 else -1
				-- A train wholly behind the active cab must not trap it inside a
				-- long block after a reversal. Physical separation still applies.
				local otherOcc: { [number]: string } = {}
				local rearGap = math.huge
				for otherId, span in spans do
					if otherId == gid then
						continue
					end
					local rear = if refDir > 0 then spans[gid].first - span.last else span.first - spans[gid].last
					if rear >= 0 then
						rearGap = math.min(rearGap, math.max(0, rear - RailSimulationRules.SIGNAL_BLOCK_LENGTH))
					end
					if loop or (if refDir > 0 then span.last >= frontRefD else span.first <= frontRefD) then
						local first = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, span.first)
						local last = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, span.last)
						for b = first, last do
							local previous = otherOcc[b]
							if
								not previous
								or (
									if refDir > 0
										then span.first < spans[previous].first
										else span.last > spans[previous].last
								)
							then
								otherOcc[b] = otherId
							end
						end
					end
				end
				local curBlock = RailSimulationRules.blockIndexForDistance(refPoly.length, blockLen, frontRefD)
				local nextBlock: number? = curBlock + refDir
				if nextBlock then
					if nextBlock < 1 then
						nextBlock = if loop then blockCount else nil
					elseif nextBlock > blockCount then
						nextBlock = if loop then 1 else nil
					end
				end
				local next2Block: number? = if nextBlock then (nextBlock + refDir) else nil
				if next2Block then
					if next2Block < 1 then
						next2Block = if loop then blockCount else nil
					elseif next2Block > blockCount then
						next2Block = if loop then 1 else nil
					end
				end

				local selfAspect: RailSimulationRules.BlockAspect = "GREEN"
				local distToRed = math.huge
				if otherOcc[curBlock] then
					selfAspect = "RED"
					distToRed = 0
				elseif nextBlock and otherOcc[nextBlock] then
					selfAspect = "RED"
					if refDir > 0 then
						distToRed = if nextBlock > curBlock
							then math.max(0, (nextBlock - 1) * blockLen - frontRefD)
							else math.max(0, refPoly.length - frontRefD)
					else
						distToRed = if nextBlock < curBlock
							then math.max(0, frontRefD - (curBlock - 1) * blockLen)
							else math.max(0, frontRefD)
					end
				elseif next2Block and otherOcc[next2Block] then
					selfAspect = "YELLOW"
				end
				chainSignalLimitById[gid] = {
					aspect = selfAspect,
					stopDist = distToRed,
					blocker = otherOcc[curBlock] or (if nextBlock then otherOcc[nextBlock] else nil),
					rearGap = rearGap,
				}
			end
		end
	end

	if signalsChanged then
		publishTrackAspects()
	end
	for _, stand in turnoutStands do
		local nearest = 64
		local branch = false
		for id, consist in consists do
			local pos = leadPosById[id]
			if consist.driver and pos and table.find(consist.junctionWorldPoints, stand.center) then
				local dist = (Vector3.new(pos.x, pos.y, pos.z) - stand.center).Magnitude
				if dist < nearest then
					branch = consist.junctionPreferBranch
					nearest = dist
				end
			end
		end
		RailModelKit.setTurnoutStand(stand.model, branch)
	end

	-- Pass 2: Signal resolution, headway braking, and per-train kinematics.
	local holds: { [string]: RailSimulationRules.CorridorHold } = {}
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

			local myPos = leadPosById[id]
			local myFwd = leadFwdById[id]
			local aheadGap = math.huge
			local nearestId: string? = nil
			for otherId, pts in carWorldPositions do
				if otherId ~= id then
					local gap = RailSimulationRules.computeSeparationDistance(myPos, myFwd, pts)
					if gap < aheadGap then
						aheadGap, nearestId = gap, otherId
					end
				end
			end

			local targetDist = if dirSign >= 0 then maxLead else minLead
			local remDist = math.max(0, math.abs(targetDist - train.distance))
			local stopDist = RailSimulationRules.stoppingDistance(train.speed, profile.brake)
			local activeCab = if dirSign >= 0
				then train.distance
				else train.distance - (train.carCount - 1) * RailSimulationRules.CAR_SPACING
			local lookDist = math.clamp(activeCab + dirSign * math.min(128, stopDist + 28), 0, train.routeLength)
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

			local chainSig = chainSignalLimitById[id]
			local blockStopGap = if chainSig and chainSig.aspect == "RED" then chainSig.stopDist else math.huge
			local effectiveGap = math.min(aheadGap, blockStopGap)
			local blockHeld = lookBlocked
				or (effectiveGap <= RailSimulationRules.SAFE_HEADWAY_GAP)
				or (
					chainSig ~= nil
					and chainSig.aspect == "RED"
					and chainSig.stopDist <= stopDist + RailSimulationRules.STOP_MARGIN + 6
				)
			local effectiveObstacle = math.min(remDist, effectiveGap)
			local sigAspect =
				RailSimulationRules.resolveSignalAspect(effectiveObstacle, train.speed, blockHeld, profile.brake)
			if chainSig then
				local blockMapped = RailSimulationRules.blockAspectToSignalAspect(chainSig.aspect)
				if blockMapped == "STOP" and blockHeld then
					sigAspect = "STOP"
				elseif blockMapped == "CAUTION" and sigAspect == "CLEAR" then
					sigAspect = "CAUTION"
				end
			end
			consist.distToObstacle = effectiveObstacle
			consist.signalAspect = sigAspect
			consist.blockAspect = if blockHeld then "RED" elseif chainSig then chainSig.aspect else "GREEN"

			if blockHeld and train.speed <= 0.1 and (consist.driver or train.state == "Held") then
				consist.heldSeconds += clampedDt
				holds[id] = {
					id = id,
					blocker = if aheadGap <= RailSimulationRules.SAFE_HEADWAY_GAP
						then nearestId
						elseif chainSig and chainSig.blocker then chainSig.blocker
						elseif lookBlocked then blockLocks[lookBlock]
						else nil,
					wait = consist.heldSeconds,
					driven = consist.driver ~= nil,
					retreat = math.min(
						if dirSign >= 0 then train.distance - minLead else maxLead - train.distance,
						if chainSig then chainSig.rearGap else math.huge
					),
				}
			else
				consist.heldSeconds = 0
			end

			if consist.driver then
				local age = os.clock() - consist.lastInputAt
				local gripMult = computeDynamicRailModifiers().brakeGripMult
				local nextSpd, ebLatched, atpAct, deadmanAct = RailDriverRules.stepTrainPhysics(
					train.speed,
					consist.driverThrottle,
					consist.driverBrake,
					clampedDt,
					{
						speedLimit = curveLim,
						accel = profile.accel,
						brake = profile.brake * gripMult,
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
					consist.dwellingAtTerminus,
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
					if
						train.dwellPhase == "Ready"
						and train.scheduledDeparture
						and (not train.lastDeparture or train.lastDeparture < train.scheduledDeparture)
					then
						train.lastDeparture = simClock
						train.scheduleStatus = RailSimulationRules.scheduleStatus(simClock, train.scheduledDeparture)
					elseif consist.heldSeconds > 1 then
						train.scheduleStatus = string.format("+%ds Late", math.round(consist.heldSeconds))
					end
					consist.heldSeconds = 0
				end
			elseif train.state == "Running" then
				if train.doorsOpen or consist.doorProgress > 0.02 then
					train.speed = 0
				else
					local nextStop, isTerminalStop = RailSimulationRules.nextStationStop(
						train.distance,
						train.direction,
						consist.stationStops,
						train.servicePattern,
						minLead,
						maxLead
					)
					local berthDist = if nextStop
						then math.clamp(nextStop.distance, minLead, maxLead)
						elseif train.direction == 1 then maxLead
						else minLead
					local stopProgress = if train.direction == 1 then (berthDist - minLead) else (maxLead - berthDist)
					local progress = if train.direction == 1
						then (train.distance - minLead)
						else (maxLead - train.distance)
					local sigLimit = RailSimulationRules.signalSpeedLimit(sigAspect, curveLim)
					if not blockHeld and remDist <= RailSimulationRules.STOP_MARGIN then
						-- The kinematic stop target already brakes at the buffer. A zero
						-- speed command four studs short would prevent the turnback.
						sigLimit = math.min(curveLim, 3)
					end
					if chainSig and chainSig.aspect == "YELLOW" then
						sigLimit = math.min(sigLimit, RailSimulationRules.targetSpeedForAspect("YELLOW", curveLim))
					end
					local safeGapLimit = math.max(0, effectiveGap - RailSimulationRules.STOP_MARGIN)
					local stopTarget = math.min(stopProgress, progress + safeGapLimit)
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
					if reachedStop and (stopProgress - nextProg) <= 0.1 then
						consist.dwellingAtTerminus = if nextStop then isTerminalStop else true
						if nextStop then
							consist.activePlatformSide = nextStop.platformSide
							consist.currentStationName = nextStop.name
							awardStationFare(train, nextStop)
						end
						if (not nextStop or isTerminalStop) and train.trainType == "Freight" then
							awardFreightCompletion(train)
						end
						local lineMateCount = 0
						local lineMateGap = math.huge
						for otherId, otherConsist in consists do
							if
								otherId ~= id
								and consist.sourceLineId ~= nil
								and otherConsist.sourceLineId == consist.sourceLineId
							then
								lineMateCount += 1
								local otherTrain = trains[otherId]
								if otherTrain then
									local dGap = if train.direction >= 0
										then (otherTrain.distance - train.distance)
										else (train.distance - otherTrain.distance)
									if dGap <= 0 then
										dGap += math.max(0, maxLead - minLead)
									end
									if dGap > 0 and dGap < lineMateGap then
										lineMateGap = dGap
									end
								end
							end
						end
						local idealGap = if lineMateCount >= 1
							then math.max(
								RailSimulationRules.SAFE_HEADWAY_GAP * 2.5,
								(maxLead - minLead) / (lineMateCount + 1)
							)
							else 0
						local spacedDwell =
							RailSimulationRules.headwayHoldSeconds(lineMateGap, idealGap, train.dwellSeconds)
						local nextSched = RailSimulationRules.nextDepartureTime(
							simClock,
							spacedDwell,
							spacedDwell * 2,
							train.lastDeparture
						)
						train.scheduledDeparture = nextSched
							+ RailSimulationRules.ARRIVE_SETTLE_TIME
							+ RailSimulationRules.DEPART_CONFIRM_TIME
							+ (if consist.dwellingAtTerminus then RailSimulationRules.TURNAROUND_PAUSE else 0)
						train.scheduleStatus = "On Time"
						train.boardDuration = RailSimulationRules.resolveDwellDuration(simClock, nextSched, spacedDwell)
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

	-- Resolve independent opposing pairs once each, after all signal decisions.
	for id, hold in holds do
		local blocker = if hold.blocker then holds[hold.blocker] else nil
		if blocker and id < blocker.id then
			local yieldId = RailSimulationRules.yieldingTrain(hold, blocker, holds)
			if yieldId then
				local rt = trains[yieldId]
				rt.direction = -rt.direction
				rt.dwellStatus = "Yielding · reversing"
				consists[yieldId].heldSeconds = 0
				-- Pass 2 retires only unoccupied reservations on the next frame.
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
		local nearStop, nearStopDist =
			RailSimulationRules.nearestStationStop(train.distance, consist.stationStops, minLead, maxLead)
		local atBerth = (train.distance - minLead) <= 6
			or (maxLead - train.distance) <= 6
			or (nearStop ~= nil and nearStopDist <= 28)
		if nearStop and nearStopDist <= 28 then
			consist.activePlatformSide = nearStop.platformSide
			consist.currentStationName = nearStop.name
		end
		if not atBerth and consist.cars[1] and consist.cars[1].PrimaryPart then
			local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
			local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
			if railFolder then
				local leadPos = consist.cars[1].PrimaryPart.Position
				local leadRight = consist.cars[1].PrimaryPart.CFrame.RightVector
				for _, child in railFolder:GetChildren() do
					if child:IsA("Model") and string.sub(child.Name, 1, 4) == "stn:" then
						local stnPos = findStationWorldCenter(child)
						if (leadPos.X - stnPos.X) ^ 2 + (leadPos.Z - stnPos.Z) ^ 2 <= 78 * 78 then
							atBerth = true
							local hasLeft, hasRight = false, false
							for _, pName in { "Platform", "PlatformEast" } do
								local plat = child:FindFirstChild(pName)
								if plat and plat:IsA("BasePart") then
									local sideDot = (plat.Position - leadPos):Dot(leadRight)
									if sideDot < -1 then
										hasLeft = true
									elseif sideDot > 1 then
										hasRight = true
									end
								end
							end
							if hasLeft and hasRight then
								consist.activePlatformSide = 0
							elseif hasRight then
								consist.activePlatformSide = 1
							elseif hasLeft then
								consist.activePlatformSide = -1
							end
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
		updatePlayerCityRole(player, true)
		return { ok = true, message = "Driving train — W/S notches, R swap cab, V view, F exit" }
	end
	player:SetAttribute("IsTrainDriver", false)
	updatePlayerCityRole(player, false)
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

function RailSimulationService.coupleTrain(player: Player): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local occ = occupants[player]
	local consist = if occ then consists[occ.trainId] else nil
	local runtime = if consist then trains[consist.id] else nil
	if not consist or not runtime or consist.driver ~= player then
		return { ok = false, message = "Only the active driver can couple trains" }
	end
	local other, gap = findNearbyCouplableConsist(consist)
	if not other then
		return { ok = false, message = "No nearby train in coupling range" }
	end
	if other.driver ~= nil then
		return { ok = false, message = "Other train has an active driver" }
	end
	local otherRuntime = trains[other.id]
	if not otherRuntime then
		return { ok = false, message = "Other train is not available" }
	end
	local okCouple, reason = RailSimulationRules.canCoupleTrains(
		runtime.trainType,
		#consist.cars,
		runtime.speed,
		otherRuntime.trainType,
		#other.cars,
		otherRuntime.speed,
		gap,
		consist.poly.length
	)
	if not okCouple then
		return { ok = false, message = reason }
	end

	-- Transfer passengers from the absorbed unit into the primary consist
	for p, pOcc in occupants do
		if pOcc.trainId == other.id then
			pOcc.trainId = consist.id
			p:SetAttribute("RidingTrainId", consist.id)
		end
	end

	-- Insert visible Scharfenberg coupler drawbar between the two units
	local link = RailModelKit.buildCouplerLink(consist.folder)
	link:SetAttribute("GangwayIndex", #consist.cars)
	table.insert(consist.gangways, link)
	for _, gw in other.gangways do
		gw.Parent = consist.folder
		table.insert(consist.gangways, gw)
	end
	for idx, gw in consist.gangways do
		gw:SetAttribute("GangwayIndex", idx)
	end
	for _, car in other.cars do
		car:SetAttribute("TrainId", consist.id)
		car.Parent = consist.folder
		table.insert(consist.cars, car)
		table.insert(consist.allModels, car)
	end
	for idx, car in consist.cars do
		car:SetAttribute("ConsistIndex", idx)
		car:SetAttribute("ConsistSize", #consist.cars)
	end
	for _, b in other.boards do
		table.insert(consist.boards, b)
	end
	for _, pp in other.prompts do
		table.insert(consist.prompts, pp)
	end
	for _, u in other.coupledUnits do
		table.insert(consist.coupledUnits, u)
	end

	runtime.carCount = #consist.cars
	runtime.profile = RailSimulationRules.coupledProfile(runtime.profile, otherRuntime.profile)
	consist.lastLampDir = 0
	consist.lastLampLights = nil

	RailSimulationRules.releaseBlocks(blockLocks, other.id, nil)
	consists[other.id] = nil
	trains[other.id] = nil
	other.folder:Destroy()
	syncFreightBonus()

	positionConsist(consist)
	local label = coupledFormationLabel(consist.coupledUnits, runtime.carCount)
	return { ok = true, message = string.format("Coupled %s", label) }
end

function RailSimulationService.uncoupleTrain(player: Player): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local occ = occupants[player]
	local consist = if occ then consists[occ.trainId] else nil
	local runtime = if consist then trains[consist.id] else nil
	if not consist or not runtime or consist.driver ~= player then
		return { ok = false, message = "Only the active driver can uncouple trains" }
	end
	local okSplit, reason = RailSimulationRules.canUncoupleConsist(#consist.coupledUnits, runtime.speed)
	if not okSplit then
		return { ok = false, message = reason }
	end

	local rearMeta = table.remove(consist.coupledUnits) :: CoupledUnitMeta
	local frontCarCount = #consist.cars - rearMeta.carCount
	if frontCarCount < 1 then
		table.insert(consist.coupledUnits, rearMeta)
		return { ok = false, message = "Cannot split front unit" }
	end

	-- Remove & destroy the coupling drawbar at the unit boundary
	local boundaryGw = consist.gangways[frontCarCount]
	if boundaryGw then
		boundaryGw:Destroy()
	end
	local frontCars: { Model } = {}
	local rearCars: { Model } = {}
	for i, car in consist.cars do
		if i <= frontCarCount then
			table.insert(frontCars, car)
		else
			table.insert(rearCars, car)
		end
	end
	local frontGws: { BasePart } = {}
	local rearGws: { BasePart } = {}
	for i, gw in consist.gangways do
		if i < frontCarCount then
			table.insert(frontGws, gw)
		elseif i > frontCarCount then
			table.insert(rearGws, gw)
		end
	end

	-- Recompute front consist profile from remaining coupled units
	local frontProfile = consist.coupledUnits[1].profile
	for i = 2, #consist.coupledUnits do
		frontProfile = RailSimulationRules.coupledProfile(frontProfile, consist.coupledUnits[i].profile)
	end

	-- Spawn autonomous rear unit reusing existing Models
	nextTrainSeq += 1
	local rearId = "train_" .. tostring(nextTrainSeq)
	local rearFolder = Instance.new("Folder")
	rearFolder.Name = rearId
	rearFolder:SetAttribute("TrainId", rearId)
	rearFolder.Parent = ensureTrainsFolder()

	local rearAllModels: { Instance } = {}
	local rearBoards: { BasePart } = {}
	local rearPrompts: { ProximityPrompt } = {}
	local frontBoards: { BasePart } = {}
	local frontPrompts: { ProximityPrompt } = {}
	for idx, car in frontCars do
		car:SetAttribute("ConsistIndex", idx)
		car:SetAttribute("ConsistSize", #frontCars)
	end
	for idx, car in rearCars do
		car.Parent = rearFolder
		car:SetAttribute("TrainId", rearId)
		car:SetAttribute("ConsistIndex", idx)
		car:SetAttribute("ConsistSize", #rearCars)
		table.insert(rearAllModels, car)
	end
	for idx, gw in rearGws do
		gw:SetAttribute("GangwayIndex", idx)
		gw.Parent = rearFolder
	end
	for idx, gw in frontGws do
		gw:SetAttribute("GangwayIndex", idx)
	end
	for _, b in consist.boards do
		local inRear = false
		for _, rc in rearCars do
			if b:IsDescendantOf(rc) then
				inRear = true
				break
			end
		end
		if inRear then
			table.insert(rearBoards, b)
		else
			table.insert(frontBoards, b)
		end
	end
	for _, pp in consist.prompts do
		local inRear = false
		for _, rc in rearCars do
			if pp:IsDescendantOf(rc) then
				inRear = true
				break
			end
		end
		if inRear then
			table.insert(rearPrompts, pp)
		else
			table.insert(frontPrompts, pp)
		end
	end

	local rearLeadDist = math.max(
		RailSimulationRules.TRAILER_HALF_WHEELBASE,
		runtime.distance - frontCarCount * RailSimulationRules.CAR_SPACING
	)
	local rearDists = RailSimulationRules.consistCarDistances(rearLeadDist, consist.poly.length, #rearCars)
	local rearBlocks: { string } = {}
	local blockSeen: { [string]: boolean } = {}
	for _, d in rearDists do
		local pt = samplePolyPoint3(consist.poly, d)
		local bId = RailSimulationRules.spatialBlockId(pt.x, pt.y, pt.z)
		if not blockSeen[bId] then
			blockSeen[bId] = true
			table.insert(rearBlocks, bId)
		end
	end
	trains[rearId] = {
		id = rearId,
		lineId = rearMeta.sourceLineId or runtime.lineId,
		trainType = rearMeta.trainType,
		trainModelId = rearMeta.trainModelId,
		profile = rearMeta.profile,
		carCount = #rearCars,
		distance = rearLeadDist,
		speed = 0,
		direction = runtime.direction,
		routeLength = runtime.routeLength,
		dwellSeconds = runtime.dwellSeconds,
		dwellTimer = runtime.dwellSeconds,
		boardDuration = runtime.boardDuration,
		dwellPhase = "Boarding",
		dwellStatus = "Boarding",
		scheduleStatus = "On Time",
		scheduledDeparture = simClock + runtime.dwellSeconds + RailSimulationRules.DEPART_CONFIRM_TIME,
		lastDeparture = nil,
		servicePattern = runtime.servicePattern,
		state = "Dwelling",
		doorsOpen = true,
		ticketPrice = rearMeta.ticketPrice,
		passengersOnboard = 0,
	}
	consists[rearId] = {
		id = rearId,
		folder = rearFolder,
		poly = consist.poly,
		escapePos = consist.escapePos,
		startLabel = consist.startLabel,
		endLabel = consist.endLabel,
		cars = rearCars,
		gangways = rearGws,
		allModels = rearAllModels,
		boards = rearBoards,
		prompts = rearPrompts,
		junctionWorldPoints = consist.junctionWorldPoints,
		junctionAhead = false,
		junctionPreferBranch = consist.junctionPreferBranch,
		activePlatformSide = consist.activePlatformSide,
		doorProgress = consist.doorProgress,
		currentCurveLimit = rearMeta.profile.cruiseSpeed,
		signalAspect = "CLEAR",
		blockAspect = "GREEN",
		signalKey = nil,
		distToObstacle = consist.poly.length,
		heldSeconds = 0,
		lastLampDir = 0,
		lastLampLights = nil,
		sourceLineId = rearMeta.sourceLineId,
		isPlayerSpawned = true,
		routeSegmentKeys = consist.routeSegmentKeys,
		routeStationKeys = consist.routeStationKeys,
		stationStops = consist.stationStops,
		dwellingAtTerminus = false,
		currentStationName = consist.currentStationName,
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
		stopStreak = 0,
		lastStopBonus = 0,
		lastGradedStopKey = nil,
		coupledUnits = { rearMeta },
	}
	RailSimulationRules.tryReserveBlocks(blockLocks, rearId, rearBlocks)

	consist.cars = frontCars
	consist.gangways = frontGws
	consist.boards = frontBoards
	consist.prompts = frontPrompts
	runtime.carCount = #frontCars
	runtime.profile = frontProfile
	consist.lastLampDir = 0
	consist.lastLampLights = nil
	syncFreightBonus()

	positionConsist(consist)
	positionConsist(consists[rearId])
	return { ok = true, message = "Uncoupled " .. rearMeta.displayName }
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
	routeStnKeys: { string }?,
	ticketPrice: number?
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
		initialBlocks,
		ticketPrice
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
		gw.CanCollide = (resolvedType ~= "Freight")
		gw:SetAttribute("GangwayIndex", carIdx - 1)
		gw.Parent = consistFolder
		table.insert(gangwayList, gw)
		table.insert(allModels, gw)
	end

	local trainBoards: { BasePart } = {}
	for _, model in carList do
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				if part.Name == "DestBoard" then
					table.insert(trainBoards, part)
				end
				part.Anchored = true
				if part:IsA("Seat") then
					part.CanCollide = false
				else
					part.CanCollide = RailSimulationRules.isSolidTrainPart(part.Name)
				end
			end
		end
	end

	local initialStops =
		computeRouteStationStops(poly, cachedStations, cars, if sourceLineId then routeStnKeys else nil)
	local startStop = RailSimulationRules.nearestStationStop(initialDist, initialStops, minLead, maxLead)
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
		activePlatformSide = if startStop then startStop.platformSide else -1,
		doorProgress = 1.0,
		currentCurveLimit = trains[id].profile.cruiseSpeed,
		signalAspect = "CLEAR",
		blockAspect = "GREEN",
		signalKey = nil,
		distToObstacle = poly.length,
		heldSeconds = 0,
		lastLampDir = 0,
		lastLampLights = nil,
		sourceLineId = sourceLineId,
		isPlayerSpawned = isPlayerSpawned == true,
		routeSegmentKeys = routeSegKeys or {},
		routeStationKeys = routeStnKeys or {},
		stationStops = initialStops,
		-- Spawn direction already points into the route; reverse only after arriving.
		dwellingAtTerminus = false,
		currentStationName = if startStop then startStop.name else nil,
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
		stopStreak = 0,
		lastStopBonus = 0,
		lastGradedStopKey = nil,
		coupledUnits = {
			{
				carCount = cars,
				trainType = resolvedType,
				trainModelId = modelId,
				displayName = displayName,
				profile = trains[id].profile,
				ticketPrice = trains[id].ticketPrice,
				sourceLineId = sourceLineId,
			},
		},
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
	realSegKeySet: { [string]: boolean }?
): (RailGraphRules.Polyline, { Vector3 }, { string })
	local juncPts: { Vector3 } = {}
	local segKeys: { string } = {}
	for _, seg in path do
		local sk = segKey(seg.x, seg.z, seg.heading)
		if not realSegKeySet or realSegKeySet[sk] then
			table.insert(segKeys, sk)
		end
		if turnoutStands[sk] then
			table.insert(juncPts, turnoutStands[sk].center)
		end
	end
	local halfMap = (Config.MAP_CELLS * Config.GRID_SIZE) * 0.5
	local rawPts = RailGraphRules.chainPoints(path, Config.GRID_SIZE, -halfMap, -halfMap)
	return RailGraphRules.buildPolyline(rawPts), juncPts, segKeys
end

local function refreshConsistRouteIfExtended(
	consist: TrainConsist,
	rt: TrainRuntime,
	effectiveSegs: { RailGraphRules.SegmentRef },
	stationList: { StationEntry },
	realSegKeySet: { [string]: boolean }
)
	local leadCar = consist.cars[1]
	if not leadCar or not leadCar.PrimaryPart then
		return
	end
	local leadPos = leadCar.PrimaryPart.Position
	local leadLook = leadCar.PrimaryPart.CFrame.LookVector
	local nearestSeg: RailGraphRules.SegmentRef? = nil
	local bestDistSq = 24 * 24
	for _, seg in effectiveSegs do
		local w = GridUtil.gridToWorld(seg.x, seg.z, 0)
		local dSq = (w.X - leadPos.X) ^ 2 + (w.Z - leadPos.Z) ^ 2
		if dSq <= bestDistSq then
			bestDistSq = dSq
			nearestSeg = seg
		end
	end
	if not nearestSeg then
		return
	end
	local chain = RailGraphRules.traceConnectedChain(nearestSeg, effectiveSegs, stationList)
	local newPoly, newJuncPts, newSegKeys = buildRouteFromSegmentPath(chain, realSegKeySet)
	if newPoly.length <= consist.poly.length + 1.0 then
		return
	end
	local newDist = RailGraphRules.closestDistance(newPoly, leadPos.X, leadPos.Z)
	local _, _, ux, uz = RailGraphRules.samplePolyline(newPoly, newDist)
	if ux * leadLook.X + uz * leadLook.Z < 0 then
		local reversed = {}
		for i = #newPoly.points, 1, -1 do
			table.insert(reversed, newPoly.points[i])
		end
		newPoly = RailGraphRules.buildPolyline(reversed)
		newDist = RailGraphRules.closestDistance(newPoly, leadPos.X, leadPos.Z)
	end
	local newMin, newMax, fits = RailSimulationRules.consistBounds(newPoly.length, rt.carCount)
	if not fits then
		return
	end
	consist.poly = newPoly
	rt.routeLength = newPoly.length
	rt.distance = math.clamp(newDist, newMin, newMax)
	consist.junctionWorldPoints = newJuncPts
	consist.routeSegmentKeys = newSegKeys
	consist.signalKey = nil
	consist.stationStops = computeRouteStationStops(newPoly, cachedStations, rt.carCount)
	local routeVal = leadCar:FindFirstChild("TrainRoute")
	if routeVal and routeVal:IsA("StringValue") then
		routeVal.Value = HttpService:JSONEncode(newPoly.points)
	end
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
	cachedStations = table.clone(stationList)
	for id, consist in consists do
		local rt = trains[id]
		consist.stationStops = computeRouteStationStops(
			consist.poly,
			cachedStations,
			if rt then rt.carCount else 2,
			if consist.sourceLineId then consist.routeStationKeys else nil
		)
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
	syncTurnouts(segs, effectiveSegs)
	clearChainSignals()
	for id, consist in consists do
		local rt = trains[id]
		if rt and not consist.sourceLineId then
			refreshConsistRouteIfExtended(consist, rt, effectiveSegs, stationList, realSegKeySet)
		end
	end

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
				local firstStop = line.stopAnchors[1]
				local lastStop = line.stopAnchors[#line.stopAnchors]
				local firstStn = stationByKey[stationKey(firstStop.x, firstStop.z)]
				local lastStn = stationByKey[stationKey(lastStop.x, lastStop.z)]
				if firstStn then
					fullPath = RailGraphRules.extendPathThroughStation(fullPath, firstStn, true)
				end
				if lastStn then
					fullPath = RailGraphRules.extendPathThroughStation(fullPath, lastStn, false)
				end
				fullPath = RailGraphRules.extendPathAlongConnectedTrack(fullPath, effectiveSegs, true, stationList)
				fullPath = RailGraphRules.extendPathAlongConnectedTrack(fullPath, effectiveSegs, false, stationList)
				local poly, juncPts, segKeys = buildRouteFromSegmentPath(fullPath, realSegKeySet)
				local s1Label = string.format("Station (%d,%d)", firstStop.x, firstStop.z)
				local s2Label = string.format("Station (%d,%d)", lastStop.x, lastStop.z)
				local escapePos = GridUtil.gridToWorld(firstStop.x, firstStop.z, 2)
				local lineCars = math.clamp(math.floor(line.carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
				local lineFare = math.clamp(
					math.floor(line.ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE),
					RailSimulationRules.MIN_TICKET_PRICE,
					RailSimulationRules.MAX_TICKET_PRICE
				)
				local lineTrainType: RailSimulationRules.TrainType
				local lineModelId: string?
				if line.trainModelId == "Freight" then
					lineTrainType = "Freight"
					lineModelId = nil
				elseif line.trainModelId == "Subway" then
					lineTrainType = "Subway"
					lineModelId = nil
				elseif line.trainModelId and RailModelRules.isTrainModelId(line.trainModelId) then
					local m = RailModelRules.getTrainModel(line.trainModelId)
					lineTrainType = if m.category == "Commuter" then "Commuter" else "Express"
					lineModelId = m.id
				else
					local lineDesc = string.lower(line.id or "")
					local isExpressLine = string.find(lineDesc, "express", 1, true) ~= nil
						or string.find(lineDesc, "shinkansen", 1, true) ~= nil
						or string.find(lineDesc, "bullet", 1, true) ~= nil
					lineTrainType = if isExpressLine then "Express" else "Commuter"
					lineModelId = if isExpressLine then "N700S_Supreme" else nil
				end

				-- Sync live ticket fare & trim excess non-driven trains if line fleet count was lowered.
				local activeForLine: { string } = {}
				for id, consist in consists do
					if consist.sourceLineId == line.id then
						if trains[id] then
							trains[id].ticketPrice = lineFare
							trains[id].servicePattern = line.servicePattern or trains[id].servicePattern
							trains[id].dwellSeconds = line.dwellSeconds or trains[id].dwellSeconds
						end
						if not consist.driver then
							table.insert(activeForLine, id)
						end
					end
				end
				while RailSimulationService.getLineTrainCount(line.id) > line.trainCount and #activeForLine > 0 do
					local dropId = table.remove(activeForLine)
					if dropId then
						despawnConsist(dropId)
					end
				end

				local minLead, maxLead, fits = RailSimulationRules.consistBounds(poly.length, lineCars)
				if fits then
					local lineStops = computeRouteStationStops(poly, stationList, lineCars, stnKeys)
					while RailSimulationService.getLineTrainCount(line.id) < line.trainCount do
						local curOnLine = RailSimulationService.getLineTrainCount(line.id)
						local spawnCandidates = if curOnLine == 0
							then (if #lineStops > 0
								then { lineStops[1].distance, minLead, (minLead + maxLead) * 0.5, maxLead }
								else { minLead, (minLead + maxLead) * 0.5, maxLead })
							else (if #lineStops > 0
								then { lineStops[#lineStops].distance, maxLead, (minLead + maxLead) * 0.5, minLead }
								else { maxLead, (minLead + maxLead) * 0.5, minLead })
						local clearDist = findClearSpawnDistance(poly, lineCars, spawnCandidates)
						if not clearDist then
							break
						end
						local spawnedId = mountConsist(
							poly,
							escapePos,
							line.dwellSeconds,
							s1Label,
							s2Label,
							lineTrainType,
							juncPts,
							lineCars,
							clearDist,
							lineModelId,
							line.id,
							false,
							segKeys,
							stnKeys,
							lineFare
						)
						if not spawnedId then
							break
						end
						local spawned = trains[spawnedId]
						if spawned then
							spawned.servicePattern = line.servicePattern or spawned.servicePattern
							spawned.direction = if clearDist > (minLead + maxLead) * 0.5 then -1 else 1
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
				path = RailGraphRules.extendPathThroughStation(path, s1, true)
				path = RailGraphRules.extendPathThroughStation(path, s2, false)
				path = RailGraphRules.extendPathAlongConnectedTrack(path, effectiveSegs, true, stationList)
				path = RailGraphRules.extendPathAlongConnectedTrack(path, effectiveSegs, false, stationList)
				local poly, juncPts, segKeys = buildRouteFromSegmentPath(path, realSegKeySet)
				local shuttleStops = computeRouteStationStops(poly, stationList, 2)
				local startDist = if #shuttleStops > 0 then shuttleStops[1].distance else nil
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
					startDist,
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
	trainModelId: string?,
	preferredHeading: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	cachedStations = table.clone(stationList)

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
			if d <= 3 and d < nearDist then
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

	if clickedSeg then
		local chain = RailGraphRules.traceConnectedChain(clickedSeg, effectiveSegments, stationList)
		for _, seg in chain do
			local sk = segKey(seg.x, seg.z, seg.heading)
			if realSegKeySet[sk] then
				table.insert(segKeys, sk)
			end
			if turnoutStands[sk] then
				table.insert(juncPts, turnoutStands[sk].center)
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
	local consistHalfSpan = ((cars - 1) * RailSimulationRules.CAR_SPACING) * 0.5
	local distance: number
	local reverseDistance: number
	if clickedStation then
		local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
		local rail = if city then city:FindFirstChild("Rail") else nil
		local rawStn = if rail
			then rail:FindFirstChild("stn:" .. stationKey(clickedStation.anchorX, clickedStation.anchorZ))
			else nil
		local stnModel: Model? = if rawStn and rawStn:IsA("Model") then rawStn else nil
		local berthPos = stationBerthWorldPos(clickedStation, stnModel)
		local berthDist = RailGraphRules.closestDistance(poly, berthPos.X, berthPos.Z)
		distance = berthDist + consistHalfSpan
		reverseDistance = (poly.length - berthDist) + consistHalfSpan
	else
		local click = GridUtil.gridToWorld(x, z, 0)
		distance =
			RailGraphRules.closestDistance(poly, if point then point.X else click.X, if point then point.Y else click.Z)
		reverseDistance = poly.length - distance
	end
	local wantPreferredDir = typeof(preferredHeading) == "number"
		and RailPlacementRules.VALID_HEADINGS[preferredHeading]
	local function matchesPreferredHeading(): boolean
		if not wantPreferredDir then
			return true
		end
		local _, _, ux, uz = RailGraphRules.samplePolyline(poly, math.clamp(distance, 0, poly.length))
		local pfx, pfz = RailPlacementRules.headingVector(preferredHeading :: number)
		return ux * pfx + uz * pfz >= -0.25
	end
	local preferReverseForBounds = math.abs(reverseDistance - math.clamp(reverseDistance, minLead, maxLead))
		< math.abs(distance - math.clamp(distance, minLead, maxLead))
	local reverseFitsBounds = reverseDistance >= minLead - 6 and reverseDistance <= maxLead + 6
	local flipByHeading = wantPreferredDir and not matchesPreferredHeading() and reverseFitsBounds
	if flipByHeading or (not wantPreferredDir and preferReverseForBounds) then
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
	local leadX, leadZ = RailGraphRules.samplePolyline(poly, clearDist)
	local modelTitle = if trainType == "Freight"
		then "Freight"
		elseif trainModelId then RailModelRules.getTrainModel(trainModelId).displayName
		else (trainType or "Commuter")
	return {
		ok = true,
		spawnX = leadX,
		spawnZ = leadZ,
		message = string.format(
			"Spawned %s (%d cars, %d active) — press M then F to drive",
			modelTitle,
			cars,
			RailSimulationService.getActiveCount()
		),
	}
end

return RailSimulationService
