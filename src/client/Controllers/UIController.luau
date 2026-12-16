--!strict
--[[
	City management HUD.
	Slim top bar · construction dock · left inspect · management panels
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local Keybinds = require(script.Parent.Keybinds)

local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local ServiceUpgradeRules = require(ReplicatedStorage.Shared.ServiceUpgradeRules)
local SaveUiRules = require(ReplicatedStorage.Shared.SaveUiRules)
local CityProgressionRules = require(ReplicatedStorage.Shared.CityProgressionRules)
local CityPulseRules = require(ReplicatedStorage.Shared.CityPulseRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)

local PlacementController = require(script.Parent.PlacementController)
local CameraController = require(script.Parent.CameraController)
local EnvironmentController = require(script.Parent.EnvironmentController)
local GameplayModeController = require(script.Parent.GameplayModeController)
local InteriorController = require(script.Parent.InteriorController)
local okTrainHud, TrainHudController = pcall(require, script.Parent.TrainHudController)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Notify = require(script.Parent.Parent.UI.Notify)
local Feedback = require(script.Parent.Parent.UI.Feedback)
local Components = require(script.Parent.Parent.UI.Components)
local ConstructionDock = require(script.Parent.Parent.UI.ConstructionDock)
local DistrictDashboard = require(script.Parent.Parent.UI.DistrictDashboard)
local InfoViewsDrawer = require(script.Parent.Parent.UI.InfoViewsDrawer)
local CityEconomyPanel = require(script.Parent.Parent.UI.CityEconomyPanel)

local UIController = {}
local quickHud: {
	compactMoneyLabel: TextLabel?,
	compactPopulationLabel: TextLabel?,
	compactHappinessLabel: TextLabel?,
	compactTimeLabel: TextLabel?,
	trafficHotspotButton: TextButton?,
	trafficDetails: ScrollingFrame?,
	lastObservedMoney: number?,
	lastNetWarned: boolean,
	quickSaveButton: TextButton?,
	topContent: ScrollingFrame?,
	compactTop: Frame?,
	lastSaveStatus: Types.SaveStatusSnapshot?,
	manualSaveInFlight: boolean,
	lastManualSaveSuccessAt: number,
	triggerManualSave: (() -> ())?,
	refreshQuickSave: (() -> ())?,
} =
	{ lastNetWarned = false, manualSaveInFlight = false, lastManualSaveSuccessAt = 0 }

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

local demandUI = {
	bars = {} :: { [string]: Frame },
	values = {} :: { [string]: TextLabel },
	trends = {} :: { [string]: TextLabel },
	summary = nil :: TextLabel?,
}
local happinessFill: Frame? = nil
local cityLevelUI = {
	panel = nil :: Frame?,
	title = nil :: TextLabel?,
	xpLabel = nil :: TextLabel?,
	fill = nil :: Frame?,
}
local infoViewsQuickBtn: TextButton? = nil
local lastObservedCityLevel: number? = nil
local infoViewsDrawer: InfoViewsDrawer.InfoViewsDrawerApi? = nil
local cityEconomyPanel: CityEconomyPanel.CityEconomyPanelApi? = nil
local infoViewsButton: TextButton? = nil
local demandPanel: Frame? = nil
local inspectMeterBar: Frame? = nil
local inspectMeterFill: Frame? = nil
local inspectUpgradesFrame: Frame? = nil
local changeConstructionHistory: ((boolean) -> ())? = nil
local pulsePanel: Frame? = nil
local pulseSummaryLabel: TextLabel? = nil
local pulsePostsContainer: Frame? = nil
local pulseExpanded = false
local activeEventBanner: TextLabel? = nil
local viewToggleButtons: { [string]: TextButton } = {}
local openMilestonesPanel: (() -> ())? = nil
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
local inspectDistrictBtn: TextButton? = nil
local inspectJunctionControls: Frame? = nil
local junctionRuleButtons: { [string]: TextButton } = {}
local districtDashboard: DistrictDashboard.Dashboard? = nil
local shopRefreshPending = false
local shopRefreshAt = 0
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

local speedButtons: { [number]: TextButton } = {}
local lastObservedStageId: string? = nil
local STAGE_RANK: { [string]: number } = {
	settlement = 1,
	town = 2,
	city = 3,
	metro = 4,
	regional = 5,
}
type CelebrationItem = {
	kicker: string,
	title: string,
	desc: string,
	reward: number?,
	accent: Color3,
}
local celebrationQueue: { CelebrationItem } = {}
local celebrationPlaying = false
local celebrationPanel: Frame? = nil
local celebrationStripe: Frame? = nil
local celebrationKicker: TextLabel? = nil
local celebrationTitle: TextLabel? = nil
local celebrationDesc: TextLabel? = nil
local celebrationReward: TextLabel? = nil

local function playNextCelebration()
	if celebrationPlaying then
		return
	end
	local item = table.remove(celebrationQueue, 1)
	if not item or not celebrationPanel or not celebrationPanel.Parent then
		return
	end
	celebrationPlaying = true
	if celebrationStripe then
		celebrationStripe.BackgroundColor3 = item.accent
	end
	if celebrationKicker then
		celebrationKicker.Text = item.kicker
		celebrationKicker.TextColor3 = item.accent
	end
	if celebrationTitle then
		celebrationTitle.Text = item.title
	end
	if celebrationDesc then
		celebrationDesc.Text = item.desc
	end
	if celebrationReward then
		if item.reward and item.reward > 0 then
			celebrationReward.Text = "+" .. FormatUtil.money(item.reward)
			celebrationReward.Visible = true
		else
			celebrationReward.Visible = false
		end
	end
	local targetY = Theme.Layout.topBarHeight + 16
	celebrationPanel.Visible = true
	if Theme.isReducedMotion() then
		celebrationPanel.Position = UDim2.new(0.5, 0, 0, targetY)
		task.delay(3.8, function()
			if celebrationPanel then
				celebrationPanel.Visible = false
			end
			celebrationPlaying = false
			playNextCelebration()
		end)
		return
	end
	celebrationPanel.Position = UDim2.new(0.5, 0, 0, targetY - 24)
	local enterTween = TweenService:Create(
		celebrationPanel,
		TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 0, targetY) }
	)
	enterTween:Play()
	task.delay(4.0, function()
		if not celebrationPanel or not celebrationPanel.Parent then
			celebrationPlaying = false
			return
		end
		local exitTween = TweenService:Create(
			celebrationPanel,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.new(0.5, 0, 0, targetY - 28) }
		)
		exitTween.Completed:Connect(function()
			if celebrationPanel then
				celebrationPanel.Visible = false
			end
			celebrationPlaying = false
			playNextCelebration()
		end)
		exitTween:Play()
	end)
end

local function showCelebration(kicker: string, title: string, desc: string, reward: number?, accent: Color3?)
	if not gui or not gui.Parent then
		return
	end
	table.insert(celebrationQueue, {
		kicker = kicker,
		title = title,
		desc = desc,
		reward = reward,
		accent = accent or Theme.Colors.warning,
	})
	playNextCelebration()
end

local function spawnCashDeltaPopup(delta: number)
	if not gui or not gui.Parent or math.abs(delta) < 50 then
		return
	end
	local popup = Instance.new("TextLabel")
	popup.Name = "CashDeltaPopup"
	popup.AnchorPoint = Vector2.new(0, 0)
	popup.Position = UDim2.fromOffset(148, Theme.Layout.topBarHeight + 14)
	popup.Size = UDim2.fromOffset(140, 24)
	popup.BackgroundTransparency = 1
	popup.Font = Theme.Font.bold
	popup.TextSize = Theme.TextSize.md
	popup.TextXAlignment = Enum.TextXAlignment.Left
	popup.Text = FormatUtil.signedMoney(delta)
	popup.TextColor3 = if delta >= 0 then Theme.Colors.success else Theme.Colors.danger
	popup.ZIndex = 42
	popup.Parent = gui
	if Theme.isReducedMotion() then
		task.delay(0.9, function()
			if popup.Parent then
				popup:Destroy()
			end
		end)
		return
	end
	local tween = TweenService:Create(popup, TweenInfo.new(0.95, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position = UDim2.fromOffset(148, Theme.Layout.topBarHeight - 8),
		TextTransparency = 1,
	})
	tween.Completed:Connect(function()
		popup:Destroy()
	end)
	tween:Play()
end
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
local saveLabel: TextLabel
local envLabel: TextLabel? = nil
local loadingOverlay: Frame
local loadingLabel: TextLabel
local settingsPanel: Frame
local guestBuildPermissionButton: TextButton? = nil
local isCityOwner = false
local guestBuildAllowed = false
local mobileQualityChecked = false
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
local viewsToolbar: Frame? = nil
local constructionPanel: Frame? = nil
local economyPanel: Frame? = nil
local economyBody: TextLabel? = nil
local economyOpen = false
local viewCtl: {
	clearOverlay: (() -> ())?,
	setOverlay: ((Types.UtilityNetworkKind?) -> ())?,
	clearTrafficOverlay: (() -> ())?,
	setTrafficOverlay: ((boolean) -> ())?,
	clearCityView: (() -> ())?,
	setCityView: ((string?) -> ())?,
} =
	{}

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

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function setSpeedSelected(speed: number)
	for s, btn in speedButtons do
		if (btn:GetAttribute("Selected") == true) ~= (s == speed) then
			Components.setSelected(btn, s == speed)
		end
	end
	if quickHud.compactTimeLabel then
		quickHud.compactTimeLabel.Text = if speed == 0
			then "Paused"
			else (dayLabel.Text .. " · " .. tostring(speed) .. "×")
		quickHud.compactTimeLabel.TextColor3 = if speed == 0 then Theme.Colors.warning else Theme.Colors.text
	end
end

local function setToolSelected(tool: Types.ToolId)
	if constructionDock then
		constructionDock.syncToolSelection(tool)
	end
end

local function hideInspect()
	inspectVisible = false
	if inspectPanel then
		inspectPanel.Visible = false
	end
	if inspectMeterBar then
		inspectMeterBar.Visible = false
	end
	if inspectUpgradesFrame then
		inspectUpgradesFrame.Visible = false
	end
	lastSelection = nil
	PlacementController.clearSelection()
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
	inspectPanel.Size = UDim2.fromOffset(
		Theme.Layout.inspectWidth or Theme.Layout.panelWidth,
		if info.kind == "civic" then 328 else 280
	)
	inspectPanel.Visible = true
	local demand = gui and gui:FindFirstChild("DemandPanel")
	if demand and demand:IsA("GuiObject") then
		demand.Visible = false
	end
	inspectTitle.Text = info.displayName or "Selection"
	if inspectMeterBar and inspectMeterFill then
		if info.building then
			inspectMeterBar.Visible = true
			local pct = math.clamp((info.occupancyPercent or 0) / 100, 0, 1)
			inspectMeterFill.Size = UDim2.fromScale(pct, 1)
			inspectMeterFill.BackgroundColor3 = if not info.building.operational
				then Theme.Colors.danger
				elseif pct >= 0.7 then Theme.Colors.success
				else Theme.Colors.accent
		else
			inspectMeterBar.Visible = false
		end
	end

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
	if info.wealthTier then
		table.insert(lines, "Wealth: " .. info.wealthTier)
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
			local function utilLabel(connected: boolean, ok: boolean): string
				if not connected then
					return "off"
				end
				return if ok then "OK" else "short"
			end
			table.insert(
				lines,
				string.format(
					"Power %s · Water %s · Sewage %s · Activity %.0f%%",
					utilLabel(u.powerConnected, u.powerSupplied),
					utilLabel(u.waterConnected, u.waterSupplied),
					utilLabel(u.sewageConnected, u.sewageCollected),
					u.activityMultiplier * 100
				)
			)
		end
		if info.serviceCoverage then
			local sc = info.serviceCoverage
			local covered = {}
			if sc.fire then
				table.insert(covered, "Fire")
			end
			if sc.police then
				table.insert(covered, "Police")
			end
			if sc.healthcare then
				table.insert(covered, "Health")
			end
			if sc.education then
				table.insert(covered, "School")
			end
			if sc.waste then
				table.insert(covered, "Waste")
			end
			table.insert(
				lines,
				if #covered > 0 then ("Services: " .. table.concat(covered, ", ")) else "Services: none in range"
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
				"Traffic %d/%d · Congestion %d%% · Speed %.1f / %.0f",
				rs.vehicleCount,
				rs.capacity,
				rs.congestion,
				rs.avgSpeed,
				rs.speedLimit
			)
		)
	end
	if info.message then
		table.insert(lines, "")
		table.insert(lines, info.message)
	end
	if info.shopGoods then
		local goods = info.shopGoods
		table.insert(lines, "")
		table.insert(
			lines,
			string.format(
				"Local goods %d · %d inbound · %d sold · %d received",
				goods.reading.stock,
				goods.incoming,
				goods.sold,
				goods.received
			)
		)
		table.insert(lines, string.format("Restock wait %d simulation ticks", goods.reading.waitTicks))
		table.insert(lines, goods.problem)
		local compared = DistrictDashboard.comparison(goods.before, goods.reading, goods.collecting)
		if compared then
			table.insert(lines, compared)
		end
	end
	if ReleaseConfig.ENABLE_HUD_LAYOUT and inspectTab == "Overview" and not info.shopGoods then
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
		or info.kind == "parking"
		or info.kind == "rail_station"
		or info.kind == "bus_stop"
		or info.kind == "civic"
	inspectBulldozeBtn.Visible = canBulldoze
	inspectBulldozeBtn.Active = canBulldoze
	if inspectDistrictBtn then
		inspectDistrictBtn.Visible = info.districtId ~= nil
	end
	if inspectJunctionControls then
		inspectJunctionControls.Visible = info.junctionTurnRule ~= nil
		for rule, control in junctionRuleButtons do
			Components.setSelected(control, rule == info.junctionTurnRule)
		end
	end
	if inspectUpgradesFrame then
		for _, ch in inspectUpgradesFrame:GetChildren() do
			if not ch:IsA("UIListLayout") then
				ch:Destroy()
			end
		end
		if info.kind == "civic" and info.civicId and info.civicKind then
			inspectUpgradesFrame.Visible = true
			local cid = info.civicId
			local installed = info.civicUpgrades
			local defs = ServiceUpgradeRules.getForKind(info.civicKind)
			for idx, upg in defs do
				local isInstalled = ServiceUpgradeRules.hasUpgrade(installed, upg.id)
				local btnText = if isInstalled
					then ("[Installed] " .. upg.name)
					else string.format("Add %s · %s", upg.name, FormatUtil.money(upg.cost))
				local btn = Components.button(
					inspectUpgradesFrame,
					"Upg_" .. upg.id,
					btnText,
					UDim2.new(1, 0, 0, Theme.Target.minTouch)
				)
				btn.LayoutOrder = idx
				btn.TextSize = 11
				btn.TextWrapped = true
				btn.Active = not isInstalled
				Components.setSelected(btn, isInstalled)
				if not isInstalled then
					local uid = upg.id
					btn.Activated:Connect(function()
						task.spawn(function()
							local ok, result = pcall(function()
								return remotes.UpgradeCivic:InvokeServer(cid, uid)
							end)
							if ok and result and result.ok then
								Feedback.success()
								Notify.push(result.message or ("Installed " .. upg.name), "success")
								local okQ, latestInfo = pcall(function()
									return remotes.QuerySelection:InvokeServer(info.x, info.z)
								end)
								if okQ and latestInfo and inspectVisible then
									showInspect(latestInfo)
								end
							else
								Feedback.fail()
								Notify.push((result and result.message) or "Upgrade failed", "error")
							end
						end)
					end)
				end
			end
		else
			inspectUpgradesFrame.Visible = false
		end
	end
