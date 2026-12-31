--!strict
--[[
	Modern tabbed City Economy & Management window.
	Unifies Overview, Taxation, Services & Utilities, Trade & Specialization,
	and 10-Tier City Progression + Milestones behind existing server remotes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityDashboardRules = require(ReplicatedStorage.Shared.CityDashboardRules)
local CityDemographicsRules = require(ReplicatedStorage.Shared.CityDemographicsRules)
local CityDevelopmentRules = require(ReplicatedStorage.Shared.CityDevelopmentRules)
local CityProgressionRules = require(ReplicatedStorage.Shared.CityProgressionRules)
local Config = require(ReplicatedStorage.Shared.Config)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local EmergencyBondRules = require(ReplicatedStorage.Shared.EmergencyBondRules)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local Components = require(script.Parent.Components)

local CityEconomyPanel = {}

export type TabId = "Overview" | "Taxation" | "Services" | "Policies" | "Trade" | "Progression"

export type CityEconomyPanelApi = {
	frame: Frame,
	open: (tabId: TabId?) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	update: (state: Types.CityStateSnapshot) -> (),
	setMilestones: (list: { Types.MilestoneProgress }) -> (),
}

local TABS: { TabId } = { "Overview", "Taxation", "Services", "Policies", "Trade", "Progression" }

local function toneColor(tone: CityDashboardRules.Tone): Color3
	if tone == "success" then
		return Theme.Colors.success
	elseif tone == "info" then
		return Theme.Colors.info
	elseif tone == "warning" then
		return Theme.Colors.warning
	elseif tone == "danger" then
		return Theme.Colors.danger
	end
	return Theme.Colors.textSecondary
end

function CityEconomyPanel.mount(
	parent: ScreenGui,
	remotes: Remotes.RemoteMap,
	callbacks: {
		onNotify: (string, string?) -> (),
		onSound: (boolean) -> (),
		onRequestMilestones: () -> (),
		onInspectIssue: (string, number, number, boolean) -> (),
	}
): CityEconomyPanelApi
	local activeTab: TabId = "Overview"
	local lastState: Types.CityStateSnapshot? = nil
	local milestones: { Types.MilestoneProgress } = {}
	local draftTaxes = {
		residential = Config.DEFAULT_TAX_RESIDENTIAL,
		commercial = Config.DEFAULT_TAX_COMMERCIAL,
		industrial = Config.DEFAULT_TAX_INDUSTRIAL,
	}
	local taxDirty = false

	local panel =
		Components.panel(parent, "CityEconomyPanel", UDim2.new(1, -24, 1, -24), UDim2.fromScale(0.5, 0.5), true, true)
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Visible = false
	panel.Active = true
	panel.ZIndex = 32
	local sizeCap = panel:FindFirstChildOfClass("UISizeConstraint")
	if sizeCap then
		sizeCap.MaxSize = Vector2.new(660, 540)
	end
	Theme.applyPadding(panel, Theme.Space.md)

	-- Header + Tabs
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	header.BackgroundTransparency = 1
	header.Parent = panel

	local headerTitle = Components.label(header, "Title", "City economy", UDim2.new(1, -184, 1, 0))
	headerTitle.Font = Theme.Font.bold
	headerTitle.TextSize = Theme.TextSize.lg
	headerTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local gradeBadge = Components.label(header, "GradeBadge", "Grade B · 64", UDim2.fromOffset(108, 28))
	gradeBadge.Position = UDim2.new(1, -174, 0.5, -14)
	gradeBadge.BackgroundColor3 = Theme.Colors.accent
	gradeBadge.BackgroundTransparency = 0
	gradeBadge.TextColor3 = Theme.Colors.bg
	gradeBadge.Font = Theme.Font.bold
	gradeBadge.TextSize = Theme.TextSize.xs
	gradeBadge.TextXAlignment = Enum.TextXAlignment.Center
	Theme.applyCorner(gradeBadge, Theme.Radius.pill)

	local closeBtn = Components.button(header, "Close", "Close", UDim2.fromOffset(60, Theme.Target.minTouch))
	closeBtn.Position = UDim2.new(1, -60, 0, 0)

	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "Tabs"
	tabBar.Position = UDim2.fromOffset(0, Theme.Target.minTouch + 4)
	tabBar.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	tabBar.BackgroundTransparency = 1
	tabBar.BorderSizePixel = 0
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.CanvasSize = UDim2.new()
	tabBar.ScrollBarThickness = 2
	tabBar.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local contentTop = Theme.Target.minTouch * 2 + 12
	local bodyScroll = Components.scrollArea(panel, "Body", UDim2.new(1, 0, 1, -contentTop))
	bodyScroll.Position = UDim2.fromOffset(0, contentTop)
	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Parent = bodyScroll
	bodyLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		bodyScroll.CanvasSize = UDim2.fromOffset(0, bodyLayout.AbsoluteContentSize.Y + 12)
	end)

	local tabButtons: { [TabId]: TextButton } = {}
	local tabFrames: { [TabId]: Frame } = {}

	local function makeTabContainer(id: TabId, order: number): Frame
		local tabWidth = math.max(76, #id * 7 + 22)
		local btn = Components.button(tabBar, "Tab_" .. id, id, UDim2.fromOffset(tabWidth, Theme.Target.minTouch))
		btn.LayoutOrder = order
		btn.TextSize = Theme.TextSize.xs
		tabButtons[id] = btn

		local frame = Instance.new("Frame")
		frame.Name = "Content_" .. id
		frame.Size = UDim2.new(1, -6, 0, 0)
		frame.AutomaticSize = Enum.AutomaticSize.Y
		frame.BackgroundTransparency = 1
		frame.Visible = false
		frame.LayoutOrder = 1
		frame.Parent = bodyScroll
		local fl = Instance.new("UIListLayout")
		fl.Padding = UDim.new(0, 8)
		fl.SortOrder = Enum.SortOrder.LayoutOrder
		fl.Parent = frame
		tabFrames[id] = frame
		return frame
	end

	local function makeCard(parentFrame: Frame, order: number, titleText: string): Frame
		local card = Instance.new("Frame")
		card.Name = "Card_" .. order
		card.LayoutOrder = order
		card.Size = UDim2.fromScale(1, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Theme.Colors.bg
		card.BackgroundTransparency = 0.22
		card.BorderSizePixel = 0
		Theme.applyCorner(card, Theme.Radius.sm)
		Theme.applyStroke(card, Theme.Colors.stroke, 1)
		Theme.applyPadding(card, Theme.Space.sm)
		card.Parent = parentFrame
		local cl = Instance.new("UIListLayout")
		cl.Padding = UDim.new(0, 6)
		cl.SortOrder = Enum.SortOrder.LayoutOrder
		cl.Parent = card
		local lbl = Components.label(card, "CardTitle", titleText, UDim2.new(1, 0, 0, 18))
		lbl.Font = Theme.Font.bold
		lbl.TextSize = Theme.TextSize.sm
		lbl.TextColor3 = Theme.Colors.accent
		lbl.LayoutOrder = 0
		return card
	end

	local function makeMeterRow(
		parentFrame: Frame,
		order: number,
		labelText: string,
		fillColor: Color3
	): (TextLabel, Frame)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 26)
		row.BackgroundTransparency = 1
		row.Parent = parentFrame
		local left = Components.label(row, "Left", labelText, UDim2.new(0.6, 0, 0, 16))
		left.TextSize = Theme.TextSize.xs
		local right = Components.label(row, "Right", "0%", UDim2.new(0.4, 0, 0, 16), UDim2.fromScale(0.6, 0))
		right.Font = Theme.Font.mono
		right.TextSize = Theme.TextSize.xs
		right.TextXAlignment = Enum.TextXAlignment.Right
		right.TextColor3 = Theme.Colors.textSecondary
		local track = Instance.new("Frame")
		track.Position = UDim2.fromOffset(0, 18)
		track.Size = UDim2.new(1, 0, 0, 6)
		track.BackgroundColor3 = Theme.Colors.bgAlt
		track.BorderSizePixel = 0
		Theme.applyCorner(track, 3)
		track.Parent = row
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = fillColor
		fill.BorderSizePixel = 0
		Theme.applyCorner(fill, 3)
		fill.Parent = track
		return right, fill
	end

	-- =====================================================================
	-- TAB 1: Overview
	-- =====================================================================
	local fOverview = makeTabContainer("Overview", 1)
	local growthCard = makeCard(fOverview, 0, "Growth outlook")
	local baseline: CityDashboardRules.GrowthReading? = nil
	local function growthLabel(name: string, order: number): TextLabel
		local line = Components.label(growthCard, name, "", UDim2.fromScale(1, 0))
		line.LayoutOrder = order
		line.AutomaticSize = Enum.AutomaticSize.Y
		line.TextWrapped = true
		line.TextSize = Theme.TextSize.sm
		return line
	end
	local advice = growthLabel("Advice", 1)
	local trend = growthLabel("PopulationTrend", 2)
	trend.TextColor3 = Theme.Colors.textSecondary
	local plot = Instance.new("Frame")
	plot.LayoutOrder = 3
	plot.Size = UDim2.new(1, 0, 0, 46)
	plot.BackgroundTransparency = 1
	plot.Parent = growthCard
	local bars: { Frame } = {}
	for index = 1, 24 do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale((index - 1) / 24, 1)
		bar.BackgroundColor3 = Theme.Colors.accentPrimary
		bar.Parent = plot
		table.insert(bars, bar)
	end
	local comparison = growthLabel("Comparison", 4)
	local pin = Components.button(growthCard, "PinGrowth", "Compare from now", UDim2.new(1, 0, 0, 44))
	pin.LayoutOrder = 5
	local issueButtons: { [string]: TextButton } = {}
	for index, service in { "Road", "Power", "Water", "Sewage" } do
		local button = Components.button(growthCard, "Inspect" .. service, "", UDim2.new(1, 0, 0, 46))
		button.LayoutOrder = 5 + index
		button.TextWrapped = true
		button.Visible = false
		issueButtons[service] = button
		button.Activated:Connect(function()
			local issues = lastState and lastState.aggregates.serviceIssues
			local issue = issues and issues[service]
			if issue then
				panel.Visible = false
				callbacks.onInspectIssue(service, issue.x, issue.z, issue.connected)
			end
		end)
	end
	local function updateGrowth(state: Types.CityStateSnapshot)
		local reading = CityDashboardRules.growthReading(state)
		for service, button in issueButtons do
			local issue = reading.issues[service]
			button.Visible = issue ~= nil
			if issue then
				local label = if service == "Road" then "Road access" else service
				button.Text =
					string.format("%s · %d affected · Inspect (%d, %d)", label, issue.count, issue.x, issue.z)
			end
		end
		if baseline and reading.tick < baseline.tick then
			baseline = nil
		end
		advice.Text = reading.advice
		comparison.Text = CityDashboardRules.growthComparison(reading, baseline)
		pin.Text = if baseline then "Clear comparison" else "Compare from now"
		local history = state.history or {}
		local first = math.max(1, #history - #bars + 1)
		local peak = 1
		for i = first, #history do
			peak = math.max(peak, history[i].population)
		end
		plot.Visible = #history >= 2
		trend.Text = if plot.Visible
			then string.format(
				"Population · %d → %d over %d ticks",
				history[first].population,
				history[#history].population,
				history[#history].tick - history[first].tick
			)
			else "Population trend will appear after two samples."
		for index, bar in bars do
			local sample = history[#history - #bars + index]
			bar.Visible = sample ~= nil
			if sample then
				bar.Size = UDim2.new(1 / #bars, -2, sample.population / peak, 0)
			end
		end
	end
	pin.Activated:Connect(function()
		if lastState then
			baseline = if baseline then nil else CityDashboardRules.growthReading(lastState)
			updateGrowth(lastState)
		end
	end)
	local kpiCard = makeCard(fOverview, 1, "City Balance Sheet")
	local kpiText = Components.label(kpiCard, "KpiText", "Waiting for simulation…", UDim2.fromScale(1, 0))
	kpiText.AutomaticSize = Enum.AutomaticSize.Y
	kpiText.TextWrapped = true
	kpiText.Font = Theme.Font.mono
	kpiText.TextSize = Theme.TextSize.xs
	kpiText.TextColor3 = Theme.Colors.textDim
	kpiText.LayoutOrder = 1

	local barCard = makeCard(fOverview, 2, "Cashflow per simulated day")
	local incVal, incFill = makeMeterRow(barCard, 1, "Income", Theme.Colors.success)
	local expVal, expFill = makeMeterRow(barCard, 2, "Upkeep and debt payments", Theme.Colors.danger)
	local ledger = {}
	local function ledgerRow(index: number, label: string)
		local row = Instance.new("Frame")
		row.LayoutOrder = index + 3
		row.Size = UDim2.new(1, 0, 0, 18)
		row.BackgroundColor3 = Theme.Colors.bgAlt
		row.BackgroundTransparency = if index % 2 == 0 then 0.45 else 1
		row.BorderSizePixel = 0
		row.Parent = barCard
		local cells = {}
		for col, name in { label, "Income", "Upkeep", "Net" } do
			local cell = Components.label(
				row,
				"Column" .. col,
				name,
				UDim2.new(0.25, -4, 1, 0),
				UDim2.fromScale((col - 1) / 4, 0)
			)
			cell.TextXAlignment = if col == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
			cell.TextSize = Theme.TextSize.xs
			cell.Font = if col == 1 or index == 0 then Theme.Font.bold else Theme.Font.mono
			cell.TextColor3 = if index == 0 then Theme.Colors.accent else Theme.Colors.textSecondary
			cells[col] = cell
		end
		return cells
	end
	ledgerRow(0, "Category")
	for index, item in CityDashboardRules.cashflow({}, Config.DAYS_PER_TICK) do
		ledger[index] = ledgerRow(index, item.label)
	end
	local railBreakdownLbl = Components.label(barCard, "RailFareBreakdown", "", UDim2.fromScale(1, 0))
	railBreakdownLbl.AutomaticSize = Enum.AutomaticSize.Y
	railBreakdownLbl.TextWrapped = true
	railBreakdownLbl.Font = Theme.Font.mono
	railBreakdownLbl.TextSize = Theme.TextSize.xs
	railBreakdownLbl.TextColor3 = Theme.Colors.accent
	railBreakdownLbl.LayoutOrder = 29
	railBreakdownLbl.Visible = false
	local bondHint = Components.label(barCard, "BondTerms", "", UDim2.fromScale(1, 0))
	bondHint.TextSize = Theme.TextSize.xs
	bondHint.TextWrapped = true
	bondHint.AutomaticSize = Enum.AutomaticSize.Y
	bondHint.LayoutOrder = 30

	local bondBtn =
		Components.button(barCard, "EmergencyBond", "Take Emergency Bond", UDim2.fromOffset(196, Theme.Target.minTouch))
	bondBtn.LayoutOrder = 31
	bondBtn.TextSize = Theme.TextSize.xs
	bondBtn.Activated:Connect(function()
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.TakeEmergencyBond:InvokeServer()
			end)
			if ok and result and result.ok then
				callbacks.onNotify(result.message or "Emergency bond approved", "success")
				callbacks.onSound(true)
			else
				callbacks.onNotify((result and result.message) or "Bond unavailable right now.", "error")
				callbacks.onSound(false)
			end
		end)
	end)

	local happyCard = makeCard(fOverview, 3, "Citizen Happiness Breakdown")
	local happyList = Components.label(happyCard, "Factors", "Collecting factor telemetry…", UDim2.fromScale(1, 0))
	happyList.AutomaticSize = Enum.AutomaticSize.Y
	happyList.TextWrapped = true
	happyList.Font = Theme.Font.mono
	happyList.TextSize = Theme.TextSize.xs
	happyList.TextColor3 = Theme.Colors.textSecondary
	happyList.LayoutOrder = 1

	local demoCard = makeCard(fOverview, 4, "Citizen Demographics & Wealth")
	local eduVal, eduFill = makeMeterRow(demoCard, 1, "Skilled Workforce (Well + Highly Ed.)", Theme.Colors.info)
	local wealthVal, wealthFill = makeMeterRow(demoCard, 2, "Prosperous Households", Theme.Colors.success)
	local demoDetailLbl = Components.label(
		demoCard,
		"DemoDetails",
		"Education and wealth strata update each tick.",
		UDim2.fromScale(1, 0)
	)
	demoDetailLbl.AutomaticSize = Enum.AutomaticSize.Y
	demoDetailLbl.TextWrapped = true
	demoDetailLbl.Font = Theme.Font.mono
	demoDetailLbl.TextSize = 11
	demoDetailLbl.TextColor3 = Theme.Colors.textSecondary
	demoDetailLbl.LayoutOrder = 3

	-- =====================================================================
	-- TAB 2: Taxation
	-- =====================================================================
	local fTax = makeTabContainer("Taxation", 2)
	local taxCard = makeCard(fTax, 1, "Zone Tax Rates (0% - 20%)")
	local taxRows: {
		[string]: {
			rateLbl: TextLabel,
			sentimentLbl: TextLabel,
			revLbl: TextLabel,
			fill: Frame,
		},
	} =
		{}

	local function refreshTaxDraftUI()
		local b = if lastState then lastState.budget else nil
		local configs = {
			{
				key = "residential",
				title = "Residential",
				rev = if b then b.residentialTax else 0,
				col = Theme.Colors.zoneRes,
			},
			{
				key = "commercial",
				title = "Commercial",
				rev = if b then b.commercialTax else 0,
				col = Theme.Colors.zoneCom,
			},
			{
				key = "industrial",
				title = "Industrial",
				rev = if b then b.industrialTax else 0,
				col = Theme.Colors.zoneInd,
			},
		}
		for _, item in configs do
			local ui = taxRows[item.key]
			local rate = (draftTaxes :: any)[item.key] :: number
			local sent = CityDashboardRules.taxSentiment(rate)
			ui.rateLbl.Text = string.format("%d%%", rate)
			ui.sentimentLbl.Text = sent.label
			ui.sentimentLbl.TextColor3 = toneColor(sent.tone)
			ui.revLbl.Text = FormatUtil.money(item.rev) .. "/t"
			ui.fill.Size = UDim2.fromScale(math.clamp(rate / 20, 0, 1), 1)
			ui.fill.BackgroundColor3 = if rate >= 15 then Theme.Colors.danger else item.col
		end
	end

	for order, spec in
		{
			{ key = "residential", title = "Residential", col = Theme.Colors.zoneRes },
			{ key = "commercial", title = "Commercial", col = Theme.Colors.zoneCom },
			{ key = "industrial", title = "Industrial", col = Theme.Colors.zoneInd },
		}
	do
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 56)
		row.BackgroundColor3 = Theme.Colors.bgAlt
		row.BackgroundTransparency = 0.25
		row.BorderSizePixel = 0
		Theme.applyCorner(row, Theme.Radius.sm)
		Theme.applyPadding(row, 6)
		row.Parent = taxCard

		local lbl = Components.label(row, "Zone", spec.title, UDim2.fromOffset(96, 18))
		lbl.Font = Theme.Font.bold
		lbl.TextSize = Theme.TextSize.sm
		local sentLbl =
			Components.label(row, "Sentiment", "Balanced", UDim2.fromOffset(76, 16), UDim2.fromOffset(0, 18))
		sentLbl.TextSize = 11
		local revLbl = Components.label(row, "Rev", "$0/t", UDim2.fromOffset(76, 18), UDim2.fromOffset(98, 0))
		revLbl.Font = Theme.Font.mono
		revLbl.TextSize = 11
		revLbl.TextColor3 = Theme.Colors.textMuted

		local track = Instance.new("Frame")
		track.Position = UDim2.fromOffset(98, 22)
		track.Size = UDim2.new(1, -242, 0, 8)
		track.BackgroundColor3 = Theme.Colors.bg
		track.BorderSizePixel = 0
		Theme.applyCorner(track, 4)
		track.Parent = row
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(0.45, 1)
		fill.BackgroundColor3 = spec.col
		fill.BorderSizePixel = 0
		Theme.applyCorner(fill, 4)
		fill.Parent = track

		local minus = Components.button(row, "Minus", "-1", UDim2.fromOffset(44, 44))
		minus.Position = UDim2.new(1, -138, 0.5, -22)
		minus.TextSize = Theme.TextSize.sm
		local rateLbl = Components.label(row, "Rate", "9%", UDim2.fromOffset(46, 36), UDim2.new(1, -92, 0.5, -18))
		rateLbl.Font = Theme.Font.bold
		rateLbl.TextSize = Theme.TextSize.md
		rateLbl.TextXAlignment = Enum.TextXAlignment.Center
		local plus = Components.button(row, "Plus", "+1", UDim2.fromOffset(44, 44))
		plus.Position = UDim2.new(1, -44, 0.5, -22)
		plus.TextSize = Theme.TextSize.sm

		local key = spec.key
		minus.Activated:Connect(function()
			taxDirty = true
			(draftTaxes :: any)[key] = CityDashboardRules.stepTaxRate((draftTaxes :: any)[key], -1)
			refreshTaxDraftUI()
		end)
		plus.Activated:Connect(function()
			taxDirty = true
			(draftTaxes :: any)[key] = CityDashboardRules.stepTaxRate((draftTaxes :: any)[key], 1)
			refreshTaxDraftUI()
		end)
		taxRows[key] = { rateLbl = rateLbl, sentimentLbl = sentLbl, revLbl = revLbl, fill = fill }
	end

	local taxActions = Instance.new("Frame")
	taxActions.LayoutOrder = 10
	taxActions.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	taxActions.BackgroundTransparency = 1
	taxActions.Parent = taxCard
	local applyTaxesBtn = Components.button(
		taxActions,
		"ApplyTax",
		"Apply Tax Rates",
		UDim2.fromOffset(170, Theme.Target.minTouch),
		"primary"
	)
	applyTaxesBtn.Activated:Connect(function()
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.SetTaxRates:InvokeServer(
					draftTaxes.residential,
					draftTaxes.commercial,
					draftTaxes.industrial
				)
			end)
			if ok and result and result.ok ~= false then
				taxDirty = false
				callbacks.onNotify("Tax rates updated", "success")
				callbacks.onSound(true)
			else
				callbacks.onNotify((result and result.message) or "Could not update taxes.", "error")
				callbacks.onSound(false)
			end
		end)
	end)
	local resetTaxesBtn =
		Components.button(taxActions, "ResetTax", "Reset Defaults", UDim2.fromOffset(140, Theme.Target.minTouch))
	resetTaxesBtn.Position = UDim2.fromOffset(180, 0)
	resetTaxesBtn.Activated:Connect(function()
		taxDirty = true
		draftTaxes.residential = Config.DEFAULT_TAX_RESIDENTIAL
		draftTaxes.commercial = Config.DEFAULT_TAX_COMMERCIAL
		draftTaxes.industrial = Config.DEFAULT_TAX_INDUSTRIAL
		refreshTaxDraftUI()
	end)

	-- =====================================================================
	-- TAB 3: Services & Utilities
	-- =====================================================================
	local fServices = makeTabContainer("Services", 3)
	local svcCard = makeCard(fServices, 1, "Public Service Budgets (50% - 150%)")
	local drafts: { [string]: number } = {}
	local svcRows: { [string]: { coverage: TextLabel, render: (number) -> () } } = {}
	local fundingHint = Components.label(
		svcCard,
		"FundingHint",
		"Funding changes capacity, reach, upkeep and morale. Safety funds both fire and police. Water includes sewage. At 125%, utility crews reach two cells.",
		UDim2.fromScale(1, 0)
	)
	fundingHint.AutomaticSize = Enum.AutomaticSize.Y
	fundingHint.TextWrapped = true
	fundingHint.TextColor3 = Theme.Colors.textSecondary
	fundingHint.TextSize = Theme.TextSize.xs
	fundingHint.LayoutOrder = 1
	local applyFunding =
		Components.button(svcCard, "ApplyFunding", "Apply funding", UDim2.fromOffset(180, Theme.Target.minTouch))
	applyFunding.LayoutOrder = 20
	local pending = false
	local function syncFundingButton()
		Components.setEnabled(
			applyFunding,
			not pending and next(drafts) ~= nil,
			if pending then "Updating budgets…" else "Move a slider to change funding"
		)
	end
	syncFundingButton()
	for order, key in CityDashboardRules.fundingCategories do
		local function draft(value: number)
			drafts[key] = CityDashboardRules.stepServiceBudget(value, 0)
			syncFundingButton()
		end
		local function format(value: number)
			return string.format("%.0f%%", CityDashboardRules.stepServiceBudget(value, 0) * 100)
		end
		local row, render = Components.slider(svcCard, "Fund" .. key, key, 0.5, 1.5, 1, format, draft)
		row.LayoutOrder = order + 1
		row.Size = UDim2.new(1, -118, 0, 72)
		local coverage = Components.label(row, "Coverage", "", UDim2.fromOffset(140, 22), UDim2.new(1, -30, 0, 0))
		coverage.TextSize = Theme.TextSize.xs
		coverage.TextColor3 = Theme.Colors.textSecondary
		coverage.TextXAlignment = Enum.TextXAlignment.Right
		svcRows[key] = { coverage = coverage, render = render }
		for idx, step in { -0.05, 0.05 } do
			local btn = Components.button(row, "Step" .. idx, if step > 0 then "+" else "−", UDim2.fromOffset(44, 44))
			btn.Position = UDim2.new(1, 18 + (idx - 1) * 50, 0, 28)
			btn.Activated:Connect(function()
				local svc = if lastState then lastState.services else nil
				local current = drafts[key] or (if svc then CityDashboardRules.fundingFor(svc.budgets, key) else 1)
				draft(current + step)
				render(drafts[key])
			end)
		end
	end
	applyFunding.Activated:Connect(function()
		if pending or not next(drafts) then
			return
		end
		pending = true
		syncFundingButton()
		local sent = table.clone(drafts)
		local ok, result = pcall(function()
			return remotes.SetServiceBudgets:InvokeServer(sent)
		end)
		pending = false
		if ok and result and result.ok then
			if lastState and lastState.services then
				lastState.services.budgets = result.budgets
			end
			for key, value in sent do
				if drafts[key] == value then
					drafts[key] = nil
					svcRows[key].render(CityDashboardRules.fundingFor(result.budgets, key))
				end
			end
			callbacks.onNotify("Funding updated. Coverage refreshes next simulation day.", "success")
			callbacks.onSound(true)
		else
			callbacks.onNotify((ok and result and result.message) or "Funding update failed.", "error")
			callbacks.onSound(false)
		end
		syncFundingButton()
	end)

	local utilCard = makeCard(fServices, 2, "Utility Grid Supply & Demand")
	local powLbl, powFill = makeMeterRow(utilCard, 1, "Power Grid", Theme.Colors.warning)
	local watLbl, watFill = makeMeterRow(utilCard, 2, "Water Supply", Theme.Colors.info)
	local sewLbl, sewFill = makeMeterRow(utilCard, 3, "Sewage Treatment", Theme.Colors.success)

	-- =====================================================================
	-- TAB 4: Trade & Specialization
	-- =====================================================================
	-- =====================================================================
	-- TAB 4: Policies (Citywide Ordinances)
	-- =====================================================================
	local fPolicies = makeTabContainer("Policies", 4)
	local policyCard = makeCard(fPolicies, 1, "Citywide Ordinances & Policies")
	local policyHint = Components.label(
		policyCard,
		"PolicyHint",
		"Toggle citywide programs to trade treasury upkeep or output for growth and happiness.",
		UDim2.fromScale(1, 0)
	)
	policyHint.AutomaticSize = Enum.AutomaticSize.Y
	policyHint.TextWrapped = true
	policyHint.TextSize = 11
	policyHint.TextColor3 = Theme.Colors.textSecondary
	policyHint.LayoutOrder = 1

	local policyRows: { [string]: { btn: TextButton, status: TextLabel } } = {}
	for idx, pol in CityDevelopmentRules.POLICIES do
		local pRow = Instance.new("Frame")
		pRow.LayoutOrder = idx + 1
		pRow.Size = UDim2.new(1, 0, 0, 56)
		pRow.BackgroundColor3 = Theme.Colors.surfaceRaised
		pRow.BackgroundTransparency = 0.25
		pRow.BorderSizePixel = 0
		Theme.applyCorner(pRow, Theme.Radius.sm)
		Theme.applyPadding(pRow, 6)
		pRow.Parent = policyCard

		local pTitle = Components.label(pRow, "Name", pol.title, UDim2.new(1, -110, 0, 18))
		pTitle.Font = Theme.Font.bold
		pTitle.TextSize = Theme.TextSize.xs

		local pDesc =
			Components.label(pRow, "Desc", pol.description, UDim2.new(1, -110, 0, 26), UDim2.fromOffset(0, 18))
		pDesc.TextSize = 10
		pDesc.TextWrapped = true
		pDesc.TextColor3 = Theme.Colors.textSecondary

		local pBtn = Components.button(pRow, "Toggle_" .. pol.id, "Enable", UDim2.fromOffset(96, Theme.Target.minTouch))
		pBtn.Position = UDim2.new(1, -96, 0.5, -Theme.Target.minTouch / 2)
		pBtn.TextSize = Theme.TextSize.xs
		local policyId = pol.id
		pBtn.Activated:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.ToggleCityPolicy:InvokeServer(policyId)
				end)
				if ok and result and result.ok then
					callbacks.onNotify(result.message or pol.title, "info")
					callbacks.onSound(true)
				else
					callbacks.onNotify((result and result.message) or "Policy update failed.", "error")
					callbacks.onSound(false)
				end
			end)
		end)
		policyRows[pol.id] = { btn = pBtn, status = pTitle }
	end

	-- =====================================================================
	-- TAB 5: Trade & Specialization
	-- =====================================================================
	local fTrade = makeTabContainer("Trade", 5)
	local specCard = makeCard(fTrade, 1, "City Economic Specialization")
	local specGrid = Instance.new("Frame")
	specGrid.LayoutOrder = 1
	specGrid.Size = UDim2.fromScale(1, 0)
	specGrid.AutomaticSize = Enum.AutomaticSize.Y
	specGrid.BackgroundTransparency = 1
	specGrid.Parent = specCard
	local specLayout = Instance.new("UIGridLayout")
	specLayout.CellSize = UDim2.new(0.5, -4, 0, 48)
	specLayout.CellPadding = UDim2.fromOffset(6, 6)
	specLayout.SortOrder = Enum.SortOrder.LayoutOrder
	specLayout.Parent = specGrid
	local specButtons: { [string]: TextButton } = {}
	for id, def in EconomyConfig.SPECIALIZATIONS do
		local specId = id
		local btn = Components.button(specGrid, "Spec_" .. id, def.displayName, UDim2.fromOffset(180, 48))
		btn.TextSize = Theme.TextSize.xs
		btn.TextWrapped = true
		btn.Activated:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.SetSpecialization:InvokeServer(specId)
				end)
				if ok and result and result.ok then
					callbacks.onNotify(result.message or def.displayName, "success")
					callbacks.onSound(true)
				else
					callbacks.onNotify((result and result.message) or "Could not update specialization.", "error")
				end
			end)
		end)
		specButtons[id] = btn
	end

	local tradeCard = makeCard(fTrade, 2, "External Trade & Supply Chain")
	local prodVal, prodFill = makeMeterRow(tradeCard, 1, "Goods Production Balance", Theme.Colors.accent)
	local tradeBody = Components.label(tradeCard, "TradeBody", "Waiting for simulation…", UDim2.fromScale(1, 0))
	tradeBody.AutomaticSize = Enum.AutomaticSize.Y
	tradeBody.TextWrapped = true
	tradeBody.Font = Theme.Font.mono
	tradeBody.TextSize = Theme.TextSize.xs
	tradeBody.TextColor3 = Theme.Colors.textSecondary
	tradeBody.LayoutOrder = 2
	local autoTradeBtn =
		Components.button(tradeCard, "AutoTrade", "Toggle Auto-Trade", UDim2.fromOffset(170, Theme.Target.minTouch))
	autoTradeBtn.LayoutOrder = 3
	autoTradeBtn.TextSize = Theme.TextSize.xs
	autoTradeBtn.Activated:Connect(function()
		task.spawn(function()
			local cur = if lastState and lastState.trade then lastState.trade.autoTrade else true
			local ok, result = pcall(function()
				return remotes.SetAutoTrade:InvokeServer(not cur)
			end)
			if ok and result and result.ok then
				callbacks.onNotify(result.message or "Auto-Trade updated", "info")
			else
				callbacks.onNotify((result and result.message) or "Trade update failed.", "error")
			end
		end)
	end)

	-- =====================================================================
	-- TAB 6: Progression, Development Tree & Milestones
	-- =====================================================================
	local fProg = makeTabContainer("Progression", 6)
	local rankCard = makeCard(fProg, 1, "City Level & XP Progression")
	local rankBanner = Components.label(rankCard, "Banner", "Lv.1 · Tiny Village (0 XP)", UDim2.new(1, 0, 0, 20))
	rankBanner.Font = Theme.Font.bold
	rankBanner.TextSize = Theme.TextSize.md
	rankBanner.LayoutOrder = 1
	local rankVal, rankFill = makeMeterRow(rankCard, 2, "Next Rank Progress", Theme.Colors.accent)
	local ladderLbl = Components.label(rankCard, "Ladder", "", UDim2.fromScale(1, 0))
	ladderLbl.AutomaticSize = Enum.AutomaticSize.Y
	ladderLbl.TextWrapped = true
	ladderLbl.Font = Theme.Font.mono
	ladderLbl.TextSize = 11
	ladderLbl.TextColor3 = Theme.Colors.textSecondary
	ladderLbl.LayoutOrder = 3

	local devCard = makeCard(fProg, 2, "City Development Tree")
	local devSummary = Components.label(devCard, "Points", "Development Points: 0 available", UDim2.new(1, 0, 0, 18))
	devSummary.Font = Theme.Font.bold
	devSummary.TextSize = Theme.TextSize.xs
	devSummary.TextColor3 = Theme.Colors.accent
	devSummary.LayoutOrder = 1
	local devButtons: { [string]: TextButton } = {}
	local branches = Instance.new("Frame")
	branches.BackgroundTransparency = 1
	branches.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	branches.LayoutOrder = 2
	branches.Parent = devCard
	local branchBtns: { [string]: TextButton } = {}
	local devRows: { [string]: Frame } = {}
	local function selectBranch(selected: string)
		for branch, btn in branchBtns do
			Components.setSelected(btn, selected == branch)
		end
		for _, node in CityDevelopmentRules.NODES do
			devRows[node.id].Visible = selected == node.branch
		end
	end
	for index, branch in { "Transit", "Utilities", "Services", "Economy" } do
		local btn = Components.button(branches, branch, branch, UDim2.new(0.25, -4, 1, 0))
		btn.Position = UDim2.fromScale((index - 1) / 4, 0)
		btn.TextSize = Theme.TextSize.xs
		btn.Activated:Connect(function()
			selectBranch(branch)
		end)
		branchBtns[branch] = btn
	end
	for idx, node in CityDevelopmentRules.NODES do
		local nRow = Instance.new("Frame")
		devRows[node.id] = nRow
		nRow.LayoutOrder = idx + 2
		nRow.Size = UDim2.new(1, 0, 0, 84)
		nRow.BackgroundColor3 = Theme.Colors.surfaceRaised
		nRow.BackgroundTransparency = 0.25
		nRow.BorderSizePixel = 0
		Theme.applyCorner(nRow, Theme.Radius.sm)
		Theme.applyPadding(nRow, 6)
		nRow.Parent = devCard

		local nTitle = Components.label(
			nRow,
			"Title",
			string.format("%s  ·  %d DP", node.title, node.costPoints),
			UDim2.new(1, -118, 0, 18)
		)
		nTitle.Font = Theme.Font.bold
		nTitle.TextSize = Theme.TextSize.sm

		local nDesc =
			Components.label(nRow, "Desc", node.description, UDim2.new(1, -118, 0, 34), UDim2.fromOffset(0, 18))
		nDesc.TextSize = Theme.TextSize.xs
		nDesc.TextWrapped = true
		nDesc.TextColor3 = Theme.Colors.textSecondary
		local prereqs = {}
		for _, id in node.requires do
			local prior = CityDevelopmentRules.getNode(id)
			table.insert(prereqs, if prior then prior.title else id)
		end
		local requirement = Components.label(
			nRow,
			"Path",
			if #prereqs == 0 then "Branch entry" else "↳ Requires " .. table.concat(prereqs, " + "),
			UDim2.new(1, -118, 0, 18),
			UDim2.fromOffset(0, 54)
		)
		requirement.TextSize = Theme.TextSize.xs
		requirement.TextColor3 = Theme.Colors.accent

		local nBtn = Components.button(
			nRow,
			"Unlock_" .. node.id,
			string.format("Unlock (%d)", node.costPoints),
			UDim2.fromOffset(106, Theme.Target.minTouch)
		)
		nBtn.Position = UDim2.new(1, -106, 0.5, -Theme.Target.minTouch / 2)
		nBtn.TextSize = 11
		local nodeId = node.id
		nBtn.Activated:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.UnlockDevelopmentNode:InvokeServer(nodeId)
				end)
				if ok and result and result.ok then
					callbacks.onNotify(result.message or node.title, "success")
					callbacks.onSound(true)
				else
					callbacks.onNotify((result and result.message) or "Cannot unlock node yet.", "warning")
					callbacks.onSound(false)
				end
			end)
		end)
		devButtons[node.id] = nBtn
	end
	selectBranch("Transit")

	local mileCard = makeCard(fProg, 3, "Active City Milestones")
	local mileList = Components.label(mileCard, "Miles", "Loading milestones…", UDim2.fromScale(1, 0))
	mileList.AutomaticSize = Enum.AutomaticSize.Y
	mileList.TextWrapped = true
	mileList.Font = Theme.Font.mono
	mileList.TextSize = Theme.TextSize.xs
	mileList.TextColor3 = Theme.Colors.textSecondary
	mileList.LayoutOrder = 1

	local function refreshAll(state: Types.CityStateSnapshot?)
		if not state then
			return
		end
		local a = state.aggregates
		local b = state.budget
		local card = CityDashboardRules.cityReportCard(state)
		gradeBadge.Text = string.format("Grade %s · %d", card.grade, card.score)
		gradeBadge.BackgroundColor3 = if card.tone == "success"
			then Theme.Colors.success
			elseif card.tone == "warning" then Theme.Colors.warning
			elseif card.tone == "danger" then Theme.Colors.danger
			else Theme.Colors.accent
		gradeBadge.TextColor3 = Theme.Colors.bg
		if not taxDirty and state.taxRates then
			draftTaxes.residential = state.taxRates.residential
			draftTaxes.commercial = state.taxRates.commercial
			draftTaxes.industrial = state.taxRates.industrial
		end

		if activeTab == "Overview" then
			updateGrowth(state)
			local popDelta = state.populationDelta or 0
			kpiText.Text = string.format(
				"Treasury: %s  |  Operating net: %s/tick (%s/min)\nPopulation: %d (%+d)  |  Happiness: %d%%  |  Unemployed: %d",
				FormatUtil.money(state.money),
				FormatUtil.signedMoney(b.netIncome),
				FormatUtil.signedMoney(b.netPerMinute),
				state.population,
				popDelta,
				math.floor(state.happiness + 0.5),
				a.unemployment
			)
			local rows = CityDashboardRules.cashflow(b, Config.DAYS_PER_TICK)
			local daily = rows[#rows - 1]
			local shares = CityDashboardRules.incomeExpenseShares(daily.income, daily.upkeep)
			incVal.Text = FormatUtil.money(daily.income)
			incFill.Size = UDim2.fromScale(shares.incomeShare, 1)
			expVal.Text = FormatUtil.money(daily.upkeep)
			expFill.Size = UDim2.fromScale(shares.expenseShare, 1)
			for i, item in rows do
				local cells = ledger[i]
				cells[2].Text = string.format("$%.2f", item.income)
				cells[3].Text = string.format("$%.2f", item.upkeep)
				cells[4].Text = string.format("%+.2f", item.net)
				cells[4].TextColor3 = if item.net < 0
					then Theme.Colors.danger
					elseif item.net > 0 then Theme.Colors.success
					else Theme.Colors.textMuted
			end
			local railFares = b.railTicketRevenue or 0
			local drvBonuses = b.driverBonusRevenue or 0
			if railFares > 0 or drvBonuses > 0 then
				railBreakdownLbl.Visible = true
				railBreakdownLbl.Text =
					string.format("Rail breakdown: Fares +$%.0f · Driver bonuses +$%.0f", railFares, drvBonuses)
			else
				railBreakdownLbl.Visible = false
			end
			local debt = EmergencyBondRules.normalize(b.bondRemaining, b.bondsTaken)
			local eligible, reason = EmergencyBondRules.canIssue(debt, state.money, b.totalIncome)
			Components.setEnabled(bondBtn, eligible)
			bondHint.Text = if debt.remaining > 0
				then "Emergency bond outstanding  " .. FormatUtil.money(debt.remaining)
				elseif eligible then string.format(
					"Borrow %s once. Repay %s from %.0f%% of gross income.",
					FormatUtil.money(EmergencyBondRules.PRINCIPAL),
					FormatUtil.money(EmergencyBondRules.TOTAL_OWED),
					100 * EmergencyBondRules.REPAY_SHARE
				)
				else reason
			local top = CityDashboardRules.topFactors(state.happinessFactors, 8)
			if #top > 0 then
				local lines = {}
				for _, f in top do
					table.insert(lines, string.format("%+.1f  %s", f.delta, f.label))
				end
				happyList.Text = table.concat(lines, "\n")
			else
				happyList.Text = table.concat(state.happinessReasons or {}, "\n")
			end
			local svcEdu = if state.services then state.services.educationLevel else 40
			local empRate = if a.availableWorkers > 0
				then math.clamp(a.totalJobsFilled / a.availableWorkers, 0, 1)
				else 0.7
			local avgTax = if state.taxRates
				then (state.taxRates.residential + state.taxRates.commercial + state.taxRates.industrial) / 3
				else 9
			local eduStrata = CityDemographicsRules.computeEducationStrata(svcEdu, state.population or 0)
			local wealthStrata =
				CityDemographicsRules.computeWealthStrata(state.avgLandValue, empRate, avgTax, state.population or 0)
			eduVal.Text = string.format("%d%%", math.floor(eduStrata.skilledShare * 100 + 0.5))
			eduFill.Size = UDim2.fromScale(eduStrata.skilledShare, 1)
			wealthVal.Text = string.format(
				"%s (%d%%)",
				wealthStrata.livingStandard,
				math.floor(wealthStrata.prosperousShare * 100 + 0.5)
			)
			wealthFill.Size = UDim2.fromScale(wealthStrata.prosperousShare, 1)
			demoDetailLbl.Text = string.format(
				"Education: Uned %d · Ed %d · Well %d · High %d\nHouseholds: Modest %d · Comfortable %d · Wealthy %d",
				eduStrata.uneducated,
				eduStrata.educated,
				eduStrata.wellEducated,
				eduStrata.highlyEducated,
				wealthStrata.modest,
				wealthStrata.comfortable,
				wealthStrata.wealthy
			)
		elseif activeTab == "Taxation" then
			refreshTaxDraftUI()
		elseif activeTab == "Services" then
			local svc = state.services
			if svc then
				local function served(network: Types.UtilityNetworkStats?): number
					return if network and network.demand > 0 then network.supplied / network.demand else 0
				end
				local covMap = {
					Power = served(if state.utilities then state.utilities.power else nil),
					Water = served(if state.utilities then state.utilities.water else nil),
					Transit = if state.traffic then state.traffic.transitCoverage or 0 else 0,
					Safety = (svc.fireCoverageShare + svc.policeCoverageShare) / 2,
					Healthcare = svc.healthcareCoverageShare,
					Education = svc.educationCoverageShare,
					Waste = svc.wasteCoverageShare,
				}
				for key, ui in svcRows do
					ui.render(drafts[key] or CityDashboardRules.fundingFor(svc.budgets, key))
					ui.coverage.Text = string.format("%.0f%% coverage", math.clamp(covMap[key] or 0, 0, 1) * 100)
				end
			end
			local util = state.utilities
			if util then
				local function syncUtil(net: Types.UtilityNetworkStats?, lbl: TextLabel, fill: Frame, unit: string)
					if not net then
						return
					end
					local ratio = if net.demand > 0 then math.clamp(net.supplied / net.demand, 0, 1) else 1
					lbl.Text = string.format("%d / %d %s", math.floor(net.generation), math.floor(net.demand), unit)
					fill.Size = UDim2.fromScale(ratio, 1)
				end
				syncUtil(util.power, powLbl, powFill, "MW")
				syncUtil(util.water, watLbl, watFill, "kL")
				syncUtil(util.sewage, sewLbl, sewFill, "kL")
			end
		elseif activeTab == "Policies" then
			local polMap = if state.economyPolicy and state.economyPolicy.cityPolicies
				then state.economyPolicy.cityPolicies
				else {}
			for _, pol in CityDevelopmentRules.POLICIES do
				local ui = policyRows[pol.id]
				if ui then
					local active = polMap[pol.id] == true
					ui.btn.Text = if active then "ACTIVE" else "Enable"
					Components.setSelected(ui.btn, active)
				end
			end
		elseif activeTab == "Trade" then
			local curSpec = if state.economyPolicy then state.economyPolicy.specialization else "Balanced"
			for id, btn in specButtons do
				Components.setSelected(btn, id == curSpec)
			end
			local lines = {}
			if state.trade then
				table.insert(
					lines,
					string.format(
						"Auto-Trade: %s  |  Exports %s (%d) · Imports %s (%d)",
						if state.trade.autoTrade then "ON" else "OFF",
						FormatUtil.money(state.trade.exportRevenue),
						state.trade.exportUnits,
						FormatUtil.money(state.trade.importCost),
						state.trade.importUnits
					)
				)
			end
			if state.supplyChain then
				table.insert(lines, "Supply: " .. state.supplyChain.shortageNote)
			end
			if state.localGoodsLedger then
				local g = state.localGoodsLedger
				table.insert(
					lines,
					string.format(
						"Local goods: produced %d · dispatched %d · delivered %d · sold %d",
						g.produced,
						g.dispatched,
						g.delivered,
						g.sold
					)
				)
				table.insert(
					lines,
					string.format(
						"%d units in storage · %d on vans · %d returned to producers",
						g.stock,
						g.inTransit,
						g.returned
					)
				)
			end
			tradeBody.Text = table.concat(lines, "\n")
			local producedUnits = if state.localGoodsLedger
				then state.localGoodsLedger.produced
				elseif state.trade then state.trade.exportUnits
				else 0
			local consumedUnits = if state.localGoodsLedger
				then state.localGoodsLedger.sold
				elseif state.trade then state.trade.importUnits
				else 0
			local prodBal = CityDemographicsRules.computeProductionBalance(producedUnits, consumedUnits)
			prodVal.Text = string.format("%s (%+d)", prodBal.status, prodBal.net)
			prodFill.Size = UDim2.fromScale(prodBal.ratio01, 1)
			prodFill.BackgroundColor3 = if prodBal.status == "Surplus"
				then Theme.Colors.success
				elseif prodBal.status == "Balanced" then Theme.Colors.info
				else Theme.Colors.warning
		elseif activeTab == "Progression" then
			local xp = state.cityXp
				or CityProgressionRules.computeXp({
					population = state.population or 0,
					roadCount = state.roadCount or 0,
					buildingCount = a.buildingCount,
					happiness = state.happiness or 55,
				})
			local lvl = CityProgressionRules.resolveLevel(xp)
			rankBanner.Text = string.format("Lv.%d · %s (%d XP)", lvl.level, lvl.title, lvl.xp)
			rankVal.Text = if lvl.isMax then "MAX" else string.format("%d / %d XP", lvl.xp, lvl.nextXp)
			rankFill.Size = UDim2.fromScale(lvl.progress01, 1)
			local nextRank = CityProgressionRules.nextMilestonePreview(lvl)
			ladderLbl.Text = if nextRank.nextTitle
				then string.format(
					"%s  ·  %d XP to go  ·  %s grant",
					nextRank.nextTitle,
					nextRank.xpRemaining,
					FormatUtil.money(nextRank.nextGrantMoney)
				)
				else "Highest milestone reached"

			local unlockedMap: { [string]: boolean } = {}
			if state.economyPolicy and state.economyPolicy.unlockedNodes then
				for _, nid in state.economyPolicy.unlockedNodes do
					unlockedMap[nid] = true
				end
			end
			local serverGranted = if state.economyPolicy
					and typeof(state.economyPolicy.grantedRank) == "number"
				then state.economyPolicy.grantedRank
				else lvl.level
			local effectiveLevel = math.max(lvl.level, serverGranted)
			local totalPts = if state.economyPolicy and typeof(state.economyPolicy.devPointsTotal) == "number"
				then state.economyPolicy.devPointsTotal
				else CityDevelopmentRules.totalPointsForLevel(effectiveLevel)
			local availPts = if state.economyPolicy
					and typeof(state.economyPolicy.devPointsAvailable) == "number"
				then state.economyPolicy.devPointsAvailable
				else CityDevelopmentRules.availablePoints(effectiveLevel, unlockedMap)
			devSummary.Text = string.format("Development Points: %d available / %d earned", availPts, totalPts)
			for _, node in CityDevelopmentRules.NODES do
				local btn = devButtons[node.id]
				if btn then
					if unlockedMap[node.id] then
						btn.Text = "✓ Unlocked"
						Components.setEnabled(btn, false, "Already unlocked")
						Components.setSelected(btn, true)
					else
						local okNode, reason = CityDevelopmentRules.canUnlock(node.id, effectiveLevel, unlockedMap)
						btn.Text = if okNode then "Unlock" elseif availPts < node.costPoints then "Need DP" else "Locked"
						Components.setEnabled(btn, okNode, reason)
						Components.setSelected(btn, false)
					end
				end
			end

			local mLines = {}
			for _, m in milestones do
				table.insert(
					mLines,
					string.format(
						"%s %s (%s) · %s",
						if m.unlocked then "[DONE]" else "[ ]",
						m.title,
						m.progressLabel or "",
						FormatUtil.money(m.rewardMoney)
					)
				)
			end
			mileList.Text = if #mLines > 0 then table.concat(mLines, "\n") else "No milestones loaded yet."
		end
	end

	local function selectTab(id: TabId)
		activeTab = id
		for tid, btn in tabButtons do
			Components.setSelected(btn, tid == id)
		end
		for tid, frame in tabFrames do
			frame.Visible = tid == id
		end
		bodyScroll.CanvasPosition = Vector2.zero
		if id == "Progression" then
			callbacks.onRequestMilestones()
		end
		refreshAll(lastState)
	end

	for _, id in TABS do
		tabButtons[id].Activated:Connect(function()
			selectTab(id)
		end)
	end

	closeBtn.Activated:Connect(function()
		panel.Visible = false
	end)

	selectTab("Overview")

	return {
		frame = panel,
		open = function(tabId: TabId?)
			if tabId and tabFrames[tabId] then
				selectTab(tabId)
			else
				selectTab(activeTab)
			end
			panel.Visible = true
		end,
		close = function()
			panel.Visible = false
		end,
		isOpen = function()
			return panel.Visible
		end,
		update = function(state: Types.CityStateSnapshot)
			lastState = state
			if panel.Visible then
				refreshAll(state)
			end
		end,
		setMilestones = function(list: { Types.MilestoneProgress })
			milestones = list
			if panel.Visible and activeTab == "Progression" then
				refreshAll(lastState)
			end
		end,
	}
end

return CityEconomyPanel
