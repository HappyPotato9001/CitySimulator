--!strict
-- A planning readout for vacant lots. The server chooses the target to keep map jumps stable.
local Shared = game:GetService("ReplicatedStorage").Shared
local Theme = require(Shared.Theme)
local Types = require(Shared.Types)
local Config = require(Shared.Config)
local Components = require(script.Parent.Components)

local GrowthReport = {}

type ZoneRow = {
	update: (number, string, string, Types.LotOutlook?) -> (),
}

local function zoneRow(
	parent: ScrollingFrame,
	order: number,
	title: string,
	tint: Color3,
	onInspect: (number, number) -> ()
): ZoneRow
	local row = Instance.new("Frame")
	row.Name = title
	row.Size = UDim2.new(1, -8, 0, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.LayoutOrder = order
	Theme.applyPanelStyle(row)
	Theme.applyPadding(row, Theme.Space.md)
	row.Parent = parent

	local heading = Components.label(row, "Zone", title, UDim2.new(1, -94, 0, 22))
	heading.Font = Theme.Font.bold
	heading.TextSize = Theme.TextSize.md
	local demand = Components.label(row, "Demand", "", UDim2.new(1, -94, 0, 20), UDim2.fromOffset(0, 22))
	demand.TextColor3 = tint
	local meter = Components.progressBar(row, "DemandBar", 0, tint)
	meter.Position = UDim2.fromOffset(0, 50)
	meter.BackgroundColor3 = Theme.Colors.bg
	local fill = meter:FindFirstChild("Fill") :: Frame

	local target: Types.LotOutlook? = nil
	local find = Components.button(row, "Locate", "Find lot", UDim2.fromOffset(86, 44))
	find.Position = UDim2.new(1, -86, 0, 0)
	find.TextColor3 = Theme.Colors.warning
	find.Visible = false
	find.Activated:Connect(function()
		local lot = target
		if lot and lot.blockedX and lot.blockedZ then
			onInspect(lot.blockedX, lot.blockedZ)
		end
	end)

	local counts = {}
	for i, name in { "Ready", "Need road", "Low demand" } do
		local col = Instance.new("Frame")
		col.BackgroundTransparency = 1
		col.Position = UDim2.new((i - 1) / 3, 0, 0, 68)
		col.Size = UDim2.new(1 / 3, 0, 0, 45)
		col.Parent = row
		local value = Components.label(col, "Count", "—", UDim2.new(1, 0, 0, 23))
		value.TextXAlignment = Enum.TextXAlignment.Center
		value.Font = Theme.Font.bold
		value.TextSize = Theme.TextSize.lg
		local caption = Components.label(col, "Reason", name, UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 23))
		caption.TextXAlignment = Enum.TextXAlignment.Center
		caption.TextSize = Theme.TextSize.caption
		caption.TextColor3 = Theme.Colors.textSecondary
		table.insert(counts, value)
	end
	local detail = Components.label(row, "Market", "", UDim2.fromScale(1, 0), UDim2.fromOffset(0, 120))
	detail.AutomaticSize = Enum.AutomaticSize.Y
	detail.TextWrapped = true
	detail.TextColor3 = Theme.Colors.textSecondary
	detail.TextSize = Theme.TextSize.sm

	return {
		update = function(score, reason, factors, lots)
			target = lots
			find.Visible = lots ~= nil and lots.needsRoad > 0
			demand.Text = string.format("Demand  %d / 100", score)
			fill.Size = UDim2.fromScale(math.clamp(score / 100, 0, 1), 1)
			counts[1].Text = if lots then tostring(lots.ready) else "—"
			counts[2].Text = if lots then tostring(lots.needsRoad) else "—"
			counts[3].Text = if lots then tostring(lots.lowDemand) else "—"
			counts[2].TextColor3 = if lots and lots.needsRoad > 0 then Theme.Colors.warning else Theme.Colors.text
			counts[3].TextColor3 = if lots
					and lots.lowDemand > 0
					and score < Config.GROW_MIN_DEMAND
				then Theme.Colors.warning
				else Theme.Colors.text
			detail.Text = if factors == "" then reason else reason .. "\n" .. factors
		end,
	}
end

function GrowthReport.mount(
	panel: Frame,
	onInspect: (number, number) -> (),
	formatFactors: ({ Types.DemandFactor }?, number) -> string
)
	local scroll = Components.scrollArea(panel, "GrowthDetails", UDim2.new(1, -20, 1, -118))
	scroll.Position = UDim2.fromOffset(12, 58)
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, Theme.Space.md)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = scroll
	local advice = Components.label(scroll, "NextAction", "Waiting for city data…", UDim2.new(1, -8, 0, 0))
	advice.TextWrapped = true
	advice.AutomaticSize = Enum.AutomaticSize.Y
	advice.TextColor3 = Theme.Colors.accentPrimary

	local homes = zoneRow(scroll, 1, "Homes", Theme.Colors.overlayResidential, onInspect)
	local shops = zoneRow(scroll, 2, "Shops", Theme.Colors.overlayCommercial, onInspect)
	local industry = zoneRow(scroll, 3, "Industry", Theme.Colors.overlayIndustrial, onInspect)
	local note = Components.label(
		scroll,
		"GrowthRules",
		string.format(
			"Empty lots need road access and at least %d demand to grow. Select Find lot to inspect a missing connection.",
			Config.GROW_MIN_DEMAND
		),
		UDim2.new(1, -8, 0, 0)
	)
	note.LayoutOrder = 4
	note.AutomaticSize = Enum.AutomaticSize.Y
	note.TextWrapped = true
	note.TextColor3 = Theme.Colors.textSecondary
	return advice,
		function(state: Types.CityStateSnapshot)
			local lots, demand = state.lotOutlook, state.demand
			local factors, reasons = state.demandFactors, state.demandReasons
			homes.update(
				demand.residential,
				reasons and reasons.residential or "",
				formatFactors(if factors then factors.residential else nil, 3),
				if lots then lots.Residential else nil
			)
			shops.update(
				demand.commercial,
				reasons and reasons.commercial or "",
				formatFactors(if factors then factors.commercial else nil, 3),
				if lots then lots.Commercial else nil
			)
			industry.update(
				demand.industrial,
				reasons and reasons.industrial or "",
				formatFactors(if factors then factors.industrial else nil, 3),
				if lots then lots.Industrial else nil
			)
		end
end

return GrowthReport
