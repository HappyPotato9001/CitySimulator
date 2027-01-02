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
local Feedback = require(script.Parent.Parent.UI.Feedback)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailPose = require(ReplicatedStorage.Shared.RailPose)
local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)

local Keybinds = require(script.Parent.Keybinds)
local CameraController = require(script.Parent.CameraController)
local PlacementController = require(script.Parent.PlacementController)
local okEnv, EnvironmentController = pcall(require, script.Parent.EnvironmentController)
local okGameplayMode, GameplayModeController = pcall(require, script.Parent.GameplayModeController)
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
local camMode: "Cab" | "Orbit" | "Chase" | "Window" | "Flyby" = "Cab"
local flybyAnchor: Vector3? = nil
local atoEnabled = false
local camBound = false
local BASE_FOV = 70
local currentFov = BASE_FOV
local prevCabSpeed = 0
local smoothCabAccel = 0
local smoothCabPitch = 0
local cabTravelDist = 0
local orbitYaw = math.rad(35)
local orbitPitch = math.rad(16)
local orbitDist = 36
local orbitDragging = false
local orbitTouchInput: InputObject? = nil
local boardingBusy = false
local exitingTrain = false
local lastDwellStatus = ""
local selectedTrainType: RailSimulationRules.TrainType = "Commuter"
local selectedModelId: string? = RailModelRules.DEFAULT_MODEL_ID
local selectedCarCount = 2
type ConsistVisualState = {
	visualLeadDist: number?,
	visualRoute: RailGraphRules.Polyline?,
	routeSource: StringValue?,
	routeValue: string?,
	doorParts: { [Model]: { BasePart } },
	wheelParts: { [Model]: { BasePart } },
}

type ActiveConsistRef = {
	id: string,
	folder: Instance,
	lead: Model,
	rear: Model?,
	cars: { Model },
}

local consistVisuals: { [Model]: ConsistVisualState } = {}

