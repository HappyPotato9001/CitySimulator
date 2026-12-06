--!strict
--[[
	Orchestrates RailHud (Japanese Driver Cab HUD, Citizen Boarding Prompt, Passenger HUD,
	Track Placement Helper Strip, Rail Lines Drawer), One-Handle Mascon inputs, and
	left-hand Japanese Cab POV (panoramic windscreen, animated Mascon lever,
	SurfaceGui cab monitor, and rain wiper). Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FeedbackSounds = require(ReplicatedStorage.Shared.FeedbackSounds)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailPose = require(ReplicatedStorage.Shared.RailPose)
local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)

local PlacementController = require(script.Parent.PlacementController)
local okEnv, EnvironmentController = pcall(require, script.Parent.EnvironmentController)
local Notify = require(script.Parent.Parent.UI.Notify)
local RailHud = require(script.Parent.Parent.UI.RailHud)

local TrainHudController = {}

local player = Players.LocalPlayer
local seq = 0
local notch = 0 -- -8 (EB) .. -7..-1 (B7..B1) .. 0 (N) .. 1..4 (P1..P4)
local masconInverted = false
local reverser = 1 -- 1 (FWD) | 0 (N) | -1 (REV)
local emergencyRequested = false
local doorsRequested = true
local lightsOn = true
local holdPlus = false
local holdMinus = false
local holdAccum = 0
local hornQueued = false
local camMode: "Cab" | "Chase" | "Window" = "Cab"
local camBound = false
local boardingBusy = false
local lastDwellStatus = ""
local selectedTrainType: RailSimulationRules.TrainType = "Commuter"
local selectedModelId: string? = RailModelRules.DEFAULT_MODEL_ID
local selectedCarCount = 2
local visualLeadDist: number? = nil
local visualRoute: RailGraphRules.Polyline? = nil
local doorParts: { [Model]: { BasePart } } = {}
local wheelParts: { [Model]: { BasePart } } = {}
local routeSource: StringValue? = nil

local cabOverlayModel: Model? = nil
local cabPillarLeft: BasePart? = nil
local cabPillarRight: BasePart? = nil
local cabHeader: BasePart? = nil
local cabDesk: BasePart? = nil
local cabMasconBase: BasePart? = nil
local cabMasconHandle: BasePart? = nil
local cabMonitor: BasePart? = nil
local cabMonitorLabel: TextLabel? = nil
local cabMonitorSignalBar: TextLabel? = nil
local cabWiper: BasePart? = nil
local hiddenCarModels: { Model } = {}

local hudHandle: RailHud.RailHudHandle? = nil
local remotesRef: Remotes.RemoteMap? = nil
local dockContextObj: GuiObject? = nil
local lastPlacementState: PlacementController.RailPreviewState? = nil
local drawerOpen = false
local drawerLoading = false
local cachedOverview: {
	activeTrains: number,
	maxTrains: number,
	stations: { RailHud.StationSummary },
	lines: { RailHud.LineSummary },
	message: string?,
	isError: boolean?,
} =
	{
		activeTrains = 0,
		maxTrains = 2,
		stations = {},
		lines = {},
		message = nil,
		isError = false,
	}

local function setCharacterHidden(hidden: boolean)
	local char = player.Character
	if not char then
		return
	end
	local mod = if hidden then 1 else 0
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") or desc:IsA("Decal") then
			desc.LocalTransparencyModifier = mod
		end
	end
end

local function destroyCabOverlay()
	if cabOverlayModel then
		cabOverlayModel:Destroy()
		cabOverlayModel = nil
	end
	cabPillarLeft = nil
	cabPillarRight = nil
	cabHeader = nil
	cabDesk = nil
	cabMasconBase = nil
	cabMasconHandle = nil
	cabMonitor = nil
	cabMonitorLabel = nil
	cabMonitorSignalBar = nil
	cabWiper = nil
end

local function ensureCabOverlay(cam: Camera)
	if cabOverlayModel and cabOverlayModel.Parent == cam then
		return
	end
	destroyCabOverlay()
	local model = Instance.new("Model")
	model.Name = "TrainCabOverlay"

	local function makeFramePart(name: string, size: Vector3, color: Color3, mat: Enum.Material?): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = mat or Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Parent = model
		return p
	end

	cabPillarLeft = makeFramePart("LeftPillar", Vector3.new(0.07, 2.35, 0.08), Theme.Colors.bg)
	cabPillarRight = makeFramePart("RightPillar", Vector3.new(0.07, 2.35, 0.08), Theme.Colors.bg)
	cabHeader = makeFramePart("TopHeader", Vector3.new(4.4, 0.10, 0.10), Theme.Colors.bgElevated)
	cabDesk = makeFramePart("DriverDesk", Vector3.new(4.2, 0.20, 0.44), Color3.fromRGB(30, 36, 46))
	cabMasconBase = makeFramePart("MasconBase", Vector3.new(0.20, 0.07, 0.30), Theme.Colors.bgAlt)
	cabMasconHandle = makeFramePart("MasconHandle", Vector3.new(0.07, 0.20, 0.05), Theme.Colors.accent)
	cabMonitor = makeFramePart("CabMonitor", Vector3.new(0.52, 0.26, 0.05), Theme.Colors.bgElevated)
	cabWiper = makeFramePart("WiperArm", Vector3.new(0.03, 0.72, 0.03), Theme.Colors.strokeStrong)

	local sg = Instance.new("SurfaceGui")
	sg.Name = "MonitorGui"
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 400
	sg.Parent = cabMonitor

	local screenFrame = Instance.new("Frame")
	screenFrame.Name = "Screen"
	screenFrame.Size = UDim2.fromScale(1, 1)
	screenFrame.BackgroundColor3 = Theme.Colors.bg
	screenFrame.BackgroundTransparency = 0.04
	screenFrame.BorderSizePixel = 0
	screenFrame.Parent = sg

	local hdr = Instance.new("TextLabel")
	hdr.Name = "Header"
	hdr.Size = UDim2.fromScale(1, 0.25)
	hdr.BackgroundColor3 = Theme.Colors.bgElevated
	hdr.BorderSizePixel = 0
	hdr.Font = Theme.Font.mono
	hdr.TextScaled = true
	hdr.TextColor3 = Theme.Colors.textDim
	hdr.Text = "CAB MONITOR"
	hdr.Parent = screenFrame

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Telemetry"
	lbl.Position = UDim2.fromScale(0.04, 0.27)
	lbl.Size = UDim2.fromScale(0.92, 0.43)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Theme.Font.mono
	lbl.TextScaled = true
	lbl.TextColor3 = Theme.Colors.text
	lbl.Text = "00 km/h · N"
	lbl.Parent = screenFrame
	cabMonitorLabel = lbl

	local sigBar = Instance.new("TextLabel")
	sigBar.Name = "SignalBar"
	sigBar.Position = UDim2.fromScale(0.05, 0.72)
	sigBar.Size = UDim2.fromScale(0.9, 0.24)
	sigBar.BackgroundColor3 = Theme.Colors.overlayHigh
	sigBar.BorderSizePixel = 0
	sigBar.Font = Theme.Font.bold
	sigBar.TextScaled = true
	sigBar.TextColor3 = Theme.Colors.text
	sigBar.Text = "CLEAR"
	Theme.applyCorner(sigBar, Theme.Radius.sm)
	sigBar.Parent = screenFrame
	cabMonitorSignalBar = sigBar

	model.Parent = cam
	cabOverlayModel = model
end

local function isRainyWeather(): boolean
	if not okEnv or not EnvironmentController or not EnvironmentController.getLastSnapshot then
		return false
	end
	local snap = EnvironmentController.getLastSnapshot()
	if not snap then
		return false
	end
	local id = snap.weatherId
	return id == "Rain" or id == "HeavyRain" or id == "Storm" or (snap.rainRate or 0) > 0
end

local function updateCabOverlay(cam: Camera, spd: number, signalAspect: string, atpActive: boolean)
	ensureCabOverlay(cam)
	local baseCf = cam.CFrame
	if cabPillarLeft then
		cabPillarLeft.CFrame = baseCf * CFrame.new(-2.08, 0.04, -1.75) * CFrame.Angles(0, 0, math.rad(-3))
	end
	if cabPillarRight then
		cabPillarRight.CFrame = baseCf * CFrame.new(2.14, 0.04, -1.75) * CFrame.Angles(0, 0, math.rad(3))
	end
	if cabHeader then
		cabHeader.CFrame = baseCf * CFrame.new(0.03, 1.18, -1.75)
	end
	if cabDesk then
		cabDesk.CFrame = baseCf * CFrame.new(0, -1.04, -1.55) * CFrame.Angles(math.rad(-10), 0, 0)
	end
	if cabMasconBase then
		cabMasconBase.CFrame = baseCf * CFrame.new(-0.78, -0.84, -1.42) * CFrame.Angles(math.rad(-10), 0, 0)
	end
	if cabMasconHandle then
		local handlePitch = math.rad(-notch * 4.5)
		local handlePivot = baseCf * CFrame.new(-0.78, -0.80, -1.42) * CFrame.Angles(handlePitch, 0, 0)
		cabMasconHandle.CFrame = handlePivot * CFrame.new(0, 0.10, 0)
	end
	if cabMonitor then
		cabMonitor.CFrame = baseCf * CFrame.new(0.82, -0.80, -1.54) * CFrame.Angles(math.rad(-10), math.rad(-8), 0)
	end
	if cabMonitorLabel then
		local _, _, nLabel = RailDriverRules.notchToControls(notch)
		local kmh = RailDriverRules.speedToKmh(spd)
		cabMonitorLabel.Text = string.format("%02d km/h · %s", kmh, nLabel)
	end
	if cabMonitorSignalBar then
		local atpTxt = if atpActive then " [ATS]" else ""
		cabMonitorSignalBar.Text = signalAspect .. atpTxt
		local isStop = signalAspect == "STOP" or signalAspect == "RED"
		local isCaution = signalAspect == "CAUTION" or signalAspect == "YELLOW"
		local isReduced = signalAspect == "REDUCED"
		cabMonitorSignalBar.BackgroundColor3 = if isStop
			then Theme.Colors.overlayAlert
			elseif isCaution then Theme.Colors.overlayMid
			elseif isReduced then Theme.Colors.accent
			else Theme.Colors.overlayHigh
		cabMonitorSignalBar.TextColor3 = if isCaution then Theme.Colors.bg else Theme.Colors.text
	end
	if cabWiper then
		local wiperAngle = if isRainyWeather() and not Theme.isReducedMotion()
			then math.sin(os.clock() * 3.8) * math.rad(38)
			else math.rad(82)
		local pivot = baseCf * CFrame.new(-0.20, -0.92, -1.76)
		cabWiper.CFrame = pivot * CFrame.Angles(0, 0, wiperAngle) * CFrame.new(0, 0.36, 0)
	end
end

local function findActiveTrains(): (Model?, Model?)
	local city = Workspace:FindFirstChild("City")
	local rail = if city then city:FindFirstChild("Rail") else nil
	local trainsFolder = if rail then rail:FindFirstChild("Trains") else nil
	if not trainsFolder then
		return nil, nil
	end
	local lead: Model? = nil
	local rear: Model? = nil
	local lastIndex = 1
	for _, car in trainsFolder:GetChildren() do
		local index = car:GetAttribute("ConsistIndex")
		if car:IsA("Model") and typeof(index) == "number" then
			if index == 1 then
				lead = car
			elseif index > lastIndex then
				rear = car
				lastIndex = index
			end
		end
	end
	return lead, rear
end

local function restoreHiddenCabModels()
	for _, m in hiddenCarModels do
		for _, desc in m:GetDescendants() do
			if desc:IsA("BasePart") or desc:IsA("Decal") then
				desc.LocalTransparencyModifier = 0
			elseif desc:IsA("SurfaceGui") then
				desc.Enabled = true
			end
		end
	end
	table.clear(hiddenCarModels)
end

local function applyHiddenCabModel(car: Model?)
	if not car then
		return
	end
	for i = #hiddenCarModels, 1, -1 do
		local m = hiddenCarModels[i]
		if m ~= car then
			for _, desc in m:GetDescendants() do
				if desc:IsA("BasePart") or desc:IsA("Decal") then
					desc.LocalTransparencyModifier = 0
				elseif desc:IsA("SurfaceGui") then
					desc.Enabled = true
				end
			end
			table.remove(hiddenCarModels, i)
		end
	end
	for _, existing in hiddenCarModels do
		if existing == car then
			return
		end
	end
	for _, desc in car:GetDescendants() do
		if desc:IsA("BasePart") or desc:IsA("Decal") then
			desc.LocalTransparencyModifier = 1
		elseif desc:IsA("SurfaceGui") then
			desc.Enabled = false
		end
	end
	table.insert(hiddenCarModels, car)
end

local function restoreCamera()
	destroyCabOverlay()
	restoreHiddenCabModels()
	if camBound then
		camBound = false
		pcall(function()
			RunService:UnbindFromRenderStep("TrainCabCamera")
		end)
	end
	setCharacterHidden(false)
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Custom
	end
end

local function pushDrawerState()
	if not hudHandle then
		return
	end
	hudHandle.updateDrawer({
		open = drawerOpen,
		loading = drawerLoading,
		activeTrains = cachedOverview.activeTrains,
		maxTrains = cachedOverview.maxTrains,
		selectedTrainType = selectedTrainType,
		selectedModelId = selectedModelId,
		selectedCarCount = selectedCarCount,
		stations = cachedOverview.stations,
		lines = cachedOverview.lines,
		message = cachedOverview.message,
		isError = cachedOverview.isError,
	})
end

local function pushPlacementState()
	if not hudHandle or not lastPlacementState then
		return
	end
	local dockOpen = if dockContextObj then dockContextObj.Visible else false
	hudHandle.updatePlacement({
		active = lastPlacementState.active,
		label = lastPlacementState.label,
		action = lastPlacementState.action,
		heading = lastPlacementState.heading,
		elevation = lastPlacementState.elevation,
		snapped = lastPlacementState.snapped,
		isCrossing = lastPlacementState.isCrossing,
		isRamp = lastPlacementState.isRamp,
		valid = lastPlacementState.valid,
		touchDraft = lastPlacementState.touchDraft,
		dockContextOpen = dockOpen,
	})
end

function TrainHudController.refreshRailOverview()
	if not ReleaseConfig.ENABLE_TRAINS or not remotesRef then
		return
	end
	drawerLoading = true
	pushDrawerState()
	task.spawn(function()
		local ok, res = pcall(function()
			return (remotesRef :: Remotes.RemoteMap).PlaceRail:InvokeServer("GetOverview", 0, 0, 0, "None", 0)
		end)
		drawerLoading = false
		if ok and typeof(res) == "table" and res.ok then
			cachedOverview.activeTrains = res.activeTrains or 0
			cachedOverview.maxTrains = res.maxTrains or 2
			cachedOverview.stations = res.stations or {}
			cachedOverview.lines = res.lines or {}
			cachedOverview.isError = false
		else
			cachedOverview.message = (ok and typeof(res) == "table" and res.message) or "Could not load rail network"
			cachedOverview.isError = true
		end
		pushDrawerState()
	end)
end

function TrainHudController.toggleRailLinesDrawer()
	if not ReleaseConfig.ENABLE_TRAINS or not hudHandle then
		return
	end
	drawerOpen = not drawerOpen
	cachedOverview.message = nil
	cachedOverview.isError = false
	pushDrawerState()
	if drawerOpen then
		TrainHudController.refreshRailOverview()
	end
end

local function refreshTrainHud()
	if not hudHandle then
		return
	end
	local riding = player:GetAttribute("RidingTrainId") ~= nil
	local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
	local lead, coach = findActiveTrains()
	local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
	local spdLim = if lead
		then (lead:GetAttribute("TrainSpeedLimit") :: number?) or RailDriverRules.CRUISE_SPEED
		else RailDriverRules.CRUISE_SPEED
	local srvReverser = if lead and typeof(lead:GetAttribute("TrainReverser")) == "number"
		then lead:GetAttribute("TrainReverser") :: number
		else reverser
	local doorsOpen = if lead then lead:GetAttribute("TrainDoorsOpen") == true else doorsRequested
	local doorProgress = if lead and typeof(lead:GetAttribute("TrainDoorProgress")) == "number"
		then lead:GetAttribute("TrainDoorProgress") :: number
		else (if doorsOpen then 1 else 0)
	local hasDriver = if lead then lead:GetAttribute("TrainHasDriver") == true else false
	local trainName = if lead and typeof(lead:GetAttribute("TrainName")) == "string"
		then lead:GetAttribute("TrainName") :: string
		else "Express Shuttle"
	local nextStation = if lead and typeof(lead:GetAttribute("TrainNextStation")) == "string"
		then lead:GetAttribute("TrainNextStation") :: string
		else "Terminus"
	local scheduleStatus = if lead and typeof(lead:GetAttribute("TrainScheduleStatus")) == "string"
		then lead:GetAttribute("TrainScheduleStatus") :: string
		else "On Time"
	local dwellStatus = if lead and typeof(lead:GetAttribute("TrainDwellStatus")) == "string"
		then lead:GetAttribute("TrainDwellStatus") :: string
		else ""
	local servicePattern = if lead and typeof(lead:GetAttribute("TrainServicePattern")) == "string"
		then lead:GetAttribute("TrainServicePattern") :: string
		else "LOCAL"
	local departsIn = if lead and typeof(lead:GetAttribute("TrainDepartsIn")) == "number"
		then lead:GetAttribute("TrainDepartsIn") :: number
		else 0
	local nextSummary = if dwellStatus == "Boarding" or dwellStatus == "Doors Closing"
		then string.format("%s · %s · %s · Departs %02ds", servicePattern, nextStation, scheduleStatus, departsIn)
		else string.format("%s · %s · %s", servicePattern, nextStation, scheduleStatus)
	if dwellStatus == "Doors Closing" and lastDwellStatus ~= "Doors Closing" and FeedbackSounds.railBell ~= "" then
		local pg = player:FindFirstChildOfClass("PlayerGui")
		if pg then
			local bell = Instance.new("Sound")
			bell.SoundId = FeedbackSounds.railBell
			bell.Volume = 0.4
			bell.Parent = pg
			bell.Ended:Connect(function()
				bell:Destroy()
			end)
			bell:Play()
		end
	end
	lastDwellStatus = dwellStatus
	local nextDistance = if lead then (lead:GetAttribute("TrainNextDistance") :: number?) or 0 else 0
	local atBerth = if lead then lead:GetAttribute("TrainAtBerth") == true else false
	local stopOffset = if lead and typeof(lead:GetAttribute("TrainStopOffset")) == "number"
		then lead:GetAttribute("TrainStopOffset") :: number
		else 0
	local stopGrade = if lead and typeof(lead:GetAttribute("TrainStopGrade")) == "string"
		then lead:GetAttribute("TrainStopGrade") :: string
		else ""
	local stopStatus = if lead and typeof(lead:GetAttribute("TrainStopStatus")) == "string"
		then lead:GetAttribute("TrainStopStatus") :: string
		else ""
	local signalAspect = if lead and typeof(lead:GetAttribute("TrainSignal")) == "string"
		then lead:GetAttribute("TrainSignal") :: string
		else "CLEAR"
	local atpActive = if lead then lead:GetAttribute("TrainAtpActive") == true else false
	local deadmanWarn = if lead then lead:GetAttribute("TrainDeadmanWarn") == true else false
	local ebLatched = if lead then lead:GetAttribute("TrainEmergencyLatched") == true else emergencyRequested
	local trainType = if lead and typeof(lead:GetAttribute("TrainType")) == "string"
		then lead:GetAttribute("TrainType") :: string
		else "Commuter"
	local doorSide = if lead and typeof(lead:GetAttribute("TrainDoorSide")) == "string"
		then lead:GetAttribute("TrainDoorSide") :: string
		else "Left"
	local routeProgress = if lead and typeof(lead:GetAttribute("TrainProgress")) == "number"
		then lead:GetAttribute("TrainProgress") :: number
		else 0
	local startLabel = if lead and typeof(lead:GetAttribute("TrainStartLabel")) == "string"
		then lead:GetAttribute("TrainStartLabel") :: string
		else "West"
	local endLabel = if lead and typeof(lead:GetAttribute("TrainEndLabel")) == "string"
		then lead:GetAttribute("TrainEndLabel") :: string
		else "East"
	local junctionAhead = if lead then lead:GetAttribute("TrainJunctionAhead") == true else false
	local junctionBranch = if lead and typeof(lead:GetAttribute("TrainJunctionBranch")) == "string"
		then lead:GetAttribute("TrainJunctionBranch") :: string
		else "Straight"

	if riding and driving then
		local _, _, notchLabel = RailDriverRules.notchToControls(notch)
		local revLabel = if srvReverser == 1 then "FWD" elseif srvReverser == -1 then "REV" else "N"
		hudHandle.updateDriver({
			visible = true,
			kmh = RailDriverRules.speedToKmh(spd),
			limitKmh = RailDriverRules.speedToKmh(spdLim),
			speedRatio = math.clamp(spd / math.max(1, spdLim), 0, 1),
			notchLabel = notchLabel,
			notchValue = notch,
			masconInverted = masconInverted,
			reverserLabel = revLabel,
			signalAspect = signalAspect,
			nextStation = nextSummary,
			nextDistance = nextDistance,
			atBerth = atBerth,
			stopOffset = stopOffset,
			stopGrade = stopGrade,
			stopStatus = stopStatus,
			doorsOpen = doorsOpen,
			doorProgress = doorProgress,
			lightsOn = lightsOn,
			atpActive = atpActive,
			deadmanWarn = deadmanWarn,
			emergencyLatched = ebLatched,
			camMode = camMode,
			trainType = trainType,
			trainModelId = if lead then lead:GetAttribute("TrainModelId") else nil,
			doorSide = doorSide,
			routeProgress = routeProgress,
			startLabel = startLabel,
			endLabel = endLabel,
			junctionAhead = junctionAhead,
			junctionBranch = junctionBranch,
		})
		hudHandle.updatePassenger({
			visible = false,
			trainName = trainName,
			nextStation = nextStation,
			doorsOpen = doorsOpen,
			doorSide = doorSide,
			camMode = camMode,
		})
		hudHandle.updateBoardPrompt({
			visible = false,
			hasDriver = hasDriver,
			busy = boardingBusy,
		})
		return
	elseif riding then
		hudHandle.updateDriver({
			visible = false,
			kmh = 0,
			limitKmh = 64,
			speedRatio = 0,
			notchLabel = "N",
			notchValue = 0,
			masconInverted = masconInverted,
			reverserLabel = "FWD",
			signalAspect = "CLEAR",
			nextStation = nextStation,
			nextDistance = 0,
			atBerth = false,
			stopOffset = 0,
			stopGrade = "",
			stopStatus = "",
			doorsOpen = doorsOpen,
			doorProgress = doorProgress,
			lightsOn = lightsOn,
			atpActive = false,
			deadmanWarn = false,
			emergencyLatched = false,
			camMode = camMode,
			trainType = trainType,
			trainModelId = if lead then lead:GetAttribute("TrainModelId") else nil,
			doorSide = doorSide,
			routeProgress = routeProgress,
			startLabel = startLabel,
			endLabel = endLabel,
			junctionAhead = false,
			junctionBranch = "Straight",
		})
		hudHandle.updatePassenger({
			visible = true,
			trainName = trainName,
			nextStation = nextSummary,
			doorsOpen = doorsOpen,
			doorSide = doorSide,
			camMode = camMode,
		})
		hudHandle.updateBoardPrompt({
			visible = false,
			hasDriver = hasDriver,
			busy = boardingBusy,
		})
		return
	end

	hudHandle.updateDriver({
		visible = false,
		kmh = 0,
		limitKmh = 64,
		speedRatio = 0,
		notchLabel = "N",
		notchValue = 0,
		masconInverted = masconInverted,
		reverserLabel = "FWD",
		signalAspect = "CLEAR",
		nextStation = "",
		nextDistance = 0,
		atBerth = false,
		stopOffset = 0,
		stopGrade = "",
		stopStatus = "",
		doorsOpen = doorsOpen,
		doorProgress = doorProgress,
		lightsOn = lightsOn,
		atpActive = false,
		deadmanWarn = false,
		emergencyLatched = false,
		camMode = camMode,
		trainType = "Commuter",
		doorSide = doorSide,
		routeProgress = 0,
		startLabel = "West",
		endLabel = "East",
		junctionAhead = false,
		junctionBranch = "Straight",
	})
	hudHandle.updatePassenger({
		visible = false,
		trainName = trainName,
		nextStation = "",
		doorsOpen = doorsOpen,
		doorSide = doorSide,
		camMode = camMode,
	})

	local showBoard = false
	if lead and lead.PrimaryPart and player.Character then
		local hrp = player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local d1 = (hrp.Position - lead.PrimaryPart.Position).Magnitude
			local d2 = if coach and coach.PrimaryPart
				then (hrp.Position - coach.PrimaryPart.Position).Magnitude
				else math.huge
			if math.min(d1, d2) <= 28 and doorsOpen and spd <= 0.1 then
				showBoard = true
			end
		end
	end
	hudHandle.updateBoardPrompt({
		visible = showBoard,
		hasDriver = hasDriver,
		busy = boardingBusy,
	})
end

function TrainHudController.init(remotes: Remotes.RemoteMap)
	if not ReleaseConfig.ENABLE_TRAINS then
		return
	end
	remotesRef = remotes

	local playerGui = player:WaitForChild("PlayerGui")
	local cityHud = playerGui:WaitForChild("CityHUD", 30)
	if not cityHud then
		return
	end

	local function stepNotch(delta: number, applyInvert: boolean?)
		notch = RailDriverRules.stepMascon(notch, delta, applyInvert == true and masconInverted)
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		if notch > RailDriverRules.MIN_NOTCH and notch >= 0 and spd <= 0.05 then
			emergencyRequested = false
		end
		refreshTrainHud()
	end

	local function coastNeutral()
		notch = 0
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		if spd <= 0.05 then
			emergencyRequested = false
		end
		refreshTrainHud()
	end

	local function cycleReverser()
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		local targetRev = if reverser == 1 then -1 elseif reverser == -1 then 0 else 1
		local nextRev, allowed = RailDriverRules.resolveReverser(reverser, targetRev, spd)
		if not allowed then
			Notify.push("Stop completely before changing reverser", "warning")
			return
		end
		reverser = nextRev
		refreshTrainHud()
	end

	local function toggleDoors()
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		local atBerth = if lead then lead:GetAttribute("TrainAtBerth") == true else false
		if not doorsRequested then
			if not RailDriverRules.canOpenDoors(spd, atBerth) then
				Notify.push("Align stopped at station platform before opening doors", "warning")
				return
			end
			notch = 0
		end
		doorsRequested = not doorsRequested
		refreshTrainHud()
	end

	local function toggleLights()
		lightsOn = not lightsOn
		refreshTrainHud()
	end

	local function toggleJunction()
		task.spawn(function()
			local ok, res = pcall(function()
				return remotes.PlaceRail:InvokeServer("SwitchJunction", 0, 0, 0, "None", 0)
			end)
			if ok and typeof(res) == "table" and res.message then
				Notify.push(res.message, if res.ok then "info" else "warning")
			end
			refreshTrainHud()
		end)
	end

	local function toggleView()
		camMode = if camMode == "Cab" then "Chase" elseif camMode == "Chase" then "Window" else "Cab"
		if camMode ~= "Cab" then
			destroyCabOverlay()
			restoreHiddenCabModels()
		end
		refreshTrainHud()
	end

	local function exitTrain()
		holdPlus = false
		holdMinus = false
		notch = 0
		emergencyRequested = false
		task.spawn(function()
			pcall(function()
				return remotes.ExitVehicle:InvokeServer()
			end)
		end)
	end

	local function boardTrain()
		if boardingBusy then
			return
		end
		boardingBusy = true
		refreshTrainHud()
		task.spawn(function()
			pcall(function()
				return remotes.EnterVehicle:InvokeServer("train")
			end)
			boardingBusy = false
			refreshTrainHud()
		end)
	end

	hudHandle = RailHud.mount(cityHud, {
		onThrottleStep = function()
			stepNotch(1, false)
		end,
		onThrottleHoldStart = function()
			holdPlus = true
			holdAccum = 0
		end,
		onThrottleHoldEnd = function()
			holdPlus = false
		end,
		onBrakeStep = function()
			stepNotch(-1, false)
		end,
		onBrakeHoldStart = function()
			holdMinus = true
			holdAccum = 0
		end,
		onBrakeHoldEnd = function()
			holdMinus = false
		end,
		onCoastNeutral = coastNeutral,
		onToggleMasconInvert = function()
			masconInverted = not masconInverted
			Notify.push(
				if masconInverted
					then "Mascon handle inverted: S = Power, W = Brake"
					else "Mascon handle standard: W = Power, S = Brake",
				"info"
			)
			refreshTrainHud()
		end,
		onEmergencyStop = function()
			notch = RailDriverRules.MIN_NOTCH
			emergencyRequested = true
			refreshTrainHud()
		end,
		onToggleDoors = toggleDoors,
		onHorn = function()
			hornQueued = true
		end,
		onToggleLights = toggleLights,
		onCycleReverser = cycleReverser,
		onToggleView = toggleView,
		onExitTrain = exitTrain,
		onToggleJunction = toggleJunction,
		onSelectTrainModel = function(choice: string)
			if choice == "Subway" or choice == "Freight" then
				selectedTrainType = choice
				selectedModelId = nil
			else
				local model = RailModelRules.getTrainModel(choice)
				selectedModelId = model.id
				selectedTrainType = if model.category == "Commuter" then "Commuter" else "Express"
			end
			PlacementController.syncTrainSpawnChoice(selectedTrainType, selectedCarCount, selectedModelId)
			pushDrawerState()
		end,
		onSelectCarCount = function(count: number)
			selectedCarCount = math.clamp(math.round(count), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
			PlacementController.syncTrainSpawnChoice(selectedTrainType, selectedCarCount, selectedModelId)
			pushDrawerState()
		end,
		onBoardTrain = boardTrain,
		onRotateRail = function()
			PlacementController.rotateRail(90)
		end,
		onElevStep = function(delta)
			PlacementController.stepRailElevation(delta)
		end,
		onConfirmRailTouch = function()
			PlacementController.confirmRailTouch()
		end,
		onCancelRailTouch = function()
			PlacementController.cancelRailTouch()
		end,
		onToggleLinesDrawer = function()
			TrainHudController.toggleRailLinesDrawer()
		end,
		onRefreshOverview = function()
			TrainHudController.refreshRailOverview()
		end,
		onSpawnTrain = function()
			drawerOpen = false
			pushDrawerState()
			PlacementController.selectTrainSpawn(selectedTrainType, selectedCarCount, selectedModelId)
			Notify.push("Click the track where you want the cab to spawn.", "info")
		end,
		onDespawnTrains = function()
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.PlaceRail:InvokeServer("DespawnTrain", 0, 0, 0, "None", 0)
				end)
				local msg = (ok and typeof(res) == "table" and res.message) or "Could not despawn trains"
				cachedOverview.message = msg
				cachedOverview.isError = not (ok and typeof(res) == "table" and res.ok == true)
				Notify.push(msg, "info")
				TrainHudController.refreshRailOverview()
			end)
		end,
		onCreateLine = function(stops)
			if #stops < 2 then
				cachedOverview.message = "Select at least 2 stations to create a rail line."
				cachedOverview.isError = true
				pushDrawerState()
				return
			end
			local encoded = {}
			for _, stop in stops do
				table.insert(encoded, string.format("%d,%d", stop.x, stop.z))
			end
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.PlaceRail:InvokeServer("CreateLine", 0, 0, 1, table.concat(encoded, ";"), 0)
				end)
				local succeeded = ok and typeof(res) == "table" and res.ok == true
				local msg = (ok and typeof(res) == "table" and res.message) or "Could not create rail line"
				cachedOverview.message = msg
				cachedOverview.isError = not succeeded
				Notify.push(msg, if succeeded then "success" else "warning")
				TrainHudController.refreshRailOverview()
			end)
		end,
		onDeleteLine = function(lineId)
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.PlaceRail:InvokeServer("DeleteLine", 0, 0, 0, lineId, 0)
				end)
				local succeeded = ok and typeof(res) == "table" and res.ok == true
				local msg = (ok and typeof(res) == "table" and res.message) or "Could not remove line"
				cachedOverview.message = msg
				cachedOverview.isError = not succeeded
				TrainHudController.refreshRailOverview()
			end)
		end,
	})

	local dock = cityHud:FindFirstChild("ConstructionDock")
	local ctx = if dock then dock:FindFirstChild("ContextPanel") else nil
	if ctx and ctx:IsA("GuiObject") then
		dockContextObj = ctx
		ctx:GetPropertyChangedSignal("Visible"):Connect(pushPlacementState)
	end

	PlacementController.onRailPreviewChanged(function(state)
		lastPlacementState = state
		pushPlacementState()
	end)
	lastPlacementState = PlacementController.getRailPreviewState()
	pushPlacementState()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if player:GetAttribute("RidingTrainId") == nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.F then
			exitTrain()
		elseif input.KeyCode == Enum.KeyCode.V then
			toggleView()
		elseif player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true then
			if input.KeyCode == Enum.KeyCode.W or input.KeyCode == Enum.KeyCode.Up then
				holdAccum = 0
				stepNotch(1, true)
			elseif input.KeyCode == Enum.KeyCode.S or input.KeyCode == Enum.KeyCode.Down then
				holdAccum = 0
				stepNotch(-1, true)
			elseif input.KeyCode == Enum.KeyCode.N then
				coastNeutral()
			elseif input.KeyCode == Enum.KeyCode.Space then
				notch = RailDriverRules.MIN_NOTCH
				emergencyRequested = true
				refreshTrainHud()
			elseif input.KeyCode == Enum.KeyCode.R then
				cycleReverser()
			elseif input.KeyCode == Enum.KeyCode.L then
				toggleLights()
			elseif input.KeyCode == Enum.KeyCode.Q then
				toggleJunction()
			elseif input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.E then
				toggleDoors()
			elseif input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.H then
				hornQueued = true
			end
		end
	end)

	local function bindCabCamera()
		if camBound then
			return
		end
		camBound = true
		RunService:BindToRenderStep("TrainCabCamera", Enum.RenderPriority.Camera.Value + 1, function()
			if player:GetAttribute("RidingTrainId") == nil then
				restoreCamera()
				return
			end
			local lead, coach = findActiveTrains()
			local cam = Workspace.CurrentCamera
			if not lead or not lead.PrimaryPart or not cam then
				restoreCamera()
				return
			end
			local leadOffYAttr = lead:GetAttribute("PrimaryOffsetY")
			local leadOffY = if typeof(leadOffYAttr) == "number" then leadOffYAttr else 0
			local leadCf = lead.PrimaryPart.CFrame * CFrame.new(0, -leadOffY, 0)
			local dir = (lead:GetAttribute("TrainDirection") :: number?) or 1
			local spd = (lead:GetAttribute("TrainSpeed") :: number?) or 0
			local sig = if typeof(lead:GetAttribute("TrainSignal")) == "string"
				then lead:GetAttribute("TrainSignal") :: string
				else "CLEAR"
			local atp = lead:GetAttribute("TrainAtpActive") == true
			local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
			local cabTargetCar: Model = lead
			local cabFwd = leadCf
			local noseZ = -13.5
			if dir < 0 then
				if coach and coach.PrimaryPart and lead:GetAttribute("TrainType") ~= "Freight" then
					local offYAttr = coach:GetAttribute("PrimaryOffsetY")
					local offY = if typeof(offYAttr) == "number" then offYAttr else 0
					local coachCenterCf = coach.PrimaryPart.CFrame * CFrame.new(0, -offY, 0)
					if coach:GetAttribute("ReverseOriented") == true then
						cabFwd = coachCenterCf
						noseZ = -13.5
					else
						cabFwd = coachCenterCf * CFrame.Angles(0, math.pi, 0)
						noseZ = -12.5
					end
					cabTargetCar = coach
				else
					cabFwd = leadCf * CFrame.Angles(0, math.pi, 0)
				end
			end
			cam.CameraType = Enum.CameraType.Scriptable

			if camMode == "Cab" and driving then
				setCharacterHidden(true)
				applyHiddenCabModel(cabTargetCar)
				local camPos = (cabFwd * CFrame.new(0, 1.8, noseZ)).Position
				cam.CFrame = CFrame.lookAt(camPos, camPos + cabFwd.LookVector, Vector3.yAxis)
				updateCabOverlay(cam, spd, sig, atp)
			elseif camMode == "Window" then
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(true)
				cam.CFrame = cabFwd * CFrame.new(5.1, 1.35, -2.0) * CFrame.Angles(-math.rad(2), math.rad(-10), 0)
			else
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(false)
				local chaseOrigin = if dir < 0 then leadCf * CFrame.Angles(0, math.pi, 0) else leadCf
				local camPos = (chaseOrigin * CFrame.new(0, 14, 34)).Position
				local lookAt = (chaseOrigin * CFrame.new(0, 3, -6)).Position
				cam.CFrame = CFrame.lookAt(camPos, lookAt)
			end
		end)
	end

	local function refreshVisibility()
		local riding = player:GetAttribute("RidingTrainId") ~= nil
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		if riding then
			drawerOpen = false
			pushDrawerState()
			if driving then
				notch = 0
				reverser = 1
				emergencyRequested = false
				doorsRequested = true
			end
			camMode = if driving then "Cab" else "Chase"
			bindCabCamera()
		else
			notch = 0
			emergencyRequested = false
			holdPlus = false
			holdMinus = false
			restoreCamera()
		end
		refreshTrainHud()
	end
	player:GetAttributeChangedSignal("RidingTrainId"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("DrivingTrain"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("IsTrainDriver"):Connect(refreshVisibility)
	player.CharacterAdded:Connect(function()
		if player:GetAttribute("RidingTrainId") == nil then
			restoreCamera()
		end
	end)
	playerGui:GetAttributeChangedSignal("GameplayMode"):Connect(function()
		if playerGui:GetAttribute("GameplayMode") ~= "Manager" and drawerOpen then
			drawerOpen = false
			pushDrawerState()
		end
	end)
	refreshVisibility()

	RunService:BindToRenderStep("TrainConsistMotion", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local lead = findActiveTrains()
		local route = if lead then lead:FindFirstChild("TrainRoute") else nil
		if not lead or not route or not route:IsA("StringValue") or route.Value == "" then
			routeSource = nil
			table.clear(doorParts)
			table.clear(wheelParts)
			visualRoute = nil
			visualLeadDist = nil
			return
		end
		if route ~= routeSource then
			visualRoute = RailGraphRules.buildPolyline(HttpService:JSONDecode(route.Value))
			routeSource = route
			table.clear(doorParts)
			table.clear(wheelParts)
			visualLeadDist = nil
		end
		local poly = visualRoute
		local folder = lead.Parent
		local dist = lead:GetAttribute("TrainLeadDist")
		local speed = lead:GetAttribute("TrainSpeed")
		local direction = lead:GetAttribute("TrainDirection")
		local stamp = lead:GetAttribute("TrainSnapshotTime")
		local count = lead:GetAttribute("ConsistSize")
		if not poly or not folder or not stamp or not dist or not speed or not direction or not count then
			return
		end
		local age = math.clamp(Workspace:GetServerTimeNow() - stamp, 0, 0.25)
		local target = dist + speed * direction * age
		local visual = if speed == 0
			then dist
			else RailSimulationRules.smoothVisualDistance(visualLeadDist or dist, target, speed, direction, dt)
		local distances = RailSimulationRules.consistCarDistances(visual, poly.length, count)
		visualLeadDist = distances[1]
		local poses: { CFrame } = {}
		local children = folder:GetChildren()
		local reduced = Theme.isReducedMotion()
		local spinAngle = if reduced then 0 else RailSimulationRules.wheelSpinAngle(visual)
		local rawDoorProg = lead:GetAttribute("TrainDoorProgress")
		local doorProg = if reduced
			then (if lead:GetAttribute("TrainDoorsOpen") == true then 1 else 0)
			elseif typeof(rawDoorProg) == "number" then rawDoorProg
			else (if lead:GetAttribute("TrainDoorsOpen") == true then 1 else 0)
		local side = if lead:GetAttribute("TrainDoorSide") == "Left" then -1 else 1
		for _, car in children do
			local index = car:GetAttribute("ConsistIndex")
			if car:IsA("Model") and index and distances[index] and car.PrimaryPart then
				local half = if index == 1
					then RailSimulationRules.LEAD_HALF_WHEELBASE
					else RailSimulationRules.TRAILER_HALF_WHEELBASE
				local pose = RailPose.carCFrame(poly, distances[index], half)
				poses[index] = pose
				local isRev = car:GetAttribute("ReverseOriented") == true
				if isRev then
					pose *= CFrame.Angles(0, math.pi, 0)
				end
				car:PivotTo(pose * CFrame.new(0, car:GetAttribute("PrimaryOffsetY") or 0, 0))
				if not doorParts[car] or not wheelParts[car] then
					local panels = {}
					local wheels = {}
					for _, desc in car:GetDescendants() do
						if desc:IsA("BasePart") then
							if desc:GetAttribute("DoorSide") then
								table.insert(panels, desc)
							elseif desc.Name == "Wheelset" then
								table.insert(wheels, desc)
							end
						end
					end
					doorParts[car] = panels
					wheelParts[car] = wheels
				end
				local targetSide = if isRev then -side else side
				for _, panel in doorParts[car] do
					local dSide = panel:GetAttribute("DoorSide")
					local x, y, z =
						panel:GetAttribute("BaseX"), panel:GetAttribute("BaseY"), panel:GetAttribute("BaseZ")
					if
						typeof(dSide) == "number"
						and typeof(x) == "number"
						and typeof(y) == "number"
						and typeof(z) == "number"
					then
						local openAmt = if dSide == targetSide then doorProg else 0
						local slideAttr = panel:GetAttribute("SlideDelta")
						local zSlide = if typeof(slideAttr) == "number"
							then openAmt * slideAttr
							else math.sign(z) * openAmt * 3.4
						panel.CFrame = pose * CFrame.new(x - dSide * openAmt * 0.14, y, z + zSlide)
					end
				end
				if not reduced then
					for _, wheel in wheelParts[car] do
						local by = wheel:GetAttribute("BaseY")
						local bz = wheel:GetAttribute("BaseZ")
						if typeof(by) == "number" and typeof(bz) == "number" then
							wheel.CFrame = pose * CFrame.new(0, by, bz) * CFrame.Angles(spinAngle, 0, 0)
						end
					end
				end
			end
		end
		for _, gangway in children do
			local index = gangway:GetAttribute("GangwayIndex")
			if gangway:IsA("BasePart") and index and poses[index] and poses[index + 1] then
				local front, back = poses[index].Position, poses[index + 1].Position
				if (front - back).Magnitude > 0.1 then
					local offGw = gangway:GetAttribute("GangwayOffsetY")
					local gwY = if typeof(offGw) == "number" then offGw else 0
					gangway.CFrame = CFrame.lookAt((front + back) * 0.5, front) * CFrame.new(0, gwY, 0)
				end
			end
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		if driving then
			local focused = UserInputService:GetFocusedTextBox() ~= nil
			local upDown = not focused
				and (UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up))
			local downDown = not focused
				and (UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down))
			if holdPlus or holdMinus or upDown or downDown then
				holdAccum += dt
				if holdAccum >= 0.2 then
					holdAccum = 0
					if holdMinus then
						stepNotch(-1, false)
					elseif holdPlus then
						stepNotch(1, false)
					elseif downDown then
						stepNotch(-1, true)
					elseif upDown then
						stepNotch(1, true)
					end
				end
			else
				holdAccum = 0
			end
			if not focused and UserInputService:IsKeyDown(Enum.KeyCode.Space) then
				notch = RailDriverRules.MIN_NOTCH
				emergencyRequested = true
			end
		end

		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0

		refreshTrainHud()
		if not driving then
			return
		end

		local throttle, brake = RailDriverRules.notchToControls(notch)
		seq += 1
		local horn = hornQueued
		hornQueued = false
		remotes.TrainControl:FireServer(
			seq,
			throttle,
			brake,
			doorsRequested,
			lightsOn,
			horn,
			reverser,
			emergencyRequested
		)
	end)
end

return TrainHudController
