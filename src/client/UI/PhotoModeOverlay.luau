--!strict
--[[
	Photo Mode overlay & camera controls mounted inside the single CityHUD ScreenGui.
	Supports camera presets, FOV step controls, gentle auto-orbit, letterbox framing,
	a Harbor Navy city postcard, and up to 3 session camera bookmarks.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraPresetRules = require(ReplicatedStorage.Shared.CameraPresetRules)
local CityDashboardRules = require(ReplicatedStorage.Shared.CityDashboardRules)
local CityProgressionRules = require(ReplicatedStorage.Shared.CityProgressionRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Components = require(script.Parent.Components)

local PhotoModeOverlay = {}

export type Callbacks = {
	onExit: () -> (),
	onPreset: (CameraPresetRules.PresetId) -> (),
	onFovChange: (number) -> (),
	onOrbitChange: (boolean) -> (),
	onSaveBookmark: (number) -> boolean,
	onJumpBookmark: (number) -> boolean,
}

export type OverlayApi = {
	isActive: () -> boolean,
	setActive: (boolean) -> (),
	updateSnapshot: (Types.CityStateSnapshot?, string?) -> (),
	setReducedMotion: (boolean) -> (),
	getFov: () -> number,
	isAutoOrbit: () -> boolean,
}

local function makeLetterboxBar(gui: ScreenGui, name: string, anchorY: number, posYScale: number): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.AnchorPoint = Vector2.new(0, anchorY)
	bar.Position = UDim2.fromScale(0, posYScale)
	bar.Size = UDim2.fromScale(1, CameraPresetRules.LETTERBOX_RATIO)
	bar.BackgroundColor3 = Theme.Colors.bg
	bar.BorderSizePixel = 0
	bar.Active = false
	bar.Visible = false
	bar.ZIndex = 38
	bar.Parent = gui
	return bar
end

function PhotoModeOverlay.mount(gui: ScreenGui, callbacks: Callbacks): OverlayApi
	local state = CameraPresetRules.defaultPhotoState()
	local reducedMotion = Theme.isReducedMotion()
	local savedBookmarks: { [number]: boolean } = {}
	local nextBookmarkSlot = 1
	local lastCityName: string? = nil
	local lastSnapshot: Types.CityStateSnapshot? = nil

	local topBar = makeLetterboxBar(gui, "PhotoTopLetterbox", 0, 0)
	local bottomBar = makeLetterboxBar(gui, "PhotoBottomLetterbox", 1, 1)

	local postcard = Components.panel(
		gui,
		"PhotoPostcard",
		UDim2.fromOffset(320, 66),
		UDim2.new(0, Theme.Space.md, 1, -Theme.Space.md),
		true
	)
	postcard.AnchorPoint = Vector2.new(0, 1)
	postcard.ClipsDescendants = true
	postcard.Visible = false
	postcard.Active = false
	postcard.ZIndex = 40
	Theme.applyPadding(postcard, Theme.Space.sm)

	local postcardStripe = Instance.new("Frame")
	postcardStripe.Name = "AccentStripe"
	postcardStripe.Position = UDim2.fromOffset(-Theme.Space.sm, -Theme.Space.sm)
	postcardStripe.Size = UDim2.new(0, 4, 1, Theme.Space.sm * 2)
	postcardStripe.BackgroundColor3 = Theme.Colors.accentPrimary
	postcardStripe.BorderSizePixel = 0
	postcardStripe.ZIndex = 41
	postcardStripe.Parent = postcard

	local postcardTitle =
		Components.label(postcard, "Title", "New City", UDim2.new(1, -10, 0, 24), UDim2.fromOffset(8, 2))
	postcardTitle.Font = Theme.Font.bold
	postcardTitle.TextSize = Theme.TextSize.lg
	postcardTitle.TextTruncate = Enum.TextTruncate.AtEnd
	postcardTitle.ZIndex = 41

	local postcardSubtitle = Components.label(
		postcard,
		"Subtitle",
		"0 residents · Day 1",
		UDim2.new(1, -10, 0, 20),
		UDim2.fromOffset(8, 28)
	)
	postcardSubtitle.TextColor3 = Theme.Colors.textSecondary
	postcardSubtitle.TextSize = Theme.TextSize.xs
	postcardSubtitle.TextTruncate = Enum.TextTruncate.AtEnd
	postcardSubtitle.ZIndex = 41

	local controlsDock = Components.panel(
		gui,
		"PhotoControlsDock",
		UDim2.fromOffset(372, 0),
		UDim2.new(1, -Theme.Space.md, 1, -Theme.Space.md),
		true
	)
	controlsDock.AnchorPoint = Vector2.new(1, 1)
	controlsDock.AutomaticSize = Enum.AutomaticSize.Y
	controlsDock.Visible = false
	controlsDock.Active = true
	controlsDock.ZIndex = 42
	Theme.applyPadding(controlsDock, Theme.Space.sm)

	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Vertical
	dockLayout.Padding = UDim.new(0, Theme.Space.xs)
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.Parent = controlsDock

	local restoreButton =
		Components.button(gui, "PhotoRestoreControls", "Photo controls", UDim2.fromOffset(132, Theme.Target.minTouch))
	restoreButton.AnchorPoint = Vector2.new(1, 1)
	restoreButton.Position = UDim2.new(1, -Theme.Space.md, 1, -Theme.Space.md)
	restoreButton.Visible = false
	restoreButton.ZIndex = 42
	restoreButton.TextSize = Theme.TextSize.xs

	local function makeRow(name: string, order: number): Frame
		local row = Instance.new("Frame")
		row.Name = name
		row.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
		row.BackgroundTransparency = 1
		row.LayoutOrder = order
		row.ZIndex = 42
		row.Parent = controlsDock

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.Padding = UDim.new(0, Theme.Space.xs)
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Parent = row
		return row
	end

	-- Row 1: Camera presets
	local presetRow = makeRow("PresetsRow", 1)
	local presetButtons: { [CameraPresetRules.PresetId]: TextButton } = {}
	for index, preset in CameraPresetRules.getPresets() do
		local btn = Components.button(presetRow, preset.id, preset.label, UDim2.new(0.25, -3, 0, Theme.Target.minTouch))
		btn.LayoutOrder = index
		btn.TextSize = Theme.TextSize.caption
		btn.ZIndex = 43
		Components.tooltip(btn, preset.description)
		presetButtons[preset.id] = btn
	end

	-- Row 2: Optics & framing
	local opticsRow = makeRow("OpticsRow", 2)
	local opticsItemSize = UDim2.new(1 / 6, -4, 0, Theme.Target.minTouch)
	local fovDownBtn = Components.button(opticsRow, "FovDown", "FOV -", opticsItemSize)
	fovDownBtn.LayoutOrder = 1
	fovDownBtn.TextSize = Theme.TextSize.caption
	fovDownBtn.ZIndex = 43

	local fovReadout = Components.label(opticsRow, "FovValue", "58°", opticsItemSize)
	fovReadout.LayoutOrder = 2
	fovReadout.Font = Theme.Font.mono
	fovReadout.TextSize = Theme.TextSize.sm
	fovReadout.TextXAlignment = Enum.TextXAlignment.Center
	fovReadout.ZIndex = 43

	local fovUpBtn = Components.button(opticsRow, "FovUp", "FOV +", opticsItemSize)
	fovUpBtn.LayoutOrder = 3
	fovUpBtn.TextSize = Theme.TextSize.caption
	fovUpBtn.ZIndex = 43

	local orbitBtn = Components.button(opticsRow, "AutoOrbit", "Orbit", opticsItemSize)
	orbitBtn.LayoutOrder = 4
	orbitBtn.TextSize = Theme.TextSize.caption
	orbitBtn.ZIndex = 43
	Components.tooltip(orbitBtn, "Gentle turntable camera orbit")

	local barsBtn = Components.button(opticsRow, "Letterbox", "Bars", opticsItemSize)
	barsBtn.LayoutOrder = 5
	barsBtn.TextSize = Theme.TextSize.caption
	barsBtn.ZIndex = 43

	local cardBtn = Components.button(opticsRow, "Postcard", "Card", opticsItemSize)
	cardBtn.LayoutOrder = 6
	cardBtn.TextSize = Theme.TextSize.caption
	cardBtn.ZIndex = 43

	-- Row 3: Camera bookmarks
	local bookmarkRow = makeRow("BookmarksRow", 3)
	local saveViewBtn =
		Components.button(bookmarkRow, "SaveView", "Save", UDim2.new(0.25, -3, 0, Theme.Target.minTouch))
	saveViewBtn.LayoutOrder = 1
	saveViewBtn.TextSize = Theme.TextSize.caption
	saveViewBtn.ZIndex = 43
	Components.tooltip(saveViewBtn, "Save current angle to View 1–3")

	local viewButtons: { [number]: TextButton } = {}
	for slot = 1, CameraPresetRules.MAX_BOOKMARKS do
		local btn = Components.button(
			bookmarkRow,
			"View" .. slot,
			"View " .. slot,
			UDim2.new(0.25, -3, 0, Theme.Target.minTouch)
		)
		btn.LayoutOrder = slot + 1
		btn.TextSize = Theme.TextSize.caption
		btn.ZIndex = 43
		viewButtons[slot] = btn
	end

	-- Row 4: Clean screenshot toggle & exit
	local footerRow = makeRow("FooterRow", 4)
	local hideUiBtn = Components.button(footerRow, "HideUi", "Hide UI", UDim2.new(0.5, -2, 0, Theme.Target.minTouch))
	hideUiBtn.LayoutOrder = 1
	hideUiBtn.TextSize = Theme.TextSize.sm
	hideUiBtn.ZIndex = 43

	local exitBtn =
		Components.button(footerRow, "ExitPhoto", "Exit Photo", UDim2.new(0.5, -2, 0, Theme.Target.minTouch), "primary")
	exitBtn.LayoutOrder = 2
	exitBtn.TextSize = Theme.TextSize.sm
	exitBtn.ZIndex = 43

	local function refreshLayoutOffsets()
		local barScale = if state.active and state.letterbox then CameraPresetRules.LETTERBOX_RATIO else 0
		local insetPx = math.floor(gui.AbsoluteSize.Y * barScale + 0.5)
		local bottomOffset = -(Theme.Space.md + insetPx)
		if gui.AbsoluteSize.X > 0 and gui.AbsoluteSize.X < 740 then
			-- On narrow viewports, move postcard to top-left below the top letterbox bar to avoid colliding with PhotoControlsDock
			postcard.AnchorPoint = Vector2.new(0, 0)
			postcard.Position = UDim2.fromOffset(Theme.Space.md, Theme.Space.md + insetPx)
		else
			postcard.AnchorPoint = Vector2.new(0, 1)
			postcard.Position = UDim2.new(0, Theme.Space.md, 1, bottomOffset)
		end
		controlsDock.Position = UDim2.new(1, -Theme.Space.md, 1, bottomOffset)
		restoreButton.Position = UDim2.new(1, -Theme.Space.md, 1, bottomOffset)
	end

	local function refreshPostcardText()
		local levelName: string? = nil
		if lastSnapshot and lastSnapshot.cityStage and typeof(lastSnapshot.cityStage.title) == "string" then
			levelName = lastSnapshot.cityStage.title
		elseif lastSnapshot then
			local buildings = if lastSnapshot.aggregates then lastSnapshot.aggregates.buildingCount else 0
			local xp = CityProgressionRules.computeXp({
				population = lastSnapshot.population or 0,
				roadCount = lastSnapshot.roadCount or 0,
				buildingCount = buildings,
				happiness = lastSnapshot.happiness or 55,
				activeTrains = 0,
			})
			levelName = CityProgressionRules.resolveLevel(xp).title
		end
		local seasonName = if lastSnapshot and lastSnapshot.environment
			then lastSnapshot.environment.seasonName
			else nil
		local info = CameraPresetRules.formatPostcard(
			lastCityName,
			if lastSnapshot then lastSnapshot.population else 0,
			levelName,
			seasonName,
			if lastSnapshot then lastSnapshot.day else 1
		)
		if lastSnapshot and (lastSnapshot.population or 0) > 0 then
			local card = CityDashboardRules.cityReportCard(lastSnapshot)
			postcardTitle.Text = string.format("%s · Grade %s (%d)", info.title, card.grade, card.score)
		else
			postcardTitle.Text = info.title
		end
		postcardSubtitle.Text = info.subtitle
	end

	local function refreshUi()
		topBar.Visible = state.active and state.letterbox
		bottomBar.Visible = state.active and state.letterbox
		postcard.Visible = state.active and state.showPostcard
		controlsDock.Visible = state.active and not state.hideControls
		restoreButton.Visible = state.active and state.hideControls

		fovReadout.Text = tostring(state.fov) .. "°"
		Components.setEnabled(fovDownBtn, state.fov > CameraPresetRules.MIN_FOV)
		Components.setEnabled(fovUpBtn, state.fov < CameraPresetRules.MAX_FOV)

		if reducedMotion and state.autoOrbit then
			state.autoOrbit = false
		end
		Components.setEnabled(orbitBtn, not reducedMotion)
		Components.setSelected(orbitBtn, state.autoOrbit and not reducedMotion)
		Components.setSelected(barsBtn, state.letterbox)
		Components.setSelected(cardBtn, state.showPostcard)

		for id, btn in presetButtons do
			Components.setSelected(btn, state.activePreset == id)
		end

		for slot, btn in viewButtons do
			local hasSaved = savedBookmarks[slot] == true
			Components.setEnabled(btn, hasSaved)
			Components.setSelected(btn, false)
		end

		refreshLayoutOffsets()
	end

	for id, btn in presetButtons do
		btn.Activated:Connect(function()
			local preset = CameraPresetRules.getPreset(id)
			if not preset then
				return
			end
			state.activePreset = id
			state.fov = CameraPresetRules.clampFov(preset.fov)
			callbacks.onPreset(id)
			callbacks.onFovChange(state.fov)
			refreshUi()
		end)
	end

	fovDownBtn.Activated:Connect(function()
		state.activePreset = nil
		state.fov = CameraPresetRules.stepFov(state.fov, -CameraPresetRules.FOV_STEP)
		callbacks.onFovChange(state.fov)
		refreshUi()
	end)

	fovUpBtn.Activated:Connect(function()
		state.activePreset = nil
		state.fov = CameraPresetRules.stepFov(state.fov, CameraPresetRules.FOV_STEP)
		callbacks.onFovChange(state.fov)
		refreshUi()
	end)

	orbitBtn.Activated:Connect(function()
		if reducedMotion then
			return
		end
		state.autoOrbit = not state.autoOrbit
		callbacks.onOrbitChange(state.autoOrbit)
		refreshUi()
	end)

	barsBtn.Activated:Connect(function()
		state.letterbox = not state.letterbox
		refreshUi()
	end)

	cardBtn.Activated:Connect(function()
		state.showPostcard = not state.showPostcard
		refreshUi()
	end)

	saveViewBtn.Activated:Connect(function()
		local slot = nextBookmarkSlot
		if callbacks.onSaveBookmark(slot) then
			savedBookmarks[slot] = true
			nextBookmarkSlot = (slot % CameraPresetRules.MAX_BOOKMARKS) + 1
			refreshUi()
		end
	end)

	for slot, btn in viewButtons do
		btn.Activated:Connect(function()
			if not savedBookmarks[slot] then
				return
			end
			if callbacks.onJumpBookmark(slot) then
				state.activePreset = nil
				refreshUi()
			end
		end)
	end

	hideUiBtn.Activated:Connect(function()
		state.hideControls = true
		refreshUi()
	end)

	restoreButton.Activated:Connect(function()
		state.hideControls = false
		refreshUi()
	end)

	exitBtn.Activated:Connect(function()
		callbacks.onExit()
	end)

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if state.active then
			refreshLayoutOffsets()
		end
	end)

	refreshPostcardText()
	refreshUi()

	return {
		isActive = function()
			return state.active
		end,
		setActive = function(active: boolean)
			state.active = active
			if active then
				state.hideControls = false
				refreshPostcardText()
			else
				state.autoOrbit = false
			end
			refreshUi()
		end,
		updateSnapshot = function(snapshot: Types.CityStateSnapshot?, cityName: string?)
			if snapshot ~= nil then
				lastSnapshot = snapshot
			end
			if cityName ~= nil then
				lastCityName = cityName
			end
			refreshPostcardText()
		end,
		setReducedMotion = function(enabled: boolean)
			reducedMotion = enabled == true
			if reducedMotion and state.autoOrbit then
				state.autoOrbit = false
				callbacks.onOrbitChange(false)
			end
			refreshUi()
		end,
		getFov = function()
			return state.fov
		end,
		isAutoOrbit = function()
			return state.autoOrbit and not reducedMotion
		end,
	}
end

return PhotoModeOverlay
