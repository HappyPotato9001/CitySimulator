--!strict
--[[
	Phase 11 — client mode state machine: Manager / Citizen / Drive / Fly.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)

local CameraController = require(script.Parent.CameraController)
local PlacementController = require(script.Parent.PlacementController)
local Notify = require(script.Parent.Parent.UI.Notify)

local GameplayModeController = {}

local player = Players.LocalPlayer
local remotes: Remotes.RemoteMap
local mode = "Manager"
local characterHidden = true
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
local modeListeners: { (string) -> () } = {}
local shownCitizenTip = false

local function setCharacterVisible(visible: boolean)
	local character = player.Character
	if not character then
		return
	end
	characterHidden = not visible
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
		if keys[Enum.KeyCode.W] then
			throttle += 1
		end
		if keys[Enum.KeyCode.S] then
			throttle -= 1
		end
		if keys[Enum.KeyCode.A] then
			yaw -= 1
		end
		if keys[Enum.KeyCode.D] then
			yaw += 1
		end
		if keys[Enum.KeyCode.Q] then
			roll -= 1
		end
		if keys[Enum.KeyCode.E] then
			roll += 1
		end
		if keys[Enum.KeyCode.Space] or keys[Enum.KeyCode.LeftShift] then
			ascend += if keys[Enum.KeyCode.LeftShift] then -1 else 1
		end
		-- Pitch from mouse or I/K
		if keys[Enum.KeyCode.I] then
			pitch += 1
		end
		if keys[Enum.KeyCode.K] then
			pitch -= 1
		end
		remotes.AircraftInput:FireServer(throttle, pitch, yaw, roll, ascend)
	end)
end

local function updateHud()
	if modeLabel then
		modeLabel.Text = "Mode: " .. mode
	end
	if vehicleHud then
		vehicleHud.Visible = mode == "Drive" or mode == "Fly"
	end
	if promptLabel then
		if mode == "Manager" then
			promptLabel.Text = "Press M or Mode button → Citizen"
		elseif mode == "Citizen" then
			promptLabel.Text = "WASD walk · F interact · C citizen · G garage · V camera · M Manager"
		elseif mode == "Drive" then
			promptLabel.Text = "WASD drive · Space brake · F exit · G garage · M Manager"
		elseif mode == "Fly" then
			promptLabel.Text = "WASD move · Space up · Shift down · I/K pitch · Q/E roll · F exit"
		end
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
			if citizenPanel and citizenBody then
				citizenPanel.Visible = true
				citizenBody.Text = string.format(
					"%s\nPurpose: %s\nMood: %d / 100\n\n%s",
					c.displayName,
					c.purpose,
					c.mood,
					c.note
				)
			end
			Notify.push(c.displayName .. " — " .. c.purpose, "info")
		else
			Notify.push((result and result.message) or "No citizen nearby", "warning")
		end
	end)
end

