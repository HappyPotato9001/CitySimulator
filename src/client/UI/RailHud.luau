--!strict
--[[
	Dedicated Rail HUD components (Driver Cab HUD, Citizen Boarding Prompt,
	Passenger HUD, Track Placement Helper Strip, and Rail Lines & Spawn Drawer).
	Strictly uses Theme tokens and Components helpers with >= 44x44 px targets.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Components = require(script.Parent.Components)

local RailHud = {}

export type DriverState = {
	visible: boolean,
	kmh: number,
	limitKmh: number,
	speedRatio: number,
	notchLabel: string,
	notchValue: number,
	masconInverted: boolean,
	reverserLabel: string,
	signalAspect: string,
	nextStation: string,
	nextDistance: number,
	atBerth: boolean,
	stopOffset: number,
	stopGrade: string,
	stopStatus: string,
	doorsOpen: boolean,
	doorProgress: number,
	lightsOn: boolean,
	atpActive: boolean,
	deadmanWarn: boolean,
	emergencyLatched: boolean,
	camMode: string,
	trainType: string,
	trainModelId: string?,
	doorSide: string,
	routeProgress: number,
	startLabel: string,
	endLabel: string,
	junctionAhead: boolean,
	junctionBranch: string,
}

export type PassengerState = {
	visible: boolean,
	trainName: string,
	nextStation: string,
	doorsOpen: boolean,
	doorSide: string,
	camMode: string,
}

export type BoardPromptState = {
	visible: boolean,
	hasDriver: boolean,
	busy: boolean,
}

export type PlacementBarState = {
	active: boolean,
	label: string,
	action: string,
	heading: number,
	elevation: number,
	snapped: boolean,
	isCrossing: boolean,
	isRamp: boolean,
	valid: boolean,
	touchDraft: boolean,
	dockContextOpen: boolean,
}

export type StationSummary = {
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string,
	label: string,
}

export type LineSummary = {
	id: string,
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number,
	stopSummary: string,
	status: string,
}

export type DrawerState = {
	open: boolean,
	loading: boolean,
	activeTrains: number,
	maxTrains: number,
	selectedTrainType: string,
	selectedModelId: string?,
	selectedCarCount: number,
	stations: { StationSummary },
	lines: { LineSummary },
	message: string?,
	isError: boolean?,
}

export type Callbacks = {
	onThrottleStep: () -> (),
	onThrottleHoldStart: () -> (),
	onThrottleHoldEnd: () -> (),
	onBrakeStep: () -> (),
	onBrakeHoldStart: () -> (),
	onBrakeHoldEnd: () -> (),
	onCoastNeutral: () -> (),
	onToggleMasconInvert: () -> (),
	onEmergencyStop: () -> (),
	onToggleDoors: () -> (),
	onHorn: () -> (),
	onToggleLights: () -> (),
	onCycleReverser: () -> (),
	onToggleView: () -> (),
	onExitTrain: () -> (),
	onToggleJunction: () -> (),
	onSelectTrainModel: (string) -> (),
	onSelectCarCount: (number) -> (),
	onBoardTrain: () -> (),
	onRotateRail: () -> (),
	onElevStep: (number) -> (),
	onConfirmRailTouch: () -> (),
	onCancelRailTouch: () -> (),
	onToggleLinesDrawer: () -> (),
	onRefreshOverview: () -> (),
	onSpawnTrain: () -> (),
	onDespawnTrains: () -> (),
	onCreateLine: ({ { x: number, z: number } }) -> (),
	onDeleteLine: (string) -> (),
}

export type RailHudHandle = {
	updateDriver: (DriverState) -> (),
	updatePassenger: (PassengerState) -> (),
	updateBoardPrompt: (BoardPromptState) -> (),
	updatePlacement: (PlacementBarState) -> (),
	updateDrawer: (DrawerState) -> (),
	isDrawerOpen: () -> boolean,
}

local TRAIN_ACCENTS: { [string]: Color3 } = {
	Commuter = Color3.fromRGB(122, 206, 72),
	Express = Color3.fromRGB(48, 128, 222),
	Subway = Color3.fromRGB(210, 56, 62),
	Freight = Color3.fromRGB(232, 160, 42),
}

local function accentForTrainType(trainType: string): Color3
	return TRAIN_ACCENTS[trainType] or Theme.Colors.accent
end

local function applyGlassSheen(gui: GuiObject)
	if gui:FindFirstChildOfClass("UIGradient") then
		return
	end
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(212, 222, 236))
	grad.Rotation = 90
	grad.Parent = gui
end

local function addTopStripe(parent: Instance, name: string, color: Color3, height: number?): Frame
	local stripe = Instance.new("Frame")
	stripe.Name = name
	stripe.Position = UDim2.fromOffset(0, 0)
	stripe.Size = UDim2.new(1, 0, 0, height or 2)
	stripe.BackgroundColor3 = color
	stripe.BorderSizePixel = 0
	Theme.applyCorner(stripe, Theme.Radius.pill)
	stripe.Parent = parent
	return stripe
end

local function setStrokeTint(gui: GuiObject, color: Color3, thickness: number?)
	local stroke = gui:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = color
		if thickness then
			stroke.Thickness = thickness
		end
	else
		Theme.applyStroke(gui, color, thickness or Theme.Stroke.hairline)
	end
end

local function makePill(parent: Instance, name: string, width: number, height: number, bg: Color3): TextLabel
	local pill = Instance.new("TextLabel")
	pill.Name = name
	pill.Size = UDim2.fromOffset(width, height)
	pill.BackgroundColor3 = bg
	pill.BackgroundTransparency = 0.08
	pill.BorderSizePixel = 0
	pill.Font = Theme.Font.bold
	pill.TextSize = Theme.TextSize.xs
	pill.TextColor3 = Theme.Colors.text
	pill.Text = ""
	Theme.applyCorner(pill, Theme.Radius.sm)
	Theme.applyStroke(pill, Theme.Colors.stroke, Theme.Stroke.hairline)
	pill.Parent = parent
	return pill
end

local function makeSpacer(parent: Instance, name: string, width: number, layoutOrder: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.fromOffset(width, 28)
	f.BackgroundTransparency = 1
	f.LayoutOrder = layoutOrder
	f.Parent = parent
	return f
end

local function buildFleetSelector(scroll: ScrollingFrame, onSelect: (string) -> ())
	local toggle = Components.button(scroll, "TrainModel", "Choose train", UDim2.new(1, -8, 0, Theme.Target.minTouch))
	toggle.LayoutOrder = -40

	local choices = Instance.new("Frame")
	choices.Name = "TrainModels"
	choices.BackgroundTransparency = 1
	choices.AutomaticSize = Enum.AutomaticSize.Y
	choices.Size = UDim2.new(1, -8, 0, 0)
	choices.LayoutOrder = -39
	choices.Visible = false
	choices.Parent = scroll
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, Theme.Space.xs)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = choices

	local order = 0
	local buttons: { [string]: TextButton } = {}
	local function group(label: string)
		order += 1
		local heading = Components.label(choices, "Category", label, UDim2.new(1, 0, 0, 24))
		heading.Font = Theme.Font.bold
		heading.TextSize = Theme.TextSize.sm
		heading.LayoutOrder = order
	end
	local function option(
		id: string,
		name: string,
		bodyCol: Color3,
		lowerCol: Color3,
		accent: Color3,
		secondary: Color3,
		speed: number
	)
		order += 1
		local button = Components.button(choices, id, "", UDim2.new(1, 0, 0, Theme.Target.minTouch))
		button.LayoutOrder = order
		buttons[id] = button
		local swatch = Instance.new("Frame")
		swatch.Name = "Livery"
		swatch.BackgroundColor3 = bodyCol
		swatch.BorderSizePixel = 0
		swatch.ClipsDescendants = true
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.new(0, 8, 0.5, 0)
		swatch.Size = UDim2.fromOffset(12, 28)
		Theme.applyCorner(swatch, Theme.Radius.sm)
		Theme.applyStroke(swatch, Theme.Colors.stroke, Theme.Stroke.hairline)
		swatch.Parent = button
		if lowerCol ~= bodyCol then
			local lowerBand = Instance.new("Frame")
			lowerBand.Name = "LowerTone"
			lowerBand.BackgroundColor3 = lowerCol
			lowerBand.BorderSizePixel = 0
			lowerBand.Position = UDim2.fromScale(0, 0.52)
			lowerBand.Size = UDim2.fromScale(1, 0.48)
			lowerBand.Parent = swatch
		end
		local stripeBand = Instance.new("Frame")
		stripeBand.Name = "PrimaryStripe"
		stripeBand.BackgroundColor3 = accent
		stripeBand.BorderSizePixel = 0
		stripeBand.Position = UDim2.fromScale(0, 0.36)
		stripeBand.Size = UDim2.fromScale(1, 0.28)
		stripeBand.Parent = swatch
		if secondary ~= accent then
			local secBand = Instance.new("Frame")
			secBand.Name = "SecondaryStripe"
			secBand.BackgroundColor3 = secondary
			secBand.BorderSizePixel = 0
			secBand.Position = UDim2.fromScale(0, 0.64)
			secBand.Size = UDim2.fromScale(1, 0.16)
			secBand.Parent = swatch
		end
		local title = Components.label(button, "ModelName", name, UDim2.new(1, -104, 1, 0), UDim2.fromOffset(28, 0))
		title.TextSize = Theme.TextSize.xs
		title.TextWrapped = true
		local limit = Components.label(
			button,
			"TopSpeed",
			string.format("%d km/h", RailDriverRules.speedToKmh(speed)),
			UDim2.new(0, 71, 1, 0),
			UDim2.new(1, -77, 0, 0)
		)
		limit.TextSize = Theme.TextSize.xs
		limit.TextXAlignment = Enum.TextXAlignment.Right
		button.Activated:Connect(function()
			choices.Visible = false
			scroll.CanvasPosition = Vector2.zero
			onSelect(id)
		end)
	end

	for _, category in { "Commuter", "LimitedExpress", "Shinkansen" } do
		group(if category == "LimitedExpress" then "Limited Express" else category)
		for _, model in RailModelRules.TRAIN_MODELS do
			if model.category == category then
				local body = model.bodyColor
				local lower = model.lowerColor
				local stripe = model.stripePrimary
				local sec = model.stripeSecondary
				option(
					model.id,
					model.displayName,
					Color3.fromRGB(body[1], body[2], body[3]),
					Color3.fromRGB(lower[1], lower[2], lower[3]),
					Color3.fromRGB(stripe[1], stripe[2], stripe[3]),
					Color3.fromRGB(sec[1], sec[2], sec[3]),
					model.maxSpeed
				)
			end
		end
	end
	group("Metro & freight")
	for _, style in { "Subway", "Freight" } do
		local liv = RailModelRules.liveryForStyle(style :: any, 0)
		local body = Color3.fromRGB(liv.body[1], liv.body[2], liv.body[3])
		local stripe = accentForTrainType(style)
		option(
			style,
			RailModelRules.DISPLAY_NAMES[style],
			body,
			body,
			stripe,
			stripe,
			RailSimulationRules.profileForType(style).cruiseSpeed
		)
	end
	toggle.Activated:Connect(function()
		choices.Visible = not choices.Visible
	end)

	return function(modelId: string?, style: string)
		local name = if modelId
			then RailModelRules.getTrainModel(modelId).displayName
			else RailModelRules.DISPLAY_NAMES[style]
		toggle.Text = name .. "  ▾"
		for id, button in buttons do
			Components.setSelected(button, id == (modelId or style))
		end
	end
end

function RailHud.mount(cityHud: Instance, cb: Callbacks): RailHudHandle
	----------------------------------------------------------------------
	-- 1a. Slim Top-Center Route & Signal Pill (zero center-screen block)
	----------------------------------------------------------------------
	local routeBanner =
		Components.panel(cityHud, "RailRouteBanner", UDim2.new(1, -240, 0, 46), UDim2.new(0.5, 0, 0, 8), true, true)
	routeBanner.AnchorPoint = Vector2.new(0.5, 0)
	routeBanner.BackgroundTransparency = 0.26
	routeBanner.ZIndex = 30
	routeBanner.Visible = false
	applyGlassSheen(routeBanner)
	Theme.applyPadding(routeBanner, 5)
	local bannerBounds = routeBanner:FindFirstChildOfClass("UISizeConstraint")
	if bannerBounds then
		bannerBounds.MaxSize = Vector2.new(720, 46)
	end

	local bannerStripe = addTopStripe(routeBanner, "LiveryStripe", TRAIN_ACCENTS.Commuter, 3)

	local bannerTop = Instance.new("Frame")
	bannerTop.Name = "BannerTop"
	bannerTop.Position = UDim2.fromOffset(0, 5)
	bannerTop.Size = UDim2.new(1, 0, 0, 20)
	bannerTop.BackgroundTransparency = 1
	bannerTop.Parent = routeBanner

	local bannerLayout = Instance.new("UIListLayout")
	bannerLayout.FillDirection = Enum.FillDirection.Horizontal
	bannerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	bannerLayout.Padding = UDim.new(0, Theme.Space.xs)
	bannerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bannerLayout.Parent = bannerTop

	local typePill = makePill(bannerTop, "TypePill", 78, 20, Theme.Colors.bg)
	typePill.LayoutOrder = 1
	typePill.Font = Theme.Font.mono
	typePill.TextSize = Theme.TextSize.caption
	typePill.Text = "COMMUTER"
	typePill.TextColor3 = TRAIN_ACCENTS.Commuter
	setStrokeTint(typePill, TRAIN_ACCENTS.Commuter)

	local signalPill = makePill(bannerTop, "SignalPill", 98, 20, Theme.Colors.overlayHigh)
	signalPill.LayoutOrder = 2
	signalPill.Text = "● CLEAR"

	local stationInfo =
		Components.label(bannerTop, "NextStation", "Next: Terminus", UDim2.new(1, -352, 0, 20), UDim2.new())
	stationInfo.LayoutOrder = 3
	stationInfo.Font = Theme.Font.medium
	stationInfo.TextSize = Theme.TextSize.xs
	stationInfo.TextColor3 = Theme.Colors.text
	stationInfo.TextTruncate = Enum.TextTruncate.AtEnd

	local berthPill = makePill(bannerTop, "BerthPill", 74, 20, Theme.Colors.success)
	berthPill.LayoutOrder = 4
	berthPill.Text = "✓ BERTH"
	berthPill.Visible = false

	local doorSidePill = makePill(bannerTop, "DoorSidePill", 74, 20, Theme.Colors.bg)
	doorSidePill.LayoutOrder = 5
	doorSidePill.Font = Theme.Font.mono
	doorSidePill.TextSize = Theme.TextSize.caption
	doorSidePill.Text = "DOORS: L"

	local routeStripRow = Instance.new("Frame")
	routeStripRow.Name = "RouteStripRow"
	routeStripRow.Position = UDim2.fromOffset(0, 27)
	routeStripRow.Size = UDim2.new(1, 0, 0, 9)
	routeStripRow.BackgroundTransparency = 1
	routeStripRow.Parent = routeBanner

	local startStationLbl =
		Components.label(routeStripRow, "StartStop", "West", UDim2.fromOffset(84, 10), UDim2.fromOffset(0, 0))
	startStationLbl.Font = Theme.Font.medium
	startStationLbl.TextSize = 10
	startStationLbl.TextColor3 = Theme.Colors.textMuted
	startStationLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local routeTrack = Instance.new("Frame")
	routeTrack.Name = "RouteTrack"
	routeTrack.Position = UDim2.fromOffset(90, 3)
	routeTrack.Size = UDim2.new(1, -180, 0, 4)
	routeTrack.BackgroundColor3 = Theme.Colors.bgAlt
	routeTrack.BorderSizePixel = 0
	Theme.applyCorner(routeTrack, Theme.Radius.pill)
	routeTrack.Parent = routeStripRow

	local routeProgressFill = Instance.new("Frame")
	routeProgressFill.Name = "ProgressFill"
	routeProgressFill.Size = UDim2.fromScale(0, 1)
	routeProgressFill.BackgroundColor3 = TRAIN_ACCENTS.Commuter
	routeProgressFill.BorderSizePixel = 0
	Theme.applyCorner(routeProgressFill, Theme.Radius.pill)
	routeProgressFill.Parent = routeTrack

	local startDot = Instance.new("Frame")
	startDot.Name = "StartDot"
	startDot.AnchorPoint = Vector2.new(0.5, 0.5)
	startDot.Position = UDim2.fromScale(0, 0.5)
	startDot.Size = UDim2.fromOffset(7, 7)
	startDot.BackgroundColor3 = Theme.Colors.textMuted
	startDot.BorderSizePixel = 0
	Theme.applyCorner(startDot, Theme.Radius.pill)
	startDot.Parent = routeTrack

	local endDot = Instance.new("Frame")
	endDot.Name = "EndDot"
	endDot.AnchorPoint = Vector2.new(0.5, 0.5)
	endDot.Position = UDim2.fromScale(1, 0.5)
	endDot.Size = UDim2.fromOffset(7, 7)
	endDot.BackgroundColor3 = TRAIN_ACCENTS.Commuter
	endDot.BorderSizePixel = 0
	Theme.applyCorner(endDot, Theme.Radius.pill)
	endDot.Parent = routeTrack

	local routeTrainDot = Instance.new("Frame")
	routeTrainDot.Name = "TrainMarker"
	routeTrainDot.AnchorPoint = Vector2.new(0.5, 0.5)
	routeTrainDot.Position = UDim2.fromScale(0, 0.5)
	routeTrainDot.Size = UDim2.fromOffset(10, 10)
	routeTrainDot.BackgroundColor3 = Theme.Colors.overlayHigh
	routeTrainDot.BorderSizePixel = 0
	routeTrainDot.ZIndex = 2
	Theme.applyCorner(routeTrainDot, Theme.Radius.pill)
	Theme.applyStroke(routeTrainDot, Theme.Colors.text, Theme.Stroke.hairline)
	routeTrainDot.Parent = routeTrack

	local endStationLbl =
		Components.label(routeStripRow, "EndStop", "East", UDim2.fromOffset(84, 10), UDim2.new(1, -84, 0, 0))
	endStationLbl.Font = Theme.Font.bold
	endStationLbl.TextSize = 10
	endStationLbl.TextColor3 = TRAIN_ACCENTS.Commuter
	endStationLbl.TextXAlignment = Enum.TextXAlignment.Right
	endStationLbl.TextTruncate = Enum.TextTruncate.AtEnd

	----------------------------------------------------------------------
	-- 1b. Slim Driver Cab Console (docked flush at bottom edge)
	----------------------------------------------------------------------
	local driverPanel = Components.panel(
		cityHud,
		"RailDriverHud",
		UDim2.new(1, -Theme.Space.xl, 0, 104),
		UDim2.new(0.5, 0, 1, -8),
		true,
		true
	)
	driverPanel.AnchorPoint = Vector2.new(0.5, 1)
	driverPanel.BackgroundTransparency = 0.24
	driverPanel.ZIndex = 30
	driverPanel.Visible = false
	applyGlassSheen(driverPanel)
	Theme.applyPadding(driverPanel, 6)
	local driverBounds = driverPanel:FindFirstChildOfClass("UISizeConstraint")
	if driverBounds then
		driverBounds.MaxSize = Vector2.new(840, 104)
	end

	local driverStripe = addTopStripe(driverPanel, "LiveryStripe", TRAIN_ACCENTS.Commuter, 2)

	local topRow = Instance.new("Frame")
	topRow.Name = "TelemetryRow"
	topRow.Position = UDim2.fromOffset(0, 5)
	topRow.Size = UDim2.new(1, 0, 0, 38)
	topRow.BackgroundTransparency = 1
	topRow.Parent = driverPanel

	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, Theme.Space.xs)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topRow

	-- Speedometer block
	local speedBox = Instance.new("Frame")
	speedBox.Name = "SpeedBox"
	speedBox.Size = UDim2.fromOffset(172, 38)
	speedBox.BackgroundColor3 = Theme.Colors.bg
	speedBox.BackgroundTransparency = 0.16
	speedBox.LayoutOrder = 1
	Theme.applyCorner(speedBox, Theme.Radius.sm)
	Theme.applyStroke(speedBox, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(speedBox, 4)
	speedBox.Parent = topRow

	local speedText = Components.label(speedBox, "SpeedText", "00", UDim2.fromOffset(48, 22), UDim2.fromOffset(2, 0))
	speedText.Font = Theme.Font.mono
	speedText.TextSize = 20

	local speedUnit = Components.label(speedBox, "SpeedUnit", "km/h", UDim2.fromOffset(38, 16), UDim2.fromOffset(50, 4))
	speedUnit.Font = Theme.Font.mono
	speedUnit.TextSize = Theme.TextSize.caption
	speedUnit.TextColor3 = Theme.Colors.textDim

	local limitText =
		Components.label(speedBox, "LimitText", "LIM 64", UDim2.fromOffset(68, 16), UDim2.new(1, -70, 0, 4))
	limitText.Font = Theme.Font.mono
	limitText.TextSize = Theme.TextSize.caption
	limitText.TextColor3 = Theme.Colors.textMuted
	limitText.TextXAlignment = Enum.TextXAlignment.Right

	local speedBar = Components.progressBar(speedBox, "SpeedBar", 0, TRAIN_ACCENTS.Commuter)
	speedBar.Position = UDim2.fromOffset(2, 23)
	speedBar.Size = UDim2.new(1, -4, 0, 5)
	local speedFill = speedBar:FindFirstChild("Fill") :: Frame?

	-- Master Controller cluster (Notch badge + Reverser + ATS + 12-step Mascon pips)
	local notchCluster = Instance.new("Frame")
	notchCluster.Name = "NotchCluster"
	notchCluster.Size = UDim2.fromOffset(178, 38)
	notchCluster.BackgroundColor3 = Theme.Colors.bg
	notchCluster.BackgroundTransparency = 0.16
	notchCluster.LayoutOrder = 2
	Theme.applyCorner(notchCluster, Theme.Radius.sm)
	Theme.applyStroke(notchCluster, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(notchCluster, 4)
	notchCluster.Parent = topRow

	local notchPill = makePill(notchCluster, "NotchPill", 52, 18, Theme.Colors.bgAlt)
	notchPill.Position = UDim2.fromOffset(0, 0)
	notchPill.Font = Theme.Font.mono
	notchPill.TextSize = Theme.TextSize.xs
	notchPill.Text = "N"

	local revPill = makePill(notchCluster, "ReverserPill", 52, 18, Theme.Colors.bgAlt)
	revPill.Position = UDim2.fromOffset(56, 0)
	revPill.Font = Theme.Font.mono
	revPill.TextSize = Theme.TextSize.caption
	revPill.Text = "FWD"

	local atsBadge = makePill(notchCluster, "AtsBadge", 56, 18, Theme.Colors.bgAlt)
	atsBadge.Position = UDim2.fromOffset(112, 0)
	atsBadge.Font = Theme.Font.mono
	atsBadge.TextSize = Theme.TextSize.caption
	atsBadge.TextColor3 = Theme.Colors.textMuted
	atsBadge.Text = "STD"

	local masconPips = Instance.new("Frame")
	masconPips.Name = "MasconPips"
	masconPips.Position = UDim2.fromOffset(0, 22)
	masconPips.Size = UDim2.new(1, 0, 0, 7)
	masconPips.BackgroundTransparency = 1
	masconPips.Parent = notchCluster

	local pipLayout = Instance.new("UIListLayout")
	pipLayout.FillDirection = Enum.FillDirection.Horizontal
	pipLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pipLayout.Padding = UDim.new(0, 2)
	pipLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pipLayout.Parent = masconPips

	local pipSteps: { { notch: number, frame: Frame } } = {}
	for pipIdx, stepNotch in { -7, -6, -5, -4, -3, -2, -1, 0, 1, 2, 3, 4 } do
		local pip = Instance.new("Frame")
		pip.Name = "Pip_" .. tostring(stepNotch)
		pip.LayoutOrder = pipIdx
		pip.Size = UDim2.new(1 / 12, -2, 1, 0)
		pip.BackgroundColor3 = Theme.Colors.surfaceInset
		pip.BorderSizePixel = 0
		Theme.applyCorner(pip, Theme.Radius.pill)
		pip.Parent = masconPips
		table.insert(pipSteps, { notch = stepNotch, frame = pip })
	end

	-- Precision Stop Position Gauge (inline in topRow when approaching berth)
	local stopGaugeRow = Instance.new("Frame")
	stopGaugeRow.Name = "StopGaugeRow"
	stopGaugeRow.LayoutOrder = 3
	stopGaugeRow.Size = UDim2.new(1, -362, 0, 32)
	stopGaugeRow.BackgroundColor3 = Theme.Colors.bg
	stopGaugeRow.BackgroundTransparency = 0.25
	stopGaugeRow.Visible = false
	Theme.applyCorner(stopGaugeRow, Theme.Radius.sm)
	Theme.applyStroke(stopGaugeRow, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(stopGaugeRow, 4)
	stopGaugeRow.Parent = topRow

	local stopPrefix = Components.label(stopGaugeRow, "StopPrefix", "STOP", UDim2.fromOffset(38, 22), UDim2.new())
	stopPrefix.Font = Theme.Font.mono
	stopPrefix.TextSize = Theme.TextSize.caption
	stopPrefix.TextColor3 = Theme.Colors.textDim

	local stopTrack = Instance.new("Frame")
	stopTrack.Name = "StopTrack"
	stopTrack.Position = UDim2.fromOffset(40, 8)
	stopTrack.Size = UDim2.new(1, -100, 0, 8)
	stopTrack.BackgroundColor3 = Theme.Colors.surfaceInset
	stopTrack.BorderSizePixel = 0
	Theme.applyCorner(stopTrack, Theme.Radius.pill)
	stopTrack.Parent = stopGaugeRow

	local stopZoneBand = Instance.new("Frame")
	stopZoneBand.Name = "TargetBand"
	stopZoneBand.AnchorPoint = Vector2.new(0.5, 0.5)
	stopZoneBand.Position = UDim2.fromScale(40 / 60, 0.5)
	stopZoneBand.Size = UDim2.fromOffset(22, 8)
	stopZoneBand.BackgroundColor3 = Theme.Colors.overlayHigh
	stopZoneBand.BackgroundTransparency = 0.55
	stopZoneBand.BorderSizePixel = 0
	Theme.applyCorner(stopZoneBand, Theme.Radius.pill)
	stopZoneBand.Parent = stopTrack

	local stopTarget = Instance.new("Frame")
	stopTarget.Name = "TargetTick"
	stopTarget.AnchorPoint = Vector2.new(0.5, 0.5)
	stopTarget.Position = UDim2.fromScale(40 / 60, 0.5)
	stopTarget.Size = UDim2.fromOffset(3, 14)
	stopTarget.BackgroundColor3 = Theme.Colors.success
	stopTarget.BorderSizePixel = 0
	stopTarget.Parent = stopTrack

	local stopMarker = Instance.new("Frame")
	stopMarker.Name = "NoseMarker"
	stopMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	stopMarker.Position = UDim2.fromScale(0, 0.5)
	stopMarker.Size = UDim2.fromOffset(10, 12)
	stopMarker.BackgroundColor3 = Theme.Colors.accent
	stopMarker.BorderSizePixel = 0
	Theme.applyCorner(stopMarker, Theme.Radius.sm)
	Theme.applyStroke(stopMarker, Theme.Colors.text, Theme.Stroke.hairline)
	stopMarker.Parent = stopTrack

	local stopDistText =
		Components.label(stopGaugeRow, "StopDist", "0.0m", UDim2.fromOffset(56, 22), UDim2.new(1, -56, 0, 0))
	stopDistText.Font = Theme.Font.mono
	stopDistText.TextSize = Theme.TextSize.xs
	stopDistText.TextXAlignment = Enum.TextXAlignment.Right

	local function bindCenteredScroll(scroll: ScrollingFrame, layout: UIListLayout, container: GuiObject?)
		local function syncAlign()
			local winW = scroll.AbsoluteWindowSize.X
			local contentW = layout.AbsoluteContentSize.X
			local fit = winW > 0 and contentW > 0 and contentW <= winW
			layout.HorizontalAlignment = if fit then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
		end
		scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(syncAlign)
		layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(syncAlign)
		if container then
			container:GetPropertyChangedSignal("Visible"):Connect(syncAlign)
		end
		syncAlign()
	end

	-- Bottom Action Row (scrollable horizontally so narrow screens never clip)
	local actionScroll = Components.scrollArea(driverPanel, "Actions", UDim2.new(1, 0, 0, 46))
	actionScroll.Position = UDim2.fromOffset(0, 46)
	actionScroll.ScrollingDirection = Enum.ScrollingDirection.X
	actionScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	actionScroll.ScrollBarThickness = 2

	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	actionLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionLayout.Padding = UDim.new(0, Theme.Space.xs)
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Parent = actionScroll
	bindCenteredScroll(actionScroll, actionLayout, driverPanel)

	local brakeBtn = Components.button(actionScroll, "Brake", "Notch -", UDim2.fromOffset(70, 44))
	brakeBtn.LayoutOrder = 1
	local coastBtn = Components.button(actionScroll, "Coast", "N (Coast)", UDim2.fromOffset(74, 44))
	coastBtn.LayoutOrder = 2
	local throttleBtn = Components.button(actionScroll, "Throttle", "Notch +", UDim2.fromOffset(74, 44), "primary")
	throttleBtn.LayoutOrder = 3
	local eStopBtn = Components.button(actionScroll, "EStop", "EB", UDim2.fromOffset(48, 44))
	eStopBtn.LayoutOrder = 4
	eStopBtn.TextColor3 = Theme.Colors.overlayAlert
	setStrokeTint(eStopBtn, Theme.Colors.overlayAlert)
	local invertBtn = Components.button(actionScroll, "MasconMode", "Std", UDim2.fromOffset(52, 44))
	invertBtn.LayoutOrder = 5
	local revBtn = Components.button(actionScroll, "Reverser", "Rev: FWD", UDim2.fromOffset(76, 44))
	revBtn.LayoutOrder = 6

	local sep1 = Components.separator(actionScroll, 7)
	sep1.Parent = actionScroll

	local doorsBtn = Components.button(actionScroll, "Doors", "Doors: Open", UDim2.fromOffset(96, 44))
	doorsBtn.LayoutOrder = 8
	local hornBtn = Components.button(actionScroll, "Horn", "Horn (H)", UDim2.fromOffset(68, 44))
	hornBtn.LayoutOrder = 9
	local lightsBtn = Components.button(actionScroll, "Lights", "Lights (L)", UDim2.fromOffset(78, 44))
	lightsBtn.LayoutOrder = 10
	local switchBtn = Components.button(actionScroll, "Switch", "Switch: Str (Q)", UDim2.fromOffset(102, 44))
	switchBtn.LayoutOrder = 11
	switchBtn.Visible = false
	local viewBtn = Components.button(actionScroll, "View", "View: Cab", UDim2.fromOffset(88, 44))
	viewBtn.LayoutOrder = 12
	local exitBtn = Components.button(actionScroll, "Exit", "Exit (F)", UDim2.fromOffset(68, 44))
	exitBtn.LayoutOrder = 13
	exitBtn.TextColor3 = Theme.Colors.danger
	setStrokeTint(exitBtn, Theme.Colors.danger)

	revBtn.Activated:Connect(cb.onCycleReverser)
	coastBtn.Activated:Connect(cb.onCoastNeutral)
	invertBtn.Activated:Connect(cb.onToggleMasconInvert)
	brakeBtn.MouseButton1Down:Connect(cb.onBrakeHoldStart)
	brakeBtn.MouseButton1Up:Connect(cb.onBrakeHoldEnd)
	brakeBtn.MouseLeave:Connect(cb.onBrakeHoldEnd)
	brakeBtn.Activated:Connect(cb.onBrakeStep)

	throttleBtn.MouseButton1Down:Connect(cb.onThrottleHoldStart)
	throttleBtn.MouseButton1Up:Connect(cb.onThrottleHoldEnd)
	throttleBtn.MouseLeave:Connect(cb.onThrottleHoldEnd)
	throttleBtn.Activated:Connect(cb.onThrottleStep)

	eStopBtn.Activated:Connect(cb.onEmergencyStop)
	doorsBtn.Activated:Connect(cb.onToggleDoors)
	hornBtn.Activated:Connect(cb.onHorn)
	lightsBtn.Activated:Connect(cb.onToggleLights)
	switchBtn.Activated:Connect(cb.onToggleJunction)
	viewBtn.Activated:Connect(cb.onToggleView)
	exitBtn.Activated:Connect(cb.onExitTrain)

	----------------------------------------------------------------------
	-- 2. Citizen Boarding Prompt & Compact Passenger Bar
	----------------------------------------------------------------------
	local boardBtn =
		Components.button(cityHud, "DriveTrainPromptBtn", "Drive Train", UDim2.fromOffset(196, 48), "primary")
	boardBtn.AnchorPoint = Vector2.new(0.5, 1)
	boardBtn.Position = UDim2.new(0.5, 0, 1, -76)
	boardBtn.Visible = false
	boardBtn.ZIndex = 32
	applyGlassSheen(boardBtn)
	setStrokeTint(boardBtn, Theme.Colors.focus)
	boardBtn.Activated:Connect(cb.onBoardTrain)

	local passengerPanel = Components.panel(
		cityHud,
		"RailPassengerHud",
		UDim2.new(1, -Theme.Space.xl, 0, 58),
		UDim2.new(0.5, 0, 1, -10),
		true,
		true
	)
	passengerPanel.AnchorPoint = Vector2.new(0.5, 1)
	passengerPanel.BackgroundTransparency = 0.24
	passengerPanel.ZIndex = 30
	passengerPanel.Visible = false
	applyGlassSheen(passengerPanel)
	Theme.applyPadding(passengerPanel, 6)
	local passBounds = passengerPanel:FindFirstChildOfClass("UISizeConstraint")
	if passBounds then
		passBounds.MaxSize = Vector2.new(580, 58)
	end

	addTopStripe(passengerPanel, "AccentStripe", Theme.Colors.accent, 2)

	local passRow = Instance.new("Frame")
	passRow.Position = UDim2.fromOffset(0, 3)
	passRow.Size = UDim2.new(1, 0, 1, -3)
	passRow.BackgroundTransparency = 1
	passRow.Parent = passengerPanel
	local passLayout = Instance.new("UIListLayout")
	passLayout.FillDirection = Enum.FillDirection.Horizontal
	passLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	passLayout.Padding = UDim.new(0, Theme.Space.sm)
	passLayout.SortOrder = Enum.SortOrder.LayoutOrder
	passLayout.Parent = passRow

	local passInfo = Components.label(passRow, "Info", "Express Shuttle", UDim2.new(1, -264, 0, 40), UDim2.new())
	passInfo.LayoutOrder = 1
	passInfo.TextSize = Theme.TextSize.sm
	passInfo.TextTruncate = Enum.TextTruncate.AtEnd

	local passDoorBadge = makePill(passRow, "DoorsBadge", 78, 30, Theme.Colors.bg)
	passDoorBadge.LayoutOrder = 2
	passDoorBadge.Font = Theme.Font.mono
	passDoorBadge.Text = "OPEN"

	local passViewBtn = Components.button(passRow, "View", "View", UDim2.fromOffset(82, 44))
	passViewBtn.LayoutOrder = 3
	passViewBtn.Activated:Connect(cb.onToggleView)

	local passExitBtn = Components.button(passRow, "Exit", "Exit (F)", UDim2.fromOffset(78, 44))
	passExitBtn.LayoutOrder = 4
	passExitBtn.TextColor3 = Theme.Colors.danger
	setStrokeTint(passExitBtn, Theme.Colors.danger)
	passExitBtn.Activated:Connect(cb.onExitTrain)

	----------------------------------------------------------------------
	-- 3. Track Placement Helper Strip (Manager mode while rail tool active)
	----------------------------------------------------------------------
	local placeBar = Components.panel(
		cityHud,
		"RailPlacementBar",
		UDim2.new(1, -Theme.Space.xl, 0, 60),
		UDim2.new(0.5, 0, 1, -86),
		true,
		true
	)
	placeBar.AnchorPoint = Vector2.new(0.5, 1)
	placeBar.BackgroundTransparency = 0.22
	placeBar.ZIndex = 24
	placeBar.Visible = false
	applyGlassSheen(placeBar)
	Theme.applyPadding(placeBar, Theme.Space.xs)
	local placeBounds = placeBar:FindFirstChildOfClass("UISizeConstraint")
	if placeBounds then
		placeBounds.MaxSize = Vector2.new(760, 60)
	end

	addTopStripe(placeBar, "AccentStripe", Theme.Colors.accent, 2)

	local placeScroll = Components.scrollArea(placeBar, "Scroll", UDim2.new(1, 0, 1, -4))
	placeScroll.Position = UDim2.fromOffset(0, 4)
	placeScroll.ScrollingDirection = Enum.ScrollingDirection.X
	placeScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	placeScroll.ScrollBarThickness = 2
	local placeLayout = Instance.new("UIListLayout")
	placeLayout.FillDirection = Enum.FillDirection.Horizontal
	placeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	placeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	placeLayout.Padding = UDim.new(0, Theme.Space.xs)
	placeLayout.SortOrder = Enum.SortOrder.LayoutOrder
	placeLayout.Parent = placeScroll
	bindCenteredScroll(placeScroll, placeLayout, placeBar)

	local pieceTitle = Components.label(placeScroll, "Piece", "Rail Track", UDim2.fromOffset(112, 36), UDim2.new())
	pieceTitle.LayoutOrder = 1
	pieceTitle.Font = Theme.Font.bold
	pieceTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local rotPill = makePill(placeScroll, "RotPill", 48, 32, Theme.Colors.bg)
	rotPill.LayoutOrder = 2
	rotPill.Font = Theme.Font.mono
	rotPill.Text = "0°"

	local elevPill = makePill(placeScroll, "ElevPill", 86, 32, Theme.Colors.bg)
	elevPill.LayoutOrder = 3
	elevPill.Text = "Ground"

	local statusPill = makePill(placeScroll, "StatusPill", 80, 32, Theme.Colors.accentSoft)
	statusPill.LayoutOrder = 4
	statusPill.Font = Theme.Font.mono
	statusPill.Text = "READY"

	local rotBtn = Components.button(placeScroll, "Rotate", "Rotate", UDim2.fromOffset(66, 44))
	rotBtn.LayoutOrder = 5
	rotBtn.Activated:Connect(cb.onRotateRail)

	local elevDownBtn = Components.button(placeScroll, "ElevDown", "Height -", UDim2.fromOffset(72, 44))
	elevDownBtn.LayoutOrder = 6
	elevDownBtn.Activated:Connect(function()
		cb.onElevStep(-1)
	end)

	local elevUpBtn = Components.button(placeScroll, "ElevUp", "Height +", UDim2.fromOffset(72, 44))
	elevUpBtn.LayoutOrder = 7
	elevUpBtn.Activated:Connect(function()
		cb.onElevStep(1)
	end)

	local linesToggleBtn = Components.button(placeScroll, "Lines", "Lines", UDim2.fromOffset(58, 44))
	linesToggleBtn.LayoutOrder = 8
	linesToggleBtn.Activated:Connect(cb.onToggleLinesDrawer)

	local touchCancelBtn = Components.button(placeScroll, "TouchCancel", "Cancel", UDim2.fromOffset(66, 44))
	touchCancelBtn.LayoutOrder = 9
	touchCancelBtn.TextColor3 = Theme.Colors.danger
	touchCancelBtn.Visible = false
	touchCancelBtn.Activated:Connect(cb.onCancelRailTouch)

	local touchConfirmBtn = Components.button(placeScroll, "TouchConfirm", "Build", UDim2.fromOffset(72, 44), "primary")
	touchConfirmBtn.LayoutOrder = 10
	touchConfirmBtn.Visible = false
	touchConfirmBtn.Activated:Connect(cb.onConfirmRailTouch)

	local currentPlaceBottomOffset = -86

	----------------------------------------------------------------------
	-- 4. Rail Lines & Spawn Drawer (Top-right, safe inside CoreUISafeInsets)
	----------------------------------------------------------------------
	local drawer = Components.panel(
		cityHud,
		"RailLinesDrawer",
		UDim2.fromOffset(372, 460),
		UDim2.new(1, -Theme.Space.md, 0, Theme.Layout.topBarHeight + Theme.Space.md),
		true,
		true
	)
	drawer.AnchorPoint = Vector2.new(1, 0)
	drawer.BackgroundTransparency = 0.16
	drawer.ZIndex = 36
	drawer.Visible = false
	applyGlassSheen(drawer)
	Theme.applyPadding(drawer, Theme.Space.sm)

	local drawerStripe = addTopStripe(drawer, "LiveryStripe", TRAIN_ACCENTS.Commuter, 3)

	local drawerBounds = drawer:FindFirstChildOfClass("UISizeConstraint")
	local function updateDrawerBounds()
		if not drawerBounds then
			return
		end
		local bounds = if cityHud:IsA("ScreenGui") then cityHud.AbsoluteSize else Vector2.new(372, 720)
		local topY = Theme.Layout.topBarHeight + Theme.Space.md
		local maxW = math.max(1, bounds.X - Theme.Space.lg)
		local maxH = math.max(1, bounds.Y - topY - Theme.Layout.toolbarHeight - Theme.Space.md)
		drawerBounds.MaxSize = Vector2.new(math.min(372, maxW), maxH)
	end
	updateDrawerBounds()
	if cityHud:IsA("ScreenGui") then
		cityHud:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateDrawerBounds)
	end

	local drawerHeader = Instance.new("Frame")
	drawerHeader.Position = UDim2.fromOffset(0, 5)
	drawerHeader.Size = UDim2.new(1, 0, 0, 44)
	drawerHeader.BackgroundTransparency = 1
	drawerHeader.Parent = drawer

	local drawerTitle =
		Components.label(drawerHeader, "Title", "Rail Lines & Fleet", UDim2.new(1, -96, 1, 0), UDim2.new())
	drawerTitle.Font = Theme.Font.bold
	drawerTitle.TextSize = Theme.TextSize.md

	local refreshDrawerBtn = Components.button(drawerHeader, "Refresh", "↻", UDim2.fromOffset(44, 44))
	refreshDrawerBtn.Position = UDim2.new(1, -92, 0, 0)
	refreshDrawerBtn.Activated:Connect(cb.onRefreshOverview)

	local closeDrawerBtn = Components.button(drawerHeader, "Close", "×", UDim2.fromOffset(44, 44))
	closeDrawerBtn.Position = UDim2.new(1, -44, 0, 0)
	closeDrawerBtn.Activated:Connect(cb.onToggleLinesDrawer)

	local fleetBar = Instance.new("Frame")
	fleetBar.Name = "FleetBar"
	fleetBar.Position = UDim2.fromOffset(0, 52)
	fleetBar.Size = UDim2.new(1, 0, 0, 50)
	fleetBar.BackgroundColor3 = Theme.Colors.bg
	fleetBar.BackgroundTransparency = 0.16
	Theme.applyCorner(fleetBar, Theme.Radius.sm)
	Theme.applyStroke(fleetBar, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(fleetBar, 3)
	fleetBar.Parent = drawer

	local fleetLabel =
		Components.label(fleetBar, "Cap", "Trains: 0 / 2", UDim2.new(1, -184, 1, 0), UDim2.fromOffset(6, 0))
	fleetLabel.Font = Theme.Font.mono
	fleetLabel.TextSize = Theme.TextSize.xs

	local spawnBtn = Components.button(fleetBar, "Spawn", "Spawn Train", UDim2.fromOffset(98, 44), "primary")
	spawnBtn.Position = UDim2.new(1, -178, 0, 0)
	spawnBtn.TextSize = Theme.TextSize.xs
	spawnBtn.Activated:Connect(cb.onSpawnTrain)

	local despawnBtn = Components.button(fleetBar, "Despawn", "Despawn", UDim2.fromOffset(76, 44))
	despawnBtn.Position = UDim2.new(1, -76, 0, 0)
	despawnBtn.TextSize = Theme.TextSize.xs
	despawnBtn.Activated:Connect(cb.onDespawnTrains)

	local drawerScroll = Components.scrollArea(drawer, "BodyScroll", UDim2.new(1, 0, 1, -108))
	drawerScroll.Position = UDim2.fromOffset(0, 106)
	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.FillDirection = Enum.FillDirection.Vertical
	scrollLayout.Padding = UDim.new(0, Theme.Space.xs)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = drawerScroll

	local updateSelector = buildFleetSelector(drawerScroll, cb.onSelectTrainModel)

	local consistRow = Instance.new("Frame")
	consistRow.Name = "ConsistLengthRow"
	consistRow.LayoutOrder = -38
	consistRow.Size = UDim2.new(1, -8, 0, 44)
	consistRow.BackgroundTransparency = 1
	consistRow.Parent = drawerScroll

	local car2Btn = Components.button(consistRow, "Cars2", "2 Cars", UDim2.new(0.333, -3, 0, 44), "primary")
	car2Btn.Position = UDim2.new(0, 0, 0, 0)
	car2Btn.Font = Theme.Font.mono
	car2Btn.TextSize = Theme.TextSize.xs
	car2Btn.Activated:Connect(function()
		cb.onSelectCarCount(2)
	end)

	local car3Btn = Components.button(consistRow, "Cars3", "3 Cars", UDim2.new(0.333, -3, 0, 44))
	car3Btn.Position = UDim2.new(0.333, 2, 0, 0)
	car3Btn.Font = Theme.Font.mono
	car3Btn.TextSize = Theme.TextSize.xs
	car3Btn.Activated:Connect(function()
		cb.onSelectCarCount(3)
	end)

	local car4Btn = Components.button(consistRow, "Cars4", "4 Cars", UDim2.new(0.333, -3, 0, 44))
	car4Btn.Position = UDim2.new(0.667, 3, 0, 0)
	car4Btn.Font = Theme.Font.mono
	car4Btn.TextSize = Theme.TextSize.xs
	car4Btn.Activated:Connect(function()
		cb.onSelectCarCount(4)
	end)

	local feedbackLbl = Components.label(drawerScroll, "Feedback", "", UDim2.new(1, -8, 0, 22))
	feedbackLbl.LayoutOrder = -37
	feedbackLbl.TextSize = Theme.TextSize.xs
	feedbackLbl.TextColor3 = Theme.Colors.textDim
	feedbackLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local selectedStops: { [string]: { x: number, z: number } } = {}
	local selectedOrder: { string } = {}
	local drawerItems: { Instance } = {}

	local function clearDrawerItems()
		for _, item in drawerItems do
			item:Destroy()
		end
		table.clear(drawerItems)
	end

	local function stopKey(x: number, z: number): string
		return string.format("%d,%d", x, z)
	end

	----------------------------------------------------------------------
	-- Public update API
	----------------------------------------------------------------------
	local handle: RailHudHandle = {
		updateDriver = function(st: DriverState)
			driverPanel.Visible = st.visible
			routeBanner.Visible = st.visible
			if not st.visible then
				return
			end
			local model = if st.trainModelId then RailModelRules.getTrainModel(st.trainModelId) else nil
			local accent = if model
				then Color3.fromRGB(model.stripePrimary[1], model.stripePrimary[2], model.stripePrimary[3])
				else accentForTrainType(st.trainType)
			bannerStripe.BackgroundColor3 = accent
			driverStripe.BackgroundColor3 = accent
			routeProgressFill.BackgroundColor3 = accent
			endDot.BackgroundColor3 = accent
			endStationLbl.TextColor3 = accent
			typePill.TextColor3 = accent
			setStrokeTint(typePill, accent)

			speedText.Text = string.format("%02d", st.kmh)
			limitText.Text = string.format("LIM %d", st.limitKmh)
			if speedFill then
				speedFill.Size = UDim2.fromScale(math.clamp(st.speedRatio, 0, 1), 1)
				speedFill.BackgroundColor3 = if st.atpActive
					then Theme.Colors.danger
					elseif st.speedRatio > 0.9 then Theme.Colors.warning
					else accent
			end
			local isEB = st.emergencyLatched or st.notchLabel == "EB"
			local isPower = st.notchValue > 0 and not isEB
			local isBrake = st.notchValue < 0 and not isEB
			local notchColor = if isEB
				then Theme.Colors.overlayAlert
				elseif isBrake then Theme.Colors.overlayMid
				elseif isPower then Theme.Colors.overlayHigh
				else Theme.Colors.bgAlt
			notchPill.Text = if isEB then "EB" else st.notchLabel
			notchPill.BackgroundColor3 = notchColor
			setStrokeTint(notchPill, if isEB or isBrake or isPower then notchColor else Theme.Colors.stroke)
			for _, step in pipSteps do
				local active = false
				local pipColor = Theme.Colors.surfaceInset
				if isEB then
					if step.notch < 0 then
						active = true
						pipColor = Theme.Colors.overlayAlert
					end
				elseif isBrake then
					if step.notch < 0 and step.notch >= st.notchValue then
						active = true
						pipColor = Theme.Colors.overlayMid
					end
				elseif isPower then
					if step.notch > 0 and step.notch <= st.notchValue then
						active = true
						pipColor = Theme.Colors.overlayHigh
					end
				elseif step.notch == 0 then
					active = true
					pipColor = Theme.Colors.text
				end
				step.frame.BackgroundColor3 = pipColor
				step.frame.BackgroundTransparency = if active then 0 else 0.45
			end
			revPill.Text = st.reverserLabel
			revBtn.Text = "Rev: " .. st.reverserLabel
			if st.atpActive then
				atsBadge.Text = "ATS"
				atsBadge.BackgroundColor3 = Theme.Colors.danger
				atsBadge.TextColor3 = Theme.Colors.text
				setStrokeTint(atsBadge, Theme.Colors.danger)
			else
				atsBadge.Text = if st.masconInverted then "INV" else "STD"
				atsBadge.BackgroundColor3 = Theme.Colors.bgAlt
				atsBadge.TextColor3 = Theme.Colors.textMuted
				setStrokeTint(atsBadge, Theme.Colors.stroke)
			end
			invertBtn.Text = if st.masconInverted then "Inv" else "Std"
			Components.setSelected(invertBtn, st.masconInverted)
			if st.deadmanWarn then
				signalPill.Text = "! VIGILANCE"
				signalPill.BackgroundColor3 = Theme.Colors.danger
			elseif st.signalAspect == "RED" or st.signalAspect == "STOP" then
				signalPill.Text = if st.atpActive then "■ STOP·ATS" else "■ STOP"
				signalPill.BackgroundColor3 = Theme.Colors.overlayAlert
			elseif st.signalAspect == "YELLOW" or st.signalAspect == "CAUTION" then
				signalPill.Text = if st.atpActive then "▲ CAUT·ATS" else "▲ CAUTION"
				signalPill.BackgroundColor3 = Theme.Colors.overlayMid
			elseif st.signalAspect == "REDUCED" then
				signalPill.Text = if st.atpActive then "◆ RED·ATS" else "◆ REDUCED"
				signalPill.BackgroundColor3 = Theme.Colors.accent
			else
				signalPill.Text = "● CLEAR"
				signalPill.BackgroundColor3 = Theme.Colors.overlayHigh
			end
			setStrokeTint(signalPill, signalPill.BackgroundColor3)
			stationInfo.Text = if st.stopStatus ~= ""
				then st.stopStatus
				else string.format("Next: %s · %.0fm", st.nextStation, st.nextDistance)
			berthPill.Visible = st.atBerth
			berthPill.Text = if st.stopGrade == "Perfect" then "✓ PERFECT" else "✓ BERTH"
			berthPill.BackgroundColor3 = if st.stopGrade == "Perfect"
				then Theme.Colors.overlayHigh
				else Theme.Colors.success

			local showStopGauge = st.nextDistance <= 40 or (st.stopGrade ~= "" and st.stopGrade ~= "Away")
			stopGaugeRow.Visible = showStopGauge
			if showStopGauge then
				local gaugeOff = if st.kmh == 0 and st.stopGrade ~= "" then st.stopOffset else -st.nextDistance
				local alpha = math.clamp((40 + gaugeOff) / 60, 0, 1)
				stopMarker.Position = UDim2.fromScale(alpha, 0.5)
				stopMarker.BackgroundColor3 = if st.stopGrade == "Perfect"
					then Theme.Colors.overlayHigh
					elseif st.stopGrade == "Overshot" then Theme.Colors.overlayAlert
					else accent
				stopDistText.Text = string.format("%+.1fm", gaugeOff)
			end

			doorsBtn.Text = if st.doorsOpen
				then (if st.doorProgress < 0.95 then "Doors: Opening" else "Doors: Open")
				else (if st.doorProgress > 0.05 then "Doors: Closing" else "Doors: Shut")
			Components.setSelected(doorsBtn, st.doorsOpen)
			lightsBtn.Text = if st.lightsOn then "Lights: On" else "Lights: Off"
			Components.setSelected(lightsBtn, st.lightsOn)
			switchBtn.Visible = st.junctionAhead
			switchBtn.Text = "Switch: " .. st.junctionBranch .. " (Q)"
			Components.setSelected(switchBtn, st.junctionBranch == "Branch")
			typePill.Text = if st.trainModelId
				then string.split(st.trainModelId, "_")[1]
				else (RailModelRules.DISPLAY_NAMES[st.trainType] or st.trainType)
			startStationLbl.Text = st.startLabel
			endStationLbl.Text = st.endLabel
			local clampedProgress = math.clamp(st.routeProgress, 0, 1)
			routeProgressFill.Size = UDim2.fromScale(clampedProgress, 1)
			routeTrainDot.Position = UDim2.fromScale(clampedProgress, 0.5)
			routeTrainDot.BackgroundColor3 = if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.text
			doorSidePill.Text = "DOORS: " .. string.sub(st.doorSide, 1, 1)
			doorSidePill.BackgroundColor3 = if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.bg
			setStrokeTint(doorSidePill, if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.stroke)
			viewBtn.Text = "View: " .. st.camMode
		end,

		updatePassenger = function(st: PassengerState)
			passengerPanel.Visible = st.visible
			if not st.visible then
				return
			end
			passInfo.Text = string.format("%s · Next: %s · Doors: %s", st.trainName, st.nextStation, st.doorSide)
			passDoorBadge.Text = if st.doorsOpen then "OPEN" else "SHUT"
			passDoorBadge.BackgroundColor3 = if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.bg
			setStrokeTint(passDoorBadge, if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.stroke)
			passViewBtn.Text = "View: " .. st.camMode
		end,

		updateBoardPrompt = function(st: BoardPromptState)
			boardBtn.Visible = st.visible
			if not st.visible then
				return
			end
			boardBtn.Active = not st.busy
			boardBtn.Text = if st.busy then "Boarding…" elseif st.hasDriver then "Board Train" else "Drive Train"
		end,

		updatePlacement = function(st: PlacementBarState)
			placeBar.Visible = st.active
			if not st.active then
				return
			end
			pieceTitle.Text = st.label
			rotPill.Text = string.format("%d°", st.heading)
			local isSeg = st.action == "Segment"
			elevPill.Visible = isSeg
			elevDownBtn.Visible = isSeg
			elevUpBtn.Visible = isSeg
			rotBtn.Visible = st.action ~= "SpawnTrain"
			rotPill.Visible = st.action ~= "SpawnTrain"
			elevPill.Text = if st.elevation == 0
				then "Ground"
				elseif st.elevation == 1 then "Elevated 1"
				else "Elevated 2"

			if not st.valid then
				statusPill.Text = "BLOCKED"
				statusPill.BackgroundColor3 = Theme.Colors.overlayAlert
			elseif st.isCrossing then
				statusPill.Text = "CROSSING"
				statusPill.BackgroundColor3 = Theme.Colors.overlayMid
			elseif st.isRamp then
				statusPill.Text = "RAMP"
				statusPill.BackgroundColor3 = Theme.Colors.accentSoft
			elseif st.snapped then
				statusPill.Text = "SNAPPED"
				statusPill.BackgroundColor3 = Theme.Colors.overlayHigh
			else
				statusPill.Text = "READY"
				statusPill.BackgroundColor3 = Theme.Colors.bg
			end
			setStrokeTint(statusPill, if st.valid then statusPill.BackgroundColor3 else Theme.Colors.overlayAlert)

			touchCancelBtn.Visible = st.touchDraft
			touchConfirmBtn.Visible = st.touchDraft

			local desiredOffset = if st.dockContextOpen then -242 else -86
			local cam = Workspace.CurrentCamera
			if cam and cam.ViewportSize.Y > 0 then
				local maxUp = -(cam.ViewportSize.Y - Theme.Layout.topBarHeight - 66)
				desiredOffset = math.max(desiredOffset, math.min(-86, maxUp))
			end
			if desiredOffset ~= currentPlaceBottomOffset then
				currentPlaceBottomOffset = desiredOffset
				local targetPos = UDim2.new(0.5, 0, 1, desiredOffset)
				TweenService:Create(placeBar, Theme.getTween("fast"), { Position = targetPos }):Play()
			end
		end,

		updateDrawer = function(st: DrawerState)
			drawer.Visible = st.open
			if not st.open then
				return
			end
			updateDrawerBounds()
			local model = if st.selectedModelId then RailModelRules.getTrainModel(st.selectedModelId) else nil
			drawerStripe.BackgroundColor3 = if model
				then Color3.fromRGB(model.stripePrimary[1], model.stripePrimary[2], model.stripePrimary[3])
				else accentForTrainType(st.selectedTrainType)
			fleetLabel.Text = string.format("Trains: %d / %d", st.activeTrains, st.maxTrains)
			updateSelector(st.selectedModelId, st.selectedTrainType)
			local cars = st.selectedCarCount or 2
			Components.setSelected(car2Btn, cars == 2)
			Components.setSelected(car3Btn, cars == 3)
			Components.setSelected(car4Btn, cars >= 4)
			Components.setEnabled(spawnBtn, st.activeTrains < st.maxTrains and not st.loading)
			Components.setEnabled(despawnBtn, st.activeTrains > 0 and not st.loading)
			if st.message and st.message ~= "" then
				feedbackLbl.Text = st.message
				feedbackLbl.TextColor3 = if st.isError then Theme.Colors.danger else Theme.Colors.success
			else
				feedbackLbl.Text = string.format("%d stations · %d lines", #st.stations, #st.lines)
				feedbackLbl.TextColor3 = Theme.Colors.textDim
			end

			clearDrawerItems()
			if st.loading then
				local loadingLbl =
					Components.label(drawerScroll, "Loading", "Loading rail network…", UDim2.new(1, 0, 0, 32))
				loadingLbl.LayoutOrder = 1
				table.insert(drawerItems, loadingLbl)
				return
			end

			local order = 0
			local stHeader =
				Components.label(drawerScroll, "StHeader", "Select 2+ Stations for New Line", UDim2.new(1, 0, 0, 22))
			order += 1
			stHeader.LayoutOrder = order
			stHeader.Font = Theme.Font.bold
			stHeader.TextSize = Theme.TextSize.xs
			stHeader.TextColor3 = Theme.Colors.textDim
			table.insert(drawerItems, stHeader)

			if #st.stations == 0 then
				local emptySt = Components.label(
					drawerScroll,
					"EmptyStations",
					"No stations yet. Place 2+ stations and connect them with track.",
					UDim2.new(1, 0, 0, 38)
				)
				order += 1
				emptySt.LayoutOrder = order
				emptySt.TextWrapped = true
				emptySt.TextSize = Theme.TextSize.xs
				emptySt.TextColor3 = Theme.Colors.textMuted
				table.insert(drawerItems, emptySt)
			else
				for _, stn in st.stations do
					local key = stopKey(stn.anchorX, stn.anchorZ)
					order += 1
					local isSel = selectedStops[key] ~= nil
					local rowBtn = Components.button(
						drawerScroll,
						"Station_" .. key,
						(if isSel then "✓ " else "+ ") .. stn.label,
						UDim2.new(1, 0, 0, Theme.Target.minTouch)
					)
					rowBtn.LayoutOrder = order
					rowBtn.TextXAlignment = Enum.TextXAlignment.Left
					Theme.applyPadding(rowBtn, Theme.Space.sm)
					Components.setSelected(rowBtn, isSel)
					rowBtn.Activated:Connect(function()
						if selectedStops[key] then
							selectedStops[key] = nil
							for idx, existingKey in selectedOrder do
								if existingKey == key then
									table.remove(selectedOrder, idx)
									break
								end
							end
						else
							selectedStops[key] = { x = stn.anchorX, z = stn.anchorZ }
							table.insert(selectedOrder, key)
						end
						Components.setSelected(rowBtn, selectedStops[key] ~= nil)
						rowBtn.Text = (if selectedStops[key] ~= nil then "✓ " else "+ ") .. stn.label
					end)
					table.insert(drawerItems, rowBtn)
				end

				order += 1
				local createBtn = Components.button(
					drawerScroll,
					"CreateLine",
					"Create Rail Line from Selected",
					UDim2.new(1, 0, 0, Theme.Target.minTouch),
					"primary"
				)
				createBtn.LayoutOrder = order
				createBtn.Activated:Connect(function()
					local stops: { { x: number, z: number } } = {}
					for _, k in selectedOrder do
						if selectedStops[k] then
							table.insert(stops, selectedStops[k])
						end
					end
					cb.onCreateLine(stops)
				end)
				table.insert(drawerItems, createBtn)
			end

			order += 1
			table.insert(drawerItems, makeSpacer(drawerScroll, "Gap", 4, order))

			order += 1
			local lnHeader = Components.label(drawerScroll, "LnHeader", "Active Rail Lines", UDim2.new(1, 0, 0, 22))
			lnHeader.LayoutOrder = order
			lnHeader.Font = Theme.Font.bold
			lnHeader.TextSize = Theme.TextSize.xs
			lnHeader.TextColor3 = Theme.Colors.textDim
			table.insert(drawerItems, lnHeader)

			if #st.lines == 0 then
				order += 1
				local emptyLn = Components.label(
					drawerScroll,
					"EmptyLines",
					"No lines created yet. Connected stations run shuttle service automatically.",
					UDim2.new(1, 0, 0, 38)
				)
				emptyLn.LayoutOrder = order
				emptyLn.TextWrapped = true
				emptyLn.TextSize = Theme.TextSize.xs
				emptyLn.TextColor3 = Theme.Colors.textMuted
				table.insert(drawerItems, emptyLn)
			else
				for _, line in st.lines do
					order += 1
					local statusColor = if line.status == "Active"
						then Theme.Colors.success
						elseif line.status == "Ready" then Theme.Colors.accent
						else Theme.Colors.warning

					local card = Instance.new("Frame")
					card.Name = "Line_" .. line.id
					card.LayoutOrder = order
					card.Size = UDim2.new(1, 0, 0, 58)
					card.BackgroundColor3 = Theme.Colors.bg
					card.BackgroundTransparency = 0.14
					Theme.applyCorner(card, Theme.Radius.sm)
					Theme.applyStroke(card, Theme.Colors.stroke, Theme.Stroke.hairline)
					Theme.applyPadding(card, Theme.Space.xs)
					card.Parent = drawerScroll

					local statusBar = Instance.new("Frame")
					statusBar.Name = "StatusStripe"
					statusBar.Position = UDim2.fromOffset(0, 3)
					statusBar.Size = UDim2.new(0, 4, 1, -6)
					statusBar.BackgroundColor3 = statusColor
					statusBar.BorderSizePixel = 0
					Theme.applyCorner(statusBar, Theme.Radius.pill)
					statusBar.Parent = card

					local titleLbl = Components.label(
						card,
						"Title",
						string.format("%s · %s · %d trn", line.id, line.status, line.trainCount),
						UDim2.new(1, -64, 0, 20),
						UDim2.fromOffset(10, 2)
					)
					titleLbl.Font = Theme.Font.bold
					titleLbl.TextSize = Theme.TextSize.xs
					titleLbl.TextColor3 = statusColor

					local stopsLbl = Components.label(
						card,
						"Stops",
						line.stopSummary,
						UDim2.new(1, -64, 0, 18),
						UDim2.fromOffset(10, 24)
					)
					stopsLbl.TextSize = Theme.TextSize.caption
					stopsLbl.TextColor3 = Theme.Colors.textDim
					stopsLbl.TextTruncate = Enum.TextTruncate.AtEnd

					local delBtn = Components.button(card, "Delete", "Del", UDim2.fromOffset(48, 44))
					delBtn.Position = UDim2.new(1, -48, 0, 2)
					delBtn.TextSize = Theme.TextSize.xs
					delBtn.TextColor3 = Theme.Colors.danger
					setStrokeTint(delBtn, Theme.Colors.danger)
					delBtn.Activated:Connect(function()
						cb.onDeleteLine(line.id)
					end)
					table.insert(drawerItems, card)
				end
			end
		end,

		isDrawerOpen = function(): boolean
			return drawer.Visible
		end,
	}

	return handle
end

return RailHud
