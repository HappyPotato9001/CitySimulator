--!strict
--[[
	Stage 3 — Compact train driving / riding HUD inside the existing CityHUD.
	Mounts only when ReleaseConfig.ENABLE_TRAINS is true and the player has
	RidingTrainId set. All controls >= 44x44 px with an always-visible Exit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Components = require(script.Parent.Parent.UI.Components)

local TrainHudController = {}

local player = Players.LocalPlayer
local seq = 0
local doorsRequested = true
local lightsOn = true
local touchThrottle = false
local touchBrake = false
local hornQueued = false
local camMode: "Cab" | "Chase" = "Cab"
local camBound = false
local boardingBusy = false

local function setCharacterHidden(hidden: boolean)
	local char = player.Character
	if not char then
		return
	end
	local mod = if hidden then 1 else 0
	for _, desc in char:GetDescendants() do
		if desc:IsA("BasePart") or desc:IsA("Decal") then
			desc.LocalTransparencyModifier = mod
		end
	end
end

local function findActiveTrains(): (Model?, Model?)
	local city = Workspace:FindFirstChild("City")
	local rail = if city then city:FindFirstChild("Rail") else nil
	local trainsFolder = if rail then rail:FindFirstChild("Trains") else nil
	if not trainsFolder then
		return nil, nil
	end
	local lead = trainsFolder:FindFirstChild("RailPowerCar")
	local coach = trainsFolder:FindFirstChild("RailTrailerCar")
	return if lead and lead:IsA("Model") then lead else nil, if coach and coach:IsA("Model") then coach else nil
end

local function restoreCamera()
	if camBound then
		camBound = false
		pcall(function()
			RunService:UnbindFromRenderStep("TrainCabCamera")
		end)
	end
	setCharacterHidden(false)
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Custom
	end
end

function TrainHudController.init(remotes: Remotes.RemoteMap)
	if not ReleaseConfig.ENABLE_TRAINS then
		return
	end

	local playerGui = player:WaitForChild("PlayerGui")
	local cityHud = playerGui:WaitForChild("CityHUD", 30)
	if not cityHud then
		return
	end

	local panel = Instance.new("Frame")
	panel.Name = "TrainDrivingBar"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -104)
	panel.Size = UDim2.fromOffset(640, 82)
	panel.BackgroundColor3 = Theme.Colors.bgPanel
	panel.BackgroundTransparency = Theme.Transparency.panel
	panel.Visible = false
	panel.ZIndex = 30
	panel.Parent = cityHud
	Theme.applyCorner(panel, Theme.Radius.md)
	Theme.applyStroke(panel, Theme.Colors.stroke, Theme.Stroke.hairline)

	local telemetryLabel = Instance.new("TextLabel")
	telemetryLabel.Name = "Telemetry"
	telemetryLabel.BackgroundTransparency = 1
	telemetryLabel.Position = UDim2.fromOffset(10, 4)
	telemetryLabel.Size = UDim2.new(1, -20, 0, 20)
	telemetryLabel.Font = Theme.Font.medium
	telemetryLabel.TextSize = Theme.TextSize.caption
	telemetryLabel.TextColor3 = Theme.Colors.textDim
	telemetryLabel.Text = "Train Cab"
	telemetryLabel.TextXAlignment = Enum.TextXAlignment.Left
	telemetryLabel.ZIndex = 31
	telemetryLabel.Parent = panel

	local buttonRow = Instance.new("Frame")
	buttonRow.Name = "ButtonRow"
	buttonRow.BackgroundTransparency = 1
	buttonRow.Position = UDim2.fromOffset(6, 28)
	buttonRow.Size = UDim2.new(1, -12, 0, 48)
	buttonRow.ZIndex = 31
	buttonRow.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = buttonRow

	local function makeBtn(name: string, text: string, width: number, color: Color3): TextButton
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.fromOffset(width, 44)
		btn.BackgroundColor3 = color
		btn.TextColor3 = Theme.Colors.text
		btn.Font = Theme.Font.bold
		btn.TextSize = Theme.TextSize.sm
		btn.Text = text
		btn.AutoButtonColor = true
		btn.ZIndex = 31
		btn.Parent = buttonRow
		Theme.applyCorner(btn, Theme.Radius.sm)
		return btn
	end

	local throttleBtn = makeBtn("Throttle", "Throttle", 78, Theme.Colors.accent)
	local brakeBtn = makeBtn("Brake", "Brake", 66, Theme.Colors.bgAlt)
	local stopBtn = makeBtn("Stop", "Stop", 54, Theme.Colors.warning)
	local doorsBtn = makeBtn("Doors", "Doors: Open", 88, Theme.Colors.bgAlt)
	local lightsBtn = makeBtn("Lights", "Lights: On", 80, Theme.Colors.bgAlt)
	local hornBtn = makeBtn("Horn", "Horn", 54, Theme.Colors.bgAlt)
	local viewBtn = makeBtn("View", "View: Cab", 84, Theme.Colors.bgAlt)
	local exitBtn = makeBtn("Exit", "Exit", 54, Theme.Colors.danger)

	local driveBtn =
		Components.button(cityHud, "DriveTrainPromptBtn", "Drive Train", UDim2.fromOffset(168, 48), "primary")
	driveBtn.AnchorPoint = Vector2.new(0.5, 1)
	driveBtn.Position = UDim2.new(0.5, 0, 1, -104)
	driveBtn.Visible = false
	driveBtn.ZIndex = 32

	driveBtn.Activated:Connect(function()
		if boardingBusy then
			return
		end
		boardingBusy = true
		driveBtn.Active = false
		driveBtn.Text = "Boarding…"
		task.spawn(function()
			pcall(function()
				return remotes.EnterVehicle:InvokeServer("train")
			end)
			boardingBusy = false
			driveBtn.Active = true
			driveBtn.Text = "Drive Train"
		end)
	end)

	local function refreshTelemetry()
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		local lead = findActiveTrains()
		local spd = if lead then (lead:GetAttribute("TrainSpeed") :: number?) or 0 else 0
		local openNow = if lead then lead:GetAttribute("TrainDoorsOpen") == true else doorsRequested
		if driving then
			local modeText = if touchBrake then "Braking" elseif touchThrottle then "Power" else "Standby"
			local doorText = if openNow then "Open" else "Shut"
			telemetryLabel.Text = string.format(
				"Driver · %.0f st/s · %s · Doors: %s · View: %s (V) · W/S/Space/E/H/F",
				spd,
				modeText,
				doorText,
				camMode
			)
		else
			telemetryLabel.Text =
				string.format("Passenger · %.0f st/s · View: %s (V) · Press F, Exit or B to leave", spd, camMode)
		end
	end

	throttleBtn.MouseButton1Down:Connect(function()
		touchThrottle = true
		refreshTelemetry()
	end)
	throttleBtn.MouseButton1Up:Connect(function()
		touchThrottle = false
		refreshTelemetry()
	end)
	throttleBtn.MouseLeave:Connect(function()
		touchThrottle = false
		refreshTelemetry()
	end)

	brakeBtn.MouseButton1Down:Connect(function()
		touchBrake = true
		refreshTelemetry()
	end)
	brakeBtn.MouseButton1Up:Connect(function()
		touchBrake = false
		refreshTelemetry()
	end)
	brakeBtn.MouseLeave:Connect(function()
		touchBrake = false
		refreshTelemetry()
	end)

	stopBtn.MouseButton1Click:Connect(function()
		touchThrottle = false
		touchBrake = true
		refreshTelemetry()
		task.delay(0.6, function()
			touchBrake = false
			refreshTelemetry()
		end)
	end)

	local function toggleDoors()
		doorsRequested = not doorsRequested
		doorsBtn.Text = if doorsRequested then "Doors: Open" else "Doors: Shut"
		refreshTelemetry()
	end

	doorsBtn.MouseButton1Click:Connect(toggleDoors)

	lightsBtn.MouseButton1Click:Connect(function()
		lightsOn = not lightsOn
		lightsBtn.Text = if lightsOn then "Lights: On" else "Lights: Off"
		refreshTelemetry()
	end)

	hornBtn.MouseButton1Click:Connect(function()
		hornQueued = true
	end)

	local function exitTrain()
		touchThrottle = false
		touchBrake = false
		task.spawn(function()
			pcall(function()
				return remotes.ExitVehicle:InvokeServer()
			end)
		end)
	end

	local function toggleView()
		camMode = if camMode == "Cab" then "Chase" else "Cab"
		viewBtn.Text = "View: " .. camMode
		refreshTelemetry()
	end

	viewBtn.MouseButton1Click:Connect(toggleView)

	exitBtn.MouseButton1Click:Connect(exitTrain)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then
			return
		end
		if player:GetAttribute("RidingTrainId") == nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.ButtonB or input.KeyCode == Enum.KeyCode.F then
			exitTrain()
		elseif input.KeyCode == Enum.KeyCode.V then
			toggleView()
		elseif player:GetAttribute("DrivingTrain") == true then
			if input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.E then
				toggleDoors()
			elseif input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.H then
				hornQueued = true
			end
		end
	end)

	local function bindCabCamera()
		if camBound then
			return
		end
		camBound = true
		RunService:BindToRenderStep("TrainCabCamera", Enum.RenderPriority.Camera.Value + 1, function()
			if player:GetAttribute("RidingTrainId") == nil then
				restoreCamera()
				return
			end
			local lead = findActiveTrains()
			local cam = Workspace.CurrentCamera
			if not lead or not lead.PrimaryPart or not cam then
				restoreCamera()
				return
			end
			local leadCf = lead.PrimaryPart.CFrame
			local dir = (lead:GetAttribute("TrainDirection") :: number?) or 1
			local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
			cam.CameraType = Enum.CameraType.Scriptable
			if camMode == "Cab" and driving then
				setCharacterHidden(true)
				local eye = (leadCf * CFrame.new(0, 1.35, -9.0 * dir)).Position
				local look = (leadCf * CFrame.new(0, 0.85, -36 * dir)).Position
				cam.CFrame = CFrame.lookAt(eye, look)
			else
				setCharacterHidden(false)
				local camPos = (leadCf * CFrame.new(0, 14, 34 * dir)).Position
				cam.CFrame = CFrame.lookAt(camPos, leadCf.Position + Vector3.new(0, 3, 0))
			end
		end)
	end

	local function refreshVisibility()
		local riding = player:GetAttribute("RidingTrainId") ~= nil
		local driving = player:GetAttribute("DrivingTrain") == true or player:GetAttribute("IsTrainDriver") == true
		panel.Visible = riding
		throttleBtn.Visible = driving
		brakeBtn.Visible = driving
		stopBtn.Visible = driving
		doorsBtn.Visible = driving
		lightsBtn.Visible = driving
		hornBtn.Visible = driving
		viewBtn.Visible = riding
		if riding then
			driveBtn.Visible = false
			camMode = if driving then "Cab" else "Chase"
			viewBtn.Text = "View: " .. camMode
			bindCabCamera()
		else
			restoreCamera()
		end
		refreshTelemetry()
	end
	player:GetAttributeChangedSignal("RidingTrainId"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("DrivingTrain"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("IsTrainDriver"):Connect(refreshVisibility)
	player.CharacterAdded:Connect(function()
		if player:GetAttribute("RidingTrainId") == nil then
			restoreCamera()
		end
	end)
	refreshVisibility()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0

		local riding = player:GetAttribute("RidingTrainId") ~= nil
		if riding then
			refreshTelemetry()
		else
			-- Show prominent Drive Train button when stopped nearby in Citizen mode
			local lead, coach = findActiveTrains()
			local showDrive = false
			if lead and lead.PrimaryPart and player.Character then
				local hrp = player.Character:FindFirstChild("HumanoidRootPart")
				if hrp and hrp:IsA("BasePart") then
					local d1 = (hrp.Position - lead.PrimaryPart.Position).Magnitude
					local d2 = if coach and coach.PrimaryPart
						then (hrp.Position - coach.PrimaryPart.Position).Magnitude
						else math.huge
					local doorsOpen = lead:GetAttribute("TrainDoorsOpen") == true
					local spd = (lead:GetAttribute("TrainSpeed") :: number?) or 0
					if math.min(d1, d2) <= 28 and doorsOpen and spd <= 0.1 then
						showDrive = true
					end
				end
			end
			driveBtn.Visible = showDrive
		end

		if player:GetAttribute("DrivingTrain") ~= true then
			return
		end
		local focused = UserInputService:GetFocusedTextBox() ~= nil
		local wDown = not focused and UserInputService:IsKeyDown(Enum.KeyCode.W)
		local sDown = not focused
			and (UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Space))
		local throttle = if touchThrottle or wDown then 1 else 0
		local brake = if touchBrake or sDown then 1 else 0
		seq += 1
		local horn = hornQueued
		hornQueued = false
		remotes.TrainControl:FireServer(seq, throttle, brake, doorsRequested, lightsOn, horn)
	end)
end

return TrainHudController