end

local function refreshTrafficText(state: Types.CityStateSnapshot)
	local t = state.traffic
	local hotspot = t and t.hotspot
	local showFocus = hotspot ~= nil and hotspot.congestion > 0
	if quickHud.trafficHotspotButton and quickHud.trafficDetails then
		quickHud.trafficHotspotButton.Visible = showFocus
		local topOffset = if showFocus then 78 else 28
		quickHud.trafficDetails.Position = UDim2.fromOffset(0, topOffset)
		quickHud.trafficDetails.Size = UDim2.new(1, 0, 1, -topOffset - 52)
	end
	if not t then
		trafficBody.Text = "No traffic data yet."
		return
	end
	local diagnostics = {}
	if t.hotspot then
		local h = t.hotspot
		table.insert(
			diagnostics,
			string.format(
				"Busiest road (%d, %d) · %d%% congestion · %d/%d vehicles",
				h.x,
				h.z,
				h.congestion,
				h.vehicleCount,
				h.capacity
			)
		)
	end
	for _, line in t.streetReport or {} do
		table.insert(diagnostics, line)
	end
	for _, line in t.connections or {} do
		table.insert(diagnostics, line)
	end
	for _, line in t.railTrips or {} do
		table.insert(diagnostics, line)
	end
	if t.railTrips and #t.railTrips == 0 then
		table.insert(diagnostics, "Train trips need passenger service between two reachable platforms.")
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
					if not r.valid
						then r.status
						elseif r.activeBuses == 0 then "No bus in service"
						elseif r.ridership == 0 and r.waiting == 0 then "Low demand near stops"
						elseif r.ridership == 0 then "Riders waiting"
						else r.status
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
		if #diagnostics > 0 then table.concat(diagnostics, "\n") else "",
		"BUS ROUTES",
		if #routeLines > 0 then table.concat(routeLines, "\n") else "  (none — place stops, Bus Route tool, Create)",
		"",
		"Legend: green free-flow · yellow slowing · red crawling (speed vs limit)",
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
		empty.Text = "Keep building. Charts appear once your city has enough history."
		empty.Parent = analyticsChart
		return
	end
	local values: { number } = {}
	local metricTitle = "Population"
	for _, s in hist do
		if analyticsMetric == "happiness" then
			table.insert(values, s.happiness)
			metricTitle = "Happiness"
		elseif analyticsMetric == "congestion" then
			table.insert(values, s.congestion or 0)
			metricTitle = "Congestion"
		elseif analyticsMetric == "money" then
			table.insert(values, s.money)
			metricTitle = "Treasury"
		else
			table.insert(values, s.population)
			metricTitle = "Population"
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
		metricTitle,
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

local function refreshViewHighlights()
	local activeId: string? = if overlayKind then overlayKind elseif trafficOverlayOn then "Traffic" else cityView
	for id, btn in viewToggleButtons do
		Components.setSelected(btn, activeId == id)
	end
	if infoViewsDrawer then
		infoViewsDrawer.setActiveView(activeId)
	end
	if infoViewsButton then
		Components.setSelected(infoViewsButton, activeId ~= nil)
		infoViewsButton.Text = if activeId then ("View: " .. activeId) else "Info Views (I)"
	end
	if infoViewsQuickBtn then
		Components.setSelected(infoViewsQuickBtn, activeId ~= nil)
		infoViewsQuickBtn.Text = if activeId then ("View: " .. activeId) else "Info Views (I)"
	end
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
		local fill = demandUI.bars[key]
		local valLbl = demandUI.values[key]
		local trend = demandUI.trends[key]
		if fill then
			TweenService:Create(fill, Theme.getTween("normal"), {
				Size = UDim2.fromScale(1, math.clamp(value / 100, 0, 1)),
			}):Play()
			fill.BackgroundColor3 = colors[key]
			fill.BackgroundTransparency = if value >= Config.GROW_MIN_DEMAND then 0 else 0.28
		end
		if valLbl then
			valLbl.Text = tostring(value)
		end
		if trend then
			local net = 0
			local list: { Types.DemandFactor }? = nil
			if factors then
				if key == "R" then
					list = factors.residential
				elseif key == "C" then
					list = factors.commercial
				else
					list = factors.industrial
				end
			end
			if list then
				for _, f in list do
					net += f.delta
				end
			end
			if net > 1.5 then
				trend.Text = "▲"
				trend.TextColor3 = Theme.Colors.success
			elseif net < -1.5 then
				trend.Text = "▼"
				trend.TextColor3 = Theme.Colors.danger
			else
				trend.Text = "·"
				trend.TextColor3 = Theme.Colors.textMuted
			end
		end
	end
	if demandUI.summary then
		local bestFactor: Types.DemandFactor? = nil
		if factors then
			for _, list in { factors.residential, factors.commercial, factors.industrial } do
				if list then
					for _, f in list do
						if not bestFactor or math.abs(f.delta) > math.abs(bestFactor.delta) then
							bestFactor = f
						end
					end
				end
			end
		end
		if bestFactor then
			local sign = if bestFactor.delta >= 0 then "+" else ""
			demandUI.summary.Text = string.format("%s%.0f  %s", sign, bestFactor.delta, bestFactor.label)
			demandUI.summary.TextColor3 = if bestFactor.delta >= 0 then Theme.Colors.success else Theme.Colors.warning
		else
			demandUI.summary.Text = "Zone beside roads to spark R/C/I growth"
			demandUI.summary.TextColor3 = Theme.Colors.textSecondary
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
				"Undo a recent build, demolish an unused road for a partial refund, or take a one-time Emergency bond in Budget.",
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
			local svc = state.services
			local civicCount = if svc
				then (
					(svc.fireStations or 0)
					+ (svc.policeStations or 0)
					+ (svc.clinics or 0)
					+ (svc.hospitals or 0)
					+ (svc.schools or 0)
					+ (svc.wasteFacilities or 0)
				)
				else 0
			local devPts = if state.economyPolicy
					and typeof(state.economyPolicy.devPointsAvailable) == "number"
				then state.economyPolicy.devPointsAvailable
				else 0
			local tStats = state.traffic
			local hint = FirstCityRules.nextHint({
				roads = state.roadCount or 0,
				zones = state.zoneCount or 0,
				homes = state.aggregates.residentialBuildings,
				population = state.population or 0,
				powerMissing = if utilities then utilities.power.unsupplied else 0,
				waterMissing = if utilities then utilities.water.unsupplied else 0,
				civicCount = civicCount,
				devPointsAvailable = devPts,
				transitRoutes = if tStats then (tStats.activeRoutes or 0) else 0,
				activeTrains = 0,
			})
			growthAdvisorLabel.Text = advice[1] .. "\nTip: " .. hint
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
	local goods = state.localGoodsLedger
	if goods then
		table.insert(lines, "")
		table.insert(lines, "Local goods this session")
		table.insert(
			lines,
			string.format(
				"Produced %d · Dispatched %d · Delivered %d · Sold %d",
				goods.produced,
				goods.dispatched,
				goods.delivered,
				goods.sold
			)
		)
		table.insert(
			lines,
			string.format(
				"%d units in storage · %d on vans · %d returned to producers",
				goods.stock,
				goods.inTransit,
				goods.returned
			)
		)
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
	if (b.bondRemaining or 0) > 0 then
		budgetBody.Text ..= string.format(
			"\nBond owed: %s (paid %s last tick)",
			FormatUtil.money(b.bondRemaining or 0),
			FormatUtil.money(b.bondRepayment or 0)
		)
	end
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
		moneyLabel.Text = FormatUtil.money(snapshot.money)
		moneyLabel.TextColor3 = if snapshot.money < 5000 then Theme.Colors.danger else Theme.Colors.success
	end
	if constructionDock then
		constructionDock.setMoney(snapshot.money)
	end
	if popLabel then
		popLabel.Text = FormatUtil.compact(snapshot.population)
	end
	if quickHud.compactMoneyLabel then
		quickHud.compactMoneyLabel.Text = "$" .. FormatUtil.compact(snapshot.money)
		quickHud.compactMoneyLabel.TextColor3 = moneyLabel.TextColor3
	end
	if quickHud.compactPopulationLabel then
		quickHud.compactPopulationLabel.Text = FormatUtil.compact(snapshot.population)
	end
end

function UIController.updateCityState(state: Types.CityStateSnapshot)
	PlacementController.setZoneDemand(state.demand)
	lastState = state
	if districtDashboard then
		districtDashboard.update(state)
	end
	local selected = lastSelection
	if
		ReleaseConfig.ENABLE_LOCAL_ECONOMY
		and selected
		and selected.building
		and selected.zoneType == "Commercial"
		and not shopRefreshPending
		and os.clock() >= shopRefreshAt
	then
		shopRefreshPending = true
		shopRefreshAt = os.clock() + 2
		task.spawn(function()
			local ok, latestInfo = pcall(function()
				return remotes.QuerySelection:InvokeServer(selected.x, selected.z)
			end)
			shopRefreshPending = false
			if
				ok
				and typeof(latestInfo) == "table"
				and typeof(latestInfo.kind) == "string"
				and lastSelection == selected
			then
				showInspect(latestInfo)
			end
		end)
	end

	if moneyLabel then
		moneyLabel.Text = FormatUtil.money(state.money)
		moneyLabel.TextColor3 = if state.money < 5000 then Theme.Colors.danger else Theme.Colors.success
	end
	if quickHud.compactMoneyLabel then
		quickHud.compactMoneyLabel.Text = "$" .. FormatUtil.compact(state.money)
		quickHud.compactMoneyLabel.TextColor3 = moneyLabel.TextColor3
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
			if state.budget.netIncome < 0 and not quickHud.lastNetWarned then
				quickHud.lastNetWarned = true
				Notify.push("City is running a deficit.", "warning")
			elseif state.budget.netIncome >= 0 then
				quickHud.lastNetWarned = false
			end
		end
	elseif netLabel then
		netLabel.Text = "In — · Out —"
	end

	if popLabel then
		local delta = state.populationDelta or 0
		local suffix = if delta > 0 then " ↑" elseif delta < 0 then " ↓" else ""
		popLabel.Text = FormatUtil.compact(state.population) .. suffix
		if quickHud.compactPopulationLabel then
			quickHud.compactPopulationLabel.Text = popLabel.Text
		end
	end

	if happyLabel then
		local h = math.clamp(state.happiness, 0, 100)
		happyLabel.Text = tostring(math.floor(h + 0.5)) .. "%"
		local happyColor = if h < 40
			then Theme.Colors.danger
			elseif h > 65 then Theme.Colors.success
			else Theme.Colors.warning
		happyLabel.TextColor3 = happyColor
		if happinessFill then
			TweenService:Create(happinessFill, Theme.getTween("normal"), {
				Size = UDim2.fromScale(math.clamp(h / 100, 0, 1), 1),
			}):Play()
			happinessFill.BackgroundColor3 = happyColor
		end
		if quickHud.compactHappinessLabel then
			quickHud.compactHappinessLabel.Text = happyLabel.Text
			quickHud.compactHappinessLabel.TextColor3 = happyColor
		end
	end

	if dayLabel then
		dayLabel.Text = FormatUtil.day(state.day)
	end
	if envLabel and state.environment then
		local e = state.environment
		local tod = if e.isNight then "Night" else "Day"
		if e.seasonName and e.temperatureC ~= nil then
			envLabel.Text = string.format(
				"%s · %d°C · %s · %s",
				e.seasonName,
				math.floor(e.temperatureC + 0.5),
				e.weatherName or e.weatherId,
				tod
			)
		else
			envLabel.Text = string.format("%s · %s", e.weatherName or e.weatherId, tod)
		end
	end

	if activeEventBanner then
		local evName = state.activeDisaster
		local ridingTrain = Players.LocalPlayer ~= nil and Players.LocalPlayer:GetAttribute("RidingTrainId") ~= nil
		if typeof(evName) == "string" and evName ~= "" and not ridingTrain then
			activeEventBanner.Text = "ACTIVE EVENT: " .. evName
			activeEventBanner.Visible = true
		else
			activeEventBanner.Visible = false
		end
	end

	if quickHud.lastObservedMoney ~= nil then
		local moneyDelta = state.money - quickHud.lastObservedMoney
		if math.abs(moneyDelta) >= 50 then
			spawnCashDeltaPopup(moneyDelta)
		end
	end
	quickHud.lastObservedMoney = state.money

	if state.cityStage then
		local curId = state.cityStage.id
		if lastObservedStageId ~= nil and curId ~= lastObservedStageId then
			local prevRank = STAGE_RANK[lastObservedStageId] or 0
			local nextRank = STAGE_RANK[curId] or 0
			if nextRank > prevRank then
				Feedback.milestone()
				showCelebration(
					"CITY RANK UP",
					state.cityStage.title,
					"Your city reached a new development tier!",
					nil,
					Theme.Colors.accentPrimary
				)
			end
		end
		lastObservedStageId = curId
	end

	setSpeedSelected(state.simSpeed)
	refreshDemandUI(state)

	-- Count active trains for City XP and CityPulse citizen feed
	local activeTrainCount = 0
	if ReleaseConfig.ENABLE_TRAINS then
		local Workspace = game:GetService("Workspace")
		local cityFolder = Workspace:FindFirstChild(Config.FOLDER_CITY)
		local railFolder = if cityFolder then cityFolder:FindFirstChild("Rail") else nil
		local trainsFolder = if railFolder then railFolder:FindFirstChild("Trains") else nil
		if trainsFolder then
			for _, ch in trainsFolder:GetChildren() do
				if ch:IsA("Folder") or (ch:IsA("Model") and ch:GetAttribute("ConsistIndex") == 1) then
					activeTrainCount += 1
				end
			end
		end
	end

	local buildingCount = if state.aggregates then state.aggregates.buildingCount else 0
	local xp = CityProgressionRules.computeXp({
		population = state.population or 0,
		roadCount = state.roadCount or 0,
		buildingCount = buildingCount,
		happiness = state.happiness or 55,
		activeTrains = activeTrainCount,
	})
	local lvl = CityProgressionRules.resolveLevel(xp)
	if cityLevelUI.title then
		cityLevelUI.title.Text = string.format("Lv.%d · %s", lvl.level, lvl.title)
	end
	if cityLevelUI.xpLabel then
		cityLevelUI.xpLabel.Text = if lvl.isMax
			then string.format("%d XP MAX", lvl.xp)
			else string.format("%d / %d XP", lvl.xp, lvl.nextXp)
	end
	if cityLevelUI.fill then
		TweenService:Create(cityLevelUI.fill, Theme.getTween("normal"), {
			Size = UDim2.fromScale(math.clamp(lvl.progress01, 0, 1), 1),
		}):Play()
	end
	if lastObservedCityLevel ~= nil and lvl.level > lastObservedCityLevel then
		Feedback.milestone()
		showCelebration(
			"CITY LEVEL UP",
			string.format("Lv.%d · %s", lvl.level, lvl.title),
			"Your city reached a new progression tier!",
			nil,
			Theme.Colors.accentPrimary
		)
	end
	lastObservedCityLevel = lvl.level

	-- Live reactive CityPulse social feed
	local util = state.utilities
	local function utilPct(net: Types.UtilityNetworkStats?): number
		if not net or net.demand <= 0 then
			return 100
		end
		return math.clamp((net.supplied / math.max(1, net.demand)) * 100, 0, 100)
	end
	local polMap = if state.economyPolicy and state.economyPolicy.cityPolicies
		then state.economyPolicy.cityPolicies
		else nil
	local freeTransit = polMap ~= nil and polMap.free_public_transit == true
	local unlockedDevCount = if state.economyPolicy and state.economyPolicy.unlockedNodes
		then #state.economyPolicy.unlockedNodes
		else 0
	local feed = CityPulseRules.generateFeed({
		population = state.population,
		happiness = state.happiness,
		money = state.money,
		netIncome = if state.budget then state.budget.netIncome else 0,
		powerServed = utilPct(if util then util.power else nil),
		waterServed = utilPct(if util then util.water else nil),
		sewageServed = utilPct(if util then util.sewage else nil),
		congestion = if state.businessOps then state.businessOps.congestion else 0,
		taxRes = if state.taxRates then state.taxRates.residential else 9,
		taxCom = if state.taxRates then state.taxRates.commercial else 9,
		taxInd = if state.taxRates then state.taxRates.industrial else 9,
		activeTrains = activeTrainCount,
		isNight = if state.environment then state.environment.isNight else false,
		weatherId = if state.environment then state.environment.weatherId else "Clear",
		unemployment = if state.aggregates then state.aggregates.unemployment else 0,
		cleanliness = if state.services then state.services.cleanliness else 70,
		seasonId = if state.environment then state.environment.seasonId else nil,
		temperatureC = if state.environment then state.environment.temperatureC else nil,
		freeTransit = freeTransit,
		unlockedDevCount = unlockedDevCount,
		devPointsAvailable = if state.economyPolicy then state.economyPolicy.devPointsAvailable else nil,
		activeEvent = state.activeDisaster,
	}, 4)
	if pulseSummaryLabel and #feed > 0 then
		local topPost = feed[1]
		pulseSummaryLabel.Text = string.format("%s %s: %s", topPost.handle, topPost.tag, topPost.text)
		pulseSummaryLabel.TextColor3 = if topPost.mood == "warning"
			then Theme.Colors.warning
			elseif topPost.mood == "positive" then Theme.Colors.success
			else Theme.Colors.textSecondary
	end
	if pulsePostsContainer then
		for _, ch in pulsePostsContainer:GetChildren() do
			if not ch:IsA("UIListLayout") then
				ch:Destroy()
			end
		end
		for idx, post in feed do
			local card = Instance.new("Frame")
			card.Name = "Post_" .. idx
			card.LayoutOrder = idx
			card.Size = UDim2.new(1, 0, 0, 34)
			card.BackgroundColor3 = Theme.Colors.bg
			card.BackgroundTransparency = 0.25
			card.BorderSizePixel = 0
			Theme.applyCorner(card, Theme.Radius.sm)
			card.Parent = pulsePostsContainer
			local hdr = label(
				card,
				"Hdr",
				string.format("%s · %s", post.handle, post.tag),
				UDim2.new(1, -8, 0, 13),
				UDim2.fromOffset(4, 2)
			)
			hdr.Font = Theme.Font.bold
			hdr.TextSize = 10
			hdr.TextColor3 = if post.mood == "warning"
				then Theme.Colors.warning
				elseif post.mood == "positive" then Theme.Colors.success
				else Theme.Colors.accent
			local bodyLbl = label(card, "Body", post.text, UDim2.new(1, -8, 0, 17), UDim2.fromOffset(4, 15))
			bodyLbl.TextSize = 10
			bodyLbl.TextWrapped = true
			bodyLbl.TextTruncate = Enum.TextTruncate.AtEnd
			bodyLbl.TextColor3 = Theme.Colors.text
		end
	end
	if cityEconomyPanel then
		cityEconomyPanel.update(state)
	end
	if infoViewsDrawer then
		infoViewsDrawer.update(state)
	end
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
		viewCtl.setOverlay(kind)
	elseif trafficOverlayOn then
		viewCtl.setTrafficOverlay(true)
	elseif cityView then
		local v = cityView
		viewCtl.setCityView(v)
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

