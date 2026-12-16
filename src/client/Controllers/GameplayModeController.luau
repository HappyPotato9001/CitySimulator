--!strict
--[[
	Phase 11 — client mode state machine: Manager / Citizen / Drive / Fly.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Keybinds = require(script.Parent.Keybinds)
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)

local CameraController = require(script.Parent.CameraController)
local InteriorController = require(script.Parent.InteriorController)
local PlacementController = require(script.Parent.PlacementController)
local Notify = require(script.Parent.Parent.UI.Notify)
local Components = require(script.Parent.Parent.UI.Components)

local GameplayModeController = {}

local player = Players.LocalPlayer
local remotes: Remotes.RemoteMap
local mode = "Manager"
local sprinting = false
local aircraftConn: RBXScriptConnection? = nil
local keys: { [Enum.KeyCode]: boolean } = {}
local firstPerson = false
local modeHud: ScreenGui? = nil
local modeLabel: TextLabel? = nil
local promptLabel: TextLabel? = nil
local vehicleHud: Frame? = nil
local speedLabel: TextLabel? = nil
local flightLabel: TextLabel? = nil
local garagePanel: Frame? = nil
local citizenPanel: Frame? = nil
local citizenBody: TextLabel? = nil
local inspectedCitizenId: string? = nil
local modeListeners: { (string) -> () } = {}
local shownCitizenTip = false

local function syncCitizenSpeed()
	local character = player.Character
	local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not hum then
		return
	end
	if mode == "Citizen" and player:GetAttribute("RidingTrainId") == nil and sprinting then
		hum.WalkSpeed = PlayerScaleRules.PLAYER_SPRINT_SPEED
	else
		hum.WalkSpeed = PlayerScaleRules.PLAYER_WALK_SPEED
	end
end

local function setCharacterVisible(visible: boolean)
	local character = player.Character
	if not character then
		return
	end
	for _, desc in character:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = if visible then 0 else 1
			if desc.Name == "HumanoidRootPart" then
				desc.CanCollide = visible
				desc.Anchored = not visible
			else
				desc.CanCollide = visible and desc.Name ~= "Handle"
			end
		elseif desc:IsA("Decal") then
			desc.Transparency = if visible then 0 else 1
		end
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") and not visible then
		hrp.CFrame = CFrame.new(0, -50, 0)
	end
end

local function applyCitizenCamera()
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid then
		return
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = humanoid
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	pcall(function()
		player.CameraMode = if firstPerson then Enum.CameraMode.LockFirstPerson else Enum.CameraMode.Classic
	end)
end

local function applyManagerCamera()
	pcall(function()
		player.CameraMode = Enum.CameraMode.Classic
	end)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	CameraController.setEnabled(true)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CameraSubject = nil
end

local function stopAircraftInput()
	if aircraftConn then
		aircraftConn:Disconnect()
		aircraftConn = nil
	end
end

local function startAircraftInput()
	stopAircraftInput()
	local sendAccumulator = 0
	aircraftConn = RunService.RenderStepped:Connect(function(dt)
		if mode ~= "Fly" then
			return
		end
		sendAccumulator += dt
		if sendAccumulator < 0.05 then
			return
		end
		sendAccumulator %= 0.05
		local throttle = 0
		local pitch = 0
		local yaw = 0
		local roll = 0
		local ascend = 0
		if Keybinds.held("throttle", keys) then
			throttle += 1
		end
		if Keybinds.held("slow", keys) then
			throttle -= 1
		end
		if Keybinds.held("yawLeft", keys) then
			yaw -= 1
		end
		if Keybinds.held("yawRight", keys) then
			yaw += 1
		end
		if Keybinds.held("rollLeft", keys) then
			roll -= 1
		end
		if Keybinds.held("rollRight", keys) then
			roll += 1
		end
		if Keybinds.held("ascend", keys) or Keybinds.held("descend", keys) then
			ascend += if Keybinds.held("descend", keys) then -1 else 1
		end
		-- Pitch from mouse or I/K
		if Keybinds.held("pitchUp", keys) then
			pitch += 1
		end
		if Keybinds.held("pitchDown", keys) then
			pitch -= 1
		end
		remotes.AircraftInput:FireServer(throttle, pitch, yaw, roll, ascend)
	end)
end

local function updateHud()
	local ridingTrain = player:GetAttribute("RidingTrainId") ~= nil
	if modeLabel then
		modeLabel.Text = "Mode: " .. mode
	end
	if vehicleHud then
		vehicleHud.Visible = mode == "Drive" or mode == "Fly"
	end
	if promptLabel then
		promptLabel.Visible = not ridingTrain
		if ridingTrain or mode == "Manager" then
			promptLabel.Text = ""
		elseif mode == "Citizen" then
			promptLabel.Text = "WASD walk · Shift sprint · "
				.. Keybinds.label("interact")
				.. " interact · "
				.. Keybinds.label("mode")
				.. " Manager"
		elseif mode == "Drive" then
			promptLabel.Text = "WASD drive · Space handbrake · " .. Keybinds.label("interact") .. " exit"
		elseif mode == "Fly" then
			promptLabel.Text = "W/S throttle · A/D yaw · Q/E bank/strafe · I/K pitch · Space/C climb · "
				.. Keybinds.label("interact")
				.. " exit"
		end
		promptLabel.Visible = promptLabel.Text ~= ""
	end
	local bar = if modeHud then modeHud:FindFirstChild("ModeBar") else nil
	if bar and bar:IsA("GuiObject") then
		bar.Visible = mode ~= "Manager" and not ridingTrain
		for _, child in bar:GetChildren() do
			if child:IsA("GuiButton") and child.Name ~= "Garage" then
				Components.setSelected(child, child.Name == mode)
			end
		end
	end
	if modeLabel then
		modeLabel.Visible = mode ~= "Manager" and not ridingTrain
	end
end

local function refreshGaragePanel()
	if not garagePanel then
		return
	end
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.RequestGarageInfo:InvokeServer()
		end)
		if not ok or not result or not result.ok or not result.garage then
			return
		end
		local g = result.garage
		local body = garagePanel:FindFirstChild("Body")
		if body and body:IsA("TextLabel") then
			body.Text = string.format(
				"Treasury: $%s\nPersonal cars: %d / %d\nBuy car: $%d\nRecover: $%d\n\nCity fleet cars are free to drive.\nPersonal cars spawn at the garage.",
				tostring(math.floor(g.money)),
				g.personalCars,
				g.maxPersonal,
				g.purchaseCost,
				g.recoverCost
			)
		end
	end)