local function buildModeHud()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GameplayModeHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.Parent = player:WaitForChild("PlayerGui")

	local bar = Instance.new("Frame")
	bar.Name = "ModeBar"
	bar.Size = UDim2.fromOffset(420, 40)
	-- Sit above Phase 15 construction dock (dock ~56px + pad)
	bar.Position = UDim2.new(0.5, -210, 1, -120)
	bar.BackgroundColor3 = Theme.Colors.bgPanel
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, Theme.Radius.md)
	corner.Parent = bar
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.stroke
	stroke.Parent = bar
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = bar

	local function modeBtn(label: string, target: string)
		local b = Instance.new("TextButton")
		b.Name = target
		b.Size = UDim2.fromOffset(90, 28)
		b.BackgroundColor3 = Theme.Colors.bgAlt
		b.TextColor3 = Theme.Colors.text
		b.Font = Theme.Font.medium
		b.TextSize = Theme.TextSize.sm
		b.Text = label
		b.BorderSizePixel = 0
		b.Parent = bar
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, Theme.Radius.sm)
		c.Parent = b
		b.MouseButton1Click:Connect(function()
			GameplayModeController.requestMode(target)
		end)
	end
	modeBtn("Manage", "Manager")
	modeBtn("Citizen", "Citizen")
	modeBtn("Drive", "Drive")
	modeBtn("Fly", "Fly")
	local gBtn = Instance.new("TextButton")
	gBtn.Name = "Garage"
	gBtn.Size = UDim2.fromOffset(90, 28)
	gBtn.BackgroundColor3 = Theme.Colors.bgAlt
	gBtn.TextColor3 = Theme.Colors.text
	gBtn.Font = Theme.Font.medium
	gBtn.TextSize = Theme.TextSize.sm
	gBtn.Text = "Garage"
	gBtn.BorderSizePixel = 0
	gBtn.Parent = bar
	local gc = Instance.new("UICorner")
	gc.CornerRadius = UDim.new(0, Theme.Radius.sm)
	gc.Parent = gBtn
	gBtn.MouseButton1Click:Connect(function()
		GameplayModeController.toggleGarage()
	end)

	bar.Size = UDim2.fromOffset(520, 40)
	bar.Position = UDim2.new(0.5, -260, 1, -120)

	modeLabel = Instance.new("TextLabel")
	modeLabel.Size = UDim2.fromOffset(160, 22)
	modeLabel.Position = UDim2.new(0, 12, 0, 56)
	modeLabel.BackgroundTransparency = 1
	modeLabel.TextColor3 = Theme.Colors.accent
	modeLabel.Font = Theme.Font.bold
	modeLabel.TextSize = Theme.TextSize.md
	modeLabel.TextXAlignment = Enum.TextXAlignment.Left
	modeLabel.Text = "Mode: Manager"
	modeLabel.Parent = gui

	promptLabel = Instance.new("TextLabel")
	promptLabel.Size = UDim2.new(0.5, 0, 0, 20)
	promptLabel.Position = UDim2.new(0.25, 0, 1, -160)
	promptLabel.BackgroundTransparency = 1
	promptLabel.TextColor3 = Theme.Colors.textDim
	promptLabel.Font = Theme.Font.regular
	promptLabel.TextSize = Theme.TextSize.sm
	promptLabel.Text = ""
	promptLabel.Parent = gui

	vehicleHud = Instance.new("Frame")
	vehicleHud.Name = "VehicleHud"
	vehicleHud.Size = UDim2.fromOffset(200, 64)
	vehicleHud.Position = UDim2.new(1, -220, 1, -200)
	vehicleHud.BackgroundColor3 = Theme.Colors.bgPanel
	vehicleHud.BackgroundTransparency = 0.2
	vehicleHud.Visible = false
	vehicleHud.BorderSizePixel = 0
	vehicleHud.Parent = gui
	local vc = Instance.new("UICorner")
	vc.CornerRadius = UDim.new(0, Theme.Radius.md)
	vc.Parent = vehicleHud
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
	garagePanel.Size = UDim2.fromOffset(280, 220)
	garagePanel.Position = UDim2.new(0, 16, 0.5, -110)
	garagePanel.BackgroundColor3 = Theme.Colors.bgPanel
	garagePanel.BackgroundTransparency = 0.08
	garagePanel.Visible = false
	garagePanel.BorderSizePixel = 0
	garagePanel.Parent = gui
	local gpc = Instance.new("UICorner")
	gpc.CornerRadius = UDim.new(0, Theme.Radius.md)
	gpc.Parent = garagePanel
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
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -16, 0, 28)
		b.Position = UDim2.new(0, 8, 0, y)
		b.BackgroundColor3 = Theme.Colors.bgActive
		b.TextColor3 = Theme.Colors.text
		b.Font = Theme.Font.medium
		b.TextSize = Theme.TextSize.sm
		b.Text = label
		b.BorderSizePixel = 0
		b.Parent = garagePanel
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, Theme.Radius.sm)
		c.Parent = b
		b.MouseButton1Click:Connect(fn)
	end
	garageAction("Buy personal car", 150, function()
		task.spawn(function()
			local r = remotes.PurchaseVehicle:InvokeServer()
			Notify.push((r and r.message) or "Purchase", if r and r.ok then "success" else "error")
			refreshGaragePanel()
			if r and r.ok and r.vehicleId then
				remotes.EnterVehicle:InvokeServer(r.vehicleId)
				mode = "Drive"
				updateHud()
			end
		end)
	end)
	garageAction("Recover vehicle", 182, function()
		task.spawn(function()
			local r = remotes.RecoverVehicle:InvokeServer(nil)
			Notify.push((r and r.message) or "Recover", if r and r.ok then "success" else "error")
			refreshGaragePanel()
		end)
	end)

	-- Citizen inspect panel
	citizenPanel = Instance.new("Frame")
	citizenPanel.Name = "CitizenPanel"
	citizenPanel.Size = UDim2.fromOffset(260, 160)
	citizenPanel.Position = UDim2.new(1, -280, 0.35, 0)
	citizenPanel.BackgroundColor3 = Theme.Colors.bgPanel
	citizenPanel.BackgroundTransparency = 0.08
	citizenPanel.Visible = false
	citizenPanel.BorderSizePixel = 0
	citizenPanel.Parent = gui
	local cpc = Instance.new("UICorner")
	cpc.CornerRadius = UDim.new(0, Theme.Radius.md)
	cpc.Parent = citizenPanel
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
	local closeC = Instance.new("TextButton")
	closeC.Size = UDim2.fromOffset(50, 22)
	closeC.Position = UDim2.new(1, -58, 1, -28)
	closeC.BackgroundColor3 = Theme.Colors.bgAlt
	closeC.Text = "Close"
	closeC.TextColor3 = Theme.Colors.text
	closeC.Font = Theme.Font.medium
	closeC.TextSize = Theme.TextSize.xs
	closeC.BorderSizePixel = 0
	closeC.Parent = citizenPanel
	closeC.MouseButton1Click:Connect(function()
		if citizenPanel then
			citizenPanel.Visible = false
		end
	end)

	modeHud = gui
	updateHud()