viewCtl.clearOverlay = function()
	if overlayFolder then
		overlayFolder:ClearAllChildren()
	end
	overlayKind = nil
	refreshViewHighlights()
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

viewCtl.setOverlay = function(kind: Types.UtilityNetworkKind?)
	viewCtl.clearOverlay()
	viewCtl.clearCityView()
	viewCtl.clearTrafficOverlay()
	if not kind then
		return
	end
	overlayKind = kind
	refreshViewHighlights()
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

viewCtl.clearTrafficOverlay = function()
	if trafficOverlayFolder then
		trafficOverlayFolder:ClearAllChildren()
	end
	trafficOverlayOn = false
	refreshViewHighlights()
end

viewCtl.clearCityView = function()
	if cityViewFolder then
		cityViewFolder:ClearAllChildren()
	end
	cityView = nil
	if cityViewLegend then
		cityViewLegend.Visible = false
	end
	refreshViewHighlights()
end

local function statusViewColor(status: string): Color3
	return Config.STATUS_COLORS[status :: Types.BuildingStatus] or Theme.Colors.textMuted
end

local function landValueColor(v: number): Color3
	local t = math.clamp(v / 100, 0, 1)
	if t < 0.5 then
		return Theme.Colors.overlayLow:Lerp(Theme.Colors.overlayMid, t * 2)
	end
	return Theme.Colors.overlayMid:Lerp(Theme.Colors.overlayHigh, (t - 0.5) * 2)
end

local function occupancyColor(occ: number, cap: number): Color3
	if cap <= 0 then
		return Theme.Colors.textMuted
	end
	local t = math.clamp(occ / cap, 0, 1)
	return Theme.Colors.overlayAlert:Lerp(Theme.Colors.overlayHigh, t)
end

viewCtl.setCityView = function(view: string?)
	viewCtl.clearCityView()
	viewCtl.clearOverlay()
	viewCtl.clearTrafficOverlay()
	if not view then
		return
	end
	cityView = view
	refreshViewHighlights()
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
		LandValue = "Land value — blue low → amber mid → teal high",
		Status = "Building status — colors match problem indicators",
		Zoning = "Zoning — R/C/I overlay · empty lots brighter than built",
		Density = "Population density — blue low → orange high residential",
		Happiness = "Local happiness — land value, pollution & status vs city mood",
		Crime = "Local crime risk — police coverage lowers risk; abandoned/low value raises it",
		Fire = "Fire coverage — teal covered buildings, orange uncovered",
		Police = "Police coverage — teal covered, orange uncovered",
		Healthcare = "Healthcare coverage — teal covered, orange uncovered",
		Education = "Education coverage — teal covered, orange uncovered",
		Waste = "Waste collection coverage — teal covered, orange uncovered",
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
		local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
		local occupied: { [string]: boolean } = {}
		if buildings then
			for _, model in buildings:GetChildren() do
				if model:IsA("Model") then
					local bx = model:GetAttribute("GridX")
					local bz = model:GetAttribute("GridZ")
					if typeof(bx) == "number" and typeof(bz) == "number" then
						occupied[GridUtil.cellKey(bx, bz)] = true
					end
				end
			end
		end
		for _, zp in zones:GetChildren() do
			if zp:IsA("BasePart") then
				local zt = zp:GetAttribute("ZoneType")
				local gx = zp:GetAttribute("GridX")
				local gz = zp:GetAttribute("GridZ")
				if typeof(gx) == "number" and typeof(gz) == "number" then
					local built = occupied[GridUtil.cellKey(gx, gz)] == true
					local color = if zt == "Residential"
						then (if built then Theme.Colors.overlayResidential else Theme.Colors.zoneRes)
						elseif zt == "Commercial" then (if built
							then Theme.Colors.overlayCommercial
							else Theme.Colors.zoneCom)
						elseif zt == "Industrial" then (if built
							then Theme.Colors.overlayIndustrial
							else Theme.Colors.zoneInd)
						else Theme.Colors.textMuted
					local plate = Instance.new("Part")
					plate.Name = "ZOverlay"
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = color
					plate.Transparency = if built then 0.62 else 0.42
					plate.Size =
						Vector3.new(Config.GRID_SIZE * 0.9, if built then 0.16 else 0.24, Config.GRID_SIZE * 0.9)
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
		local baseRisk = if lastState and lastState.services then lastState.services.crimeRisk else 40
		local policeStations = {}
		local svcFolder = city:FindFirstChild(ServiceConfig.FOLDER_SERVICES)
		if svcFolder then
			for _, m in svcFolder:GetChildren() do
				if m:IsA("Model") then
					local kind = m:GetAttribute("CivicKind")
					local def = if typeof(kind) == "string" then ServiceConfig.CIVIC[kind] else nil
					local gx = m:GetAttribute("GridX")
					local gz = m:GetAttribute("GridZ")
					if def and def.category == "Police" and typeof(gx) == "number" and typeof(gz) == "number" then
						table.insert(policeStations, { x = gx, z = gz, r = def.radius })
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
						gx, gz = GridUtil.worldToGrid(model.PrimaryPart.Position)
					end
					local covered = false
					local nearest = 999
					for _, st in policeStations do
						local d = math.max(math.abs(st.x - gx), math.abs(st.z - gz))
						if d < nearest then
							nearest = d
						end
						if d <= st.r then
							covered = true
						end
					end
					local lv = model:GetAttribute("LandValue")
					local st = model:GetAttribute("Status")
					local zt = model:GetAttribute("ZoneType")
					local localRisk = baseRisk
					if covered then
						localRisk -= 28
					elseif nearest < 999 then
						localRisk -= math.clamp(18 - nearest, 0, 18)
					else
						localRisk += 8
					end
					if typeof(lv) == "number" then
						localRisk += (50 - lv) * 0.22
					end
					if st == "Abandoned" then
						localRisk += 22
					elseif st == "Vacant" then
						localRisk += 8
					end
					if zt == "Industrial" then
						localRisk += 6
					end
					local t = math.clamp(localRisk / 100, 0, 1)
					local plate = Instance.new("Part")
					plate.Name = "CrimeOverlay"
					plate.Anchored = true
					plate.CanCollide = false
					plate.CanQuery = false
					plate.CastShadow = false
					plate.Material = Enum.Material.Neon
					plate.Color = Theme.Colors.overlayHigh:Lerp(Theme.Colors.overlayAlert, t)
					plate.Transparency = 0.5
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
	local cityHappiness = if lastState then lastState.happiness else 55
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
				local localH = cityHappiness
				local lv = model:GetAttribute("LandValue")
				local ps = model:GetAttribute("PollutionScore")
				local st = model:GetAttribute("Status")
				if typeof(lv) == "number" then
					localH += (lv - 50) * 0.28
				end
				if typeof(ps) == "number" then
					localH -= ps * 22
				end
				if st == "Abandoned" then
					localH -= 30
				elseif st == "NoPower" or st == "NoWater" or st == "NoSewage" then
					localH -= 18
				elseif st == "Vacant" then
					localH -= 8
				end
				local t = math.clamp(localH / 100, 0, 1)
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

			local fill = 0.5
			if view == "Occupancy" then
				local occ = model:GetAttribute("Occupied")
				local cap = model:GetAttribute("Capacity")
				if typeof(occ) == "number" and typeof(cap) == "number" and cap > 0 then
					fill = math.clamp(occ / cap, 0, 1)
				end
			elseif view == "LandValue" then
				local lv = model:GetAttribute("LandValue")
				if typeof(lv) == "number" then
					fill = math.clamp(lv / 100, 0, 1)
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
			plate.Transparency = math.clamp(0.62 - fill * 0.28, 0.28, 0.7)
			plate.Size = Vector3.new(Config.GRID_SIZE * 0.85, 0.16 + fill * 0.22, Config.GRID_SIZE * 0.85)
			plate.Position = GridUtil.gridToWorld(cx, cz, Config.MAP_HEIGHT + 0.58)
			plate.Parent = cityViewFolder
		end
	end
end

viewCtl.setTrafficOverlay = function(enabled: boolean)
	if trafficOverlayFolder then
		trafficOverlayFolder:ClearAllChildren()
	end
	if not enabled then
		trafficOverlayOn = false
		return
	end
	viewCtl.clearOverlay()
	viewCtl.clearCityView()
	trafficOverlayOn = true
	refreshViewHighlights()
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

	-- Prefer flow ratio (avgSpeed/speedLimit) when available; fall back to congestion %
	local cells = if lastState then lastState.congestionOverlay else nil
	if cells and #cells > 0 then
		for _, cell in cells do
			local cong = math.clamp(cell.congestion, 0, 100)
			local limit = cell.speedLimit
			local avg = cell.avgSpeed
			local flow = if typeof(limit) == "number"
					and limit > 0
					and typeof(avg) == "number"
				then math.clamp(avg / limit, 0, 1.2)
				else nil
			if flow == nil and cong < 8 then
				continue
			end
			if flow ~= nil and flow > 0.88 and cong < 12 then
				continue
			end
			local color: Color3
			if flow ~= nil then
				color = if flow >= 0.72
					then TrafficConfig.CONGESTION_LOW
					elseif flow >= 0.42 then TrafficConfig.CONGESTION_MED
					else TrafficConfig.CONGESTION_HIGH
			else
				color = if cong < 40
					then TrafficConfig.CONGESTION_LOW
					elseif cong < 70 then TrafficConfig.CONGESTION_MED
					else TrafficConfig.CONGESTION_HIGH
			end
			local plate = Instance.new("Part")
			plate.Name = "TOverlay"
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CastShadow = false
			plate.Material = Enum.Material.Neon
			plate.Color = color
			local alphaBoost = if flow ~= nil then math.clamp(1 - flow, 0, 1) * 0.12 else 0
			plate.Transparency = math.clamp(TrafficConfig.OVERLAY_TRANSPARENCY - alphaBoost, 0.25, 0.75)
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
	if districtDashboard then
		districtDashboard.close()
	end
	if cityEconomyPanel then
		cityEconomyPanel.close()
	end
	if infoViewsDrawer then
		infoViewsDrawer.setVisible(false)
	end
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
		title.Position = UDim2.fromOffset(8, 4)
		title.BackgroundTransparency = 1
		title.Font = Theme.Font.bold
		title.TextSize = Theme.TextSize.sm
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = sevColor
		title.Text = string.format("[%s] %s", entry.category, entry.title)
		title.Parent = row
		local body = Instance.new("TextLabel")
		body.Size = UDim2.new(1, -90, 0, 44)
		body.Position = UDim2.fromOffset(8, 22)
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
			t.Position = UDim2.fromOffset(8, 4)
			t.BackgroundTransparency = 1
			t.Font = Theme.Font.mono
			t.TextSize = Theme.TextSize.caption
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextYAlignment = Enum.TextYAlignment.Top
			t.TextWrapped = true
			t.TextColor3 = Theme.Colors.textSecondary
			t.Text = string.format(
				"%s %s\n%s · %s · %s",
				if g.claimed then "[DONE]" elseif g.complete then "[CLAIM]" else "[ ]",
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

local function pushSettingsToServer(silent: boolean?)
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.SetPlayerSettings:InvokeServer(localSettings)
		end)
		if ok and result and result.ok and result.settings then
			applyPlayerSettings(result.settings)
			if not silent then
				Notify.push("Settings saved", "success")
			end
		elseif ok and result and result.message then
			if not silent then
				Notify.push(result.message, "warning")
			end
			-- Still apply locally for guests
			applyPlayerSettings(localSettings)
		else
			applyPlayerSettings(localSettings)
		end
	end)
