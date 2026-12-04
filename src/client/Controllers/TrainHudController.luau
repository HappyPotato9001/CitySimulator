--!strict
--[[
	Orchestrates RailHud (Driver Cab HUD, Citizen Boarding Prompt, Passenger HUD,
	Track Placement Helper Strip, and Rail Lines & Spawn Drawer) plus Cab POV camera
	and Master Controller notch inputs. Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local PlacementController = require(script.Parent.PlacementController)
local Notify = require(script.Parent.Parent.UI.Notify)
local RailHud = require(script.Parent.Parent.UI.RailHud)

local TrainHudController = {}

local player = Players.LocalPlayer
local seq = 0
local notch = 0 -- -4 (EB) .. 0 (N) .. +4 (P4)
local doorsRequested = true
local lightsOn = true
local holdThrottle = false
local holdBrake = false
local holdAccum = 0
local hornQueued = false
local camMode: "Cab" | "Chase" = "Cab"
local camBound = false
local boardingBusy = false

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

local function findActiveTrains(): (Model?, Model?)
	local city = Workspace:FindFirstChild("City")
	local rail = if city then city:FindFirstChild("Rail") else nil
	local trainsFolder = if rail then rail:FindFirstChild("Trains") else nil
	if not trainsFolder then
		return nil, nil
	end
	local lead = trainsFolder:FindFirstChild("RailPowerCar")
	local coach = trainsFolder:FindFirstChild("RailTrailerCar")
	return if lead and lead:IsA("Model") then lead else nil, if coach and coach:IsA("Model") then coach else nil
end

local function restoreCamera()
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
	local dir = if lead then (lead:GetAttribute("TrainDirection") :: number?) or 1 else 1
	local doorsOpen = if lead then lead:GetAttribute("TrainDoorsOpen") == true else doorsRequested
	local hasDriver = if lead then lead:GetAttribute("TrainHasDriver") == true else false
	local trainName = if lead and typeof(lead:GetAttribute("TrainName")) == "string"
		then lead:GetAttribute("TrainName") :: string
		else "Express Shuttle"
	local nextStation = if lead and typeof(lead:GetAttribute("TrainNextStation")) == "string"
		then lead:GetAttribute("TrainNextStation") :: string
		else "Terminus"
	local nextDistance = if lead then (lead:GetAttribute("TrainNextDistance") :: number?) or 0 else 0
	local atBerth = if lead then lead:GetAttribute("TrainAtBerth") == true else false
	local signalAspect = if lead and typeof(lead:GetAttribute("TrainSignal")) == "string"
		then lead:GetAttribute("TrainSignal") :: string
		else "CLEAR"

	if riding and driving then
		local _, _, notchLabel = RailDriverRules.notchToControls(notch)
		hudHandle.updateDriver({
			visible = true,
			kmh = RailDriverRules.speedToKmh(spd),
			limitKmh = RailDriverRules.speedToKmh(spdLim),
			speedRatio = math.clamp(spd / math.max(1, spdLim), 0, 1),
			notchLabel = notchLabel,
			reverserLabel = if dir >= 0 then "FWD" else "REV",
			signalAspect = signalAspect,
			nextStation = nextStation,
			nextDistance = nextDistance,
			atBerth = atBerth,
			doorsOpen = doorsOpen,
			lightsOn = lightsOn,
			camMode = camMode,
		})
		hudHandle.updatePassenger({
			visible = false,
			trainName = trainName,
			nextStation = nextStation,
			doorsOpen = doorsOpen,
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
			reverserLabel = "FWD",
			signalAspect = "CLEAR",
			nextStation = nextStation,
			nextDistance = 0,
			atBerth = false,
			doorsOpen = doorsOpen,
			lightsOn = lightsOn,
			camMode = camMode,
		})
		hudHandle.updatePassenger({
			visible = true,
			trainName = trainName,
			nextStation = nextStation,
			doorsOpen = doorsOpen,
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
		reverserLabel = "FWD",
		signalAspect = "CLEAR",
		nextStation = "",
		nextDistance = 0,
		atBerth = false,
		doorsOpen = doorsOpen,
		lightsOn = lightsOn,
		camMode = camMode,
	})
	hudHandle.updatePassenger({
		visible = false,
		trainName = trainName,
		nextStation = "",
		doorsOpen = doorsOpen,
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

	local function stepNotch(delta: number)
		notch = math.clamp(notch + delta, RailDriverRules.MIN_NOTCH, RailDriverRules.MAX_NOTCH)
		refreshTrainHud()
	end

	local function toggleDoors()
		doorsRequested = not doorsRequested
		if doorsRequested then
			notch = 0
		end
		refreshTrainHud()
	end

	local function toggleLights()
		lightsOn = not lightsOn
		refreshTrainHud()
	end

	local function toggleView()
		camMode = if camMode == "Cab" then "Chase" else "Cab"
		refreshTrainHud()
	end

	local function exitTrain()
		holdThrottle = false
		holdBrake = false
		notch = 0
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
			stepNotch(1)
		end,
		onThrottleHoldStart = function()
			holdThrottle = true
			holdAccum = 0
		end,
		onThrottleHoldEnd = function()
			holdThrottle = false
		end,
		onBrakeStep = function()
			stepNotch(-1)
		end,
		onBrakeHoldStart = function()
			holdBrake = true
			holdAccum = 0
		end,
		onBrakeHoldEnd = function()
			holdBrake = false
		end,
		onEmergencyStop = function()
			notch = RailDriverRules.MIN_NOTCH
			refreshTrainHud()
		end,
		onToggleDoors = toggleDoors,
		onHorn = function()
			hornQueued = true
		end,
		onToggleLights = toggleLights,
		onToggleView = toggleView,
		onExitTrain = exitTrain,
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
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.PlaceRail:InvokeServer("SpawnTrain", 0, 0, 0, "Auto", 0)
				end)
				local msg = (ok and typeof(res) == "table" and res.message) or "Could not spawn train"
				local succeeded = ok and typeof(res) == "table" and res.ok == true
				cachedOverview.message = msg
				cachedOverview.isError = not succeeded
				Notify.push(msg, if succeeded then "success" else "warning")
				TrainHudController.refreshRailOverview()
			end)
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
			if input.KeyCode == Enum.KeyCode.W then
				holdAccum = 0
				stepNotch(1)
			elseif input.KeyCode == Enum.KeyCode.S then
				holdAccum = 0
				stepNotch(-1)
			elseif input.KeyCode == Enum.KeyCode.Space then
				notch = RailDriverRules.MIN_NOTCH
				refreshTrainHud()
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
			local lead = findActiveTrains()
			local cam = Workspace.CurrentCamera
			if not lead or not lead.PrimaryPart or not cam then
				restoreCamera()
				return
			end
			local leadCf = lead.PrimaryPart.CFrame
			local dir = (lead:GetAttribute("TrainDirection") :: number?) or 1
			local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
			cam.CameraType = Enum.CameraType.Scriptable
			if camMode == "Cab" and driving then
				setCharacterHidden(true)
				local eye = (leadCf * CFrame.new(0, 1.35, -9.0 * dir)).Position
				local look = (leadCf * CFrame.new(0, 0.85, -36 * dir)).Position
				cam.CFrame = CFrame.lookAt(eye, look)
			else
				setCharacterHidden(false)
				local camPos = (leadCf * CFrame.new(0, 14, 34 * dir)).Position
				cam.CFrame = CFrame.lookAt(camPos, leadCf.Position + Vector3.new(0, 3, 0))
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
				doorsRequested = true
			end
			camMode = if driving then "Cab" else "Chase"
			bindCabCamera()
		else
			notch = 0
			holdThrottle = false
			holdBrake = false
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

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		if driving then
			local focused = UserInputService:GetFocusedTextBox() ~= nil
			local wDown = not focused and UserInputService:IsKeyDown(Enum.KeyCode.W)
			local sDown = not focused and UserInputService:IsKeyDown(Enum.KeyCode.S)
			if holdThrottle or wDown or holdBrake or sDown then
				holdAccum += dt
				if holdAccum >= 0.22 then
					holdAccum = 0
					if holdBrake or sDown then
						stepNotch(-1)
					elseif holdThrottle or wDown then
						stepNotch(1)
					end
				end
			else
				holdAccum = 0
			end
			if not focused and UserInputService:IsKeyDown(Enum.KeyCode.Space) then
				notch = RailDriverRules.MIN_NOTCH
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
		remotes.TrainControl:FireServer(seq, throttle, brake, doorsRequested, lightsOn, horn)
	end)
end

return TrainHudController
