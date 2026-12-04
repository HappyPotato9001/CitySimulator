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

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)

local TrainHudController = {}

local player = Players.LocalPlayer
local seq = 0
local doorsRequested = true
local lightsOn = true
local touchThrottle = false
local touchBrake = false
local hornQueued = false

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
	panel.Size = UDim2.fromOffset(552, 82)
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

	local throttleBtn = makeBtn("Throttle", "Throttle", 80, Theme.Colors.accent)
	local brakeBtn = makeBtn("Brake", "Brake", 68, Theme.Colors.bgAlt)
	local stopBtn = makeBtn("Stop", "Stop", 56, Theme.Colors.warning)
	local doorsBtn = makeBtn("Doors", "Doors: Open", 88, Theme.Colors.bgAlt)
	local lightsBtn = makeBtn("Lights", "Lights: On", 84, Theme.Colors.bgAlt)
	local hornBtn = makeBtn("Horn", "Horn", 56, Theme.Colors.bgAlt)
	local exitBtn = makeBtn("Exit", "Exit", 56, Theme.Colors.danger)

	local function refreshTelemetry()
		local driving = player:GetAttribute("DrivingTrain") == true
		if driving then
			local modeText = if touchBrake then "Braking" elseif touchThrottle then "Power" else "Standby"
			local doorText = if doorsRequested then "Open" else "Shut"
			local lightText = if lightsOn then "On" else "Off"
			telemetryLabel.Text = string.format(
				"Driver · %s · Doors: %s · Lights: %s · W/S/Space/E/H/F",
				modeText,
				doorText,
				lightText
			)
		else
			telemetryLabel.Text = "Passenger · Express Shuttle · Press F, Exit or B to leave"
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
		elseif player:GetAttribute("DrivingTrain") == true then
			if input.KeyCode == Enum.KeyCode.ButtonX or input.KeyCode == Enum.KeyCode.E then
				toggleDoors()
			elseif input.KeyCode == Enum.KeyCode.ButtonY or input.KeyCode == Enum.KeyCode.H then
				hornQueued = true
			end
		end
	end)

	local function refreshVisibility()
		local riding = player:GetAttribute("RidingTrainId") ~= nil
		local driving = player:GetAttribute("DrivingTrain") == true
		panel.Visible = riding
		throttleBtn.Visible = driving
		brakeBtn.Visible = driving
		stopBtn.Visible = driving
		doorsBtn.Visible = driving
		lightsBtn.Visible = driving
		hornBtn.Visible = driving
		refreshTelemetry()
	end
	player:GetAttributeChangedSignal("RidingTrainId"):Connect(refreshVisibility)
	player:GetAttributeChangedSignal("DrivingTrain"):Connect(refreshVisibility)
	refreshVisibility()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		if player:GetAttribute("DrivingTrain") ~= true then
			return
		end
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		elapsed = 0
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
