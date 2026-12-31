--!strict
--[[
	Modular left Info Views drawer + compact active-legend card.
	Allows one-click toggling across all 20 overlays with live metrics and gradient key.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CityDashboardRules = require(ReplicatedStorage.Shared.CityDashboardRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local Components = require(script.Parent.Components)

local InfoViewsDrawer = {}

export type InfoViewsDrawerApi = {
	frame: Frame,
	setVisible: (visible: boolean) -> (),
	isVisible: () -> boolean,
	setActiveView: (viewId: string?) -> (),
	update: (state: Types.CityStateSnapshot?) -> (),
}

local CATEGORY_COLORS: { [string]: Color3 } = {
	Utilities = Theme.Colors.warning,
	Mobility = Theme.Colors.accent,
	Planning = Theme.Colors.zoneRes,
	Economy = Theme.Colors.zoneCom,
	Wellbeing = Theme.Colors.success,
	Services = Theme.Colors.info,
	Environment = Theme.Colors.toolTree,
}

local GAP = Theme.Space.sm
local GUTTER = Theme.Layout.safeAreaGutter
local HEADER_HEIGHT = Theme.Target.minTouch
local FILTER_HEIGHT = Theme.Target.minTouch + Theme.Space.xs
local ROW_HEIGHT = 48
local ROW_GAP = 6
local LEGEND_HEIGHT = 128
local TOP = Theme.Layout.topBarHeight + Theme.Space.lg
local BELOW_TRIGGER = TOP + HEADER_HEIGHT + GAP

function InfoViewsDrawer.mount(
	parent: ScreenGui,
	callbacks: {
		onSelectView: (string?) -> (),
		onClose: (() -> ())?,
	}
): InfoViewsDrawerApi
	local activeView: string? = nil
	local activeCategory: string? = nil
	local lastSnap: Types.CityStateSnapshot? = nil
	local viewButtons: { [string]: TextButton } = {}
	local viewCategories: { [string]: string } = {}
	local filterButtons: { [string]: TextButton } = {}

	local drawer = Components.panel(
		parent,
		"InfoViewsDrawer",
		UDim2.fromOffset(376, 392),
		UDim2.fromOffset(Theme.Layout.sidePad, BELOW_TRIGGER),
		true,
		true
	)
	drawer.Visible = false
	drawer.Active = true
	drawer.ZIndex = 20
	Theme.applyPadding(drawer, GAP)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	header.BackgroundTransparency = 1
	header.Parent = drawer

	local title = Components.label(header, "Title", "Info Views", UDim2.new(1, -136, 1, 0), UDim2.fromOffset(4, 0))
	title.Font = Theme.Font.bold
	title.TextSize = Theme.TextSize.lg
	title.TextTruncate = Enum.TextTruncate.AtEnd

	local clearTop = Components.button(header, "ClearView", "Clear", UDim2.fromOffset(60, HEADER_HEIGHT))
	clearTop.Position = UDim2.new(1, -128, 0, 0)
	Components.setEnabled(clearTop, false)

	local closeBtn = Components.button(header, "Close", "Close", UDim2.fromOffset(60, HEADER_HEIGHT))
	closeBtn.Position = UDim2.new(1, -60, 0, 0)

	local filterBar = Components.scrollArea(drawer, "CategoryFilterBar", UDim2.new(1, 0, 0, FILTER_HEIGHT))
	filterBar.ScrollBarThickness = 2
	filterBar.ScrollingDirection = Enum.ScrollingDirection.X
	filterBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterBar.ScrollBarImageColor3 = Theme.Colors.textMuted

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.SortOrder = Enum.SortOrder.LayoutOrder
	filterLayout.Padding = UDim.new(0, ROW_GAP)
	filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	filterLayout.Parent = filterBar

	local gridScroll = Components.scrollArea(drawer, "ViewGridScroll", UDim2.fromScale(1, 1))
	gridScroll.ScrollBarThickness = Theme.Space.xs
	gridScroll.ScrollBarImageColor3 = Theme.Colors.textMuted
	gridScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	local tiles = Instance.new("Frame")
	tiles.Name = "Overlays"
	tiles.BackgroundTransparency = 1
	tiles.Parent = gridScroll

	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(ROW_GAP, ROW_GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = tiles

	for order, def in CityDashboardRules.INFO_VIEWS do
		local btn = Components.button(tiles, "View_" .. def.id, def.shortLabel)
		btn.LayoutOrder = order
		btn.TextSize = Theme.TextSize.caption
		btn.TextWrapped = true
		local bar = Instance.new("Frame")
		bar.Name = "Category"
		bar.AnchorPoint = Vector2.new(0.5, 0)
		bar.Size = UDim2.fromOffset(22, 3)
		bar.Position = UDim2.new(0.5, 0, 0, 5)
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = CATEGORY_COLORS[def.category] or Theme.Colors.accent
		Theme.applyCorner(bar, 2)
		bar.Parent = btn

		btn.Activated:Connect(function()
			local nextView = if activeView == def.id then nil else def.id
			callbacks.onSelectView(nextView)
		end)
		viewButtons[def.id] = btn
		viewCategories[def.id] = def.category
	end

	local legend = Instance.new("Frame")
	legend.Name = "Legend"
	legend.Visible = false
	legend.BackgroundColor3 = Theme.Colors.bg
	legend.BackgroundTransparency = 0.2
	legend.BorderSizePixel = 0
	Theme.applyCorner(legend, Theme.Radius.sm)
	Theme.applyStroke(legend, Theme.Colors.stroke, 1)
	Theme.applyPadding(legend, Theme.Space.sm)
	legend.Parent = drawer

	local legendTitle = Components.label(legend, "Title", "", UDim2.new(0.54, -4, 0, 18))
	legendTitle.Font = Theme.Font.bold
	legendTitle.TextSize = Theme.TextSize.sm
	legendTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local legendMetric = Components.label(legend, "Metric", "", UDim2.new(0.46, 0, 0, 18), UDim2.fromScale(0.54, 0))
	legendMetric.Font = Theme.Font.mono
	legendMetric.TextSize = Theme.TextSize.caption
	legendMetric.TextTruncate = Enum.TextTruncate.AtEnd
	legendMetric.TextXAlignment = Enum.TextXAlignment.Right
	legendMetric.TextColor3 = Theme.Colors.accent

	local meterTrack = Instance.new("Frame")
	meterTrack.Position = UDim2.fromOffset(0, 22)
	meterTrack.Size = UDim2.new(1, 0, 0, 7)
	meterTrack.BackgroundColor3 = Theme.Colors.bgAlt
	meterTrack.BorderSizePixel = 0
	Theme.applyCorner(meterTrack, 3)
	meterTrack.Parent = legend
	local meterFill = Instance.new("Frame")
	meterFill.Size = UDim2.fromScale(0, 1)
	meterFill.BackgroundColor3 = Theme.Colors.accent
	meterFill.BorderSizePixel = 0
	Theme.applyCorner(meterFill, 3)
	meterFill.Parent = meterTrack

	local spectrum = Instance.new("Frame")
	spectrum.Position = UDim2.fromOffset(0, 35)
	spectrum.Size = UDim2.new(1, 0, 0, 6)
	spectrum.BackgroundColor3 = Color3.new(1, 1, 1)
	spectrum.BorderSizePixel = 0
	Theme.applyCorner(spectrum, 3)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.overlayLow),
		ColorSequenceKeypoint.new(0.5, Theme.Colors.overlayMid),
		ColorSequenceKeypoint.new(1, Theme.Colors.overlayHigh),
	})
	grad.Parent = spectrum
	spectrum.Parent = legend

	local lowLbl = Components.label(legend, "Low", "Low", UDim2.fromOffset(120, 14), UDim2.fromOffset(0, 44))
	lowLbl.TextSize = Theme.TextSize.caption
	lowLbl.TextColor3 = Theme.Colors.textMuted
	local highLbl = Components.label(legend, "High", "High", UDim2.fromOffset(120, 14), UDim2.new(1, -120, 0, 44))
	highLbl.TextSize = Theme.TextSize.caption
	highLbl.TextXAlignment = Enum.TextXAlignment.Right
	highLbl.TextColor3 = Theme.Colors.textMuted

	local legendDetail = Components.label(legend, "Detail", "", UDim2.new(1, 0, 0, 50), UDim2.fromOffset(0, 62))
	legendDetail.TextSize = Theme.TextSize.caption
	legendDetail.TextWrapped = true
	legendDetail.TextTruncate = Enum.TextTruncate.AtEnd
	legendDetail.TextYAlignment = Enum.TextYAlignment.Top
	legendDetail.TextColor3 = Theme.Colors.textSecondary

	-- Compact floating legend pill shown at top-left when an overlay is active while drawer is closed
	local pill = Components.panel(
		parent,
		"ActiveInfoViewPill",
		UDim2.fromOffset(276, 60),
		UDim2.fromOffset(Theme.Layout.sidePad, BELOW_TRIGGER),
		true
	)
	pill.Visible = false
	pill.ZIndex = 18
	Theme.applyPadding(pill, Theme.Space.sm)
	local pillTitle = Components.label(pill, "Title", "", UDim2.new(1, -54, 0, 18))
	pillTitle.Font = Theme.Font.bold
	pillTitle.TextSize = Theme.TextSize.xs
	pillTitle.TextTruncate = Enum.TextTruncate.AtEnd
	local pillDetail = Components.label(pill, "Detail", "", UDim2.new(1, -54, 0, 20), UDim2.fromOffset(0, 20))
	pillDetail.TextSize = Theme.TextSize.caption
	pillDetail.TextColor3 = Theme.Colors.textSecondary
	pillDetail.TextTruncate = Enum.TextTruncate.AtEnd
	local pillClear = Components.button(pill, "Off", "Off", UDim2.fromOffset(48, 44))
	pillClear.Position = UDim2.new(1, -48, 0.5, -22)
	pillClear.TextSize = Theme.TextSize.xs
	pillClear.Activated:Connect(function()
		callbacks.onSelectView(nil)
	end)

	local pillOpenHit = Instance.new("TextButton")
	pillOpenHit.Name = "OpenDrawerHit"
	pillOpenHit.Size = UDim2.new(1, -54, 1, 0)
	pillOpenHit.BackgroundTransparency = 1
	pillOpenHit.Text = ""
	pillOpenHit.AutoButtonColor = false
	pillOpenHit.ZIndex = pill.ZIndex + 1
	pillOpenHit.Parent = pill

	local visibleCount = #CityDashboardRules.INFO_VIEWS
	local function fitDrawer()
		local viewport = parent.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		local top = if viewport.Y < 480 then TOP else BELOW_TRIGGER
		local width = math.min(376, viewport.X - 2 * GUTTER)
		local columns = math.clamp(math.floor((width - 20) / 80), 2, 4)
		local rows = math.ceil(visibleCount / columns)
		local gridHeight = rows * (ROW_HEIGHT + ROW_GAP) - ROW_GAP
		local legendSpace = if activeView then LEGEND_HEIGHT + GAP else 0
		local filterSpace = FILTER_HEIGHT + GAP
		local chrome = GAP * 2 + HEADER_HEIGHT + GAP
		local preferred = chrome + filterSpace + gridHeight + Theme.Space.xs + legendSpace
		local height = math.min(preferred, viewport.Y - top - GUTTER)
		drawer.Position = UDim2.fromOffset(Theme.Layout.sidePad, top)
		drawer.Size = UDim2.fromOffset(width, height)
		pill.Position = UDim2.fromOffset(Theme.Layout.sidePad, top)
		pill.Size = UDim2.fromOffset(math.min(276, math.max(180, viewport.X - 2 * GUTTER)), 60)
		grid.FillDirectionMaxCells = columns
		grid.CellSize = UDim2.new(1 / columns, -ROW_GAP, 0, ROW_HEIGHT)

		-- Pin controls when there is room for two rows. Short screens scroll the
		-- filters and live legend with the tiles, keeping Close and Clear in reach.
		local remaining = height - chrome
		local minimumGrid = math.min(gridHeight, 2 * ROW_HEIGHT + ROW_GAP) + Theme.Space.xs
		local pinFilters = remaining >= filterSpace + minimumGrid
		local pinLegend = remaining >= filterSpace + legendSpace + minimumGrid
		local fixedTop = if pinFilters then filterSpace else 0
		local fixedBottom = if pinLegend then legendSpace else 0
		gridScroll.Position = UDim2.fromOffset(0, HEADER_HEIGHT + GAP + fixedTop)
		gridScroll.Size = UDim2.new(1, 0, 0, math.max(1, remaining - fixedTop - fixedBottom))
		local inset = if height < preferred then GAP else 0
		filterBar.Parent = if pinFilters then drawer else gridScroll
		filterBar.Size = UDim2.new(1, if pinFilters then 0 else -inset, 0, FILTER_HEIGHT)
		filterBar.Position = UDim2.fromOffset(0, if pinFilters then HEADER_HEIGHT + GAP else 0)
		local cursor = filterSpace - fixedTop
		legend.Visible = activeView ~= nil
		if legend.Visible then
			legend.Parent = if pinLegend then drawer else gridScroll
			legend.Size = UDim2.new(1, if pinLegend then 0 else -inset, 0, LEGEND_HEIGHT)
			legend.Position = if pinLegend then UDim2.new(0, 0, 1, -LEGEND_HEIGHT) else UDim2.fromOffset(0, cursor)
			cursor += legendSpace - fixedBottom
		end
		tiles.Position = UDim2.fromOffset(2, cursor + 2)
		tiles.Size = UDim2.new(1, -inset - 4, 0, gridHeight)
		gridScroll.CanvasSize = UDim2.fromOffset(0, cursor + gridHeight + Theme.Space.xs)
	end

	local function applyCategoryFilter(category: string?)
		activeCategory = category
		for key, btn in filterButtons do
			Components.setSelected(btn, key == (category or "All"))
		end
		visibleCount = 0
		for id, btn in viewButtons do
			btn.Visible = category == nil or viewCategories[id] == category
			if btn.Visible then
				visibleCount += 1
			end
		end
		fitDrawer()
		gridScroll.CanvasPosition = Vector2.zero
	end

	local categories = {
		"All",
		"Utilities",
		"Services",
		"Mobility",
		"Planning",
		"Economy",
		"Wellbeing",
		"Environment",
	}
	for order, name in categories do
		local size = UDim2.fromOffset(math.max(52, #name * 7 + 20), Theme.Target.minTouch)
		local btn = Components.button(filterBar, "Filter_" .. name, name, size)
		btn.LayoutOrder = order
		btn.TextSize = Theme.TextSize.caption
		filterButtons[name] = btn
		btn.Activated:Connect(function()
			applyCategoryFilter(if name == "All" or name == activeCategory then nil else name)
		end)
	end
	applyCategoryFilter(nil)
	local resize = parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitDrawer)
	drawer.Destroying:Once(function()
		resize:Disconnect()
	end)

	local function refreshLegend()
		if not activeView then
			meterFill.Size = UDim2.fromScale(0, 1)
			pill.Visible = false
			return
		end
		local summary = CityDashboardRules.infoViewSummary(activeView, lastSnap)
		legendTitle.Text = summary.title
		legendMetric.Text = summary.meterLabel
		lowLbl.Text = summary.lowLabel
		highLbl.Text = summary.highLabel
		legendDetail.Text = summary.detail
		TweenService:Create(meterFill, Theme.getTween("fast"), {
			Size = UDim2.fromScale(summary.meter01, 1),
		}):Play()
		pillTitle.Text = summary.title .. " · " .. summary.meterLabel
		pillDetail.Text = summary.detail
		pill.Visible = not drawer.Visible
	end

	clearTop.Activated:Connect(function()
		callbacks.onSelectView(nil)
	end)
	pillOpenHit.Activated:Connect(function()
		drawer.Visible = true
		refreshLegend()
		pill.Visible = false
	end)
	closeBtn.Activated:Connect(function()
		drawer.Visible = false
		pill.Visible = activeView ~= nil
		if callbacks.onClose then
			callbacks.onClose()
		end
	end)

	return {
		frame = drawer,
		setVisible = function(visible: boolean)
			drawer.Visible = visible
			if visible then
				refreshLegend()
				pill.Visible = false
			else
				pill.Visible = activeView ~= nil
			end
		end,
		isVisible = function()
			return drawer.Visible
		end,
		setActiveView = function(viewId: string?)
			local changed = activeView ~= viewId
			activeView = viewId
			if changed then
				Components.setEnabled(clearTop, viewId ~= nil)
				fitDrawer()
				if legend.Parent == gridScroll then
					gridScroll.CanvasPosition = Vector2.zero
				end
			end
			for id, btn in viewButtons do
				Components.setSelected(btn, id == viewId)
				btn.Font = if id == viewId then Theme.Font.bold else Theme.Font.medium
			end
			refreshLegend()
		end,
		update = function(state: Types.CityStateSnapshot?)
			lastSnap = state
			if drawer.Visible or pill.Visible then
				refreshLegend()
			end
		end,
	}
end

return InfoViewsDrawer
