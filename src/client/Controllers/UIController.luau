--!strict
--[[
	City management HUD.
	Slim top bar · construction dock · left inspect · management panels
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Keybinds = require(script.Parent.Keybinds)

local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local IconConfig = require(ReplicatedStorage.Shared.IconConfig)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)

local PlacementController = require(script.Parent.PlacementController)
local CameraController = require(script.Parent.CameraController)
local EnvironmentController = require(script.Parent.EnvironmentController)
local GameplayModeController = require(script.Parent.GameplayModeController)
local InteriorController = require(script.Parent.InteriorController)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local MegaProjectConfig = require(ReplicatedStorage.Shared.MegaProjectConfig)
local Notify = require(script.Parent.Parent.UI.Notify)
local Feedback = require(script.Parent.Parent.UI.Feedback)
local Components = require(script.Parent.Parent.UI.Components)
local ConstructionDock = require(script.Parent.Parent.UI.ConstructionDock)

local UIController = {}

local player = Players.LocalPlayer
local remotes: Remotes.RemoteMap
local gui: ScreenGui

local moneyLabel: TextLabel
local netLabel: TextLabel
local popLabel: TextLabel
local happyLabel: TextLabel
local dayLabel: TextLabel
local costHintLabel: TextLabel
local cityNameLabel: TextLabel? = nil
local constructionDock: ConstructionDock.DockApi? = nil

local demandBars: { [string]: Frame } = {}
local demandValueLabels: { [string]: TextLabel } = {}
local growthDetailsPanel: Frame? = nil
local growthDetailsBody: TextLabel? = nil
local growthAdvisorButton: TextButton? = nil
local FirstCityRules = require(ReplicatedStorage.Shared.FirstCityRules)
local advisorTool: Types.ToolId? = nil
local growthAdvisorLabel: TextLabel? = nil

local inspectPanel: Frame
local inspectTab = "Overview"
local inspectBody: TextLabel
local inspectTitle: TextLabel
local inspectBulldozeBtn: TextButton
local inspectVisible = false
local lastSelection: Types.SelectionInfo? = nil

local budgetPanel: Frame
local statsPanel: Frame
local helpPanel: Frame
local infraPanel: Frame
local trafficPanel: Frame
local budgetBody: TextLabel
local statsBody: TextLabel
local infraBody: TextLabel
local trafficBody: TextLabel
local taxResBox: TextBox
local taxComBox: TextBox
local taxIndBox: TextBox

local toolButtons: { [Types.ToolId]: TextButton } = {}
local speedButtons: { [number]: TextButton } = {}
local budgetOpen = false
local statsOpen = false
local helpOpen = false
local infraOpen = false
local trafficOpen = false
local settingsOpen = false
local milestonesOpen = false
local analyticsOpen = false
local eventCenterOpen = false
local eventCenterSizeConnection: RBXScriptConnection? = nil
local lastState: Types.CityStateSnapshot? = nil
-- Forward declare: updateCityState (above) and init keybinds call this after assignment
local refreshEventCenterUI: (Types.CityStateSnapshot?) -> ()
local analyticsPanel: Frame? = nil
local analyticsChart: Frame? = nil
local analyticsTitle: TextLabel? = nil
local analyticsMetric = "population" -- population | happiness | congestion | money
local lastMoney: number? = nil
local lastNetWarned = false
local saveLabel: TextLabel
local envLabel: TextLabel? = nil
local loadingOverlay: Frame
local loadingLabel: TextLabel
local settingsPanel: Frame
local guestBuildPermissionButton: TextButton? = nil
local isCityOwner = false
local guestBuildAllowed = false
local milestonesPanel: Frame
local milestonesBody: TextLabel
local eventCenterPanel: Frame? = nil
local eventCenterBody: TextLabel? = nil
local eventCenterList: ScrollingFrame? = nil
local eventBadge: TextLabel? = nil
local localSettings: Types.PlayerSettings = {
	uiSounds = false,
	reducedMotion = false,
	tooltips = true,
	cameraSpeed = 1,
	maxVehicleVisuals = 80,
	tutorialSkipped = false,
	tutorialStep = 0,
	visualQuality = 2,
	dayNightEnabled = true,
	weatherEnabled = true,
	streetFurniture = true,
	ambientAudio = false,
}
local weatherCycleIndex = 1
local overlayKind: Types.UtilityNetworkKind? = nil
local overlayFolder: Folder? = nil
local trafficOverlayOn = false
local trafficOverlayFolder: Folder? = nil
local cityView: string? = nil -- Occupancy | LandValue | Status | Zoning
local cityViewFolder: Folder? = nil
local cityViewLegend: TextLabel? = nil
local utilityToolbar: Frame? = nil
local transitToolbar: Frame? = nil
local viewsToolbar: Frame? = nil
local servicesToolbar: Frame? = nil
local districtsToolbar: Frame? = nil
local infraToolbar: Frame? = nil
local tourismToolbar: Frame? = nil
local megaToolbar: Frame? = nil
local constructionPanel: Frame? = nil
local constructionBody: TextLabel? = nil
local economyPanel: Frame? = nil
local economyBody: TextLabel? = nil
local economyOpen = false
local clearOverlay: () -> ()
local setOverlay: (Types.UtilityNetworkKind?) -> ()
local clearTrafficOverlay: () -> ()
local setTrafficOverlay: (boolean) -> ()
local clearCityView: () -> ()
local setCityView: (string?) -> ()

local function panel(parent: Instance, name: string, size: UDim2, pos: UDim2, elevated: boolean?): Frame
	local frame = Components.panel(parent, name, size, pos, elevated or false, parent:IsA("ScreenGui"))
	local constraint = frame:FindFirstChildOfClass("UISizeConstraint")
	if not parent:IsA("ScreenGui") or not constraint then
		return frame
	end
	local screen = parent
	local function updateForViewport()
		local viewport = screen.AbsoluteSize
		if viewport.X <= 0 or viewport.Y <= 0 then
			return
		end
		local top = Theme.Layout.topBarHeight + Theme.Space.md
		local maxWidth = math.max(0, viewport.X - Theme.Space.xl)
		local maxHeight = math.max(0, viewport.Y - top - Theme.Space.lg)
		constraint.MaxSize = Vector2.new(maxWidth, maxHeight)
		if pos.Y.Scale == 0 and pos.Y.Offset > 0 then
			local width = math.min(maxWidth, size.X.Offset)
			local rightAligned = pos.X.Scale == 1 and size.X.Scale == 0
			frame.Position = UDim2.new(
				pos.X.Scale,
				if rightAligned then -width - Theme.Space.md else pos.X.Offset,
				pos.Y.Scale,
				math.min(pos.Y.Offset, math.max(top, viewport.Y - math.min(size.Y.Offset, maxHeight) - Theme.Space.lg))
			)
		end
	end
	updateForViewport()
	local viewportConnection = screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateForViewport)
	frame.Destroying:Connect(function()
		viewportConnection:Disconnect()
	end)
	return frame
end

