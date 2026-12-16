--!strict
--[[
	City Simulator — Client bootstrap.
	Hardened: timed waits, safe requires, UI still mounts if optional systems fail.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local function showStartupError(message: string, onRetry: (() -> boolean)?)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui", 5)
	if not playerGui or playerGui:FindFirstChild("CityStartupError") then
		return
	end
	local themeOk, Theme = pcall(function()
		local sharedFolder = ReplicatedStorage:FindFirstChild("Shared")
		local themeMod = if sharedFolder then sharedFolder:FindFirstChild("Theme") else nil
		return if themeMod then require(themeMod) else nil
	end)
	local colors = if themeOk and Theme then Theme.Colors else nil
	local fonts = if themeOk and Theme then Theme.Font else nil
	local sizes = if themeOk and Theme then Theme.TextSize else nil

	local errorGui = Instance.new("ScreenGui")
	errorGui.Name = "CityStartupError"
	errorGui.ResetOnSpawn = false
	errorGui.IgnoreGuiInset = true
	errorGui.ScreenInsets = Enum.ScreenInsets.None
	errorGui.DisplayOrder = 1100

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = if colors then colors.bg else Color3.fromRGB(16, 18, 22)
	backdrop.BorderSizePixel = 0
	backdrop.Active = true
	backdrop.Parent = errorGui

	local safeArea = Instance.new("Frame")
	safeArea.Name = "SafeArea"
	safeArea.BackgroundTransparency = 1
	safeArea.Position = UDim2.fromOffset(0, 56)
	safeArea.Size = UDim2.new(1, 0, 1, -56)
	safeArea.Parent = backdrop

	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 1)
	title.Position = UDim2.fromScale(0.5, 0.45)
	title.Size = UDim2.new(0.9, 0, 0, 38)
	title.BackgroundTransparency = 1
	title.Text = "Could not open City Foundry"
	title.TextColor3 = if colors then colors.textPrimary else Color3.fromRGB(236, 240, 246)
	title.Font = if fonts then fonts.bold else Enum.Font.GothamBold
	title.TextScaled = true
	local textSize = Instance.new("UITextSizeConstraint")
	textSize.MaxTextSize = if sizes then sizes.title else 28
	textSize.Parent = title
	title.Parent = safeArea

	local details = Instance.new("TextLabel")
	details.AnchorPoint = Vector2.new(0.5, 0)
	details.Position = UDim2.fromScale(0.5, 0.48)
	details.Size = UDim2.new(0.84, 0, 0, 64)
	details.BackgroundTransparency = 1
	details.Text = message .. " Leave and rejoin to try again."
	details.TextWrapped = true
	details.TextColor3 = if colors then colors.textSecondary else Color3.fromRGB(152, 162, 176)
	details.Font = if fonts then fonts.regular else Enum.Font.Gotham
	details.TextSize = if sizes then sizes.md else 16
	details.Parent = safeArea

	if onRetry then
		local retry = Instance.new("TextButton")
		retry.Name = "Retry"
		retry.AnchorPoint = Vector2.new(0.5, 0)
		retry.Position = UDim2.new(0.5, 0, 0.48, 76)
		retry.Size = UDim2.fromOffset(180, 48)
		retry.BackgroundColor3 = if colors then colors.accentPrimary else Color3.fromRGB(70, 140, 200)
		retry.TextColor3 = if colors then colors.textPrimary else Color3.fromRGB(236, 240, 246)
		retry.Font = if fonts then fonts.bold else Enum.Font.GothamBold
		retry.TextSize = if sizes then sizes.md else 16
		retry.Text = "Retry"
		retry.BorderSizePixel = 0
		retry.Parent = safeArea
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = retry
		retry.Activated:Connect(function()
			if not retry.Active then
				return
			end
			retry.Active = false
			retry.Text = "Retrying…"
			local recovered = onRetry()
			if recovered then
				errorGui:Destroy()
			else
				retry.Active = true
				retry.Text = "Retry"
			end
		end)
	end

	errorGui.Parent = playerGui
end

local Shared = ReplicatedStorage:WaitForChild("Shared", 30)
if not Shared then
	warn("[Client] ReplicatedStorage.Shared missing — is Rojo connected and Live Sync on?")
	showStartupError("This server did not finish starting.")
	return
end

local function safeRequire(mod: Instance?, label: string): any?
	if not mod then
		warn("[Client] Missing module:", label)
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok then
		warn("[Client] Failed to require", label, ":", result)
		return nil
	end
	return result
end

local serverMode = ReplicatedStorage:WaitForChild("CityServerMode", 15)
if not serverMode or not serverMode:IsA("StringValue") then
	showStartupError("The server did not finish starting.")
	return
end
if serverMode.Value == "Lobby" then
	local lobby = ReplicatedStorage:WaitForChild("CityLobby", 15)
	local controllers = script:WaitForChild("Controllers", 10)
	local controller = safeRequire(
		if controllers then controllers:WaitForChild("PublicLobbyController", 10) else nil,
		"PublicLobbyController"
	)
	if lobby and controller then
		local ok, err = pcall(controller.show, lobby)
		if ok then
			return
		end
		warn("[Client] Lobby interface failed:", err)
	end
	showStartupError("The lobby could not load.")
	return
end

local Remotes = safeRequire(Shared:WaitForChild("Remotes", 10), "Remotes")
local Config = safeRequire(Shared:WaitForChild("Config", 10), "Config")
local Log = safeRequire(Shared:WaitForChild("Log", 10), "Log")
local function debugLog(...: any)
	if Log and Log.debug then
		Log.debug(...)
	end
end
debugLog("[Client] City Simulator boot starting...")
if not Remotes or not Config then
	warn("[Client] Critical shared modules missing — aborting client boot")
	showStartupError("This server did not finish starting.")
	return
end

local Controllers = script:WaitForChild("Controllers", 10)
if not Controllers then
	warn("[Client] Controllers folder missing under Client LocalScript")
	showStartupError("The city interface could not load.")
	return
end

local CameraController = safeRequire(Controllers:WaitForChild("CameraController", 10), "CameraController")
local PlacementController = safeRequire(Controllers:WaitForChild("PlacementController", 10), "PlacementController")
local UIController = safeRequire(Controllers:WaitForChild("UIController", 10), "UIController")
local EnvironmentController =
	safeRequire(Controllers:WaitForChild("EnvironmentController", 10), "EnvironmentController")
local GameplayModeController =
	safeRequire(Controllers:WaitForChild("GameplayModeController", 10), "GameplayModeController")
local TitleMenuController = safeRequire(Controllers:WaitForChild("TitleMenuController", 10), "TitleMenuController")
local TrainHudController = safeRequire(Controllers:WaitForChild("TrainHudController", 10), "TrainHudController")

script:WaitForChild("UI", 10)

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local cityFolder = Workspace:WaitForChild(Config.FOLDER_CITY, 45)
if not cityFolder then
	warn(
		"[Client] Workspace."
			.. Config.FOLDER_CITY
			.. " not found after 45s — server MapService may not have run. Check Output for [Server] errors."
	)
else
	debugLog("[Client] City folder present")
end

local remotesOk, remotesOrErr = pcall(function()
	return Remotes.getClient()
end)
if not remotesOk or not remotesOrErr then
	warn("[Client] CityRemotes unavailable:", remotesOrErr)
	warn("[Client] Ensure the server finished boot (look for '[Server] Map + CityRemotes ready').")
	showStartupError("The city server did not respond.")
	return
end
local remotes = remotesOrErr
debugLog("[Client] Remotes connected")

if CameraController and CameraController.init then
	local ok, err = pcall(CameraController.init)
	if not ok then
		warn("[Client] CameraController.init failed:", err)
	end
end

if EnvironmentController and EnvironmentController.init then
	local ok, err = pcall(EnvironmentController.init, remotes)
	if not ok then
		warn("[Client] EnvironmentController.init failed:", err)
	end
end

if PlacementController and PlacementController.init then
	local ok, err = pcall(PlacementController.init, remotes)
	if not ok then
		warn("[Client] PlacementController.init failed:", err)
	end
end

if GameplayModeController and GameplayModeController.init then
	local ok, err = pcall(GameplayModeController.init, remotes)
	if not ok then
		warn("[Client] GameplayModeController.init failed:", err)
	end
end

if UIController and UIController.init then
	local ok, err = pcall(UIController.init, remotes)
	if not ok then
		warn("[Client] UIController.init failed:", err)
		showStartupError("The city interface could not load.")
		return
	end
	debugLog("[Client] City HUD initialized")
else
	warn("[Client] UIController missing — no HUD will appear")
	showStartupError("The city interface could not load.")
	return
end

if TrainHudController and TrainHudController.init then
	local ok, err = pcall(TrainHudController.init, remotes)
	if not ok then
		warn("[Client] TrainHudController.init failed:", err)
	end
end

if TitleMenuController and TitleMenuController.init then
	local function tryInitTitleMenu(): boolean
		local ok, err = pcall(TitleMenuController.init, remotes)
		if not ok then
			warn("[Client] TitleMenuController.init failed:", err)
			return false
		end
		return true
	end
	if not tryInitTitleMenu() then
		showStartupError("The list of cities could not load.", tryInitTitleMenu)
	end
else
	showStartupError("The list of cities could not load.")
end

local player = Players.LocalPlayer
local function onCharacter(character: Model)
	task.defer(function()
		if
			GameplayModeController
			and GameplayModeController.shouldHideCharacter
			and GameplayModeController.shouldHideCharacter()
		then
			for _, desc in character:GetDescendants() do
				if desc:IsA("BasePart") then
					desc.LocalTransparencyModifier = 1
					desc.CanCollide = false
				elseif desc:IsA("Decal") then
					desc.Transparency = 1
				end
			end
			local hrp = character:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				hrp.Anchored = true
				hrp.CFrame = CFrame.new(0, -50, 0)
			end
		elseif GameplayModeController and GameplayModeController.applyMode then
			GameplayModeController.applyMode(GameplayModeController.getMode(), nil)
		end
	end)
end

if player.Character then
	onCharacter(player.Character)
end
player.CharacterAdded:Connect(onCharacter)

if GameplayModeController and GameplayModeController.onModeChanged then
	GameplayModeController.onModeChanged(function(mode)
		local gui = player:FindFirstChild("PlayerGui")
		if gui then
			gui:SetAttribute("GameplayMode", mode)
		end
	end)
end

debugLog("[Client] Ready — Manager / Citizen / Drive / Fly")
debugLog("[Client] M = toggle Manager/Citizen | Mode bar | F = enter/exit | V = 1st/3rd person")