end

function GameplayModeController.applyMode(newMode: string, spawn: { x: number, y: number, z: number }?)
	mode = newMode
	stopAircraftInput()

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
		Notify.push("Citizen Mode: walk the city · F interact · C inspect people · G garage", "info")
	end
	if citizenPanel and newMode == "Manager" then
		citizenPanel.Visible = false
	end

	updateHud()
	for _, cb in modeListeners do
		cb(newMode)
	end
end

function GameplayModeController.requestMode(target: string)
	task.spawn(function()
		local ok, result = pcall(function()
			return remotes.SetGameplayMode:InvokeServer(target)
		end)
		if ok and result and result.ok then
			GameplayModeController.applyMode(result.mode or target, result.spawn)
			-- Auto-enter nearest vehicle when requesting Drive/Fly
			if target == "Drive" or target == "Fly" then
				task.wait(0.35)
				local idResult = remotes.RequestNearestVehicle:InvokeServer(target)
				if idResult and idResult.ok and idResult.vehicleId then
					local enter = remotes.EnterVehicle:InvokeServer(idResult.vehicleId)
					if enter and enter.ok then
						Notify.push(enter.message or "Entered", "success")
						if enter.kind == "Heli" or enter.kind == "Plane" then
							mode = "Fly"
							startAircraftInput()
							updateHud()
						else
							mode = "Drive"
							updateHud()
						end
					else
						Notify.push((enter and enter.message) or "No vehicle nearby — walk to a car/pad", "warning")
					end
				else
					Notify.push((idResult and idResult.message) or "Spawn near cars (center-south) or helipad", "info")
				end
			end
			Notify.push("Switched to " .. target, "info")
		else
			Notify.push((result and result.message) or "Mode switch failed", "error")
		end
	end)
end