local function label(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size
	l.Position = pos or UDim2.new()
	l.Font = Theme.Font.medium
	l.TextSize = Theme.TextSize.md
	l.TextColor3 = Theme.Colors.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

local function button(parent: Instance, name: string, text: string, size: UDim2): TextButton
	return Components.button(parent, name, text, size)
end

local function textBox(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2): TextBox
	local box = Instance.new("TextBox")
	box.Name = name
	box.Size = size
	box.Position = pos
	box.BackgroundColor3 = Theme.Colors.bgAlt
	box.TextColor3 = Theme.Colors.text
	box.Font = Theme.Font.bold
	box.TextSize = Theme.TextSize.md
	box.Text = text
	box.ClearTextOnFocus = false
	box.BorderSizePixel = 0
	box.Active = true
	Theme.applyCorner(box, Theme.Radius.sm)
	Theme.applyStroke(box, Theme.Colors.stroke, 1)
	box.Parent = parent
	return box
end

local function flashLabel(lbl: TextLabel, good: boolean)
	if localSettings.reducedMotion then
		return
	end
	local target = lbl.TextColor3
	lbl.TextColor3 = if good then Theme.Colors.success else Theme.Colors.danger
	TweenService:Create(lbl, Theme.getTween("valueFlash"), { TextColor3 = target }):Play()
end

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function setSpeedSelected(speed: number)
	for s, btn in speedButtons do
		if (btn:GetAttribute("Selected") == true) ~= (s == speed) then
			Components.setSelected(btn, s == speed)
		end
	end
end

local function setToolSelected(tool: Types.ToolId)
	for id, btn in toolButtons do
		Components.setSelected(btn, id == tool)
	end
	if constructionDock then
		constructionDock.syncToolSelection(tool)
	end
end

local function hideInspect()
	inspectVisible = false
	if inspectPanel then
		inspectPanel.Visible = false
	end
	lastSelection = nil
	PlacementController.clearSelection()
	local demand = if gui then gui:FindFirstChild("DemandPanel") else nil
	if demand and demand:IsA("GuiObject") then
		local mode = Players.LocalPlayer:FindFirstChild("PlayerGui")
		local attr = if mode then mode:GetAttribute("GameplayMode") else nil
		demand.Visible = gui.AbsoluteSize.X >= 880 and gui.AbsoluteSize.Y >= 480 and (attr == nil or attr == "Manager")
	end
end

local function showInspect(info: Types.SelectionInfo)
	if info.kind == "empty" and (not info.message or info.message == "Empty lot" or info.message == "Cleared") then
		if info.message == "Cleared" then
			hideInspect()
			return
		end
	end
	lastSelection = info
	inspectVisible = true
	inspectPanel.Visible = true
	local demand = gui and gui:FindFirstChild("DemandPanel")
	if demand and demand:IsA("GuiObject") then
		demand.Visible = false
	end
	inspectTitle.Text = info.displayName or "Selection"

	local lines = {
		string.format("Cell (%d, %d)", info.x, info.z),
	}
	if info.zoneType then
		table.insert(lines, "Type: " .. info.zoneType)
	end
	if info.roadAccess ~= nil then
		table.insert(lines, "Road access: " .. (if info.roadAccess then "Yes" else "No"))
	end
	if info.landValue ~= nil then
		table.insert(lines, string.format("Land value: %d / 100", info.landValue))
	end
	if info.districtName then
		table.insert(lines, "District: " .. info.districtName)
	end
	if info.building then
		local b = info.building
		local BuildingDefs = require(ReplicatedStorage.Shared.BuildingDefs)
		table.insert(
			lines,
			string.format("Level %d · %s", b.level, BuildingDefs.stageLabel(b.level, b.status, b.upgradeProgress))
		)
		table.insert(lines, string.format("Status: %s", b.status))
		table.insert(lines, BuildingDefs.statusExplanation(b.status))
		table.insert(
			lines,
			string.format(
				"%s: %d / %d (%s)",
				if b.zoneType == "Residential" then "Residents" else "Jobs",
				b.occupied,
				b.capacity,
				FormatUtil.percent(info.occupancyPercent or 0)
			)
		)
		table.insert(
			lines,
			string.format("Upgrade %.0f%% · Decline %.0f%%", b.upgradeProgress * 100, b.abandonmentProgress * 100)
		)
		table.insert(lines, if b.operational then "Operational: Yes" else "Operational: No")
		if b.styleSeed then
			table.insert(lines, string.format("Visual seed: %d", b.styleSeed))
		end
		if b.utilities then
			local u = b.utilities
			table.insert(
				lines,
				string.format(
					"Utils P:%s/%s W:%s/%s S:%s/%s · Act %.0f%%",
					if u.powerConnected then "C" else "—",
					if u.powerSupplied then "OK" else "!",
					if u.waterConnected then "C" else "—",
					if u.waterSupplied then "OK" else "!",
					if u.sewageConnected then "C" else "—",
					if u.sewageCollected then "OK" else "!",
					u.activityMultiplier * 100
				)
			)
		end
		if info.serviceCoverage then
			local sc = info.serviceCoverage
			table.insert(
				lines,
				string.format(
					"Coverage F:%s P:%s H:%s E:%s W:%s",
					if sc.fire then "Y" else "N",
					if sc.police then "Y" else "N",
					if sc.healthcare then "Y" else "N",
					if sc.education then "Y" else "N",
					if sc.waste then "Y" else "N"
				)
			)
		end
	end
	if info.estimatedTaxPerTick ~= nil then
		table.insert(lines, string.format("Est. tax/tick: %s", FormatUtil.money(info.estimatedTaxPerTick)))
	end
	if info.maintenancePerTick ~= nil then
		table.insert(lines, string.format("Maint./tick: %s", FormatUtil.money(info.maintenancePerTick)))
	end
	if info.roadStats then
		local rs = info.roadStats
		table.insert(
			lines,
			string.format(
				"Traffic: %d/%d  Congestion %d%%  Speed %.1f",
				rs.vehicleCount,
				rs.capacity,
				rs.congestion,
				rs.avgSpeed
			)
		)
	end
	if info.message then
		table.insert(lines, "")
		table.insert(lines, info.message)
	end
	if ReleaseConfig.ENABLE_HUD_LAYOUT and inspectTab == "Overview" then
		local overview = { string.format("Cell (%d, %d)", info.x, info.z) }
		if info.building then
			local b = info.building
			table.insert(overview, string.format("%s · Level %d", b.zoneType, b.level))
			table.insert(
				overview,
				string.format(
					"%s  %d / %d",
					if b.zoneType == "Residential" then "Residents" else "Filled jobs",
					b.occupied,
					b.capacity
				)
			)
			table.insert(overview, b.status)
		elseif info.message then
			table.insert(overview, info.message)
		end
		if info.districtName then
			table.insert(overview, info.districtName)
		end
		inspectBody.Text = table.concat(overview, "\n")
	else
		inspectBody.Text = table.concat(lines, "\n")
	end

	local canBulldoze = info.kind == "building"
		or info.kind == "zone"
		or info.kind == "road"
		or info.kind == "utility_facility"
		or info.kind == "utility_conduit"
		or info.kind == "bus_stop"
		or info.kind == "civic"
	inspectBulldozeBtn.Visible = canBulldoze
	inspectBulldozeBtn.Active = canBulldoze
end

local function refreshTrafficText(state: Types.CityStateSnapshot)
	local t = state.traffic
	if not t then
		trafficBody.Text = "No traffic data yet."
		return
	end
	local routeLines = {}
	if state.busRoutes then
		for _, r in state.busRoutes do
			table.insert(
				routeLines,
				string.format(
					"  %s: %s · buses %d · ride %d · %s",
					r.name,
					if r.valid then "OK" else "INVALID",
					r.busCount,
					r.ridership,
					r.status
				)
			)
		end
	end
	trafficBody.Text = table.concat({
		string.format(
			"Vehicles active %d   Completed %d   Failed %d",
			t.activeVehicles,
			t.completedTrips,
			t.failedTrips
		),
		string.format(
			"Avg speed %.1f   Congestion %d%%   Congested segs %d",
			t.avgSpeed,
			t.overallCongestion,
			t.congestedSegments
		),
		"",
		string.format("Bus fleet %d   Active routes %d", t.busFleet, t.activeRoutes),
		string.format("Waiting ~%d   Served (cum) %d", t.passengersWaiting, t.passengersServed),
		string.format("Transit cost/tick %s", FormatUtil.money(t.transitOperatingCost)),
		"",
		"ROUTES",
		if #routeLines > 0 then table.concat(routeLines, "\n") else "  (none — place stops, Bus Route tool, Create)",
		"",
		"Legend: green <40 · yellow 40–70 · red >70 congestion",
		if #t.alerts > 0 then "Alerts: " .. table.concat(t.alerts, "; ") else "Alerts: none",
	}, "\n")
end

local function refreshInfraText(state: Types.CityStateSnapshot)
	local u = state.utilities
	if not u then
		infraBody.Text = "No utility data yet."
		return
	end
	local function block(title: string, s: Types.UtilityNetworkStats, extraLabel: string?): string
		local lines = {
			title,
			string.format("  Gen/Cap %.0f   Demand %.0f", s.generation, s.demand),
			string.format("  Supplied %.0f   Unsupplied %.0f", s.supplied, s.unsupplied),
			string.format("  Connected %d   Disconnected %d", s.connectedBuildings, s.disconnectedBuildings),
			string.format("  Facilities %d   Conduits %d", s.facilityCount, s.conduitCount),
			string.format("  Maint/tick %s   Util %d%%", FormatUtil.money(s.maintenance), s.utilization),
		}
		if extraLabel and s.extra ~= nil then
			table.insert(lines, string.format("  %s %.0f", extraLabel, s.extra))
		end
		return table.concat(lines, "\n")
	end
	infraBody.Text = table.concat({
		"Units = per simulation tick. Roads do not carry utilities.",
		"",
		block("ELECTRICITY", u.power),
		"",
		block("WATER", u.water),
		"",
		block("SEWAGE", u.sewage, "Untreated"),
		"",
		if #u.alerts > 0 then "Alerts: " .. table.concat(u.alerts, "; ") else "Alerts: none",
	}, "\n")
end

local function refreshAnalyticsChart(state: Types.CityStateSnapshot)
	if not analyticsChart or not analyticsTitle then
		return
	end
	analyticsChart:ClearAllChildren()
	local hist = state.history
	if not hist or #hist < 2 then
		analyticsTitle.Text = "Analytics — waiting for data"
		local empty = Instance.new("TextLabel")
		empty.Name = "EmptyState"
		empty.Size = UDim2.new(1, -24, 1, -16)
		empty.Position = UDim2.fromOffset(12, 8)
		empty.BackgroundTransparency = 1
		empty.Font = Theme.Font.body
		empty.TextSize = Theme.TextSize.sm
		empty.TextColor3 = Theme.Colors.textMuted
		empty.TextWrapped = true
		empty.Text = "Waiting for at least 2 simulation ticks to draw history charts."
		empty.Parent = analyticsChart
		return
	end
	local values: { number } = {}
	local label = "Population"
	for _, s in hist do
		if analyticsMetric == "happiness" then
			table.insert(values, s.happiness)
			label = "Happiness"
		elseif analyticsMetric == "congestion" then
			table.insert(values, s.congestion or 0)
			label = "Congestion"
		elseif analyticsMetric == "money" then
			table.insert(values, s.money)
			label = "Treasury"
		else
			table.insert(values, s.population)
			label = "Population"
		end
	end
	local minV, maxV = values[1], values[1]
	for _, v in values do
		minV = math.min(minV, v)
		maxV = math.max(maxV, v)
	end
	if maxV <= minV then
		maxV = minV + 1
	end
	analyticsTitle.Text = string.format(
		"Analytics — %s (%d samples)  [%s→%s]",
		label,
		#values,
		FormatUtil.compact(minV),
		FormatUtil.compact(maxV)
	)
	local n = #values
	local gap = 2
	local barW = math.max(3, math.floor((320 - gap * (n - 1)) / n))
	for i, v in values do
		local h = math.clamp((v - minV) / (maxV - minV), 0.05, 1)
		local bar = Instance.new("Frame")
		bar.Name = "B" .. i
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Theme.Colors.accent
		bar.Size = UDim2.new(0, barW, h, 0)
		bar.Position = UDim2.new(0, (i - 1) * (barW + gap), 1 - h, 0)
		bar.AnchorPoint = Vector2.new(0, 0)
		bar.Parent = analyticsChart
	end
end

local function formatTopFactors(list: { Types.DemandFactor }?, maxN: number): string
	if not list or #list == 0 then
		return ""
	end
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		return math.abs(a.delta) > math.abs(b.delta)
	end)
	local parts = {}
	for i = 1, math.min(maxN, #sorted) do
		local f = sorted[i]
		table.insert(parts, string.format("%s%s%.0f", f.label, if f.delta >= 0 then "+" else "", f.delta))
	end
	return table.concat(parts, " · ")
end

local function refreshDemandUI(state: Types.CityStateSnapshot)
	local values = {
		R = state.demand.residential,
		C = state.demand.commercial,
		I = state.demand.industrial,
	}
	local reasons = state.demandReasons or {
		residential = "",
		commercial = "",
		industrial = "",
	}
	local factors = state.demandFactors
	local colors = { R = Theme.Colors.zoneRes, C = Theme.Colors.zoneCom, I = Theme.Colors.zoneInd }

	for key, value in values do
		local fill = demandBars[key]
		local valLbl = demandValueLabels[key]
		if fill then
			TweenService:Create(fill, Theme.getTween("normal"), {
				Size = UDim2.new(math.clamp(value / 100, 0, 1), 0, 1, 0),
			}):Play()
			fill.BackgroundColor3 = colors[key]
		end
		if valLbl then
			valLbl.Text = tostring(value)
		end
	end
	if growthDetailsPanel and growthDetailsPanel.Visible and growthDetailsBody then
		local function section(title: string, value: number, reason: string, list: { Types.DemandFactor }?): string
			local factorsText = formatTopFactors(list, 3)
			return string.format(
				"%s demand  %d/100\n%s%s",
				title,
				value,
				reason,
				if factorsText ~= "" then ("\nFactors: " .. factorsText) else ""
			)
		end
		growthDetailsBody.Text = table.concat({
			section("Residential", values.R, reasons.residential, if factors then factors.residential else nil),
			"",
			section("Commercial", values.C, reasons.commercial, if factors then factors.commercial else nil),
			"",
			section("Industrial", values.I, reasons.industrial, if factors then factors.industrial else nil),
		}, "\n")
		local utilities = state.utilities
		local tool = FirstCityRules.advice({
			roads = state.roadCount or 0,
			homes = state.aggregates.residentialBuildings,
			money = state.money,
			cheapBuild = Config.ZONE_COST_PER_CELL,
			income = state.budget.totalIncome,
			powerMissing = if utilities then utilities.power.unsupplied else 0,
			powerGeneration = if utilities then utilities.power.generation else 0,
			waterMissing = if utilities then utilities.water.unsupplied else 0,
			waterGeneration = if utilities then utilities.water.generation else 0,
			sewage = if utilities then utilities.sewage.extra or 0 else 0,
			congestion = if state.businessOps then state.businessOps.congestion else 0,
			residential = values.R,
			commercial = values.C,
			industrial = values.I,
		})
		local advice = ({
			Road = { "Build a short road on open land.", "Select road" },
			ZoneResidential = { "Paint home lots directly beside a road.", "Select homes" },
			ZoneCommercial = { "Add shop lots near homes and roads.", "Select shops" },
			ZoneIndustrial = { "Paint job lots beside a road.", "Select industry" },
			Bulldozer = {
				"Undo a recent build from the City menu, or demolish an unused road for a partial refund.",
				"Select demolish",
			},
			SmallPowerPlant = {
				"Place a small power plant near the homes that need electricity.",
				"Select power plant",
			},
			PowerLine = { "Connect the power plant to buildings that need electricity.", "Select power line" },
			WaterTower = { "Place a water tower near buildings that need water.", "Select water tower" },
			WaterPipe = { "Connect the water source to buildings that need it.", "Select water pipe" },
			SewagePipe = { "Connect untreated sewage to a treatment facility.", "Select sewage pipe" },
			RoadUpgrade = { "Upgrade a busy road or give traffic another route.", "Select road upgrade" },
		})[tool]
		if growthAdvisorLabel then
			growthAdvisorLabel.Text = advice[1]
		end
		advisorTool = tool
		if growthAdvisorButton then
			growthAdvisorButton.Text = advice[2]
		end
	end
end

local function refreshEconomyText(state: Types.CityStateSnapshot)
	if not economyBody then
		return
	end
	local ind = state.economyIndicators
	local sc = state.supplyChain
	local tr = state.trade
	local tour = state.tourism
	local pol = state.economyPolicy
	local ops = state.businessOps
	local lines = {
		"=== METROPOLITAN ECONOMY ===",
		string.format(
			"Treasury %s · Net %s/tick",
			FormatUtil.money(state.money),
			FormatUtil.signedMoney(state.budget.netIncome)
		),
		if ops then string.format("City ops: %s", ops.summary) else "City ops: —",
	}
	if ind then
		table.insert(lines, "")
		table.insert(lines, "Indicators")
		table.insert(lines, string.format("  Employment %.0f%% · Unemp %.0f", ind.employmentRate, ind.unemployment))
		table.insert(
			lines,
			string.format("  Profitability %d · Purchasing power %d", ind.businessProfitability, ind.purchasingPower)
		)
		table.insert(
			lines,
			string.format("  Cost of living %d · Attractiveness %d", ind.costOfLiving, ind.cityAttractiveness)
		)
		table.insert(lines, string.format("  Growth %+.0f · %s", ind.economicGrowth, ind.workforceNote))
	end
	if pol then
		table.insert(lines, "")
		table.insert(lines, "Strategy: " .. pol.specializationName)
		table.insert(lines, "  " .. pol.specializationDescription)
		if #pol.activeEvents > 0 then
			for _, ev in pol.activeEvents do
				table.insert(lines, string.format("  EVENT %s (%dt left)", ev.title, ev.ticksLeft))
			end
		end
	end
	if sc then
		table.insert(lines, "")
		table.insert(lines, "Supply chain — " .. sc.shortageNote)
		for _, r in sc.resources do
			table.insert(
				lines,
				string.format("  %s  stock %.0f  +%.1f/−%.1f", r.displayName, r.stock, r.produced, r.consumed)
			)
		end
	end
	if tr then
		table.insert(lines, "")
		table.insert(lines, "Trade — " .. tr.note)
		table.insert(
			lines,
			string.format(
				"  Export %s (%d u) · Import %s (%d u)",
				FormatUtil.money(tr.exportRevenue),
				tr.exportUnits,
				FormatUtil.money(tr.importCost),
				tr.importUnits
			)
		)
		table.insert(
			lines,
			string.format(
				"  Connections %d · Cap %d · Auto %s",
				#tr.connections,
				tr.capacity,
				if tr.autoTrade then "ON" else "OFF"
			)
		)
	end
	if tour then
		table.insert(lines, "")
		table.insert(lines, "Tourism — " .. tour.note)
		table.insert(
			lines,
			string.format(
				"  Arrivals %d · Spend %s · Hotels %d%%",
				tour.arrivals,
				FormatUtil.money(tour.spending),
				tour.hotelOccupancy
			)
		)
		table.insert(
			lines,
			string.format(
				"  Attractions %d · Hotels %d · Rooms %d",
				tour.attractionCount,
				tour.hotelCount,
				tour.roomCapacity
			)
		)
	end
	economyBody.Text = table.concat(lines, "\n")
end

local function refreshBudgetText(state: Types.CityStateSnapshot)
	local b = state.budget
	budgetBody.Text = table.concat({
		string.format("LAST TICK (every %ds @ speed 1)", b.tickIntervalSeconds or Config.SIM_TICK_INTERVAL),
		string.format("Income   %s", FormatUtil.money(b.totalIncome)),
		string.format("  Residential  %s", FormatUtil.money(b.residentialTax)),
		string.format("  Commercial   %s", FormatUtil.money(b.commercialTax)),
		string.format("  Industrial   %s", FormatUtil.money(b.industrialTax)),
		string.format("Expenses %s", FormatUtil.money(b.totalExpenses)),
		string.format("  Roads        %s", FormatUtil.money(b.roadMaintenance)),
		string.format("  Buildings    %s", FormatUtil.money(b.buildingMaintenance)),
		string.format("  Power        %s", FormatUtil.money(b.powerMaintenance or 0)),
		string.format("  Water        %s", FormatUtil.money(b.waterMaintenance or 0)),
		string.format("  Sewage       %s", FormatUtil.money(b.sewageMaintenance or 0)),
		string.format("  Transit      %s", FormatUtil.money(b.transitMaintenance or 0)),
		string.format("  Fire         %s", FormatUtil.money(b.fireMaintenance or 0)),
		string.format("  Police       %s", FormatUtil.money(b.policeMaintenance or 0)),
		string.format("  Healthcare   %s", FormatUtil.money(b.healthcareMaintenance or 0)),
		string.format("  Education    %s", FormatUtil.money(b.educationMaintenance or 0)),
		string.format("  Waste        %s", FormatUtil.money(b.wasteMaintenance or 0)),
		string.format("  Tourism op.  %s", FormatUtil.money(b.tourismMaintenance or 0)),
		string.format("  Trade gates  %s", FormatUtil.money(b.connectionMaintenance or 0)),
		string.format("  Imports      %s", FormatUtil.money(b.importCost or 0)),
		"Income extras:",
		string.format("  Tickets      %s", FormatUtil.money(b.ticketRevenue or 0)),
		string.format("  Tourism      %s", FormatUtil.money(b.tourismRevenue or 0)),
		string.format("  Exports      %s", FormatUtil.money(b.exportRevenue or 0)),
		string.format("Net/tick %s", FormatUtil.signedMoney(b.netIncome)),
		"",
		string.format("PROJECTED  Net/min @1x: %s", FormatUtil.signedMoney(b.netPerMinute)),
		string.format("Treasury: %s", FormatUtil.money(state.money)),
	}, "\n")
	taxResBox.Text = tostring(state.taxRates.residential)
	taxComBox.Text = tostring(state.taxRates.commercial)
	taxIndBox.Text = tostring(state.taxRates.industrial)
end

local function refreshStatsText(state: Types.CityStateSnapshot)
	local a = state.aggregates
	local d = state.demand
	local reasons = table.concat(state.happinessReasons, "; ")
	if reasons == "" then
		reasons = "No major issues"
	end
	local levels = {}
	for lvl = 1, 5 do
		table.insert(levels, string.format("L%d:%d", lvl, a.levelCounts[lvl] or 0))
	end
	local popDelta = state.populationDelta or 0
	local deltaStr = if popDelta > 0 then "+" .. tostring(popDelta) elseif popDelta < 0 then tostring(popDelta) else "0"

	local hist = state.history
	local histLine = "History: (collecting after first ticks)"
	if hist and #hist >= 2 then
		local first = hist[1]
		local last = hist[#hist]
		histLine = string.format(
			"History (%d samples): Pop %d→%d  Happy %d→%d  $%s→%s",
			#hist,
			first.population,
			last.population,
			first.happiness,
			last.happiness,
			FormatUtil.compact(first.money),
			FormatUtil.compact(last.money)
		)
	end

	local eventLines = {}
	if state.cityEvents then
		for i, ev in state.cityEvents do
			if i > 4 then
				break
			end
			table.insert(eventLines, string.format("[%s] %s — %s", ev.severity, ev.title, ev.suggestedAction))
		end
	end
	if #eventLines == 0 then
		table.insert(eventLines, "No active city events")
	end

	statsBody.Text = table.concat({
		string.format("Population %d  (%s / tick)  Cap %d", a.population, deltaStr, a.residentialCapacity),
		string.format(
			"Occupancy %s   Vacant homes %d",
			FormatUtil.percent(
				if a.residentialCapacity > 0 then 100 * a.residentialOccupied / a.residentialCapacity else 0
			),
			a.residentialVacant
		),
		string.format("Workers %d | Jobs %d / %d", a.availableWorkers, a.totalJobsFilled, a.totalJobCapacity),
		string.format("Unemployment %d | Vacant jobs %d", a.unemployment, a.vacantJobs),
		string.format(
			"Com %d/%d   Ind %d/%d",
			a.commercialJobsFilled,
			a.commercialJobCapacity,
			a.industrialJobsFilled,
			a.industrialJobCapacity
		),
		state.workforceNote or "Workforce = pop × WORKFORCE_RATIO (aggregate)",
		"",
		string.format("Demand  R:%d  C:%d  I:%d", d.residential, d.commercial, d.industrial),
		string.format("  R: %s", state.demandReasons.residential),
		string.format("  C: %s", state.demandReasons.commercial),
		string.format("  I: %s", state.demandReasons.industrial),
		string.format("Happiness %d — %s", math.floor(state.happiness + 0.5), reasons),
		string.format("Avg land value %d", math.floor(state.avgLandValue + 0.5)),
		if state.cityStage then ("City stage: " .. state.cityStage.title) else "City stage: —",
		"",
		string.format(
			"Treasury %s   Net/tick %s",
			FormatUtil.money(state.money),
			FormatUtil.signedMoney(state.budget.netIncome)
		),
		string.format(
			"Roads %d   Zones %d   Buildings %d",
			state.roadCount or 0,
			state.zoneCount or 0,
			a.buildingCount
		),
		string.format("Abandoned %d   Levels %s", a.abandonedCount, table.concat(levels, " ")),
		string.format("Ped visuals %d (presentation only)", state.pedestrianVisuals or 0),
		histLine,
		"",
		(function()
			local ops = state.businessOps
			if not ops then
				return "Ops: (awaiting tick)"
			end
			return string.format(
				"Ops: %s\n  Employed %.0f%% · Jobs filled %.0f%% · Congestion %d\n  Shop pressure %d · Ind vacancy %d · Transit routes %d · Incidents %d",
				ops.summary,
				ops.employmentRate,
				ops.jobFillRate,
				ops.congestion,
				ops.shopPressure,
				ops.industryVacancy,
				ops.transitRoutes,
				ops.incidentsOpen
			)
		end)(),
		"",
		"Events:",
		table.concat(eventLines, "\n"),
	}, "\n")

	local svc = state.services
	if svc then
		statsBody.Text ..= "\n\n— Public services —\n" .. string.format(
			"Coverage F:%.0f%% P:%.0f%% H:%.0f%% E:%.0f%% W:%.0f%%\n",
			svc.fireCoverageShare * 100,
			svc.policeCoverageShare * 100,
			svc.healthcareCoverageShare * 100,
			svc.educationCoverageShare * 100,
			svc.wasteCoverageShare * 100
		) .. string.format(
			"Health %d  Edu %d  Clean %d  Crime risk %d\n",
			svc.healthcareQuality,
			svc.educationLevel,
			svc.cleanliness,
			svc.crimeRisk
		) .. string.format(
			"Waste gen %.1f / proc %.1f / backlog %.1f\n",
			svc.wasteGenerated,
			svc.wasteProcessed,
			svc.wasteBacklog
		) .. string.format(
			"Stations Fire %d Police %d Clinics %d Hosp %d Schools %d Waste %d",
			svc.fireStations,
			svc.policeStations,
			svc.clinics,
			svc.hospitals,
			svc.schools,
			svc.wasteFacilities
		)
		if state.activeDisaster then
			statsBody.Text ..= "\nDisaster: " .. state.activeDisaster
		end
		if state.incidents and #state.incidents > 0 then
			statsBody.Text ..= string.format("\nActive incidents: %d", #state.incidents)
		end
	end
end

function UIController.showNotification(message: string, kind: string?)
	Notify.push(message, kind)
end

function UIController.updateEconomy(snapshot: Types.EconomySnapshot)
	if moneyLabel then
		local prev = lastMoney
		moneyLabel.Text = FormatUtil.money(snapshot.money)
		if prev and snapshot.money ~= prev then
			flashLabel(moneyLabel, snapshot.money > prev)
		end
		lastMoney = snapshot.money
		moneyLabel.TextColor3 = if snapshot.money < 5000 then Theme.Colors.danger else Theme.Colors.success
	end
	if constructionDock then
		constructionDock.setMoney(snapshot.money)
	end
	if popLabel then
		popLabel.Text = FormatUtil.compact(snapshot.population)
	end
end

function UIController.updateCityState(state: Types.CityStateSnapshot)
	lastState = state

	if moneyLabel then
		local prev = lastMoney
		moneyLabel.Text = FormatUtil.money(state.money)
		if prev and state.money ~= prev then
			flashLabel(moneyLabel, state.money > prev)
		end
		lastMoney = state.money
		moneyLabel.TextColor3 = if state.money < 5000 then Theme.Colors.danger else Theme.Colors.success
	end
	if constructionDock then
		constructionDock.setMoney(state.money)
	end

	if state.budget then
		if netLabel then
			netLabel.Text = string.format(
				"In %s · Out %s",
				FormatUtil.compact(state.budget.totalIncome),
				FormatUtil.compact(state.budget.totalExpenses)
			)
			netLabel.TextColor3 = if state.budget.netIncome >= 0 then Theme.Colors.success else Theme.Colors.danger
			if state.budget.netIncome < 0 and not lastNetWarned then
				lastNetWarned = true
				Notify.push("City is running a deficit.", "warning")
			elseif state.budget.netIncome >= 0 then
				lastNetWarned = false
			end
		end
	elseif netLabel then
		netLabel.Text = "In — · Out —"
	end

	if popLabel then
		local delta = state.populationDelta or 0
		local suffix = if delta > 0 then " ↑" elseif delta < 0 then " ↓" else ""
		popLabel.Text = FormatUtil.compact(state.population) .. suffix
	end

	if happyLabel then
		happyLabel.Text = tostring(math.floor(state.happiness + 0.5)) .. "%"
		happyLabel.TextColor3 = if state.happiness < 40
			then Theme.Colors.danger
			elseif state.happiness > 65 then Theme.Colors.success
			else Theme.Colors.text
	end

	if dayLabel then
		dayLabel.Text = FormatUtil.day(state.day)
	end
	if envLabel and state.environment then
		local e = state.environment
		local tod = if e.isNight then "Night" else "Day"
		envLabel.Text = string.format("%s · %s", e.weatherName or e.weatherId, tod)
	end

	setSpeedSelected(state.simSpeed)
	refreshDemandUI(state)
	if budgetOpen then
		refreshBudgetText(state)
		refreshEconomyText(state)
	end
	if statsOpen then
		refreshStatsText(state)
	end
	if infraOpen then
		refreshInfraText(state)
	end
	if trafficOpen then
		refreshTrafficText(state)
	end
	-- Refresh active overlays after sim updates
	if overlayKind then
		local kind = overlayKind
		setOverlay(kind)
	elseif trafficOverlayOn then
		setTrafficOverlay(true)
	elseif cityView then
		local v = cityView
		setCityView(v)
	end
	if analyticsOpen then
		refreshAnalyticsChart(state)
	end
	if eventCenterOpen and refreshEventCenterUI then
		refreshEventCenterUI(state)
	elseif state.eventCenter and eventBadge then
		local n = state.eventCenter.activeCount
		eventBadge.Text = if n > 0 then tostring(n) else ""
		eventBadge.Visible = n > 0
	end
end

local function applyTaxRates()
	local r = tonumber(taxResBox.Text)
	local c = tonumber(taxComBox.Text)
	local i = tonumber(taxIndBox.Text)
	if not r or not c or not i then
		Notify.push("Enter numeric tax rates (0–20).", "error")
		return
	end
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.SetTaxRates:InvokeServer(r, c, i)
		end)
		if not ok or (result and result.ok == false) then
			Notify.push((result and result.message) or "Could not update tax rates.", "error")
			Feedback.fail()
		else
			Feedback.success()
		end
	end)
end

clearOverlay = function()
	if overlayFolder then
		overlayFolder:ClearAllChildren()
	end
	overlayKind = nil
end

local function ensureOverlayFolder(): Folder
	local Workspace = game:GetService("Workspace")
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local existing = parent:FindFirstChild("UtilityOverlay")
	if existing and existing:IsA("Folder") then
		overlayFolder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "UtilityOverlay"
	f.Parent = parent
	overlayFolder = f
	return f
end

setOverlay = function(kind: Types.UtilityNetworkKind?)
	clearOverlay()
	clearCityView()
	clearTrafficOverlay()
	if not kind then
		return
	end
	overlayKind = kind
	local folder = ensureOverlayFolder()
	local color = if kind == "Power"
		then UtilityConfig.POWER_LINE_COLOR
		elseif kind == "Water" then UtilityConfig.WATER_PIPE_COLOR
		else UtilityConfig.SEWAGE_PIPE_COLOR
	-- Highlight existing conduits/facilities by scanning attributes (client-side, no server round-trip)
	local city = game:GetService("Workspace"):FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	local utilRoot = city:FindFirstChild(Config.FOLDER_UTILITIES)
	if not utilRoot then
		return
	end
	for _, desc in utilRoot:GetDescendants() do
		if desc:IsA("BasePart") then
			local gx = desc:GetAttribute("GridX")
			local gz = desc:GetAttribute("GridZ")
			local conduit = desc:GetAttribute("UtilityConduit")
			local facNet = desc:GetAttribute("Network")
			local match = conduit == kind or facNet == kind
			if match and typeof(gx) == "number" and typeof(gz) == "number" then
				local plate = Instance.new("Part")
				plate.Name = "Overlay"
				plate.Anchored = true
				plate.CanCollide = false
				plate.CanQuery = false
				plate.CastShadow = false
				plate.Material = Enum.Material.Neon
				plate.Color = color
				plate.Transparency = UtilityConfig.OVERLAY_TRANSPARENCY
				plate.Size = Vector3.new(Config.GRID_SIZE * 0.9, 0.25, Config.GRID_SIZE * 0.9)
				plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.7)
				plate.Parent = folder
			end
		end
	end
