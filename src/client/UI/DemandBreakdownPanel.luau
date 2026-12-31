--!strict
--[[
	Cities: Skylines II style RCI density demand & +/- factor breakdown popover.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityDemandRules = require(ReplicatedStorage.Shared.CityDemandRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local Components = require(script.Parent.Components)

local DemandBreakdownPanel = {}

export type DemandBreakdownApi = {
	frame: Frame,
	setVisible: (visible: boolean) -> (),
	isVisible: () -> boolean,
	update: (state: Types.CityStateSnapshot?, advisorText: string?, advisorBtnLabel: string?) -> (),
}

local BAR_COLORS: { [string]: Color3 } = {
	RL = Color3.fromRGB(82, 200, 100),
	RM = Color3.fromRGB(47, 168, 110),
	RH = Color3.fromRGB(30, 126, 108),
	C = Theme.Colors.overlayCommercial,
	I = Theme.Colors.overlayIndustrial,
}

function DemandBreakdownPanel.mount(
	parent: ScreenGui,
	callbacks: {
		onSelectTool: (string) -> (),
		onAdvisorAction: () -> (),
		onClose: (() -> ())?,
	}
): DemandBreakdownApi
	local panelTop = Theme.Layout.topBarHeight + 16
	local frame = Components.panel(
		parent,
		"WhyGrowthPanel",
		UDim2.fromOffset(388, 424),
		UDim2.fromOffset(Theme.Layout.sidePad, panelTop),
		true,
		true
	)
	frame.Visible = false
	frame.Active = true
	frame.ZIndex = 24
	Theme.applyPadding(frame, Theme.Space.sm)

	local function fitPanel()
		local vp = parent.AbsoluteSize
		if vp.X <= 0 or vp.Y <= 0 then
			return
		end
		local gutter = Theme.Layout.safeAreaGutter
		local maxW = math.max(260, vp.X - 2 * gutter)
		local maxH = math.max(200, vp.Y - panelTop - gutter)
		frame.Size = UDim2.fromOffset(math.min(388, maxW), math.min(424, maxH))
	end
	local sizeConn = parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
	frame.Destroying:Once(function()
		sizeConn:Disconnect()
	end)
	fitPanel()

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 44)
	header.BackgroundTransparency = 1
	header.Parent = frame

	local title = Components.label(header, "Title", "City Demand", UDim2.new(1, -52, 0, 22), UDim2.fromOffset(2, 0))
	title.Font = Theme.Font.bold
	title.TextSize = Theme.TextSize.md
	title.TextColor3 = Theme.Colors.text

	local subtitle = Components.label(
		header,
		"Subtitle",
		"Density bars & live demand drivers",
		UDim2.new(1, -52, 0, 16),
		UDim2.fromOffset(2, 22)
	)
	subtitle.TextSize = Theme.TextSize.caption
	subtitle.TextColor3 = Theme.Colors.textSecondary

	local closeBtn = Components.button(header, "Close", "×", UDim2.fromOffset(44, 44))
	closeBtn.Position = UDim2.new(1, -44, 0, 0)
	closeBtn.Activated:Connect(function()
		frame.Visible = false
		if callbacks.onClose then
			callbacks.onClose()
		end
	end)

	local scroll = Components.scrollArea(frame, "DetailsScroll", UDim2.new(1, 0, 1, -112))
	scroll.Position = UDim2.fromOffset(0, 48)
	scroll.ScrollBarThickness = 4
	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = scroll

	local cardItems: { Instance } = {}

	local footer = Instance.new("Frame")
	footer.Name = "AdvisorFooter"
	footer.Position = UDim2.new(0, 0, 1, -58)
	footer.Size = UDim2.new(1, 0, 0, 58)
	footer.BackgroundColor3 = Theme.Colors.bg
	footer.BackgroundTransparency = 0.25
	footer.BorderSizePixel = 0
	Theme.applyCorner(footer, Theme.Radius.sm)
	Theme.applyStroke(footer, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(footer, Theme.Space.xs)
	footer.Parent = frame

	local advisorLabel = Components.label(
		footer,
		"NextAction",
		"NEXT: Waiting for city data…",
		UDim2.new(1, -126, 1, 0),
		UDim2.fromOffset(4, 0)
	)
	advisorLabel.TextWrapped = true
	advisorLabel.TextSize = Theme.TextSize.caption
	advisorLabel.TextColor3 = Theme.Colors.accent

	local advisorBtn = Components.button(footer, "AdvisorAction", "Select", UDim2.fromOffset(118, 44), "primary")
	advisorBtn.Position = UDim2.new(1, -118, 0.5, -22)
	advisorBtn.TextSize = Theme.TextSize.xs
	advisorBtn.Activated:Connect(callbacks.onAdvisorAction)

	local function clearCards()
		for _, item in cardItems do
			item:Destroy()
		end
		table.clear(cardItems)
	end

	local function renderBreakdown(state: Types.CityStateSnapshot?, advisorText: string?, advisorBtnLabel: string?)
		clearCards()
		if advisorText and advisorLabel then
			advisorLabel.Text = advisorText
		end
		if advisorBtnLabel and advisorBtn then
			advisorBtn.Text = advisorBtnLabel
		end

		local breakdown = CityDemandRules.computeDensityBreakdown(state)
		for idx, bar in breakdown.bars do
			local accent = BAR_COLORS[bar.id] or Theme.Colors.accent
			local shownFactors = math.min(4, #bar.factors)
			local cardH = 68 + shownFactors * 18

			local card = Instance.new("Frame")
			card.Name = "Card_" .. bar.id
			card.LayoutOrder = idx
			card.Size = UDim2.new(1, -6, 0, cardH)
			card.BackgroundColor3 = Theme.Colors.bg
			card.BackgroundTransparency = 0.2
			card.BorderSizePixel = 0
			Theme.applyCorner(card, Theme.Radius.sm)
			Theme.applyStroke(card, Theme.Colors.stroke, Theme.Stroke.hairline)
			Theme.applyPadding(card, Theme.Space.xs)
			card.Parent = scroll

			local stripe = Instance.new("Frame")
			stripe.Name = "Stripe"
			stripe.Position = UDim2.fromOffset(0, 2)
			stripe.Size = UDim2.new(0, 4, 1, -4)
			stripe.BackgroundColor3 = accent
			stripe.BorderSizePixel = 0
			Theme.applyCorner(stripe, Theme.Radius.pill)
			stripe.Parent = card

			local badge =
				Components.label(card, "Badge", bar.shortLabel, UDim2.fromOffset(28, 20), UDim2.fromOffset(8, 2))
			badge.Font = Theme.Font.mono
			badge.TextSize = Theme.TextSize.xs
			badge.TextColor3 = accent
			badge.TextXAlignment = Enum.TextXAlignment.Center
			badge.BackgroundColor3 = Theme.Colors.bgAlt
			badge.BackgroundTransparency = 0
			Theme.applyCorner(badge, Theme.Radius.sm)

			local nameLbl =
				Components.label(card, "Label", bar.label, UDim2.new(1, -158, 0, 20), UDim2.fromOffset(42, 2))
			nameLbl.Font = Theme.Font.bold
			nameLbl.TextSize = Theme.TextSize.xs
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

			local trendGlyph = if bar.trend == "up" then "▲" elseif bar.trend == "down" then "▼" else "·"
			local trendColor = if bar.trend == "up"
				then Theme.Colors.success
				elseif bar.trend == "down" then Theme.Colors.danger
				else Theme.Colors.textMuted
			local scoreLbl = Components.label(
				card,
				"Score",
				string.format("%d/100 %s", bar.value, trendGlyph),
				UDim2.fromOffset(64, 20),
				UDim2.new(1, -118, 0, 2)
			)
			scoreLbl.Font = Theme.Font.mono
			scoreLbl.TextSize = Theme.TextSize.xs
			scoreLbl.TextXAlignment = Enum.TextXAlignment.Right
			scoreLbl.TextColor3 = trendColor

			local zoneBtn = Components.button(card, "Zone", "Zone", UDim2.fromOffset(48, 44))
			zoneBtn.Position = UDim2.new(1, -50, 0, 0)
			zoneBtn.TextSize = Theme.TextSize.caption
			zoneBtn.Activated:Connect(function()
				frame.Visible = false
				callbacks.onSelectTool(bar.toolId)
			end)

			local track = Components.progressBar(card, "FillTrack", math.clamp(bar.value / 100, 0, 1), accent)
			track.Position = UDim2.fromOffset(8, 46)
			track.Size = UDim2.new(1, -12, 0, 6)
			track.BackgroundColor3 = Theme.Colors.bgAlt

			for fIdx = 1, shownFactors do
				local factor = bar.factors[fIdx]
				local fy = 56 + (fIdx - 1) * 18
				local sign = if factor.delta >= 0 then "+" else ""
				local fColor = if factor.delta >= 0 then Theme.Colors.success else Theme.Colors.danger
				local deltaLbl = Components.label(
					card,
					"Delta_" .. fIdx,
					string.format("%s%.0f", sign, factor.delta),
					UDim2.fromOffset(34, 16),
					UDim2.fromOffset(8, fy)
				)
				deltaLbl.Font = Theme.Font.mono
				deltaLbl.TextSize = Theme.TextSize.caption
				deltaLbl.TextColor3 = fColor

				local fText = Components.label(
					card,
					"Factor_" .. fIdx,
					factor.label,
					UDim2.new(1, -48, 0, 16),
					UDim2.fromOffset(44, fy)
				)
				fText.TextSize = Theme.TextSize.caption
				fText.TextColor3 = Theme.Colors.textSecondary
				fText.TextTruncate = Enum.TextTruncate.AtEnd
			end

			table.insert(cardItems, card)
		end
	end

	return {
		frame = frame,
		setVisible = function(visible: boolean)
			frame.Visible = visible
		end,
		isVisible = function(): boolean
			return frame.Visible
		end,
		update = function(state: Types.CityStateSnapshot?, advisorText: string?, advisorBtnLabel: string?)
			renderBreakdown(state, advisorText, advisorBtnLabel)
		end,
	}
end

return DemandBreakdownPanel