function GameplayModeController.tryInteract()
	if mode == "Manager" then
		return
	end
	task.spawn(function()
		-- If in vehicle, exit
		local exit = remotes.ExitVehicle:InvokeServer()
		if exit and exit.ok then
			Notify.push("Exited vehicle", "info")
			GameplayModeController.requestMode("Citizen")
			return
		end
		local exitInt = remotes.ExitInterior:InvokeServer()
		if exitInt and exitInt.ok then
			Notify.push("Back on the street", "info")
			return
		end
		-- Enter nearest vehicle
		local idResult = remotes.RequestNearestVehicle:InvokeServer("Any")
		if idResult and idResult.ok and idResult.vehicleId then
			local enter = remotes.EnterVehicle:InvokeServer(idResult.vehicleId)
			if enter and enter.ok then
				Notify.push(enter.message or "Entered", "success")
				if enter.kind == "Car" then
					mode = "Drive"
				else
					mode = "Fly"
					startAircraftInput()
				end
				updateHud()
				return
			end
		end
		Notify.push("Nothing to interact with — approach a car, aircraft, or building entrance", "info")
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
	buildModeHud()

	remotes.GameplayModeChanged.OnClientEvent:Connect(function(payload)
		if typeof(payload) == "table" and typeof(payload.mode) == "string" then
			GameplayModeController.applyMode(payload.mode, payload.spawn)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if input.UserInputType == Enum.UserInputType.Keyboard then
			keys[input.KeyCode] = true
			if input.KeyCode == Enum.KeyCode.M then
				if mode == "Manager" then
					GameplayModeController.requestMode("Citizen")
				else
					GameplayModeController.requestMode("Manager")
				end
			elseif input.KeyCode == Enum.KeyCode.F then
				GameplayModeController.tryInteract()
			elseif input.KeyCode == Enum.KeyCode.G then
				GameplayModeController.toggleGarage()
			elseif input.KeyCode == Enum.KeyCode.C and mode ~= "Manager" then
				GameplayModeController.inspectNearestCitizen()
			elseif input.KeyCode == Enum.KeyCode.V and mode ~= "Manager" then
				firstPerson = not firstPerson
				applyCitizenCamera()
				Notify.push(if firstPerson then "First person" else "Third person", "info")
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Keyboard then
			keys[input.KeyCode] = false
		end
	end)

	-- ProximityPrompt wiring
	Workspace.DescendantAdded:Connect(function(inst)
		if inst:IsA("ProximityPrompt") then
			inst.Triggered:Connect(function(who)
				if who ~= player then
					return
				end
				if inst.Name == "EnterInteriorPrompt" then
					local bid = inst:GetAttribute("BuildingId")
					if typeof(bid) == "string" then
						task.spawn(function()
							local r = remotes.EnterInterior:InvokeServer(bid)
							Notify.push((r and r.message) or "Enter", if r and r.ok then "success" else "error")
						end)
					end
				elseif inst.Name == "ExitPrompt" then
					task.spawn(function()
						local r = remotes.ExitInterior:InvokeServer()
						Notify.push((r and r.message) or "Exit", if r and r.ok then "success" else "error")
					end)
				elseif inst.Name == "GaragePrompt" then
					GameplayModeController.toggleGarage()
				elseif inst.ActionText == GameplayModeConfig.DRIVE_PROMPT or inst.ActionText == GameplayModeConfig.FLY_PROMPT then
					local parent = inst.Parent
					if parent and parent:IsA("BasePart") then
						local model = parent.Parent
						if model and model:IsA("Model") then
							local vid = model:GetAttribute("VehicleId")
							if typeof(vid) == "string" then
								task.spawn(function()
									local r = remotes.EnterVehicle:InvokeServer(vid)
									if r and r.ok then
										Notify.push(r.message or "Entered", "success")
										if r.kind == "Car" then
											mode = "Drive"
										else
											mode = "Fly"
											startAircraftInput()
										end
										updateHud()
									else
										Notify.push((r and r.message) or "Failed", "error")
									end
								end)
							end
						end
					end
				end
			end)
		end
	end)

	-- Speed HUD
	RunService.RenderStepped:Connect(function()
		if not speedLabel or mode == "Manager" or mode == "Citizen" then
			return
		end
		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp and hrp:IsA("BasePart") then
			local spd = hrp.AssemblyLinearVelocity.Magnitude
			speedLabel.Text = string.format("%.0f studs/s", spd)
			if flightLabel then
				flightLabel.Text = string.format("Alt %.0f", hrp.Position.Y)
			end
		end
	end)

	-- Hide backpack/playerlist still
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)

	print("[GameplayModeController] Mode loop ready (M / F / mode bar)")
end

return GameplayModeController
