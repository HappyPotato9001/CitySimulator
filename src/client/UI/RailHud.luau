--!strict
--[[
	Dedicated Rail HUD components (Driver Cab HUD, Citizen Boarding Prompt,
	Passenger HUD, Track Placement Helper Strip, and Rail Lines & Spawn Drawer).
	Strictly uses Theme tokens and Components helpers with >= 44x44 px targets.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
	stopFractions: { number }?,
	passengers: number?,
	atoEnabled: boolean?,
	approachProgress: number?,
	approachZone: string?,
	approachLabel: string?,
	stopStreak: number?,
	brakingHard: boolean?,
	coupled: boolean?,
	coupledCount: number?,
	canCouple: boolean?,
	coupledLabel: string?,
}

export type PassengerState = {
	visible: boolean,
	trainName: string,
	nextStation: string,
	doorsOpen: boolean,
	doorSide: string,
	camMode: string,
	kmh: number?,
	passengers: number?,
}

export type BoardPromptState = {
	visible: boolean,
	hasDriver: boolean,
	busy: boolean,
	trainName: string?,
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
	doubleTrack: boolean?,
	selectedTrainName: string?,
	selectedCarCount: number?,
	selectedAccent: Color3?,
}

export type StationSummary = {
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string,
	label: string,
	waitingCommuters: number?,
	servedByLines: { string }?,
}

export type LineSummary = {
	id: string,
	trainCount: number,
	activeTrains: number?,
	dwellSeconds: number,
	headwaySeconds: number,
	trainModelId: string?,
	carCount: number?,
	ticketPrice: number?,
	ridership: number?,
	revenue: number?,
	onboard: number?,
	waitingCommuters: number?,
	trainStatusSummary: string?,
	isFreight: boolean?,
	servicePattern: RailSimulationRules.ServicePattern,
	stopAnchors: { { x: number, z: number } },
	stripePrimary: { number },
	stopSummary: string,
	status: string,
}

export type DrawerState = {
	open: boolean,
	canManage: boolean,
	loading: boolean,
	activeTab: ("Spawn" | "Lines")?,
	activeTrains: number,
	maxTrains: number,
	selectedTrainType: string,
	selectedModelId: string?,
	selectedCarCount: number,
	stations: { StationSummary },
	lines: { LineSummary },
	worldPickActive: boolean?,
	worldPickCount: number?,
	followTitle: string?,
	followCount: number?,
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
	onToggleAto: (() -> ())?,
	onToggleCouple: (() -> ())?,
	onSelectTrainModel: (string) -> (),
	onSelectCarCount: (number) -> (),
	onBoardTrain: () -> (),
	onRotateRail: () -> (),
	onElevStep: (number) -> (),
	onToggleDoubleTrack: () -> (),
	onConfirmRailTouch: () -> (),
	onCancelRailTouch: () -> (),
	onToggleLinesDrawer: () -> (),
	onCloseDrawer: () -> (),
	onSwitchDrawerTab: ("Spawn" | "Lines") -> (),
	onRefreshOverview: () -> (),
	onFollowTrain: (string) -> (),
	onSpawnTrain: () -> (),
	onSpawnTrainWithModel: (string) -> (),
	onCycleTrainModel: (number) -> (),
	onCycleCarCount: () -> (),
	onDespawnTrains: () -> (),
	onCreateLine: ({ { x: number, z: number } }) -> (),
	onToggleWorldLinePick: () -> (),
	onConfirmWorldLinePick: () -> (),
	onUpdateLine: (
		string,
		number,
		number,
		number,
		string?,
		RailSimulationRules.ServicePattern?,
		{ { x: number, z: number } }?
	) -> (),
	onDeleteLine: (string) -> (),
}

export type RailHudHandle = {
	updateDriver: (DriverState) -> (),
	updatePassenger: (PassengerState) -> (),
	updateBoardPrompt: (BoardPromptState) -> (),
	updatePlacement: (PlacementBarState) -> (),
	updateDrawer: (DrawerState) -> (),
	closeLineEditor: () -> (),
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

local function rgbToColor3(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function buildTrainCatalog(
	scroll: ScrollingFrame,
	onSelect: (string) -> (),
	onPlace: (string) -> ()
): (string, RailModelRules.FleetCategory, boolean) -> ()
	local cards: {
		{
			choice: RailModelRules.FleetChoice,
			card: Frame,
			placeBtn: TextButton,
			accent: Color3,
		}
	} =
		{}

	for idx, choice in RailModelRules.getFleetChoices("All") do
		local card = Instance.new("Frame")
		card.Name = "TrainCard_" .. choice.id
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, -6, 0, 56)
		card.BackgroundColor3 = Theme.Colors.bgAlt
		card.BackgroundTransparency = 0.08
		card.BorderSizePixel = 0
		Theme.applyCorner(card, Theme.Radius.sm)
		Theme.applyStroke(card, Theme.Colors.stroke, Theme.Stroke.hairline)
		card.Parent = scroll

		local selectBtn = Instance.new("TextButton")
		selectBtn.Name = "SelectBtn"
		selectBtn.Size = UDim2.new(1, -72, 1, 0)
		selectBtn.Position = UDim2.new()
		selectBtn.BackgroundTransparency = 1
		selectBtn.BorderSizePixel = 0
		selectBtn.Text = ""
		selectBtn.AutoButtonColor = false
		selectBtn.Parent = card

		local bodyCol = rgbToColor3(choice.bodyColor)
		local lowerCol = rgbToColor3(choice.lowerColor)
		local accent = rgbToColor3(choice.stripePrimary)
		local secondary = rgbToColor3(choice.stripeSecondary)

		local swatch = Instance.new("Frame")
		swatch.Name = "Livery"
		swatch.BackgroundColor3 = bodyCol
		swatch.BorderSizePixel = 0
		swatch.ClipsDescendants = true
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.new(0, 8, 0.5, 0)
		swatch.Size = UDim2.fromOffset(16, 38)
		Theme.applyCorner(swatch, Theme.Radius.sm)
		Theme.applyStroke(swatch, Theme.Colors.stroke, Theme.Stroke.hairline)
		swatch.Parent = selectBtn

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

		local title = Components.label(
			selectBtn,
			"ModelName",
			choice.displayName,
			UDim2.new(1, -36, 0, 20),
			UDim2.fromOffset(30, 6)
		)
		title.Font = Theme.Font.bold
		title.TextSize = Theme.TextSize.xs
		title.TextColor3 = Theme.Colors.text
		title.TextTruncate = Enum.TextTruncate.AtEnd

		local speed = choice.maxSpeed or RailSimulationRules.profileForType(choice.trainType).cruiseSpeed
		local meta = Components.label(
			selectBtn,
			"Meta",
			string.format("%s · %d km/h", choice.categoryLabel, RailDriverRules.speedToKmh(speed)),
			UDim2.new(1, -36, 0, 18),
			UDim2.fromOffset(30, 28)
		)
		meta.Font = Theme.Font.mono
		meta.TextSize = Theme.TextSize.caption
		meta.TextColor3 = Theme.Colors.textDim
		meta.TextTruncate = Enum.TextTruncate.AtEnd

		local placeBtn = Components.button(card, "Place", "Place", UDim2.fromOffset(62, 44))
		placeBtn.AnchorPoint = Vector2.new(0, 0.5)
		placeBtn.Position = UDim2.new(1, -68, 0.5, 0)
		placeBtn.TextSize = Theme.TextSize.xs

		selectBtn.Activated:Connect(function()
			onSelect(choice.id)
		end)
		placeBtn.Activated:Connect(function()
			onPlace(choice.id)
		end)

		table.insert(cards, {
			choice = choice,
			card = card,
			placeBtn = placeBtn,
			accent = accent,
		})
	end

	return function(selectedId: string, category: RailModelRules.FleetCategory, canSpawn: boolean)
		for _, item in cards do
			item.card.Visible = (category == "All" or item.choice.category == category)
			local selected = item.choice.id == selectedId
			Components.setSelected(item.card, selected)
			setStrokeTint(
				item.card,
				if selected then item.accent else Theme.Colors.stroke,
				if selected then Theme.Stroke.strong else Theme.Stroke.hairline
			)
			Components.setEnabled(item.placeBtn, canSpawn, "Wait for a free train slot")
			Components.setSelected(item.placeBtn, selected)
		end
	end
end

type LineEditor = {
	id: string,
	stops: { { x: number, z: number } }?,
	fleet: RailModelRules.FleetChoice?,
	cars: number,
}

-- Use the same scroll region for editing and browsing. Only Apply sends a
-- request, so cancelling a reorder or previewing a fleet never changes service.
local function renderLineEditor(
	body: ScrollingFrame,
	items: { Instance },
	editor: LineEditor,
	line: LineSummary,
	stations: { StationSummary },
	cb: Callbacks,
	redraw: (boolean) -> ()
)
	local function addItem(item: GuiObject)
		item.LayoutOrder = #items + 1
		table.insert(items, item)
	end
	local function row(name: string): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.Size = UDim2.new(1, -8, 0, Theme.Target.minTouch)
		frame.BackgroundTransparency = 1
		frame.Parent = body
		addItem(frame)
		return frame
	end
	local stops = editor.stops
	local action = row("EditActions")
	local cancel = Components.button(action, "Cancel", "Cancel", UDim2.fromOffset(74, 44))
	cancel.Activated:Connect(function()
		redraw(true)
	end)
	local save = Components.button(
		action,
		"Apply",
		if stops then "Save stops" else "Assign fleet",
		UDim2.new(1, -80, 0, 44),
		"primary"
	)
	save.Position = UDim2.fromOffset(80, 0)
	Components.setEnabled(save, not stops or #stops >= 2, "Choose at least two stops")
	Components.tooltip(
		save,
		if stops and #stops < 2 then "Choose at least two stops" else "Redispatch this line with your changes"
	)
	save.Activated:Connect(function()
		if stops and #stops < 2 then
			return
		end
		local model = if editor.fleet then editor.fleet.id else line.trainModelId
		cb.onUpdateLine(
			line.id,
			line.trainCount,
			editor.cars,
			line.ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE,
			model,
			line.servicePattern,
			stops
		)
	end)

	if not stops then
		local cars = row("Cars")
		for count = 2, 4 do
			local button = Components.button(cars, "Cars" .. count, count .. " cars", UDim2.new(1 / 3, -4, 0, 44))
			button.Position = UDim2.fromScale((count - 2) / 3, 0)
			Components.setSelected(button, editor.cars == count)
			button.Activated:Connect(function()
				editor.cars = count
				redraw(false)
			end)
		end
		for _, choice in RailModelRules.getFleetChoices() do
			local button = Components.button(body, choice.id, choice.displayName, UDim2.new(1, -8, 0, 44))
			button.TextSize = Theme.TextSize.xs
			button.TextTruncate = Enum.TextTruncate.AtEnd
			addTopStripe(button, "Livery", rgbToColor3(choice.stripePrimary), 3)
			Components.setSelected(button, editor.fleet ~= nil and editor.fleet.id == choice.id)
			button.Activated:Connect(function()
				editor.fleet = choice
				redraw(false)
			end)
			addItem(button)
		end
		return
	end

	local served: { [string]: boolean } = {}
	local labels: { [string]: string } = {}
	for _, station in stations do
		labels[station.anchorX .. "," .. station.anchorZ] = station.label
	end
	for idx, stop in stops do
		local key = stop.x .. "," .. stop.z
		served[key] = true
		local frame = row("Stop_" .. key)
		local label =
			Components.label(frame, "Stop", idx .. ". " .. (labels[key] or "Removed station"), UDim2.new(1, -144, 1, 0))
		label.TextSize = Theme.TextSize.xs
		label.TextTruncate = Enum.TextTruncate.AtEnd
		for slot, delta in { -1, 1, 0 } do
			local target = idx + delta
			local canMove = target >= 1 and target <= #stops
			local button =
				Components.button(frame, "Move" .. slot, ({ "↑", "↓", "×" })[slot], UDim2.fromOffset(44, 44))
			button.Position = UDim2.new(1, -44 - 48 * (3 - slot), 0, 0)
			Components.tooltip(
				button,
				if not canMove then "End of route" else ({ "Move earlier", "Move later", "Remove stop" })[slot]
			)
			Components.setEnabled(button, canMove, "End of route")
			button.Activated:Connect(function()
				if not canMove then
					return
				end
				if delta == 0 then
					table.remove(stops, idx)
				else
					stops[idx], stops[target] = stops[target], stops[idx]
				end
				redraw(false)
			end)
		end
	end
	for _, station in stations do
		local key = station.anchorX .. "," .. station.anchorZ
		if served[key] then
			continue
		end
		local add = Components.button(body, "Add_" .. key, "+ " .. station.label, UDim2.new(1, -8, 0, 44))
		Components.setEnabled(add, #stops < 16, "Remove a stop first. Limit 16.")
		Components.tooltip(add, if #stops < 16 then "Add to end of route" else "Remove a stop first. Limit 16.")
		add.Activated:Connect(function()
			if #stops < 16 then
				table.insert(stops, { x = station.anchorX, z = station.anchorZ })
				redraw(false)
			end
		end)
		addItem(add)
	end
end

function RailHud.mount(cityHud: Instance, cb: Callbacks): RailHudHandle
	----------------------------------------------------------------------
	-- 1a. Airplane-Style Windscreen Head-Up Display (Cab view speed/signal/notch)
	----------------------------------------------------------------------
	local HUD_GREEN = Color3.fromRGB(72, 255, 168)
	local HUD_AMBER = Color3.fromRGB(255, 206, 72)
	local HUD_RED = Color3.fromRGB(255, 92, 92)
	local HUD_STROKE = Color3.fromRGB(6, 20, 14)

	local function makeHudText(
		parent: Instance,
		name: string,
		text: string,
		size: UDim2,
		pos: UDim2,
		textSize: number
	): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Size = size
		lbl.Position = pos
		lbl.BackgroundTransparency = 1
		lbl.BorderSizePixel = 0
		lbl.Font = Theme.Font.mono
		lbl.TextSize = textSize
		lbl.TextColor3 = HUD_GREEN
		lbl.TextStrokeColor3 = HUD_STROKE
		lbl.TextStrokeTransparency = 0.28
		lbl.Text = text
		lbl.ZIndex = 29
		lbl.Parent = parent
		return lbl
	end

	local function makeHudLine(parent: Instance, name: string, size: UDim2, pos: UDim2): Frame
		local bar = Instance.new("Frame")
		bar.Name = name
		bar.Size = size
		bar.Position = pos
		bar.BackgroundColor3 = HUD_GREEN
		bar.BackgroundTransparency = 0.22
		bar.BorderSizePixel = 0
		bar.ZIndex = 29
		bar.Parent = parent
		return bar
	end

	local windscreenHud = Instance.new("Frame")
	windscreenHud.Name = "RailWindscreenHud"
	windscreenHud.AnchorPoint = Vector2.new(0.5, 0.5)
	windscreenHud.Position = UDim2.fromScale(0.5, 0.48)
	windscreenHud.Size = UDim2.fromOffset(480, 240)
	windscreenHud.BackgroundTransparency = 1
	windscreenHud.ZIndex = 28
	windscreenHud.Visible = false
	windscreenHud.Parent = cityHud

	local windscreenScale = Instance.new("UIScale")
	windscreenScale.Name = "ResponsiveScale"
	windscreenScale.Scale = 1
	windscreenScale.Parent = windscreenHud
	local function fitWindscreenHud()
		local vp = cityHud.AbsoluteSize
		if vp.X <= 0 or vp.Y <= 0 then
			return
		end
		windscreenScale.Scale = math.clamp(math.min(vp.X / 520, vp.Y / 420), 0.62, 1)
	end
	local windscreenSizeConn = cityHud:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitWindscreenHud)
	windscreenHud.Destroying:Once(function()
		windscreenSizeConn:Disconnect()
	end)
	fitWindscreenHud()

	-- Corner aviation combiner brackets
	makeHudLine(windscreenHud, "BracketTL_H", UDim2.fromOffset(18, 2), UDim2.new())
	makeHudLine(windscreenHud, "BracketTL_V", UDim2.fromOffset(2, 18), UDim2.new())
	local brTR_H = makeHudLine(windscreenHud, "BracketTR_H", UDim2.fromOffset(18, 2), UDim2.new(1, -18, 0, 0))
	local brTR_V = makeHudLine(windscreenHud, "BracketTR_V", UDim2.fromOffset(2, 18), UDim2.new(1, -2, 0, 0))
	local brBL_H = makeHudLine(windscreenHud, "BracketBL_H", UDim2.fromOffset(18, 2), UDim2.new(0, 0, 1, -2))
	local brBL_V = makeHudLine(windscreenHud, "BracketBL_V", UDim2.fromOffset(2, 18), UDim2.new(0, 0, 1, -18))
	local brBR_H = makeHudLine(windscreenHud, "BracketBR_H", UDim2.fromOffset(18, 2), UDim2.new(1, -18, 1, -2))
	local brBR_V = makeHudLine(windscreenHud, "BracketBR_V", UDim2.fromOffset(2, 18), UDim2.new(1, -2, 1, -18))
	local _ = { brTR_H, brTR_V, brBL_H, brBL_V, brBR_H, brBR_V }

	-- Peripheral high-speed rush lines on outer flanks (never blocking center tracks or tapes)
	local speedStreaks: { { frame: Frame, side: number, yScale: number, phase: number } } = {}
	for idx = 1, 6 do
		local side = if idx <= 3 then -1 else 1
		local slot = ((idx - 1) % 3) + 1
		local yScale = 0.20 + (slot - 1) * 0.30
		local streak = Instance.new("Frame")
		streak.Name = "SpeedStreak_" .. tostring(idx)
		streak.AnchorPoint = Vector2.new(if side < 0 then 1 else 0, 0.5)
		streak.Position = UDim2.new(if side < 0 then 0 else 1, side * 14, yScale, 0)
		streak.Size = UDim2.fromOffset(38, 2)
		streak.Rotation = side * (slot - 2) * 14
		streak.BackgroundColor3 = Color3.fromRGB(210, 255, 240)
		streak.BackgroundTransparency = 1
		streak.BorderSizePixel = 0
		streak.ZIndex = 27
		streak.Visible = false
		streak.Parent = windscreenHud
		table.insert(speedStreaks, { frame = streak, side = side, yScale = yScale, phase = idx * 1.15 })
	end

	-- Left Airspeed Tape
	local speedTape = Instance.new("Frame")
	speedTape.Name = "SpeedTape"
	speedTape.AnchorPoint = Vector2.new(0, 0.5)
	speedTape.Position = UDim2.new(0, 8, 0.5, 0)
	speedTape.Size = UDim2.fromOffset(96, 196)
	speedTape.BackgroundTransparency = 1
	speedTape.ZIndex = 29
	speedTape.Parent = windscreenHud

	local spdHdr = makeHudText(speedTape, "SpeedHdr", "SPD KM/H", UDim2.fromOffset(92, 14), UDim2.new(), 11)
	spdHdr.TextXAlignment = Enum.TextXAlignment.Center
	makeHudLine(speedTape, "TapeSpine", UDim2.new(0, 2, 1, -36), UDim2.new(1, -2, 0, 18))

	local speedTapeWin = Instance.new("Frame")
	speedTapeWin.Name = "TapeWindow"
	speedTapeWin.Position = UDim2.fromOffset(0, 18)
	speedTapeWin.Size = UDim2.new(1, -2, 1, -36)
	speedTapeWin.BackgroundTransparency = 1
	speedTapeWin.ClipsDescendants = true
	speedTapeWin.ZIndex = 29
	speedTapeWin.Parent = speedTape

	local speedTicks: { { row: Frame, label: TextLabel } } = {}
	for idx = 1, 7 do
		local row = Instance.new("Frame")
		row.Name = "Tick_" .. tostring(idx)
		row.AnchorPoint = Vector2.new(0, 0.5)
		row.Size = UDim2.new(1, 0, 0, 16)
		row.BackgroundTransparency = 1
		row.ZIndex = 29
		row.Parent = speedTapeWin

		makeHudLine(row, "TickMark", UDim2.fromOffset(10, 2), UDim2.new(1, -10, 0.5, -1))
		local tLbl = makeHudText(row, "Val", "0", UDim2.fromOffset(56, 16), UDim2.new(1, -70, 0, 0), 12)
		tLbl.TextXAlignment = Enum.TextXAlignment.Right
		table.insert(speedTicks, { row = row, label = tLbl })
	end

	local hudSpeedBox = Instance.new("Frame")
	hudSpeedBox.Name = "DigitalSpeedBox"
	hudSpeedBox.AnchorPoint = Vector2.new(0, 0.5)
	hudSpeedBox.Position = UDim2.new(0, 2, 0.5, 0)
	hudSpeedBox.Size = UDim2.fromOffset(74, 32)
	hudSpeedBox.BackgroundColor3 = HUD_STROKE
	hudSpeedBox.BackgroundTransparency = 0.45
	hudSpeedBox.ZIndex = 30
	Theme.applyCorner(hudSpeedBox, Theme.Radius.sm)
	Theme.applyStroke(hudSpeedBox, HUD_GREEN, 1.5)
	hudSpeedBox.Parent = speedTape

	local hudSpeedLbl = makeHudText(hudSpeedBox, "DigitalSpeed", "000", UDim2.fromScale(1, 1), UDim2.new(), 20)
	hudSpeedLbl.Font = Theme.Font.mono
	hudSpeedLbl.TextXAlignment = Enum.TextXAlignment.Center
	makeHudLine(speedTape, "SpeedPointer", UDim2.fromOffset(12, 2), UDim2.new(1, -16, 0.5, -1))

	local hudLimitLbl =
		makeHudText(speedTape, "LimitBug", "LIM 64", UDim2.new(1, -6, 0, 16), UDim2.new(0, 0, 1, -16), 11)
	hudLimitLbl.TextXAlignment = Enum.TextXAlignment.Center

	-- Center Hollow Track Reticle + Sky Callouts
	local centerReticle = Instance.new("Frame")
	centerReticle.Name = "CenterReticle"
	centerReticle.AnchorPoint = Vector2.new(0.5, 0.5)
	centerReticle.Position = UDim2.fromScale(0.5, 0.5)
	centerReticle.Size = UDim2.fromOffset(220, 170)
	centerReticle.BackgroundTransparency = 1
	centerReticle.ZIndex = 29
	centerReticle.Parent = windscreenHud

	local hudSignalLbl = makeHudText(centerReticle, "SignalCallout", "CLEAR", UDim2.new(1, 0, 0, 20), UDim2.new(), 13)
	hudSignalLbl.Font = Theme.Font.bold

	makeHudLine(centerReticle, "HorizonL", UDim2.fromOffset(38, 2), UDim2.new(0.5, -56, 0.5, 0))
	makeHudLine(centerReticle, "HorizonL_Tip", UDim2.fromOffset(2, 8), UDim2.new(0.5, -20, 0.5, 0))
	makeHudLine(centerReticle, "HorizonR", UDim2.fromOffset(38, 2), UDim2.new(0.5, 18, 0.5, 0))
	makeHudLine(centerReticle, "HorizonR_Tip", UDim2.fromOffset(2, 8), UDim2.new(0.5, 18, 0.5, 0))
	local boreDot =
		makeHudText(centerReticle, "Boresight", "v", UDim2.fromOffset(16, 16), UDim2.fromScale(0.5, 0.5), 14)
	boreDot.AnchorPoint = Vector2.new(0.5, 0.5)

	local hudBerthLbl = makeHudText(
		centerReticle,
		"BerthCallout",
		"NEXT: TERMINUS",
		UDim2.new(1, 0, 0, 20),
		UDim2.new(0, 0, 1, -20),
		12
	)
	hudBerthLbl.Font = Theme.Font.bold

	-- Right Throttle / Notch & Distance Tape
	local powerTape = Instance.new("Frame")
	powerTape.Name = "PowerTape"
	powerTape.AnchorPoint = Vector2.new(1, 0.5)
	powerTape.Position = UDim2.new(1, -8, 0.5, 0)
	powerTape.Size = UDim2.fromOffset(96, 196)
	powerTape.BackgroundTransparency = 1
	powerTape.ZIndex = 29
	powerTape.Parent = windscreenHud

	local pwrHdr = makeHudText(powerTape, "PowerHdr", "THR / BRK", UDim2.fromOffset(92, 14), UDim2.new(), 11)
	pwrHdr.TextXAlignment = Enum.TextXAlignment.Center
	makeHudLine(powerTape, "PowerSpine", UDim2.new(0, 2, 1, -36), UDim2.fromOffset(0, 18))

	for _, marker in
		{
			{ label = "P4", y = 0.14 },
			{ label = "P2", y = 0.28 },
			{ label = "N", y = 0.44 },
			{ label = "B3", y = 0.61 },
			{ label = "B7", y = 0.77 },
			{ label = "EB", y = 0.89 },
		}
	do
		makeHudLine(powerTape, "Mark_" .. marker.label, UDim2.fromOffset(8, 2), UDim2.fromScale(0.02, marker.y))
		local mLbl = makeHudText(
			powerTape,
			"Lbl_" .. marker.label,
			marker.label,
			UDim2.fromOffset(22, 12),
			UDim2.fromScale(0.14, marker.y - 0.03),
			10
		)
		mLbl.TextXAlignment = Enum.TextXAlignment.Left
	end

	local hudNotchCaret = makeHudLine(powerTape, "NotchCaret", UDim2.fromOffset(12, 3), UDim2.fromScale(0.04, 0.44))

	local hudNotchBox = Instance.new("Frame")
	hudNotchBox.Name = "NotchBox"
	hudNotchBox.AnchorPoint = Vector2.new(1, 0.5)
	hudNotchBox.Position = UDim2.new(1, -2, 0.5, 0)
	hudNotchBox.Size = UDim2.fromOffset(66, 32)
	hudNotchBox.BackgroundColor3 = HUD_STROKE
	hudNotchBox.BackgroundTransparency = 0.45
	hudNotchBox.ZIndex = 30
	Theme.applyCorner(hudNotchBox, Theme.Radius.sm)
	Theme.applyStroke(hudNotchBox, HUD_GREEN, 1.5)
	hudNotchBox.Parent = powerTape

	local hudNotchLbl = makeHudText(hudNotchBox, "NotchVal", "N · FWD", UDim2.fromScale(1, 1), UDim2.new(), 13)
	hudNotchLbl.Font = Theme.Font.mono

	local hudDistLbl = makeHudText(powerTape, "DistBug", "DST 0m", UDim2.new(1, -4, 0, 16), UDim2.new(0, 4, 1, -16), 11)
	hudDistLbl.TextXAlignment = Enum.TextXAlignment.Center

	----------------------------------------------------------------------
	-- 1b. Left Cockpit Panel (Propulsion & Master Controller)
	----------------------------------------------------------------------
	local leftPanel =
		Components.panel(cityHud, "RailLeftPanel", UDim2.fromOffset(156, 280), UDim2.new(0, 10, 0.48, 0), true, true)
	leftPanel.AnchorPoint = Vector2.new(0, 0.5)
	leftPanel.BackgroundTransparency = 0.20
	leftPanel.ZIndex = 30
	leftPanel.Visible = false
	applyGlassSheen(leftPanel)
	Theme.applyPadding(leftPanel, 6)
	local leftBounds = leftPanel:FindFirstChildOfClass("UISizeConstraint")
	if leftBounds then
		leftBounds.MinSize = Vector2.new(130, 250)
		leftBounds.MaxSize = Vector2.new(180, 320)
	end

	local leftStripe = addTopStripe(leftPanel, "LiveryStripe", TRAIN_ACCENTS.Commuter, 3)

	local leftStack = Instance.new("Frame")
	leftStack.Name = "LeftStack"
	leftStack.Position = UDim2.fromOffset(0, 5)
	leftStack.Size = UDim2.new(1, 0, 1, -5)
	leftStack.BackgroundTransparency = 1
	leftStack.Parent = leftPanel

	local leftLayout = Instance.new("UIListLayout")
	leftLayout.FillDirection = Enum.FillDirection.Vertical
	leftLayout.Padding = UDim.new(0, 5)
	leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
	leftLayout.Parent = leftStack

	local leftIdRow = Instance.new("Frame")
	leftIdRow.Name = "IdRow"
	leftIdRow.LayoutOrder = 1
	leftIdRow.Size = UDim2.new(1, 0, 0, 22)
	leftIdRow.BackgroundTransparency = 1
	leftIdRow.Parent = leftStack

	local typePill = makePill(leftIdRow, "TypePill", 72, 22, Theme.Colors.bg)
	typePill.Position = UDim2.new()
	typePill.Font = Theme.Font.mono
	typePill.TextSize = Theme.TextSize.caption
	typePill.Text = "E235"
	typePill.TextColor3 = TRAIN_ACCENTS.Commuter
	setStrokeTint(typePill, TRAIN_ACCENTS.Commuter)

	local atsBadge = makePill(leftIdRow, "AtsBadge", 56, 22, Theme.Colors.bgAlt)
	atsBadge.Position = UDim2.new(1, -56, 0, 0)
	atsBadge.Font = Theme.Font.mono
	atsBadge.TextSize = Theme.TextSize.caption
	atsBadge.TextColor3 = Theme.Colors.textMuted
	atsBadge.Text = "STD"

	local leftStatRow = Instance.new("Frame")
	leftStatRow.Name = "StatRow"
	leftStatRow.LayoutOrder = 2
	leftStatRow.Size = UDim2.new(1, 0, 0, 20)
	leftStatRow.BackgroundTransparency = 1
	leftStatRow.Parent = leftStack

	local notchPill = makePill(leftStatRow, "NotchPill", 68, 20, Theme.Colors.bgAlt)
	notchPill.Position = UDim2.new()
	notchPill.Font = Theme.Font.mono
	notchPill.TextSize = Theme.TextSize.xs
	notchPill.Text = "N"

	local revPill = makePill(leftStatRow, "ReverserPill", 68, 20, Theme.Colors.bgAlt)
	revPill.Position = UDim2.new(1, -68, 0, 0)
	revPill.Font = Theme.Font.mono
	revPill.TextSize = Theme.TextSize.caption
	revPill.Text = "FWD"

	local masconPips = Instance.new("Frame")
	masconPips.Name = "MasconPips"
	masconPips.LayoutOrder = 3
	masconPips.Size = UDim2.new(1, 0, 0, 8)
	masconPips.BackgroundTransparency = 1
	masconPips.Parent = leftStack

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

	local throttleBtn = Components.button(leftStack, "Throttle", "Notch + (W)", UDim2.new(1, 0, 0, 44), "primary")
	throttleBtn.LayoutOrder = 4
	local coastBtn = Components.button(leftStack, "Coast", "N (Coast)", UDim2.new(1, 0, 0, 44))
	coastBtn.LayoutOrder = 5
	local brakeBtn = Components.button(leftStack, "Brake", "Notch - (S)", UDim2.new(1, 0, 0, 44))
	brakeBtn.LayoutOrder = 6
	local eStopBtn = Components.button(leftStack, "EStop", "EB · E-STOP", UDim2.new(1, 0, 0, 44))
	eStopBtn.LayoutOrder = 7
	eStopBtn.TextColor3 = Theme.Colors.overlayAlert
	setStrokeTint(eStopBtn, Theme.Colors.overlayAlert)

	----------------------------------------------------------------------
	-- 1c. Right Cockpit Panel (Signal, Doors & Train Systems)
	----------------------------------------------------------------------
	local rightPanel =
		Components.panel(cityHud, "RailRightPanel", UDim2.fromOffset(176, 256), UDim2.new(1, -10, 0.48, 0), true, true)
	rightPanel.AnchorPoint = Vector2.new(1, 0.5)
	rightPanel.BackgroundTransparency = 0.20
	rightPanel.ZIndex = 30
	rightPanel.Visible = false
	applyGlassSheen(rightPanel)
	Theme.applyPadding(rightPanel, 6)
	local rightBounds = rightPanel:FindFirstChildOfClass("UISizeConstraint")
	if rightBounds then
		rightBounds.MinSize = Vector2.new(148, 240)
		rightBounds.MaxSize = Vector2.new(200, 340)
	end

	local rightStripe = addTopStripe(rightPanel, "LiveryStripe", TRAIN_ACCENTS.Commuter, 3)

	local rightStack = Instance.new("Frame")
	rightStack.Name = "RightStack"
	rightStack.Position = UDim2.fromOffset(0, 5)
	rightStack.Size = UDim2.new(1, 0, 1, -5)
	rightStack.BackgroundTransparency = 1
	rightStack.Parent = rightPanel

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Vertical
	rightLayout.Padding = UDim.new(0, 5)
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Parent = rightStack

	local signalPill = makePill(rightStack, "SignalPill", 164, 24, Theme.Colors.overlayHigh)
	signalPill.LayoutOrder = 1
	signalPill.Size = UDim2.new(1, 0, 0, 24)
	signalPill.Text = "CLEAR"

	local rightBadgeRow = Instance.new("Frame")
	rightBadgeRow.Name = "BadgeRow"
	rightBadgeRow.LayoutOrder = 2
	rightBadgeRow.Size = UDim2.new(1, 0, 0, 20)
	rightBadgeRow.BackgroundTransparency = 1
	rightBadgeRow.Parent = rightStack

	local doorSidePill = makePill(rightBadgeRow, "DoorSidePill", 76, 20, Theme.Colors.bg)
	doorSidePill.Position = UDim2.new()
	doorSidePill.Font = Theme.Font.mono
	doorSidePill.TextSize = Theme.TextSize.caption
	doorSidePill.Text = "DOORS: L"

	local berthPill = makePill(rightBadgeRow, "BerthPill", 78, 20, Theme.Colors.success)
	berthPill.Position = UDim2.new(1, -78, 0, 0)
	berthPill.Text = "BERTH"
	berthPill.Visible = false

	local streakPill = makePill(rightStack, "StreakPill", 164, 18, Theme.Colors.overlayHigh)
	streakPill.LayoutOrder = 2
	streakPill.Size = UDim2.new(1, 0, 0, 18)
	streakPill.Font = Theme.Font.mono
	streakPill.TextSize = Theme.TextSize.caption
	streakPill.Text = "★ 1x PERFECT"
	streakPill.Visible = false

	local linkedPill = makePill(rightStack, "LinkedPill", 164, 18, Theme.Colors.accent)
	linkedPill.LayoutOrder = 2
	linkedPill.Size = UDim2.new(1, 0, 0, 18)
	linkedPill.Font = Theme.Font.mono
	linkedPill.TextSize = Theme.TextSize.caption
	linkedPill.Text = "LINKED"
	linkedPill.Visible = false

	local approachWrap = Instance.new("Frame")
	approachWrap.Name = "ApproachBarWrap"
	approachWrap.LayoutOrder = 3
	approachWrap.Size = UDim2.new(1, 0, 0, 22)
	approachWrap.BackgroundColor3 = Theme.Colors.bgAlt
	approachWrap.BorderSizePixel = 0
	Theme.applyCorner(approachWrap, Theme.Radius.pill)
	Theme.applyStroke(approachWrap, Theme.Colors.stroke, Theme.Stroke.hairline)
	approachWrap.Parent = rightStack

	local approachFill = Instance.new("Frame")
	approachFill.Name = "ApproachFill"
	approachFill.Size = UDim2.fromScale(0, 1)
	approachFill.BackgroundColor3 = Theme.Colors.accent
	approachFill.BorderSizePixel = 0
	Theme.applyCorner(approachFill, Theme.Radius.pill)
	approachFill.Parent = approachWrap

	local approachLbl =
		Components.label(approachWrap, "ApproachLabel", "CRUISE", UDim2.new(1, -12, 1, 0), UDim2.fromOffset(6, 0))
	approachLbl.Font = Theme.Font.mono
	approachLbl.TextSize = Theme.TextSize.caption
	approachLbl.TextColor3 = Theme.Colors.text
	approachLbl.TextXAlignment = Enum.TextXAlignment.Center
	approachLbl.ZIndex = 2

	local stationInfo =
		Components.label(rightStack, "NextStation", "Next: Terminus", UDim2.new(1, 0, 0, 30), UDim2.new())
	stationInfo.LayoutOrder = 4
	stationInfo.Font = Theme.Font.medium
	stationInfo.TextSize = Theme.TextSize.xs
	stationInfo.TextColor3 = Theme.Colors.text
	stationInfo.TextWrapped = true
	stationInfo.TextTruncate = Enum.TextTruncate.AtEnd

	local doorsBtn = Components.button(rightStack, "Doors", "Doors: Open", UDim2.new(1, 0, 0, 44))
	doorsBtn.LayoutOrder = 5

	local sysRow = Instance.new("Frame")
	sysRow.Name = "SystemsRow"
	sysRow.LayoutOrder = 6
	sysRow.Size = UDim2.new(1, 0, 0, 44)
	sysRow.BackgroundTransparency = 1
	sysRow.Parent = rightStack

	local lightsBtn = Components.button(sysRow, "Lights", "Lights: On", UDim2.new(0.5, -3, 0, 44))
	lightsBtn.Position = UDim2.new()
	lightsBtn.TextSize = Theme.TextSize.xs
	local hornBtn = Components.button(sysRow, "Horn", "Horn (H)", UDim2.new(0.5, -3, 0, 44))
	hornBtn.Position = UDim2.new(0.5, 3, 0, 0)
	hornBtn.TextSize = Theme.TextSize.xs

	local atoBtn = Components.button(rightStack, "Ato", "ATO (C)", UDim2.new(1, 0, 0, 44))
	atoBtn.LayoutOrder = 7

	local switchBtn = Components.button(rightStack, "Switch", "Switch: Str (Q)", UDim2.new(1, 0, 0, 44))
	switchBtn.LayoutOrder = 8
	switchBtn.Visible = false

	local coupleBtn = Components.button(rightStack, "Couple", "Couple Train (K)", UDim2.new(1, 0, 0, 44))
	coupleBtn.LayoutOrder = 8
	coupleBtn.Visible = false

	local viewExitRow = Instance.new("Frame")
	viewExitRow.Name = "ViewExitRow"
	viewExitRow.LayoutOrder = 9
	viewExitRow.Size = UDim2.new(1, 0, 0, 44)
	viewExitRow.BackgroundTransparency = 1
	viewExitRow.Parent = rightStack

	local viewBtn = Components.button(viewExitRow, "View", "View: Cab", UDim2.new(0.5, -3, 0, 44))
	viewBtn.Position = UDim2.new()
	viewBtn.TextSize = Theme.TextSize.xs
	local exitBtn = Components.button(viewExitRow, "Exit", "Exit (F)", UDim2.new(0.5, -3, 0, 44))
	exitBtn.Position = UDim2.new(0.5, 3, 0, 0)
	exitBtn.TextSize = Theme.TextSize.xs
	exitBtn.TextColor3 = Theme.Colors.danger
	setStrokeTint(exitBtn, Theme.Colors.danger)

	----------------------------------------------------------------------
	-- 1d. Top-Center Driver Telemetry Bar (keeps bottom 3D JR console clear)
	----------------------------------------------------------------------
	local driverPanel =
		Components.panel(cityHud, "RailDriverHud", UDim2.new(1, -340, 0, 76), UDim2.new(0.5, 0, 0, 6), true, true)
	driverPanel.AnchorPoint = Vector2.new(0.5, 0)
	driverPanel.BackgroundTransparency = 0.20
	driverPanel.ZIndex = 30
	driverPanel.Visible = false
	applyGlassSheen(driverPanel)
	Theme.applyPadding(driverPanel, 4)
	local driverBounds = driverPanel:FindFirstChildOfClass("UISizeConstraint")
	if driverBounds then
		driverBounds.MinSize = Vector2.new(310, 72)
		driverBounds.MaxSize = Vector2.new(720, 78)
	end

	local driverStripe = addTopStripe(driverPanel, "LiveryStripe", TRAIN_ACCENTS.Commuter, 2)

	local routeStripRow = Instance.new("Frame")
	routeStripRow.Name = "RouteStripRow"
	routeStripRow.Position = UDim2.fromOffset(0, 3)
	routeStripRow.Size = UDim2.new(1, 0, 0, 14)
	routeStripRow.BackgroundTransparency = 1
	routeStripRow.Parent = driverPanel

	local startStationLbl = Components.label(routeStripRow, "StartStop", "West", UDim2.fromOffset(84, 12), UDim2.new())
	startStationLbl.Font = Theme.Font.medium
	startStationLbl.TextSize = 10
	startStationLbl.TextColor3 = Theme.Colors.textMuted
	startStationLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local routeTrack = Instance.new("Frame")
	routeTrack.Name = "RouteTrack"
	routeTrack.Position = UDim2.fromOffset(88, 5)
	routeTrack.Size = UDim2.new(1, -176, 0, 4)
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

	local stopMarkers: { Frame } = {}
	for i = 1, 8 do
		local stopDot = Instance.new("Frame")
		stopDot.Name = "StationStopDot_" .. tostring(i)
		stopDot.AnchorPoint = Vector2.new(0.5, 0.5)
		stopDot.Position = UDim2.fromScale(0, 0.5)
		stopDot.Size = UDim2.fromOffset(6, 6)
		stopDot.BackgroundColor3 = Theme.Colors.text
		stopDot.BorderSizePixel = 0
		stopDot.Visible = false
		stopDot.ZIndex = 1
		Theme.applyCorner(stopDot, Theme.Radius.pill)
		stopDot.Parent = routeTrack
		table.insert(stopMarkers, stopDot)
	end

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
		Components.label(routeStripRow, "EndStop", "East", UDim2.fromOffset(84, 12), UDim2.new(1, -84, 0, 0))
	endStationLbl.Font = Theme.Font.bold
	endStationLbl.TextSize = 10
	endStationLbl.TextColor3 = TRAIN_ACCENTS.Commuter
	endStationLbl.TextXAlignment = Enum.TextXAlignment.Right
	endStationLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local consoleRow = Instance.new("Frame")
	consoleRow.Name = "ConsoleDeck"
	consoleRow.Position = UDim2.fromOffset(0, 19)
	consoleRow.Size = UDim2.new(1, 0, 0, 48)
	consoleRow.BackgroundTransparency = 1
	consoleRow.Parent = driverPanel

	-- Left Console Bay: Speedometer
	local speedBox = Instance.new("Frame")
	speedBox.Name = "SpeedBox"
	speedBox.Position = UDim2.fromOffset(0, 1)
	speedBox.Size = UDim2.fromOffset(158, 46)
	speedBox.BackgroundColor3 = Theme.Colors.bg
	speedBox.BackgroundTransparency = 0.14
	Theme.applyCorner(speedBox, Theme.Radius.sm)
	Theme.applyStroke(speedBox, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(speedBox, 4)
	speedBox.Parent = consoleRow

	local speedText = Components.label(speedBox, "SpeedText", "000", UDim2.fromOffset(50, 22), UDim2.fromOffset(2, 1))
	speedText.Font = Theme.Font.mono
	speedText.TextSize = 20

	local speedUnit = Components.label(speedBox, "SpeedUnit", "km/h", UDim2.fromOffset(36, 16), UDim2.fromOffset(52, 6))
	speedUnit.Font = Theme.Font.mono
	speedUnit.TextSize = Theme.TextSize.caption
	speedUnit.TextColor3 = Theme.Colors.textDim

	local limitText =
		Components.label(speedBox, "LimitText", "LIM 64", UDim2.fromOffset(60, 16), UDim2.new(1, -62, 0, 6))
	limitText.Font = Theme.Font.mono
	limitText.TextSize = Theme.TextSize.caption
	limitText.TextColor3 = Theme.Colors.textMuted
	limitText.TextXAlignment = Enum.TextXAlignment.Right

	local speedBar = Components.progressBar(speedBox, "SpeedBar", 0, TRAIN_ACCENTS.Commuter)
	speedBar.Position = UDim2.fromOffset(2, 29)
	speedBar.Size = UDim2.new(1, -4, 0, 5)
	local speedFill = speedBar:FindFirstChild("Fill") :: Frame?

	-- Center Console Bay: Berth Stop Gauge or Line Telemetry Screen
	local centerBay = Instance.new("Frame")
	centerBay.Name = "CenterBay"
	centerBay.Position = UDim2.fromOffset(164, 1)
	centerBay.Size = UDim2.new(1, -334, 0, 46)
	centerBay.BackgroundColor3 = Theme.Colors.bg
	centerBay.BackgroundTransparency = 0.14
	Theme.applyCorner(centerBay, Theme.Radius.sm)
	Theme.applyStroke(centerBay, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(centerBay, 4)
	centerBay.Parent = consoleRow

	local cruiseTelemetryLbl =
		Components.label(centerBay, "CruiseTelemetry", "SYSTEM READY", UDim2.fromScale(1, 1), UDim2.new())
	cruiseTelemetryLbl.Font = Theme.Font.mono
	cruiseTelemetryLbl.TextSize = Theme.TextSize.xs
	cruiseTelemetryLbl.TextColor3 = Theme.Colors.text
	cruiseTelemetryLbl.TextXAlignment = Enum.TextXAlignment.Center
	cruiseTelemetryLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local stopGaugeRow = Instance.new("Frame")
	stopGaugeRow.Name = "StopGaugeRow"
	stopGaugeRow.Size = UDim2.fromScale(1, 1)
	stopGaugeRow.BackgroundTransparency = 1
	stopGaugeRow.Visible = false
	stopGaugeRow.Parent = centerBay

	local stopPrefix = Components.label(stopGaugeRow, "StopPrefix", "STOP", UDim2.fromOffset(38, 36), UDim2.new())
	stopPrefix.Font = Theme.Font.mono
	stopPrefix.TextSize = Theme.TextSize.caption
	stopPrefix.TextColor3 = Theme.Colors.textDim

	local stopTrack = Instance.new("Frame")
	stopTrack.Name = "StopTrack"
	stopTrack.Position = UDim2.fromOffset(40, 14)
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
		Components.label(stopGaugeRow, "StopDist", "0.0m", UDim2.fromOffset(56, 36), UDim2.new(1, -56, 0, 0))
	stopDistText.Font = Theme.Font.mono
	stopDistText.TextSize = Theme.TextSize.xs
	stopDistText.TextXAlignment = Enum.TextXAlignment.Right

	-- Right Console Bay: Reverser & Control Mode Rockers
	local switchBay = Instance.new("Frame")
	switchBay.Name = "SwitchBay"
	switchBay.Position = UDim2.new(1, -164, 0, 1)
	switchBay.Size = UDim2.fromOffset(164, 46)
	switchBay.BackgroundColor3 = Theme.Colors.bg
	switchBay.BackgroundTransparency = 0.14
	Theme.applyCorner(switchBay, Theme.Radius.sm)
	Theme.applyStroke(switchBay, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(switchBay, 1)
	switchBay.Parent = consoleRow

	local revBtn = Components.button(switchBay, "Reverser", "Front Cab (R)", UDim2.fromOffset(100, 44))
	revBtn.Position = UDim2.new()
	revBtn.TextSize = Theme.TextSize.xs

	local invertBtn = Components.button(switchBay, "MasconMode", "Std", UDim2.fromOffset(58, 44))
	invertBtn.Position = UDim2.fromOffset(102, 0)
	invertBtn.TextSize = Theme.TextSize.xs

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

	local function syncDriverResponsive()
		local cam = Workspace.CurrentCamera
		local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
		local compact = vp.X < 960 or vp.Y < 500
		local sideW = if compact then 134 else 156
		local rightW = if compact then 148 else 176
		leftPanel.Size = UDim2.fromOffset(sideW, 280)
		local rightH = 326
			+ (if streakPill.Visible then 23 else 0)
			+ (if linkedPill.Visible then 23 else 0)
			+ (if switchBtn.Visible then 49 else 0)
			+ (if coupleBtn.Visible then 49 else 0)
		rightPanel.Size = UDim2.fromOffset(rightW, rightH)
		driverPanel.Size = UDim2.new(1, -(sideW + rightW + 32), 0, 76)
		if compact then
			windscreenHud.Size =
				UDim2.fromOffset(math.clamp(vp.X - sideW - rightW - 24, 290, 480), math.clamp(vp.Y - 170, 140, 230))
			speedBox.Size = UDim2.fromOffset(124, 46)
			switchBay.Size = UDim2.fromOffset(142, 46)
			switchBay.Position = UDim2.new(1, -142, 0, 1)
			revBtn.Size = UDim2.fromOffset(86, 44)
			invertBtn.Size = UDim2.fromOffset(52, 44)
			invertBtn.Position = UDim2.fromOffset(88, 0)
			centerBay.Position = UDim2.fromOffset(128, 1)
			centerBay.Size = UDim2.new(1, -274, 0, 46)
		else
			windscreenHud.Size = UDim2.fromOffset(480, 240)
			speedBox.Size = UDim2.fromOffset(158, 46)
			switchBay.Size = UDim2.fromOffset(164, 46)
			switchBay.Position = UDim2.new(1, -164, 0, 1)
			revBtn.Size = UDim2.fromOffset(100, 44)
			invertBtn.Size = UDim2.fromOffset(58, 44)
			invertBtn.Position = UDim2.fromOffset(102, 0)
			centerBay.Position = UDim2.fromOffset(164, 1)
			centerBay.Size = UDim2.new(1, -334, 0, 46)
		end
	end
	if Workspace.CurrentCamera then
		Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(syncDriverResponsive)
	end
	syncDriverResponsive()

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
	atoBtn.Activated:Connect(function()
		if cb.onToggleAto then
			cb.onToggleAto()
		end
	end)
	switchBtn.Activated:Connect(cb.onToggleJunction)
	coupleBtn.Activated:Connect(function()
		if cb.onToggleCouple then
			cb.onToggleCouple()
		end
	end)
	viewBtn.Activated:Connect(cb.onToggleView)
	exitBtn.Activated:Connect(cb.onExitTrain)

	----------------------------------------------------------------------
	-- 2. Citizen Boarding Prompt & Compact Passenger Bar
	----------------------------------------------------------------------
	local boardBtn =
		Components.button(cityHud, "DriveTrainPromptBtn", "Drive Train", UDim2.fromOffset(224, 48), "primary")
	boardBtn.AnchorPoint = Vector2.new(0.5, 1)
	boardBtn.Position = UDim2.new(0.5, 0, 1, -76)
	boardBtn.Visible = false
	boardBtn.ZIndex = 32
	boardBtn.TextTruncate = Enum.TextTruncate.AtEnd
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
	local placeBar =
		Components.panel(cityHud, "RailPlacementBar", UDim2.fromOffset(320, 54), UDim2.new(0.5, 0, 1, -76), true, true)
	placeBar.AnchorPoint = Vector2.new(0.5, 1)
	placeBar.BackgroundTransparency = 0.20
	placeBar.ZIndex = 24
	placeBar.Visible = false
	applyGlassSheen(placeBar)
	Theme.applyPadding(placeBar, Theme.Space.xs)
	local placeBounds = placeBar:FindFirstChildOfClass("UISizeConstraint")
	if placeBounds then
		placeBounds.MinSize = Vector2.new(240, 54)
		placeBounds.MaxSize = Vector2.new(680, 54)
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

	local prevTrainBtn = Components.button(placeScroll, "PrevTrain", "<", UDim2.fromOffset(44, 44))
	prevTrainBtn.LayoutOrder = 1
	prevTrainBtn.Font = Theme.Font.bold
	prevTrainBtn.Visible = false
	prevTrainBtn.Activated:Connect(function()
		cb.onCycleTrainModel(-1)
	end)

	local pieceTitle = Components.label(placeScroll, "Piece", "Rail Track", UDim2.fromOffset(132, 36), UDim2.new())
	pieceTitle.LayoutOrder = 2
	pieceTitle.Font = Theme.Font.bold
	pieceTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local nextTrainBtn = Components.button(placeScroll, "NextTrain", ">", UDim2.fromOffset(44, 44))
	nextTrainBtn.LayoutOrder = 3
	nextTrainBtn.Font = Theme.Font.bold
	nextTrainBtn.Visible = false
	nextTrainBtn.Activated:Connect(function()
		cb.onCycleTrainModel(1)
	end)

	local carCycleBtn = Components.button(placeScroll, "CarCount", "2c", UDim2.fromOffset(50, 44))
	carCycleBtn.LayoutOrder = 4
	carCycleBtn.Font = Theme.Font.mono
	carCycleBtn.TextSize = Theme.TextSize.xs
	carCycleBtn.Visible = false
	carCycleBtn.Activated:Connect(cb.onCycleCarCount)

	local rotPill = makePill(placeScroll, "RotPill", 48, 32, Theme.Colors.bg)
	rotPill.LayoutOrder = 5
	rotPill.Font = Theme.Font.mono
	rotPill.Text = "0°"

	local elevPill = makePill(placeScroll, "ElevPill", 86, 32, Theme.Colors.bg)
	elevPill.LayoutOrder = 6
	elevPill.Text = "Ground"

	local statusPill = makePill(placeScroll, "StatusPill", 80, 32, Theme.Colors.accentSoft)
	statusPill.LayoutOrder = 7
	statusPill.Font = Theme.Font.mono
	statusPill.Text = "READY"

	local rotBtn = Components.button(placeScroll, "Rotate", "Rotate", UDim2.fromOffset(66, 44))
	rotBtn.LayoutOrder = 8
	rotBtn.Activated:Connect(cb.onRotateRail)

	local elevDownBtn = Components.button(placeScroll, "ElevDown", "Height -", UDim2.fromOffset(72, 44))
	elevDownBtn.LayoutOrder = 9
	elevDownBtn.Activated:Connect(function()
		cb.onElevStep(-1)
	end)

	local elevUpBtn = Components.button(placeScroll, "ElevUp", "Height +", UDim2.fromOffset(72, 44))
	elevUpBtn.LayoutOrder = 10
	elevUpBtn.Activated:Connect(function()
		cb.onElevStep(1)
	end)

	local doubleTrackBtn = Components.button(placeScroll, "DoubleTrack", "Double", UDim2.fromOffset(74, 44))
	doubleTrackBtn.LayoutOrder = 11
	doubleTrackBtn.Visible = false
	doubleTrackBtn.Activated:Connect(cb.onToggleDoubleTrack)

	local linesToggleBtn = Components.button(placeScroll, "Lines", "Lines", UDim2.fromOffset(58, 44))
	linesToggleBtn.LayoutOrder = 12
	linesToggleBtn.Activated:Connect(cb.onToggleLinesDrawer)

	local touchCancelBtn = Components.button(placeScroll, "TouchCancel", "Cancel", UDim2.fromOffset(66, 44))
	touchCancelBtn.LayoutOrder = 13
	touchCancelBtn.TextColor3 = Theme.Colors.danger
	touchCancelBtn.Visible = false
	touchCancelBtn.Activated:Connect(cb.onCancelRailTouch)

	local touchConfirmBtn = Components.button(placeScroll, "TouchConfirm", "Build", UDim2.fromOffset(72, 44), "primary")
	touchConfirmBtn.LayoutOrder = 14
	touchConfirmBtn.Visible = false
	touchConfirmBtn.Activated:Connect(cb.onConfirmRailTouch)

	----------------------------------------------------------------------
	-- 4. Rail Lines & Spawn Drawer (Top-right, safe inside CoreUISafeInsets)
	----------------------------------------------------------------------
	local DRAWER_WIDTH = 408
	local drawer = Components.panel(
		cityHud,
		"RailLinesDrawer",
		UDim2.fromOffset(DRAWER_WIDTH, 520),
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
		local bounds = if cityHud:IsA("ScreenGui") then cityHud.AbsoluteSize else Vector2.new(DRAWER_WIDTH, 720)
		local topY = Theme.Layout.topBarHeight + Theme.Space.md
		local maxW = math.max(1, bounds.X - Theme.Space.lg)
		local maxH = math.max(1, bounds.Y - topY - Theme.Layout.toolbarHeight - Theme.Space.md)
		drawerBounds.MaxSize = Vector2.new(math.min(DRAWER_WIDTH, maxW), maxH)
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
		Components.label(drawerHeader, "Title", "Rail Fleet & Lines", UDim2.new(1, -108, 1, 0), UDim2.new())
	drawerTitle.Font = Theme.Font.bold
	drawerTitle.TextSize = Theme.TextSize.md
	drawerTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local refreshDrawerBtn = Components.button(drawerHeader, "Refresh", "Sync", UDim2.fromOffset(54, 44))
	refreshDrawerBtn.Position = UDim2.new(1, -102, 0, 0)
	refreshDrawerBtn.Activated:Connect(cb.onRefreshOverview)

	local closeDrawerBtn = Components.button(drawerHeader, "Close", "×", UDim2.fromOffset(44, 44))
	closeDrawerBtn.Position = UDim2.new(1, -44, 0, 0)
	closeDrawerBtn.Activated:Connect(cb.onCloseDrawer)

	local tabRow = Instance.new("Frame")
	tabRow.Name = "DrawerTabs"
	tabRow.Position = UDim2.fromOffset(0, 53)
	tabRow.Size = UDim2.new(1, 0, 0, 44)
	tabRow.BackgroundTransparency = 1
	tabRow.Parent = drawer

	local spawnTabBtn = Components.button(tabRow, "SpawnTab", "Spawn Train", UDim2.new(0.5, -2, 0, 44))
	spawnTabBtn.Position = UDim2.fromOffset(0, 0)
	spawnTabBtn.TextSize = Theme.TextSize.xs
	spawnTabBtn.Activated:Connect(function()
		cb.onSwitchDrawerTab("Spawn")
	end)

	local linesTabBtn = Components.button(tabRow, "LinesTab", "Rail Lines", UDim2.new(0.5, -2, 0, 44))
	linesTabBtn.Position = UDim2.new(0.5, 2, 0, 0)
	linesTabBtn.TextSize = Theme.TextSize.xs
	linesTabBtn.Activated:Connect(function()
		cb.onSwitchDrawerTab("Lines")
	end)

	-- Tab 1: Spawn Train (always-visible catalog + pinned length & spawn controls)
	local spawnTab = Instance.new("Frame")
	spawnTab.Name = "SpawnTabContent"
	spawnTab.Position = UDim2.fromOffset(0, 101)
	spawnTab.Size = UDim2.new(1, 0, 1, -101)
	spawnTab.BackgroundTransparency = 1
	spawnTab.Parent = drawer

	local consistRow = Instance.new("Frame")
	consistRow.Name = "ConsistLengthRow"
	consistRow.Position = UDim2.fromOffset(0, 0)
	consistRow.Size = UDim2.new(1, 0, 0, 44)
	consistRow.BackgroundTransparency = 1
	consistRow.Parent = spawnTab

	local lengthLbl = Components.label(consistRow, "LengthLabel", "Length", UDim2.fromOffset(50, 44), UDim2.new())
	lengthLbl.Font = Theme.Font.bold
	lengthLbl.TextSize = Theme.TextSize.xs
	lengthLbl.TextColor3 = Theme.Colors.textDim

	local carCountBtns: { [number]: TextButton } = {}
	for idx, carCount in { 2, 3, 4 } do
		local btn = Components.button(
			consistRow,
			"Cars" .. tostring(carCount),
			string.format("%d Cars", carCount),
			UDim2.new(0.333, -20, 0, 44),
			if carCount == 2 then "primary" else nil
		)
		btn.Position = UDim2.new((idx - 1) * 0.333, 52 + (idx - 1) * 2 - (idx - 1) * 18, 0, 0)
		btn.Font = Theme.Font.mono
		btn.TextSize = Theme.TextSize.xs
		btn.Activated:Connect(function()
			cb.onSelectCarCount(carCount)
		end)
		carCountBtns[carCount] = btn
	end

	local categoryStrip = Instance.new("ScrollingFrame")
	categoryStrip.Name = "CategoryStrip"
	categoryStrip.Position = UDim2.fromOffset(0, 48)
	categoryStrip.Size = UDim2.new(1, 0, 0, 44)
	categoryStrip.BackgroundTransparency = 1
	categoryStrip.BorderSizePixel = 0
	categoryStrip.ScrollingDirection = Enum.ScrollingDirection.X
	categoryStrip.AutomaticCanvasSize = Enum.AutomaticSize.X
	categoryStrip.CanvasSize = UDim2.new()
	categoryStrip.ScrollBarThickness = 0
	categoryStrip.Parent = spawnTab

	local catLayout = Instance.new("UIListLayout")
	catLayout.FillDirection = Enum.FillDirection.Horizontal
	catLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	catLayout.Padding = UDim.new(0, Theme.Space.xs)
	catLayout.SortOrder = Enum.SortOrder.LayoutOrder
	catLayout.Parent = categoryStrip

	local catalogScroll = Components.scrollArea(spawnTab, "CatalogScroll", UDim2.new(1, 0, 1, -204))
	catalogScroll.Position = UDim2.fromOffset(0, 96)
	local catalogLayout = Instance.new("UIListLayout")
	catalogLayout.FillDirection = Enum.FillDirection.Vertical
	catalogLayout.Padding = UDim.new(0, Theme.Space.xs)
	catalogLayout.SortOrder = Enum.SortOrder.LayoutOrder
	catalogLayout.Parent = catalogScroll

	local updateCatalog = buildTrainCatalog(catalogScroll, cb.onSelectTrainModel, cb.onSpawnTrainWithModel)

	local activeCategory: RailModelRules.FleetCategory = "All"
	local lastDrawerState: DrawerState? = nil
	local CATEGORY_WIDTHS: { [string]: number } = {
		All = 48,
		Commuter = 86,
		Express = 72,
		Bullet = 62,
		Metro = 60,
		Freight = 66,
	}
	local categoryBtns: { [string]: TextButton } = {}
	for idx, cat in RailModelRules.FLEET_CATEGORIES do
		local pill = Components.button(
			categoryStrip,
			"Cat_" .. cat.id,
			cat.label,
			UDim2.fromOffset(CATEGORY_WIDTHS[cat.id] or 72, 44)
		)
		pill.LayoutOrder = idx
		pill.TextSize = Theme.TextSize.xs
		Components.setSelected(pill, cat.id == activeCategory)
		pill.Activated:Connect(function()
			activeCategory = cat.id
			for id, btn in categoryBtns do
				Components.setSelected(btn, id == activeCategory)
			end
			catalogScroll.CanvasPosition = Vector2.zero
			if lastDrawerState then
				local choice =
					RailModelRules.getFleetChoice(lastDrawerState.selectedModelId, lastDrawerState.selectedTrainType)
				local hasCap = lastDrawerState.maxTrains ~= nil and lastDrawerState.maxTrains > 0
				local canSpawnNow = not lastDrawerState.loading
					and (not hasCap or lastDrawerState.activeTrains < lastDrawerState.maxTrains)
				updateCatalog(choice.id, activeCategory, canSpawnNow)
			end
		end)
		categoryBtns[cat.id] = pill
	end

	local spawnFooter = Instance.new("Frame")
	spawnFooter.Name = "SpawnFooter"
	spawnFooter.AnchorPoint = Vector2.new(0, 1)
	spawnFooter.Position = UDim2.fromScale(0, 1)
	spawnFooter.Size = UDim2.new(1, 0, 0, 102)
	spawnFooter.BackgroundColor3 = Theme.Colors.bg
	spawnFooter.BackgroundTransparency = 0.12
	Theme.applyCorner(spawnFooter, Theme.Radius.sm)
	Theme.applyStroke(spawnFooter, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(spawnFooter, Theme.Space.xs)
	spawnFooter.Parent = spawnTab

	local selectedDot = Instance.new("Frame")
	selectedDot.Name = "SelectedDot"
	selectedDot.Position = UDim2.fromOffset(2, 5)
	selectedDot.Size = UDim2.fromOffset(10, 10)
	selectedDot.BackgroundColor3 = TRAIN_ACCENTS.Commuter
	selectedDot.BorderSizePixel = 0
	Theme.applyCorner(selectedDot, Theme.Radius.pill)
	selectedDot.Parent = spawnFooter

	local selectedSummaryLbl = Components.label(
		spawnFooter,
		"Summary",
		"E235-0 · Yamanote · 2 Cars",
		UDim2.new(1, -110, 0, 20),
		UDim2.fromOffset(18, 0)
	)
	selectedSummaryLbl.Font = Theme.Font.bold
	selectedSummaryLbl.TextSize = Theme.TextSize.xs
	selectedSummaryLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local fleetLabel =
		Components.label(spawnFooter, "Cap", "Trains: 0", UDim2.fromOffset(92, 20), UDim2.new(1, -92, 0, 0))
	fleetLabel.Font = Theme.Font.mono
	fleetLabel.TextSize = Theme.TextSize.caption
	fleetLabel.TextColor3 = Theme.Colors.textDim
	fleetLabel.TextXAlignment = Enum.TextXAlignment.Right

	local feedbackLbl = Components.label(
		spawnFooter,
		"Feedback",
		"Pick a train & length, then place on track.",
		UDim2.new(1, 0, 0, 18),
		UDim2.fromOffset(0, 22)
	)
	feedbackLbl.TextSize = Theme.TextSize.caption
	feedbackLbl.TextColor3 = Theme.Colors.textDim
	feedbackLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local spawnBtn = Components.button(spawnFooter, "Spawn", "Place on Track", UDim2.new(1, -84, 0, 44), "primary")
	spawnBtn.Position = UDim2.fromOffset(0, 44)
	spawnBtn.TextSize = Theme.TextSize.sm
	spawnBtn.Activated:Connect(cb.onSpawnTrain)

	local despawnBtn = Components.button(spawnFooter, "Despawn", "Despawn", UDim2.fromOffset(78, 44))
	despawnBtn.Position = UDim2.new(1, -78, 0, 44)
	despawnBtn.TextSize = Theme.TextSize.xs
	despawnBtn.Activated:Connect(cb.onDespawnTrains)

	-- Tab 2: Rail Lines (selected fleet bar + station checklist + active lines)
	local linesTab = Instance.new("Frame")
	linesTab.Name = "LinesTabContent"
	linesTab.Position = UDim2.fromOffset(0, 101)
	linesTab.Size = UDim2.new(1, 0, 1, -101)
	linesTab.BackgroundTransparency = 1
	linesTab.Visible = false
	linesTab.Parent = drawer

	local lineFleetBar = Instance.new("Frame")
	lineFleetBar.Name = "LineFleetBar"
	lineFleetBar.Position = UDim2.fromOffset(0, 0)
	lineFleetBar.Size = UDim2.new(1, 0, 0, 50)
	lineFleetBar.BackgroundColor3 = Theme.Colors.bg
	lineFleetBar.BackgroundTransparency = 0.16
	Theme.applyCorner(lineFleetBar, Theme.Radius.sm)
	Theme.applyStroke(lineFleetBar, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(lineFleetBar, 3)
	lineFleetBar.Parent = linesTab

	local lineFleetDot = Instance.new("Frame")
	lineFleetDot.Name = "Dot"
	lineFleetDot.AnchorPoint = Vector2.new(0, 0.5)
	lineFleetDot.Position = UDim2.new(0, 8, 0.5, 0)
	lineFleetDot.Size = UDim2.fromOffset(10, 10)
	lineFleetDot.BackgroundColor3 = TRAIN_ACCENTS.Commuter
	lineFleetDot.BorderSizePixel = 0
	Theme.applyCorner(lineFleetDot, Theme.Radius.pill)
	lineFleetDot.Parent = lineFleetBar

	local lineFleetLbl = Components.label(
		lineFleetBar,
		"LineFleet",
		"Line Fleet: E235-0 · 2c",
		UDim2.new(1, -104, 1, 0),
		UDim2.fromOffset(24, 0)
	)
	lineFleetLbl.Font = Theme.Font.bold
	lineFleetLbl.TextSize = Theme.TextSize.xs
	lineFleetLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local changeFleetBtn = Components.button(lineFleetBar, "ChangeFleet", "Change", UDim2.fromOffset(74, 44))
	changeFleetBtn.Position = UDim2.new(1, -74, 0, 0)
	changeFleetBtn.TextSize = Theme.TextSize.xs
	changeFleetBtn.Activated:Connect(function()
		cb.onSwitchDrawerTab("Spawn")
	end)

	local worldPickRow = Instance.new("Frame")
	worldPickRow.Name = "WorldPickRow"
	worldPickRow.Position = UDim2.fromOffset(0, 54)
	worldPickRow.Size = UDim2.new(1, 0, 0, 44)
	worldPickRow.BackgroundTransparency = 1
	worldPickRow.Parent = linesTab

	local worldPickBtn = Components.button(worldPickRow, "BuildInWorld", "Build in World", UDim2.new(1, 0, 0, 44))
	worldPickBtn.TextSize = Theme.TextSize.xs
	worldPickBtn.Activated:Connect(cb.onToggleWorldLinePick)

	local worldConfirmBtn =
		Components.button(worldPickRow, "ConfirmWorldPick", "Create (0)", UDim2.fromOffset(102, 44), "primary")
	worldConfirmBtn.Position = UDim2.new(1, -102, 0, 0)
	worldConfirmBtn.TextSize = Theme.TextSize.xs
	worldConfirmBtn.Visible = false
	worldConfirmBtn.Activated:Connect(cb.onConfirmWorldLinePick)

	local linesFeedbackLbl =
		Components.label(linesTab, "Feedback", "", UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 102))
	linesFeedbackLbl.TextSize = Theme.TextSize.caption
	linesFeedbackLbl.TextColor3 = Theme.Colors.textDim
	linesFeedbackLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local drawerScroll = Components.scrollArea(linesTab, "BodyScroll", UDim2.new(1, 0, 1, -124))
	drawerScroll.Position = UDim2.fromOffset(0, 122)
	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.FillDirection = Enum.FillDirection.Vertical
	scrollLayout.Padding = UDim.new(0, Theme.Space.xs)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = drawerScroll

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
	local editor: LineEditor? = nil
	local handle: RailHudHandle
	handle = {
		updateDriver = function(st: DriverState)
			leftPanel.Visible = st.visible
			rightPanel.Visible = st.visible
			driverPanel.Visible = st.visible
			windscreenHud.Visible = st.visible and st.camMode == "Cab"
			if not st.visible then
				return
			end
			local model = if st.trainModelId then RailModelRules.getTrainModel(st.trainModelId) else nil
			local accent = if model
				then Color3.fromRGB(model.stripePrimary[1], model.stripePrimary[2], model.stripePrimary[3])
				else accentForTrainType(st.trainType)
			leftStripe.BackgroundColor3 = accent
			rightStripe.BackgroundColor3 = accent
			driverStripe.BackgroundColor3 = accent
			routeProgressFill.BackgroundColor3 = accent
			endDot.BackgroundColor3 = accent
			endStationLbl.TextColor3 = accent
			typePill.TextColor3 = accent
			setStrokeTint(typePill, accent)

			speedText.Text = string.format("%03d", st.kmh)
			limitText.Text = string.format("LIM %d", st.limitKmh)
			if speedFill then
				speedFill.Size = UDim2.fromScale(math.clamp(st.speedRatio, 0, 1), 1)
				speedFill.BackgroundColor3 = if st.atpActive
					then Theme.Colors.danger
					elseif st.speedRatio > 0.9 then Theme.Colors.warning
					else accent
			end

			-- Update aviation windscreen HUD
			hudSpeedLbl.Text = string.format("%03d", st.kmh)
			local hudBugCol = if st.atpActive then HUD_RED elseif st.speedRatio > 0.9 then HUD_AMBER else HUD_GREEN
			hudLimitLbl.Text = string.format("LIM %d", st.limitKmh)
			hudLimitLbl.TextColor3 = hudBugCol
			local stepBase = math.floor(st.kmh / 20) * 20
			for idx, tick in speedTicks do
				local tickKmh = stepBase + (idx - 4) * 20
				if tickKmh < 0 then
					tick.row.Visible = false
				else
					tick.row.Visible = true
					local yAlpha = 0.5 - ((tickKmh - st.kmh) / 20) * 0.24
					tick.row.Position = UDim2.fromScale(0, yAlpha)
					tick.label.Text = tostring(tickKmh)
				end
			end
			if windscreenHud.Visible and not Theme.isReducedMotion() and st.kmh >= 110 then
				local rushAlpha = math.clamp((st.kmh - 110) / 180, 0, 1)
				local now = os.clock()
				for _, s in speedStreaks do
					local pulse = 0.5 + 0.5 * math.sin(now * (8 + rushAlpha * 10) + s.phase)
					s.frame.Visible = true
					s.frame.Size = UDim2.fromOffset(math.round(28 + rushAlpha * 42 + pulse * 18), 2)
					s.frame.BackgroundTransparency = 1 - rushAlpha * (0.28 + pulse * 0.34)
				end
			else
				for _, s in speedStreaks do
					s.frame.Visible = false
				end
			end

			local isEB = st.emergencyLatched or st.notchLabel == "EB"
			local isPower = st.notchValue > 0 and not isEB
			local isBrake = st.notchValue < 0 and not isEB
			local notchColor = if isEB
				then Theme.Colors.overlayAlert
				elseif isBrake then Theme.Colors.overlayMid
				elseif isPower then Theme.Colors.overlayHigh
				else Theme.Colors.bgAlt
			local notchShort = if isEB then "EB" else st.notchLabel
			notchPill.Text = notchShort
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
			local isRearCab = st.reverserLabel == "REV"
			revPill.Text = if isRearCab then "REAR·REV" else "FRONT·FWD"
			revPill.BackgroundColor3 = if isRearCab then Theme.Colors.accentSoft else Theme.Colors.bgAlt
			setStrokeTint(revPill, if isRearCab then accent else Theme.Colors.stroke)
			revBtn.Text = if isRearCab then "Rear Cab (R)" else "Front Cab (R)"
			Components.setSelected(revBtn, isRearCab)
			hudNotchLbl.Text = string.format("%s · %s", notchShort, st.reverserLabel)
			hudNotchLbl.TextColor3 = if isEB then HUD_RED elseif isBrake then HUD_AMBER else HUD_GREEN
			local caretY = if isEB then 0.89 else math.clamp(0.44 - st.notchValue * 0.08, 0.14, 0.82)
			hudNotchCaret.Position = UDim2.fromScale(0.04, caretY)
			hudNotchCaret.BackgroundColor3 = hudNotchLbl.TextColor3
			hudDistLbl.Text = string.format("DST %.0fm", st.nextDistance)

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
				hudSignalLbl.TextColor3 = HUD_RED
			elseif st.signalAspect == "RED" or st.signalAspect == "STOP" then
				signalPill.Text = if st.atpActive then "STOP · ATS" else "STOP"
				signalPill.BackgroundColor3 = Theme.Colors.overlayAlert
				hudSignalLbl.TextColor3 = HUD_RED
			elseif st.signalAspect == "YELLOW" or st.signalAspect == "CAUTION" then
				signalPill.Text = if st.atpActive then "CAUT · ATS" else "CAUTION"
				signalPill.BackgroundColor3 = Theme.Colors.overlayMid
				hudSignalLbl.TextColor3 = HUD_AMBER
			elseif st.signalAspect == "REDUCED" then
				signalPill.Text = if st.atpActive then "RED · ATS" else "REDUCED"
				signalPill.BackgroundColor3 = Theme.Colors.accent
				hudSignalLbl.TextColor3 = HUD_AMBER
			else
				signalPill.Text = "CLEAR"
				signalPill.BackgroundColor3 = Theme.Colors.overlayHigh
				hudSignalLbl.TextColor3 = HUD_GREEN
			end
			hudSignalLbl.Text = signalPill.Text
			setStrokeTint(signalPill, signalPill.BackgroundColor3)
			stationInfo.Text = if st.stopStatus ~= ""
				then st.stopStatus
				else string.format("Next: %s · %.0fm", st.nextStation, st.nextDistance)
			berthPill.Visible = st.atBerth
			berthPill.Text = if st.stopGrade == "Perfect" then "PERFECT" else "BERTH"
			berthPill.BackgroundColor3 = if st.stopGrade == "Perfect"
				then Theme.Colors.overlayHigh
				else Theme.Colors.success

			local showStopGauge = st.nextDistance <= 40 or (st.stopGrade ~= "" and st.stopGrade ~= "Away")
			stopGaugeRow.Visible = showStopGauge
			cruiseTelemetryLbl.Visible = not showStopGauge
			if showStopGauge then
				local gaugeOff = if st.kmh == 0 and st.stopGrade ~= "" then st.stopOffset else -st.nextDistance
				local alpha = math.clamp((40 + gaugeOff) / 60, 0, 1)
				stopMarker.Position = UDim2.fromScale(alpha, 0.5)
				stopMarker.BackgroundColor3 = if st.stopGrade == "Perfect"
					then Theme.Colors.overlayHigh
					elseif st.stopGrade == "Overshot" then Theme.Colors.overlayAlert
					else accent
				stopDistText.Text = string.format("%+.1fm", gaugeOff)
				hudBerthLbl.Text = if st.atBerth
					then string.format("%s · %+.1fm", berthPill.Text, gaugeOff)
					else string.format("STOP %+.1fm", gaugeOff)
				hudBerthLbl.TextColor3 = if st.stopGrade == "Overshot"
					then HUD_RED
					elseif st.stopGrade == "Perfect" or st.atBerth then HUD_GREEN
					else HUD_AMBER
			else
				local modelShort = if st.trainModelId
					then string.split(st.trainModelId, "_")[1]
					else (RailModelRules.DISPLAY_NAMES[st.trainType] or st.trainType)
				cruiseTelemetryLbl.Text =
					string.format("%s · %s -> %s", modelShort, st.nextStation, string.format("%.0fm", st.nextDistance))
				hudBerthLbl.Text = string.format("NEXT: %s · %.0fm", string.upper(st.nextStation), st.nextDistance)
				hudBerthLbl.TextColor3 = HUD_GREEN
			end

			doorsBtn.Text = if st.doorsOpen
				then (if st.doorProgress < 0.95 then "Doors: Opening" else "Doors: Open")
				else (if st.doorProgress > 0.05 then "Doors: Closing" else "Doors: Shut")
			Components.setSelected(doorsBtn, st.doorsOpen)
			lightsBtn.Text = if st.lightsOn then "Lights: On" else "Lights: Off"
			Components.setSelected(lightsBtn, st.lightsOn)
			local atoOn = st.atoEnabled == true
			atoBtn.Text = if atoOn then "ATO: ON" else "ATO (C)"
			Components.setSelected(atoBtn, atoOn)
			local streak = st.stopStreak or 0
			streakPill.Visible = streak >= 1
			if streak >= 1 then
				streakPill.Text = string.format("★ %dx PERFECT", streak)
			end
			local appZone = st.approachZone or "CRUISE"
			local appLabel = st.approachLabel or ""
			local appProg = math.clamp(st.approachProgress or 0, 0, 1)
			approachFill.Size = UDim2.fromScale(appProg, 1)
			approachFill.BackgroundColor3 = if st.brakingHard
				then Theme.Colors.danger
				elseif appZone == "STOP" then Theme.Colors.overlayHigh
				elseif appZone == "FINAL" then Theme.Colors.overlayMid
				elseif appZone == "BRAKE" then Theme.Colors.warning
				else Theme.Colors.accent
			approachLbl.Text = if st.brakingHard
				then "BRAKE PRESSURE HIGH"
				elseif appLabel ~= "" then string.format("%s · %s", appLabel, appZone)
				else appZone
			switchBtn.Visible = st.junctionAhead
			switchBtn.Text = "Switch: " .. st.junctionBranch .. " (Q)"
			Components.setSelected(switchBtn, st.junctionBranch == "Branch")
			local isCoupled = st.coupled == true
			local coupledLabel = st.coupledLabel or ""
			linkedPill.Visible = isCoupled
			if isCoupled then
				linkedPill.Text = if coupledLabel ~= "" then ("LINKED · " .. coupledLabel) else "LINKED"
			end
			local canCoupleNow = st.canCouple == true
			coupleBtn.Visible = canCoupleNow or ((st.coupledCount or 1) >= 2)
			if canCoupleNow then
				coupleBtn.Text = "Couple Train (K)"
				Components.setSelected(coupleBtn, true)
			elseif (st.coupledCount or 1) >= 2 then
				coupleBtn.Text = "Uncouple (K)"
				Components.setSelected(coupleBtn, false)
			end
			syncDriverResponsive()
			typePill.Text = if st.trainModelId
				then string.split(st.trainModelId, "_")[1]
				else (RailModelRules.DISPLAY_NAMES[st.trainType] or st.trainType)
			startStationLbl.Text = st.startLabel
			endStationLbl.Text = st.endLabel
			local clampedProgress = math.clamp(st.routeProgress, 0, 1)
			routeProgressFill.Size = UDim2.fromScale(clampedProgress, 1)
			routeTrainDot.Position = UDim2.fromScale(clampedProgress, 0.5)
			routeTrainDot.BackgroundColor3 = if st.doorsOpen then Theme.Colors.overlayHigh else Theme.Colors.text
			local fracs = st.stopFractions
			for i, marker in stopMarkers do
				local f = if fracs then fracs[i] else nil
				if typeof(f) == "number" then
					marker.Visible = true
					marker.Position = UDim2.fromScale(math.clamp(f, 0, 1), 0.5)
				else
					marker.Visible = false
				end
			end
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
			local speedPart = if typeof(st.kmh) == "number" then string.format("%d km/h · ", st.kmh) else ""
			local riderPart = if typeof(st.passengers) == "number" and st.passengers > 0
				then string.format(" · %d riders", st.passengers)
				else ""
			passInfo.Text = string.format("%s · %sNext: %s%s", st.trainName, speedPart, st.nextStation, riderPart)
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
			local labelName = if st.trainName and st.trainName ~= "" then st.trainName else "Train"
			boardBtn.Text = if st.busy
				then "Boarding…"
				elseif st.hasDriver then ("Board " .. labelName)
				else ("Drive " .. labelName)
		end,

		updatePlacement = function(st: PlacementBarState)
			local visible = st.active and not st.dockContextOpen and not drawer.Visible
			placeBar.Visible = visible
			if not visible then
				return
			end
			local isSpawn = st.action == "SpawnTrain"
			local isSeg = st.action == "Segment"
			prevTrainBtn.Visible = isSpawn
			nextTrainBtn.Visible = isSpawn
			carCycleBtn.Visible = isSpawn
			pieceTitle.Text = if isSpawn then (st.selectedTrainName or st.label) else st.label
			carCycleBtn.Text = string.format("%dc", st.selectedCarCount or 2)
			rotPill.Text = string.format("%d°", st.heading)
			elevPill.Visible = isSeg
			elevDownBtn.Visible = isSeg
			elevUpBtn.Visible = isSeg
			doubleTrackBtn.Visible = isSeg
			Components.setSelected(doubleTrackBtn, st.doubleTrack == true)
			rotBtn.Visible = true
			rotPill.Visible = true
			rotBtn.Text = if isSpawn then "Flip (R)" else "Rotate"
			linesToggleBtn.Text = if isSpawn then "Trains" else "Lines"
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

			local itemCount = 3
			local contentW = 132 + 80 + 58
			if isSpawn then
				contentW += 44 + 44 + 50
				itemCount += 3
			end
			if rotBtn.Visible then
				contentW += 48 + 66
				itemCount += 2
			end
			if isSeg then
				contentW += 86 + 72 + 72 + 74
				itemCount += 4
			end
			if st.touchDraft then
				contentW += 66 + 72
				itemCount += 2
			end
			local cam = Workspace.CurrentCamera
			local maxW = if cam and cam.ViewportSize.X > 0 then math.min(780, cam.ViewportSize.X - 24) else 780
			local barW = math.clamp(contentW + (itemCount - 1) * Theme.Space.xs + 20, 240, math.max(240, maxW))
			placeBar.Size = UDim2.fromOffset(barW, 54)
			placeBar.Position = UDim2.new(0.5, 0, 1, -76)
		end,

		closeLineEditor = function()
			editor = nil
			drawerScroll.CanvasPosition = Vector2.zero
		end,

		updateDrawer = function(st: DrawerState)
			lastDrawerState = st
			drawer.Visible = st.open
			if not st.open then
				handle.closeLineEditor()
				return
			end
			placeBar.Visible = false
			updateDrawerBounds()
			local following = st.followTitle ~= nil
			drawer.Size = UDim2.fromOffset(DRAWER_WIDTH, if following then 66 else 520)
			drawerTitle.Text = st.followTitle or "Rail Fleet & Lines"
			refreshDrawerBtn.Text = if following then "Next" else "Sync"
			closeDrawerBtn.Text = if following then "End" else "×"
			Components.setEnabled(
				refreshDrawerBtn,
				if following then (st.followCount or 0) > 1 else not st.loading,
				if following then "Only one train is running on this line" else "Loading network"
			)
			tabRow.Visible = not following
			if following then
				spawnTab.Visible = false
				linesTab.Visible = false
				return
			end
			local readOnly = not st.canManage and not st.loading
			local tab: "Spawn" | "Lines" = if readOnly then "Lines" else st.activeTab or "Spawn"
			tabRow.Visible = not readOnly
			local contentY = if readOnly then 53 else 101
			linesTab.Position = UDim2.fromOffset(0, contentY)
			linesTab.Size = UDim2.new(1, 0, 1, -contentY)
			if readOnly then
				editor = nil
				drawerTitle.Text = "Rail lines · View only"
			end
			spawnTab.Visible = (tab == "Spawn")
			linesTab.Visible = (tab == "Lines")
			Components.setSelected(spawnTabBtn, tab == "Spawn")
			Components.setSelected(linesTabBtn, tab == "Lines")
			linesTabBtn.Text = if #st.lines > 0 then string.format("Rail Lines (%d)", #st.lines) else "Rail Lines"

			local choice = RailModelRules.getFleetChoice(st.selectedModelId, st.selectedTrainType)
			local stripeColor = rgbToColor3(choice.stripePrimary)
			drawerStripe.BackgroundColor3 = stripeColor
			selectedDot.BackgroundColor3 = stripeColor
			lineFleetDot.BackgroundColor3 = stripeColor

			local hasCap = st.maxTrains ~= nil and st.maxTrains > 0
			fleetLabel.Text = if hasCap
				then string.format("Trains: %d / %d", st.activeTrains, st.maxTrains)
				else string.format("Trains: %d", st.activeTrains)
			local cars = st.selectedCarCount or 2
			for carCount, btn in carCountBtns do
				Components.setSelected(btn, (if carCount >= 4 then cars >= 4 else cars == carCount))
			end

			selectedSummaryLbl.Text = string.format("%s · %d Cars", choice.displayName, cars)
			lineFleetLbl.Text = string.format("Line Fleet: %s · %dc", choice.shortName, cars)

			local canSpawn = (not st.loading) and (not hasCap or st.activeTrains < st.maxTrains)
			updateCatalog(choice.id, activeCategory, canSpawn)
			Components.setEnabled(
				spawnBtn,
				canSpawn,
				if st.loading then "Loading network" else "All train slots are in use"
			)
			Components.setEnabled(
				despawnBtn,
				st.activeTrains > 0 and not st.loading,
				if st.loading then "Loading network" else "No active trains"
			)
			if st.message and st.message ~= "" then
				feedbackLbl.Text = st.message
				feedbackLbl.TextColor3 = if st.isError then Theme.Colors.danger else Theme.Colors.success
				linesFeedbackLbl.Text = st.message
				linesFeedbackLbl.TextColor3 = if st.isError then Theme.Colors.danger else Theme.Colors.success
			else
				feedbackLbl.Text = if not hasCap or st.activeTrains < st.maxTrains
					then "Pick a train & length, or click Place on any card."
					else "Fleet cap reached — despawn a train to spawn more."
				feedbackLbl.TextColor3 = if not hasCap or st.activeTrains < st.maxTrains
					then Theme.Colors.textDim
					else Theme.Colors.warning
				linesFeedbackLbl.Text = string.format("%d stations · %d lines", #st.stations, #st.lines)
				linesFeedbackLbl.TextColor3 = Theme.Colors.textDim
			end

			local pickActive = st.worldPickActive == true
			local pickCount = st.worldPickCount or 0
			Components.setSelected(worldPickBtn, pickActive)
			worldConfirmBtn.Visible = pickActive
			if pickActive then
				worldPickBtn.Size = UDim2.new(1, -106, 0, 44)
				worldPickBtn.Text = string.format("Picking (%d) · Esc Cancel", pickCount)
				worldConfirmBtn.Text = string.format("Create (%d)", pickCount)
				Components.setEnabled(worldConfirmBtn, pickCount >= 2, "Click at least two stations")
			else
				worldPickBtn.Size = UDim2.new(1, 0, 0, 44)
				worldPickBtn.Text = "Build in World (Click Stations)"
			end

			clearDrawerItems()
			worldPickRow.Visible = editor == nil
			if tab ~= "Lines" then
				handle.closeLineEditor()
				return
			end
			if st.loading then
				local loadingLbl =
					Components.label(drawerScroll, "Loading", "Loading rail network…", UDim2.new(1, 0, 0, 32))
				loadingLbl.LayoutOrder = 1
				table.insert(drawerItems, loadingLbl)
				return
			end

			local function redraw(close: boolean)
				local pos = drawerScroll.CanvasPosition
				if close then
					handle.closeLineEditor()
				end
				handle.updateDrawer(st)
				if not close then
					drawerScroll.CanvasPosition = pos
				end
			end
			local current = editor
			if current then
				for _, line in st.lines do
					if line.id == current.id then
						local stops = current.stops
						lineFleetLbl.Text = if stops
							then string.format("%s · Edit stops (%d/16)", line.id, #stops)
							else string.format(
								"%s · %s · %dc",
								line.id,
								(current.fleet :: RailModelRules.FleetChoice).shortName,
								current.cars
							)
						lineFleetDot.BackgroundColor3 =
							rgbToColor3(if current.fleet then current.fleet.stripePrimary else line.stripePrimary)
						changeFleetBtn.Visible = false
						lineFleetLbl.Size = UDim2.new(1, -24, 1, 0)
						linesFeedbackLbl.Position = UDim2.fromOffset(0, 54)
						drawerScroll.Position = UDim2.fromOffset(0, 76)
						drawerScroll.Size = UDim2.new(1, 0, 1, -78)
						if not st.isError then
							linesFeedbackLbl.Text = if stops
								then "Choose stops below. Use arrows to reorder."
								else "Choose a livery and train length."
							linesFeedbackLbl.TextColor3 = Theme.Colors.textDim
						end
						renderLineEditor(drawerScroll, drawerItems, current, line, st.stations, cb, redraw)
						return
					end
				end
				handle.closeLineEditor()
			end
			changeFleetBtn.Visible = true
			worldPickRow.Visible = true
			lineFleetLbl.Size = UDim2.new(1, -104, 1, 0)
			linesFeedbackLbl.Position = UDim2.fromOffset(0, 102)
			drawerScroll.Position = UDim2.fromOffset(0, 122)
			drawerScroll.Size = UDim2.new(1, 0, 1, -124)
			local order = 0
			lineFleetBar.Visible = not readOnly
			worldPickRow.Visible = not readOnly
			if readOnly then
				linesFeedbackLbl.Position = UDim2.new()
				drawerScroll.Position = UDim2.fromOffset(0, 24)
				drawerScroll.Size = UDim2.new(1, 0, 1, -24)
			else
				local stHeader = Components.label(
					drawerScroll,
					"StHeader",
					"Select 2+ Stations for New Line",
					UDim2.new(1, 0, 0, 22)
				)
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
						local waitPart = if typeof(stn.waitingCommuters) == "number"
							then string.format(" · %d waiting", stn.waitingCommuters)
							else ""
						local rowBtn = Components.button(
							drawerScroll,
							"Station_" .. key,
							(if isSel then "[x] " else "+ ") .. stn.label .. waitPart,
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
							elseif #selectedOrder >= 16 then
								linesFeedbackLbl.Text = "A line can have up to 16 stops."
								linesFeedbackLbl.TextColor3 = Theme.Colors.warning
								return
							else
								selectedStops[key] = { x = stn.anchorX, z = stn.anchorZ }
								table.insert(selectedOrder, key)
							end
							Components.setSelected(rowBtn, selectedStops[key] ~= nil)
							rowBtn.Text = (if selectedStops[key] ~= nil then "[x] " else "+ ") .. stn.label .. waitPart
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
			end

			order = -1000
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
					local lineModelId = line.trainModelId
					local lineCars = line.carCount or 2
					local lineFare = line.ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE
					local lineStripeColor = rgbToColor3(line.stripePrimary)
					local fleetShort = RailModelRules.getFleetChoice(lineModelId).shortName
					local card = Instance.new("Frame")
					card.Name = "Line_" .. line.id
					card.LayoutOrder = order
					card.Size = UDim2.new(1, -8, 0, 180)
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
					statusBar.BackgroundColor3 = lineStripeColor
					statusBar.BorderSizePixel = 0
					Theme.applyCorner(statusBar, Theme.Radius.pill)
					statusBar.Parent = card

					local activeTrn = line.activeTrains or line.trainCount
					local badge = makePill(card, "LineColor", 68, 18, Theme.Colors.bgAlt)
					badge.Position = UDim2.fromOffset(10, 2)
					badge.Text = line.id
					badge.TextTruncate = Enum.TextTruncate.AtEnd
					setStrokeTint(badge, lineStripeColor, Theme.Stroke.strong)
					local titleLbl = Components.label(
						card,
						"Title",
						string.format("%s · %dc", fleetShort, lineCars),
						UDim2.new(1, -174, 0, 18),
						UDim2.fromOffset(86, 2)
					)
					titleLbl.Font = Theme.Font.bold
					titleLbl.TextSize = Theme.TextSize.xs
					titleLbl.TextColor3 = Theme.Colors.text
					titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
					local lineStatus = makePill(card, "StatusPill", 72, 18, Theme.Colors.bgAlt)
					lineStatus.Position = UDim2.new(1, -74, 0, 2)
					lineStatus.Font = Theme.Font.mono
					lineStatus.TextSize = Theme.TextSize.caption
					lineStatus.TextColor3 = statusColor
					lineStatus.Text = string.format("%s %d/%d", line.status, activeTrn, line.trainCount)
					setStrokeTint(lineStatus, statusColor)
					local stopsLbl = Components.label(
						card,
						"Stops",
						line.stopSummary,
						UDim2.new(1, -14, 0, 16),
						UDim2.fromOffset(10, 22)
					)
					stopsLbl.TextSize = Theme.TextSize.caption
					stopsLbl.TextColor3 = Theme.Colors.textDim
					stopsLbl.TextTruncate = Enum.TextTruncate.AtEnd

					local fareText = if lineFare == 0 then "Free" else ("$" .. tostring(lineFare))
					local telemetryText = if lineModelId == "Freight"
						then string.format("Freight · %d/%d trains · +25%% Trade/train", activeTrn, line.trainCount)
						else string.format(
							"Riders %d (%d onboard) · Fare %s · Rev $%d",
							line.ridership or 0,
							line.onboard or 0,
							fareText,
							line.revenue or 0
						)
					local telemLbl = Components.label(
						card,
						"Telemetry",
						telemetryText,
						UDim2.new(1, -14, 0, 16),
						UDim2.fromOffset(10, 40)
					)
					telemLbl.Font = Theme.Font.mono
					telemLbl.TextSize = Theme.TextSize.caption
					telemLbl.TextColor3 = Theme.Colors.accent
					telemLbl.TextTruncate = Enum.TextTruncate.AtEnd

					local trainStatusTxt = line.trainStatusSummary or "Idle"
					local waitTotal = line.waitingCommuters or 0
					local trainStateLbl = Components.label(
						card,
						"TrainStates",
						string.format("Trains: %s · %d waiting", trainStatusTxt, waitTotal),
						UDim2.new(1, -14, 0, 16),
						UDim2.fromOffset(10, 58)
					)
					trainStateLbl.Font = Theme.Font.mono
					trainStateLbl.TextSize = Theme.TextSize.caption
					trainStateLbl.TextColor3 = Theme.Colors.textDim
					trainStateLbl.TextTruncate = Enum.TextTruncate.AtEnd

					local btnRow = Instance.new("Frame")
					btnRow.Name = "Controls"
					btnRow.Position = UDim2.fromOffset(10, 78)
					btnRow.Size = UDim2.new(1, -12, 0, 44)
					btnRow.BackgroundTransparency = 1
					btnRow.Parent = card
					local btnLayout = Instance.new("UIListLayout")
					btnLayout.FillDirection = Enum.FillDirection.Horizontal
					btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
					btnLayout.Padding = UDim.new(0, 4)
					btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
					btnLayout.Parent = btnRow

					local subBtn = Components.button(btnRow, "LessTrains", "-", UDim2.fromOffset(44, 44))
					subBtn.LayoutOrder = 1
					Components.setEnabled(subBtn, line.trainCount > 1, "Each line needs one train")
					Components.tooltip(
						subBtn,
						if line.trainCount > 1 then "Remove a train" else "Each line needs one train"
					)
					subBtn.Activated:Connect(function()
						if line.trainCount > 1 then
							cb.onUpdateLine(line.id, line.trainCount - 1, lineCars, lineFare, lineModelId, nil, nil)
						end
					end)

					local addBtn = Components.button(btnRow, "MoreTrains", "+", UDim2.fromOffset(44, 44))
					addBtn.LayoutOrder = 2
					Components.setEnabled(addBtn, line.trainCount < 3, "Maximum of three trains per line")
					Components.tooltip(
						addBtn,
						if line.trainCount < 3 then "Add a train" else "Maximum of three trains per line"
					)
					addBtn.Activated:Connect(function()
						if line.trainCount < 3 then
							cb.onUpdateLine(line.id, line.trainCount + 1, lineCars, lineFare, lineModelId, nil, nil)
						end
					end)

					local fareBtn = Components.button(btnRow, "Fare", fareText, UDim2.fromOffset(58, 44))
					fareBtn.LayoutOrder = 3
					fareBtn.TextSize = Theme.TextSize.xs
					Components.tooltip(fareBtn, "Cycle ticket price")
					fareBtn.Activated:Connect(function()
						local nextFare = RailSimulationRules.nextTicketPreset(lineFare)
						cb.onUpdateLine(line.id, line.trainCount, lineCars, nextFare, lineModelId, nil, nil)
					end)

					local function edit(stops: boolean)
						editor = {
							id = line.id,
							stops = if stops then table.clone(line.stopAnchors) else nil,
							fleet = if stops then nil else RailModelRules.getFleetChoice(lineModelId),
							cars = lineCars,
						}
						drawerScroll.CanvasPosition = Vector2.zero
						redraw(false)
					end
					local fleetBtn = Components.button(btnRow, "Fleet", "Fleet", UDim2.new(1, -214, 0, 44))
					fleetBtn.LayoutOrder = 4
					fleetBtn.TextSize = Theme.TextSize.xs
					Components.tooltip(fleetBtn, "Choose this line’s livery and car count")
					Components.setEnabled(fleetBtn, not pickActive, "Finish picking stations first")
					fleetBtn.Activated:Connect(function()
						edit(false)
					end)

					local delBtn = Components.button(btnRow, "Delete", "Del", UDim2.fromOffset(48, 44))
					delBtn.LayoutOrder = 5
					delBtn.TextSize = Theme.TextSize.xs
					delBtn.TextColor3 = Theme.Colors.danger
					setStrokeTint(delBtn, Theme.Colors.danger)
					delBtn.Activated:Connect(function()
						cb.onDeleteLine(line.id)
					end)
					local editBtn = Components.button(card, "EditStops", "Edit stops", UDim2.new(1 / 3, -8, 0, 44))
					editBtn.Position = UDim2.fromOffset(10, 126)
					editBtn.TextSize = Theme.TextSize.xs
					Components.setEnabled(editBtn, not pickActive, "Finish picking stations first")
					Components.tooltip(
						editBtn,
						if pickActive then "Finish picking stations first" else "Add, remove or reorder stops"
					)
					editBtn.Activated:Connect(function()
						edit(true)
					end)
					local pattern = line.servicePattern
					local patternBtn = Components.button(card, "Pattern", pattern, UDim2.new(1 / 3, -8, 0, 44))
					patternBtn.Position = UDim2.new(1 / 3, 6, 0, 126)
					patternBtn.TextSize = Theme.TextSize.xs
					Components.setSelected(patternBtn, pattern == "EXPRESS")
					Components.tooltip(
						patternBtn,
						if pattern == "EXPRESS"
							then "Switch to local. Serve every listed stop."
							else "Switch to express. Skip minor intermediate stops."
					)
					patternBtn.Activated:Connect(function()
						cb.onUpdateLine(
							line.id,
							line.trainCount,
							lineCars,
							lineFare,
							lineModelId,
							if pattern == "EXPRESS" then "LOCAL" else "EXPRESS",
							nil
						)
					end)
					local followBtn =
						Components.button(card, "Follow", "Follow", UDim2.new(1 / 3, -8, 0, 44), "primary")
					followBtn.Position = UDim2.new(2 / 3, 2, 0, 126)
					followBtn.TextSize = Theme.TextSize.xs
					Components.setEnabled(
						followBtn,
						activeTrn > 0 and not pickActive,
						if pickActive then "Finish picking stations first" else "No trains running"
					)
					Components.tooltip(
						followBtn,
						if pickActive
							then "Finish picking stations first"
							elseif activeTrn == 0 then "No trains running"
							else "Follow this train. Use Next to cycle the fleet."
					)
					followBtn.Activated:Connect(function()
						cb.onFollowTrain(line.id)
					end)
					if readOnly then
						btnRow.Visible = false
						editBtn.Visible = false
						patternBtn.Visible = false
						followBtn.Text = pattern .. "   ·   Follow train"
						followBtn.Position = UDim2.fromOffset(10, 78)
						followBtn.Size = UDim2.new(1, -12, 0, 44)
						card.Size = UDim2.new(1, -8, 0, 132)
					end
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
