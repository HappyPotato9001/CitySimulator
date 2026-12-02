--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local InteriorRules = require(ReplicatedStorage.Shared.InteriorRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Components = require(script.Parent.Parent.UI.Components)
local Notify = require(script.Parent.Parent.UI.Notify)

local InteriorController = {}
local Keybinds = require(script.Parent.Keybinds)
local player = Players.LocalPlayer
local remotes: Remotes.RemoteMap
local pending = false
local doors: { [ProximityPrompt]: boolean } = {}

local function closestDoor(): string?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local nearest: string? = nil
	local distance = GameplayModeConfig.INTERACTION_DISTANCE
	for prompt in doors do
		local attachment = prompt.Parent
		local id = prompt:GetAttribute("BuildingId")
		if
			attachment
			and attachment:IsA("Attachment")
			and prompt:IsDescendantOf(workspace)
			and typeof(id) == "string"
		then
			local offset = root.Position - attachment.WorldPosition
			local range = offset.Magnitude
			if
				prompt.Enabled
				and InteriorRules.canReach(range, offset:Dot(attachment.WorldCFrame.LookVector), distance)
			then
				nearest = id
				distance = range
			end
		end
	end
	return nearest
end

local function animateDoor(prompt: ProximityPrompt?)
	local tweenInfo = Theme.getTween("normal")
	if not prompt or tweenInfo.Time == 0 then
		return
	end
	local door = prompt.Parent
	if door and door:IsA("Attachment") then
		door = door.Parent
	end
	if not door or not door:IsA("BasePart") then
		return
	end
	local leaf = door
	local original = leaf.LocalTransparencyModifier
	TweenService:Create(leaf, tweenInfo, { LocalTransparencyModifier = 0.85 }):Play()
	task.delay(0.35, function()
		if leaf.Parent then
			TweenService:Create(leaf, tweenInfo, { LocalTransparencyModifier = original }):Play()
		end
	end)
end

local function request(id: string?, prompt: ProximityPrompt?)
	if pending then
		return
	end
	pending = true
	task.spawn(function()
		local ok, result = pcall(function()
			if id then
				return remotes.EnterInterior:InvokeServer(id)
			end
			return remotes.ExitInterior:InvokeServer()
		end)
		pending = false
		if not ok or not result or not result.ok then
			Notify.push((ok and result and result.message) or "Could not use the door. Try again.", "warning")
		else
			animateDoor(prompt)
		end
	end)
end

function InteriorController.tryInteract(): boolean
	if player:GetAttribute("InteriorName") then
		request(nil)
		return true
	end
	local door = closestDoor()
	if door then
		for prompt in doors do
			if prompt:GetAttribute("BuildingId") == door then
				request(door, prompt)
				return true
			end
		end
		request(door)
		return true
	end
	return false
end

function InteriorController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	ProximityPromptService.PromptShown:Connect(function(prompt)
		if prompt.Name == "EnterInteriorPrompt" then
			doors[prompt] = true
		end
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		doors[prompt] = nil
	end)
end

function InteriorController.handlePrompt(prompt: ProximityPrompt): boolean
	if prompt.Name == "EnterInteriorPrompt" then
		local id = prompt:GetAttribute("BuildingId")
		if typeof(id) == "string" then
			request(id, prompt)
		end
		return true
	elseif prompt.Name == "ExitPrompt" then
		request(nil, prompt)
		return true
	end
	return false
end

function InteriorController.mount(gui: ScreenGui, isCitizen: () -> boolean)
	local header = Components.panel(gui, "Interior", UDim2.new(1, -24, 0, 88), UDim2.fromOffset(12, 80), true)
	-- Keep the exit target at its full logical size on compact displays.
	local headerScale = header:FindFirstChildOfClass("UIScale")
	if headerScale then
		headerScale:Destroy()
	end
	local headerBounds = Instance.new("UISizeConstraint")
	headerBounds.MaxSize = Vector2.new(550, 88)
	headerBounds.Parent = header
	header.ZIndex = 14
	header.Active = true
	Theme.applyPadding(header, Theme.Space.sm)
	local title = Components.label(header, "Building", "", UDim2.new(1, -76, 0, 22))
	title.Font = Theme.Font.bold
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local stats = Components.label(header, "Details", "", UDim2.new(1, -76, 0, 18), UDim2.fromOffset(0, 24))
	stats.TextSize = Theme.TextSize.caption
	stats.TextColor3 = Theme.Colors.textSecondary
	stats.TextTruncate = Enum.TextTruncate.AtEnd
	local hint = Components.label(
		header,
		"Controls",
		"Walk and look around · F or Exit",
		UDim2.new(1, 0, 0, 18),
		UDim2.fromOffset(0, 47)
	)
	hint.TextSize = Theme.TextSize.caption
	hint.TextColor3 = Theme.Colors.textSecondary
	local exit = Components.button(header, "Exit", "Street", UDim2.fromOffset(68, 44), "primary")
	exit.Position = UDim2.new(1, -68, 0, 0)
	exit.Activated:Connect(function()
		request(nil)
	end)
	local touchEnter = Components.button(gui, "EnterBuilding", "Enter building", UDim2.fromOffset(136, 48), "primary")
	touchEnter.AnchorPoint = Vector2.new(1, 1)
	touchEnter.Position = UDim2.new(1, -Theme.Space.md, 1, -76)
	touchEnter.ZIndex = 14
	touchEnter.Activated:Connect(function()
		if isCitizen() then
			InteriorController.tryInteract()
		end
	end)
	local fade = Instance.new("Frame")
	fade.Name = "InteriorFade"
	fade.Size = UDim2.fromScale(1, 1)
	fade.BackgroundColor3 = Theme.Colors.bg
	fade.BackgroundTransparency = 1
	fade.BorderSizePixel = 0
	fade.ZIndex = 16
	fade.Parent = gui
	local fadeTween: Tween? = nil
	local inside = false
	local function update()
		local name = player:GetAttribute("InteriorName")
		local ended = player:GetAttribute("InteriorCitySessionEnded") == true
		local nowInside = typeof(name) == "string"
		header.Visible = nowInside and not ended
		touchEnter.Visible = UserInputService.TouchEnabled
			and not nowInside
			and not ended
			and isCitizen()
			and closestDoor() ~= nil
		if nowInside then
			title.Text = tostring(name) .. " · Floor " .. tostring(player:GetAttribute("InteriorFloor") or 1)
			stats.Text = tostring(player:GetAttribute("InteriorDetails") or "")
			hint.Text = if UserInputService.TouchEnabled
				then "Tap Street or walk onto the exit mat"
				else "Exit mat · Street button · " .. Keybinds.label("interact")
		end
		if nowInside ~= inside then
			inside = nowInside
			if fadeTween then
				fadeTween:Cancel()
			end
			local tweenInfo = Theme.getTween("normal")
			fade.BackgroundTransparency = 1
			if tweenInfo.Time > 0 and not ended then
				fade.BackgroundTransparency = 0
				fadeTween = TweenService:Create(fade, tweenInfo, { BackgroundTransparency = 1 })
				fadeTween:Play()
			end
		end
	end

	local sessionEnd =
		Components.panel(gui, "CitySessionEnded", UDim2.new(1, -24, 0, 164), UDim2.fromScale(0.5, 0.5), true)
	sessionEnd.AnchorPoint = Vector2.new(0.5, 0.5)
	sessionEnd.ZIndex = 20
	sessionEnd.Active = true
	local sessionBounds = Instance.new("UISizeConstraint")
	sessionBounds.MaxSize = Vector2.new(440, 164)
	sessionBounds.Parent = sessionEnd
	Theme.applyPadding(sessionEnd, Theme.Space.md)
	Components.label(sessionEnd, "Title", "City session ended", UDim2.new(1, 0, 0, 26)).Font = Theme.Font.bold
	local status = Components.label(
		sessionEnd,
		"Status",
		"The shared city has closed.",
		UDim2.new(1, 0, 0, 45),
		UDim2.fromOffset(0, 30)
	)
	status.TextWrapped = true
	local returnButton = Components.button(sessionEnd, "Return", "Return to Menu", UDim2.new(1, 0, 0, 44), "primary")
	returnButton.Position = UDim2.new(0, 0, 1, -44)
	local function retryReturn()
		status.Text = "Could not return to the menu. Try again or rejoin the experience."
		Components.setEnabled(returnButton, true)
	end
	local teleportConnection = TeleportService.TeleportInitFailed:Connect(function(failedPlayer)
		if failedPlayer == player and sessionEnd.Visible then
			retryReturn()
		end
	end)
	returnButton.Activated:Connect(function()
		if not returnButton.Active then
			return
		end
		Components.setEnabled(returnButton, false)
		status.Text = "Returning to the city menu…"
		local ok = pcall(function()
			TeleportService:Teleport(game.PlaceId, player)
		end)
		if not ok then
			retryReturn()
		end
	end)
	local function updateSession()
		sessionEnd.Visible = player:GetAttribute("InteriorCitySessionEnded") == true
		update()
	end
	local function showSaveResult()
		local saved = player:GetAttribute("CityFinalSaveSucceeded")
		if typeof(saved) == "boolean" then
			status.Text = if saved
				then "The host left. Their city was saved."
				else "The host left. Their city could not be saved."
		end
	end
	showSaveResult()
	local savedConnection = player:GetAttributeChangedSignal("CityFinalSaveSucceeded"):Connect(showSaveResult)
	local endedConnection = player:GetAttributeChangedSignal("InteriorCitySessionEnded"):Connect(updateSession)
	local nameConnection = player:GetAttributeChangedSignal("InteriorName"):Connect(update)
	local floorConnection = player:GetAttributeChangedSignal("InteriorFloor"):Connect(update)
	local noticeConnection = player:GetAttributeChangedSignal("InteriorNotice"):Connect(function()
		local text = player:GetAttribute("InteriorNotice")
		if typeof(text) == "string" then
			Notify.push(text, "warning")
		end
	end)
	local detailConnection = player:GetAttributeChangedSignal("InteriorDetails"):Connect(update)
	gui.Destroying:Connect(function()
		teleportConnection:Disconnect()
		endedConnection:Disconnect()
		savedConnection:Disconnect()
		nameConnection:Disconnect()
		floorConnection:Disconnect()
		noticeConnection:Disconnect()
		detailConnection:Disconnect()
	end)
	task.spawn(function()
		while gui.Parent do
			update()
			task.wait(0.15)
		end
	end)
	updateSession()
end

return InteriorController