end

quickHud.refreshQuickSave = function()
	local state = SaveUiRules.quickSaveState(quickHud.lastSaveStatus, quickHud.manualSaveInFlight)
	if saveLabel then
		saveLabel.Text = state.statusText
		saveLabel.TextColor3 = if state.tone == "danger"
			then Theme.Colors.danger
			elseif state.tone == "primary" then Theme.Colors.accent
			else Theme.Colors.textDim
	end
	local btn = quickHud.quickSaveButton
	if btn then
		btn.Visible = state.visible
		btn.Text = state.label
		if state.tone == "primary" then
			btn.BackgroundColor3 = Theme.Colors.accentPrimary
			btn.TextColor3 = Color3.new(1, 1, 1)
		elseif state.tone == "danger" then
			btn.BackgroundColor3 = Theme.Colors.danger
			btn.TextColor3 = Color3.new(1, 1, 1)
		else
			btn.BackgroundColor3 = Theme.Colors.surfaceRaised
			btn.TextColor3 = Theme.Colors.textPrimary
		end
		Components.setEnabled(btn, state.visible and state.enabled)
	end
	local showQuick = state.visible
	if quickHud.topContent then
		quickHud.topContent.Size = UDim2.new(1, if showQuick then -182 else -108, 1, 0)
	end
	if quickHud.compactTop then
		quickHud.compactTop.Size = UDim2.new(1, if showQuick then -168 else -94, 1, 0)
	end
end

local function applySaveStatus(status: Types.SaveStatusSnapshot)
	quickHud.lastSaveStatus = status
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
	if quickHud.refreshQuickSave then
		quickHud.refreshQuickSave()
	end
	if status.settings then
		local resolvedSettings = table.clone(status.settings)
		local isNewCity = status.ready and status.isOwner and status.message == "New city created"
		local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		local initialQuality, shouldPersist =
			FirstCityRules.resolveInitialVisualQuality(resolvedSettings.visualQuality, isMobile, isNewCity)
		resolvedSettings.visualQuality = initialQuality
		applyPlayerSettings(resolvedSettings)
		if status.ready and status.isOwner and not mobileQualityChecked then
			mobileQualityChecked = true
			if shouldPersist then
				pushSettingsToServer(true)
			end
		end
	end
end

local function toggleBudget()
	if cityEconomyPanel then
		local open = not cityEconomyPanel.isOpen()
		closePanels()
		if open then
			cityEconomyPanel.open("Taxation")
			if lastState then
				cityEconomyPanel.update(lastState)
			end
		end
		return
	end
	local open = not budgetOpen
	closePanels()
	budgetOpen = open
	budgetPanel.Visible = open
	if open and lastState then
		refreshBudgetText(lastState)
	end
end