end

function GameplayModeController.toggleGarage()
	if not garagePanel then
		return
	end
	garagePanel.Visible = not garagePanel.Visible
	if garagePanel.Visible then
		refreshGaragePanel()
	end
end

function GameplayModeController.inspectNearestCitizen()
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.QueryCitizen:InvokeServer(nil)
		end)
		if ok and result and result.ok and result.citizen then
			local c = result.citizen
			inspectedCitizenId = c.id
			if citizenPanel and citizenBody then
				citizenPanel.Visible = true
				citizenBody.Text =
					string.format("%s\nPurpose: %s\nMood: %d / 100\n\n%s", c.displayName, c.purpose, c.mood, c.note)
			end
			Notify.push(c.displayName .. " - " .. c.purpose, "info")
		else
			inspectedCitizenId = nil
			Notify.push((result and result.message) or "No citizen nearby", "warning")
		end
	end)
end

local function buildModeHud()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GameplayModeHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")

	local bar = Instance.new("ScrollingFrame")
	bar.Name = "ModeBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Size = UDim2.new(1, -Theme.Space.xl, 0, Theme.Target.minTouch + Theme.Space.xs)
	bar.Position = UDim2.new(0.5, 0, 1, -Theme.Space.lg)
	local barBounds = Instance.new("UISizeConstraint")
	barBounds.MaxSize = Vector2.new(476, Theme.Target.minTouch + Theme.Space.xs)
	barBounds.Parent = bar
	bar.BackgroundColor3 = Theme.Colors.surfaceRaised
	bar.BackgroundTransparency = 0.02
	bar.BorderSizePixel = 0
	bar.ScrollBarThickness = 0
	bar.ScrollingDirection = Enum.ScrollingDirection.X
	bar.AutomaticCanvasSize = Enum.AutomaticSize.X
	bar.CanvasSize = UDim2.new()
	bar.ElasticBehavior = Enum.ElasticBehavior.Always
	Theme.applyCorner(bar, Theme.Radius.md)
	Theme.applyStroke(bar, Theme.Colors.strokeStrong, Theme.Stroke.hairline)
	bar.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, Theme.Space.xs)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = bar

	local function modeBtn(label: string, target: string)
		local b = Components.button(bar, target, label, UDim2.fromOffset(92, Theme.Target.minTouch))
		b.Activated:Connect(function()
			GameplayModeController.requestMode(target)
		end)
	end
	modeBtn("Manage", "Manager")
	modeBtn("Citizen", "Citizen")
	modeBtn("Drive", "Drive")
	modeBtn("Fly", "Fly")
	local gBtn = Components.button(bar, "Garage", "Garage", UDim2.fromOffset(92, Theme.Target.minTouch))
	gBtn.Activated:Connect(function()
		GameplayModeController.toggleGarage()
	end)

	modeLabel = Instance.new("TextLabel")
	modeLabel.Size = UDim2.fromOffset(160, 22)
	modeLabel.Position = UDim2.fromOffset(Theme.Space.md, Theme.Layout.topBarHeight + Theme.Space.md)
	modeLabel.BackgroundTransparency = 1
	modeLabel.TextColor3 = Theme.Colors.accent
	modeLabel.Font = Theme.Font.bold
	modeLabel.TextSize = Theme.TextSize.md
	modeLabel.TextXAlignment = Enum.TextXAlignment.Left
	modeLabel.Text = "Mode: Manager"
	modeLabel.Parent = gui

	promptLabel = Instance.new("TextLabel")
	promptLabel.AnchorPoint = Vector2.new(0.5, 1)
	promptLabel.Size = UDim2.fromOffset(0, 28)
	promptLabel.AutomaticSize = Enum.AutomaticSize.X
	promptLabel.Position = UDim2.new(0.5, 0, 1, -78)
	promptLabel.BackgroundColor3 = Theme.Colors.bgElevated
	promptLabel.BackgroundTransparency = 0.25
	promptLabel.TextColor3 = Theme.Colors.text
	promptLabel.Font = Theme.Font.medium
	promptLabel.TextSize = Theme.TextSize.sm
	promptLabel.Text = ""
	promptLabel.Visible = false
	Theme.applyCorner(promptLabel, Theme.Radius.sm)
	local pPad = Instance.new("UIPadding")
	pPad.PaddingLeft = UDim.new(0, 12)
	pPad.PaddingRight = UDim.new(0, 12)
	pPad.Parent = promptLabel
	promptLabel.Parent = gui

	vehicleHud = Instance.new("Frame")
	vehicleHud.Name = "VehicleHud"
	vehicleHud.Size = UDim2.fromOffset(200, 64)
	vehicleHud.Position = UDim2.new(1, -220, 1, -200)
	Theme.applyPanelStyle(vehicleHud, true)
	vehicleHud.Visible = false
	vehicleHud.Parent = gui
	speedLabel = Instance.new("TextLabel")
	speedLabel.Size = UDim2.new(1, -12, 0, 24)
	speedLabel.Position = UDim2.fromOffset(6, 8)
	speedLabel.BackgroundTransparency = 1
	speedLabel.TextColor3 = Theme.Colors.text
	speedLabel.Font = Theme.Font.mono
	speedLabel.TextSize = Theme.TextSize.md
	speedLabel.TextXAlignment = Enum.TextXAlignment.Left
	speedLabel.Text = "0 studs/s"
	speedLabel.Parent = vehicleHud
	flightLabel = Instance.new("TextLabel")
	flightLabel.Size = UDim2.new(1, -12, 0, 24)
	flightLabel.Position = UDim2.fromOffset(6, 34)
	flightLabel.BackgroundTransparency = 1
	flightLabel.TextColor3 = Theme.Colors.textDim
	flightLabel.Font = Theme.Font.mono
	flightLabel.TextSize = Theme.TextSize.sm
	flightLabel.TextXAlignment = Enum.TextXAlignment.Left
	flightLabel.Text = ""
	flightLabel.Parent = vehicleHud

	-- Garage panel
	garagePanel = Instance.new("Frame")
	garagePanel.Name = "GaragePanel"
	garagePanel.Size = UDim2.fromOffset(280, 252)
	garagePanel.Position = UDim2.new(0, Theme.Space.md, 0.5, -126)
	Theme.applyPanelStyle(garagePanel, true)
	garagePanel.Visible = false
	garagePanel.Parent = gui
	local gps = Instance.new("UIStroke")
	gps.Color = Theme.Colors.stroke
	gps.Parent = garagePanel
	local gt = Instance.new("TextLabel")
	gt.Size = UDim2.new(1, -16, 0, 24)
	gt.Position = UDim2.fromOffset(8, 8)
	gt.BackgroundTransparency = 1
	gt.Text = "City Garage"
	gt.Font = Theme.Font.bold
	gt.TextSize = Theme.TextSize.lg
	gt.TextColor3 = Theme.Colors.text
	gt.TextXAlignment = Enum.TextXAlignment.Left
	gt.Parent = garagePanel
	local gb = Instance.new("TextLabel")
	gb.Name = "Body"
	gb.Size = UDim2.new(1, -16, 0, 110)
	gb.Position = UDim2.fromOffset(8, 36)
	gb.BackgroundTransparency = 1
	gb.Text = "Loading…"
	gb.Font = Theme.Font.regular
	gb.TextSize = Theme.TextSize.sm
	gb.TextColor3 = Theme.Colors.textDim
	gb.TextXAlignment = Enum.TextXAlignment.Left
	gb.TextYAlignment = Enum.TextYAlignment.Top
	gb.TextWrapped = true
	gb.Parent = garagePanel
	local function garageAction(label: string, y: number, fn: () -> ())
		local b = Components.button(garagePanel, label, label, UDim2.new(1, -16, 0, Theme.Target.minTouch))
		b.Position = UDim2.fromOffset(8, y)
		b.Activated:Connect(fn)
	end
	garageAction("Buy personal car", 148, function()
		task.spawn(function()
			local ok, r = pcall(function()
				return remotes.PurchaseVehicle:InvokeServer()
			end)
			if not ok then
				Notify.push("Could not reach server; please try again", "error")
				return
			end
			Notify.push((r and r.message) or "Purchase", if r and r.ok then "success" else "error")
			refreshGaragePanel()
			if r and r.ok and r.vehicleId then
				local okEnter, enterRes = pcall(function()
					return remotes.EnterVehicle:InvokeServer(r.vehicleId)
				end)
				if okEnter and enterRes and enterRes.ok then
					mode = "Drive"
					updateHud()
				elseif not okEnter then
					Notify.push("Could not reach server; please try again", "error")
				elseif enterRes and enterRes.message then
					Notify.push(enterRes.message, "error")
				end
			end
		end)
	end)
	garageAction("Recover vehicle", 198, function()
		task.spawn(function()
			local ok, r = pcall(function()
				return remotes.RecoverVehicle:InvokeServer(nil)
			end)
			if not ok then
				Notify.push("Could not reach server; please try again", "error")
				return
			end
			Notify.push((r and r.message) or "Recover", if r and r.ok then "success" else "error")
			refreshGaragePanel()
		end)
	end)

	-- Citizen inspect panel
	citizenPanel = Instance.new("Frame")
	citizenPanel.Name = "CitizenPanel"
	citizenPanel.Size = UDim2.fromOffset(260, 160)
	citizenPanel.Position = UDim2.new(1, -276, 0.35, 0)
	Theme.applyPanelStyle(citizenPanel, true)
	citizenPanel.Visible = false
	citizenPanel.Parent = gui
	local ct = Instance.new("TextLabel")
	ct.Size = UDim2.new(1, -16, 0, 22)
	ct.Position = UDim2.fromOffset(8, 8)
	ct.BackgroundTransparency = 1
	ct.Text = "Citizen"
	ct.Font = Theme.Font.bold
	ct.TextSize = Theme.TextSize.md
	ct.TextColor3 = Theme.Colors.text
	ct.TextXAlignment = Enum.TextXAlignment.Left
	ct.Parent = citizenPanel
	citizenBody = Instance.new("TextLabel")
	citizenBody.Size = UDim2.new(1, -16, 1, -48)
	citizenBody.Position = UDim2.fromOffset(8, 32)
	citizenBody.BackgroundTransparency = 1
	citizenBody.Text = ""
	citizenBody.Font = Theme.Font.regular
	citizenBody.TextSize = Theme.TextSize.sm
	citizenBody.TextColor3 = Theme.Colors.textDim
	citizenBody.TextXAlignment = Enum.TextXAlignment.Left
	citizenBody.TextYAlignment = Enum.TextYAlignment.Top
	citizenBody.TextWrapped = true
	citizenBody.Parent = citizenPanel
	local closeC = Components.button(citizenPanel, "CloseCitizen", "Close", UDim2.fromOffset(64, Theme.Target.minTouch))
	closeC.Position = UDim2.new(1, -72, 1, -52)
	closeC.Activated:Connect(function()
		inspectedCitizenId = nil
		if citizenPanel then
			citizenPanel.Visible = false
		end
	end)

	modeHud = gui
	updateHud()
	-- Live-refresh tracked citizen routine status while the inspector panel is open.
	task.spawn(function()
		while gui.Parent do
			task.wait(0.6)
			if citizenPanel and citizenPanel.Visible and inspectedCitizenId and mode ~= "Manager" then
				local target = inspectedCitizenId
				local ok, result = pcall(function()
					return remotes.QueryCitizen:InvokeServer(target)
				end)
				if ok and result and result.ok and result.citizen and citizenBody and inspectedCitizenId == target then
					local c = result.citizen
					citizenBody.Text =
						string.format("%s\nPurpose: %s\nMood: %d / 100\n\n%s", c.displayName, c.purpose, c.mood, c.note)
				end
			end
		end
	end)
