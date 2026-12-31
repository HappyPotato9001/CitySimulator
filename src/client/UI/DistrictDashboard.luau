--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local ServiceConfig = require(Shared.ServiceConfig)
local Theme = require(Shared.Theme)
local Types = require(Shared.Types)
local Remotes = require(Shared.Remotes)
local Rules = require(Shared.LocalEconomyRules)
local Components = require(script.Parent.Components)
local Notify = require(script.Parent.Notify)

local DistrictDashboard = {}

export type Dashboard = {
	frame: Frame,
	open: (string?) -> (),
	update: (Types.CityStateSnapshot) -> (),
	close: () -> (),
}

function DistrictDashboard.comparison(
	before: Types.GoodsReading?,
	now: Types.GoodsReading,
	collecting: boolean?
): string?
	if not before then
		return nil
	end
	if collecting then
		return "Waiting for the first simulation reading after this change."
	end
	local result = string.format(
		"Before → now\nStock %d → %d · Waiting %.1f → %.1f ticks",
		before.stock,
		now.stock,
		before.waitTicks,
		now.waitTicks
	)
	if before.curbSpaces ~= nil and now.curbSpaces ~= nil then
		result ..= string.format(
			"\nLow-stock shops %d → %d · Curb spaces %d → %d",
			before.lowShops,
			now.lowShops,
			before.curbSpaces,
			now.curbSpaces
		)
	end
	return result
end

local function description(parent: Instance, name: string): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, -10, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = Theme.Colors.text
	label.Font = Theme.Font.regular
	label.TextSize = Theme.TextSize.sm
	label.Parent = parent
	return label
end