local cabOverlayModel: Model? = nil
local cabPillarLeft: BasePart? = nil
local cabPillarRight: BasePart? = nil
local cabHeader: BasePart? = nil
local cabCeiling: BasePart? = nil
local cabSideWallLeft: BasePart? = nil
local cabSideWallRight: BasePart? = nil
local cabSunVisor: BasePart? = nil
local cabGlareShield: BasePart? = nil
local cabConsoleAccent: BasePart? = nil
local cabDesk: BasePart? = nil
local cabLowerPanel: BasePart? = nil
local cabMasconBase: BasePart? = nil
local cabMasconHandle: BasePart? = nil
local cabMasconGrip: BasePart? = nil
local cabPilotLamp: BasePart? = nil
local cabEbButton: BasePart? = nil
local cabSpeedScreen: BasePart? = nil
local cabSpeedLabel: TextLabel? = nil
local cabSpeedLimLabel: TextLabel? = nil
local cabSpeedStatusBar: TextLabel? = nil
local cabTimsScreen: BasePart? = nil
local cabTimsLabel: TextLabel? = nil
local cabTimsDoorBar: TextLabel? = nil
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
local drawerTab: "Spawn" | "Lines" = "Spawn"
local drawerLoading = false
local follow: {
	lineId: string,
	lead: Model,
	index: number,
	count: number,
	mode: string,
	pose: typeof(CameraController.getPose()),
	cameraType: Enum.CameraType,
}?
local worldPickActive = false
local worldPickStops: { { x: number, z: number, pos: Vector3 } } = {}
local worldPickPreviewFolder: Folder? = nil
local lastObservedConsistCount = 0
local cachedOverview: {
	canManage: boolean,
	activeTrains: number,
	maxTrains: number,
	stations: { RailHud.StationSummary },
	lines: { RailHud.LineSummary },
	message: string?,
	isError: boolean?,
} =
	{
		canManage = false,
		activeTrains = 0,
		maxTrains = 0,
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
	cabCeiling = nil
	cabSideWallLeft = nil
	cabSideWallRight = nil
	cabSunVisor = nil
	cabGlareShield = nil
	cabConsoleAccent = nil
	cabDesk = nil
	cabLowerPanel = nil
	cabMasconBase = nil
	cabMasconHandle = nil
	cabMasconGrip = nil
	cabPilotLamp = nil
	cabEbButton = nil
	cabSpeedScreen = nil
	cabSpeedLabel = nil
	cabSpeedLimLabel = nil
	cabSpeedStatusBar = nil
	cabTimsScreen = nil
	cabTimsLabel = nil
	cabTimsDoorBar = nil
	cabMonitor = nil
	cabMonitorLabel = nil
	cabMonitorSignalBar = nil
	cabWiper = nil
end

local function createCabLcd(
	parent: BasePart,
	titleText: string,
	initialBody: string,
	initialBadge: string
): (TextLabel, TextLabel)
	local sg = Instance.new("SurfaceGui")
	sg.Name = "LcdGui"
	sg.Face = Enum.NormalId.Back
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 360
	sg.Parent = parent

	local screenFrame = Instance.new("Frame")
	screenFrame.Name = "Screen"
	screenFrame.Size = UDim2.fromScale(1, 1)
	screenFrame.BackgroundColor3 = Color3.fromRGB(10, 14, 22)
	screenFrame.BackgroundTransparency = 0.02
	screenFrame.BorderSizePixel = 0
	screenFrame.Parent = sg

	local hdr = Instance.new("TextLabel")
	hdr.Name = "Header"
	hdr.Size = UDim2.fromScale(1, 0.24)
	hdr.BackgroundColor3 = Color3.fromRGB(22, 28, 40)
	hdr.BorderSizePixel = 0
	hdr.Font = Theme.Font.mono
	hdr.TextScaled = true
	hdr.TextColor3 = Theme.Colors.textDim
	hdr.Text = titleText
	hdr.Parent = screenFrame

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Body"
	lbl.Position = UDim2.fromScale(0.04, 0.26)
	lbl.Size = UDim2.fromScale(0.92, 0.44)
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Font = Theme.Font.mono
	lbl.TextScaled = true
	lbl.TextColor3 = Theme.Colors.text
	lbl.Text = initialBody
	lbl.Parent = screenFrame

	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.Position = UDim2.fromScale(0.05, 0.72)
	badge.Size = UDim2.fromScale(0.90, 0.24)
	badge.BackgroundColor3 = Theme.Colors.overlayHigh
	badge.BorderSizePixel = 0
	badge.Font = Theme.Font.bold
	badge.TextScaled = true
	badge.TextColor3 = Theme.Colors.text
	badge.Text = initialBadge
	Theme.applyCorner(badge, Theme.Radius.sm)
	badge.Parent = screenFrame

	return lbl, badge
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

	local cabSlate = Color3.fromRGB(34, 38, 46)
	local cabDeskGrey = Color3.fromRGB(40, 45, 52)
	local cabWallGrey = Color3.fromRGB(196, 200, 206)
	cabPillarLeft = makeFramePart("LeftPillar", Vector3.new(0.11, 2.38, 0.12), cabSlate)
	cabPillarRight = makeFramePart("RightPillar", Vector3.new(0.11, 2.38, 0.12), cabSlate)
	cabHeader = makeFramePart("TopHeader", Vector3.new(4.5, 0.12, 0.14), cabSlate)
	cabCeiling = makeFramePart(
		"CabCeiling",
		Vector3.new(5.4, 0.08, 1.4),
		Color3.fromRGB(205, 210, 214),
		Enum.Material.SmoothPlastic
	)
	cabSideWallLeft = makeFramePart("SideWallL", Vector3.new(0.10, 2.5, 1.5), cabWallGrey, Enum.Material.SmoothPlastic)
	cabSideWallRight = makeFramePart("SideWallR", Vector3.new(0.10, 2.5, 1.5), cabWallGrey, Enum.Material.SmoothPlastic)
	cabSunVisor =
		makeFramePart("SunVisor", Vector3.new(4.0, 0.16, 0.03), Color3.fromRGB(16, 20, 28), Enum.Material.Glass)
	cabSunVisor.Transparency = 0.58

	cabGlareShield = makeFramePart("GlareShield", Vector3.new(5.2, 0.08, 0.36), Color3.fromRGB(28, 32, 38))
	cabConsoleAccent =
		makeFramePart("ConsoleAccent", Vector3.new(4.8, 0.012, 0.018), Theme.Colors.accent, Enum.Material.Neon)
	cabDesk = makeFramePart("DriverDesk", Vector3.new(5.4, 0.18, 0.72), cabDeskGrey, Enum.Material.SmoothPlastic)
	cabLowerPanel = makeFramePart("LowerPanel", Vector3.new(5.6, 0.48, 0.20), Color3.fromRGB(24, 28, 34))

	cabMasconBase = makeFramePart("MasconBase", Vector3.new(0.24, 0.08, 0.36), Color3.fromRGB(26, 30, 38))
	local mGui = Instance.new("SurfaceGui")
	mGui.Name = "MasconScale"
	mGui.Face = Enum.NormalId.Top
	mGui.CanvasSize = Vector2.new(64, 128)
	mGui.Parent = cabMasconBase
	local mLbl = Instance.new("TextLabel")
	mLbl.Size = UDim2.fromScale(1, 1)
	mLbl.BackgroundTransparency = 1
	mLbl.Font = Theme.Font.mono
	mLbl.TextScaled = true
	mLbl.TextColor3 = Theme.Colors.textDim
	mLbl.Text = "P4\nN\nB7\nEB"
	mLbl.Parent = mGui

	cabMasconHandle = makeFramePart("MasconHandle", Vector3.new(0.055, 0.22, 0.055), Color3.fromRGB(58, 64, 74))
	cabMasconGrip = makeFramePart("MasconGrip", Vector3.new(0.24, 0.045, 0.055), Color3.fromRGB(190, 198, 208))
	cabPilotLamp =
		makeFramePart("PilotLamp", Vector3.new(0.08, 0.045, 0.04), Color3.fromRGB(48, 224, 118), Enum.Material.Neon)
	cabEbButton = makeFramePart(
		"EbButton",
		Vector3.new(0.085, 0.045, 0.085),
		Color3.fromRGB(215, 42, 42),
		Enum.Material.SmoothPlastic
	)

	cabSpeedScreen = makeFramePart("SpeedScreen", Vector3.new(0.62, 0.34, 0.05), Color3.fromRGB(22, 26, 34))
	local sBody, sBar = createCabLcd(cabSpeedScreen, "D-ATC SPEED", "000 km/h", "CLEAR")
	cabSpeedLabel = sBody
	cabSpeedStatusBar = sBar
	local limTag = Instance.new("TextLabel")
	limTag.Name = "LimitTag"
	limTag.Position = UDim2.fromScale(0.05, 0.56)
	limTag.Size = UDim2.fromScale(0.90, 0.14)
	limTag.BackgroundTransparency = 1
	limTag.Font = Theme.Font.mono
	limTag.TextScaled = true
	limTag.TextColor3 = Theme.Colors.textMuted
	limTag.Text = "ATC LIM --"
	limTag.Parent = cabSpeedScreen.LcdGui.Screen
	cabSpeedLimLabel = limTag

	cabTimsScreen = makeFramePart("TimsScreen", Vector3.new(0.62, 0.34, 0.05), Color3.fromRGB(22, 26, 34))
	local tBody, tBar = createCabLcd(cabTimsScreen, "TCMS", "N · FWD", "DOORS OPEN")
	cabTimsLabel = tBody
	cabTimsDoorBar = tBar

	cabMonitor = makeFramePart("CabMonitor", Vector3.new(0.62, 0.34, 0.05), Color3.fromRGB(22, 26, 34))
	local rBody, rBar = createCabLcd(cabMonitor, "ROUTE MONITOR", "NEXT: TERMINUS", "CLEAR")
	cabMonitorLabel = rBody
	cabMonitorSignalBar = rBar

	cabWiper = makeFramePart("WiperArm", Vector3.new(0.03, 0.72, 0.03), Theme.Colors.strokeStrong)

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

local function updateCabOverlay(
	cam: Camera,
	spd: number,
	spdLim: number,
	signalAspect: string,
	atpActive: boolean,
	doorsOpen: boolean,
	revText: string,
	nextStation: string,
	modelShort: string,
	accentCol: Color3?,
	approachLabel: string?
)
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
	if cabCeiling then
		cabCeiling.CFrame = baseCf * CFrame.new(0, 1.30, -1.10) * CFrame.Angles(math.rad(-8), 0, 0)
	end
	if cabSideWallLeft then
		cabSideWallLeft.CFrame = baseCf * CFrame.new(-2.45, 0.0, -1.15) * CFrame.Angles(0, math.rad(-14), 0)
	end
	if cabSideWallRight then
		cabSideWallRight.CFrame = baseCf * CFrame.new(2.45, 0.0, -1.15) * CFrame.Angles(0, math.rad(14), 0)
	end
	if cabSunVisor then
		cabSunVisor.CFrame = baseCf * CFrame.new(0, 1.06, -1.70)
	end
	if cabGlareShield then
		cabGlareShield.CFrame = baseCf * CFrame.new(0, -0.78, -1.70) * CFrame.Angles(math.rad(-6), 0, 0)
	end
	if cabConsoleAccent then
		cabConsoleAccent.Color = accentCol or Theme.Colors.accent
		cabConsoleAccent.CFrame = baseCf * CFrame.new(0, -0.77, -1.52)
	end
	if cabDesk then
		cabDesk.CFrame = baseCf * CFrame.new(0, -0.96, -1.48) * CFrame.Angles(math.rad(-16), 0, 0)
	end
	if cabLowerPanel then
		cabLowerPanel.CFrame = baseCf * CFrame.new(0, -1.24, -1.30)
	end
	if cabMasconBase then
		cabMasconBase.CFrame = baseCf * CFrame.new(-1.35, -0.85, -1.42) * CFrame.Angles(math.rad(-16), 0, 0)
	end
	if cabMasconHandle or cabMasconGrip then
		local handlePitch = math.rad(-notch * 4.5)
		local handlePivot = baseCf * CFrame.new(-1.35, -0.81, -1.42) * CFrame.Angles(handlePitch, 0, 0)
		if cabMasconHandle then
			cabMasconHandle.CFrame = handlePivot * CFrame.new(0, 0.11, 0)
		end
		if cabMasconGrip then
			cabMasconGrip.CFrame = handlePivot * CFrame.new(0, 0.22, 0)
		end
	end
	if cabPilotLamp then
		cabPilotLamp.Color = if doorsOpen then Color3.fromRGB(24, 62, 36) else Color3.fromRGB(48, 232, 118)
		cabPilotLamp.CFrame = baseCf * CFrame.new(-0.08, -0.74, -1.53)
	end
	if cabEbButton then
		cabEbButton.CFrame = baseCf * CFrame.new(1.42, -0.85, -1.36) * CFrame.Angles(math.rad(-16), 0, 0)
	end
	if cabSpeedScreen then
		cabSpeedScreen.CFrame = baseCf * CFrame.new(-0.74, -0.82, -1.50) * CFrame.Angles(math.rad(-14), math.rad(6), 0)
	end
	if cabTimsScreen then
		cabTimsScreen.CFrame = baseCf * CFrame.new(0.0, -0.82, -1.52) * CFrame.Angles(math.rad(-14), 0, 0)
	end
	if cabMonitor then
		cabMonitor.CFrame = baseCf * CFrame.new(0.76, -0.82, -1.50) * CFrame.Angles(math.rad(-14), math.rad(-8), 0)
	end
	local _, _, nLabel = RailDriverRules.notchToControls(notch)
	local kmh = RailDriverRules.speedToKmh(spd)
	local limKmh = RailDriverRules.speedToKmh(spdLim)
	if cabSpeedLabel then
		cabSpeedLabel.Text = string.format("%03d km/h", kmh)
	end
	if cabSpeedLimLabel then
		cabSpeedLimLabel.Text = string.format("ATC LIM %d", limKmh)
	end
	local isStop = signalAspect == "STOP" or signalAspect == "RED"
	local isCaution = signalAspect == "CAUTION" or signalAspect == "YELLOW"
	local isReduced = signalAspect == "REDUCED"
	local aspectCol = if isStop
		then Theme.Colors.overlayAlert
		elseif isCaution then Theme.Colors.overlayMid
		elseif isReduced then Theme.Colors.accent
		else Theme.Colors.overlayHigh
	local aspectTxtCol = if isCaution then Theme.Colors.bg else Theme.Colors.text
	local atpTxt = if atpActive then " [ATS]" else ""
	if cabSpeedStatusBar then
		cabSpeedStatusBar.Text = signalAspect .. atpTxt
		cabSpeedStatusBar.BackgroundColor3 = aspectCol
		cabSpeedStatusBar.TextColor3 = aspectTxtCol
	end
	if cabTimsLabel then
		cabTimsLabel.Text = string.format("%s · %s/%s", modelShort, nLabel, revText)
	end
	if cabTimsDoorBar then
		cabTimsDoorBar.Text = if doorsOpen then "DOORS: OPEN" else "PILOT: LOCKED"
		cabTimsDoorBar.BackgroundColor3 = if doorsOpen then Theme.Colors.overlayMid else Theme.Colors.overlayHigh
		cabTimsDoorBar.TextColor3 = if doorsOpen then Theme.Colors.bg else Theme.Colors.text
	end
	if cabMonitorLabel then
		cabMonitorLabel.Text = if approachLabel and approachLabel ~= ""
			then string.format("NEXT: %s (%s)", string.upper(nextStation), approachLabel)
			else "NEXT: " .. string.upper(nextStation)
	end
	if cabMonitorSignalBar then
		cabMonitorSignalBar.Text = signalAspect .. atpTxt
		cabMonitorSignalBar.BackgroundColor3 = aspectCol
		cabMonitorSignalBar.TextColor3 = aspectTxtCol
	end
	if cabWiper then
		local wiperAngle = if isRainyWeather() and not Theme.isReducedMotion()
			then math.sin(os.clock() * 3.8) * math.rad(38)
			else math.rad(82)
		local pivot = baseCf * CFrame.new(-0.20, -0.76, -1.76)
		cabWiper.CFrame = pivot * CFrame.Angles(0, 0, wiperAngle) * CFrame.new(0, 0.36, 0)
	end
end

local function extractConsistFromContainer(container: Instance, fallbackId: string): ActiveConsistRef?
	local lead: Model? = nil
	local rear: Model? = nil
	local lastIndex = 1
	local cars: { Model } = {}
	for _, child in container:GetChildren() do
		local index = child:GetAttribute("ConsistIndex")
		if child:IsA("Model") and typeof(index) == "number" then
			table.insert(cars, child)
			if index == 1 then
				lead = child
			elseif index > lastIndex then
				rear = child
				lastIndex = index
			end
		end
	end
	if not lead then
		return nil
	end
	local attrId = lead:GetAttribute("TrainId") or container:GetAttribute("TrainId")
	local id = if typeof(attrId) == "string" then attrId else fallbackId
	return {
		id = id,
		folder = container,
		lead = lead,
		rear = rear,
		cars = cars,
	}
end

local function collectActiveConsists(): { ActiveConsistRef }
	local out: { ActiveConsistRef } = {}
	local city = Workspace:FindFirstChild("City")
	local rail = if city then city:FindFirstChild("Rail") else nil
	local trainsFolder = if rail then rail:FindFirstChild("Trains") else nil
	if not trainsFolder then
		return out
	end
	for _, child in trainsFolder:GetChildren() do
		if child:IsA("Folder") then
			local ref = extractConsistFromContainer(child, child.Name)
			if ref then
				table.insert(out, ref)
			end
		end
	end
	if #out == 0 then
		local flat = extractConsistFromContainer(trainsFolder, trainsFolder.Name)
		if flat then
			table.insert(out, flat)
		end
	end
	return out
end

local function findActiveTrains(): (Model?, Model?, { Model }?)
	local list = collectActiveConsists()
	if #list == 0 then
		return nil, nil, nil
	end
	local ridingId = player:GetAttribute("RidingTrainId")
	if typeof(ridingId) == "string" then
		for _, item in list do
			if item.id == ridingId then
				return item.lead, item.rear, item.cars
			end
		end
	end
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		local bestItem: ActiveConsistRef? = nil
		local bestDist = math.huge
		for _, item in list do
			for _, car in item.cars do
				if car.PrimaryPart then
					local d = (hrp.Position - car.PrimaryPart.Position).Magnitude
					if d < bestDist then
						bestDist = d
						bestItem = item
					end
				end
			end
		end
		if bestItem then
			return bestItem.lead, bestItem.rear, bestItem.cars
		end
	end
	return list[1].lead, list[1].rear, list[1].cars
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

local function releaseOrbitDrag()
	orbitDragging = false
	orbitTouchInput = nil
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCurrentPosition then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

local function restoreCamera()
	releaseOrbitDrag()
	destroyCabOverlay()
	restoreHiddenCabModels()
	if camBound then
		camBound = false
		pcall(function()
			RunService:UnbindFromRenderStep("TrainCabCamera")
		end)
	end
	setCharacterHidden(false)
	currentFov = BASE_FOV
	prevCabSpeed = 0
	smoothCabAccel = 0
	smoothCabPitch = 0
	cabTravelDist = 0
	local cam = Workspace.CurrentCamera
	if cam then
		cam.FieldOfView = BASE_FOV
		if cam.CameraType == Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Custom
		end
	end
end

local function pushDrawerState()
	if not hudHandle then
		return
	end
	local target = follow
	hudHandle.updateDrawer({
		open = drawerOpen,
		canManage = cachedOverview.canManage and (not okGameplayMode or GameplayModeController.getMode() == "Manager"),
		loading = drawerLoading,
		activeTab = drawerTab,
		activeTrains = cachedOverview.activeTrains,
		maxTrains = cachedOverview.maxTrains,
		selectedTrainType = selectedTrainType,
		selectedModelId = selectedModelId,
		selectedCarCount = selectedCarCount,
		stations = cachedOverview.stations,
		lines = cachedOverview.lines,
		worldPickActive = worldPickActive,
		worldPickCount = #worldPickStops,
		followTitle = if target
			then string.format("%s · Train %d/%d", target.lineId, target.index, target.count)
			else nil,
		followCount = if target then target.count else 0,
		message = cachedOverview.message,
		isError = cachedOverview.isError,
	})
end

local function clearWorldPickPreview()
	if worldPickPreviewFolder then
		worldPickPreviewFolder:Destroy()
		worldPickPreviewFolder = nil
	end
end

local function rebuildWorldPickPreview()
	clearWorldPickPreview()
	if not worldPickActive or #worldPickStops == 0 then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "RailLinePickPreview"
	folder.Parent = Workspace
	worldPickPreviewFolder = folder

	local choice = RailModelRules.getFleetChoice(selectedModelId, selectedTrainType)
	local col = Color3.fromRGB(choice.stripePrimary[1], choice.stripePrimary[2], choice.stripePrimary[3])

	for idx, stop in worldPickStops do
		local pPos = stop.pos + Vector3.new(0, 14, 0)
		local marker = Instance.new("Part")
		marker.Name = "StopPin_" .. tostring(idx)
		marker.Size = Vector3.new(4, 1.2, 4)
		marker.CFrame = CFrame.new(pPos)
		marker.Color = col
		marker.Material = Enum.Material.Neon
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanTouch = false
		marker.CanQuery = false
		marker.CastShadow = false
		marker.Parent = folder

		if idx >= 2 then
			local prevPos = worldPickStops[idx - 1].pos + Vector3.new(0, 14, 0)
			local delta = pPos - prevPos
			local dist = delta.Magnitude
			if dist > 0.5 then
				local beam = Instance.new("Part")
				beam.Name = "RouteBeam_" .. tostring(idx - 1)
				beam.Size = Vector3.new(1.2, 0.7, dist)
				beam.CFrame = CFrame.lookAt((prevPos + pPos) * 0.5, pPos)
				beam.Color = col
				beam.Material = Enum.Material.Neon
				beam.Anchored = true
				beam.CanCollide = false
				beam.CanTouch = false
				beam.CanQuery = false
				beam.CastShadow = false
				beam.Parent = folder
			end
		end
	end
end

local function cancelWorldPick()
	if not worldPickActive and #worldPickStops == 0 and worldPickPreviewFolder == nil then
		return
	end
	worldPickActive = false
	table.clear(worldPickStops)
	clearWorldPickPreview()
	pushDrawerState()
end

local function resolveClickedStationStop(inst: Instance?): { x: number, z: number, pos: Vector3 }?
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		if cur:IsA("Model") and string.sub(cur.Name, 1, 4) == "stn:" then
			local ax = cur:GetAttribute("StationAnchorX")
			local az = cur:GetAttribute("StationAnchorZ")
			if typeof(ax) == "number" and typeof(az) == "number" then
				return { x = ax, z = az, pos = cur:GetPivot().Position }
			end
		end
		cur = cur.Parent
	end
	return nil
end

local function encodeStops(stops: { { x: number, z: number } }): string
	local encoded = {}
	for _, stop in stops do
		table.insert(encoded, string.format("%d,%d", stop.x, stop.z))
	end
	return table.concat(encoded, ";")
end

local function submitCreateLineStops(stops: { { x: number, z: number } })
	if not remotesRef then
		return
	end
	if #stops < 2 or #stops > 16 then
		cachedOverview.message = "Select 2 to 16 stations to create a rail line."
		cachedOverview.isError = true
		pushDrawerState()
		return
	end
	local encoded = encodeStops(stops)
	local chosenModel = selectedModelId or selectedTrainType
	local r = remotesRef :: Remotes.RemoteMap
	task.spawn(function()
		local ok, res = pcall(function()
			return r.PlaceRail:InvokeServer(
				"CreateLine",
				0,
				0,
				1,
				encoded,
				0,
				selectedCarCount,
				RailSimulationRules.DEFAULT_TICKET_PRICE,
				chosenModel
			)
		end)
		local succeeded = ok and typeof(res) == "table" and res.ok == true
		local msg = (ok and typeof(res) == "table" and res.message) or "Could not create rail line"
		cachedOverview.message = msg
		cachedOverview.isError = not succeeded
		Notify.push(msg, if succeeded then "success" else "warning")
		TrainHudController.refreshRailOverview()
	end)
end

local function pushPlacementState()
	if not hudHandle or not lastPlacementState then
		return
	end
	local dockOpen = if dockContextObj then dockContextObj.Visible else false
	local choice = RailModelRules.getFleetChoice(selectedModelId, selectedTrainType)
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
		doubleTrack = lastPlacementState.doubleTrack,
		selectedTrainName = choice.displayName,
		selectedCarCount = selectedCarCount,
		selectedAccent = Color3.fromRGB(choice.stripePrimary[1], choice.stripePrimary[2], choice.stripePrimary[3]),
	})