end

function GameplayModeController.applyMode(newMode: string, spawn: { x: number, y: number, z: number }?)
	mode = newMode
	if newMode ~= "Citizen" then
		sprinting = false
	end
	stopAircraftInput()
	syncCitizenSpeed()

	if newMode == "Manager" then
		setCharacterVisible(false)
		applyManagerCamera()
		PlacementController.setPlacementEnabled(true)
		pcall(function()
			PlacementController.setTool("None")
		end)
	else
		CameraController.setEnabled(false)
		setCharacterVisible(true)
		PlacementController.setPlacementEnabled(false)
		if spawn and player.Character then
			local hrp = player.Character:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				hrp.Anchored = false
				hrp.CFrame = CFrame.new(spawn.x, spawn.y, spawn.z)
			end
		end
		applyCitizenCamera()
		pcall(function()
			PlacementController.setTool("None")
		end)
	end

	if newMode == "Fly" then
		startAircraftInput()
	end

	if newMode == "Citizen" and not shownCitizenTip then
		shownCitizenTip = true
		Notify.push("Citizen mode: walk up to a door or vehicle to interact.", "info")
	end
	if citizenPanel and newMode == "Manager" then
		inspectedCitizenId = nil
		citizenPanel.Visible = false
	end

	updateHud()
	for _, cb in modeListeners do
		cb(newMode)
	end
