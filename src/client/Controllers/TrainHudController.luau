--!strict
--[[
	Orchestrates RailHud (Driver Cab HUD, Citizen Boarding Prompt, Passenger HUD,
	Track Placement Helper Strip, Rail Lines Drawer), Master Controller notch inputs,
	and 3-mode Cab POV (Cab with mullions/dashboard/rain wiper, Chase, Window).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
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
local notch = 0 -- -4 (EB) .. 0 (N) .. +4 (P4)
local reverser = 1 -- 1 (FWD) | 0 (N) | -1 (REV)
local emergencyRequested = false
local doorsRequested = true
local lightsOn = true
local holdThrottle = false
local holdBrake = false
local holdAccum = 0
local hornQueued = false
local camMode: "Cab" | "Chase" | "Window" = "Cab"
local camBound = false
local boardingBusy = false

local cabOverlayModel: Model? = nil
local cabMullionLeft: BasePart? = nil
local cabMullionRight: BasePart? = nil
local cabHeader: BasePart? = nil
local cabDash: BasePart? = nil
local cabWiper: BasePart? = nil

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
	cabMullionLeft = nil
	cabMullionRight = nil
	cabHeader = nil
	cabDash = nil
	cabWiper = nil
end

local function ensureCabOverlay(cam: Camera)
	if cabOverlayModel and cabOverlayModel.Parent == cam then
		return
	end
	destroyCabOverlay()
	local model = Instance.new("Model")
	model.Name = "TrainCabOverlay"

	local function makeFramePart(name: string, size: Vector3, color: Color3): BasePart
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Parent = model
		return p
	end

	cabMullionLeft = makeFramePart("LeftMullion", Vector3.new(0.14, 1.85, 0.14), Theme.Colors.bg)
	cabMullionRight = makeFramePart("RightMullion", Vector3.new(0.14, 1.85, 0.14), Theme.Colors.bg)
	cabHeader = makeFramePart("TopHeader", Vector3.new(2.9, 0.24, 0.16), Theme.Colors.bgElevated)
	cabDash = makeFramePart("DashConsole", Vector3.new(2.8, 0.36, 0.54), Theme.Colors.bg)
	cabWiper = makeFramePart("WiperArm", Vector3.new(0.04, 0.92, 0.04), Theme.Colors.strokeStrong)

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

local function updateCabOverlay(cam: Camera)
	ensureCabOverlay(cam)
	local baseCf = cam.CFrame
	if cabMullionLeft then
		cabMullionLeft.CFrame = baseCf * CFrame.new(-1.34, 0, -1.7) * CFrame.Angles(0, 0, math.rad(-4))
	end
	if cabMullionRight then
		cabMullionRight.CFrame = baseCf * CFrame.new(1.34, 0, -1.7) * CFrame.Angles(0, 0, math.rad(4))
	end
	if cabHeader then
		cabHeader.CFrame = baseCf * CFrame.new(0, 0.88, -1.7)
	end
	if cabDash then
		cabDash.CFrame = baseCf * CFrame.new(0, -0.78, -1.55) * CFrame.Angles(math.rad(-14), 0, 0)
	end
	if cabWiper then
		local wiperAngle = if isRainyWeather() and not Theme.isReducedMotion()
			then math.sin(os.clock() * 3.8) * math.rad(38)
			else math.rad(82)
		local pivot = baseCf * CFrame.new(0.15, -0.58, -1.72)
		cabWiper.CFrame = pivot * CFrame.Angles(0, 0, wiperAngle) * CFrame.new(0, 0.46, 0)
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
	destroyCabOverlay()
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
	local nextDistance = if lead then (lead:GetAttribute("TrainNextDistance") :: number?) or 0 else 0
	local atBerth = if lead then lead:GetAttribute("TrainAtBerth") == true else false
	local stopStatus = if lead and typeof(lead:GetAttribute("TrainStopStatus")) == "string"
		then lead:GetAttribute("TrainStopStatus") :: string
		else ""
	local signalAspect = if lead and typeof(lead:GetAttribute("TrainSignal")) == "string"
		then lead:GetAttribute("TrainSignal") :: string
		else "GREEN"
	local atpActive = if lead then lead:GetAttribute("TrainAtpActive") == true else false
	local deadmanWarn = if lead then lead:GetAttribute("TrainDeadmanWarn") == true else false
	local ebLatched = if lead then lead:GetAttribute("TrainEmergencyLatched") == true else emergencyRequested

	if riding and driving then
		local _, _, notchLabel = RailDriverRules.notchToControls(notch)
		local revLabel = if srvReverser == 1 then "FWD" elseif srvReverser == -1 then "REV" else "N"
		hudHandle.updateDriver({
			visible = true,
			kmh = RailDriverRules.speedToKmh(spd),
			limitKmh = RailDriverRules.speedToKmh(spdLim),
			speedRatio = math.clamp(spd / math.max(1, spdLim), 0, 1),
			notchLabel = notchLabel,
			reverserLabel = revLabel,
			signalAspect = signalAspect,
			nextStation = nextStation,
			nextDistance = nextDistance,
			atBerth = atBerth,
			stopStatus = stopStatus,
			doorsOpen = doorsOpen,
			doorProgress = doorProgress,
			lightsOn = lightsOn,
			atpActive = atpActive,
			deadmanWarn = deadmanWarn,
			emergencyLatched = ebLatched,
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
			signalAspect = "GREEN",
			nextStation = nextStation,
			nextDistance = 0,
			atBerth = false,
			stopStatus = "",
			doorsOpen = doorsOpen,
			doorProgress = doorProgress,
			lightsOn = lightsOn,
			atpActive = false,
			deadmanWarn = false,
			emergencyLatched = false,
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
		signalAspect = "GREEN",
		nextStation = "",
		nextDistance = 0,
		atBerth = false,
		stopStatus = "",
		doorsOpen = doorsOpen,
		doorProgress = doorProgress,
		lightsOn = lightsOn,
		atpActive = false,
		deadmanWarn = false,
		emergencyLatched = false,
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
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		if notch > RailDriverRules.MIN_NOTCH and notch >= 0 and spd <= 0.05 then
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

	local function toggleView()
		camMode = if camMode == "Cab" then "Chase" elseif camMode == "Chase" then "Window" else "Cab"
		if camMode ~= "Cab" then
			destroyCabOverlay()
		end
		refreshTrainHud()
	end

	local function exitTrain()
		holdThrottle = false
		holdBrake = false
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
				emergencyRequested = true
				refreshTrainHud()
			elseif input.KeyCode == Enum.KeyCode.R then
				cycleReverser()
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
			local spd = (lead:GetAttribute("TrainSpeed") :: number?) or 0
			local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
			local cabFwd = if dir >= 0 then leadCf else leadCf * CFrame.Angles(0, math.pi, 0)
			cam.CameraType = Enum.CameraType.Scriptable

			if camMode == "Cab" and driving then
				setCharacterHidden(true)
				local swayX = 0
				local bounceY = 0
				local rollSway = 0
				if not Theme.isReducedMotion() and spd > 0.2 then
					local ratio = math.clamp(spd / RailDriverRules.CRUISE_SPEED, 0, 1)
					local t = os.clock()
					swayX = math.sin(t * 6.5) * 0.03 * ratio
					bounceY = math.sin(t * 13.0) * 0.018 * ratio
					rollSway = math.sin(t * 4.2) * math.rad(0.45) * ratio
				end
				cam.CFrame = cabFwd
					* CFrame.new(swayX, 1.35 + bounceY, -9.0)
					* CFrame.Angles(-math.rad(1.2), 0, rollSway)
				updateCabOverlay(cam)
			elseif camMode == "Window" then
				destroyCabOverlay()
				setCharacterHidden(true)
				cam.CFrame = cabFwd * CFrame.new(5.1, 1.35, -2.0) * CFrame.Angles(-math.rad(2), math.rad(-10), 0)
			else
				destroyCabOverlay()
				setCharacterHidden(false)
				local camPos = (cabFwd * CFrame.new(0, 14, 34)).Position
				local lookAt = (cabFwd * CFrame.new(0, 3, -6)).Position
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