end

local function applyTrainChoice(choiceId: string)
	local choice = RailModelRules.getFleetChoice(choiceId, choiceId)
	selectedTrainType = choice.trainType
	selectedModelId = choice.modelId
	PlacementController.syncTrainSpawnChoice(selectedTrainType, selectedCarCount, selectedModelId)
	pushDrawerState()
	pushPlacementState()
end

local function cycleCarCount()
	selectedCarCount = if selectedCarCount >= RailSimulationRules.MAX_CARS_PER_TRAIN then 2 else selectedCarCount + 1
	PlacementController.syncTrainSpawnChoice(selectedTrainType, selectedCarCount, selectedModelId)
	pushDrawerState()
	pushPlacementState()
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
			cachedOverview.maxTrains = res.maxTrains or 0
			cachedOverview.canManage = res.canManage == true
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

local function stopFollowing()
	local old = follow
	if not old then
		return
	end
	follow = nil
	if old.mode == "Manager" then
		CameraController.applyPose(old.pose)
	elseif
		Workspace.CurrentCamera
		and GameplayModeController.getMode() == "Citizen"
		and not player:GetAttribute("RidingTrainId")
	then
		Workspace.CurrentCamera.CameraType = old.cameraType
	end
end

-- Spectating only moves the local camera. Boarding and driving still require
-- being physically at a stopped train through the normal server checks.
local function followTrain(lineId: string)
	local mode = if okGameplayMode then GameplayModeController.getMode() else nil
	local camera = Workspace.CurrentCamera
	if (mode ~= "Manager" and mode ~= "Citizen") or player:GetAttribute("RidingTrainId") or not camera then
		Notify.push("Switch to Manager or Citizen to follow a train.", "warning")
		return
	end
	local candidates: { ActiveConsistRef } = {}
	for _, item in collectActiveConsists() do
		if item.lead:GetAttribute("TrainLineId") == lineId and item.lead.PrimaryPart then
			table.insert(candidates, item)
		end
	end
	if #candidates == 0 then
		stopFollowing()
		Notify.push("No active train is visible on this line yet.", "warning")
		TrainHudController.refreshRailOverview()
		return
	end
	table.sort(candidates, function(a, b)
		return a.id < b.id
	end)
	local old = follow
	local index = 1
	if old then
		for i, item in candidates do
			if item.lead == old.lead then
				index = i % #candidates + 1
				break
			end
		end
	else
		PlacementController.setTool("None")
		cancelWorldPick()
	end
	local lead = candidates[index].lead
	follow = {
		lineId = lineId,
		lead = lead,
		index = index,
		count = #candidates,
		mode = mode,
		pose = if old then old.pose else CameraController.getPose(),
		cameraType = if old then old.cameraType else camera.CameraType,
	}
	if mode == "Manager" then
		local pose = CameraController.getPose()
		pose.distance = math.min(pose.distance, 138)
		CameraController.applyPose(pose)
	else
		camera.CameraType = Enum.CameraType.Scriptable
	end
	pushDrawerState()