end

clearTrafficOverlay = function()
	if trafficOverlayFolder then
		trafficOverlayFolder:ClearAllChildren()
	end
	trafficOverlayOn = false
end

clearCityView = function()
	if cityViewFolder then
		cityViewFolder:ClearAllChildren()
	end
	cityView = nil
	if cityViewLegend then
		cityViewLegend.Visible = false
	end
end

local function statusViewColor(status: string): Color3
	return Config.STATUS_COLORS[status :: Types.BuildingStatus] or Theme.Colors.textMuted
end

local function landValueColor(v: number): Color3
	local t = math.clamp(v / 100, 0, 1)
	return Theme.Colors.overlayLow:Lerp(Theme.Colors.overlayHigh, t)
end

local function occupancyColor(occ: number, cap: number): Color3
	if cap <= 0 then
		return Theme.Colors.textMuted
	end
	local t = math.clamp(occ / cap, 0, 1)
	return Theme.Colors.overlayAlert:Lerp(Theme.Colors.overlayHigh, t)
end

setCityView = function(view: string?)
	clearCityView()
	clearOverlay()
	clearTrafficOverlay()
	if not view then
		return
	end
	cityView = view
	local Workspace = game:GetService("Workspace")
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	local existing = city:FindFirstChild("CityInfoOverlay")
	if existing and existing:IsA("Folder") then
		cityViewFolder = existing
		existing:ClearAllChildren()
	else
		local f = Instance.new("Folder")
		f.Name = "CityInfoOverlay"
		f.Parent = city
		cityViewFolder = f
	end

	local legends = {
		Occupancy = "Occupancy — orange empty → teal full (buildings)",
		LandValue = "Land value — blue low → teal high",
		Status = "Building status — colors match problem indicators",
		Zoning = "Zoning — teal R / blue C / amber I",
		Density = "Population density — blue low → orange high residential",
		Happiness = "City happiness tint — orange low → teal high",
		Fire = "Fire coverage — teal covered buildings, orange uncovered",
		Police = "Police coverage — teal covered, orange uncovered",
		Healthcare = "Healthcare coverage — teal covered, orange uncovered",
		Education = "Education coverage — teal covered, orange uncovered",
		Waste = "Waste collection coverage — teal covered, orange uncovered",
		Crime = "Crime risk — teal low → orange high",
		Districts = "District boundaries (existing district plates highlighted)",
		RoadTypes = "Road hierarchy — color by road type (asphalt catalog)",
		Slope = "Terrain slope — raised cells highlighted in amber",
		Pollution = "Pollution — teal clean → orange industrial & policy pressure",
	}
	if cityViewLegend then
		cityViewLegend.Text = legends[view] or view
		cityViewLegend.Visible = true
	end

	if view == "Zoning" then
		local zones = city:FindFirstChild(Config.FOLDER_ZONES)
		if not zones then
			return
		end
		for _, zp in zones:GetChildren() do
			if zp:IsA("BasePart") then
				local zt = zp:GetAttribute("ZoneType")
				local gx = zp:GetAttribute("GridX")
				local gz = zp:GetAttribute("GridZ")
				if typeof(gx) == "number" and typeof(gz) == "number" then
					local color = if zt == "Residential"
						then Theme.Colors.zoneRes
						elseif zt == "Commercial" then Theme.Colors.zoneCom
						elseif zt == "Industrial" then Theme.Colors.zoneInd
						else Theme.Colors.textMuted
					local plate = Instance.new("Part")
					plate.Name = "ZOverlay"
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = color
					plate.Transparency = 0.55
					plate.Size = Vector3.new(Config.GRID_SIZE * 0.9, 0.2, Config.GRID_SIZE * 0.9)
					plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.55)
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	if view == "Districts" then
		local distFolder = city:FindFirstChild(ServiceConfig.FOLDER_DISTRICTS)
		if distFolder then
			for _, p in distFolder:GetChildren() do
				if p:IsA("BasePart") then
					local plate = p:Clone()
					plate.Transparency = 0.35
					plate.Material = Enum.Material.Neon
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	if view == "RoadTypes" then
		local roads = city:FindFirstChild(Config.FOLDER_ROADS)
		if roads then
			for _, child in roads:GetDescendants() do
				if child:IsA("BasePart") and child:GetAttribute("GridX") ~= nil then
					local rType = child:GetAttribute("RoadType")
					local def = RoadCatalog.get(if typeof(rType) == "string" then rType else nil)
					local gx = child:GetAttribute("GridX") :: number
					local gz = child:GetAttribute("GridZ") :: number
					local plate = Instance.new("Part")
					plate.Name = "RoadTypeOverlay"
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = def.color
					plate.Transparency = 0.4
					plate.Size = Vector3.new(Config.GRID_SIZE * 0.9, 0.25, Config.GRID_SIZE * 0.9)
					plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.7)
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	if view == "Slope" then
		local terrainFolder = city:FindFirstChild("TerrainHeights")
		if terrainFolder then
			for _, p in terrainFolder:GetChildren() do
				if p:IsA("BasePart") then
					local plate = p:Clone()
					plate.Material = Enum.Material.Neon
					plate.Color = Theme.Colors.overlayMid
					plate.Transparency = 0.35
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	local coverageViews = {
		Fire = true,
		Police = true,
		Healthcare = true,
		Education = true,
		Waste = true,
	}
	if coverageViews[view] then
		local svcFolder = city:FindFirstChild(ServiceConfig.FOLDER_SERVICES)
		local stations = {}
		if svcFolder then
			for _, m in svcFolder:GetChildren() do
				if m:IsA("Model") then
					local kind = m:GetAttribute("CivicKind")
					local def = if typeof(kind) == "string" then ServiceConfig.CIVIC[kind] else nil
					local gx = m:GetAttribute("GridX")
					local gz = m:GetAttribute("GridZ")
					if def and def.category == view and typeof(gx) == "number" and typeof(gz) == "number" then
						table.insert(stations, { x = gx, z = gz, r = def.radius })
					end
				end
			end
		end
		local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
		if buildings then
			for _, model in buildings:GetChildren() do
				if model:IsA("Model") and model.PrimaryPart then
					local gx = model:GetAttribute("GridX") or model.PrimaryPart:GetAttribute("GridX")
					local gz = model:GetAttribute("GridZ") or model.PrimaryPart:GetAttribute("GridZ")
					if typeof(gx) ~= "number" or typeof(gz) ~= "number" then
						local fx, fz = GridUtil.worldToGrid(model.PrimaryPart.Position)
						gx, gz = fx, fz
					end
					local covered = false
					for _, st in stations do
						if math.max(math.abs(st.x - gx), math.abs(st.z - gz)) <= st.r then
							covered = true
							break
						end
					end
					local plate = Instance.new("Part")
					plate.Name = "CovOverlay"
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = if covered then Theme.Colors.overlayHigh else Theme.Colors.overlayAlert
					plate.Transparency = 0.5
					plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.22, Config.GRID_SIZE * 0.85)
					plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.58)
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	if view == "Crime" then
		local risk = if lastState and lastState.services then lastState.services.crimeRisk else 40
		local t = math.clamp(risk / 100, 0, 1)
		local color = Theme.Colors.overlayHigh:Lerp(Theme.Colors.overlayAlert, t)
		local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
		if buildings then
			for _, model in buildings:GetChildren() do
				if model:IsA("Model") and model.PrimaryPart then
					local gx = model:GetAttribute("GridX") or model.PrimaryPart:GetAttribute("GridX")
					local gz = model:GetAttribute("GridZ") or model.PrimaryPart:GetAttribute("GridZ")
					if typeof(gx) ~= "number" or typeof(gz) ~= "number" then
						gx, gz = GridUtil.worldToGrid(model.PrimaryPart.Position)
					end
					local plate = Instance.new("Part")
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = color
					plate.Transparency = 0.55
					plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.2, Config.GRID_SIZE * 0.85)
					plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.58)
					plate.Parent = cityViewFolder
				end
			end
		end
		return
	end

	local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
	if not buildings then
		return
	end
	for _, model in buildings:GetChildren() do
		if model:IsA("Model") and model.PrimaryPart then
			local gx = model:GetAttribute("GridX") or model.PrimaryPart:GetAttribute("GridX")
			local gz = model:GetAttribute("GridZ") or model.PrimaryPart:GetAttribute("GridZ")
			if typeof(gx) ~= "number" then
				gx = model.PrimaryPart:GetAttribute("GridX")
			end
			if typeof(gz) ~= "number" then
				gz = model.PrimaryPart:GetAttribute("GridZ")
			end
			local wx, wz = model.PrimaryPart.Position.X, model.PrimaryPart.Position.Z
			local fallbackX, fallbackZ = GridUtil.worldToGrid(Vector3.new(wx, 0, wz))
			local cx = if typeof(gx) == "number" then gx else fallbackX
			local cz = if typeof(gz) == "number" then gz else fallbackZ

			local color = Theme.Colors.textMuted
			if view == "Occupancy" then
				local occ = model:GetAttribute("Occupied")
				local cap = model:GetAttribute("Capacity")
				if typeof(occ) == "number" and typeof(cap) == "number" then
					color = occupancyColor(occ, cap)
				end
			elseif view == "Density" then
				local zt = model:GetAttribute("ZoneType")
				local occ = model:GetAttribute("Occupied")
				if zt == "Residential" and typeof(occ) == "number" then
					local t = math.clamp(occ / 34, 0, 1) -- max L5 capacity
					color = Theme.Colors.overlayLow:Lerp(Theme.Colors.overlayAlert, t)
				else
					color = Theme.Colors.bgAlt
				end
			elseif view == "Happiness" then
				local h = if lastState then lastState.happiness else 55
				local t = math.clamp(h / 100, 0, 1)
				color = Theme.Colors.overlayAlert:Lerp(Theme.Colors.overlayHigh, t)
			elseif view == "LandValue" then
				local lv = model:GetAttribute("LandValue")
				if typeof(lv) == "number" then
					color = landValueColor(lv)
				end
			elseif view == "Pollution" then
				local ps = model:GetAttribute("PollutionScore")
				local zt = model:GetAttribute("ZoneType")
				local score = if typeof(ps) == "number" then ps else (if zt == "Industrial" then 0.4 else 0.05)
				local t = math.clamp(score / 1.2, 0, 1)
				color = Theme.Colors.overlayHigh:Lerp(Theme.Colors.overlayAlert, t)
			elseif view == "Status" then
				local st = model:GetAttribute("Status")
				if typeof(st) == "string" then
					color = statusViewColor(st)
				end
			end

			local plate = Instance.new("Part")
			plate.Name = "InfoOverlay"
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CastShadow = false
			plate.Material = Enum.Material.Neon
			plate.Color = color
			plate.Transparency = 0.5
			plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.22, Config.GRID_SIZE * 0.85)
			plate.Position = GridUtil.gridToWorld(cx, cz, Config.MAP_HEIGHT + 0.58)
			plate.Parent = cityViewFolder
		end
	end
end

setTrafficOverlay = function(enabled: boolean)
	if trafficOverlayFolder then
		trafficOverlayFolder:ClearAllChildren()
	end
	if not enabled then
		trafficOverlayOn = false
		return
	end
	clearOverlay()
	clearCityView()
	trafficOverlayOn = true
	local Workspace = game:GetService("Workspace")
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	local existing = city:FindFirstChild("TrafficOverlay")
	if existing and existing:IsA("Folder") then
		trafficOverlayFolder = existing
	else
		local f = Instance.new("Folder")
		f.Name = "TrafficOverlay"
		f.Parent = city
		trafficOverlayFolder = f
	end

	-- Phase 12: prefer authoritative congestion from city snapshot
	local cells = if lastState then lastState.congestionOverlay else nil
	if cells and #cells > 0 then
		for _, cell in cells do
			local cong = math.clamp(cell.congestion, 0, 100)
			if cong < 8 then
				continue
			end
			local color = if cong < 40
				then TrafficConfig.CONGESTION_LOW
				elseif cong < 70 then TrafficConfig.CONGESTION_MED
				else TrafficConfig.CONGESTION_HIGH
			local plate = Instance.new("Part")
			plate.Name = "TOverlay"
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CastShadow = false
			plate.Material = Enum.Material.Neon
			plate.Color = color
			plate.Transparency = TrafficConfig.OVERLAY_TRANSPARENCY
			plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.2, Config.GRID_SIZE * 0.85)
			plate.Position = GridUtil.gridToWorld(cell.x, cell.z, Config.MAP_HEIGHT + 0.65)
			plate.Parent = trafficOverlayFolder
		end
		return
	end

	-- Fallback: local vehicle proximity heuristic
	local roads = city:FindFirstChild(Config.FOLDER_ROADS)
	if not roads then
		return
	end
	local vehicles = city:FindFirstChild(Config.FOLDER_VEHICLES)
	for _, part in roads:GetChildren() do
		if part:IsA("BasePart") then
			local gx = part:GetAttribute("GridX")
			local gz = part:GetAttribute("GridZ")
			if typeof(gx) == "number" and typeof(gz) == "number" then
				local count = 0
				if vehicles then
					local center = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT)
					for _, vm in vehicles:GetChildren() do
						if vm:IsA("Model") and vm.PrimaryPart then
							if (vm.PrimaryPart.Position - center).Magnitude < Config.GRID_SIZE * 1.2 then
								count += 1
							end
						end
					end
				end
				if count == 0 then
					continue
				end
				local cong = math.clamp(count / TrafficConfig.CELL_CAPACITY * 100, 0, 100)
				local color = if cong < 40
					then TrafficConfig.CONGESTION_LOW
					elseif cong < 70 then TrafficConfig.CONGESTION_MED
					else TrafficConfig.CONGESTION_HIGH
				local plate = Instance.new("Part")
				plate.Name = "TOverlay"
				plate.Anchored = true
				plate.CanCollide = false
				plate.CanQuery = false
				plate.CastShadow = false
				plate.Material = Enum.Material.Neon
				plate.Color = color
				plate.Transparency = TrafficConfig.OVERLAY_TRANSPARENCY
				plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.2, Config.GRID_SIZE * 0.85)
				plate.Position = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + 0.65)
				plate.Parent = trafficOverlayFolder
			end
		end
	end
end

local function closePanels()
	budgetOpen = false
	statsOpen = false
	helpOpen = false
	analyticsOpen = false
	eventCenterOpen = false
	if analyticsPanel then
		analyticsPanel.Visible = false
	end
	if eventCenterPanel then
		eventCenterPanel.Visible = false
	end
	if growthDetailsPanel then
		growthDetailsPanel.Visible = false
	end
	infraOpen = false
	trafficOpen = false
	settingsOpen = false
	milestonesOpen = false
	economyOpen = false
	budgetPanel.Visible = false
	statsPanel.Visible = false
	helpPanel.Visible = false
	infraPanel.Visible = false
	if economyPanel then
		economyPanel.Visible = false
	end
	if trafficPanel then
		trafficPanel.Visible = false
	end
	if settingsPanel then
		settingsPanel.Visible = false
	end
	if milestonesPanel then
		milestonesPanel.Visible = false
	end
end