end

local requestingMode = false
local interacting = false

function GameplayModeController.requestMode(target: string)
	if requestingMode or interacting then
		return
	end
	requestingMode = true
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.SetGameplayMode:InvokeServer(target)
		end)
		if not ok or not result or not result.ok then
			requestingMode = false
			Notify.push((ok and result and result.message) or "Could not switch modes. Try again.", "error")
			return
		end
		-- The server already positions the character on mode changes.
		GameplayModeController.applyMode(result.mode or target)
		if target ~= "Drive" and target ~= "Fly" then
			requestingMode = false
			return
		end

		local boarded, entry = pcall(function()
			local nearby = remotes.RequestNearestVehicle:InvokeServer(target)
			if not nearby or not nearby.ok or not nearby.vehicleId then
				return nearby
			end
			return remotes.EnterVehicle:InvokeServer(nearby.vehicleId)
		end)
		if boarded and entry and entry.ok then
			requestingMode = false
			Notify.push(entry.message or "Vehicle ready", "success")
			return
		end
		local returned, citizen = pcall(function()
			return remotes.SetGameplayMode:InvokeServer("Citizen")
		end)
		if returned and citizen and citizen.ok then
			GameplayModeController.applyMode("Citizen")
		end
		requestingMode = false
		Notify.push(
			if target == "Fly"
				then "Could not board an aircraft. Walk up to one and use its Pilot prompt."
				else "Could not board a car. Walk up to a parked one and use its Drive prompt.",
			"warning"
		)
	end)