end

function TrainHudController.closeRailLinesDrawer()
	stopFollowing()
	drawerOpen = false
	cancelWorldPick()
	pushDrawerState()
	pushPlacementState()
end

function TrainHudController.toggleRailLinesDrawer(tab: ("Spawn" | "Lines")?)
	if not ReleaseConfig.ENABLE_TRAINS or not hudHandle then
		return
	end
	stopFollowing()
	if tab ~= nil then
		if drawerOpen and drawerTab == tab then
			drawerOpen = false
		else
			drawerOpen = true
			drawerTab = tab
		end
	else
		drawerOpen = not drawerOpen
	end
	cachedOverview.message = nil
	cachedOverview.isError = false
	if not drawerOpen then
		TrainHudController.closeRailLinesDrawer()
	else
		pushDrawerState()
		TrainHudController.refreshRailOverview()
	end
end

function TrainHudController.openRailLinesDrawer(tab: ("Spawn" | "Lines")?)
	if not ReleaseConfig.ENABLE_TRAINS or not hudHandle then
		return
	end
	stopFollowing()
	drawerOpen = true
	drawerTab = tab or "Spawn"
	cachedOverview.message = nil
	cachedOverview.isError = false
	pushDrawerState()
	TrainHudController.refreshRailOverview()
end

function TrainHudController.beginTrainPlacement()
	drawerOpen = false
	cancelWorldPick()
	pushDrawerState()
	if
		okGameplayMode
		and GameplayModeController
		and GameplayModeController.getMode
		and GameplayModeController.requestMode
		and GameplayModeController.getMode() ~= "Manager"
	then
		GameplayModeController.requestMode("Manager")
	end
	PlacementController.selectTrainSpawn(selectedTrainType, selectedCarCount, selectedModelId)
	Notify.push("Click any rail track or station to place your train.", "info")
end