refreshEventCenterUI = function(state: Types.CityStateSnapshot?)
	if not eventCenterBody or not eventCenterList then
		return
	end
	local ec = if state then state.eventCenter else nil
	local goals = if state then state.goals else nil
	local stage = if state then state.cityStage else nil
	local header = if stage then ("Stage: " .. stage.title) else "Event Center"
	if ec then
		header ..= string.format("  ·  %d active", ec.activeCount)
	end
	if eventBadge and ec then
		eventBadge.Text = if ec.activeCount > 0 then tostring(ec.activeCount) else ""
		eventBadge.Visible = ec.activeCount > 0
	end
	eventCenterBody.Text = header

	if eventCenterSizeConnection then
		eventCenterSizeConnection:Disconnect()
		eventCenterSizeConnection = nil
	end
	eventCenterList:ClearAllChildren()
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, Theme.Space.sm)
	layout.Parent = eventCenterList
	eventCenterSizeConnection = layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if eventCenterList then
			eventCenterList.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + Theme.Space.md)
		end
	end)

	local order = 0
	local function addEntry(entry: Types.EventCenterEntry, dismissable: boolean)
		order += 1
		local row = Instance.new("Frame")
		row.Name = entry.id
		row.Size = UDim2.new(1, -8, 0, 104)
		row.BackgroundColor3 = Theme.Colors.bgElevated
		row.BackgroundTransparency = 0.1
		row.BorderSizePixel = 0
		row.LayoutOrder = order
		row.Parent = eventCenterList
		Theme.applyCorner(row, Theme.Radius.sm)
		local sevColor = if entry.severity == "critical"
			then Theme.Colors.danger
			elseif entry.severity == "warning" then Theme.Colors.warning
			elseif entry.severity == "success" then Theme.Colors.positive
			else Theme.Colors.textSecondary
		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -90, 0, 18)
		title.Position = UDim2.new(0, 8, 0, 4)
		title.BackgroundTransparency = 1
		title.Font = Theme.Font.bold
		title.TextSize = Theme.TextSize.sm
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = sevColor
		title.Text = string.format("[%s] %s", entry.category, entry.title)
		title.Parent = row
		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -90, 0, 44)
		body.Position = UDim2.new(0, 8, 0, 22)
		body.BackgroundTransparency = 1
		body.Font = Theme.Font.mono
		body.TextSize = Theme.TextSize.caption
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextWrapped = true
		body.TextColor3 = Theme.Colors.textSecondary
		body.Text = entry.explanation .. "\n→ " .. entry.suggestedAction
		body.Parent = row
		if typeof(entry.x) == "number" and typeof(entry.z) == "number" then
			local focusBtn = Components.button(row, "Focus", "Focus", UDim2.fromOffset(68, Theme.Target.minTouch))
			focusBtn.Position = UDim2.new(1, -76, 0, 4)
			local gx, gz = entry.x, entry.z
			focusBtn.Activated:Connect(function()
				local world = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT)
				CameraController.focusOn(world)
				Notify.push(string.format("Focused (%d,%d)", gx, gz), "info")
			end)
		end
		if dismissable and entry.kind == "CityEvent" then
			local disBtn = Components.button(row, "Dismiss", "Dismiss", UDim2.fromOffset(76, Theme.Target.minTouch))
			disBtn.Position = UDim2.new(1, -84, 0, 54)
			local eid = entry.id
			disBtn.Activated:Connect(function()
				task.spawn(function()
					local ok, result = pcall(function()
						return remotes.DismissCityEvent:InvokeServer(eid)
					end)
					if ok and result and result.ok then
						Notify.push("Dismissed", "info")
						if lastState and lastState.cityEvents then
							-- optimistic remove
							for i = #lastState.cityEvents, 1, -1 do
								if lastState.cityEvents[i].id == eid then
									table.remove(lastState.cityEvents, i)
								end
							end
						end
						if lastState then
							refreshEventCenterUI(lastState)
						end
					end
				end)
			end)
		end
	end

	if ec and ec.active then
		for _, entry in ec.active do
			addEntry(entry, true)
		end
	end

	-- Goals section
	if goals and #goals > 0 then
		order += 1
		local gHeader = Instance.new("TextLabel")
		gHeader.Size = UDim2.new(1, -8, 0, 22)
		gHeader.BackgroundTransparency = 1
		gHeader.Font = Theme.Font.bold
		gHeader.TextSize = Theme.TextSize.sm
		gHeader.TextColor3 = Theme.Colors.text
		gHeader.TextXAlignment = Enum.TextXAlignment.Left
		gHeader.Text = "Optional goals"
		gHeader.LayoutOrder = order
		gHeader.Parent = eventCenterList
		for _, g in goals do
			order += 1
			local row = Instance.new("Frame")
			row.Size = UDim2.new(1, -8, 0, 60)
			row.BackgroundColor3 = Theme.Colors.bgElevated
			row.BackgroundTransparency = 0.15
			row.BorderSizePixel = 0
			row.LayoutOrder = order
			row.Parent = eventCenterList
			Theme.applyCorner(row, Theme.Radius.sm)
			local t = Instance.new("TextLabel")
			t.Size = UDim2.new(1, -80, 1, -8)
			t.Position = UDim2.new(0, 8, 0, 4)
			t.BackgroundTransparency = 1
			t.Font = Theme.Font.mono
			t.TextSize = Theme.TextSize.caption
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextYAlignment = Enum.TextYAlignment.Top
			t.TextWrapped = true
			t.TextColor3 = Theme.Colors.textSecondary
			t.Text = string.format(
				"%s %s\n%s · %s · %s",
				if g.claimed then "✓" elseif g.complete then "★" else "○",
				g.title,
				g.progressLabel,
				FormatUtil.money(g.rewardMoney),
				g.category
			)
			t.Parent = row
			if g.complete and not g.claimed then
				local claim =
					Components.button(row, "Claim", "Claim", UDim2.fromOffset(76, Theme.Target.minTouch), "primary")
				claim.Position = UDim2.new(1, -84, 0.5, -Theme.Target.minTouch / 2)
				local gid = g.id
				claim.Activated:Connect(function()
					task.spawn(function()
						local ok, result = pcall(function()
							return remotes.ClaimGoal:InvokeServer(gid)
						end)
						if ok and result then
							Notify.push(result.message or "Claim", if result.ok then "success" else "error")
						end
					end)
				end)
			end
		end
	end

	-- Happiness factor summary
	if state and state.happinessFactors and #state.happinessFactors > 0 then
		order += 1
		local hf = Instance.new("TextLabel")
		hf.Size = UDim2.new(1, -8, 0, 60)
		hf.BackgroundTransparency = 1
		hf.Font = Theme.Font.mono
		hf.TextSize = Theme.TextSize.caption
		hf.TextColor3 = Theme.Colors.textSecondary
		hf.TextXAlignment = Enum.TextXAlignment.Left
		hf.TextYAlignment = Enum.TextYAlignment.Top
		hf.TextWrapped = true
		hf.LayoutOrder = order
		local parts = { "Happiness factors:" }
		for _, f in state.happinessFactors do
			if math.abs(f.delta) >= 0.5 then
				table.insert(parts, string.format("  %s %+.1f", f.label, f.delta))
			end
		end
		hf.Text = table.concat(parts, "\n")
		hf.Parent = eventCenterList
	end

	if order == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.Name = "EmptyState"
		emptyLbl.Size = UDim2.new(1, -16, 0, 48)
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Theme.Font.body
		emptyLbl.TextSize = Theme.TextSize.sm
		emptyLbl.TextColor3 = Theme.Colors.textMuted
		emptyLbl.TextWrapped = true
		emptyLbl.Text = if state == nil
			then "Loading city alerts and goals…"
			else "No active alerts, incidents, or goals right now."
		emptyLbl.Parent = eventCenterList
	end

	eventCenterList.CanvasSize = UDim2.fromOffset(0, layout.AbsoluteContentSize.Y + Theme.Space.md)
end

local function applyPlayerSettings(settings: Types.PlayerSettings)
	localSettings = settings
	Feedback.setEnabled(settings.uiSounds == true)
	Theme.setReducedMotion(settings.reducedMotion == true)
	PlacementController.setPlacementEffects(settings.visualQuality ~= 1 and not settings.reducedMotion)
	CameraController.applySettings(settings.cameraSpeed, settings.reducedMotion)
	EnvironmentController.applySettings(settings)
end

local function pushSettingsToServer()
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.SetPlayerSettings:InvokeServer(localSettings)
		end)
		if ok and result and result.ok and result.settings then
			applyPlayerSettings(result.settings)
			Notify.push("Settings saved", "success")
		elseif ok and result and result.message then
			Notify.push(result.message, "warning")
			-- Still apply locally for guests
			applyPlayerSettings(localSettings)
		else
			applyPlayerSettings(localSettings)
		end
	end)
end

local function applySaveStatus(status: Types.SaveStatusSnapshot)
	isCityOwner = status.isOwner == true
	guestBuildAllowed = status.guestBuildAllowed == true
	if guestBuildPermissionButton then
		guestBuildPermissionButton.Text = if not isCityOwner
			then "Guest building: host only"
			elseif guestBuildAllowed then "Guest building: allowed"
			else "Guest building: view-only"
		guestBuildPermissionButton.Active = isCityOwner
		guestBuildPermissionButton.TextColor3 = if isCityOwner then Theme.Colors.text else Theme.Colors.textMuted
	end
	if loadingOverlay then
		local show = status.loading or not status.ready
		loadingOverlay.Visible = show
		loadingOverlay.Active = show
	end
	if loadingLabel then
		loadingLabel.Text = status.message or (if status.loading then "Loading city…" else "Preparing…")
	end
	if cityNameLabel and status.cityName and status.cityName ~= "" then
		cityNameLabel.Text = status.cityName
		cityNameLabel.Visible = true
	elseif cityNameLabel and status.ready then
		cityNameLabel.Text = "City"
	end
	if saveLabel then
		local host = if status.isOwner then "Host" else "Guest"
		local saveTxt = if status.saving
			then "Saving…"
			elseif status.dirty then "Unsaved"
			elseif status.lastSaveOk == false then "Save error"
			elseif status.lastSaveAt then "Saved"
			else "—"
		saveLabel.Text = string.format("%s · %s", host, saveTxt)
		saveLabel.TextColor3 = if status.lastSaveOk == false
			then Theme.Colors.danger
			elseif status.dirty then Theme.Colors.accent
			else Theme.Colors.textDim
	end
	if status.settings then
		applyPlayerSettings(status.settings)
	end
end

local function toggleBudget()
	local open = not budgetOpen
	closePanels()
	budgetOpen = open
	budgetPanel.Visible = open
	if open and lastState then
		refreshBudgetText(lastState)
	end
end

local function toggleEconomy()
	local open = not economyOpen
	closePanels()
	economyOpen = open
	if economyPanel then
		economyPanel.Visible = open
	end
	if open and lastState then
		refreshEconomyText(lastState)
	end
end

local function toggleStats()
	local open = not statsOpen
	closePanels()
	statsOpen = open
	statsPanel.Visible = open
	if open and lastState then
		refreshStatsText(lastState)
	end
end

local function toggleAnalytics()
	local open = not analyticsOpen
	closePanels()
	analyticsOpen = open
	if analyticsPanel then
		analyticsPanel.Visible = open
	end
	if open and lastState then
		refreshAnalyticsChart(lastState)
	end
end

local function toggleHelp()
	local open = not helpOpen
	closePanels()
	helpOpen = open
	helpPanel.Visible = open
end