end

local function boardNearbyVehicle(vehicleId: string)
	local ok, result = pcall(function()
		return remotes.EnterVehicle:InvokeServer(vehicleId)
	end)
	if not ok or not result or not result.ok then
		Notify.push((ok and result and result.message) or "Could not board this vehicle. Try again.", "warning")
		return
	end
	mode = if result.kind == "Car" then "Drive" else "Fly"
	if mode == "Fly" then
		startAircraftInput()
	end
	updateHud()
	Notify.push(result.message or "Vehicle ready", "success")
end

function GameplayModeController.tryInteract()
	if mode == "Manager" or requestingMode or interacting then
		return
	end
	if mode == "Citizen" and InteriorController.tryInteract() then
		return
	end
	interacting = true
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.ExitVehicle:InvokeServer()
		end)
		if not ok then
			interacting = false
			Notify.push("Could not reach the vehicle service. Try again.", "warning")
			return
		end
		if result and result.ok then
			interacting = false
			Notify.push("Exited vehicle", "info")
			GameplayModeController.requestMode("Citizen")
			return
		end
		local found, nearby = pcall(function()
			return remotes.RequestNearestVehicle:InvokeServer("Any")
		end)
		if found and nearby and nearby.ok and nearby.vehicleId then
			boardNearbyVehicle(nearby.vehicleId)
		else
			Notify.push("Move closer to a door or parked vehicle to interact.", "info")
		end
		interacting = false
	end)
