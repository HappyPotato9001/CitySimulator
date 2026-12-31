--!strict
--[[
	Cities: Skylines 2-inspired Citizen Wellbeing & Happiness Factors popover.
	Mounted inside the single CityHUD ScreenGui and toggled from the TopBar happiness readout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HappinessPopoverRules = require(ReplicatedStorage.Shared.HappinessPopoverRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Components = require(script.Parent.Components)

local HappinessPopover = {}

export type Callbacks = {
	onOpenEconomy: (() -> ())?,
}

export type PopoverApi = {
	frame: Frame,
	setOpen: (boolean) -> (),
	toggle: () -> (),
	isOpen: () -> boolean,
	update: (Types.CityStateSnapshot?) -> (),
	destroy: () -> (),
}

local function toneColor(tone: HappinessPopoverRules.MoodTone): Color3
	if tone == "success" then
		return Theme.Colors.success
	elseif tone == "warning" then
		return Theme.Colors.warning
	elseif tone == "danger" then
		return Theme.Colors.danger
	end
	return Theme.Colors.accent
end

function HappinessPopover.mount(gui: ScreenGui, callbacks: Callbacks?): PopoverApi
	local isOpen = false
	local dynamicRows: { Instance } = {}

	local frame = Components.panel(
		gui,
		"HappinessPopover",
		UDim2.fromOffset(316, 0),
		UDim2.new(0.5, 0, 0, Theme.Layout.topBarHeight + 10),
		true,
		false
	)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.AutomaticSize = Enum.AutomaticSize.Y
	frame.Visible = false
	frame.Active = true
	frame.ZIndex = 36
	Theme.applyPadding(frame, Theme.Space.md)

	local function fitPopover()
		local vp = gui.AbsoluteSize
		if vp.X <= 0 then
			return
		end
		local maxW = math.max(240, vp.X - 2 * Theme.Layout.safeAreaGutter)
		frame.Size = UDim2.fromOffset(math.min(316, maxW), 0)
	end
	local sizeConn = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPopover)
	fitPopover()

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, Theme.Space.sm)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = frame

	-- Header row: Title + Mood Pill + Score + Close button (44x44 touch target)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	header.BackgroundTransparency = 1
	header.LayoutOrder = 1
	header.ZIndex = 37
	header.Parent = frame

	local title =
		Components.label(header, "Title", "Citizen Wellbeing", UDim2.new(1, -162, 1, 0), UDim2.fromOffset(0, 0))
	title.Font = Theme.Font.bold
	title.TextSize = Theme.TextSize.md
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.ZIndex = 37

	local moodBadge = Instance.new("TextLabel")
	moodBadge.Name = "MoodBadge"
	moodBadge.Size = UDim2.fromOffset(68, 22)
	moodBadge.Position = UDim2.new(1, -158, 0.5, -11)
	moodBadge.BackgroundColor3 = Theme.Colors.bgAlt
	moodBadge.BorderSizePixel = 0
	moodBadge.Font = Theme.Font.bold
	moodBadge.TextSize = Theme.TextSize.caption
	moodBadge.TextColor3 = Theme.Colors.success
	moodBadge.Text = "Content"
	moodBadge.ZIndex = 37
	Theme.applyCorner(moodBadge, Theme.Radius.sm)
	Theme.applyStroke(moodBadge, Theme.Colors.stroke, Theme.Stroke.hairline)
	moodBadge.Parent = header

	local scoreLbl =
		Components.label(header, "Score", "55%", UDim2.fromOffset(38, Theme.Target.minTouch), UDim2.new(1, -86, 0, 0))
	scoreLbl.Font = Theme.Font.bold
	scoreLbl.TextSize = Theme.TextSize.md
	scoreLbl.TextXAlignment = Enum.TextXAlignment.Right
	scoreLbl.TextColor3 = Theme.Colors.success
	scoreLbl.ZIndex = 37

	local closeBtn =
		Components.button(header, "Close", "×", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeBtn.Position = UDim2.new(1, -Theme.Target.minTouch, 0, 0)
	closeBtn.TextSize = Theme.TextSize.md
	closeBtn.ZIndex = 38

	-- Happiness progress bar
	local meterTrack = Instance.new("Frame")
	meterTrack.Name = "MeterTrack"
	meterTrack.Size = UDim2.new(1, 0, 0, 6)
	meterTrack.BackgroundColor3 = Theme.Colors.bgAlt
	meterTrack.BorderSizePixel = 0
	meterTrack.LayoutOrder = 2
	meterTrack.ZIndex = 37
	Theme.applyCorner(meterTrack, 3)
	meterTrack.Parent = frame

	local meterFill = Instance.new("Frame")
	meterFill.Name = "Fill"
	meterFill.Size = UDim2.fromScale(0.55, 1)
	meterFill.BackgroundColor3 = Theme.Colors.success
	meterFill.BorderSizePixel = 0
	meterFill.ZIndex = 38
	Theme.applyCorner(meterFill, 3)
	meterFill.Parent = meterTrack

	-- Factors container
	local factorsContainer = Instance.new("Frame")
	factorsContainer.Name = "FactorsContainer"
	factorsContainer.Size = UDim2.fromScale(1, 0)
	factorsContainer.AutomaticSize = Enum.AutomaticSize.Y
	factorsContainer.BackgroundTransparency = 1
	factorsContainer.LayoutOrder = 3
	factorsContainer.ZIndex = 37
	factorsContainer.Parent = frame

	local factorsLayout = Instance.new("UIListLayout")
	factorsLayout.FillDirection = Enum.FillDirection.Vertical
	factorsLayout.Padding = UDim.new(0, 4)
	factorsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	factorsLayout.Parent = factorsContainer

	-- Advisor card
	local advisorCard = Instance.new("Frame")
	advisorCard.Name = "AdvisorCard"
	advisorCard.Size = UDim2.fromScale(1, 0)
	advisorCard.AutomaticSize = Enum.AutomaticSize.Y
	advisorCard.BackgroundColor3 = Theme.Colors.bgAlt
	advisorCard.BackgroundTransparency = 0.2
	advisorCard.BorderSizePixel = 0
	advisorCard.LayoutOrder = 4
	advisorCard.ZIndex = 37
	Theme.applyCorner(advisorCard, Theme.Radius.sm)
	Theme.applyStroke(advisorCard, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(advisorCard, Theme.Space.sm)
	advisorCard.Parent = frame

	local advisorLbl = Components.label(
		advisorCard,
		"AdvisorText",
		"Add parks, civic services, and reliable utilities to raise happiness.",
		UDim2.fromScale(1, 0)
	)
	advisorLbl.AutomaticSize = Enum.AutomaticSize.Y
	advisorLbl.TextWrapped = true
	advisorLbl.TextSize = Theme.TextSize.caption
	advisorLbl.TextColor3 = Theme.Colors.textSecondary
	advisorLbl.ZIndex = 38

	-- Footer action row (44px tall touch target)
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	footer.BackgroundTransparency = 1
	footer.LayoutOrder = 5
	footer.ZIndex = 37
	footer.Parent = frame

	local netDeltaLbl = Components.label(footer, "NetDelta", "Net factor impact: +0.0", UDim2.new(1, -130, 1, 0))
	netDeltaLbl.Font = Theme.Font.mono
	netDeltaLbl.TextSize = Theme.TextSize.caption
	netDeltaLbl.TextTruncate = Enum.TextTruncate.AtEnd
	netDeltaLbl.TextColor3 = Theme.Colors.textMuted
	netDeltaLbl.ZIndex = 37

	local economyBtn =
		Components.button(footer, "OpenEconomy", "Economy & Tax", UDim2.fromOffset(124, Theme.Target.minTouch))
	economyBtn.Position = UDim2.new(1, -124, 0, 0)
	economyBtn.TextSize = Theme.TextSize.caption
	economyBtn.ZIndex = 38

	local function clearDynamicRows()
		for _, item in dynamicRows do
			item:Destroy()
		end
		table.clear(dynamicRows)
	end

	local function addSectionHeader(order: number, text: string, accent: Color3)
		local hdr = Components.label(factorsContainer, "Sec_" .. tostring(order), text, UDim2.new(1, 0, 0, 18))
		hdr.LayoutOrder = order
		hdr.Font = Theme.Font.bold
		hdr.TextSize = Theme.TextSize.caption
		hdr.TextColor3 = accent
		hdr.ZIndex = 37
		table.insert(dynamicRows, hdr)
	end

	local function addFactorRow(order: number, row: HappinessPopoverRules.FactorRow, accent: Color3)
		local line = Instance.new("Frame")
		line.Name = "Factor_" .. tostring(order)
		line.Size = UDim2.new(1, 0, 0, 20)
		line.BackgroundColor3 = Theme.Colors.bg
		line.BackgroundTransparency = 0.35
		line.BorderSizePixel = 0
		line.LayoutOrder = order
		line.ZIndex = 37
		Theme.applyCorner(line, Theme.Radius.sm)
		line.Parent = factorsContainer

		local lbl = Components.label(line, "Name", row.label, UDim2.new(1, -64, 1, 0), UDim2.fromOffset(8, 0))
		lbl.TextSize = Theme.TextSize.caption
		lbl.TextColor3 = Theme.Colors.text
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.ZIndex = 38

		local val = Components.label(line, "Delta", row.formatted, UDim2.fromOffset(52, 20), UDim2.new(1, -58, 0, 0))
		val.Font = Theme.Font.mono
		val.TextSize = Theme.TextSize.caption
		val.TextColor3 = accent
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.ZIndex = 38

		table.insert(dynamicRows, line)
	end

	local function setOpen(open: boolean)
		isOpen = open
		frame.Visible = open
	end

	closeBtn.Activated:Connect(function()
		setOpen(false)
	end)

	economyBtn.Activated:Connect(function()
		setOpen(false)
		if callbacks and callbacks.onOpenEconomy then
			callbacks.onOpenEconomy()
		end
	end)

	local function update(state: Types.CityStateSnapshot?)
		local happiness = if state then state.happiness else 55
		local mood = HappinessPopoverRules.moodTier(happiness)
		local accent = toneColor(mood.tone)

		moodBadge.Text = mood.label
		moodBadge.TextColor3 = accent
		scoreLbl.Text = tostring(mood.score) .. "%"
		scoreLbl.TextColor3 = accent
		meterFill.Size = UDim2.fromScale(math.clamp(mood.score / 100, 0.02, 1), 1)
		meterFill.BackgroundColor3 = accent

		clearDynamicRows()
		local breakdown = HappinessPopoverRules.partitionFactors(if state then state.happinessFactors else nil, 4)
		local order = 0
		if #breakdown.positives > 0 then
			order += 1
			addSectionHeader(order, "Boosting Wellbeing", Theme.Colors.success)
			for _, row in breakdown.positives do
				order += 1
				addFactorRow(order, row, Theme.Colors.success)
			end
		end
		if #breakdown.negatives > 0 then
			order += 1
			addSectionHeader(order, "Needs Attention", Theme.Colors.danger)
			for _, row in breakdown.negatives do
				order += 1
				addFactorRow(order, row, Theme.Colors.danger)
			end
		end
		if order == 0 then
			local empty = Components.label(
				factorsContainer,
				"Empty",
				if state and (state.population or 0) > 0
					then "Wellbeing is near baseline — factors appear as city services scale."
					else "Zone neighborhoods and connect utilities to track citizen wellbeing.",
				UDim2.fromScale(1, 0)
			)
			empty.AutomaticSize = Enum.AutomaticSize.Y
			empty.TextWrapped = true
			empty.TextSize = Theme.TextSize.caption
			empty.TextColor3 = Theme.Colors.textMuted
			empty.LayoutOrder = 1
			empty.ZIndex = 37
			table.insert(dynamicRows, empty)
		end

		netDeltaLbl.Text = string.format("Net factor impact: %+.1f", breakdown.netDelta)
		netDeltaLbl.TextColor3 = if breakdown.netDelta > 0.25
			then Theme.Colors.success
			elseif breakdown.netDelta < -0.25 then Theme.Colors.danger
			else Theme.Colors.textMuted

		advisorLbl.Text = HappinessPopoverRules.advisorTip(
			happiness,
			breakdown.negatives,
			if state then state.happinessReasons else nil
		)
	end

	return {
		frame = frame,
		setOpen = setOpen,
		toggle = function()
			setOpen(not isOpen)
		end,
		isOpen = function(): boolean
			return isOpen
		end,
		update = update,
		destroy = function()
			sizeConn:Disconnect()
			clearDynamicRows()
			frame:Destroy()
		end,
	}
end

return HappinessPopover
