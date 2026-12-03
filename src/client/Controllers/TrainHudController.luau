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
	panel.Size = UDim2.fromOffset(470, 56)
	panel.BackgroundColor3 = Theme.Colors.panel
	panel.BackgroundTransparency = 0.08
	panel.Visible = false
	panel.ZIndex = 30
	panel.Parent = cityHud
	Theme.addCorner(panel, Theme.Radius.md)
	Theme.addStroke(panel, Theme.Colors.border)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = panel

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
		btn.Parent = panel
		Theme.addCorner(btn, Theme.Radius.sm)
		return btn
	end

	local throttleBtn = makeBtn("Throttle", "Throttle", 86, Theme.Colors.accent)
	local brakeBtn = makeBtn("Brake", "Brake", 76, Theme.Colors.surface)
	local stopBtn = makeBtn("Stop", "Stop", 64, Theme.Colors.warning)
	local doorsBtn = makeBtn("Doors", "Doors", 74, Theme.Colors.surface)
	local hornBtn = makeBtn("Horn", "Horn", 64, Theme.Colors.surface)
	local exitBtn = makeBtn("Exit", "Exit", 64, Theme.Colors.danger)

	throttleBtn.MouseButton1Down:Connect(function()
		touchThrottle = true
	end)
	throttleBtn.MouseButton1Up:Connect(function()
		touchThrottle = false
	end)
	throttleBtn.MouseLeave:Connect(function()
		touchThrottle = false
	end)

	brakeBtn.MouseButton1Down:Connect(function()
		touchBrake = true
	end)
	brakeBtn.MouseButton1Up:Connect(function()
		touchBrake = false
	end)
	brakeBtn.MouseLeave:Connect(function()
		touchBrake = false
	end)

	stopBtn.MouseButton1Click:Connect(function()
		touchThrottle = false
		touchBrake = true
		task.delay(0.6, function()
			touchBrake = false
		end)
	end)

	doorsBtn.MouseButton1Click:Connect(function()
		doorsRequested = not doorsRequested
		doorsBtn.Text = if doorsRequested then "Doors: Open" else "Doors: Shut"
	end)

	hornBtn.MouseButton1Click:Connect(function()
		hornQueued = true
	end)

	exitBtn.MouseButton1Click:Connect(function()
		touchThrottle = false
		touchBrake = false
		task.spawn(function()
			pcall(function()
				return remotes.ExitVehicle:InvokeServer()
			end)
		end)
	end)

	local function refreshVisibility()
		local riding = player:GetAttribute("RidingTrainId") ~= nil
		local driving = player:GetAttribute("DrivingTrain") == true
		panel.Visible = riding
		throttleBtn.Visible = driving
		brakeBtn.Visible = driving
		stopBtn.Visible = driving
		doorsBtn.Visible = driving
		hornBtn.Visible = driving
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
		local wDown = UserInputService:IsKeyDown(Enum.KeyCode.W) and not UserInputService:GetFocusedTextBox()
		local sDown = UserInputService:IsKeyDown(Enum.KeyCode.S) and not UserInputService:GetFocusedTextBox()
		local throttle = if touchThrottle or wDown then 1 else 0
		local brake = if touchBrake or sDown then 1 else 0
		seq += 1
		local horn = hornQueued
		hornQueued = false
		remotes.TrainControl:FireServer(seq, throttle, brake, doorsRequested, lightsOn, horn)
	end)
end

return TrainHudController
