--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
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
	local header = description(panel, "Title")
	header.Size = UDim2.new(1, -60, 0, Theme.Target.minTouch)
	header.AutomaticSize = Enum.AutomaticSize.None
	header.Font = Theme.Font.bold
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
	local apply = action("ApplyPolicies", "Apply policies", 8)

	local latest: Types.CityStateSnapshot? = nil
	local selected: Types.DistrictData? = nil
	local draftCurb: boolean? = nil
	local draftHours: boolean? = nil
	local busy = false

	local function render()
		local district = selected
		local all = if latest then latest.districts else nil
		header.Text = if district then district.name else "Districts"
		nextButton.Visible = all ~= nil and #all > 1
		paint.Visible = district ~= nil
		curb.Visible, curbHelp.Visible = district ~= nil, district ~= nil
		deliveries.Visible, deliveryHelp.Visible = district ~= nil, district ~= nil
		apply.Visible = district ~= nil
		if not district then
			readings.Text = "Open Districts in the build dock and choose New District to start painting."
			return
		end
		local currentCurb = district.policies.ClearCurbParking == true
		local currentHours = district.policies.DaytimeDeliveries == true
		local proposedCurb = if draftCurb == nil then currentCurb else draftCurb
		local proposedHours = if draftHours == nil then currentHours else draftHours
		local changed = currentCurb ~= proposedCurb or currentHours ~= proposedHours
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
		apply.Interactable = changed and not busy
		apply.Text = if busy then "Applying…" elseif changed then "Apply policies" else "Policies up to date"
		Components.setSelected(apply, changed)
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
			draftCurb, draftHours = nil, nil
			scroll.CanvasPosition = Vector2.zero
		end
		selected = nextDistrict
		render()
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
	apply.Activated:Connect(function()
		local district = selected
		if not district or busy then
			return
		end
		busy = true
		render()
		local ok, result = pcall(function()
			return remotes.SetDistrictPolicies:InvokeServer(
				district.id,
				{ ClearCurbParking = draftCurb, DaytimeDeliveries = draftHours }
			)
		end)
		busy = false
		if ok and result and result.ok then
			if selected and selected.id == district.id and result.policies then
				selected.policies = result.policies
			end
			draftCurb, draftHours = nil, nil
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
			draftCurb, draftHours = nil, nil
		end,
	}
end

return DistrictDashboard