end

function GameplayModeController.getMode(): string
	return mode
end

function GameplayModeController.isManager(): boolean
	return mode == "Manager"
end

function GameplayModeController.onModeChanged(cb: (string) -> ())
	table.insert(modeListeners, cb)
end

function GameplayModeController.shouldHideCharacter(): boolean
	return mode == "Manager"
end

function GameplayModeController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	InteriorController.init(remoteMap)
	local activePrompts: { [ProximityPrompt]: boolean } = {}
	local function bindPrompt(prompt: ProximityPrompt)
		if
			prompt.Name == "EnterInteriorPrompt"
			or prompt.Name == "ExitPrompt"
			or prompt.Name == "LiftPrompt"
			or prompt.Name == "GaragePrompt"
			or prompt.ActionText == GameplayModeConfig.DRIVE_PROMPT
			or prompt.ActionText == GameplayModeConfig.FLY_PROMPT
		then
			activePrompts[prompt] = true
			prompt.KeyboardKeyCode = Keybinds.key(if prompt.Name == "LiftPrompt" then "lift" else "interact")
		end
	end
	ProximityPromptService.PromptShown:Connect(bindPrompt)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		activePrompts[prompt] = nil
	end)
	Keybinds.changed:Connect(function()
		for prompt in activePrompts do
			bindPrompt(prompt)
		end
		updateHud()
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(keys)
	end)
	player:GetAttributeChangedSignal("RidingTrainId"):Connect(updateHud)
	buildModeHud()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or Keybinds.isCapturing() or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonX and mode == "Citizen" then
			InteriorController.tryInteract()
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			keys[input.KeyCode] = true
			if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				sprinting = true
				syncCitizenSpeed()
			elseif Keybinds.matches("mode", input.KeyCode) then
				if mode == "Manager" then
					GameplayModeController.requestMode("Citizen")
				else
					GameplayModeController.requestMode("Manager")
				end
			elseif Keybinds.matches("interact", input.KeyCode) then
				GameplayModeController.tryInteract()
			elseif mode ~= "Manager" and Keybinds.matches("garage", input.KeyCode) then
				GameplayModeController.toggleGarage()
			elseif Keybinds.matches("citizen", input.KeyCode) and mode ~= "Manager" then
				GameplayModeController.inspectNearestCitizen()
			elseif Keybinds.matches("perspective", input.KeyCode) and mode ~= "Manager" then
				firstPerson = not firstPerson
				applyCitizenCamera()
				Notify.push(if firstPerson then "First person" else "Third person", "info")
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			keys[input.KeyCode] = false
			if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
				sprinting = false
				syncCitizenSpeed()
			end
		end
	end)

	-- Handle prompts already present at join as well as streamed instances.
	ProximityPromptService.PromptTriggered:Connect(function(inst, who)
		if who ~= player or requestingMode or Keybinds.isCapturing() then
			return
		end
		if mode == "Citizen" and InteriorController.handlePrompt(inst) then
			return
		end
		if inst.Name == "GaragePrompt" then
			GameplayModeController.toggleGarage()
		elseif
			mode ~= "Manager"
			and (inst.ActionText == GameplayModeConfig.DRIVE_PROMPT or inst.ActionText == GameplayModeConfig.FLY_PROMPT)
		then
			local parent = inst.Parent
			if parent and parent:IsA("BasePart") then
				local model = parent.Parent
				if model and model:IsA("Model") then
					local vid = model:GetAttribute("VehicleId")
					if typeof(vid) == "string" and not interacting then
						interacting = true
						task.spawn(function()
							boardNearbyVehicle(vid)
							interacting = false
						end)
					end
				end
			end
		end
	end)

	-- Speed & Flight HUD
	RunService.RenderStepped:Connect(function()
		if not speedLabel or mode == "Manager" or mode == "Citizen" then
			return
		end
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local seat = if humanoid then humanoid.SeatPart else nil
		local seatModel = if seat and seat.Parent and seat.Parent:IsA("Model") then seat.Parent else nil
		if seatModel and seatModel:GetAttribute("VehicleKind") ~= nil then
			local kind = seatModel:GetAttribute("VehicleKind")
			local kmhAttr = seatModel:GetAttribute("SpeedKmh")
			local kmh = if typeof(kmhAttr) == "number" then kmhAttr else 0
			if kind == "Car" then
				local gearAttr = seatModel:GetAttribute("Gear")
				local gear = if typeof(gearAttr) == "string" then gearAttr else "N"
				speedLabel.Text = string.format("%d km/h · %s", kmh, gear)
				if flightLabel then
					flightLabel.Text = ""
				end
			else
				speedLabel.Text = string.format("%d km/h", kmh)
				if flightLabel then
					local readout = seatModel:GetAttribute("AircraftReadout")
					flightLabel.Text = if typeof(readout) == "string" then readout else ""
				end
			end
			return
		end
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			local spd = math.floor(hrp.AssemblyLinearVelocity.Magnitude * 1.65 + 0.5)
			speedLabel.Text = string.format("%d km/h", spd)
			if flightLabel then
				flightLabel.Text = if mode == "Fly"
					then string.format("Alt %d ft", math.floor(hrp.Position.Y * 3.28))
					else ""
			end
		end
	end)

	-- Hide backpack/playerlist still
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	debugLog("[GameplayModeController] Mode loop ready (M / F / mode bar)")
end

return GameplayModeController
