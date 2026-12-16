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
	Environment = Color3.fromRGB(142, 180, 96),
}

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
		UDim2.fromOffset(316, 444),
		UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + 58),
		true
	)
	drawer.Visible = false
	drawer.ZIndex = 20
	Theme.applyPadding(drawer, Theme.Space.sm)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	header.BackgroundTransparency = 1
	header.Parent = drawer

	local title = Components.label(header, "Title", "Info Views", UDim2.new(1, -110, 1, 0))
	title.Font = Theme.Font.bold
	title.TextSize = Theme.TextSize.md

	local clearTop = Components.button(header, "ClearView", "Clear", UDim2.fromOffset(58, Theme.Target.minTouch))
	clearTop.Position = UDim2.new(1, -106, 0, 0)
	clearTop.TextSize = Theme.TextSize.xs

	local closeBtn =
		Components.button(header, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeBtn.Position = UDim2.new(1, -Theme.Target.minTouch, 0, 0)

	local filterBar = Instance.new("ScrollingFrame")
	filterBar.Name = "CategoryFilterBar"
	filterBar.Position = UDim2.fromOffset(0, Theme.Target.minTouch + 4)
	filterBar.Size = UDim2.new(1, 0, 0, 26)
	filterBar.BackgroundTransparency = 1
	filterBar.BorderSizePixel = 0
	filterBar.ScrollBarThickness = 2
	filterBar.ScrollingDirection = Enum.ScrollingDirection.X
	filterBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterBar.CanvasSize = UDim2.fromOffset(0, 0)
	filterBar.Parent = drawer

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.Padding = UDim.new(0, 4)
	filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	filterLayout.Parent = filterBar

	local function applyCategoryFilter(cat: string?)
		activeCategory = cat
		for key, fbtn in filterButtons do
			local isActive = (cat == nil and key == "All") or (cat == key)
			Components.setSelected(fbtn, isActive)
		end
		for id, vbtn in viewButtons do
			vbtn.Visible = (cat == nil) or (viewCategories[id] == cat)
		end
	end

	local filterCategories = {
		"All",
		"Utilities",
		"Services",
		"Mobility",
		"Planning",
		"Economy",
		"Wellbeing",
		"Environment",
	}
	for _, catName in filterCategories do
		local w = math.max(38, #catName * 7 + 12)
		local fbtn = Components.button(filterBar, "Filter_" .. catName, catName, UDim2.fromOffset(w, 22))
		fbtn.TextSize = 10
		filterButtons[catName] = fbtn
		fbtn.Activated:Connect(function()
			applyCategoryFilter(if catName == "All" or activeCategory == catName then nil else catName)
		end)
	end
	Components.setSelected(filterButtons["All"], true)

	local gridScroll = Components.scrollArea(drawer, "ViewGridScroll", UDim2.new(1, 0, 1, -200))
	gridScroll.Position = UDim2.fromOffset(0, Theme.Target.minTouch + 34)

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.25, -5, 0, 46)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = gridScroll

	for order, def in CityDashboardRules.INFO_VIEWS do
		local btn = Components.button(gridScroll, "View_" .. def.id, def.shortLabel, UDim2.fromOffset(68, 46))
		btn.LayoutOrder = order
		btn.TextSize = 11
		btn.TextWrapped = true
		local bar = Instance.new("Frame")
		bar.Size = UDim2.new(0.8, 0, 0, 3)
		bar.Position = UDim2.new(0.1, 0, 0, 3)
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

	grid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		gridScroll.CanvasSize = UDim2.fromOffset(0, grid.AbsoluteContentSize.Y + 6)
	end)

	-- Bottom legend card inside drawer
	local legend = Instance.new("Frame")
	legend.Name = "Legend"
	legend.AnchorPoint = Vector2.new(0, 1)
	legend.Position = UDim2.fromScale(0, 1)
	legend.Size = UDim2.new(1, 0, 0, 114)
	legend.BackgroundColor3 = Theme.Colors.bg
	legend.BackgroundTransparency = 0.2
	legend.BorderSizePixel = 0
	Theme.applyCorner(legend, Theme.Radius.sm)
	Theme.applyStroke(legend, Theme.Colors.stroke, 1)
	Theme.applyPadding(legend, Theme.Space.sm)
	legend.Parent = drawer

	local legendTitle = Components.label(legend, "Title", "Select a city overlay", UDim2.new(1, -92, 0, 18))
	legendTitle.Font = Theme.Font.bold
	legendTitle.TextSize = Theme.TextSize.sm
	legendTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local legendMetric = Components.label(legend, "Metric", "", UDim2.fromOffset(90, 18), UDim2.new(1, -90, 0, 0))
	legendMetric.Font = Theme.Font.mono
	legendMetric.TextSize = 11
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
	lowLbl.TextSize = 10
	lowLbl.TextColor3 = Theme.Colors.textMuted
	local highLbl = Components.label(legend, "High", "High", UDim2.fromOffset(120, 14), UDim2.new(1, -120, 0, 44))
	highLbl.TextSize = 10
	highLbl.TextXAlignment = Enum.TextXAlignment.Right
	highLbl.TextColor3 = Theme.Colors.textMuted

	local legendDetail = Components.label(
		legend,
		"Detail",
		"Tap any overlay above to inspect citywide data.",
		UDim2.new(1, 0, 0, 32),
		UDim2.fromOffset(0, 62)
	)
	legendDetail.TextSize = 11
	legendDetail.TextWrapped = true
	legendDetail.TextYAlignment = Enum.TextYAlignment.Top
	legendDetail.TextColor3 = Theme.Colors.textSecondary

	-- Compact floating legend pill shown at top-left when an overlay is active while drawer is closed
	local pill = Components.panel(
		parent,
		"ActiveInfoViewPill",
		UDim2.fromOffset(244, 58),
		UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + 58),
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
	pillDetail.TextSize = 11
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

	local function refreshLegend()
		if not activeView then
			legendTitle.Text = "Select a city overlay"
			legendMetric.Text = ""
			lowLbl.Text = "Low"
			highLbl.Text = "High"
			legendDetail.Text = "Tap any overlay above to inspect citywide data."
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
			activeView = viewId
			for id, btn in viewButtons do
				Components.setSelected(btn, id == viewId)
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