function UIController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local existing = playerGui:FindFirstChild("CityHUD")
	if existing then
		existing:Destroy()
	end

	gui = Instance.new("ScreenGui")
	gui.Name = "CityHUD"
	gui.ResetOnSpawn = false
	gui.Enabled = true
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	Notify.mount(gui)
	InteriorController.mount(gui, function()
		return GameplayModeController.getMode() == "Citizen"
	end)

	------------------------------------------------------------------
	-- Phase 15 slim top information bar
	------------------------------------------------------------------
	local top = panel(gui, "TopBar", UDim2.new(1, -24, 0, Theme.Layout.topBarHeight), UDim2.new(0, 12, 0, 8), true)
	top.ClipsDescendants = true
	local topContent = Instance.new("ScrollingFrame")
	topContent.Name = "Contents"
	topContent.Position = UDim2.fromOffset(Theme.Space.sm, 0)
	topContent.Size = UDim2.new(1, -Theme.Space.md, 1, 0)
	topContent.BackgroundTransparency = 1
	topContent.BorderSizePixel = 0
	topContent.ScrollBarThickness = 3
	topContent.ScrollBarImageColor3 = Theme.Colors.textMuted
	topContent.ScrollingDirection = Enum.ScrollingDirection.X
	topContent.AutomaticCanvasSize = Enum.AutomaticSize.X
	topContent.CanvasSize = UDim2.new()
	topContent.Parent = top
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, Theme.Space.sm)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topContent

	local function topSeg(name: string, order: number): Frame
		local seg = Components.segment(topContent, name)
		seg.LayoutOrder = order
		return seg
	end

	local citySeg = topSeg("City", 1)
	local function readout(
		parent: Frame,
		name: string,
		caption: string,
		value: string,
		width: number
	): (TextLabel, TextLabel)
		local cell = Instance.new("Frame")
		cell.Name = name
		cell.Size = UDim2.fromOffset(width, 44)
		cell.BackgroundTransparency = 1
		cell.Parent = parent
		local main = label(cell, "Value", value, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 19))
		main.Font = Theme.Font.bold
		main.TextTruncate = Enum.TextTruncate.AtEnd
		local detail = label(cell, "Caption", caption, UDim2.new(1, 0, 0, 17), UDim2.fromOffset(0, 2))
		detail.TextSize = Theme.TextSize.caption
		detail.TextColor3 = Theme.Colors.textSecondary
		detail.TextTruncate = Enum.TextTruncate.AtEnd
		return main, detail
	end
	cityNameLabel, saveLabel = readout(citySeg, "Identity", "Save status", "City", 120)
	cityNameLabel.Font = Theme.Font.bold
	cityNameLabel.TextSize = Theme.TextSize.sm
	cityNameLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local moneySeg = topSeg("Money", 3)
	moneyLabel, netLabel =
		readout(moneySeg, "Treasury", "In — · Out —", FormatUtil.money(Config.STARTING_MONEY), 104)
	moneyLabel.Font = Theme.Font.bold
	moneyLabel.TextSize = Theme.TextSize.md
	moneyLabel.TextColor3 = Theme.Colors.success

	local demoSeg = topSeg("Demo", 5)
	popLabel = readout(demoSeg, "People", "Population", "0", 82)
	happyLabel = readout(demoSeg, "Happiness", "Happiness", "55%", 72)
	local happinessCell = happyLabel.Parent

	local timeSeg = topSeg("Time", 7)
	dayLabel, envLabel = readout(timeSeg, "Calendar", "Clear · Day", "Day 1", 110)

	local speedCluster = Instance.new("Frame")
	speedCluster.Name = "Speed"
	speedCluster.BackgroundTransparency = 1
	speedCluster.Size = UDim2.fromOffset(188, Theme.Target.minTouch)
	speedCluster.LayoutOrder = 8
	speedCluster.Parent = topContent
	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.Padding = UDim.new(0, 3)
	sLayout.Parent = speedCluster

	for _, def in
		{
			{ 0, "Pause" },
			{ 1, "1×" },
			{ 2, "2×" },
			{ 3, "3×" },
		}
	do
		local speed = def[1] :: number
		local btn = button(speedCluster, "Sp" .. speed, def[2] :: string, UDim2.fromOffset(44, 44))
		btn.TextSize = Theme.TextSize.caption
		speedButtons[speed] = btn
		btn.Activated:Connect(function()
			remotes.SetSimSpeed:FireServer(speed)
			setSpeedSelected(speed)
		end)
	end
	setSpeedSelected(Config.DEFAULT_SIM_SPEED)

	local menuButton = button(topContent, "CityMenu", "Menu", UDim2.fromOffset(56, 44))
	menuButton.LayoutOrder = 12
	local menu = panel(gui, "CityMenu", UDim2.fromOffset(344, 322), UDim2.new(1, -356, 0, 80), true)
	menu.Visible = false
	menu.Active = true
	menu.ZIndex = 10
	Theme.applyPadding(menu, Theme.Space.md)
	label(menu, "Title", "City menu", UDim2.new(1, -66, 0, 44)).Font = Theme.Font.bold
	local closeMenu = button(menu, "Close", "Close", UDim2.fromOffset(62, 44))
	closeMenu.Position = UDim2.new(1, -62, 0, 0)
	closeMenu.Activated:Connect(function()
		menu.Visible = false
	end)
	menuButton.Activated:Connect(function()
		menu.Visible = not menu.Visible
		if menu.Visible and constructionDock then
			constructionDock.closeContext()
		end
	end)
	local menuScroll = Components.scrollArea(menu, "Options", UDim2.new(1, 0, 1, -52))
	menuScroll.Position = UDim2.fromOffset(0, 52)
	local menuLayout = Instance.new("UIListLayout")
	menuLayout.SortOrder = Enum.SortOrder.LayoutOrder
	menuLayout.Padding = UDim.new(0, Theme.Space.sm)
	menuLayout.Parent = menuScroll

	local mgmt = Instance.new("Frame")
	mgmt.Name = "Management"
	mgmt.BackgroundTransparency = 1
	mgmt.Size = UDim2.fromOffset(0, Theme.Target.minTouch)
	mgmt.AutomaticSize = Enum.AutomaticSize.X
	mgmt.LayoutOrder = 11
	mgmt.Parent = topContent
	local mLayout = Instance.new("UIListLayout")
	mLayout.FillDirection = Enum.FillDirection.Horizontal
	mLayout.Padding = UDim.new(0, 3)
	mLayout.Parent = mgmt
	local menuGrid = Instance.new("UIGridLayout")
	menuGrid.CellSize = UDim2.new(1 / 3, -6, 0, 44)
	menuGrid.CellPadding = UDim2.fromOffset(6, 6)
	menuGrid.FillDirectionMaxCells = 3
	menuGrid.SortOrder = Enum.SortOrder.LayoutOrder
	menuGrid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		if mgmt.Parent == menuScroll then
			mgmt.Size = UDim2.new(1, -6, 0, menuGrid.AbsoluteContentSize.Y)
		end
	end)

	local actionCount = 0
	local function mgmtBtn(name: string, caption: string, onClick: () -> (), accent: Color3?): TextButton
		local btn = button(mgmt, name, caption, UDim2.fromOffset(math.max(44, #caption * 7 + 12), 44))
		btn.TextSize = Theme.TextSize.xs
		if accent then
			btn.TextColor3 = accent
		end
		actionCount += 1
		btn.LayoutOrder = actionCount
		btn.Activated:Connect(function()
			menu.Visible = false
			onClick()
		end)
		return btn
	end

	mgmtBtn("Budget", "Budget", toggleBudget)
	mgmtBtn("Economy", "Economy", toggleEconomy, Theme.Colors.accent)
	mgmtBtn("Stats", "City", toggleStats)
	mgmtBtn("Charts", "Charts", toggleAnalytics)
	mgmtBtn("Infra", "Infra", function()
		local open = not infraOpen
		closePanels()
		infraOpen = open
		infraPanel.Visible = open
		if open and lastState then
			refreshInfraText(lastState)
		end
	end)
	mgmtBtn("Traffic", "Traffic", function()
		local open = not trafficOpen
		closePanels()
		trafficOpen = open
		trafficPanel.Visible = open
		if open and lastState then
			refreshTrafficText(lastState)
		end
	end)
	mgmtBtn("Views", "Views", function()
		if viewsToolbar then
			viewsToolbar.Visible = not viewsToolbar.Visible
		end
	end, Theme.Colors.info)
	mgmtBtn("Miles", "Goals", function()
		local open = not milestonesOpen
		closePanels()
		milestonesOpen = open
		milestonesPanel.Visible = open
		if open then
			task.spawn(function()
				local ok, list = pcall(function()
					return remotes.RequestMilestones:InvokeServer()
				end)
				if ok and list and milestonesBody then
					local lines = {}
					for _, m in list do
						if not m.unlocked then
							table.insert(
								lines,
								string.format("Next goal · %s\n%s\n%s", m.title, m.description, m.progressLabel or "")
							)
							break
						end
					end
					if lastState and lastState.cityStage then
						table.insert(lines, "City stage · " .. lastState.cityStage.title)
					end
					for _, m in list do
						table.insert(
							lines,
							string.format(
								"%s %s\n  %s\n  %s · reward %s",
								if m.unlocked then "✓" else "○",
								m.title,
								m.description,
								m.progressLabel or "",
								FormatUtil.money(m.rewardMoney)
							)
						)
					end
					milestonesBody.Text = table.concat(lines, "\n\n")
				end
			end)
		end
	end)
	local bAlerts = mgmtBtn("Alerts", "Alerts", function()
		local open = not eventCenterOpen
		closePanels()
		eventCenterOpen = open
		if eventCenterPanel then
			eventCenterPanel.Visible = open
		end
		if open then
			refreshEventCenterUI(lastState)
		end
	end, Theme.Colors.warning)
	eventBadge = label(bAlerts, "Badge", "", UDim2.fromOffset(14, 12), UDim2.new(1, -12, 0, -2))
	eventBadge.BackgroundColor3 = Theme.Colors.danger
	eventBadge.BackgroundTransparency = 0.1
	eventBadge.TextColor3 = Color3.new(1, 1, 1)
	eventBadge.TextSize = 9
	eventBadge.Visible = false
	Theme.applyCorner(eventBadge, Theme.Radius.sm)

	mgmtBtn("Settings", "⚙", function()
		local open = not settingsOpen
		closePanels()
		settingsOpen = open
		settingsPanel.Visible = open
	end)
	mgmtBtn("Help", "?", toggleHelp)

	------------------------------------------------------------------
	-- Demand bars (left)
	------------------------------------------------------------------
	local demandPanel = panel(
		gui,
		"DemandPanel",
		UDim2.new(0, 248, 0, 140),
		UDim2.new(0, Theme.Layout.sidePad, 0, Theme.Layout.topBarHeight + 16),
		true
	)
	Theme.applyPadding(demandPanel, Theme.Space.md)
	local demandTitle = label(demandPanel, "Title", "Demand", UDim2.new(1, -98, 0, 44))
	demandTitle.Font = Theme.Font.bold
	local whyButton = Components.button(demandPanel, "WhyGrowthButton", "Next move", UDim2.fromOffset(90, 44))
	whyButton.Position = UDim2.new(1, -90, 0, 0)
	whyButton.TextSize = Theme.TextSize.caption

	local function makeDemandRow(key: string, title: string, y: number, color: Color3)
		label(demandPanel, key .. "T", title, UDim2.fromOffset(92, 18), UDim2.fromOffset(0, y)).TextSize =
			Theme.TextSize.caption
		local track = Instance.new("Frame")
		track.Name = key .. "Track"
		track.Size = UDim2.new(1, -122, 0, 7)
		track.Position = UDim2.fromOffset(88, y + 6)
		track.BackgroundColor3 = Theme.Colors.bg
		track.BorderSizePixel = 0
		Theme.applyCorner(track, 3)
		track.Parent = demandPanel
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.new(0, 0, 1, 0)
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		Theme.applyCorner(fill, 3)
		fill.Parent = track
		demandBars[key] = fill
		local val = label(demandPanel, key .. "V", "—", UDim2.fromOffset(27, 18), UDim2.new(1, -27, 0, y))
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.TextSize = Theme.TextSize.caption
		demandValueLabels[key] = val
	end
	makeDemandRow("R", "Residential", 46, Theme.Colors.zoneRes)
	makeDemandRow("C", "Commercial", 70, Theme.Colors.zoneCom)
	makeDemandRow("I", "Industrial", 94, Theme.Colors.zoneInd)

	growthDetailsPanel = panel(
		gui,
		"WhyGrowthPanel",
		UDim2.fromOffset(340, 270),
		UDim2.new(0, Theme.Layout.sidePad, 0, Theme.Layout.topBarHeight + 16),
		true
	)
	growthDetailsPanel.Visible = false
	local growthTitle =
		Components.label(growthDetailsPanel, "Title", "City growth", UDim2.new(1, -64, 0, 24), UDim2.fromOffset(10, 8))
	growthTitle.Font = Theme.Font.bold
	growthTitle.TextSize = Theme.TextSize.md
	growthTitle.TextColor3 = Theme.Colors.accentMuted
	local closeGrowth = button(growthDetailsPanel, "Close", "×", UDim2.fromOffset(44, 44))
	closeGrowth.Position = UDim2.new(1, -48, 0, 4)
	closeGrowth.Activated:Connect(function()
		if growthDetailsPanel then
			growthDetailsPanel.Visible = false
		end
	end)
	growthAdvisorLabel = Components.label(
		growthDetailsPanel,
		"NextAction",
		"NEXT: Waiting for city data…",
		UDim2.new(1, -20, 0, 42),
		UDim2.fromOffset(10, 34)
	)
	growthAdvisorLabel.TextWrapped = true
	growthAdvisorLabel.TextYAlignment = Enum.TextYAlignment.Top
	growthAdvisorLabel.TextSize = Theme.TextSize.sm
	growthAdvisorLabel.TextColor3 = Theme.Colors.accent
	local growthScroll = Components.scrollArea(growthDetailsPanel, "GrowthDetails", UDim2.new(1, -20, 1, -136))
	growthScroll.Position = UDim2.fromOffset(10, 80)
	growthDetailsBody = Components.label(growthScroll, "Details", "Waiting for city data…", UDim2.new(1, -8, 0, 0))
	growthDetailsBody.AutomaticSize = Enum.AutomaticSize.Y
	growthDetailsBody.TextWrapped = true
	growthDetailsBody.TextYAlignment = Enum.TextYAlignment.Top
	growthDetailsBody.TextSize = Theme.TextSize.sm
	growthDetailsBody.TextColor3 = Theme.Colors.text
	growthAdvisorButton =
		Components.button(growthDetailsPanel, "AdvisorAction", "Show Homes", UDim2.fromOffset(160, 44))
	growthAdvisorButton.Position = UDim2.new(1, -172, 1, -48)
	local function toggleDemandDetails()
		local opening = growthDetailsPanel ~= nil and not growthDetailsPanel.Visible
		closePanels()
		if growthDetailsPanel then
			growthDetailsPanel.Visible = opening
		end
		if opening and lastState then
			refreshDemandUI(lastState)
		elseif opening then
			advisorTool = nil
			if growthAdvisorLabel then
				growthAdvisorLabel.Text = "NEXT: Waiting for city data before making a suggestion."
			end
			if growthAdvisorButton then
				growthAdvisorButton.Text = "Loading…"
			end
		end
	end
	whyButton.Activated:Connect(toggleDemandDetails)
	local demandShortcut = mgmtBtn("Demand", "Next move", toggleDemandDetails)

	local modes = Instance.new("Frame")
	modes.Name = "Modes"
	modes.LayoutOrder = 20
	modes.Size = UDim2.new(1, -6, 0, 94)
	modes.BackgroundTransparency = 1
	modes.Parent = menuScroll
	local modeGrid = menuGrid:Clone()
	modeGrid.Parent = modes
	for index, mode in { "Manager", "Citizen", "Drive", "Fly", "Garage" } do
		local modeButton = button(modes, mode, if mode == "Manager" then "Manage" else mode, UDim2.fromOffset(72, 44))
		modeButton.LayoutOrder = index
		modeButton.Activated:Connect(function()
			menu.Visible = false
			if mode == "Garage" then
				GameplayModeController.toggleGarage()
			else
				GameplayModeController.requestMode(mode)
			end
		end)
	end

	------------------------------------------------------------------
	-- Cost hint under top bar center
	------------------------------------------------------------------
	costHintLabel =
		label(gui, "CostHint", "", UDim2.new(0, 220, 0, 22), UDim2.new(0.5, -110, 0, Theme.Layout.topBarHeight + 18))
	costHintLabel.BackgroundColor3 = Theme.Colors.bgElevated
	costHintLabel.BackgroundTransparency = 0.2
	costHintLabel.TextXAlignment = Enum.TextXAlignment.Center
	costHintLabel.TextSize = Theme.TextSize.sm
	costHintLabel.Visible = false
	Theme.applyCorner(costHintLabel, Theme.Radius.sm)

	------------------------------------------------------------------
	-- Phase 15 construction dock (replaces sprawling bottom toolbar)
	------------------------------------------------------------------
	local legacyTools = Instance.new("Folder")
	legacyTools.Name = "LegacyToolHosts"
	legacyTools.Parent = gui

	local bottom = panel(legacyTools, "Toolbar", UDim2.fromOffset(1, 1), UDim2.new())
	bottom.Visible = false

	local function addTool(tool: Types.ToolId, title: string, sub: string, color: Color3?, parentFrame: Frame?)
		local host = parentFrame or bottom
		local btn = button(host, tool, title .. "\n" .. sub, UDim2.fromOffset(72, 64))
		btn.TextSize = Theme.TextSize.xs
		toolButtons[tool] = btn
		if color then
			btn.TextColor3 = color
		end
		btn.MouseButton1Click:Connect(function()
			PlacementController.setTool(tool)
		end)
	end

	constructionDock = ConstructionDock.mount(gui, PlacementController, {
		onBusRouteCreate = function()
			task.spawn(function()
				local result = PlacementController.commitBusRoute(nil, TrafficConfig.DEFAULT_BUSES_PER_ROUTE)
				if result then
					if result.ok then
						Notify.push(result.message or "Route created", "success")
						Feedback.success()
					else
						Notify.push(result.message or "Could not create bus route.", "error")
						Feedback.fail()
					end
				end
			end)
		end,
		onDistrictCreate = function()
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.CreateDistrict:InvokeServer(nil)
				end)
				if ok and result and result.ok then
					Notify.push(result.message or "District created", "success")
					PlacementController.setTool("DistrictPaint")
				else
					Notify.push((result and result.message) or "Could not create district.", "error")
				end
			end)
		end,
	})
	constructionDock.onCategoryChanged(function(category)
		if category then
			menu.Visible = false
		end
	end)
	if growthAdvisorButton then
		growthAdvisorButton.Activated:Connect(function()
			local tool = advisorTool
			if not tool then
				return
			end
			PlacementController.setTool(tool)
			if constructionDock then
				constructionDock.openCategoryForTool(tool)
			end
			if growthDetailsPanel then
				growthDetailsPanel.Visible = false
			end
			Notify.push("Tool selected. Place it on the map to follow this suggestion.", "info")
		end)
	end

	-- Info-views strip (above construction dock)
	viewsToolbar = panel(gui, "ViewsToolbar", UDim2.fromOffset(920, 60), UDim2.new())
	viewsToolbar.AnchorPoint = Vector2.new(0.5, 1)
	viewsToolbar.Position = UDim2.new(0.5, 0, 1, -(Theme.Layout.toolbarHeight + Theme.Space.xl))
	viewsToolbar.Visible = false
	Theme.applyPadding(viewsToolbar, Theme.Space.xs)
	local viewScroll = Components.scrollArea(viewsToolbar, "Options", UDim2.fromScale(1, 1))
	viewScroll.ScrollingDirection = Enum.ScrollingDirection.X
	viewScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	viewScroll.ScrollBarThickness = 3
	local vLayout = Instance.new("UIListLayout")
	vLayout.FillDirection = Enum.FillDirection.Horizontal
	vLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	vLayout.Padding = UDim.new(0, Theme.Space.xs)
	vLayout.Parent = viewScroll

	local function addViewToggle(id: string, title: string)
		local btn = button(viewScroll, id, title, UDim2.fromOffset(80, 44))
		btn.TextSize = Theme.TextSize.xs
		btn.Activated:Connect(function()
			if cityView == id then
				setCityView(nil)
			else
				setCityView(id)
			end
		end)
	end
	addViewToggle("Occupancy", "Occupancy")
	addViewToggle("LandValue", "Land value")
	addViewToggle("Status", "Status")
	addViewToggle("Zoning", "Zoning")
	addViewToggle("Density", "Density")
	addViewToggle("Happiness", "Happy")
	addViewToggle("Fire", "Fire")
	addViewToggle("Police", "Police")
	addViewToggle("Healthcare", "Health")
	addViewToggle("Education", "Edu")
	addViewToggle("Waste", "Waste")
	addViewToggle("Crime", "Crime")
	addViewToggle("Districts", "Dist.")
	addViewToggle("RoadTypes", "Roads")
	addViewToggle("Slope", "Slope")
	addViewToggle("Pollution", "Pollute")
	local clearViews = button(viewScroll, "ClearViews", "Off", UDim2.fromOffset(48, 44))
	clearViews.TextSize = Theme.TextSize.xs
	clearViews.MouseButton1Click:Connect(function()
		setCityView(nil)
	end)

	-- Legacy toolbars kept for tool registration; Phase 15 dock is primary UX
	infraToolbar = panel(legacyTools, "InfraToolbar", UDim2.new(0, 780, 0, 72), UDim2.new())
	infraToolbar.Visible = false
	Theme.applyPadding(infraToolbar, Theme.Space.sm)
	local iLayout = Instance.new("UIListLayout")
	iLayout.FillDirection = Enum.FillDirection.Horizontal
	iLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	iLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	iLayout.Padding = UDim.new(0, 4)
	iLayout.Parent = infraToolbar
	addTool("RoadUpgrade", "Upgrade", "click", Theme.Colors.accent, infraToolbar)
	addTool(
		"TrafficLight",
		"Lights",
		FormatUtil.money(RoadCatalog.TRAFFIC_LIGHT_COST),
		Theme.Colors.toolTrafficLight,
		infraToolbar
	)
	addTool("StopSign", "Stop", FormatUtil.money(RoadCatalog.STOP_SIGN_COST), Theme.Colors.toolStopSign, infraToolbar)
	addTool("TerrainRaise", "Raise", "+/- brush", Theme.Colors.toolTerrainRaise, infraToolbar)
	addTool("TerrainLower", "Lower", "+/- brush", Theme.Colors.toolTerrainLower, infraToolbar)
	addTool("TerrainFlatten", "Flatten", "level", Theme.Colors.toolTerrainFlatten, infraToolbar)
	addTool("TerrainSmooth", "Smooth", "avg", Theme.Colors.toolTerrainSmooth, infraToolbar)
	local cycleType = button(infraToolbar, "CycleRoadType", "Type [ ]\nStandard", UDim2.fromOffset(88, 56))
	cycleType.TextSize = Theme.TextSize.xs
	cycleType.MouseButton1Click:Connect(function()
		local order = RoadCatalog.ORDER
		local cur = PlacementController.getRoadType()
		local idx = 1
		for i, id in order do
			if id == cur then
				idx = i
				break
			end
		end
		idx = idx % #order + 1
		local id = order[idx]
		PlacementController.setRoadType(id)
		PlacementController.setTool("Road")
		cycleType.Text = "Type [ ]\n" .. RoadCatalog.get(id).displayName:sub(1, 10)
	end)
	local elevBtn = button(infraToolbar, "ElevatedType", "Elevated\nbridge", UDim2.fromOffset(72, 56))
	elevBtn.TextSize = Theme.TextSize.xs
	elevBtn.TextColor3 = RoadCatalog.get("Elevated").color
	elevBtn.MouseButton1Click:Connect(function()
		PlacementController.setRoadType("Elevated")
		PlacementController.setTool("Road")
		Notify.push("Elevated road (bridge) selected", "info")
	end)

	tourismToolbar = panel(legacyTools, "TourismToolbar", UDim2.new(0, 720, 0, 72), UDim2.new())
	tourismToolbar.Visible = false
	Theme.applyPadding(tourismToolbar, Theme.Space.sm)
	local tourLayout = Instance.new("UIListLayout")
	tourLayout.FillDirection = Enum.FillDirection.Horizontal
	tourLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tourLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tourLayout.Padding = UDim.new(0, 4)
	tourLayout.Parent = tourismToolbar
	for _, kind in EconomyConfig.ATTRACTION_ORDER do
		local def = EconomyConfig.ATTRACTIONS[kind]
		if def then
			addTool(
				kind :: Types.ToolId,
				def.displayName:sub(1, 9),
				FormatUtil.money(def.cost),
				def.color,
				tourismToolbar
			)
		end
	end
	addTool(
		"RegionalGate",
		"Region\nGate",
		FormatUtil.money(EconomyConfig.CONNECTION_COST),
		Theme.Colors.toolRegionalGate,
		tourismToolbar
	)

	megaToolbar = panel(legacyTools, "MegaToolbar", UDim2.new(0, 720, 0, 72), UDim2.new())
	megaToolbar.Visible = false
	Theme.applyPadding(megaToolbar, Theme.Space.sm)
	local megaLayout = Instance.new("UIListLayout")
	megaLayout.FillDirection = Enum.FillDirection.Horizontal
	megaLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	megaLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	megaLayout.Padding = UDim.new(0, 4)
	megaLayout.Parent = megaToolbar
	local megaTools = {
		{ tool = "MegaCentralPark", kind = "CentralPark" },
		{ tool = "MegaLandmark", kind = "Landmark" },
		{ tool = "MegaConvention", kind = "ConventionCenter" },
		{ tool = "MegaStadium", kind = "Stadium" },
		{ tool = "MegaUniversity", kind = "UniversityCampus" },
	}
	for _, entry in megaTools do
		local def = MegaProjectConfig.PROJECTS[entry.kind]
		if def then
			addTool(
				entry.tool :: Types.ToolId,
				def.displayName:sub(1, 9),
				FormatUtil.money(def.cost),
				def.color,
				megaToolbar
			)
		end
	end
	addTool("PlantTree", "Tree", "$75", Theme.Colors.toolTree, megaToolbar)

	-- Construction history in the city menu
	constructionPanel = panel(
		gui,
		"ConstructionPanel",
		UDim2.new(0, 200, 0, 72),
		UDim2.new(0, 12, 1, -(Theme.Layout.toolbarHeight + 96))
	)
	Theme.applyPadding(constructionPanel, Theme.Space.sm)
	local cTitle = label(constructionPanel, "CTitle", "History", UDim2.new(1, -8, 0, 18), UDim2.new(0, 4, 0, 0))
	cTitle.Font = Theme.Font.bold
	cTitle.TextSize = Theme.TextSize.xs
	constructionBody =
		label(constructionPanel, "CBody", "Ctrl+Z / Ctrl+Y", UDim2.new(1, -8, 0, 16), UDim2.new(0, 4, 0, 18))
	constructionBody.TextXAlignment = Enum.TextXAlignment.Left
	constructionBody.TextSize = Theme.TextSize.xs
	constructionBody.TextColor3 = Theme.Colors.textDim
	local undoBtn = button(constructionPanel, "UndoBtn", "Undo", UDim2.new(0.48, -4, 0, 44))
	undoBtn.Position = UDim2.new(0, 4, 1, -44)
	undoBtn.Visible = false
	undoBtn.TextSize = Theme.TextSize.xs
	local redoBtn = button(constructionPanel, "RedoBtn", "Redo", UDim2.new(0.48, -4, 0, 44))
	redoBtn.Position = UDim2.new(0.52, 0, 1, -44)
	redoBtn.Visible = false
	constructionPanel.Parent = menuScroll
	constructionPanel.LayoutOrder = 21
	constructionPanel.Size = UDim2.new(1, -6, 0, 88)
	constructionPanel.Visible = false
	redoBtn.TextSize = Theme.TextSize.xs
	local function refreshConstructionHistory()
		task.spawn(function()
			local ok, response = pcall(function()
				return remotes.GetConstructionHistory:InvokeServer()
			end)
			if not ok or not response or typeof(response.status) ~= "table" then
				return
			end
			undoBtn.Visible = response.status.undo > 0
			redoBtn.Visible = response.status.redo > 0
			constructionPanel.Visible = GameplayModeController.isManager() and (undoBtn.Visible or redoBtn.Visible)
		end)
	end
	local function changeConstructionHistory(redo: boolean)
		task.spawn(function()
			local remote = if redo then remotes.RedoConstruction else remotes.UndoConstruction
			local ok, result = pcall(function()
				return remote:InvokeServer()
			end)
			if ok and result then
				refreshConstructionHistory()
				Notify.push(
					result.message or (if redo then "Redo" else "Undo"),
					if result.ok then "success" else "error"
				)
			end
		end)
	end
	undoBtn.Activated:Connect(function()
		changeConstructionHistory(false)
	end)
	redoBtn.Activated:Connect(function()
		changeConstructionHistory(true)
	end)

	cityViewLegend = label(
		gui,
		"ViewLegend",
		"",
		UDim2.new(0, 420, 0, 22),
		UDim2.new(0.5, -210, 1, -(Theme.Layout.toolbarHeight + Theme.Layout.contextPanelHeight + 36))
	)
	cityViewLegend.AnchorPoint = Vector2.new(0.5, 1)
	cityViewLegend.Size = UDim2.new(1, -Theme.Space.xl, 0, 22)
	local legendBounds = Instance.new("UISizeConstraint")
	legendBounds.MaxSize = Vector2.new(420, 22)
	legendBounds.Parent = cityViewLegend
	cityViewLegend.TextTruncate = Enum.TextTruncate.AtEnd
	cityViewLegend.BackgroundColor3 = Theme.Colors.bgElevated
	cityViewLegend.BackgroundTransparency = 0.15
	cityViewLegend.TextXAlignment = Enum.TextXAlignment.Center
	cityViewLegend.TextSize = Theme.TextSize.xs
	cityViewLegend.TextColor3 = Theme.Colors.textDim
	cityViewLegend.Visible = false
	Theme.applyCorner(cityViewLegend, Theme.Radius.sm)
	local function positionMapViews()
		local trayVisible = constructionDock and constructionDock.context.Visible
		local offset = Theme.Layout.toolbarHeight + Theme.Space.xl
		if trayVisible then
			offset += Theme.Layout.contextPanelHeight + Theme.Space.sm
		end
		if
			viewsToolbar
			and ReleaseConfig.ENABLE_HUD_LAYOUT
			and gui.AbsoluteSize.X >= 800
			and gui.AbsoluteSize.Y >= 440
		then
			viewsToolbar.AnchorPoint = Vector2.zero
			viewsToolbar.Position = UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + 64)
			viewsToolbar.Size =
				UDim2.fromOffset(128, math.min(420, gui.AbsoluteSize.Y - Theme.Layout.topBarHeight - offset - 76))
			viewScroll.ScrollingDirection = Enum.ScrollingDirection.Y
			viewScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
			vLayout.FillDirection = Enum.FillDirection.Vertical
			vLayout.VerticalAlignment = Enum.VerticalAlignment.Top
		elseif viewsToolbar then
			viewsToolbar.AnchorPoint = Vector2.new(0.5, 1)
			viewsToolbar.Size = UDim2.fromOffset(math.min(920, math.max(120, gui.AbsoluteSize.X - 24)), 60)
			viewScroll.ScrollingDirection = Enum.ScrollingDirection.X
			viewScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
			vLayout.FillDirection = Enum.FillDirection.Horizontal
			vLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			viewsToolbar.Position = UDim2.new(0.5, 0, 1, -offset)
			if viewsToolbar.Visible then
				offset += viewsToolbar.Size.Y.Offset + Theme.Space.xs
			end
		end
		if cityViewLegend then
			cityViewLegend.Position = UDim2.new(0.5, 0, 1, -offset)
		end
	end
	if viewsToolbar then
		viewsToolbar:GetPropertyChangedSignal("Visible"):Connect(function()
			if viewsToolbar and viewsToolbar.Visible and constructionDock then
				constructionDock.closeContext()
			end
			positionMapViews()
		end)
	end
	if constructionDock then
		constructionDock.context:GetPropertyChangedSignal("Visible"):Connect(function()
			if constructionDock and constructionDock.context.Visible and viewsToolbar then
				viewsToolbar.Visible = false
			end
			positionMapViews()
		end)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(positionMapViews)
	positionMapViews()

	servicesToolbar = panel(legacyTools, "ServicesToolbar", UDim2.new(0, 900, 0, 72), UDim2.new())
	servicesToolbar.Visible = false
	Theme.applyPadding(servicesToolbar, Theme.Space.sm)
	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Horizontal
	sLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	sLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	sLayout.Padding = UDim.new(0, 4)
	sLayout.Parent = servicesToolbar
	for _, kind in ServiceConfig.PLACEABLE_ORDER do
		local def = ServiceConfig.CIVIC[kind]
		if def then
			addTool(
				kind :: Types.ToolId,
				def.displayName:sub(1, 10),
				FormatUtil.money(def.cost),
				def.color,
				servicesToolbar
			)
		end
	end

	districtsToolbar = panel(legacyTools, "DistrictsToolbar", UDim2.new(0, 720, 0, 72), UDim2.new())
	districtsToolbar.Visible = false
	Theme.applyPadding(districtsToolbar, Theme.Space.sm)
	local dLayout = Instance.new("UIListLayout")
	dLayout.FillDirection = Enum.FillDirection.Horizontal
	dLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dLayout.Padding = UDim.new(0, 6)
	dLayout.Parent = districtsToolbar
	local newDist = button(districtsToolbar, "NewDist", "New\nDistrict", UDim2.fromOffset(72, 56))
	newDist.TextSize = Theme.TextSize.xs
	newDist.MouseButton1Click:Connect(function()
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.CreateDistrict:InvokeServer(nil)
			end)
			if ok and result and result.ok then
				Notify.push(result.message or "District created", "success")
				PlacementController.setTool("DistrictPaint")
			else
				Notify.push((result and result.message) or "Failed", "error")
			end
		end)
	end)
	addTool("DistrictPaint", "Paint", "drag", Theme.Colors.accent, districtsToolbar)
	addTool("DistrictErase", "Erase", "drag", Theme.Colors.danger, districtsToolbar)
	local themeOrder = { "Suburban", "Traditional", "Modern", "Downtown", "Industrial", "HighStreet", "Historic" }
	local themeIdx = 2
	local themeBtn = button(districtsToolbar, "ArchTheme", "Theme\nTraditional", UDim2.fromOffset(88, 56))
	themeBtn.TextSize = Theme.TextSize.xs
	local function activeDistrictId(): string?
		local distId = if lastSelection then lastSelection.districtId else nil
		if not distId and lastState and lastState.districts and #lastState.districts > 0 then
			distId = lastState.districts[1].id
		end
		return distId
	end
	themeBtn.MouseButton1Click:Connect(function()
		themeIdx = (themeIdx % #themeOrder) + 1
		local themeId = themeOrder[themeIdx]
		local def = VisualConfig.ARCH_THEMES[themeId]
		themeBtn.Text = "Theme\n" .. (if def then def.displayName else themeId)
		task.spawn(function()
			local distId = activeDistrictId()
			if not distId then
				Notify.push("Create/paint a district first, then set theme", "warning")
				return
			end
			local ok, result = pcall(function()
				return remotes.SetDistrictPolicies:InvokeServer(distId, { ArchTheme = themeId })
			end)
			if ok and result and result.ok then
				Notify.push("Architecture theme → " .. themeId .. " (new buildings)", "success")
			else
				Notify.push((result and result.message) or "Theme failed", "error")
			end
		end)
	end)
	local function policyToggle(labelText: string, key: string)
		local b = button(districtsToolbar, key, labelText, UDim2.fromOffset(72, 56))
		b.TextSize = Theme.TextSize.xs
		b.MouseButton1Click:Connect(function()
			task.spawn(function()
				local distId = activeDistrictId()
				if not distId then
					Notify.push("Select/paint a district first", "warning")
					return
				end
				local dist: Types.DistrictData? = nil
				if lastState and lastState.districts then
					for _, d in lastState.districts do
						if d.id == distId then
							dist = d
							break
						end
					end
				end
				local cur = if dist and dist.policies then (dist.policies :: any)[key] == true else false
				local payload = { [key] = not cur }
				local ok, result = pcall(function()
					return remotes.SetDistrictPolicies:InvokeServer(distId, payload)
				end)
				if ok and result and result.ok then
					Notify.push(labelText .. ": " .. (if not cur then "ON" else "OFF"), "success")
				else
					Notify.push((result and result.message) or "Policy failed", "error")
				end
			end)
		end)
	end
	policyToggle("Energy\nSave", "EnergyConservation")
	policyToggle("Recycle", "RecyclingPriority")
	policyToggle("Transit\nBoost", "TransitPriority")
	local taxBtn = button(districtsToolbar, "TaxAdj", "Tax\n±0", UDim2.fromOffset(64, 56))
	taxBtn.TextSize = Theme.TextSize.xs
	local taxStep = 0
	taxBtn.MouseButton1Click:Connect(function()
		taxStep = (taxStep + 1) % 5
		local adj = ({ -2, -1, 0, 1, 2 })[taxStep + 1]
		taxBtn.Text = string.format("Tax\n%+d", adj)
		task.spawn(function()
			local distId = activeDistrictId()
			if not distId then
				Notify.push("Select/paint a district first", "warning")
				return
			end
			local ok, result = pcall(function()
				return remotes.SetDistrictPolicies:InvokeServer(distId, {
					ResTaxAdj = adj,
					ComTaxAdj = adj,
					IndTaxAdj = adj,
				})
			end)
			if ok and result and result.ok then
				Notify.push(string.format("District tax adj %+d%%", adj), "success")
			else
				Notify.push((result and result.message) or "Tax policy failed", "error")
			end
		end)
	end)

	utilityToolbar = panel(legacyTools, "UtilityToolbar", UDim2.new(0, 760, 0, 72), UDim2.new())
	utilityToolbar.Visible = false
	Theme.applyPadding(utilityToolbar, Theme.Space.sm)
	local uLayout = Instance.new("UIListLayout")
	uLayout.FillDirection = Enum.FillDirection.Horizontal
	uLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	uLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	uLayout.Padding = UDim.new(0, 4)
	uLayout.Parent = utilityToolbar

	addTool("PowerLine", "Pwr Line", "$80", UtilityConfig.POWER_LINE_COLOR, utilityToolbar)
	addTool("SmallPowerPlant", "Sm Plant", "$8k", UtilityConfig.POWER_LINE_COLOR, utilityToolbar)
	addTool("LargePowerPlant", "Lg Plant", "$22k", UtilityConfig.POWER_LINE_COLOR, utilityToolbar)
	addTool("Substation", "Substa.", "$2.5k", UtilityConfig.POWER_LINE_COLOR, utilityToolbar)
	addTool("WaterPipe", "Wtr Pipe", "$70", UtilityConfig.WATER_PIPE_COLOR, utilityToolbar)
	addTool("WaterTower", "Tower", "$5k", UtilityConfig.WATER_PIPE_COLOR, utilityToolbar)
	addTool("WaterPump", "Pump", "$7.5k", UtilityConfig.WATER_PIPE_COLOR, utilityToolbar)
	addTool("SewagePipe", "Sew Pipe", "$70", UtilityConfig.SEWAGE_PIPE_COLOR, utilityToolbar)
	addTool("SewageOutlet", "Outlet", "$4k", UtilityConfig.SEWAGE_PIPE_COLOR, utilityToolbar)
	addTool("SewagePlant", "Treat", "$18k", UtilityConfig.SEWAGE_PIPE_COLOR, utilityToolbar)

	transitToolbar = panel(legacyTools, "TransitToolbar", UDim2.new(0, 320, 0, 72), UDim2.new())
	transitToolbar.Visible = false
	Theme.applyPadding(transitToolbar, Theme.Space.sm)
	local tLayout = Instance.new("UIListLayout")
	tLayout.FillDirection = Enum.FillDirection.Horizontal
	tLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tLayout.Padding = UDim.new(0, 6)
	tLayout.Parent = transitToolbar
	addTool("BusStop", "Bus Stop", "$2.5k", TrafficConfig.BUS_STOP_COLOR, transitToolbar)
	addTool("BusRoute", "Bus Route", "click stops", TrafficConfig.BUS_STOP_COLOR, transitToolbar)
	local createRouteBtn = button(transitToolbar, "CreateRoute", "Create\nRoute", UDim2.fromOffset(72, 64))
	createRouteBtn.TextSize = Theme.TextSize.xs
	createRouteBtn.TextColor3 = Theme.Colors.success
	createRouteBtn.MouseButton1Click:Connect(function()
		task.spawn(function()
			local result = PlacementController.commitBusRoute(nil, TrafficConfig.DEFAULT_BUSES_PER_ROUTE)
			if result then
				if result.ok then
					Notify.push(result.message or "Route created", "success")
					Feedback.success()
				else
					Notify.push(result.message or "Route failed", "error")
					Feedback.fail()
				end
			end
		end)
	end)

	------------------------------------------------------------------
	-- Inspection panel (left — Phase 15)
	------------------------------------------------------------------
	local inspectW = Theme.Layout.inspectWidth or Theme.Layout.panelWidth
	inspectPanel = panel(
		gui,
		"Inspect",
		UDim2.new(0, inspectW, 0, 280),
		UDim2.new(0, Theme.Layout.sidePad, 0, Theme.Layout.topBarHeight + Theme.Target.minTouch + Theme.Space.xs)
	)
	inspectPanel.Visible = false
	Theme.applyPanelStyle(inspectPanel, true)
	Theme.applyPadding(inspectPanel, Theme.Space.md)
	inspectTitle = label(inspectPanel, "Title", "Selection", UDim2.new(1, 0, 0, 22))
	inspectTitle.Font = Theme.Font.bold
	inspectTitle.TextSize = Theme.TextSize.md
	local inspectScroll = Components.scrollArea(inspectPanel, "Details", UDim2.new(1, 0, 1, -80))
	inspectScroll.Position = UDim2.fromOffset(0, 28)
	if ReleaseConfig.ENABLE_HUD_LAYOUT then
		local tabs = Components.tabs(
			inspectPanel,
			"InspectTabs",
			{ "Overview", "Details" },
			inspectTab,
			function(selected)
				inspectTab = selected
				inspectScroll.CanvasPosition = Vector2.zero
				if lastSelection then
					showInspect(lastSelection)
				end
			end
		)
		tabs.Position = UDim2.fromOffset(0, 26)
		inspectScroll.Position = UDim2.fromOffset(0, 76)
		inspectScroll.Size = UDim2.new(1, 0, 1, -126)
	end
	inspectBody = label(inspectScroll, "Body", "", UDim2.new(1, -8, 0, 0))
	inspectBody.AutomaticSize = Enum.AutomaticSize.Y
	inspectBody.TextColor3 = Theme.Colors.textDim
	inspectBody.TextWrapped = true
	inspectBody.TextYAlignment = Enum.TextYAlignment.Top
	inspectBody.TextSize = Theme.TextSize.sm
	inspectBody.Font = Theme.Font.regular

	inspectBulldozeBtn = button(inspectPanel, "Bulldoze", "Demolish", UDim2.new(0.48, 0, 0, 44))
	inspectBulldozeBtn.Position = UDim2.new(0, 0, 1, -44)
	inspectBulldozeBtn.TextColor3 = Theme.Colors.danger
	inspectBulldozeBtn.MouseButton1Click:Connect(function()
		if not lastSelection then
			return
		end
		local x, z = lastSelection.x, lastSelection.z
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.Bulldoze:InvokeServer(x, z)
			end)
			if ok and result and result.ok then
				Feedback.demolish()
				Notify.push(result.message or "Demolished", "success")
				hideInspect()
			else
				Feedback.fail()
				Notify.push((result and result.message) or "Cannot demolish", "error")
			end
		end)
	end)

	local closeInspect = button(inspectPanel, "Close", "Close", UDim2.new(0.48, 0, 0, 44))
	closeInspect.Position = UDim2.new(0.52, 0, 1, -44)
	closeInspect.Activated:Connect(hideInspect)

	------------------------------------------------------------------
	-- Economy dashboard (Phase 9)
	------------------------------------------------------------------
	economyPanel =
		panel(gui, "EconomyDash", UDim2.new(0, 380, 0, 560), UDim2.new(1, -392, 0, Theme.Layout.topBarHeight + 12))
	economyPanel.Visible = false
	Theme.applyPadding(economyPanel, Theme.Space.md)
	label(economyPanel, "ET", "Economy Dashboard", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	economyBody =
		label(economyPanel, "EBody", "Waiting for simulation…", UDim2.new(1, 0, 1, -196), UDim2.new(0, 0, 0, 28))
	economyBody.TextXAlignment = Enum.TextXAlignment.Left
	economyBody.TextYAlignment = Enum.TextYAlignment.Top
	economyBody.TextWrapped = true
	economyBody.TextSize = Theme.TextSize.xs

	local specRow = 0
	for id, def in EconomyConfig.SPECIALIZATIONS do
		local btn =
			button(economyPanel, "Spec" .. id, def.displayName:sub(1, 10), UDim2.fromOffset(110, Theme.Target.minTouch))
		btn.Position = UDim2.new(0, (specRow % 3) * 116, 1, -156 + math.floor(specRow / 3) * 48)
		btn.TextSize = Theme.TextSize.xs
		local specId = id
		btn.MouseButton1Click:Connect(function()
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.SetSpecialization:InvokeServer(specId)
				end)
				if ok and result and result.ok then
					Notify.push(result.message or def.displayName, "success")
				else
					Notify.push((result and result.message) or "Could not update city specialization.", "error")
				end
			end)
		end)
		specRow += 1
	end
	local autoTradeBtn =
		button(economyPanel, "AutoTrade", "Toggle Auto-Trade", UDim2.fromOffset(160, Theme.Target.minTouch))
	autoTradeBtn.Position = UDim2.new(0, 0, 1, -48)
	autoTradeBtn.TextSize = Theme.TextSize.xs
	autoTradeBtn.MouseButton1Click:Connect(function()
		task.spawn(function()
			local cur = if lastState and lastState.trade then lastState.trade.autoTrade else true
			local ok, result = pcall(function()
				return remotes.SetAutoTrade:InvokeServer(not cur)
			end)
			if ok and result and result.ok then
				Notify.push(result.message or "Trade updated", "info")
			else
				Notify.push((result and result.message) or "Could not update trade setting.", "error")
			end
		end)
	end)

	-- Budget panel
	------------------------------------------------------------------
	budgetPanel = panel(gui, "Budget", UDim2.new(0, 340, 0, 560), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	budgetPanel.Visible = false
	Theme.applyPadding(budgetPanel, Theme.Space.md)
	label(budgetPanel, "T", "City Budget", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	label(
		budgetPanel,
		"TaxL",
		"Tax rates %  (R / C / I)  clamped 0–20",
		UDim2.new(1, 0, 0, 18),
		UDim2.new(0, 0, 0, 28)
	).TextColor3 =
		Theme.Colors.textMuted
	taxResBox = textBox(
		budgetPanel,
		"TR",
		tostring(Config.DEFAULT_TAX_RESIDENTIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.new(0, 0, 0, 50)
	)
	taxComBox = textBox(
		budgetPanel,
		"TC",
		tostring(Config.DEFAULT_TAX_COMMERCIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.new(0, 64, 0, 50)
	)
	taxIndBox = textBox(
		budgetPanel,
		"TI",
		tostring(Config.DEFAULT_TAX_INDUSTRIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.new(0, 128, 0, 50)
	)
	local applyBtn = button(budgetPanel, "Apply", "Apply", UDim2.fromOffset(72, Theme.Target.minTouch))
	applyBtn.Position = UDim2.new(0, 196, 0, 50)
	applyBtn.MouseButton1Click:Connect(applyTaxRates)

	label(
		budgetPanel,
		"SvcL",
		"Service funding (affects coverage & costs)",
		UDim2.new(1, 0, 0, 16),
		UDim2.new(0, 0, 0, 100)
	).TextColor3 =
		Theme.Colors.textMuted
	local fundY = 120
	for i, key in ServiceConfig.BUDGET_KEYS do
		local bx = ((i - 1) % 5) * 62
		local btn = button(budgetPanel, "Fund" .. key, key:sub(1, 4), UDim2.fromOffset(58, Theme.Target.minTouch))
		btn.Position = UDim2.new(0, bx, 0, fundY)
		btn.TextSize = Theme.TextSize.xs
		btn.MouseButton1Click:Connect(function()
			task.spawn(function()
				local cur = if lastState and lastState.services then lastState.services.budgets[key] else 1
				local nextV = if cur < 0.85 then 1.0 elseif cur < 1.15 then 1.3 else 0.7
				local payload = {}
				payload[key] = nextV
				local ok, result = pcall(function()
					return remotes.SetServiceBudgets:InvokeServer(payload)
				end)
				if ok and result and result.ok then
					Notify.push(string.format("%s funding → %.0f%%", key, nextV * 100), "info")
				else
					Notify.push("Could not update service funding.", "error")
				end
			end)
		end)
	end

	budgetBody =
		label(budgetPanel, "Body", "Waiting for simulation tick…", UDim2.new(1, 0, 1, -220), UDim2.new(0, 0, 0, 170))
	budgetBody.TextColor3 = Theme.Colors.textDim
	budgetBody.TextWrapped = true
	budgetBody.TextYAlignment = Enum.TextYAlignment.Top
	budgetBody.Font = Theme.Font.mono
	budgetBody.TextSize = Theme.TextSize.sm
	local closeB = button(budgetPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeB.Position = UDim2.new(1, -72, 1, -46)
	closeB.MouseButton1Click:Connect(function()
		budgetOpen = false
		budgetPanel.Visible = false
	end)

	------------------------------------------------------------------
	-- City overview
	------------------------------------------------------------------
	------------------------------------------------------------------
	-- Analytics charts (Phase 12)
	------------------------------------------------------------------
	analyticsPanel =
		panel(gui, "Analytics", UDim2.new(0, 360, 0, 280), UDim2.new(1, -372, 0, Theme.Layout.topBarHeight + 20))
	analyticsPanel.Visible = false
	Theme.applyPadding(analyticsPanel, Theme.Space.md)
	analyticsTitle = label(analyticsPanel, "T", "Analytics", UDim2.new(1, 0, 0, 22))
	analyticsTitle.Font = Theme.Font.bold
	local metricRow = Instance.new("Frame")
	metricRow.BackgroundTransparency = 1
	metricRow.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	metricRow.Position = UDim2.new(0, 0, 0, 28)
	metricRow.Parent = analyticsPanel
	local mLayout = Instance.new("UIListLayout")
	mLayout.FillDirection = Enum.FillDirection.Horizontal
	mLayout.Padding = UDim.new(0, 6)
	mLayout.Parent = metricRow
	for _, m in { { "Pop", "population" }, { "Happy", "happiness" }, { "Cong", "congestion" }, { "$", "money" } } do
		local mb = button(metricRow, m[2], m[1], UDim2.fromOffset(70, Theme.Target.minTouch))
		mb.MouseButton1Click:Connect(function()
			analyticsMetric = m[2]
			if lastState then
				refreshAnalyticsChart(lastState)
			end
		end)
	end
	analyticsChart = Instance.new("Frame")
	analyticsChart.Name = "Chart"
	analyticsChart.BackgroundColor3 = Theme.Colors.bgAlt
	analyticsChart.BorderSizePixel = 0
	analyticsChart.Size = UDim2.new(1, 0, 0, 136)
	analyticsChart.Position = UDim2.new(0, 0, 0, 78)
	analyticsChart.Parent = analyticsPanel
	local ac = Instance.new("UICorner")
	ac.CornerRadius = UDim.new(0, Theme.Radius.sm)
	ac.Parent = analyticsChart
	local closeA = button(analyticsPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeA.Position = UDim2.new(1, -72, 1, -46)
	closeA.MouseButton1Click:Connect(function()
		analyticsOpen = false
		if analyticsPanel then
			analyticsPanel.Visible = false
		end
	end)

	statsPanel = panel(gui, "Stats", UDim2.new(0, 380, 0, 520), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	statsPanel.Visible = false
	Theme.applyPadding(statsPanel, Theme.Space.md)
	label(statsPanel, "T", "City Overview", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	statsBody =
		label(statsPanel, "Body", "Waiting for simulation tick…", UDim2.new(1, 0, 1, -80), UDim2.new(0, 0, 0, 30))
	statsBody.TextColor3 = Theme.Colors.textDim
	statsBody.TextWrapped = true
	statsBody.TextYAlignment = Enum.TextYAlignment.Top
	statsBody.Font = Theme.Font.mono
	statsBody.TextSize = Theme.TextSize.sm
	local closeS = button(statsPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeS.Position = UDim2.new(1, -72, 1, -46)
	closeS.MouseButton1Click:Connect(function()
		statsOpen = false
		statsPanel.Visible = false
	end)

	------------------------------------------------------------------
	-- Infrastructure panel
	------------------------------------------------------------------
	infraPanel = panel(gui, "Infra", UDim2.new(0, 360, 0, 460), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	infraPanel.Visible = false
	Theme.applyPadding(infraPanel, Theme.Space.md)
	label(infraPanel, "T", "Infrastructure", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	infraBody = label(infraPanel, "Body", "Waiting for simulation…", UDim2.new(1, 0, 1, -84), UDim2.new(0, 0, 0, 28))
	infraBody.TextColor3 = Theme.Colors.textDim
	infraBody.TextWrapped = true
	infraBody.TextYAlignment = Enum.TextYAlignment.Top
	infraBody.Font = Theme.Font.mono
	infraBody.TextSize = Theme.TextSize.sm

	local ovP = button(infraPanel, "OvP", "Overlay P", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovP.Position = UDim2.new(0, 0, 1, -46)
	ovP.MouseButton1Click:Connect(function()
		if overlayKind == "Power" then
			setOverlay(nil)
		else
			setOverlay("Power")
		end
	end)
	local ovW = button(infraPanel, "OvW", "Overlay W", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovW.Position = UDim2.new(0, 88, 1, -46)
	ovW.MouseButton1Click:Connect(function()
		if overlayKind == "Water" then
			setOverlay(nil)
		else
			setOverlay("Water")
		end
	end)
	local ovS = button(infraPanel, "OvS", "Overlay S", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovS.Position = UDim2.new(0, 176, 1, -46)
	ovS.MouseButton1Click:Connect(function()
		if overlayKind == "Sewage" then
			setOverlay(nil)
		else
			setOverlay("Sewage")
		end
	end)
	local closeI = button(infraPanel, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeI.Position = UDim2.new(1, -Theme.Target.minTouch, 1, -46)
	closeI.MouseButton1Click:Connect(function()
		infraOpen = false
		infraPanel.Visible = false
		clearOverlay()
	end)

	------------------------------------------------------------------
	-- Traffic / transit panel
	------------------------------------------------------------------
	trafficPanel =
		panel(gui, "Traffic", UDim2.new(0, 380, 0, 480), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	trafficPanel.Visible = false
	Theme.applyPadding(trafficPanel, Theme.Space.md)
	label(trafficPanel, "T", "Traffic & Transit", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	trafficBody =
		label(trafficPanel, "Body", "Waiting for simulation…", UDim2.new(1, 0, 1, -84), UDim2.new(0, 0, 0, 28))
	trafficBody.TextColor3 = Theme.Colors.textDim
	trafficBody.TextWrapped = true
	trafficBody.TextYAlignment = Enum.TextYAlignment.Top
	trafficBody.Font = Theme.Font.mono
	trafficBody.TextSize = Theme.TextSize.sm

	local ovT = button(trafficPanel, "OvT", "Traffic Overlay", UDim2.fromOffset(130, Theme.Target.minTouch))
	ovT.Position = UDim2.new(0, 0, 1, -46)
	ovT.MouseButton1Click:Connect(function()
		if trafficOverlayOn then
			clearTrafficOverlay()
		else
			clearOverlay()
			setTrafficOverlay(true)
		end
	end)
	local clearDraft = button(trafficPanel, "ClearDraft", "Clear draft", UDim2.fromOffset(110, Theme.Target.minTouch))
	clearDraft.Position = UDim2.new(0, 138, 1, -46)
	clearDraft.MouseButton1Click:Connect(function()
		PlacementController.clearRouteDraft()
		Notify.push("Route draft cleared", "info")
	end)
	local closeT = button(trafficPanel, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeT.Position = UDim2.new(1, -Theme.Target.minTouch, 1, -46)
	closeT.MouseButton1Click:Connect(function()
		trafficOpen = false
		trafficPanel.Visible = false
		clearTrafficOverlay()
	end)

	------------------------------------------------------------------
	-- Help
	------------------------------------------------------------------
	helpPanel = panel(gui, "Help", UDim2.new(0, 400, 0, 440), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	helpPanel.Visible = false
	Theme.applyPadding(helpPanel, Theme.Space.md)
	label(helpPanel, "T", "Controls & Help", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	local helpBody = label(
		helpPanel,
		"Body",
		table.concat({
			"View or change keys in Settings → Keyboard shortcuts.",
			"",
			"Hold right mouse to rotate. Scroll or pinch to zoom.",
			"Open a category in the bottom dock to choose a tool.",
			"Top bar shows real treasury, income, expenses, population, and day.",
		}, "\n"),
		UDim2.new(1, 0, 1, -84),
		UDim2.new(0, 0, 0, 28)
	)
	helpBody.TextColor3 = Theme.Colors.textDim
	helpBody.TextYAlignment = Enum.TextYAlignment.Top
	helpBody.TextWrapped = true
	helpBody.TextSize = Theme.TextSize.sm
	helpBody.Font = Theme.Font.mono

	local muteBtn = button(
		helpPanel,
		"Mute",
		if Feedback.isEnabled() then "Mute UI sounds" else "Enable UI sounds",
		UDim2.new(1, -84, 0, Theme.Target.minTouch)
	)
	muteBtn.Position = UDim2.new(0, 0, 1, -46)
	muteBtn.MouseButton1Click:Connect(function()
		Feedback.setEnabled(not Feedback.isEnabled())
		muteBtn.Text = if Feedback.isEnabled() then "Mute UI sounds" else "Enable UI sounds"
		Notify.push(if Feedback.isEnabled() then "UI sounds on" else "UI sounds muted", "info")
	end)
	local closeH = button(helpPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeH.Position = UDim2.new(1, -72, 1, -46)
	closeH.MouseButton1Click:Connect(function()
		helpOpen = false
		helpPanel.Visible = false
	end)

	------------------------------------------------------------------
	-- Loading overlay
	------------------------------------------------------------------
	loadingOverlay = Instance.new("Frame")
	loadingOverlay.Name = "LoadingOverlay"
	loadingOverlay.Size = UDim2.fromScale(1, 1)
	loadingOverlay.BackgroundColor3 = Theme.Colors.scrim
	loadingOverlay.BackgroundTransparency = 0.25
	loadingOverlay.BorderSizePixel = 0
	loadingOverlay.ZIndex = 50
	loadingOverlay.Visible = true
	loadingOverlay.Active = true -- blocks clicks until city ready
	loadingOverlay.Parent = gui
	loadingLabel = Instance.new("TextLabel")
	loadingLabel.Size = UDim2.new(0.6, 0, 0, 40)
	loadingLabel.Position = UDim2.new(0.2, 0, 0.45, 0)
	loadingLabel.BackgroundTransparency = 1
	loadingLabel.Font = Theme.Font.bold
	loadingLabel.TextSize = Theme.TextSize.xl or 22
	loadingLabel.TextColor3 = Theme.Colors.text
	loadingLabel.Text = "Loading city…"
	loadingLabel.ZIndex = 51
	loadingLabel.Parent = loadingOverlay
	-- Safety: never leave the screen permanently blocked if save status never arrives
	task.delay(12, function()
		if loadingOverlay and loadingOverlay.Visible then
			loadingOverlay.Visible = false
			loadingOverlay.Active = false
			Notify.push(
				"The city is taking longer than expected. If it stays unavailable, rejoin and try again.",
				"warning"
			)
		end
	end)

	------------------------------------------------------------------
	-- Tutorial banner
	------------------------------------------------------------------
	local tutorialBanner = panel(gui, "Tutorial", UDim2.fromOffset(476, 128), UDim2.new(), true)
	local draftPanel = panel(gui, "PlacementDraft", UDim2.fromOffset(288, 60), UDim2.new(0.5, 0, 1, -92), true)
	draftPanel.AnchorPoint = Vector2.new(0.5, 1)
	draftPanel.Visible = false
	draftPanel.ZIndex = 12
	Theme.applyPadding(draftPanel, Theme.Space.sm)
	local cancelDraft = button(draftPanel, "Cancel", "Cancel", UDim2.new(0.4, -4, 0, 44))
	local confirmDraft = Components.button(draftPanel, "Confirm", "Confirm build", UDim2.new(0.6, -4, 0, 44), "primary")
	confirmDraft.Position = UDim2.new(0.4, 4, 0, 0)
	cancelDraft.Activated:Connect(PlacementController.cancelTouchDraft)
	confirmDraft.Activated:Connect(PlacementController.confirmTouchDraft)
	tutorialBanner.AnchorPoint = Vector2.new(0.5, 1)
	tutorialBanner.Visible = false
	Theme.applyPadding(tutorialBanner, Theme.Space.md)
	local tutorialTitle = label(tutorialBanner, "Title", "", UDim2.new(1, 0, 0, 22))
	tutorialTitle.Font = Theme.Font.bold
	local tutorialLabel = label(tutorialBanner, "Instructions", "", UDim2.new(1, 0, 0, 36), UDim2.fromOffset(0, 22))
	tutorialLabel.TextWrapped = true
	tutorialLabel.TextYAlignment = Enum.TextYAlignment.Top
	tutorialLabel.TextSize = Theme.TextSize.sm
	tutorialLabel.TextColor3 = Theme.Colors.textSecondary
	local skipTut = button(tutorialBanner, "Skip", "Skip guide", UDim2.fromOffset(96, 44))
	skipTut.Position = UDim2.new(0, 0, 1, -44)
	local nextTut = Components.button(tutorialBanner, "Action", "Continue", UDim2.fromOffset(152, 44), "primary")
	nextTut.Position = UDim2.new(1, -152, 1, -44)
	local actionTooltip = nextTut:FindFirstChild("Tooltip")
	if actionTooltip then
		actionTooltip:Destroy()
	end

	local tutorialVisible = false
	local tutorialPending = false
	local tutorialTool: Types.ToolId? = nil
	local tutorialCanAdvance = false
	local essentialSteps = FirstCityRules.COMPLETE_STEP

	local function refreshTutorial()
		local dock = constructionDock
		local contextOpen = dock ~= nil and dock.context.Visible
		local contextHeight = if contextOpen then Theme.Layout.contextPanelHeight + Theme.Space.sm else 0
		local offset = Theme.Layout.toolbarHeight
			+ math.max(Theme.Layout.dockBottomPad, Theme.Space.lg)
			+ Theme.Space.md
			+ contextHeight
		tutorialBanner.Position = UDim2.new(0.5, 0, 1, -offset)
		local fitsAboveContext = not contextOpen
			or gui.AbsoluteSize.Y
				>= offset + tutorialBanner.Size.Y.Offset + Theme.Layout.topBarHeight + Theme.Space.md
		tutorialBanner.Visible = tutorialVisible
			and GameplayModeController.isManager()
			and fitsAboveContext
			and not draftPanel.Visible
			and not menu.Visible
			and not (viewsToolbar and viewsToolbar.Visible)
		if not tutorialBanner.Visible then
			return
		end

		local state = lastState
		local utilities = state and state.utilities
		local step = if state
			then FirstCityRules.step(
				state.roadCount or 0,
				state.residentialZoneCount or 0,
				state.aggregates.residentialBuildings,
				if utilities then utilities.power.supplied else 0,
				if utilities then utilities.water.supplied else 0
			)
			else 0
		tutorialCanAdvance = state ~= nil and step == essentialSteps
		tutorialTool = nil
		local title = "Your city is ready"
		local instructions = "Add shops, expand your roads, or open Goals for your next project."
		local action = "Finish guide"
		if not state then
			title = "Loading your city"
			instructions = "Waiting for the first city update."
			action = "Waiting"
		elseif step == 0 then
			title = "Build a road"
			instructions = "Drag a short road across open ground."
			tutorialTool = "Road"
			action = "Select road"
		elseif step == 1 then
			title = "Zone for homes"
			instructions = "Paint residential lots directly alongside your road."
			tutorialTool = "ZoneResidential"
			action = "Select homes"
		elseif step == 2 then
			title = "Watch your first home"
			instructions = "Homes grow on lots beside a road. Check that the simulation is running."
			action = "Waiting for growth"
		elseif step == 3 then
			title = "Connect electricity"
			local hasPower = utilities ~= nil and utilities.power.generation > 0
			tutorialTool = if hasPower then "PowerLine" else "SmallPowerPlant"
			instructions = if hasPower
				then "Draw a power line from the plant to your homes."
				else "Place a small power plant near your neighborhood."
			action = if hasPower then "Select power line" else "Select power plant"
		elseif step == 4 then
			title = "Connect water"
			local hasWater = utilities ~= nil and utilities.water.generation > 0
			tutorialTool = if hasWater then "WaterPipe" else "WaterTower"
			instructions = if hasWater
				then "Draw a water pipe from the tower to your homes."
				else "Place a water tower near your neighborhood."
			action = if hasWater then "Select water pipe" else "Select water tower"
		end

		local tool = tutorialTool
		if tool then
			tutorialCanAdvance = false
			if PlacementController.getTool() == tool then
				tutorialTool = nil
				action = "Tool selected"
			end
		end
		tutorialTitle.Text = string.format("%d/%d · %s", math.min(step + 1, essentialSteps), essentialSteps, title)
		tutorialLabel.Text = instructions
		nextTut.Text = if tutorialPending then "Updating…" else action
		Components.setEnabled(nextTut, not tutorialPending and (tutorialCanAdvance or tutorialTool ~= nil))
		Components.setEnabled(skipTut, not tutorialPending)
	end

	local function updateTutorialStatus(status: Types.SaveStatusSnapshot)
		tutorialVisible = status.ready
			and not status.loading
			and status.isOwner == true
			and status.tutorialComplete ~= true
		refreshTutorial()
	end

	local function submitTutorial(step: number, complete: boolean, skipped: boolean)
		if tutorialPending then
			return
		end
		tutorialPending = true
		refreshTutorial()
		local ok, result = pcall(function()
			return remotes.SetTutorialProgress:InvokeServer(step, complete, skipped)
		end)
		tutorialPending = false
		if ok and result and result.ok and result.status then
			updateTutorialStatus(result.status)
			if complete and not skipped then
				Notify.push("City guide complete", "success")
			elseif step == 0 and not complete then
				closePanels()
			end
		else
			refreshTutorial()
			Notify.push((ok and result and result.message) or "Could not update the city guide. Try again.", "warning")
		end
	end

	skipTut.Activated:Connect(function()
		submitTutorial(0, true, true)
	end)
	nextTut.Activated:Connect(function()
		if tutorialPending then
			return
		end
		local tool = tutorialTool
		if tool then
			if constructionDock then
				constructionDock.closeContext()
			end
			if tool == "Road" then
				PlacementController.setRoadType(RoadCatalog.FIRST_CITY_ROAD)
			end
			PlacementController.setTool(tool)
		elseif tutorialCanAdvance then
			submitTutorial(essentialSteps, true, false)
		end
	end)
	if constructionDock then
		constructionDock.context:GetPropertyChangedSignal("Visible"):Connect(refreshTutorial)
	end
	PlacementController.onTouchDraft(function(visible)
		draftPanel.Visible = visible
		refreshTutorial()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshTutorial)
	menu:GetPropertyChangedSignal("Visible"):Connect(refreshTutorial)
	if viewsToolbar then
		viewsToolbar:GetPropertyChangedSignal("Visible"):Connect(refreshTutorial)
	end

	------------------------------------------------------------------
	-- Settings panel (Phase 10 visuals)
	------------------------------------------------------------------
	settingsPanel =
		panel(gui, "Settings", UDim2.new(0, 360, 0, 560), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	settingsPanel.Visible = false
	Theme.applyPadding(settingsPanel, Theme.Space.md)
	local settingsTitle = label(settingsPanel, "T", "Settings", UDim2.new(1, -90, 0, 22))
	settingsTitle.Font = Theme.Font.bold
	local versionLabel =
		label(settingsPanel, "Version", "v" .. ReleaseConfig.VERSION, UDim2.new(0, 90, 0, 20), UDim2.new(1, -90, 0, 0))
	versionLabel.TextXAlignment = Enum.TextXAlignment.Right
	versionLabel.TextColor3 = Theme.Colors.textDim
	local settingsScroll = Components.scrollArea(settingsPanel, "SettingsScroll", UDim2.new(1, 0, 1, -112))
	settingsScroll.Position = UDim2.fromOffset(0, 32)
	settingsScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	settingsScroll.CanvasSize = UDim2.fromOffset(0, 660)
	local volumeSlider = Components.slider(
		settingsScroll,
		"FeedbackVolume",
		"Game sounds (this session)",
		0,
		1,
		Feedback.getVolume(),
		function(value)
			return string.format("%d%%", math.round(value * 100))
		end,
		Feedback.setVolume
	)
	volumeSlider.Position = UDim2.fromOffset(0, 628)

	local function settingsRow(name: string, y: number, caption: string, onClick: () -> ()): TextButton
		local btn = button(settingsScroll, name, caption, UDim2.new(1, 0, 0, 44))
		btn.Position = UDim2.new(0, 0, 0, y + 48)
		btn.Activated:Connect(onClick)
		return btn
	end

	local openKeybinds = require(script.Parent.Parent.UI.KeybindEditor).mount(settingsPanel)
	settingsScroll.CanvasSize = UDim2.fromOffset(0, 804)
	settingsRow("Keybinds", -48, "Keyboard shortcuts", function()
		openKeybinds(true)
	end)
	local gamepadInfo = label(
		settingsScroll,
		"GamepadInfo",
		"Gamepad: menu UI focus navigation, button activation, and right-stick camera zoom/rotate work. Virtual cursor grid placement, road dragging, and terrain sculpting are unsupported (mouse or touch required).",
		UDim2.new(1, 0, 0, 92),
		UDim2.fromOffset(0, 700)
	)
	gamepadInfo.TextColor3 = Theme.Colors.textMuted
	gamepadInfo.TextWrapped = true
	gamepadInfo.TextYAlignment = Enum.TextYAlignment.Top
	gamepadInfo.TextSize = Theme.TextSize.xs
	local soundBtn = settingsRow("Sound", 0, "UI sounds: Off", function()
		localSettings.uiSounds = not localSettings.uiSounds
		soundBtn.Text = if localSettings.uiSounds then "UI sounds: On" else "UI sounds: Off"
		pushSettingsToServer()
	end)

	local qualityNames = { "Low", "Medium", "High" }
	local qualityBtn = settingsRow("Quality", 48, "Visual quality: Medium", function()
		local q = (localSettings.visualQuality or 2) % 3 + 1
		localSettings.visualQuality = q
		qualityBtn.Text = "Visual quality: " .. qualityNames[q]
		pushSettingsToServer()
	end)

	local camBtn = settingsRow("CamSpeed", 96, "Camera speed: 1.0×", function()
		local speeds = { 0.5, 1, 1.5, 2 }
		local cur = localSettings.cameraSpeed or 1
		local next = speeds[1]
		for i, s in speeds do
			if math.abs(s - cur) < 0.01 then
				next = speeds[(i % #speeds) + 1]
				break
			end
		end
		localSettings.cameraSpeed = next
		camBtn.Text = string.format("Camera speed: %.1f×", next)
		pushSettingsToServer()
	end)

	local motionBtn = settingsRow("Motion", 144, "Reduced motion: Off", function()
		localSettings.reducedMotion = not localSettings.reducedMotion
		Theme.setReducedMotion(localSettings.reducedMotion)
		motionBtn.Text = if localSettings.reducedMotion then "Reduced motion: On" else "Reduced motion: Off"
		pushSettingsToServer()
	end)

	local dayNightBtn = settingsRow("DayNight", 192, "Day/night cycle: On", function()
		localSettings.dayNightEnabled = localSettings.dayNightEnabled == false
		dayNightBtn.Text = if localSettings.dayNightEnabled ~= false
			then "Day/night cycle: On"
			else "Day/night cycle: Off"
		pushSettingsToServer()
	end)

	local weatherVisBtn = settingsRow("WeatherVis", 240, "Weather effects: On", function()
		localSettings.weatherEnabled = localSettings.weatherEnabled == false
		weatherVisBtn.Text = if localSettings.weatherEnabled ~= false
			then "Weather effects: On"
			else "Weather effects: Off"
		pushSettingsToServer()
	end)

	local furnBtn = settingsRow("Furniture", 288, "Street furniture: On", function()
		localSettings.streetFurniture = localSettings.streetFurniture == false
		furnBtn.Text = if localSettings.streetFurniture ~= false
			then "Street furniture: On"
			else "Street furniture: Off"
		pushSettingsToServer()
	end)

	local weatherForceBtn = settingsRow("WeatherForce", 336, "Weather override: Auto", function()
		weatherCycleIndex = (weatherCycleIndex % (#VisualConfig.WEATHER_ORDER + 1)) + 1
		local id = if weatherCycleIndex > #VisualConfig.WEATHER_ORDER
			then "Auto"
			else VisualConfig.WEATHER_ORDER[weatherCycleIndex]
		weatherForceBtn.Text = "Weather override: " .. id
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.SetWeather:InvokeServer(if id == "Auto" then nil else id)
			end)
			if ok and result and result.ok then
				Notify.push(result.message or id, "info")
			else
				Notify.push((result and result.message) or "Could not change weather.", "error")
			end
		end)
	end)

	local rebuildFurn = settingsRow("RebuildFurn", 384, "Rebuild street furniture", function()
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.RebuildStreetFurniture:InvokeServer()
			end)
			Notify.push(
				(result and result.message) or "Rebuild",
				if ok and result and result.ok then "success" else "error"
			)
		end)
	end)

	local saveBtn = settingsRow("SaveNow", 432, "Save city now", function()
		task.spawn(function()
			local result = remotes.RequestManualSave:InvokeServer()
			Notify.push((result and result.message) or "Save", if result and result.ok then "success" else "error")
		end)
	end)

	local replayTut = settingsRow("ReplayTut", 480, "Replay city guide", function()
		task.spawn(submitTutorial, 0, false, false)
	end)

	guestBuildPermissionButton = settingsRow("GuestBuildPermission", 528, "Guest building: host only", function()
		if not isCityOwner then
			return
		end
		local desired = not guestBuildAllowed
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.SetGuestBuildPermission:InvokeServer(desired)
			end)
			if ok and result and result.ok then
				guestBuildAllowed = result.guestBuildAllowed == true
				guestBuildPermissionButton.Text = if guestBuildAllowed
					then "Guest building: allowed"
					else "Guest building: view-only"
				Notify.push(result.message or "Guest permission updated", "success")
			else
				Notify.push(
					if ok and result and result.message then result.message else "Could not update guest permission",
					"error"
				)
			end
		end)
	end)
	guestBuildPermissionButton.Visible = true

	local closeSet = button(settingsPanel, "Close", "Close", UDim2.fromOffset(76, Theme.Target.minTouch))
	closeSet.Position = UDim2.new(1, -76, 1, -46)
	closeSet.MouseButton1Click:Connect(function()
		settingsOpen = false
		settingsPanel.Visible = false
	end)

	-- Keep labels in sync when settings hydrate from save
	task.defer(function()
		soundBtn.Text = if localSettings.uiSounds then "UI sounds: On" else "UI sounds: Off"
		qualityBtn.Text = "Visual quality: " .. qualityNames[localSettings.visualQuality or 2]
		camBtn.Text = string.format("Camera speed: %.1f×", localSettings.cameraSpeed or 1)
		motionBtn.Text = if localSettings.reducedMotion then "Reduced motion: On" else "Reduced motion: Off"
		dayNightBtn.Text = if localSettings.dayNightEnabled ~= false
			then "Day/night cycle: On"
			else "Day/night cycle: Off"
		weatherVisBtn.Text = if localSettings.weatherEnabled ~= false
			then "Weather effects: On"
			else "Weather effects: Off"
		furnBtn.Text = if localSettings.streetFurniture ~= false
			then "Street furniture: On"
			else "Street furniture: Off"
	end)

	------------------------------------------------------------------
	-- Milestones panel
	------------------------------------------------------------------
	milestonesPanel =
		panel(gui, "Milestones", UDim2.new(0, 380, 0, 460), UDim2.new(0, 12, 0, Theme.Layout.topBarHeight + 148))
	milestonesPanel.Visible = false
	Theme.applyPadding(milestonesPanel, Theme.Space.md)
	label(milestonesPanel, "T", "City Goals", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	milestonesBody = label(milestonesPanel, "Body", "Loading…", UDim2.new(1, 0, 1, -80), UDim2.new(0, 0, 0, 28))
	milestonesBody.TextColor3 = Theme.Colors.textDim
	milestonesBody.TextWrapped = true
	milestonesBody.TextYAlignment = Enum.TextYAlignment.Top
	milestonesBody.TextSize = Theme.TextSize.sm
	milestonesBody.Font = Theme.Font.mono
	local closeM = button(milestonesPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeM.Position = UDim2.new(1, -72, 1, -46)
	closeM.MouseButton1Click:Connect(function()
		milestonesOpen = false
		milestonesPanel.Visible = false
	end)

	------------------------------------------------------------------
	-- Phase 14 Event Center
	------------------------------------------------------------------
	eventCenterPanel =
		panel(gui, "EventCenter", UDim2.new(0, 420, 0, 520), UDim2.new(1, -432, 0, Theme.Layout.topBarHeight + 20))
	eventCenterPanel.Visible = false
	Theme.applyPadding(eventCenterPanel, Theme.Space.md)
	label(eventCenterPanel, "T", "Event Center", UDim2.new(1, -70, 0, 22)).Font = Theme.Font.bold
	eventCenterBody =
		label(eventCenterPanel, "Sub", "Alerts · incidents · goals", UDim2.new(1, -8, 0, 18), UDim2.new(0, 0, 0, 24))
	eventCenterBody.TextColor3 = Theme.Colors.textDim
	eventCenterBody.TextSize = Theme.TextSize.xs
	eventCenterBody.TextXAlignment = Enum.TextXAlignment.Left
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Size = UDim2.new(1, 0, 1, -100)
	scroll.Position = UDim2.new(0, 0, 0, 48)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.Parent = eventCenterPanel
	eventCenterList = scroll
	local closeE = button(eventCenterPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeE.Position = UDim2.new(1, -72, 1, -46)
	closeE.MouseButton1Click:Connect(function()
		eventCenterOpen = false
		if eventCenterPanel then
			eventCenterPanel.Visible = false
		end
	end)

	local function refreshConstructionPanel()
		if not constructionBody then
			return
		end
		local tool = PlacementController.getTool()
		local megaKind = ({
			MegaStadium = "Stadium",
			MegaLandmark = "Landmark",
			MegaConvention = "ConventionCenter",
			MegaUniversity = "UniversityCampus",
			MegaCentralPark = "CentralPark",
		})[tool]
		local lines = { "Tool: " .. tool }
		if megaKind and MegaProjectConfig.PROJECTS[megaKind] then
			local def = MegaProjectConfig.PROJECTS[megaKind]
			table.insert(lines, def.displayName)
			table.insert(lines, FormatUtil.money(def.cost) .. " · " .. def.stages .. " stages")
			table.insert(lines, def.description)
		elseif tool == "PlantTree" then
			table.insert(lines, "Decorative tree · $75")
			table.insert(lines, "Avoid roads & buildings")
		elseif tool == "Road" then
			table.insert(
				lines,
				"Cycle road type: " .. Keybinds.label("rotateLeft") .. " / " .. Keybinds.label("rotateRight")
			)
			table.insert(lines, "Elevated = bridge segments")
		else
			table.insert(lines, Keybinds.label("undo") .. " undo · " .. Keybinds.label("redo") .. " redo")
			table.insert(lines, "Session history only")
		end
		constructionBody.Text = table.concat(lines, "\n")
	end

	------------------------------------------------------------------
	-- Wire
	------------------------------------------------------------------
	PlacementController.onToolChanged(function(tool)
		CameraController.setTouchPanEnabled(tool == "None")
		setToolSelected(tool)
		refreshConstructionPanel()
		refreshTutorial()
	end)
	PlacementController.onNotify(function(msg, kind)
		Notify.push(msg, kind)
		refreshConstructionHistory()
	end)
	PlacementController.onSelection(showInspect)
	PlacementController.onCostPreview(function(text)
		if text and text ~= "" then
			costHintLabel.Text = text
			costHintLabel.Visible = true
		else
			costHintLabel.Visible = false
		end
	end)
	setToolSelected("None")
	refreshConstructionHistory()

	remotes.EconomyUpdated.OnClientEvent:Connect(function(snapshot)
		UIController.updateEconomy(snapshot)
	end)
	remotes.CityStateUpdated.OnClientEvent:Connect(function(state)
		local previous = lastState
		UIController.updateCityState(state)
		if previous and previous.aggregates.residentialBuildings == 0 and state.aggregates.residentialBuildings > 0 then
			Notify.push("Your first home is built!", "success")
			if localSettings.visualQuality ~= 1 and not localSettings.reducedMotion then
				local city = workspace:FindFirstChild(Config.FOLDER_CITY)
				local folder = city and city:FindFirstChild(Config.FOLDER_BUILDINGS)
				if folder then
					for _, model in folder:GetChildren() do
						if model:IsA("Model") and model:GetAttribute("ZoneType") == "Residential" then
							local highlight = Instance.new("Highlight")
							highlight.FillColor = Theme.Colors.success
							highlight.FillTransparency = 0.6
							highlight.OutlineTransparency = 0.35
							highlight.DepthMode = Enum.HighlightDepthMode.Occluded
							highlight.Parent = model
							TweenService:Create(
								highlight,
								Theme.getTween("slow"),
								{ FillTransparency = 1, OutlineTransparency = 1 }
							):Play()
							task.delay(0.3, function()
								highlight:Destroy()
							end)
							break
						end
					end
				end
			end
		end
		if previous and previous.population < 100 and state.population >= 100 then
			Notify.push("Your city reached 100 residents!", "success")
		end
		refreshTutorial()
	end)
	remotes.Notify.OnClientEvent:Connect(function(message, kind)
		Notify.push(tostring(message), kind)
	end)
	local function updateSaveStatus(status: Types.SaveStatusSnapshot)
		applySaveStatus(status)
		updateTutorialStatus(status)
	end
	remotes.SaveStatusUpdated.OnClientEvent:Connect(updateSaveStatus)
	remotes.MilestoneUnlocked.OnClientEvent:Connect(function(payload)
		if typeof(payload) == "table" and payload.title then
			Feedback.milestone()
			if typeof(payload.rewardMoney) == "number" and payload.rewardMoney > 0 then
				Notify.push(tostring(payload.title) .. " earned " .. FormatUtil.money(payload.rewardMoney), "success")
			end
		end
	end)

	task.spawn(function()
		local okS, status = pcall(function()
			return remotes.RequestSaveStatus:InvokeServer()
		end)
		if okS and status then
			updateSaveStatus(status)
		end
		local ok, state = pcall(function()
			return remotes.RequestState:InvokeServer()
		end)
		if ok and state then
			UIController.updateCityState(state)
			refreshTutorial()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if
			processed
			or isTyping()
			or Keybinds.isCapturing()
			or input.UserInputType ~= Enum.UserInputType.Keyboard
			or not GameplayModeController.isManager()
		then
			return
		end
		if Keybinds.matches("undo", input.KeyCode) then
			changeConstructionHistory(false)
			return
		elseif Keybinds.matches("redo", input.KeyCode) then
			changeConstructionHistory(true)
			return
		end
		local function openDock(cat: ConstructionDock.CategoryId)
			if constructionDock then
				if constructionDock.getActiveCategory() == cat then
					constructionDock.closeContext()
				else
					constructionDock.setActiveCategory(cat)
				end
			end
		end

		-- Escape: cancel tool + close context, then close panels
		if Keybinds.matches("cancel", input.KeyCode) then
			local hadTool = PlacementController.getTool() ~= "None"
			local hadCat = constructionDock ~= nil and constructionDock.getActiveCategory() ~= nil
			PlacementController.setTool("None")
			if constructionDock then
				constructionDock.closeContext()
			end
			refreshConstructionPanel()
			if not hadTool and not hadCat then
				closePanels()
				hideInspect()
			end
			return
		end

		local map: { [string]: Types.ToolId } = {
			road = "Road",
			homes = "ZoneResidential",
			shops = "ZoneCommercial",
			industry = "ZoneIndustrial",
			demolish = "Bulldozer",
			select = "None",
		}
		local tool: Types.ToolId? = nil
		for action, candidate in map do
			if Keybinds.matches(action, input.KeyCode) then
				tool = candidate
				break
			end
		end
		if tool then
			PlacementController.setTool(tool)
			if constructionDock then
				constructionDock.openCategoryForTool(tool)
			end
			refreshConstructionPanel()
		elseif Keybinds.matches("budget", input.KeyCode) then
			toggleBudget()
		elseif Keybinds.matches("economy", input.KeyCode) then
			toggleEconomy()
		elseif Keybinds.matches("buildings", input.KeyCode) then
			openDock("Buildings")
		elseif Keybinds.matches("events", input.KeyCode) then
			if GameplayModeController.getMode() == "Manager" then
				local open = not eventCenterOpen
				closePanels()
				eventCenterOpen = open
				if eventCenterPanel then
					eventCenterPanel.Visible = open
				end
				if open then
					refreshEventCenterUI(lastState)
				end
			end
		elseif Keybinds.matches("stats", input.KeyCode) then
			toggleStats()
		elseif Keybinds.matches("help", input.KeyCode) then
			toggleHelp()
		elseif Keybinds.matches("infra", input.KeyCode) then
			local open = not infraOpen
			closePanels()
			infraOpen = open
			infraPanel.Visible = open
			if open and lastState then
				refreshInfraText(lastState)
			end
		elseif Keybinds.matches("views", input.KeyCode) then
			if viewsToolbar then
				viewsToolbar.Visible = not viewsToolbar.Visible
			end
		elseif Keybinds.matches("services", input.KeyCode) then
			openDock("Services")
		elseif Keybinds.matches("districts", input.KeyCode) then
			openDock("Districts")
		elseif Keybinds.matches("power", input.KeyCode) then
			openDock("Electricity")
		elseif Keybinds.matches("transit", input.KeyCode) then
			openDock("Transit")
		end
	end)

	Feedback.setEnabled(Config.UI_SOUNDS_DEFAULT)

	-- Phase 11/15: hide construction chrome in Citizen / Drive / Fly
	local function updateHudLayout()
		local width = gui.AbsoluteSize.X
		local height = gui.AbsoluteSize.Y
		if width <= 0 or height <= 0 then
			return
		end
		local manager = GameplayModeController.isManager()
		local showDemand = width >= 880 and height >= 480
		local inlineActions = width >= 1600 and showDemand
		local inlineSpeed = width >= 800
		local inlineCity = width >= 460
		local inlineWeather = width >= 1060
		demandPanel.Visible = manager
			and showDemand
			and not inspectVisible
			and not (growthDetailsPanel and growthDetailsPanel.Visible)
		demandShortcut.Visible = manager and not showDemand

		citySeg.Size = UDim2.new(0, 0, if inlineCity then 1 else 0, if inlineCity then 0 else 52)
		citySeg.Parent = if inlineCity then topContent else menuScroll
		timeSeg.Size = UDim2.new(0, 0, if inlineWeather then 1 else 0, if inlineWeather then 0 else 52)
		timeSeg.Parent = if inlineWeather then topContent else menuScroll
		if happinessCell then
			happinessCell.Parent = if inlineCity then demoSeg else timeSeg
		end
		speedCluster.Parent = if inlineSpeed then topContent else menuScroll
		if inlineActions then
			menuGrid.Parent = nil
			mLayout.Parent = mgmt
			mgmt.AutomaticSize = Enum.AutomaticSize.X
			mgmt.Size = UDim2.fromOffset(0, Theme.Target.minTouch)
			mgmt.Parent = topContent
		else
			mLayout.Parent = nil
			mgmt.AutomaticSize = Enum.AutomaticSize.None
			mgmt.Parent = menuScroll
			menuGrid.Parent = mgmt
			mgmt.Size = UDim2.new(1, -6, 0, menuGrid.AbsoluteContentSize.Y)
		end
		topLayout.Padding = UDim.new(0, if width < 600 then Theme.Space.xs else Theme.Space.md)
		topContent.CanvasPosition = Vector2.zero
	end
	local function setManagerChrome(visible: boolean)
		if constructionDock then
			constructionDock.setVisible(visible)
			if not visible then
				constructionDock.closeContext()
			end
		end
		if constructionPanel then
			constructionPanel.Visible = visible and (undoBtn.Visible or redoBtn.Visible)
		end
		if viewsToolbar and not visible then
			viewsToolbar.Visible = false
		end
		updateHudLayout()
	end
	GameplayModeController.onModeChanged(function(mode)
		setManagerChrome(mode == "Manager")
		refreshTutorial()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateHudLayout)
	if growthDetailsPanel then
		growthDetailsPanel:GetPropertyChangedSignal("Visible"):Connect(updateHudLayout)
	end
	updateHudLayout()

	refreshConstructionPanel()
	print("[UIController] City HUD ready")
end

return UIController