local function refreshTrainHud()
	if not hudHandle then
		return
	end
	local riding = player:GetAttribute("RidingTrainId") ~= nil
	local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
	local lead, _coach, consistCars = findActiveTrains()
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
	local passengerCount = if lead and typeof(lead:GetAttribute("TrainPassengers")) == "number"
		then lead:GetAttribute("TrainPassengers") :: number
		else 0
	local stopStreak = if lead and typeof(lead:GetAttribute("TrainStopStreak")) == "number"
		then lead:GetAttribute("TrainStopStreak") :: number
		else 0
	local brakingHard = if lead then lead:GetAttribute("TrainBrakingHard") == true else false
	local coupled = if lead then lead:GetAttribute("TrainCoupled") == true else false
	local coupledCount = if lead and typeof(lead:GetAttribute("TrainCoupledCount")) == "number"
		then lead:GetAttribute("TrainCoupledCount") :: number
		else 1
	local canCouple = if lead then lead:GetAttribute("TrainCanCouple") == true else false
	local coupledLabel = if lead and typeof(lead:GetAttribute("TrainCoupledLabel")) == "string"
		then lead:GetAttribute("TrainCoupledLabel") :: string
		else ""
	local approach = RailDriverRules.approachBarState(nextDistance, spd)
	local stopFractions: { number } = {}
	local rawFracs = if lead then lead:GetAttribute("TrainStopFractions") else nil
	if typeof(rawFracs) == "string" and rawFracs ~= "" then
		for token in string.gmatch(rawFracs, "[^,]+") do
			local num = tonumber(token)
			if num then
				table.insert(stopFractions, num)
			end
		end
	end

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
			stopFractions = stopFractions,
			passengers = passengerCount,
			atoEnabled = atoEnabled,
			approachProgress = approach.progress,
			approachZone = approach.zone,
			approachLabel = approach.label,
			stopStreak = stopStreak,
			brakingHard = brakingHard,
			coupled = coupled,
			coupledCount = coupledCount,
			canCouple = canCouple,
			coupledLabel = coupledLabel,
		})
		hudHandle.updatePassenger({
			visible = false,
			trainName = trainName,
			nextStation = nextStation,
			doorsOpen = doorsOpen,
			doorSide = doorSide,
			camMode = camMode,
			kmh = RailDriverRules.speedToKmh(spd),
			passengers = passengerCount,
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
			kmh = RailDriverRules.speedToKmh(spd),
			passengers = passengerCount,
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
	if lead and player.Character then
		local hrp = player.Character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local minCarDist = math.huge
			if consistCars then
				for _, car in consistCars do
					if car.PrimaryPart then
						local d = (hrp.Position - car.PrimaryPart.Position).Magnitude
						if d < minCarDist then
							minCarDist = d
						end
					end
				end
			elseif lead.PrimaryPart then
				minCarDist = (hrp.Position - lead.PrimaryPart.Position).Magnitude
			end
			if minCarDist <= 28 and doorsOpen and spd <= 0.1 then
				showBoard = true
			end
		end
	end
	hudHandle.updateBoardPrompt({
		visible = showBoard and not follow and not drawerOpen,
		hasDriver = hasDriver,
		busy = boardingBusy,
		trainName = trainName,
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
		atoEnabled = false
		notch = RailDriverRules.stepMascon(notch, delta, applyInvert == true and masconInverted)
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		if notch > RailDriverRules.MIN_NOTCH and notch >= 0 and spd <= 0.05 then
			emergencyRequested = false
		end
		refreshTrainHud()
	end

	local function coastNeutral()
		atoEnabled = false
		notch = 0
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		if spd <= 0.05 then
			emergencyRequested = false
		end
		refreshTrainHud()
	end

	local function toggleAto()
		atoEnabled = not atoEnabled
		Notify.push(
			if atoEnabled then "ATO Cruise ON — tracking speed limits & station approach" else "ATO Cruise OFF",
			"info"
		)
		refreshTrainHud()
	end

	local function cycleReverser()
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		local targetRev = if reverser == -1 then 1 else -1
		local nextRev, allowed = RailDriverRules.resolveReverser(reverser, targetRev, spd)
		if not allowed then
			Notify.push("Stop the train completely to swap cabs", "warning")
			return
		end
		reverser = nextRev
		notch = 0
		emergencyRequested = false
		if remotesRef then
			seq += 1
			remotesRef.TrainControl:FireServer(seq, 0, 0, doorsRequested, lightsOn, false, reverser, false)
		end
		Notify.push(if reverser == 1 then "Swapped to Front Cab (FWD)" else "Swapped to Rear Cab (REV)", "info")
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

	local function toggleCouple()
		local lead = findActiveTrains()
		local canCouple = if lead then lead:GetAttribute("TrainCanCouple") == true else false
		local coupledCount = if lead and typeof(lead:GetAttribute("TrainCoupledCount")) == "number"
			then lead:GetAttribute("TrainCoupledCount") :: number
			else 1
		local action = if canCouple then "CoupleTrain" elseif coupledCount >= 2 then "UncoupleTrain" else nil
		if not action then
			Notify.push("Pull close to another stopped train to couple (K)", "info")
			return
		end
		task.spawn(function()
			local ok, res = pcall(function()
				return remotes.PlaceRail:InvokeServer(action, 0, 0, 0, "None", 0)
			end)
			if ok and typeof(res) == "table" and res.message then
				Notify.push(res.message, if res.ok then "success" else "warning")
				if res.ok and FeedbackSounds.railCouple ~= "" then
					local pg = player:FindFirstChildOfClass("PlayerGui")
					if pg then
						local snd = Instance.new("Sound")
						snd.SoundId = FeedbackSounds.railCouple
						snd.Volume = 0.35
						snd.Parent = pg
						snd.Ended:Connect(function()
							snd:Destroy()
						end)
						snd:Play()
					end
				end
			end
			refreshTrainHud()
		end)
	end

	local function toggleView()
		camMode = if camMode == "Cab"
			then "Orbit"
			elseif camMode == "Orbit" then "Chase"
			elseif camMode == "Chase" then "Window"
			elseif camMode == "Window" then "Flyby"
			else "Cab"
		if camMode ~= "Cab" then
			destroyCabOverlay()
			restoreHiddenCabModels()
		end
		if camMode ~= "Flyby" then
			flybyAnchor = nil
		end
		if camMode == "Orbit" then
			Notify.push("Orbit Cam — hold Right-Click + drag to rotate, scroll to zoom", "info")
		elseif camMode == "Flyby" then
			Notify.push("Trackside Flyby Cam", "info")
			releaseOrbitDrag()
		else
			releaseOrbitDrag()
		end
		refreshTrainHud()
	end

	local function exitTrain()
		holdPlus = false
		holdMinus = false
		atoEnabled = false
		flybyAnchor = nil
		notch = 0
		emergencyRequested = false
		exitingTrain = true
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
			atoEnabled = false
			notch = RailDriverRules.MIN_NOTCH
			emergencyRequested = true
			refreshTrainHud()
		end,
		onToggleAto = toggleAto,
		onToggleDoors = function()
			Feedback.doorChime()
			toggleDoors()
		end,
		onHorn = function()
			Feedback.trainHorn()
			hornQueued = true
		end,
		onToggleLights = toggleLights,
		onCycleReverser = cycleReverser,
		onToggleView = toggleView,
		onExitTrain = exitTrain,
		onToggleJunction = toggleJunction,
		onToggleCouple = toggleCouple,
		onSelectTrainModel = function(choice: string)
			applyTrainChoice(choice)
		end,
		onSelectCarCount = function(count: number)
			selectedCarCount = math.clamp(math.round(count), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
			PlacementController.syncTrainSpawnChoice(selectedTrainType, selectedCarCount, selectedModelId)
			pushDrawerState()
			pushPlacementState()
		end,
		onBoardTrain = boardTrain,
		onRotateRail = function()
			PlacementController.rotateRail(90)
		end,
		onElevStep = function(delta)
			PlacementController.stepRailElevation(delta)
		end,
		onToggleDoubleTrack = function()
			PlacementController.toggleDoubleTrack()
		end,
		onConfirmRailTouch = function()
			PlacementController.confirmRailTouch()
		end,
		onCancelRailTouch = function()
			PlacementController.cancelRailTouch()
		end,
		onToggleLinesDrawer = function()
			if
				lastPlacementState ~= nil
				and lastPlacementState.active
				and lastPlacementState.action == "SpawnTrain"
			then
				TrainHudController.toggleRailLinesDrawer("Spawn")
			else
				TrainHudController.toggleRailLinesDrawer("Lines")
			end
		end,
		onCloseDrawer = TrainHudController.closeRailLinesDrawer,
		onSwitchDrawerTab = function(tab: "Spawn" | "Lines")
			drawerTab = tab
			if tab ~= "Lines" then
				cancelWorldPick()
			end
			pushDrawerState()
		end,
		onRefreshOverview = function()
			local target = follow
			if target then
				followTrain(target.lineId)
			else
				TrainHudController.refreshRailOverview()
			end
		end,
		onFollowTrain = followTrain,
		onSpawnTrain = function()
			TrainHudController.beginTrainPlacement()
		end,
		onSpawnTrainWithModel = function(choiceId: string)
			applyTrainChoice(choiceId)
			TrainHudController.beginTrainPlacement()
		end,
		onCycleTrainModel = function(delta: number)
			local nextChoice = RailModelRules.cycleFleetChoice(selectedModelId, selectedTrainType, delta)
			applyTrainChoice(nextChoice.id)
		end,
		onCycleCarCount = function()
			cycleCarCount()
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
			submitCreateLineStops(stops)
		end,
		onToggleWorldLinePick = function()
			if worldPickActive then
				cancelWorldPick()
				return
			end
			PlacementController.setTool("None")
			worldPickActive = true
			table.clear(worldPickStops)
			cachedOverview.message = "Click 2+ stations in the world, then press Enter or Create."
			cachedOverview.isError = false
			rebuildWorldPickPreview()
			pushDrawerState()
		end,
		onConfirmWorldLinePick = function()
			local stops: { { x: number, z: number } } = {}
			for _, stop in worldPickStops do
				table.insert(stops, { x = stop.x, z = stop.z })
			end
			cancelWorldPick()
			submitCreateLineStops(stops)
		end,
		onUpdateLine = function(lineId, trainCount, carCount, ticketPrice, trainModelId, pattern, stops)
			local stopList = if stops then encodeStops(stops) else nil
			drawerLoading = true
			pushDrawerState()
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.PlaceRail:InvokeServer(
						"UpdateLine",
						0,
						0,
						trainCount,
						lineId,
						0,
						carCount,
						ticketPrice,
						trainModelId,
						pattern,
						stopList
					)
				end)
				local succeeded = ok and typeof(res) == "table" and res.ok == true
				local msg = (ok and typeof(res) == "table" and res.message) or "Could not update rail line"
				cachedOverview.message = msg
				cachedOverview.isError = not succeeded
				Notify.push(msg, if succeeded then "success" else "warning")
				if succeeded then
					if hudHandle then
						hudHandle.closeLineEditor()
					end
					TrainHudController.refreshRailOverview()
				else
					drawerLoading = false
					pushDrawerState()
				end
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
				Notify.push(msg, if succeeded then "success" else "warning")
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

	-- Station Arrival Scorecard (4-second auto-fading card for human drivers)
	local scorecardFrame = Instance.new("Frame")
	scorecardFrame.Name = "DriverScorecardCard"
	scorecardFrame.Size = UDim2.fromOffset(276, 92)
	scorecardFrame.AnchorPoint = Vector2.new(0.5, 0)
	scorecardFrame.Position = UDim2.new(0.5, 0, 0, 68)
	scorecardFrame.BackgroundColor3 = Theme.Colors.bgElevated
	scorecardFrame.BackgroundTransparency = 0.08
	scorecardFrame.BorderSizePixel = 0
	scorecardFrame.Visible = false
	scorecardFrame.ZIndex = 45
	scorecardFrame.Parent = cityHud
	local scCorner = Instance.new("UICorner")
	scCorner.CornerRadius = UDim.new(0, 10)
	scCorner.Parent = scorecardFrame
	local scStroke = Instance.new("UIStroke")
	scStroke.Color = Theme.Colors.accent
	scStroke.Thickness = 1.5
	scStroke.Transparency = 0.35
	scStroke.Parent = scorecardFrame
	local scTitle = Instance.new("TextLabel")
	scTitle.BackgroundTransparency = 1
	scTitle.Position = UDim2.fromOffset(12, 8)
	scTitle.Size = UDim2.new(1, -24, 0, 20)
	scTitle.Font = Theme.Font.bold
	scTitle.TextSize = 14
	scTitle.TextColor3 = Theme.Colors.textPrimary
	scTitle.TextXAlignment = Enum.TextXAlignment.Left
	scTitle.TextTruncate = Enum.TextTruncate.AtEnd
	scTitle.Text = "Station Arrival"
	scTitle.ZIndex = 46
	scTitle.Parent = scorecardFrame
	local scTitleConstraint = Instance.new("UITextSizeConstraint")
	scTitleConstraint.MinTextSize = 10
	scTitleConstraint.MaxTextSize = 14
	scTitleConstraint.Parent = scTitle
	local scDetail = Instance.new("TextLabel")
	scDetail.BackgroundTransparency = 1
	scDetail.Position = UDim2.fromOffset(12, 30)
	scDetail.Size = UDim2.new(1, -24, 0, 34)
	scDetail.Font = Theme.Font.mono
	scDetail.TextSize = 12
	scDetail.TextColor3 = Theme.Colors.textSecondary
	scDetail.TextXAlignment = Enum.TextXAlignment.Left
	scDetail.TextWrapped = true
	scDetail.Text = ""
	scDetail.ZIndex = 46
	scDetail.Parent = scorecardFrame
	local scBonus = Instance.new("TextLabel")
	scBonus.BackgroundTransparency = 1
	scBonus.Position = UDim2.fromOffset(12, 66)
	scBonus.Size = UDim2.new(1, -24, 0, 18)
	scBonus.Font = Theme.Font.bold
	scBonus.TextSize = 12
	scBonus.TextColor3 = Theme.Colors.success
	scBonus.TextXAlignment = Enum.TextXAlignment.Left
	scBonus.TextTruncate = Enum.TextTruncate.AtEnd
	scBonus.Text = ""
	scBonus.ZIndex = 46
	scBonus.Parent = scorecardFrame
	local scBonusConstraint = Instance.new("UITextSizeConstraint")
	scBonusConstraint.MinTextSize = 10
	scBonusConstraint.MaxTextSize = 14
	scBonusConstraint.Parent = scBonus
	local scorecardSeq = 0
	local payoutPill: TextLabel

	local function layoutScorecardAndPayout()
		local cam = Workspace.CurrentCamera
		local vx = if cam then cam.ViewportSize.X else 1280
		local cardW = math.clamp(vx - 24, 220, 276)
		scorecardFrame.Size = UDim2.fromOffset(cardW, 92)
		if vx < 760 then
			payoutPill.AnchorPoint = Vector2.new(0.5, 0)
			payoutPill.Position = UDim2.new(0.5, 0, 0, 168)
		else
			payoutPill.AnchorPoint = Vector2.new(1, 0)
			payoutPill.Position = UDim2.new(1, -16, 0, 68)
		end
	end

	remotes.DriverScorecard.OnClientEvent:Connect(function(payload)
		if typeof(payload) ~= "table" then
			return
		end
		layoutScorecardAndPayout()
		scorecardSeq += 1
		local cardSeq = scorecardSeq
		Feedback.stationScore()
		scTitle.Text = string.format(
			"%s · %s",
			tostring(payload.stationName or "Station"),
			tostring(payload.berthGrade or "Stopped")
		)
		scDetail.Text = string.format(
			"Berth ±%.1f st · %s · %s%s",
			tonumber(payload.berthErrorStuds) or 0,
			if payload.smoothBraking then "Smooth brake" else "Hard brake",
			if payload.onTime then "On time" else "Late",
			if payload.weatherBonus then " · Weather +" else ""
		)
		scBonus.Text = string.format(
			"+$%d city share · +%d XP (%s)",
			math.floor(tonumber(payload.cashBonus) or 0),
			math.floor(tonumber(payload.driverXp) or 0),
			tostring(payload.driverRankTitle or "Trainee")
		)
		scorecardFrame.Visible = true
		task.delay(4.0, function()
			if scorecardSeq == cardSeq and scorecardFrame.Parent then
				scorecardFrame.Visible = false
			end
		end)
	end)

	-- Throttled floating rail payout pill
	payoutPill = Instance.new("TextLabel")
	payoutPill.Name = "RailFloatingPayout"
	payoutPill.Size = UDim2.fromOffset(220, 26)
	payoutPill.AnchorPoint = Vector2.new(1, 0)
	payoutPill.Position = UDim2.new(1, -16, 0, 68)
	payoutPill.BackgroundColor3 = Theme.Colors.bgElevated
	payoutPill.BackgroundTransparency = 0.15
	payoutPill.Font = Theme.Font.bold
	payoutPill.TextSize = 12
	payoutPill.TextColor3 = Theme.Colors.success
	payoutPill.TextTruncate = Enum.TextTruncate.AtEnd
	payoutPill.Text = ""
	payoutPill.Visible = false
	payoutPill.ZIndex = 44
	payoutPill.Parent = cityHud
	local ppConstraint = Instance.new("UITextSizeConstraint")
	ppConstraint.MinTextSize = 10
	ppConstraint.MaxTextSize = 14
	ppConstraint.Parent = payoutPill
	local ppCorner = Instance.new("UICorner")
	ppCorner.CornerRadius = UDim.new(0, 13)
	ppCorner.Parent = payoutPill
	local lastPayoutAt = 0
	local payoutSeq = 0

	remotes.FloatingPayout.OnClientEvent:Connect(function(payload)
		if typeof(payload) ~= "table" then
			return
		end
		local now = os.clock()
		if now - lastPayoutAt < 1.2 then
			return
		end
		lastPayoutAt = now
		payoutSeq += 1
		local pillSeq = payoutSeq
		local amount = math.floor(tonumber(payload.amount) or 0)
		local riders = math.floor(tonumber(payload.riders) or 0)
		if amount <= 0 and riders <= 0 then
			return
		end
		layoutScorecardAndPayout()
		Feedback.cashTick()
		payoutPill.Text = string.format("+$%d · %d riders", amount, riders)
		payoutPill.Visible = true
		task.delay(2.5, function()
			if payoutSeq == pillSeq and payoutPill.Parent then
				payoutPill.Visible = false
			end
		end)
	end)

	PlacementController.onRailPreviewChanged(function(state)
		if state.snapped and (not lastPlacementState or not lastPlacementState.snapped) then
			Feedback.trackSnap()
		end
		lastPlacementState = state
		if worldPickActive and state.tool ~= "None" then
			cancelWorldPick()
		end
		pushPlacementState()
	end)
	lastPlacementState = PlacementController.getRailPreviewState()
	pushPlacementState()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or Keybinds.isCapturing() or UserInputService:GetFocusedTextBox() then
			return
		end
		if player:GetAttribute("RidingTrainId") == nil then
			if follow and input.KeyCode == Enum.KeyCode.Escape then
				TrainHudController.closeRailLinesDrawer()
				return
			end
			if worldPickActive then
				if input.KeyCode == Enum.KeyCode.Escape then
					cancelWorldPick()
					return
				elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
					local stops: { { x: number, z: number } } = {}
					for _, stop in worldPickStops do
						table.insert(stops, { x = stop.x, z = stop.z })
					end
					cancelWorldPick()
					submitCreateLineStops(stops)
					return
				elseif
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					local cam = Workspace.CurrentCamera
					if cam then
						local ray = cam:ViewportPointToRay(input.Position.X, input.Position.Y)
						local hit = Workspace:Raycast(ray.Origin, ray.Direction * 1400)
						local stn = resolveClickedStationStop(if hit then hit.Instance else nil)
						if stn then
							local removedAt: number? = nil
							for idx, existing in worldPickStops do
								if existing.x == stn.x and existing.z == stn.z then
									removedAt = idx
									break
								end
							end
							if removedAt then
								table.remove(worldPickStops, removedAt)
							elseif #worldPickStops >= 16 then
								Notify.push("A line can have up to 16 stations.", "warning")
								return
							else
								table.insert(worldPickStops, stn)
							end
							rebuildWorldPickPreview()
							pushDrawerState()
							return
						end
					end
				end
			end
			if
				lastPlacementState ~= nil
				and lastPlacementState.active
				and lastPlacementState.action == "SpawnTrain"
			then
				if input.KeyCode == Enum.KeyCode.LeftBracket then
					local prevChoice = RailModelRules.cycleFleetChoice(selectedModelId, selectedTrainType, -1)
					applyTrainChoice(prevChoice.id)
				elseif input.KeyCode == Enum.KeyCode.RightBracket then
					local nextChoice = RailModelRules.cycleFleetChoice(selectedModelId, selectedTrainType, 1)
					applyTrainChoice(nextChoice.id)
				end
			end
			return
		end
		if camMode == "Orbit" then
			if input.UserInputType == Enum.UserInputType.MouseButton2 then
				orbitDragging = true
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
				return
			elseif input.UserInputType == Enum.UserInputType.Touch then
				orbitTouchInput = input
			end
		end
		if input.KeyCode == Enum.KeyCode.ButtonB or Keybinds.matches("interact", input.KeyCode) then
			exitTrain()
		elseif Keybinds.matches("perspective", input.KeyCode) then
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
			elseif input.KeyCode == Enum.KeyCode.C then
				toggleAto()
			elseif input.KeyCode == Enum.KeyCode.Space then
				atoEnabled = false
				notch = RailDriverRules.MIN_NOTCH
				emergencyRequested = true
				refreshTrainHud()
			elseif input.KeyCode == Enum.KeyCode.R then
				cycleReverser()
			elseif input.KeyCode == Enum.KeyCode.L then
				toggleLights()
			elseif input.KeyCode == Enum.KeyCode.Q then
				toggleJunction()
			elseif input.KeyCode == Enum.KeyCode.K then
				toggleCouple()
			elseif input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.E then
				toggleDoors()
			elseif input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.H then
				hornQueued = true
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			releaseOrbitDrag()
		elseif orbitTouchInput ~= nil and input == orbitTouchInput then
			orbitTouchInput = nil
		end
	end)

	UserInputService.InputChanged:Connect(function(input, processed)
		if orbitDragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			orbitYaw -= input.Delta.X * 0.006
			orbitPitch = math.clamp(orbitPitch + input.Delta.Y * 0.005, math.rad(4), math.rad(72))
		elseif orbitTouchInput ~= nil and input == orbitTouchInput then
			orbitYaw -= input.Delta.X * 0.007
			orbitPitch = math.clamp(orbitPitch + input.Delta.Y * 0.006, math.rad(4), math.rad(72))
		elseif
			not processed
			and player:GetAttribute("RidingTrainId") ~= nil
			and camMode == "Orbit"
			and input.UserInputType == Enum.UserInputType.MouseWheel
		then
			orbitDist = math.clamp(orbitDist - input.Position.Z * 4, 16, 96)
		end
	end)

	local function bindCabCamera()
		if camBound then
			return
		end
		camBound = true
		RunService:BindToRenderStep("TrainCabCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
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
			local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
			local dir = if driving and reverser ~= 0
				then reverser
				else ((lead:GetAttribute("TrainDirection") :: number?) or 1)
			local spd = (lead:GetAttribute("TrainSpeed") :: number?) or 0
			local spdLim = (lead:GetAttribute("TrainSpeedLimit") :: number?) or RailDriverRules.CRUISE_SPEED
			local sig = if typeof(lead:GetAttribute("TrainSignal")) == "string"
				then lead:GetAttribute("TrainSignal") :: string
				else "CLEAR"
			local atp = lead:GetAttribute("TrainAtpActive") == true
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
			local reduced = Theme.isReducedMotion()
			local speedRatio = math.clamp(spd / math.max(24, spdLim), 0, 1)
			local absRatio = math.clamp(spd / 114, 0, 1)
			local sense = math.max(speedRatio * 0.65, absRatio)
			local targetFov = if reduced
				then BASE_FOV
				elseif camMode == "Cab" and driving then BASE_FOV + 22 * (sense ^ 1.1)
				else BASE_FOV + 14 * sense
			currentFov += (targetFov - currentFov) * math.clamp(dt * 6, 0, 1)
			cam.FieldOfView = currentFov

			if camMode == "Cab" and driving then
				setCharacterHidden(true)
				applyHiddenCabModel(cabTargetCar)
				local camPos = (cabFwd * CFrame.new(0, 1.8, noseZ)).Position
				local camCf = CFrame.lookAt(camPos, camPos + cabFwd.LookVector, Vector3.yAxis)
				if not reduced then
					local clampedDt = math.clamp(dt, 0.001, 0.1)
					local rawAccel = (spd - prevCabSpeed) / clampedDt
					prevCabSpeed = spd
					smoothCabAccel += (rawAccel - smoothCabAccel) * math.clamp(clampedDt * 8, 0, 1)
					local brakingHard = lead:GetAttribute("TrainBrakingHard") == true
					local emergency = lead:GetAttribute("TrainEmergency") == true
					local targetPitch = RailDriverRules.computeCabPitchRad(smoothCabAccel, brakingHard, emergency)
					smoothCabPitch += (targetPitch - smoothCabPitch) * math.clamp(clampedDt * 7, 0, 1)
					cabTravelDist += spd * clampedDt
					local bobY, swayX, rollRad = RailDriverRules.computeRailJointSuspension(cabTravelDist, spd)
					camCf *= CFrame.new(swayX, bobY, 0) * CFrame.Angles(smoothCabPitch, 0, rollRad)
				else
					prevCabSpeed = spd
					smoothCabAccel = 0
					smoothCabPitch = 0
				end
				cam.CFrame = camCf
				local modelIdAttr = lead:GetAttribute("TrainModelId")
				local accentCol: Color3? = if typeof(modelIdAttr) == "string"
					then (function()
						local s = RailModelRules.getTrainModel(modelIdAttr).stripePrimary
						return Color3.fromRGB(s[1], s[2], s[3])
					end)()
					else nil
				local modelShort = if typeof(modelIdAttr) == "string"
					then string.split(modelIdAttr, "_")[1]
					else ((lead:GetAttribute("TrainType") :: string?) or "TRAIN")
				local doorsAreOpen = lead:GetAttribute("TrainDoorsOpen") == true
				local revTxt = if reverser < 0 then "REV" elseif reverser == 0 then "N" else "FWD"
				local nextStn = if typeof(lead:GetAttribute("TrainNextStation")) == "string"
					then lead:GetAttribute("TrainNextStation") :: string
					else "TERMINUS"
				local nextDistAttr = lead:GetAttribute("TrainNextDistance")
				local cabApproachLabel = if typeof(nextDistAttr) == "number" and nextDistAttr < 250
					then RailDriverRules.approachBarState(nextDistAttr, spd).label
					else nil
				updateCabOverlay(
					cam,
					spd,
					spdLim,
					sig,
					atp,
					doorsAreOpen,
					revTxt,
					nextStn,
					modelShort,
					accentCol,
					cabApproachLabel
				)
			elseif camMode == "Orbit" then
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(false)
				local focusPos = leadCf.Position + Vector3.new(0, 1.5, 0)
				if coach and coach.PrimaryPart then
					local cOffYAttr = coach:GetAttribute("PrimaryOffsetY")
					local cOffY = if typeof(cOffYAttr) == "number" then cOffYAttr else 0
					local coachPos = (coach.PrimaryPart.CFrame * CFrame.new(0, -cOffY, 0)).Position
					focusPos = (leadCf.Position + coachPos) * 0.5 + Vector3.new(0, 1.5, 0)
				end
				local flatLook = Vector3.new(cabFwd.LookVector.X, 0, cabFwd.LookVector.Z)
				local baseYaw = if flatLook.Magnitude > 1e-3 then math.atan2(-flatLook.X, -flatLook.Z) else 0
				local orbitRot = CFrame.Angles(0, baseYaw + orbitYaw, 0) * CFrame.Angles(-orbitPitch, 0, 0)
				local offset = orbitRot:VectorToWorldSpace(Vector3.new(0, 0, orbitDist))
				cam.CFrame = CFrame.lookAt(focusPos + offset, focusPos, Vector3.yAxis)
			elseif camMode == "Window" then
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(true)
				cam.CFrame = cabFwd * CFrame.new(5.1, 1.35, -2.0) * CFrame.Angles(-math.rad(2), math.rad(-10), 0)
			elseif camMode == "Flyby" then
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(false)
				local leadPos = leadCf.Position
				local travelDir = cabFwd.LookVector
				local needAnchor = flybyAnchor == nil
				if flybyAnchor then
					local toTrain = leadPos - flybyAnchor
					local behind = toTrain:Dot(travelDir)
					if toTrain.Magnitude > 140 or behind > 45 then
						needAnchor = true
					end
				end
				if needAnchor then
					local sideVec = cabFwd.RightVector
					flybyAnchor = leadPos + travelDir * 65 + sideVec * 18 + Vector3.new(0, 6, 0)
				end
				local anchor = flybyAnchor :: Vector3
				cam.CFrame = CFrame.lookAt(anchor, leadPos + Vector3.new(0, 2.5, 0))
			else
				destroyCabOverlay()
				restoreHiddenCabModels()
				setCharacterHidden(false)
				local camPos = (cabFwd * CFrame.new(0, 14, 34)).Position
				local lookAt = (cabFwd * CFrame.new(0, 3, -6)).Position
				cam.CFrame = CFrame.lookAt(camPos, lookAt)
			end
		end)
	end

	local function refreshVisibility()
		exitingTrain = false
		local riding = player:GetAttribute("RidingTrainId") ~= nil
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		if riding then
			TrainHudController.closeRailLinesDrawer()
			if driving then
				local lead = findActiveTrains()
				local curDir = if lead then lead:GetAttribute("TrainDirection") :: number? else nil
				notch = 0
				reverser = if curDir == -1 then -1 else 1
				emergencyRequested = false
				doorsRequested = true
			end
			camMode = if driving then "Cab" else "Chase"
			bindCabCamera()
		else
			atoEnabled = false
			flybyAnchor = nil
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
		if follow then
			TrainHudController.closeRailLinesDrawer()
		end
		if player:GetAttribute("RidingTrainId") == nil then
			restoreCamera()
		end
	end)
	playerGui:GetAttributeChangedSignal("GameplayMode"):Connect(function()
		if drawerOpen then
			TrainHudController.closeRailLinesDrawer()
		end
	end)
	refreshVisibility()

	RunService:BindToRenderStep("TrainConsistMotion", Enum.RenderPriority.Camera.Value - 1, function(dt)
		local watched = follow
		if watched then
			local camera = Workspace.CurrentCamera
			if
				not watched.lead.Parent
				or not watched.lead.PrimaryPart
				or not camera
				or not cityHud.Parent
				or PlacementController.getTool() ~= "None"
			then
				TrainHudController.closeRailLinesDrawer()
			else
				local center = watched.lead.PrimaryPart.Position
				if watched.mode == "Manager" then
					CameraController.focusOn(center)
				else
					camera.CFrame = CFrame.lookAt(center + Vector3.new(52, 30, 54), center)
					camera.Focus = CFrame.new(center)
				end
			end
		end
		local activeConsists = collectActiveConsists()
		local seenLeads: { [Model]: boolean } = {}
		local ridingAttr = player:GetAttribute("RidingTrainId")
		local isDriving = not exitingTrain
			and ridingAttr ~= nil
			and (player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true)
		local reduced = Theme.isReducedMotion()

		for _, item in activeConsists do
			local lead = item.lead
			seenLeads[lead] = true
			local route = lead:FindFirstChild("TrainRoute")
			if route and route:IsA("StringValue") and route.Value ~= "" then
				local state = consistVisuals[lead]
				if not state then
					state = {
						visualLeadDist = nil,
						visualRoute = nil,
						routeSource = nil,
						routeValue = nil,
						doorParts = {},
						wheelParts = {},
					}
					consistVisuals[lead] = state
				end
				if route ~= state.routeSource or route.Value ~= state.routeValue then
					state.visualRoute = RailGraphRules.buildPolyline(HttpService:JSONDecode(route.Value))
					state.routeSource = route
					state.routeValue = route.Value
					table.clear(state.doorParts)
					table.clear(state.wheelParts)
					state.visualLeadDist = nil
				end
				local poly = state.visualRoute
				local dist = lead:GetAttribute("TrainLeadDist")
				local speed = lead:GetAttribute("TrainSpeed")
				local direction = lead:GetAttribute("TrainDirection")
				local stamp = lead:GetAttribute("TrainSnapshotTime")
				local count = lead:GetAttribute("ConsistSize")
				if
					poly
					and typeof(stamp) == "number"
					and typeof(dist) == "number"
					and typeof(speed) == "number"
					and typeof(direction) == "number"
					and typeof(count) == "number"
				then
					local age = math.clamp(Workspace:GetServerTimeNow() - stamp, 0, 0.25)
					local target = dist + speed * direction * age
					local visual = if speed == 0
						then dist
						else RailSimulationRules.smoothVisualDistance(
							state.visualLeadDist or dist,
							target,
							speed,
							direction,
							dt
						)
					local distances = RailSimulationRules.consistCarDistances(visual, poly.length, count)
					state.visualLeadDist = distances[1]
					local poses: { CFrame } = {}
					local reverseOriented: { [number]: boolean } = {}
					local children = item.folder:GetChildren()
					local spinAngle = if reduced then 0 else RailSimulationRules.wheelSpinAngle(visual)
					local rawDoorProg = lead:GetAttribute("TrainDoorProgress")
					local doorProg = if reduced
						then (if lead:GetAttribute("TrainDoorsOpen") == true then 1 else 0)
						elseif typeof(rawDoorProg) == "number" then rawDoorProg
						else (if lead:GetAttribute("TrainDoorsOpen") == true then 1 else 0)
					local doorSideAttr = lead:GetAttribute("TrainDoorSide")
					local side = if doorSideAttr == "Both" then 0 elseif doorSideAttr == "Left" then -1 else 1
					for _, car in children do
						local index = car:GetAttribute("ConsistIndex")
						if car:IsA("Model") and typeof(index) == "number" and distances[index] and car.PrimaryPart then
							local half = if index == 1
								then RailSimulationRules.LEAD_HALF_WHEELBASE
								else RailSimulationRules.TRAILER_HALF_WHEELBASE
							local pose = RailPose.carCFrame(poly, distances[index], half)
							if not reduced and speed > 1 and poly.length > 8 then
								local curD = distances[index]
								local _, _, px, pz = RailGraphRules.samplePolyline(poly, math.max(0, curD - 4))
								local _, _, nx, nz =
									RailGraphRules.samplePolyline(poly, math.min(poly.length, curD + 4))
								local crossY = pz * nx - px * nz
								local signedCurv = math.clamp(crossY * 6, -1, 1)
								local trainTypeAttr = lead:GetAttribute("TrainType")
								local prof = RailSimulationRules.TRAIN_PROFILES[if typeof(trainTypeAttr)
										== "string"
									then trainTypeAttr
									else "Commuter"] or RailSimulationRules.TRAIN_PROFILES.Commuter
								local bankRad =
									RailSimulationRules.computeCurveBankAngle(signedCurv, speed, prof.cruiseSpeed)
								if math.abs(bankRad) > 1e-4 then
									pose *= CFrame.Angles(0, 0, bankRad)
								end
							end
							local isRev = car:GetAttribute("ReverseOriented") == true
							local isTrailer = car.Name == "RailTrailerCar"
								and car:GetAttribute("TrainStyle") ~= "Freight"
							reverseOriented[index] = isRev
							if isRev then
								pose *= CFrame.Angles(0, math.pi, 0)
							end
							poses[index] = pose
							car:PivotTo(pose * CFrame.new(0, car:GetAttribute("PrimaryOffsetY") or 0, 0))
							if not state.doorParts[car] or not state.wheelParts[car] then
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
								state.doorParts[car] = panels
								state.wheelParts[car] = wheels
							end
							local targetSide = if side == 0 then 0 elseif isRev then -side else side
							for _, panel in state.doorParts[car] do
								local dSide = panel:GetAttribute("DoorSide")
								local x, y, z =
									panel:GetAttribute("BaseX"),
									panel:GetAttribute("BaseY"),
									panel:GetAttribute("BaseZ")
								if
									typeof(dSide) == "number"
									and typeof(x) == "number"
									and typeof(y) == "number"
									and typeof(z) == "number"
								then
									local openThisSide = (targetSide == 0) or (dSide == targetSide)
									local openAmt = if openThisSide then doorProg else 0
									local slideAttr = panel:GetAttribute("SlideDelta")
									local slideDelta = if typeof(slideAttr) == "number"
										then slideAttr
										else math.sign(z) * 1.75
									local doorModeAttr = panel:GetAttribute("DoorMode")
									local doorMode = if typeof(doorModeAttr) == "string" then doorModeAttr else nil
									local xShift, zSlide = RailSimulationRules.doorLeafOffsets(
										openAmt,
										dSide,
										slideDelta,
										doorMode,
										isTrailer
									)
									panel.CFrame = pose * CFrame.new(x + xShift, y, z + zSlide)
									if
										isTrailer
										and (
											string.sub(panel.Name, 1, 9) == "DoorLeft_"
											or string.sub(panel.Name, 1, 10) == "DoorRight_"
										)
									then
										panel.CanCollide = RailSimulationRules.isDoorCollidable(openAmt)
									end
								end
							end
							if not reduced then
								for _, wheel in state.wheelParts[car] do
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
						if gangway:IsA("BasePart") then
							local index = gangway:GetAttribute("GangwayIndex")
							if typeof(index) == "number" and poses[index] and poses[index + 1] then
								local front, back = poses[index].Position, poses[index + 1].Position
								if (front - back).Magnitude > 0.1 then
									local offGw = gangway:GetAttribute("GangwayOffsetY")
									local gwY = if typeof(offGw) == "number" then offGw else 0
									gangway.CFrame = CFrame.lookAt((front + back) * 0.5, front) * CFrame.new(0, gwY, 0)
								end
							end
						end
					end
					if isDriving and item.id == ridingAttr then
						local char = player.Character
						local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
						if hrp and hrp:IsA("BasePart") then
							local activeDir = if reverser ~= 0 then reverser else direction
							local activeCabPose: CFrame? = poses[1]
							if activeDir < 0 then
								if count >= 2 and lead:GetAttribute("TrainType") ~= "Freight" and poses[count] then
									activeCabPose = if reverseOriented[count] == true
										then poses[count]
										else poses[count] * CFrame.Angles(0, math.pi, 0)
								elseif poses[1] then
									activeCabPose = poses[1] * CFrame.Angles(0, math.pi, 0)
								end
							end
							if activeCabPose then
								hrp.AssemblyLinearVelocity = Vector3.zero
								hrp.AssemblyAngularVelocity = Vector3.zero
								hrp.CFrame = activeCabPose * CFrame.new(0, -1, 0)
							end
						end
					end
				end
			end
		end

		for cachedLead in consistVisuals do
			if not seenLeads[cachedLead] or cachedLead.Parent == nil then
				consistVisuals[cachedLead] = nil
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
				atoEnabled = false
				notch = RailDriverRules.MIN_NOTCH
				emergencyRequested = true
			end
			if atoEnabled and not emergencyRequested then
				local lead = findActiveTrains()
				if lead and lead:GetAttribute("TrainDoorsOpen") ~= true then
					local curSpd = (lead:GetAttribute("TrainSpeed") :: number?) or 0
					local curLim = (lead:GetAttribute("TrainSpeedLimit") :: number?) or RailDriverRules.CRUISE_SPEED
					local curDist = lead:GetAttribute("TrainNextDistance")
					notch = RailDriverRules.computeAtoNotch(
						curSpd,
						curLim,
						if typeof(curDist) == "number" then curDist else nil,
						nil
					)
				end
			end
		end

		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0

		local curCount = #collectActiveConsists()
		if curCount ~= lastObservedConsistCount then
			lastObservedConsistCount = curCount
			if drawerOpen and not drawerLoading then
				TrainHudController.refreshRailOverview()
			end
		end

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