function DistrictDashboard.mount(panel: Frame, remotes: Remotes.RemoteMap, startPainting: () -> ()): Dashboard
	panel.Visible = false
	Theme.applyPadding(panel, Theme.Space.md)
	local headerSwatch = Instance.new("Frame")
	headerSwatch.Name = "DistrictSwatch"
	headerSwatch.Size = UDim2.fromOffset(14, 14)
	headerSwatch.Position = UDim2.fromOffset(0, math.floor((Theme.Target.minTouch - 14) / 2))
	headerSwatch.BackgroundColor3 = ServiceConfig.DISTRICT_COLORS[1]
	headerSwatch.BorderSizePixel = 0
	headerSwatch.Visible = false
	Theme.applyCorner(headerSwatch, 4)
	headerSwatch.Parent = panel

	local header = description(panel, "Title")
	header.Size = UDim2.new(1, -82, 0, Theme.Target.minTouch)
	header.Position = UDim2.fromOffset(0, 0)
	header.AutomaticSize = Enum.AutomaticSize.None
	header.Font = Theme.Font.bold
	header.TextTruncate = Enum.TextTruncate.AtEnd
	local close = Components.button(panel, "Close", "Close", UDim2.fromOffset(56, Theme.Target.minTouch))
	close.Position = UDim2.new(1, -56, 0, 0)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	local scroll = Components.scrollArea(panel, "DistrictDetails", UDim2.new(1, 0, 1, -52))
	scroll.Position = UDim2.fromOffset(0, 52)
	local list = Instance.new("UIListLayout")
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, Theme.Space.sm)
	list.Parent = scroll
	local function action(name: string, text: string, order: number): TextButton
		local control = Components.button(scroll, name, text, UDim2.new(1, -10, 0, Theme.Target.minTouch))
		control.LayoutOrder = order
		control.TextWrapped = true
		return control
	end
	local nextButton = action("NextDistrict", "Next district", 1)
	local paint = action("Paint", "Paint this district", 2)
	local readings = description(scroll, "Readings")
	readings.LayoutOrder = 3
	local curb = action("CurbPolicy", "", 4)
	local curbHelp = description(scroll, "CurbEffect")
	curbHelp.LayoutOrder = 5
	local deliveries = action("DeliveryPolicy", "", 6)
	local deliveryHelp = description(scroll, "DeliveryEffect")
	deliveryHelp.LayoutOrder = 7
	local choices = {
		{
			key = "FreePublicTransit",
			cityKey = "free_public_transit",
			title = "Free Public Transit",
			detail = "No fares at district stops. More riders and up to +5 happiness.",
		},
		{
			key = "HeavyTrafficBan",
			cityKey = "heavy_traffic_ban",
			title = "Heavy Traffic Ban",
			detail = "Through trucks use arterials, elevated roads and highways. +3 home value for $1 per home daily.",
		},
		{
			key = "HighTechHousing",
			cityKey = "high_tech_housing",
			title = "High-Tech Residential",
			detail = "+7 home value and up to +4 happiness for $2 per home daily.",
		},
		{
			key = "TransitPriority",
			cityKey = nil :: string?,
			title = "Transit Priority",
			detail = "Raise demand at district bus and rail stops.",
		},
		{
			key = "EnergyConservation",
			cityKey = nil :: string?,
			title = "Energy Conservation",
			detail = "Trim district power upkeep by up to 12% across participating buildings.",
		},
		{
			key = "RecyclingPriority",
			cityKey = nil :: string?,
			title = "Recycling Priority",
			detail = "Boost neighborhood recycling efficiency and reduce waste load.",
		},
	}
	local controls = {}
	local draft: { [string]: boolean } = {}
	for i, choice in choices do
		local order = 6 + i * 2
		local btn = action(choice.key, choice.title, order)
		local hint = description(scroll, choice.key .. "Hint")
		hint.LayoutOrder = order + 1
		hint.Text = choice.detail
		hint.TextColor3 = Theme.Colors.textSecondary
		controls[choice.key] = { btn = btn, hint = hint }
	end

	local taxSpecs = {
		{ key = "ResTaxAdj", baseKey = "residential", label = "Residential tax offset" },
		{ key = "ComTaxAdj", baseKey = "commercial", label = "Commercial tax offset" },
		{ key = "IndTaxAdj", baseKey = "industrial", label = "Industrial tax offset" },
	}
	local taxControls: {
		[string]: {
			row: Frame,
			valueLbl: TextLabel,
			minus: TextButton,
			plus: TextButton,
		},
	} =
		{}
	local draftTax: { [string]: number } = {}
	local taxHeading = description(scroll, "TaxOffsetHeading")
	taxHeading.LayoutOrder = 22
	taxHeading.Font = Theme.Font.bold
	taxHeading.Text = string.format(
		"District tax offsets (%+d%% to %+d%%)",
		ServiceConfig.TAX_POLICY_MIN,
		ServiceConfig.TAX_POLICY_MAX
	)
	for i, spec in taxSpecs do
		local row = Instance.new("Frame")
		row.Name = spec.key .. "Row"
		row.LayoutOrder = 22 + i
		row.Size = UDim2.new(1, -10, 0, Theme.Target.minTouch)
		row.BackgroundTransparency = 1
		row.Parent = scroll

		local lbl = Components.label(row, "Label", spec.label, UDim2.new(1, -176, 1, 0), UDim2.fromOffset(0, 0))
		lbl.TextSize = Theme.TextSize.sm
		lbl.TextTruncate = Enum.TextTruncate.AtEnd

		local minus = Components.button(row, "Minus", "−1", UDim2.fromOffset(44, Theme.Target.minTouch))
		minus.Position = UDim2.new(1, -170, 0, 0)

		local valueLbl = Components.label(row, "Value", "0%", UDim2.fromOffset(74, Theme.Target.minTouch))
		valueLbl.Position = UDim2.new(1, -122, 0, 0)
		valueLbl.Font = Theme.Font.mono
		valueLbl.TextSize = Theme.TextSize.caption
		valueLbl.TextXAlignment = Enum.TextXAlignment.Center

		local plus = Components.button(row, "Plus", "+1", UDim2.fromOffset(44, Theme.Target.minTouch))
		plus.Position = UDim2.new(1, -44, 0, 0)

		taxControls[spec.key] = {
			row = row,
			valueLbl = valueLbl,
			minus = minus,
			plus = plus,
		}
	end

	local apply = action("ApplyPolicies", "Apply policies", 30)
	local discard = action("DiscardPolicies", "Discard draft changes", 31)
	discard.Visible = false

	local latest: Types.CityStateSnapshot? = nil
	local selected: Types.DistrictData? = nil
	local draftCurb: boolean? = nil
	local draftHours: boolean? = nil
	local busy = false

	local function render()
		local district = selected
		local all = if latest then latest.districts else nil
		if district then
			local palette = ServiceConfig.DISTRICT_COLORS
			local colorIdx = ((math.max(1, district.colorIndex or 1) - 1) % #palette) + 1
			headerSwatch.BackgroundColor3 = palette[colorIdx]
			headerSwatch.Visible = true
			header.Position = UDim2.fromOffset(22, 0)
			header.Size = UDim2.new(1, -82, 0, Theme.Target.minTouch)
			header.Text = string.format("%s · %d cells", district.name, #district.cells)
		else
			headerSwatch.Visible = false
			header.Position = UDim2.fromOffset(0, 0)
			header.Size = UDim2.new(1, -60, 0, Theme.Target.minTouch)
			header.Text = "Districts"
		end
		nextButton.Visible = all ~= nil and #all > 1
		paint.Visible = district ~= nil
		curb.Visible, curbHelp.Visible = district ~= nil, district ~= nil
		deliveries.Visible, deliveryHelp.Visible = district ~= nil, district ~= nil
		apply.Visible = district ~= nil
		taxHeading.Visible = district ~= nil
		for _, tc in taxControls do
			tc.row.Visible = district ~= nil
		end
		for _, control in controls do
			control.btn.Visible = district ~= nil
			control.hint.Visible = district ~= nil
		end
		if not district then
			discard.Visible = false
			readings.Text = "Open Districts in the build dock and choose New District to start painting."
			return
		end
		local currentCurb = district.policies.ClearCurbParking == true
		local currentHours = district.policies.DaytimeDeliveries == true
		local proposedCurb = if draftCurb == nil then currentCurb else draftCurb
		local proposedHours = if draftHours == nil then currentHours else draftHours
		local pendingCount = 0
		if currentCurb ~= proposedCurb then
			pendingCount += 1
		end
		if currentHours ~= proposedHours then
			pendingCount += 1
		end
		local cityPolicies = if latest and latest.economyPolicy then latest.economyPolicy.cityPolicies else nil
		for _, choice in choices do
			local key = choice.key
			local enabled = district.policies[key] == true
			local proposed = if draft[key] == nil then enabled else draft[key]
			local control = controls[key]
			control.btn.Text = choice.title .. (if proposed then " · On" else " · Off")
			Components.setSelected(control.btn, proposed)
			local cityActive = choice.cityKey ~= nil and cityPolicies ~= nil and cityPolicies[choice.cityKey] == true
			control.hint.Text = if cityActive then (choice.detail .. " (Active citywide)") else choice.detail
			if proposed ~= enabled then
				pendingCount += 1
			end
		end
		local baseRates = if latest then latest.taxRates else nil
		for _, spec in taxSpecs do
			local key = spec.key
			local currentVal = math.clamp(
				math.floor(tonumber((district.policies :: any)[key]) or 0),
				ServiceConfig.TAX_POLICY_MIN,
				ServiceConfig.TAX_POLICY_MAX
			)
			local proposedVal = if draftTax[key] ~= nil then draftTax[key] else currentVal
			local tc = taxControls[key]
			local baseRate = if baseRates then (baseRates :: any)[spec.baseKey] else nil
			local deltaStr = if proposedVal == 0 then "0%" else string.format("%+d%%", proposedVal)
			if typeof(baseRate) == "number" then
				local eff = math.clamp(math.floor(baseRate + proposedVal + 0.5), 0, 20)
				tc.valueLbl.Text = string.format("%s (%d%%)", deltaStr, eff)
			else
				tc.valueLbl.Text = deltaStr
			end
			tc.valueLbl.TextColor3 = if proposedVal > 0
				then Theme.Colors.warning
				elseif proposedVal < 0 then Theme.Colors.success
				else Theme.Colors.text
			Components.setEnabled(tc.minus, not busy and proposedVal > ServiceConfig.TAX_POLICY_MIN)
			Components.setEnabled(tc.plus, not busy and proposedVal < ServiceConfig.TAX_POLICY_MAX)
			if proposedVal ~= currentVal then
				pendingCount += 1
			end
		end
		local changed = pendingCount > 0
		local report = if latest and latest.districtEconomy then latest.districtEconomy[district.id] else nil
		readings.Text = if report
			then string.format(
				"%d occupied residential buildings · %d residents · %d filled jobs\n%d/%d occupied buildings near an active bus or train stop\n%d active shops · %d sold last tick\nStock %d · %d shops low · %.1f ticks average restock wait\n%s",
				report.occupiedHomes,
				report.residents,
				report.jobs,
				report.servedHomes,
				report.occupiedHomes,
				report.shops,
				report.unitsSoldLastTick,
				report.reading.stock,
				report.reading.lowShops,
				report.reading.waitTicks,
				report.problem
			)
			else "Waiting for the first district reading."
		if report then
			local compare = DistrictDashboard.comparison(report.before, report.reading, report.collecting)
			if compare then
				readings.Text ..= "\n\n" .. compare
			end
		end
		curb.Text = if proposedCurb then "Curb parking · Restricted" else "Curb parking · Allowed"
		curbHelp.Text = if proposedCurb
			then "Keeps painted curbs clear. Drivers may walk farther or switch to transit. Parking lots stay open."
			else "Drivers can use eligible roadside spaces. Shorter walks can make driving more attractive."
		if report and report.curbPotential > 0 then
			local spaces = if proposedCurb then 0 else report.curbPotential
			curbHelp.Text ..= string.format(
				" %d curb spaces now, %d if applied.",
				report.reading.curbSpaces or 0,
				spaces
			)
		end
		deliveries.Text = if proposedHours then "Deliveries · Daytime" else "Deliveries · All hours"
		deliveryHelp.Text = if proposedHours
			then string.format(
				"Keeps local delivery vans out after hours. Shops may wait until %02d:00 for stock. Entry closes at %02d:00.",
				Rules.DELIVERY_OPEN_HOUR,
				Rules.DELIVERY_CLOSE_HOUR
			)
			else "Lets local vans deliver overnight. Shops can restock sooner and streets may see overnight freight."
		Components.setEnabled(
			apply,
			changed and not busy,
			if busy then "Saving policies…" else "Change a policy first"
		)
		apply.Text = if busy
			then "Applying…"
			elseif changed then string.format("Apply policies (%d)", pendingCount)
			else "Policies up to date"
		Components.setSelected(apply, changed)
		discard.Visible = changed and not busy
	end

	local function choose(id: string?)
		local all = if latest then latest.districts else nil
		local nextDistrict = if all then all[1] else nil
		for _, district in all or {} do
			if district.id == id then
				nextDistrict = district
				break
			end
		end
		if not selected or not nextDistrict or selected.id ~= nextDistrict.id then
			table.clear(draft)
			table.clear(draftTax)
			draftCurb, draftHours = nil, nil
			scroll.CanvasPosition = Vector2.zero
		end
		selected = nextDistrict
		render()
	end

	for key, control in controls do
		control.btn.Activated:Connect(function()
			if selected and not busy then
				local current = if draft[key] == nil then selected.policies[key] == true else draft[key]
				draft[key] = not current
				render()
			end
		end)
	end
	for key, tc in taxControls do
		local function stepTax(delta: number)
			if selected and not busy then
				local current = if draftTax[key] ~= nil
					then draftTax[key]
					else math.floor(tonumber((selected.policies :: any)[key]) or 0)
				draftTax[key] = math.clamp(current + delta, ServiceConfig.TAX_POLICY_MIN, ServiceConfig.TAX_POLICY_MAX)
				render()
			end
		end
		tc.minus.Activated:Connect(function()
			stepTax(-1)
		end)
		tc.plus.Activated:Connect(function()
			stepTax(1)
		end)
	end
	nextButton.Activated:Connect(function()
		local all = if latest then latest.districts else nil
		if not all or busy then
			return
		end
		for i, district in all do
			if district == selected then
				choose(all[(i % #all) + 1].id)
				break
			end
		end
	end)
	curb.Activated:Connect(function()
		if selected and not busy then
			local value = if draftCurb == nil then selected.policies.ClearCurbParking == true else draftCurb
			draftCurb = not value
			render()
		end
	end)
	deliveries.Activated:Connect(function()
		if selected and not busy then
			local value = if draftHours == nil then selected.policies.DaytimeDeliveries == true else draftHours
			draftHours = not value
			render()
		end
	end)
	paint.Activated:Connect(function()
		if not selected or busy then
			return
		end
		local ok, result = pcall(function()
			return remotes.SetActiveDistrict:InvokeServer((selected :: Types.DistrictData).id)
		end)
		if ok and result and result.ok then
			panel.Visible = false
			startPainting()
		else
			Notify.push(
				if ok and result then result.message or "Cannot select district" else "Cannot select district",
				"error"
			)
		end
	end)
	discard.Activated:Connect(function()
		if busy then
			return
		end
		table.clear(draft)
		table.clear(draftTax)
		draftCurb, draftHours = nil, nil
		render()
	end)
	apply.Activated:Connect(function()
		local district = selected
		if not district or busy or not apply.Active then
			return
		end
		busy = true
		render()
		local ok, result = pcall(function()
			local patch: { [string]: any } = table.clone(draft)
			for key, val in draftTax do
				patch[key] = val
			end
			patch.ClearCurbParking = draftCurb
			patch.DaytimeDeliveries = draftHours
			return remotes.SetDistrictPolicies:InvokeServer(district.id, patch)
		end)
		busy = false
		if ok and result and result.ok then
			if selected and selected.id == district.id and result.policies then
				selected.policies = result.policies
			end
			draftCurb, draftHours = nil, nil
			table.clear(draft)
			table.clear(draftTax)
			Notify.push("District policies updated", "success")
		else
			Notify.push(
				if ok and result then result.message or "Could not update policies" else "Could not update policies",
				"error"
			)
		end
		render()
	end)

	return {
		frame = panel,
		open = function(id)
			choose(id or (if selected then selected.id else nil))
			panel.Visible = true
		end,
		update = function(state)
			latest = state
			if panel.Visible then
				choose(if selected then selected.id else nil)
			end
		end,
		close = function()
			panel.Visible = false
			table.clear(draft)
			table.clear(draftTax)
			draftCurb, draftHours = nil, nil
		end,
	}
end

return DistrictDashboard