local function toggleEconomy()
	if cityEconomyPanel then
		local open = not cityEconomyPanel.isOpen()
		closePanels()
		if open then
			cityEconomyPanel.open("Overview")
			if lastState then
				cityEconomyPanel.update(lastState)
			end
		end
		return
	end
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

	local cPanel = panel(
		gui,
		"CelebrationBanner",
		UDim2.fromOffset(380, 74),
		UDim2.new(0.5, 0, 0, Theme.Layout.topBarHeight + 16),
		true
	)
	cPanel.AnchorPoint = Vector2.new(0.5, 0)
	cPanel.ZIndex = 45
	cPanel.Visible = false
	cPanel.ClipsDescendants = true
	Theme.applyPadding(cPanel, Theme.Space.sm)
	local cStripe = Instance.new("Frame")
	cStripe.Position = UDim2.fromOffset(-Theme.Space.sm, -Theme.Space.sm)
	cStripe.Size = UDim2.new(1, Theme.Space.sm * 2, 0, 3)
	cStripe.BackgroundColor3 = Theme.Colors.warning
	cStripe.BorderSizePixel = 0
	cStripe.ZIndex = 46
	cStripe.Parent = cPanel
	local cKicker = label(cPanel, "Kicker", "MILESTONE UNLOCKED", UDim2.new(1, -96, 0, 14), UDim2.fromOffset(0, 2))
	cKicker.Font = Theme.Font.bold
	cKicker.TextSize = Theme.TextSize.caption
	cKicker.TextColor3 = Theme.Colors.warning
	cKicker.ZIndex = 46
	local cTitle = label(cPanel, "Title", "", UDim2.new(1, -96, 0, 22), UDim2.fromOffset(0, 16))
	cTitle.Font = Theme.Font.bold
	cTitle.TextSize = Theme.TextSize.md
	cTitle.TextTruncate = Enum.TextTruncate.AtEnd
	cTitle.ZIndex = 46
	local cDesc = label(cPanel, "Desc", "", UDim2.new(1, -96, 0, 18), UDim2.fromOffset(0, 38))
	cDesc.TextSize = Theme.TextSize.caption
	cDesc.TextColor3 = Theme.Colors.textSecondary
	cDesc.TextTruncate = Enum.TextTruncate.AtEnd
	cDesc.ZIndex = 46
	local cReward = label(cPanel, "Reward", "", UDim2.fromOffset(88, 32), UDim2.new(1, -88, 0.5, -16))
	cReward.Font = Theme.Font.bold
	cReward.TextSize = Theme.TextSize.md
	cReward.TextXAlignment = Enum.TextXAlignment.Right
	cReward.TextColor3 = Theme.Colors.success
	cReward.ZIndex = 46
	celebrationPanel = cPanel
	celebrationStripe = cStripe
	celebrationKicker = cKicker
	celebrationTitle = cTitle
	celebrationDesc = cDesc
	celebrationReward = cReward

	------------------------------------------------------------------
	-- Phase 15 slim top information bar
	------------------------------------------------------------------
	local top = panel(gui, "TopBar", UDim2.new(1, -24, 0, Theme.Layout.topBarHeight), UDim2.fromOffset(12, 8), true)
	top.ClipsDescendants = true
	local topContent = Instance.new("ScrollingFrame")
	topContent.Name = "Contents"
	topContent.Position = UDim2.fromOffset(Theme.Space.sm, 0)
	topContent.Size = UDim2.new(1, -108, 1, 0)
	topContent.BackgroundTransparency = 1
	topContent.BorderSizePixel = 0
	topContent.ScrollBarThickness = 3
	topContent.ScrollBarImageColor3 = Theme.Colors.textMuted
	topContent.ScrollingDirection = Enum.ScrollingDirection.X
	topContent.AutomaticCanvasSize = Enum.AutomaticSize.X
	topContent.CanvasSize = UDim2.fromScale(0, 1)
	topContent.Parent = top
	local topLayout = Instance.new("UIListLayout")
	topLayout.FillDirection = Enum.FillDirection.Horizontal
	topLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	topLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	topLayout.Padding = UDim.new(0, Theme.Space.sm)
	topLayout.SortOrder = Enum.SortOrder.LayoutOrder
	topLayout.Parent = topContent
	quickHud.topContent = topContent

	local function topSeg(name: string, order: number): Frame
		local seg = Components.segment(topContent, name, 48)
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
	local identityHit = Instance.new("TextButton")
	identityHit.Name = "QuickSaveIdentity"
	identityHit.Size = UDim2.fromScale(1, 1)
	identityHit.BackgroundTransparency = 1
	identityHit.Text = ""
	identityHit.Parent = citySeg
	identityHit.Activated:Connect(function()
		if quickHud.triggerManualSave then
			quickHud.triggerManualSave()
		end
	end)

	local moneySeg = topSeg("Money", 3)
	moneyLabel, netLabel =
		readout(moneySeg, "Treasury", "In — · Out —", FormatUtil.money(Config.STARTING_MONEY), 104)
	moneyLabel.Font = Theme.Font.bold
	moneyLabel.TextSize = Theme.TextSize.md
	moneyLabel.TextColor3 = Theme.Colors.success
	local moneyHit = Instance.new("TextButton")
	moneyHit.Name = "OpenEconomy"
	moneyHit.Size = UDim2.fromScale(1, 1)
	moneyHit.BackgroundTransparency = 1
	moneyHit.Text = ""
	moneyHit.Parent = moneySeg
	moneyHit.Activated:Connect(toggleEconomy)

	local demoSeg = topSeg("Demo", 5)
	popLabel = readout(demoSeg, "People", "Population", "0", 82)
	happyLabel = readout(demoSeg, "Happiness", "Happiness", "55%", 72)
	local happinessCell = happyLabel.Parent
	if happinessCell and happinessCell:IsA("GuiObject") then
		local track = Instance.new("Frame")
		track.Name = "HappyTrack"
		track.AnchorPoint = Vector2.new(0, 1)
		track.Position = UDim2.new(0, 0, 1, -2)
		track.Size = UDim2.new(1, 0, 0, 4)
		track.BackgroundColor3 = Theme.Colors.bg
		track.BorderSizePixel = 0
		track.ZIndex = 3
		Theme.applyCorner(track, 2)
		track.Parent = happinessCell
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0.55, 1)
		fill.BackgroundColor3 = Theme.Colors.success
		fill.BorderSizePixel = 0
		Theme.applyCorner(fill, 2)
		fill.Parent = track
		happinessFill = fill
	end
	local demoHit = Instance.new("TextButton")
	demoHit.Name = "OpenHappyEconomy"
	demoHit.Size = UDim2.fromScale(1, 1)
	demoHit.BackgroundTransparency = 1
	demoHit.Text = ""
	demoHit.ZIndex = 4
	demoHit.Parent = demoSeg
	demoHit.Activated:Connect(function()
		if cityEconomyPanel then
			closePanels()
			cityEconomyPanel.open("Overview")
			if lastState then
				cityEconomyPanel.update(lastState)
			end
		end
	end)

	local timeSeg = topSeg("Time", 7)
	dayLabel, envLabel = readout(timeSeg, "Calendar", "Spring · 15°C · Clear", "Day 1", 150)

	local compactTop = Instance.new("Frame")
	compactTop.Name = "CompactMetrics"
	compactTop.BackgroundTransparency = 1
	compactTop.Position = UDim2.fromOffset(Theme.Space.sm, 0)
	compactTop.Size = UDim2.new(1, -94, 1, 0)
	compactTop.Visible = false
	compactTop.Parent = top
	quickHud.compactTop = compactTop
	local function compactMetric(
		name: string,
		caption: string,
		value: string,
		start: number,
		fraction: number
	): TextLabel
		local cell = Instance.new("Frame")
		cell.Name = name
		cell.BackgroundTransparency = 1
		cell.Position = UDim2.new(start, 0, 0.5, -22)
		cell.Size = UDim2.new(fraction, -3, 0, 44)
		cell.Parent = compactTop
		local main = label(cell, "Value", value, UDim2.new(1, 0, 0, 22), UDim2.fromOffset(0, 19))
		main.Font = Theme.Font.bold
		main.TextSize = Theme.TextSize.sm
		main.TextTruncate = Enum.TextTruncate.AtEnd
		local detail = label(cell, "Caption", caption, UDim2.new(1, 0, 0, 17), UDim2.fromOffset(0, 2))
		detail.TextColor3 = Theme.Colors.textSecondary
		detail.TextSize = Theme.TextSize.caption
		return main
	end
	quickHud.compactMoneyLabel =
		compactMetric("Treasury", "Treasury", "$" .. FormatUtil.compact(Config.STARTING_MONEY), 0, 0.28)
	quickHud.compactPopulationLabel = compactMetric("Population", "Residents", "0", 0.28, 0.22)
	quickHud.compactHappinessLabel = compactMetric("Happiness", "Happy", "55%", 0.50, 0.18)
	quickHud.compactTimeLabel = compactMetric("Simulation", "Time", "Day 1 · 1×", 0.68, 0.32)

	local evBanner = Instance.new("TextLabel")
	evBanner.Name = "ActiveEventBanner"
	evBanner.AnchorPoint = Vector2.new(0.5, 0)
	evBanner.Position = UDim2.new(0.5, 0, 0, Theme.Layout.topBarHeight + 8)
	evBanner.Size = UDim2.fromOffset(300, 28)
	evBanner.BackgroundColor3 = Theme.Colors.warning
	evBanner.BackgroundTransparency = 0.12
	evBanner.TextColor3 = Theme.Colors.bg
	evBanner.Font = Theme.Font.bold
	evBanner.TextSize = Theme.TextSize.xs
	evBanner.Text = ""
	evBanner.Visible = false
	evBanner.BorderSizePixel = 0
	Theme.applyCorner(evBanner, Theme.Radius.sm)
	Theme.applyStroke(evBanner, Theme.Colors.strokeStrong, 1)
	evBanner.Parent = gui
	activeEventBanner = evBanner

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

	quickHud.triggerManualSave = function()
		local okSave, reason = SaveUiRules.canManualSave(
			isCityOwner,
			quickHud.manualSaveInFlight,
			os.clock(),
			quickHud.lastManualSaveSuccessAt,
			5
		)
		if not okSave then
			Notify.push(reason or "Cannot save right now", if not isCityOwner then "warning" else "info")
			return
		end
		quickHud.manualSaveInFlight = true
		if quickHud.refreshQuickSave then
			quickHud.refreshQuickSave()
		end
		task.spawn(function()
			local callOk, result = pcall(function()
				return remotes.RequestManualSave:InvokeServer()
			end)
			if callOk and typeof(result) == "table" and result.status then
				applySaveStatus(result.status)
			end
			if callOk and typeof(result) == "table" and result.ok == true then
				quickHud.lastManualSaveSuccessAt = os.clock()
				Notify.push("City saved!", "success")
			else
				Notify.push(
					if typeof(result) == "table" and result.message
						then result.message
						else "Could not save city right now",
					"error"
				)
			end
			quickHud.manualSaveInFlight = false
			if quickHud.refreshQuickSave then
				quickHud.refreshQuickSave()
			end
		end)
	end

	local quickBtn = Components.button(top, "QuickSave", "Save", UDim2.fromOffset(70, 44))
	quickHud.quickSaveButton = quickBtn
	quickBtn.AnchorPoint = Vector2.new(1, 0.5)
	quickBtn.Position = UDim2.new(1, -96, 0.5, 0)
	quickBtn.TextSize = Theme.TextSize.caption
	quickBtn.Visible = false
	quickBtn.Activated:Connect(function()
		if quickHud.triggerManualSave then
			quickHud.triggerManualSave()
		end
	end)
	if quickHud.refreshQuickSave then
		quickHud.refreshQuickSave()
	end

	local menuButton = Components.button(top, "CityMenu", "City menu", UDim2.fromOffset(84, 44), "primary")
	menuButton.AnchorPoint = Vector2.new(1, 0.5)
	menuButton.Position = UDim2.new(1, -8, 0.5, 0)
	local menu = panel(gui, "CityMenu", UDim2.fromOffset(368, 512), UDim2.new(1, -380, 0, 80), true)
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
		if menu.Visible then
			closePanels()
			hideInspect()
			if viewsToolbar then
				viewsToolbar.Visible = false
			end
			if constructionDock then
				constructionDock.closeContext()
			end
		end
	end)
	local menuScroll = Components.scrollArea(menu, "Options", UDim2.new(1, 0, 1, -52))
	menuScroll.Position = UDim2.fromOffset(0, 52)
	local menuLayout = Instance.new("UIListLayout")
	menuLayout.SortOrder = Enum.SortOrder.LayoutOrder
	menuLayout.Padding = UDim.new(0, Theme.Space.sm)
	menuLayout.Parent = menuScroll

	local function menuHeading(caption: string, order: number)
		local heading = label(menuScroll, caption, caption, UDim2.new(1, -8, 0, 24))
		heading.Font = Theme.Font.bold
		heading.TextSize = Theme.TextSize.sm
		heading.LayoutOrder = order
	end
	menuHeading("Play mode", 0)
	menuHeading("City management", 2)
	local mgmt = Instance.new("Frame")
	mgmt.Name = "Management"
	mgmt.BackgroundTransparency = 1
	mgmt.LayoutOrder = 3
	mgmt.Parent = menuScroll
	local menuGrid = Instance.new("UIGridLayout")
	menuGrid.CellSize = UDim2.new(1 / 3, -5, 0, 44)
	menuGrid.CellPadding = UDim2.fromOffset(6, 6)
	menuGrid.FillDirectionMaxCells = 3
	menuGrid.SortOrder = Enum.SortOrder.LayoutOrder
	menuGrid.Parent = mgmt
	menuGrid:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		mgmt.Size = UDim2.new(1, -8, 0, menuGrid.AbsoluteContentSize.Y)
	end)
	mgmt.Size = UDim2.new(1, -8, 0, 0)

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
	mgmtBtn("Stats", "City stats", toggleStats)
	mgmtBtn("Charts", "Charts", toggleAnalytics)
	mgmtBtn("Infra", "Utilities", function()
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
		if infoViewsDrawer then
			local open = not infoViewsDrawer.isVisible()
			closePanels()
			infoViewsDrawer.setVisible(open)
		elseif viewsToolbar then
			viewsToolbar.Visible = not viewsToolbar.Visible
		end
	end, Theme.Colors.info)
	openMilestonesPanel = function()
		if cityEconomyPanel then
			local open = not cityEconomyPanel.isOpen()
			closePanels()
			if open then
				cityEconomyPanel.open("Progression")
				if lastState then
					cityEconomyPanel.update(lastState)
				end
			end
			return
		end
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
								if m.unlocked then "[DONE]" else "[ ]",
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
	end
	mgmtBtn("Miles", "Goals", function()
		if openMilestonesPanel then
			openMilestonesPanel()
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

	mgmtBtn("Settings", "Settings", function()
		local open = not settingsOpen
		closePanels()
		settingsOpen = open
		settingsPanel.Visible = open
	end)
	mgmtBtn("Help", "Help", toggleHelp)
	mgmtBtn("SaveCity", "Save city", function()
		if quickHud.triggerManualSave then
			quickHud.triggerManualSave()
		end
	end, Theme.Colors.success)
	if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
		local returningToLobby = false
		local returnErrorConnection = player:GetAttributeChangedSignal("CityLobbyReturnError"):Connect(function()
			local message = player:GetAttribute("CityLobbyReturnError")
			if typeof(message) == "string" then
				Notify.push(message, "warning")
			end
		end)
		gui.Destroying:Once(function()
			returnErrorConnection:Disconnect()
		end)
		mgmtBtn("Lobby", "Save & Lobby", function()
			if returningToLobby then
				Notify.push("Already saving and returning to lobby…", "info")
				return
			end
			returningToLobby = true
			Notify.push("Saving city and returning to Grand Plaza lobby…", "info")
			task.spawn(function()
				local ok, res = pcall(function()
					return remotes.ReturnToLobby:InvokeServer()
				end)
				if ok and typeof(res) == "table" and res.ok == true then
					Notify.push(res.message or "City saved! Returning to Grand Plaza lobby…", "success")
				elseif ok and typeof(res) == "table" and res.saved == true then
					Notify.push(res.message or "City saved, but could not return to lobby right now.", "info")
				else
					Notify.push(
						if typeof(res) == "table" and res.message
							then res.message
							else "Could not save or return to lobby",
						"warning"
					)
				end
				returningToLobby = false
			end)
		end, Theme.Colors.accentPrimary)
	end

	------------------------------------------------------------------
	-- Bottom-Left Vertical R / C / I Demand + City Rank
	------------------------------------------------------------------
	local dPanel = panel(
		gui,
		"DemandPanel",
		UDim2.fromOffset(216, 136),
		UDim2.new(0, Theme.Layout.sidePad, 1, -Theme.Space.lg),
		true
	)
	dPanel.AnchorPoint = Vector2.new(0, 1)
	demandPanel = dPanel
	Theme.applyPadding(dPanel, Theme.Space.sm)
	local demandTitle = label(dPanel, "Title", "RCI Demand", UDim2.new(1, -76, 0, 24))
	demandTitle.Font = Theme.Font.bold
	demandTitle.TextSize = Theme.TextSize.sm
	local whyButton = Components.button(dPanel, "WhyGrowthButton", "Factors", UDim2.fromOffset(72, 26))
	whyButton.Position = UDim2.new(1, -72, 0, 0)
	whyButton.TextSize = 11

	local function makeDemandCol(key: string, shortLbl: string, xOffset: number, color: Color3)
		local col = Instance.new("Frame")
		col.Name = key .. "Col"
		col.Position = UDim2.fromOffset(xOffset, 30)
		col.Size = UDim2.fromOffset(58, 72)
		col.BackgroundTransparency = 1
		col.Parent = dPanel

		local track = Instance.new("Frame")
		track.Name = key .. "Track"
		track.Position = UDim2.fromOffset(18, 0)
		track.Size = UDim2.fromOffset(22, 46)
		track.BackgroundColor3 = Theme.Colors.bg
		track.BorderSizePixel = 0
		Theme.applyCorner(track, 4)
		track.Parent = col

		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.AnchorPoint = Vector2.new(0, 1)
		fill.Position = UDim2.fromScale(0, 1)
		fill.Size = UDim2.fromScale(1, 0)
		fill.BackgroundColor3 = color
		fill.BorderSizePixel = 0
		Theme.applyCorner(fill, 4)
		fill.Parent = track
		demandUI.bars[key] = fill

		local tag = label(col, key .. "T", shortLbl, UDim2.fromOffset(58, 12), UDim2.fromOffset(0, 48))
		tag.Font = Theme.Font.bold
		tag.TextSize = 11
		tag.TextXAlignment = Enum.TextXAlignment.Center
		tag.TextColor3 = color

		local val = label(col, key .. "V", "—", UDim2.fromOffset(40, 12), UDim2.fromOffset(0, 59))
		val.Font = Theme.Font.mono
		val.TextSize = 10
		val.TextXAlignment = Enum.TextXAlignment.Right
		demandUI.values[key] = val

		local trend = label(col, key .. "Trend", "·", UDim2.fromOffset(16, 12), UDim2.fromOffset(40, 59))
		trend.Font = Theme.Font.bold
		trend.TextSize = 10
		trend.TextXAlignment = Enum.TextXAlignment.Left
		trend.TextColor3 = Theme.Colors.textMuted
		demandUI.trends[key] = trend
	end
	makeDemandCol("R", "RES", 4, Theme.Colors.zoneRes)
	makeDemandCol("C", "COM", 70, Theme.Colors.zoneCom)
	makeDemandCol("I", "IND", 136, Theme.Colors.zoneInd)
	demandUI.summary = label(
		dPanel,
		"FactorSummary",
		"Zone beside roads to spark growth",
		UDim2.new(1, 0, 0, 14),
		UDim2.fromOffset(0, 105)
	)
	demandUI.summary.TextSize = 10
	demandUI.summary.TextColor3 = Theme.Colors.textSecondary
	demandUI.summary.TextTruncate = Enum.TextTruncate.AtEnd

	------------------------------------------------------------------
	-- City Level / XP card (bottom-left above RCI Demand)
	------------------------------------------------------------------
	local lvlPanel =
		panel(gui, "CityLevelPanel", UDim2.fromOffset(216, 54), UDim2.new(0, Theme.Layout.sidePad, 1, -162), true)
	lvlPanel.AnchorPoint = Vector2.new(0, 1)
	Theme.applyPadding(lvlPanel, Theme.Space.sm)
	cityLevelUI.panel = lvlPanel
	local lvlTitle = label(lvlPanel, "Rank", "Lv.1 · Tiny Village", UDim2.new(1, -78, 0, 18), UDim2.fromOffset(0, 0))
	lvlTitle.Font = Theme.Font.bold
	lvlTitle.TextSize = Theme.TextSize.xs
	lvlTitle.TextTruncate = Enum.TextTruncate.AtEnd
	cityLevelUI.title = lvlTitle
	local lvlXp = label(lvlPanel, "Xp", "0 / 120 XP", UDim2.fromOffset(76, 18), UDim2.new(1, -76, 0, 0))
	lvlXp.Font = Theme.Font.mono
	lvlXp.TextSize = 10
	lvlXp.TextXAlignment = Enum.TextXAlignment.Right
	lvlXp.TextColor3 = Theme.Colors.textSecondary
	cityLevelUI.xpLabel = lvlXp
	local xpTrack = Instance.new("Frame")
	xpTrack.Name = "XpTrack"
	xpTrack.Position = UDim2.fromOffset(0, 22)
	xpTrack.Size = UDim2.new(1, 0, 0, 7)
	xpTrack.BackgroundColor3 = Theme.Colors.bg
	xpTrack.BorderSizePixel = 0
	Theme.applyCorner(xpTrack, 3)
	xpTrack.Parent = lvlPanel
	local xpFill = Instance.new("Frame")
	xpFill.Name = "Fill"
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Theme.Colors.accentPrimary
	xpFill.BorderSizePixel = 0
	Theme.applyCorner(xpFill, 3)
	xpFill.Parent = xpTrack
	cityLevelUI.fill = xpFill
	local lvlHit = Instance.new("TextButton")
	lvlHit.Name = "OpenProgression"
	lvlHit.Size = UDim2.fromScale(1, 1)
	lvlHit.BackgroundTransparency = 1
	lvlHit.Text = ""
	lvlHit.Parent = lvlPanel
	lvlHit.Activated:Connect(function()
		if openMilestonesPanel then
			openMilestonesPanel()
		end
	end)

	-- Top-left Info Views trigger pill + modular drawer + unified Economy window
	local ivQuick = Components.button(gui, "InfoViewsQuick", "Info Views (I)", UDim2.fromOffset(148, 44))
	ivQuick.Position = UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + 10)
	ivQuick.TextSize = Theme.TextSize.xs
	infoViewsButton = ivQuick

	cityEconomyPanel = CityEconomyPanel.mount(gui, remotes, {
		onInspectIssue = function(service, x, z, connected)
			closePanels()
			viewCtl.clearTrafficOverlay()
			viewCtl.clearOverlay()
			viewCtl.setCityView(nil)
			if service == "Road" then
				Notify.push("Restore a street along the edge of this lot.", "warning")
			else
				viewCtl.setOverlay(service :: Types.UtilityNetworkKind)
				local tip = if connected
					then "Check supply and capacity on this section."
					else "Connect this building to the network."
				Notify.push(service .. " · " .. tip, "warning")
			end
			CameraController.focusOn(GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT))
			PlacementController.inspectAt(x, z)
		end,
		onNotify = function(msg, kind)
			Notify.push(msg, kind)
		end,
		onSound = function(ok)
			if ok then
				Feedback.success()
			else
				Feedback.fail()
			end
		end,
		onRequestMilestones = function()
			task.spawn(function()
				local ok, list = pcall(function()
					return remotes.RequestMilestones:InvokeServer()
				end)
				if ok and list and cityEconomyPanel then
					cityEconomyPanel.setMilestones(list)
				end
			end)
		end,
	})

	infoViewsDrawer = InfoViewsDrawer.mount(gui, {
		onSelectView = function(viewId)
			if not viewId then
				viewCtl.clearOverlay()
				viewCtl.clearTrafficOverlay()
				viewCtl.setCityView(nil)
			elseif viewId == "Power" or viewId == "Water" or viewId == "Sewage" then
				viewCtl.setOverlay(viewId :: Types.UtilityNetworkKind)
			elseif viewId == "Traffic" then
				viewCtl.setTrafficOverlay(true)
			else
				viewCtl.setCityView(viewId)
			end
			if infoViewsDrawer and lastState then
				infoViewsDrawer.update(lastState)
			end
		end,
	})
	ivQuick.Activated:Connect(function()
		if infoViewsDrawer then
			local open = not infoViewsDrawer.isVisible()
			closePanels()
			infoViewsDrawer.setVisible(open)
			if open and lastState then
				infoViewsDrawer.update(lastState)
			end
		end
	end)

	------------------------------------------------------------------
	-- CityPulse collapsible live citizen social feed (bottom-right)
	------------------------------------------------------------------
	local pPanel =
		panel(gui, "CityPulsePanel", UDim2.fromOffset(248, 66), UDim2.new(1, -Theme.Layout.sidePad, 1, -86), true)
	pPanel.AnchorPoint = Vector2.new(1, 1)
	pPanel.ClipsDescendants = true
	Theme.applyPadding(pPanel, Theme.Space.sm)
	pulsePanel = pPanel
	local pTitle = label(pPanel, "Title", "CityPulse", UDim2.new(1, -50, 0, 18), UDim2.fromOffset(0, 2))
	pTitle.Font = Theme.Font.bold
	pTitle.TextSize = Theme.TextSize.xs
	pTitle.TextColor3 = Theme.Colors.accent
	local pToggle = Components.button(pPanel, "Toggle", "+", UDim2.fromOffset(44, 44))
	pToggle.Position = UDim2.new(1, -44, 0, -4)
	local pSummary = label(
		pPanel,
		"Summary",
		"@mayor_desk #NewCity: Zone homes beside roads to welcome citizens!",
		UDim2.new(1, -50, 0, 30),
		UDim2.fromOffset(0, 20)
	)
	pSummary.TextSize = 10
	pSummary.TextWrapped = true
	pSummary.TextTruncate = Enum.TextTruncate.AtEnd
	pSummary.TextColor3 = Theme.Colors.textSecondary
	pulseSummaryLabel = pSummary
	local pPosts = Instance.new("Frame")
	pPosts.Name = "Posts"
	pPosts.Position = UDim2.fromOffset(0, 46)
	pPosts.Size = UDim2.new(1, 0, 1, -48)
	pPosts.BackgroundTransparency = 1
	pPosts.Visible = false
	pPosts.Parent = pPanel
	local pLayout = Instance.new("UIListLayout")
	pLayout.Padding = UDim.new(0, 4)
	pLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pLayout.Parent = pPosts
	pulsePostsContainer = pPosts
	pToggle.Activated:Connect(function()
		pulseExpanded = not pulseExpanded
		pToggle.Text = if pulseExpanded then "-" else "+"
		pSummary.Visible = not pulseExpanded
		pPosts.Visible = pulseExpanded
		pPanel.Size = UDim2.fromOffset(248, if pulseExpanded then 212 else 66)
	end)

	growthDetailsPanel = panel(
		gui,
		"WhyGrowthPanel",
		UDim2.fromOffset(340, 270),
		UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + 16),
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
		UDim2.new(1, -20, 0, 56),
		UDim2.fromOffset(10, 34)
	)
	growthAdvisorLabel.TextWrapped = true
	growthAdvisorLabel.TextYAlignment = Enum.TextYAlignment.Top
	growthAdvisorLabel.TextSize = Theme.TextSize.sm
	growthAdvisorLabel.TextColor3 = Theme.Colors.accent
	local growthScroll = Components.scrollArea(growthDetailsPanel, "GrowthDetails", UDim2.new(1, -20, 1, -150))
	growthScroll.Position = UDim2.fromOffset(10, 94)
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
	modes.LayoutOrder = 1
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
		label(gui, "CostHint", "", UDim2.fromOffset(0, 24), UDim2.new(0.5, 0, 0, Theme.Layout.topBarHeight + 10))
	costHintLabel.AnchorPoint = Vector2.new(0.5, 0)
	costHintLabel.AutomaticSize = Enum.AutomaticSize.X
	costHintLabel.BackgroundColor3 = Theme.Colors.bgElevated
	costHintLabel.BackgroundTransparency = 0.22
	costHintLabel.TextXAlignment = Enum.TextXAlignment.Center
	costHintLabel.TextSize = Theme.TextSize.sm
	costHintLabel.Visible = false
	Theme.applyCorner(costHintLabel, Theme.Radius.sm)
	local costPad = Instance.new("UIPadding")
	costPad.PaddingLeft = UDim.new(0, 10)
	costPad.PaddingRight = UDim.new(0, 10)
	costPad.Parent = costHintLabel

	-- Cursor-cell readout while an info overlay is active (CS2-style tooltip feel)
	local overlayHover = label(gui, "OverlayHover", "", UDim2.fromOffset(0, 22), UDim2.fromOffset(0, 0))
	overlayHover.AnchorPoint = Vector2.new(0, 1)
	overlayHover.AutomaticSize = Enum.AutomaticSize.X
	overlayHover.BackgroundColor3 = Theme.Colors.bgElevated
	overlayHover.BackgroundTransparency = 0.12
	overlayHover.TextSize = Theme.TextSize.xs
	overlayHover.TextColor3 = Theme.Colors.text
	overlayHover.Visible = false
	overlayHover.ZIndex = 25
	Theme.applyCorner(overlayHover, Theme.Radius.sm)
	Theme.applyPadding(overlayHover, 6)
	local lastHoverKey = ""
	local hoverAccum = 0
	RunService.RenderStepped:Connect(function(dt)
		if not cityView and not overlayKind and not trafficOverlayOn then
			if overlayHover.Visible then
				overlayHover.Visible = false
			end
			return
		end
		hoverAccum += dt
		if hoverAccum < 0.12 then
			return
		end
		hoverAccum = 0
		local hx, hz = PlacementController.getHoverCell()
		local key = string.format("%s:%d:%d", tostring(cityView or overlayKind or "Traffic"), hx, hz)
		local mouse = UserInputService:GetMouseLocation()
		overlayHover.Position = UDim2.fromOffset(mouse.X + 14, mouse.Y - 8)
		if key == lastHoverKey and overlayHover.Visible then
			return
		end
		lastHoverKey = key
		local text = string.format("(%d, %d)", hx, hz)
		local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
		local buildings = city and city:FindFirstChild(Config.FOLDER_BUILDINGS)
		if buildings and cityView then
			for _, model in buildings:GetChildren() do
				if model:GetAttribute("GridX") == hx and model:GetAttribute("GridZ") == hz then
					local name = model:GetAttribute("DisplayName") or model.Name
					local status = model:GetAttribute("Status")
					local lv = model:GetAttribute("LandValue")
					local occ = model:GetAttribute("Occupied")
					local cap = model:GetAttribute("Capacity")
					if cityView == "LandValue" and typeof(lv) == "number" then
						text = string.format("%s · Land %d", tostring(name), lv)
					elseif cityView == "Occupancy" and typeof(occ) == "number" and typeof(cap) == "number" then
						text = string.format("%s · %d/%d", tostring(name), occ, cap)
					elseif cityView == "Status" and status then
						text = string.format("%s · %s", tostring(name), tostring(status))
					else
						text = tostring(name)
					end
					break
				end
			end
		elseif overlayKind then
			text = string.format("%s · cell (%d, %d)", tostring(overlayKind), hx, hz)
		elseif trafficOverlayOn then
			text = string.format("Traffic · (%d, %d)", hx, hz)
		end
		overlayHover.Text = text
		overlayHover.Visible = true
	end)

	------------------------------------------------------------------
	-- Phase 15 construction dock
	------------------------------------------------------------------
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
		onDistrictOverview = if ReleaseConfig.ENABLE_LOCAL_ECONOMY
			then function()
				if districtDashboard then
					hideInspect()
					PlacementController.setTool("None")
					districtDashboard.open(nil)
				end
			end
			else nil,
		onRailLinesToggle = function()
			if okTrainHud and TrainHudController and TrainHudController.toggleRailLinesDrawer then
				TrainHudController.toggleRailLinesDrawer()
			end
		end,
		onUndo = function()
			if changeConstructionHistory then
				changeConstructionHistory(false)
			end
		end,
		onRedo = function()
			if changeConstructionHistory then
				changeConstructionHistory(true)
			end
		end,
		onCitizenMode = function()
			GameplayModeController.requestMode("Citizen")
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

	local function addCustomViewBtn(id: string, title: string, onActivated: () -> ())
		local btn = button(viewScroll, id, title, UDim2.fromOffset(78, 44))
		btn.TextSize = Theme.TextSize.xs
		btn.Activated:Connect(onActivated)
		viewToggleButtons[id] = btn
	end
	addCustomViewBtn("Power", "Power", function()
		viewCtl.setOverlay(if overlayKind == "Power" then nil else "Power")
	end)
	addCustomViewBtn("Water", "Water", function()
		viewCtl.setOverlay(if overlayKind == "Water" then nil else "Water")
	end)
	addCustomViewBtn("Sewage", "Sewage", function()
		viewCtl.setOverlay(if overlayKind == "Sewage" then nil else "Sewage")
	end)
	addCustomViewBtn("Traffic", "Traffic", function()
		viewCtl.setTrafficOverlay(not trafficOverlayOn)
	end)

	local function addViewToggle(id: string, title: string)
		local btn = button(viewScroll, id, title, UDim2.fromOffset(80, 44))
		btn.TextSize = Theme.TextSize.xs
		btn.Activated:Connect(function()
			if cityView == id then
				viewCtl.setCityView(nil)
			else
				viewCtl.setCityView(id)
			end
		end)
		viewToggleButtons[id] = btn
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
		viewCtl.clearOverlay()
		viewCtl.clearTrafficOverlay()
		viewCtl.setCityView(nil)
	end)

	-- Construction history in the city menu
	constructionPanel = Instance.new("Frame")
	constructionPanel.Name = "History"
	constructionPanel.BackgroundTransparency = 1
	constructionPanel.LayoutOrder = 21
	constructionPanel.Size = UDim2.new(1, -8, 0, 80)
	constructionPanel.Parent = menuScroll
	constructionPanel.Visible = false
	label(constructionPanel, "Title", "Build history", UDim2.new(1, 0, 0, 24)).Font = Theme.Font.bold
	local undoBtn = button(constructionPanel, "UndoBtn", "Undo build", UDim2.new(0.5, -4, 0, 44))
	undoBtn.Position = UDim2.fromOffset(0, 32)
	undoBtn.Visible = false
	local redoBtn = button(constructionPanel, "RedoBtn", "Redo build", UDim2.new(0.5, -4, 0, 44))
	redoBtn.Position = UDim2.new(0.5, 4, 0, 32)
	redoBtn.Visible = false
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
	changeConstructionHistory = function(redo: boolean)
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
		if changeConstructionHistory then
			changeConstructionHistory(false)
		end
	end)
	redoBtn.Activated:Connect(function()
		if changeConstructionHistory then
			changeConstructionHistory(true)
		end
	end)

	cityViewLegend = label(
		gui,
		"ViewLegend",
		"",
		UDim2.fromOffset(420, 22),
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

	------------------------------------------------------------------
	-- Inspection panel (left — Phase 15)
	------------------------------------------------------------------
	local inspectW = Theme.Layout.inspectWidth or Theme.Layout.panelWidth
	inspectPanel = panel(
		gui,
		"Inspect",
		UDim2.fromOffset(inspectW, 280),
		UDim2.fromOffset(Theme.Layout.sidePad, Theme.Layout.topBarHeight + Theme.Target.minTouch + Theme.Space.xs)
	)
	inspectPanel.Visible = false
	Theme.applyPanelStyle(inspectPanel, true)
	Theme.applyPadding(inspectPanel, Theme.Space.md)
	inspectTitle = label(inspectPanel, "Title", "Selection", UDim2.new(1, 0, 0, 22))
	inspectTitle.Font = Theme.Font.bold
	inspectTitle.TextSize = Theme.TextSize.md
	local meterBar = Instance.new("Frame")
	meterBar.Name = "InspectMeter"
	meterBar.Position = UDim2.fromOffset(0, 24)
	meterBar.Size = UDim2.new(1, 0, 0, 6)
	meterBar.BackgroundColor3 = Theme.Colors.bg
	meterBar.BorderSizePixel = 0
	meterBar.Visible = false
	Theme.applyCorner(meterBar, 3)
	meterBar.Parent = inspectPanel
	inspectMeterBar = meterBar
	local meterFill = Instance.new("Frame")
	meterFill.Name = "Fill"
	meterFill.Size = UDim2.fromScale(0, 1)
	meterFill.BackgroundColor3 = Theme.Colors.success
	meterFill.BorderSizePixel = 0
	Theme.applyCorner(meterFill, 3)
	meterFill.Parent = meterBar
	inspectMeterFill = meterFill
	local inspectScroll = Components.scrollArea(inspectPanel, "Details", UDim2.new(1, 0, 1, -86))
	inspectScroll.Position = UDim2.fromOffset(0, 34)
	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.Padding = UDim.new(0, 6)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = inspectScroll
	scrollLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
		inspectScroll.CanvasSize = UDim2.fromOffset(0, scrollLayout.AbsoluteContentSize.Y + 8)
	end)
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
	inspectBody.LayoutOrder = 1
	inspectBody.AutomaticSize = Enum.AutomaticSize.Y
	inspectBody.TextColor3 = Theme.Colors.textDim
	inspectBody.TextWrapped = true
	inspectBody.TextYAlignment = Enum.TextYAlignment.Top
	inspectBody.TextSize = Theme.TextSize.sm
	inspectBody.Font = Theme.Font.regular

	local upgFrame = Instance.new("Frame")
	upgFrame.Name = "CivicUpgrades"
	upgFrame.LayoutOrder = 2
	upgFrame.Size = UDim2.new(1, -8, 0, 0)
	upgFrame.AutomaticSize = Enum.AutomaticSize.Y
	upgFrame.BackgroundTransparency = 1
	upgFrame.Visible = false
	upgFrame.Parent = inspectScroll
	local upgLayout = Instance.new("UIListLayout")
	upgLayout.Padding = UDim.new(0, 4)
	upgLayout.SortOrder = Enum.SortOrder.LayoutOrder
	upgLayout.Parent = upgFrame
	inspectUpgradesFrame = upgFrame
	if ReleaseConfig.ENABLE_JUNCTION_RULES then
		local junction = Instance.new("Frame")
		junction.Name = "JunctionTurns"
		junction.LayoutOrder = 3
		junction.Size = UDim2.new(1, -8, 0, 0)
		junction.AutomaticSize = Enum.AutomaticSize.Y
		junction.BackgroundTransparency = 1
		junction.Visible = false
		junction.Parent = inspectScroll
		inspectJunctionControls = junction
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 4)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = junction
		local help = label(
			junction,
			"Instructions",
			"Junction turns\nTurn rules apply to every approach. Cars, buses, and deliveries may take a detour.",
			UDim2.fromScale(1, 0)
		)
		help.AutomaticSize = Enum.AutomaticSize.Y
		help.TextWrapped = true
		help.TextSize = Theme.TextSize.sm
		local pending = false
		for order, choice in
			{
				{ "AllTurns", "Allow all turns" },
				{ "NoLeftTurns", "No left turns" },
				{ "NoRightTurns", "No right turns" },
			}
		do
			local rule = choice[1]
			local control = button(junction, rule, choice[2], UDim2.new(1, 0, 0, Theme.Target.minTouch))
			control.LayoutOrder = order
			junctionRuleButtons[rule] = control
			control.Activated:Connect(function()
				local selected = lastSelection
				if not selected or not selected.junctionTurnRule or selected.junctionTurnRule == rule or pending then
					return
				end
				pending = true
				local ok, result = pcall(function()
					return remotes.PlaceTrafficControl:InvokeServer(rule, selected.x, selected.z)
				end)
				if ok and result and result.ok then
					if lastSelection == selected then
						selected.junctionTurnRule = rule
						showInspect(selected)
					end
					Notify.push("Junction turns updated", "success")
				else
					Notify.push(
						if ok and result
							then result.message or "Could not update the junction"
							else "Could not update the junction",
						"error"
					)
				end
				pending = false
			end)
		end
	end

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
	if ReleaseConfig.ENABLE_LOCAL_ECONOMY then
		local districtFrame = panel(
			gui,
			"DistrictOverview",
			UDim2.fromOffset(370, 488),
			UDim2.fromOffset(12, Theme.Layout.topBarHeight + Theme.Space.md),
			true
		)
		districtDashboard = DistrictDashboard.mount(districtFrame, remotes, function()
			PlacementController.setTool("DistrictPaint")
		end)
		inspectBulldozeBtn.Size = UDim2.new(1 / 3, -4, 0, 44)
		closeInspect.Size = inspectBulldozeBtn.Size
		closeInspect.Position = UDim2.new(2 / 3, 4, 1, -44)
		local districtButton = button(inspectPanel, "District", "District", inspectBulldozeBtn.Size)
		districtButton.Position = UDim2.new(1 / 3, 0, 1, -44)
		districtButton.Visible = false
		inspectDistrictBtn = districtButton
		districtButton.Activated:Connect(function()
			local id = if lastSelection then lastSelection.districtId else nil
			if id and districtDashboard then
				hideInspect()
				districtDashboard.open(id)
			end
		end)
	end

	------------------------------------------------------------------
	-- Economy dashboard (Phase 9)
	------------------------------------------------------------------
	economyPanel =
		panel(gui, "EconomyDash", UDim2.fromOffset(380, 560), UDim2.new(1, -392, 0, Theme.Layout.topBarHeight + 12))
	economyPanel.Visible = false
	Theme.applyPadding(economyPanel, Theme.Space.md)
	label(economyPanel, "ET", "Economy Dashboard", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	economyBody =
		label(economyPanel, "EBody", "Waiting for simulation…", UDim2.new(1, 0, 1, -196), UDim2.fromOffset(0, 28))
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
	budgetPanel =
		panel(gui, "Budget", UDim2.fromOffset(340, 560), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
	budgetPanel.Visible = false
	Theme.applyPadding(budgetPanel, Theme.Space.md)
	label(budgetPanel, "T", "City Budget", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	label(
		budgetPanel,
		"TaxL",
		"Tax rates %  (R / C / I)  clamped 0–20",
		UDim2.new(1, 0, 0, 18),
		UDim2.fromOffset(0, 28)
	).TextColor3 =
		Theme.Colors.textMuted
	taxResBox = textBox(
		budgetPanel,
		"TR",
		tostring(Config.DEFAULT_TAX_RESIDENTIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.fromOffset(0, 50)
	)
	taxComBox = textBox(
		budgetPanel,
		"TC",
		tostring(Config.DEFAULT_TAX_COMMERCIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.fromOffset(64, 50)
	)
	taxIndBox = textBox(
		budgetPanel,
		"TI",
		tostring(Config.DEFAULT_TAX_INDUSTRIAL),
		UDim2.fromOffset(56, Theme.Target.minTouch),
		UDim2.fromOffset(128, 50)
	)
	local applyBtn = button(budgetPanel, "Apply", "Apply", UDim2.fromOffset(72, Theme.Target.minTouch))
	applyBtn.Position = UDim2.fromOffset(196, 50)
	applyBtn.MouseButton1Click:Connect(applyTaxRates)

	label(
		budgetPanel,
		"SvcL",
		"Service funding (affects coverage & costs)",
		UDim2.new(1, 0, 0, 16),
		UDim2.fromOffset(0, 100)
	).TextColor3 =
		Theme.Colors.textMuted
	local fundY = 120
	for i, key in ServiceConfig.BUDGET_KEYS do
		local bx = ((i - 1) % 5) * 62
		local btn = button(budgetPanel, "Fund" .. key, key:sub(1, 4), UDim2.fromOffset(58, Theme.Target.minTouch))
		btn.Position = UDim2.fromOffset(bx, fundY)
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
		label(budgetPanel, "Body", "Waiting for simulation tick…", UDim2.new(1, 0, 1, -220), UDim2.fromOffset(0, 170))
	budgetBody.TextColor3 = Theme.Colors.textDim
	budgetBody.TextWrapped = true
	budgetBody.TextYAlignment = Enum.TextYAlignment.Top
	budgetBody.Font = Theme.Font.mono
	budgetBody.TextSize = Theme.TextSize.sm
	local closeB = button(budgetPanel, "Close", "Close", UDim2.fromOffset(72, Theme.Target.minTouch))
	closeB.Position = UDim2.new(1, -72, 1, -46)
	-- Emergency bond: the server decides eligibility and explains any refusal.
	local bondB = button(budgetPanel, "EmergencyBond", "Emergency bond", UDim2.fromOffset(150, Theme.Target.minTouch))
	bondB.Position = UDim2.new(0, 0, 1, -46)
	bondB.TextSize = Theme.TextSize.xs
	bondB.MouseButton1Click:Connect(function()
		task.spawn(function()
			local ok, result = pcall(function()
				return remotes.TakeEmergencyBond:InvokeServer()
			end)
			if ok and result and result.ok then
				Notify.push(result.message or "Emergency bond approved", "success")
				Feedback.success()
			else
				Notify.push((result and result.message) or "Could not take an emergency bond.", "error")
				Feedback.fail()
			end
		end)
	end)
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
		panel(gui, "Analytics", UDim2.fromOffset(360, 280), UDim2.new(1, -372, 0, Theme.Layout.topBarHeight + 20))
	analyticsPanel.Visible = false
	Theme.applyPadding(analyticsPanel, Theme.Space.md)
	analyticsTitle = label(analyticsPanel, "T", "Analytics", UDim2.new(1, 0, 0, 22))
	analyticsTitle.Font = Theme.Font.bold
	local metricRow = Instance.new("Frame")
	metricRow.BackgroundTransparency = 1
	metricRow.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	metricRow.Position = UDim2.fromOffset(0, 28)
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
	analyticsChart.Position = UDim2.fromOffset(0, 78)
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

	statsPanel = panel(gui, "Stats", UDim2.fromOffset(380, 520), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
	statsPanel.Visible = false
	Theme.applyPadding(statsPanel, Theme.Space.md)
	label(statsPanel, "T", "City Overview", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	statsBody =
		label(statsPanel, "Body", "Waiting for simulation tick…", UDim2.new(1, 0, 1, -80), UDim2.fromOffset(0, 30))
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
	infraPanel = panel(gui, "Infra", UDim2.fromOffset(360, 460), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
	infraPanel.Visible = false
	Theme.applyPadding(infraPanel, Theme.Space.md)
	label(infraPanel, "T", "Infrastructure", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	infraBody = label(infraPanel, "Body", "Waiting for simulation…", UDim2.new(1, 0, 1, -84), UDim2.fromOffset(0, 28))
	infraBody.TextColor3 = Theme.Colors.textDim
	infraBody.TextWrapped = true
	infraBody.TextYAlignment = Enum.TextYAlignment.Top
	infraBody.Font = Theme.Font.mono
	infraBody.TextSize = Theme.TextSize.sm

	local ovP = button(infraPanel, "OvP", "Overlay P", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovP.Position = UDim2.new(0, 0, 1, -46)
	ovP.MouseButton1Click:Connect(function()
		if overlayKind == "Power" then
			viewCtl.setOverlay(nil)
		else
			viewCtl.setOverlay("Power")
		end
	end)
	local ovW = button(infraPanel, "OvW", "Overlay W", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovW.Position = UDim2.new(0, 88, 1, -46)
	ovW.MouseButton1Click:Connect(function()
		if overlayKind == "Water" then
			viewCtl.setOverlay(nil)
		else
			viewCtl.setOverlay("Water")
		end
	end)
	local ovS = button(infraPanel, "OvS", "Overlay S", UDim2.fromOffset(84, Theme.Target.minTouch))
	ovS.Position = UDim2.new(0, 176, 1, -46)
	ovS.MouseButton1Click:Connect(function()
		if overlayKind == "Sewage" then
			viewCtl.setOverlay(nil)
		else
			viewCtl.setOverlay("Sewage")
		end
	end)
	local closeI = button(infraPanel, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeI.Position = UDim2.new(1, -Theme.Target.minTouch, 1, -46)
	closeI.MouseButton1Click:Connect(function()
		infraOpen = false
		infraPanel.Visible = false
		viewCtl.clearOverlay()
	end)

	------------------------------------------------------------------
	-- Traffic / transit panel
	------------------------------------------------------------------
	trafficPanel = panel(
		gui,
		"Traffic",
		UDim2.fromOffset(380, 480),
		UDim2.fromOffset(12, Theme.Layout.topBarHeight + Theme.Space.md)
	)
	trafficPanel.Visible = false
	Theme.applyPadding(trafficPanel, Theme.Space.md)
	label(trafficPanel, "T", "Traffic & Transit", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	local trafficScroll = Components.scrollArea(trafficPanel, "Details", UDim2.new(1, 0, 1, -80))
	trafficScroll.Position = UDim2.fromOffset(0, 28)
	quickHud.trafficDetails = trafficScroll
	local focusRoad =
		button(trafficPanel, "FocusRoad", "Inspect busiest road", UDim2.new(1, 0, 0, Theme.Target.minTouch))
	focusRoad.Position = UDim2.fromOffset(0, 28)
	focusRoad.Visible = false
	quickHud.trafficHotspotButton = focusRoad
	focusRoad.Activated:Connect(function()
		local hotspot = lastState and lastState.traffic and lastState.traffic.hotspot
		if not hotspot or hotspot.congestion <= 0 then
			return
		end
		trafficOpen = false
		trafficPanel.Visible = false
		CameraController.focusOn(GridUtil.gridToWorld(hotspot.x, hotspot.z, Config.MAP_HEIGHT))
		PlacementController.inspectAt(hotspot.x, hotspot.z)
	end)
	trafficBody = label(trafficScroll, "Body", "Waiting for simulation…", UDim2.new(1, -8, 0, 0))
	trafficBody.AutomaticSize = Enum.AutomaticSize.Y
	trafficBody.TextColor3 = Theme.Colors.textDim
	trafficBody.TextWrapped = true
	trafficBody.TextYAlignment = Enum.TextYAlignment.Top
	trafficBody.Font = Theme.Font.mono
	trafficBody.TextSize = Theme.TextSize.sm

	local ovT = button(
		trafficPanel,
		"OvT",
		"Traffic Overlay",
		UDim2.new(0.5, -Theme.Target.minTouch / 2 - 8, 0, Theme.Target.minTouch)
	)
	ovT.Position = UDim2.new(0, 0, 1, -46)
	ovT.MouseButton1Click:Connect(function()
		if trafficOverlayOn then
			viewCtl.clearTrafficOverlay()
		else
			viewCtl.clearOverlay()
			viewCtl.setTrafficOverlay(true)
		end
	end)
	local clearDraft = button(
		trafficPanel,
		"ClearDraft",
		"Clear draft",
		UDim2.new(0.5, -Theme.Target.minTouch / 2 - 8, 0, Theme.Target.minTouch)
	)
	clearDraft.Position = UDim2.new(0.5, -Theme.Target.minTouch / 2 - 3, 1, -46)
	clearDraft.TextWrapped = true
	ovT.TextWrapped = true
	clearDraft.MouseButton1Click:Connect(function()
		PlacementController.clearRouteDraft()
		Notify.push("Route draft cleared", "info")
	end)
	local closeT = button(trafficPanel, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
	closeT.Position = UDim2.new(1, -Theme.Target.minTouch, 1, -46)
	closeT.MouseButton1Click:Connect(function()
		trafficOpen = false
		trafficPanel.Visible = false
		viewCtl.clearTrafficOverlay()
	end)

	------------------------------------------------------------------
	-- Help
	------------------------------------------------------------------
	helpPanel = panel(gui, "Help", UDim2.fromOffset(400, 440), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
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
		UDim2.fromOffset(0, 28)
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
	loadingLabel.Position = UDim2.fromScale(0.2, 0.45)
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
	local tutorialBanner = panel(
		gui,
		"Tutorial",
		UDim2.fromOffset(304, 114),
		UDim2.new(1, -Theme.Space.md, 0, Theme.Layout.topBarHeight + 12),
		true
	)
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
	tutorialBanner.AnchorPoint = Vector2.new(1, 0)
	tutorialBanner.Visible = false
	Theme.applyPadding(tutorialBanner, Theme.Space.sm)
	local tutorialTitle = label(tutorialBanner, "Title", "", UDim2.new(1, 0, 0, 20))
	tutorialTitle.Font = Theme.Font.bold
	local tutorialLabel = label(tutorialBanner, "Instructions", "", UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 20))
	tutorialLabel.TextWrapped = true
	tutorialLabel.TextYAlignment = Enum.TextYAlignment.Top
	tutorialLabel.TextSize = Theme.TextSize.xs
	tutorialLabel.TextColor3 = Theme.Colors.textSecondary
	local skipTut = button(tutorialBanner, "Skip", "Skip", UDim2.fromOffset(62, 44))
	skipTut.Position = UDim2.new(0, 0, 1, -44)
	local nextTut = Components.button(tutorialBanner, "Action", "Continue", UDim2.fromOffset(122, 44), "primary")
	nextTut.Position = UDim2.new(1, -122, 1, -44)
	nextTut.TextTruncate = Enum.TextTruncate.AtEnd
	local visit = Components.button(tutorialBanner, "Visit", "Visit home", UDim2.fromOffset(86, 44))
	visit.Position = UDim2.new(0, 68, 1, -44)
	visit.Visible = false
	local visitUsed = false
	local function findVisitDoor(): Attachment?
		local city = workspace:FindFirstChild(Config.FOLDER_CITY)
		local buildings = city and city:FindFirstChild(Config.FOLDER_BUILDINGS)
		if not buildings then
			return nil
		end
		for _, model in buildings:GetChildren() do
			if model:GetAttribute("ZoneType") == "Residential" then
				local entrance = model:FindFirstChild("Entrance")
				local door = entrance and entrance:FindFirstChild("InteriorDoor")
				local prompt = door and door:FindFirstChildOfClass("ProximityPrompt")
				if door and door:IsA("Attachment") and prompt and prompt.Enabled then
					return door
				end
			end
		end
		return nil
	end
	visit.Activated:Connect(function()
		local door = findVisitDoor()
		if not door then
			Notify.push("Build a home with a front door to visit it.", "info")
			return
		end
		visitUsed = true
		visit.Visible = false
		local marker = Instance.new("BillboardGui")
		marker.Name = "NeighborhoodVisit"
		marker.Adornee = door
		marker.Size = UDim2.fromOffset(150, 32)
		marker.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
		marker.AlwaysOnTop = true
		local caption = Components.label(marker, "Destination", "Visit this home", UDim2.fromScale(1, 1))
		caption.BackgroundTransparency = 0.1
		caption.BackgroundColor3 = Theme.Colors.surfaceRaised
		caption.TextXAlignment = Enum.TextXAlignment.Center
		Theme.applyCorner(caption, Theme.Radius.sm)
		marker.Parent = gui
		task.delay(90, function()
			marker:Destroy()
		end)
		door.Destroying:Once(function()
			marker:Destroy()
		end)
		local entryConnection = Players.LocalPlayer:GetAttributeChangedSignal("InteriorName"):Connect(function()
			if Players.LocalPlayer:GetAttribute("InteriorName") then
				marker:Destroy()
			end
		end)
		marker.Destroying:Once(function()
			entryConnection:Disconnect()
		end)
		GameplayModeController.requestMode("Citizen")
		Notify.push("Follow the marker and use the front door. Return to Manager to keep building.", "info")
	end)

	local tutorialVisible = false
	local tutorialPending = false
	local tutorialTool: Types.ToolId? = nil
	local tutorialCanAdvance = false
	local essentialSteps = FirstCityRules.COMPLETE_STEP

	local readingReport = false
	local function refreshTutorial()
		local narrow = gui.AbsoluteSize.X < 560 or gui.AbsoluteSize.Y < 460
		tutorialBanner.AnchorPoint = Vector2.new(1, 0)
		tutorialBanner.Position = UDim2.new(1, -Theme.Space.md, 0, Theme.Layout.topBarHeight + 12)
		tutorialBanner.Size = UDim2.fromOffset(if narrow then 272 else 304, 114)
		local railDrawer = gui:FindFirstChild("RailLinesDrawer")
		local railDrawerOpen = railDrawer ~= nil and railDrawer:IsA("GuiObject") and railDrawer.Visible
		tutorialBanner.Visible = tutorialVisible
			and GameplayModeController.isManager()
			and not readingReport
			and not draftPanel.Visible
			and not menu.Visible
			and not railDrawerOpen
			and not (viewsToolbar and viewsToolbar.Visible)
		if not tutorialBanner.Visible then
			return
		end

		local state = lastState
		visit.Visible = not visitUsed and state ~= nil and state.aggregates.residentialBuildings > 0

		skipTut.Text = "Skip"
		skipTut.Size = UDim2.fromOffset(if narrow then 54 else 62, 44)
		visit.Text = if narrow then "Home" else "Visit home"
		visit.Size = UDim2.fromOffset(if narrow then 76 else 86, 44)
		visit.Position = UDim2.new(0, skipTut.Size.X.Offset + 6, 1, -44)
		local nextW = if visit.Visible then (if narrow then 112 else 122) else (if narrow then 140 else 152)
		nextTut.Size = UDim2.fromOffset(nextW, 44)
		nextTut.AnchorPoint = Vector2.new(1, 0)
		nextTut.Position = UDim2.new(1, 0, 1, -44)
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
			instructions = "Drag along your road to zone homes. Bright tiles have road access."
			tutorialTool = "ZoneResidential"
			action = "Select homes"
		elseif step == 2 then
			title = "Watch your first home"
			instructions =
				"Homes grow beside roads while the simulation runs. Add a road next to any pale lots you want to develop."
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
		panel(gui, "Settings", UDim2.fromOffset(360, 560), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
	settingsPanel.Visible = false
	Theme.applyPadding(settingsPanel, Theme.Space.md)
	local settingsTitle = label(settingsPanel, "T", "Settings", UDim2.new(1, -90, 0, 22))
	settingsTitle.Font = Theme.Font.bold
	local versionLabel =
		label(settingsPanel, "Version", "v" .. ReleaseConfig.VERSION, UDim2.fromOffset(90, 20), UDim2.new(1, -90, 0, 0))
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

	local function settingsRow(name: string, y: number, caption: string, onClick: (TextButton) -> ()): TextButton
		local btn = button(settingsScroll, name, caption, UDim2.new(1, 0, 0, 44))
		btn.Position = UDim2.fromOffset(0, y + 48)
		btn.Activated:Connect(function()
			onClick(btn)
		end)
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
	local soundBtn = settingsRow("Sound", 0, "UI sounds: Off", function(clicked)
		localSettings.uiSounds = not localSettings.uiSounds
		clicked.Text = if localSettings.uiSounds then "UI sounds: On" else "UI sounds: Off"
		pushSettingsToServer()
	end)

	local qualityNames = { "Low", "Medium", "High" }
	local qualityBtn = settingsRow("Quality", 48, "Visual quality: Medium", function(clicked)
		local q = (localSettings.visualQuality or 2) % 3 + 1
		localSettings.visualQuality = q
		clicked.Text = "Visual quality: " .. qualityNames[q]
		pushSettingsToServer()
	end)

	local camBtn = settingsRow("CamSpeed", 96, "Camera speed: 1.0×", function(clicked)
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
		clicked.Text = string.format("Camera speed: %.1f×", next)
		pushSettingsToServer()
	end)

	local motionBtn = settingsRow("Motion", 144, "Reduced motion: Off", function(clicked)
		localSettings.reducedMotion = not localSettings.reducedMotion
		Theme.setReducedMotion(localSettings.reducedMotion)
		clicked.Text = if localSettings.reducedMotion then "Reduced motion: On" else "Reduced motion: Off"
		pushSettingsToServer()
	end)

	local dayNightBtn = settingsRow("DayNight", 192, "Day/night cycle: On", function(clicked)
		localSettings.dayNightEnabled = localSettings.dayNightEnabled == false
		clicked.Text = if localSettings.dayNightEnabled ~= false then "Day/night cycle: On" else "Day/night cycle: Off"
		pushSettingsToServer()
	end)

	local weatherVisBtn = settingsRow("WeatherVis", 240, "Weather effects: On", function(clicked)
		localSettings.weatherEnabled = localSettings.weatherEnabled == false
		clicked.Text = if localSettings.weatherEnabled ~= false then "Weather effects: On" else "Weather effects: Off"
		pushSettingsToServer()
	end)

	local furnBtn = settingsRow("Furniture", 288, "Street furniture: On", function(clicked)
		localSettings.streetFurniture = localSettings.streetFurniture == false
		clicked.Text = if localSettings.streetFurniture ~= false
			then "Street furniture: On"
			else "Street furniture: Off"
		pushSettingsToServer()
	end)

	settingsRow("WeatherForce", 336, "Weather override: Auto", function(clicked)
		weatherCycleIndex = (weatherCycleIndex % (#VisualConfig.WEATHER_ORDER + 1)) + 1
		local id = if weatherCycleIndex > #VisualConfig.WEATHER_ORDER
			then "Auto"
			else VisualConfig.WEATHER_ORDER[weatherCycleIndex]
		clicked.Text = "Weather override: " .. id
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

	settingsRow("RebuildFurn", 384, "Rebuild street furniture", function()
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

	settingsRow("SaveNow", 432, "Save city now", function()
		if quickHud.triggerManualSave then
			quickHud.triggerManualSave()
		end
	end)

	settingsRow("ReplayTut", 480, "Replay city guide", function()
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
	local function refreshSettingsLabels()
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
	end
	settingsPanel:GetPropertyChangedSignal("Visible"):Connect(refreshSettingsLabels)
	refreshSettingsLabels()

	------------------------------------------------------------------
	-- Milestones panel
	------------------------------------------------------------------
	milestonesPanel =
		panel(gui, "Milestones", UDim2.fromOffset(380, 460), UDim2.fromOffset(12, Theme.Layout.topBarHeight + 148))
	milestonesPanel.Visible = false
	Theme.applyPadding(milestonesPanel, Theme.Space.md)
	label(milestonesPanel, "T", "City Goals", UDim2.new(1, 0, 0, 22)).Font = Theme.Font.bold
	milestonesBody = label(milestonesPanel, "Body", "Loading…", UDim2.new(1, 0, 1, -80), UDim2.fromOffset(0, 28))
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
		panel(gui, "EventCenter", UDim2.fromOffset(420, 520), UDim2.new(1, -432, 0, Theme.Layout.topBarHeight + 20))
	eventCenterPanel.Visible = false
	Theme.applyPadding(eventCenterPanel, Theme.Space.md)
	label(eventCenterPanel, "T", "Event Center", UDim2.new(1, -70, 0, 22)).Font = Theme.Font.bold
	eventCenterBody =
		label(eventCenterPanel, "Sub", "Alerts · incidents · goals", UDim2.new(1, -8, 0, 18), UDim2.fromOffset(0, 24))
	eventCenterBody.TextColor3 = Theme.Colors.textDim
	eventCenterBody.TextSize = Theme.TextSize.xs
	eventCenterBody.TextXAlignment = Enum.TextXAlignment.Left
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "List"
	scroll.Size = UDim2.new(1, 0, 1, -100)
	scroll.Position = UDim2.fromOffset(0, 48)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.new()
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

	------------------------------------------------------------------
	-- Wire
	------------------------------------------------------------------
	PlacementController.onToolChanged(function(tool)
		CameraController.setTouchPanEnabled(tool == "None")
		setToolSelected(tool)

		refreshTutorial()
	end)
	local function watchRailDrawer(inst: Instance)
		if inst.Name == "RailLinesDrawer" and inst:IsA("GuiObject") then
			inst:GetPropertyChangedSignal("Visible"):Connect(refreshTutorial)
		end
	end
	local existingRailDrawer = gui:FindFirstChild("RailLinesDrawer")
	if existingRailDrawer then
		watchRailDrawer(existingRailDrawer)
	end
	gui.ChildAdded:Connect(watchRailDrawer)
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
		CameraController.setCityReady(status.ready and not status.loading)
		applySaveStatus(status)
		updateTutorialStatus(status)
	end
	remotes.SaveStatusUpdated.OnClientEvent:Connect(updateSaveStatus)
	remotes.MilestoneUnlocked.OnClientEvent:Connect(function(payload)
		if typeof(payload) == "table" and payload.title then
			Feedback.milestone()
			local descText = if typeof(payload.description) == "string"
				then payload.description
				else "City milestone achieved!"
			local rewardNum = if typeof(payload.rewardMoney) == "number" then payload.rewardMoney else nil
			showCelebration("MILESTONE UNLOCKED", tostring(payload.title), descText, rewardNum, Theme.Colors.warning)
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
		if processed or isTyping() or Keybinds.isCapturing() or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if input.KeyCode == Enum.KeyCode.S then
			local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.LeftMeta)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightMeta)
			if ctrl then
				if quickHud.triggerManualSave then
					quickHud.triggerManualSave()
				end
				return
			end
		end
		if not GameplayModeController.isManager() then
			return
		end
		if Keybinds.matches("undo", input.KeyCode) and changeConstructionHistory then
			changeConstructionHistory(false)
			return
		elseif Keybinds.matches("redo", input.KeyCode) and changeConstructionHistory then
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
			if menu.Visible then
				menu.Visible = false
				return
			end
			local hadTool = PlacementController.getTool() ~= "None"
			local hadCat = constructionDock ~= nil and constructionDock.context.Visible
			PlacementController.setTool("None")
			if constructionDock then
				constructionDock.closeContext()
			end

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
		elseif Keybinds.matches("views", input.KeyCode) or input.KeyCode == Enum.KeyCode.I then
			if infoViewsDrawer then
				local open = not infoViewsDrawer.isVisible()
				closePanels()
				infoViewsDrawer.setVisible(open)
				if open and lastState then
					infoViewsDrawer.update(lastState)
				end
			elseif viewsToolbar then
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
		local ridingTrain = Players.LocalPlayer ~= nil and Players.LocalPlayer:GetAttribute("RidingTrainId") ~= nil
		top.Visible = not ridingTrain
		local manager = GameplayModeController.isManager()
		local showDemand = width >= 880 and height >= 480
		local compact, inlineCity, inlineWeather, inlineSpeed =
			require(ReplicatedStorage.Shared.CityDashboardRules).hudLayout(width)
		local trayOpen = constructionDock ~= nil and constructionDock.getActiveCategory() ~= nil
		if demandPanel then
			demandPanel.Visible = manager
				and showDemand
				and not (width < 1240 and trayOpen)
				and not readingReport
				and not menu.Visible
				and not inspectVisible
				and not (cityEconomyPanel and cityEconomyPanel.isOpen())
				and not (infoViewsDrawer and infoViewsDrawer.isVisible())
				and not (growthDetailsPanel and growthDetailsPanel.Visible)
		end
		if cityLevelUI.panel and demandPanel then
			cityLevelUI.panel.Visible = demandPanel.Visible
		end
		if pulsePanel and demandPanel then
			pulsePanel.Visible = demandPanel.Visible and height >= 560
		end
		if infoViewsButton then
			infoViewsButton.Visible = manager and not ridingTrain
		end
		demandShortcut.Visible = manager and not showDemand
		topContent.Visible = not compact
		compactTop.Visible = compact
		moneySeg.Parent = if compact then menuScroll else topContent
		demoSeg.Parent = if compact then menuScroll else topContent
		moneySeg.LayoutOrder = if compact then 5 else 3
		demoSeg.LayoutOrder = if compact then 6 else 5
		moneySeg.Size = UDim2.fromOffset(0, if compact then 52 else 48)
		demoSeg.Size = moneySeg.Size

		citySeg.Size = UDim2.fromOffset(0, if inlineCity then 48 else 52)
		citySeg.Parent = if inlineCity then topContent else menuScroll
		timeSeg.Size = UDim2.fromOffset(0, if inlineWeather then 48 else 52)
		timeSeg.Parent = if inlineWeather then topContent else menuScroll
		if happinessCell then
			happinessCell.Parent = if inlineCity or compact then demoSeg else timeSeg
		end
		speedCluster.Parent = if inlineSpeed then topContent else menuScroll
		citySeg.LayoutOrder = if inlineCity then 1 else 4
		for _, modeButton in modes:GetChildren() do
			if modeButton:IsA("TextButton") then
				Components.setSelected(modeButton, modeButton.Name == GameplayModeController.getMode())
			end
		end
		topLayout.Padding = UDim.new(0, if width < 600 then Theme.Space.xs else Theme.Space.md)
		Components.setSelected(menuButton, menu.Visible)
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
		if not visible and infoViewsDrawer then
			infoViewsDrawer.setVisible(false)
		end
		if not visible and cityEconomyPanel then
			cityEconomyPanel.close()
		end
		updateHudLayout()
	end
	GameplayModeController.onModeChanged(function(mode)
		setManagerChrome(mode == "Manager")
		refreshTutorial()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateHudLayout)
	if constructionDock then
		constructionDock.onCategoryChanged(function()
			updateHudLayout()
		end)
	end
	if Players.LocalPlayer then
		Players.LocalPlayer:GetAttributeChangedSignal("RidingTrainId"):Connect(updateHudLayout)
	end
	local reports = {
		budgetPanel,
		statsPanel,
		helpPanel,
		analyticsPanel,
		eventCenterPanel,
		growthDetailsPanel,
		infraPanel,
		economyPanel,
		trafficPanel,
		settingsPanel,
		milestonesPanel,
		inspectPanel,
	}
	if districtDashboard then
		table.insert(reports, districtDashboard.frame)
	end
	local function refreshReportLayout()
		readingReport = false
		for _, report in reports do
			if report.Visible then
				readingReport = true
				break
			end
		end
		if constructionDock then
			constructionDock.root.Visible = GameplayModeController.isManager()
				and not readingReport
				and not menu.Visible
		end
		updateHudLayout()
		refreshTutorial()
	end
	for _, report in reports do
		report.Active = true
		report:GetPropertyChangedSignal("Visible"):Connect(function()
			if report.Visible then
				menu.Visible = false
				if constructionDock then
					constructionDock.closeContext()
				end
			end
			refreshReportLayout()
		end)
	end
	menu:GetPropertyChangedSignal("Visible"):Connect(refreshReportLayout)
	updateHudLayout()

	pcall(function()
		require(ReplicatedStorage.Shared.Log).debug("[UIController] City HUD ready")
	end)
end

return UIController
