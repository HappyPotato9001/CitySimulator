--!strict
-- Responsive pre-city menu. It displays index summaries only; city blobs stay server-side.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Components = require(script.Parent.Parent.UI.Components)
local TitleMenuController = {}

local gui: ScreenGui? = nil
local body: Frame? = nil
local messageLabel: TextLabel? = nil
local activeRemotes: any = nil
local slotSummaries: { any } = {}
local requestGeneration = 0
local currentGuiGeneration = 0
local menuVisible = true
local requestingLobby = false

local function label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local result = Instance.new("TextLabel")
	result.BackgroundTransparency = 1
	result.Position = position
	result.Size = size
	result.Font = Theme.Font.medium
	result.TextSize = textSize
	result.TextXAlignment = Enum.TextXAlignment.Left
	result.TextYAlignment = Enum.TextYAlignment.Center
	result.TextWrapped = true
	result.TextColor3 = Theme.Colors.textPrimary
	result.Text = text
	result.Parent = parent
	return result
end

local function button(parent: Instance, text: string, position: UDim2, size: UDim2, callback: () -> ()): TextButton
	local primary = text == "Create city" or text == "Continue city" or text == "Retry" or text == "Move to Recovery"
	local result = Components.button(parent, text:gsub("%s+", ""), text, size, if primary then "primary" else "default")
	result.Position = position
	result.Activated:Connect(callback)
	return result
end

local function setMessage(text: string, color: Color3?)
	if messageLabel then
		messageLabel.Text = text
		messageLabel.TextColor3 = color or Theme.Colors.textDim
	end
end

local function invoke(remoteName: string, ...): (boolean, any)
	local remote = activeRemotes and activeRemotes[remoteName]
	if not remote then
		return false, { message = "City menu service is unavailable" }
	end
	local arguments = table.pack(...)
	local ok, result = pcall(function()
		return remote:InvokeServer(table.unpack(arguments, 1, arguments.n))
	end)
	if not ok then
		return false, { message = "The server could not be reached. Please retry." }
	end
	return true, result
end

local function returnToLobby()
	if requestingLobby then
		return
	end
	requestingLobby = true
	setMessage("Returning to Grand Plaza lobby…", Theme.Colors.accentPrimary)
	local callOk, result = invoke("ReturnToLobby")
	requestingLobby = false
	local message = if typeof(result) == "table" and typeof(result.message) == "string"
		then result.message
		else "Could not return to lobby. Try again."
	local success = callOk and typeof(result) == "table" and result.ok == true
	setMessage(message, if success then Theme.Colors.success else Theme.Colors.warning)
end

local function clearBody()
	if body then
		for _, child in body:GetChildren() do
			child:Destroy()
		end
	end
end

local function renderCredits()
	clearBody()
	if not body then
		return
	end
	local head = label(body, "CREDITS & GUIDE", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 12), Theme.TextSize.xl)
	head.Font = Theme.Font.bold
	local summary = string.format(
		"City Foundry · v%s\n"
			.. "Build, wire, and walk your own living city with road networks, municipal utilities, "
			.. "commuter trains, emergency response, and 4 player modes.\n\n"
			.. "Quick Controls:\n"
			.. "• M — Switch Manager / Citizen mode (Drive & Fly via top mode bar)\n"
			.. "• F — Enter buildings & board vehicles / trains\n"
			.. "• V — Switch first/third-person view   ·   R — Rotate placement\n"
			.. "• Z / Y — Undo & redo construction   ·   WASD + Shift — Camera / sprint",
		ReleaseConfig.VERSION
	)
	local info = label(body, summary, UDim2.new(1, -32, 1, -134), UDim2.fromOffset(16, 52), Theme.TextSize.sm)
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextColor3 = Theme.Colors.textSecondary
	button(body, "Back to Cities", UDim2.new(0, 16, 1, -68), UDim2.new(1, -32, 0, 52), function()
		TitleMenuController.refresh()
	end)
end

local function chooseSlot(slot: number, action: string)
	if not body then
		return
	end
	clearBody()
	local loadCard = Instance.new("Frame")
	loadCard.AnchorPoint = Vector2.new(0.5, 0.5)
	loadCard.Position = UDim2.fromScale(0.5, 0.45)
	loadCard.Size = UDim2.new(1, -32, 0, 164)
	loadCard.BackgroundColor3 = Theme.Colors.bgAlt
	Theme.applyPanelStyle(loadCard, true)
	loadCard.Parent = body
	local topAccent = Instance.new("Frame")
	topAccent.Size = UDim2.new(1, 0, 0, 4)
	topAccent.BackgroundColor3 = Theme.Colors.accentPrimary
	topAccent.BorderSizePixel = 0
	topAccent.Parent = loadCard
	local head = label(
		loadCard,
		if action == "New" then "Building Your City…" else "Loading Your City…",
		UDim2.new(1, -32, 0, 38),
		UDim2.fromOffset(16, 20),
		Theme.TextSize.xl
	)
	head.Font = Theme.Font.bold
	local sub = label(
		loadCard,
		"Preparing terrain, coastal bay, regional bridge, and city services…",
		UDim2.new(1, -32, 0, 36),
		UDim2.fromOffset(16, 62),
		Theme.TextSize.sm
	)
	sub.TextColor3 = Theme.Colors.textSecondary
	local progTrack = Instance.new("Frame")
	progTrack.Position = UDim2.fromOffset(16, 114)
	progTrack.Size = UDim2.new(1, -32, 0, 8)
	progTrack.BackgroundColor3 = Theme.Colors.bgPanel
	progTrack.BorderSizePixel = 0
	Theme.applyCorner(progTrack, 4)
	progTrack.Parent = loadCard
	local progFill = Instance.new("Frame")
	progFill.Size = UDim2.fromScale(0.08, 1)
	progFill.BackgroundColor3 = Theme.Colors.accentPrimary
	progFill.BorderSizePixel = 0
	Theme.applyCorner(progFill, 4)
	progFill.Parent = progTrack
	local progTween: Tween? = nil
	pcall(function()
		progTween = TweenService:Create(
			progFill,
			TweenInfo.new(3.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(0.92, 1) }
		)
		if progTween then
			progTween:Play()
		end
	end)
	setMessage("Your city is being verified before it opens.")
	local callOk, result = invoke("SelectCitySlot", slot, action)
	if progTween then
		pcall(function()
			progTween:Cancel()
		end)
	end
	if callOk and typeof(result) == "table" and result.ok == true then
		pcall(function()
			local doneTw = TweenService:Create(
				progFill,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(1, 1) }
			)
			doneTw:Play()
		end)
		progFill.Size = UDim2.fromScale(1, 1)
		setMessage(result.message or "City ready", Theme.Colors.success)
		if gui then
			gui.Enabled = false
		end
		return
	end
	clearBody()
	label(body, "Could not open this city", UDim2.new(1, -32, 0, 42), UDim2.fromOffset(16, 18), Theme.TextSize.xl)
	label(
		body,
		if typeof(result) == "table" then result.message or "Please retry." else "Please retry.",
		UDim2.new(1, -32, 0, 72),
		UDim2.fromOffset(16, 68),
		Theme.TextSize.sm
	)
	button(body, "Retry", UDim2.new(0, 16, 1, -68), UDim2.new(0.48, -20, 0, 52), function()
		chooseSlot(slot, action)
	end)
	button(body, "Back to Menu", UDim2.new(0.52, 4, 1, -68), UDim2.new(0.48, -20, 0, 52), function()
		TitleMenuController.refresh()
	end)
	setMessage("Retry or return to your cities.", Theme.Colors.warning)
end

local function showDeleteConfirmation(slot: number, cityName: string)
	if not body then
		return
	end
	clearBody()
	label(body, "MOVE CITY TO RECOVERY", UDim2.new(1, -32, 0, 40), UDim2.fromOffset(16, 12), Theme.TextSize.xl)
	label(
		body,
		"This keeps a recovery copy for at least 30 days. Type the city name exactly to continue: " .. cityName,
		UDim2.new(1, -32, 0, 82),
		UDim2.fromOffset(16, 56),
		Theme.TextSize.sm
	)
	local textBox = Instance.new("TextBox")
	textBox.Position = UDim2.fromOffset(16, 148)
	textBox.Size = UDim2.new(1, -32, 0, 52)
	textBox.BackgroundColor3 = Theme.Colors.bgAlt
	textBox.TextColor3 = Theme.Colors.textPrimary
	textBox.PlaceholderColor3 = Theme.Colors.textSecondary
	textBox.PlaceholderText = cityName
	textBox.ClearTextOnFocus = false
	textBox.Font = Theme.Font.medium
	textBox.TextSize = Theme.TextSize.md
	textBox.BorderSizePixel = 0
	Theme.applyCorner(textBox, Theme.Radius.sm)
	Theme.applyStroke(textBox, Theme.Colors.stroke, Theme.Stroke.hairline)
	textBox.Text = ""
	textBox.Parent = body
	button(body, "Move to Recovery", UDim2.new(0, 16, 1, -68), UDim2.new(0.58, -20, 0, 52), function()
		local callOk, result = invoke("DeleteCitySlot", slot, textBox.Text)
		if callOk and typeof(result) == "table" and result.ok then
			setMessage(
				result.message or "Recovery copy created",
				if result.refreshFailed then Theme.Colors.warning else Theme.Colors.success
			)
			TitleMenuController.refresh()
		else
			setMessage(
				if typeof(result) == "table"
					then result.message or "Could not move city to recovery."
					else "Could not move city to recovery.",
				Theme.Colors.warning
			)
		end
	end)
	button(body, "Cancel", UDim2.new(0.62, 4, 1, -68), UDim2.new(0.38, -20, 0, 52), function()
		TitleMenuController.refresh()
	end)
end

local function formatSavedTime(timestamp: number?): string
	if not timestamp then
		return "Saved time unavailable"
	end
	return "Last saved " .. os.date("!%Y-%m-%d %H:%M UTC", timestamp)
end

local function renderSlots()
	clearBody()
	if not body then
		return
	end
	local heading = label(body, "Your cities", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 8), Theme.TextSize.xl)
	heading.Font = Theme.Font.bold
	local scroll = Instance.new("ScrollingFrame")
	scroll.Position = UDim2.fromOffset(16, 48)
	scroll.Size = UDim2.new(1, -32, 1, -64)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarImageColor3 = Theme.Colors.strokeStrong
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = body
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local bestSlot: number? = nil
	local bestSavedAt = -1
	local bestName = ""
	for slot = 1, 3 do
		local summary = slotSummaries[slot]
		if
			summary
			and summary.occupied
			and summary.migrationState ~= "copying"
			and summary.migrationState ~= "conflict"
		then
			local ts = tonumber(summary.lastSavedAt) or 0
			if bestSlot == nil or ts > bestSavedAt then
				bestSlot = slot
				bestSavedAt = ts
				bestName = tostring(summary.name or ("City Slot " .. slot))
			end
		end
	end
	local heroCard = Instance.new("Frame")
	heroCard.Name = "HeroBanner"
	heroCard.Size = UDim2.new(1, -8, 0, 74)
	heroCard.BackgroundColor3 = Color3.fromRGB(28, 45, 52)
	heroCard.LayoutOrder = 0
	Theme.applyPanelStyle(heroCard, true)
	heroCard.Parent = scroll
	local heroGrad = Instance.new("UIGradient")
	heroGrad.Color = ColorSequence.new(Color3.fromRGB(32, 54, 62), Color3.fromRGB(22, 32, 42))
	heroGrad.Rotation = 15
	heroGrad.Parent = heroCard
	local heroBar = Instance.new("Frame")
	heroBar.Size = UDim2.new(0, 5, 1, 0)
	heroBar.BackgroundColor3 = Theme.Colors.accentPrimary
	heroBar.BorderSizePixel = 0
	heroBar.Parent = heroCard
	local heroTitle = label(
		heroCard,
		if bestSlot then ("Continue " .. bestName) else "Start Your First City",
		UDim2.new(1, -158, 0, 28),
		UDim2.fromOffset(16, 10),
		Theme.TextSize.lg
	)
	heroTitle.Font = Theme.Font.bold
	heroTitle.TextWrapped = false
	heroTitle.TextTruncate = Enum.TextTruncate.AtEnd
	local heroSub = label(
		heroCard,
		if bestSlot
			then "Jump right back into your latest metropolis"
			else "$50,000 treasury · Coastal bay & regional bridge ready",
		UDim2.new(1, -158, 0, 22),
		UDim2.fromOffset(16, 40),
		Theme.TextSize.caption
	)
	heroSub.TextColor3 = Theme.Colors.textSecondary
	heroSub.TextWrapped = false
	heroSub.TextTruncate = Enum.TextTruncate.AtEnd
	local heroBtn = Components.button(
		heroCard,
		"HeroPlay",
		if bestSlot then "Play" else "Create City",
		UDim2.fromOffset(124, 46),
		"primary"
	)
	heroBtn.Position = UDim2.new(1, -136, 0, 14)
	heroBtn.TextSize = Theme.TextSize.md
	heroBtn.Activated:Connect(function()
		if bestSlot then
			chooseSlot(bestSlot, "Load")
		else
			chooseSlot(1, "New")
		end
	end)
	for slot = 1, 3 do
		local summary = slotSummaries[slot]
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 120)
		Theme.applyPanelStyle(row, false)
		row.LayoutOrder = slot
		row.Parent = scroll
		local stripeColor = if summary
				and (summary.migrationState == "copying" or summary.migrationState == "conflict")
			then Theme.Colors.warning
			elseif summary and summary.occupied then Theme.Colors.accentPrimary
			else Theme.Colors.strokeStrong
		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.new(0, 4, 1, 0)
		stripe.BackgroundColor3 = stripeColor
		stripe.BorderSizePixel = 0
		stripe.Parent = row
		local slotBadge = label(
			row,
			string.format("0%d", slot),
			UDim2.fromOffset(28, 22),
			UDim2.fromOffset(12, 10),
			Theme.TextSize.caption
		)
		slotBadge.Font = Theme.Font.mono
		slotBadge.TextXAlignment = Enum.TextXAlignment.Center
		slotBadge.BackgroundTransparency = 0
		slotBadge.BackgroundColor3 = Theme.Colors.bgAlt
		slotBadge.TextColor3 = stripeColor
		Theme.applyCorner(slotBadge, Theme.Radius.sm)
		local primary: TextButton
		local deleteButton: TextButton? = nil
		local nameLabel: TextLabel
		local detail: TextLabel
		if summary and summary.migrationState == "copying" then
			nameLabel =
				label(row, "City Slot " .. slot, UDim2.new(1, -56, 0, 28), UDim2.fromOffset(48, 8), Theme.TextSize.md)
			detail = label(
				row,
				"Finishing your city upgrade",
				UDim2.new(1, -56, 0, 26),
				UDim2.fromOffset(48, 36),
				Theme.TextSize.caption
			)
			primary = button(row, "Refresh", UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 44), function()
				TitleMenuController.refresh()
			end)
		elseif summary and summary.migrationState == "conflict" then
			nameLabel =
				label(row, "City Slot " .. slot, UDim2.new(1, -56, 0, 28), UDim2.fromOffset(48, 8), Theme.TextSize.md)
			detail = label(
				row,
				"Needs review — saved data unchanged",
				UDim2.new(1, -56, 0, 26),
				UDim2.fromOffset(48, 36),
				Theme.TextSize.caption
			)
			primary = button(row, "Refresh", UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 44), function()
				TitleMenuController.refresh()
			end)
		elseif summary and summary.occupied then
			local cityName = tostring(summary.name or ("City Slot " .. slot))
			local population = math.max(0, math.floor(tonumber(summary.population) or 0))
			nameLabel = label(row, cityName, UDim2.new(1, -56, 0, 28), UDim2.fromOffset(48, 6), Theme.TextSize.md)
			nameLabel.TextWrapped = false
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Font = Theme.Font.bold
			detail = label(
				row,
				string.format("%d residents · %s", population, formatSavedTime(summary.lastSavedAt)),
				UDim2.new(1, -56, 0, 26),
				UDim2.fromOffset(48, 34),
				Theme.TextSize.caption
			)
			primary = button(row, "Continue city", UDim2.fromOffset(12, 64), UDim2.new(1, -110, 0, 44), function()
				chooseSlot(slot, "Load")
			end)
			deleteButton = button(row, "Delete", UDim2.new(1, -90, 0, 64), UDim2.fromOffset(78, 44), function()
				showDeleteConfirmation(slot, cityName)
			end)
			if deleteButton then
				deleteButton.TextColor3 = Theme.Colors.danger
			end
		else
			nameLabel =
				label(row, "Empty Slot " .. slot, UDim2.new(1, -56, 0, 28), UDim2.fromOffset(48, 8), Theme.TextSize.md)
			detail = label(
				row,
				"New City · Coastal Valley & Harbor",
				UDim2.new(1, -56, 0, 22),
				UDim2.fromOffset(48, 36),
				Theme.TextSize.caption
			)
			primary = button(row, "Create city", UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 44), function()
				chooseSlot(slot, "New")
			end)
		end
		nameLabel.Font = Theme.Font.bold
		detail.TextColor3 = Theme.Colors.textSecondary
		detail.TextWrapped = false
		detail.TextTruncate = Enum.TextTruncate.AtEnd
		local function resizeSlot()
			local wide = scroll.AbsoluteWindowSize.X >= 480
			local inset = if wide then (if deleteButton then 278 else 190) else 60
			row.Size = UDim2.new(1, -8, 0, if wide then 76 else 120)
			nameLabel.Size = UDim2.new(1, -inset, 0, 28)
			detail.Size = UDim2.new(1, -inset, 0, 26)
			if wide then
				primary.Size = UDim2.fromOffset(128, 44)
				primary.Position = UDim2.new(1, if deleteButton then -228 else -140, 0, 16)
			else
				primary.Size = UDim2.new(1, if deleteButton then -110 else -24, 0, 44)
				primary.Position = UDim2.fromOffset(12, 64)
			end
			if deleteButton then
				deleteButton.Position = UDim2.new(1, -90, 0, if wide then 16 else 64)
			end
		end
		scroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(resizeSlot)
		resizeSlot()
	end
	local footer = Instance.new("Frame")
	footer.LayoutOrder = 4
	footer.Size = UDim2.new(1, -8, 0, 48)
	footer.BackgroundTransparency = 1
	footer.Parent = scroll
	if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
		local lobbyBtn =
			button(footer, "Return to Lobby", UDim2.fromOffset(0, 0), UDim2.fromOffset(164, 44), returnToLobby)
		lobbyBtn.Name = "ReturnToLobby"
	end
	button(footer, "Credits", UDim2.new(1, -88, 0, 0), UDim2.fromOffset(88, 44), function()
		renderCredits()
	end)
end

function TitleMenuController.refresh()
	if not gui or not body then
		return
	end
	requestGeneration += 1
	local generation = requestGeneration
	local guiGeneration = currentGuiGeneration
	clearBody()
	label(body, "Checking your cities…", UDim2.new(1, -32, 0, 48), UDim2.fromOffset(16, 24), Theme.TextSize.lg)
	local callOk, result = invoke("RequestSlotIndex")
	if generation ~= requestGeneration or guiGeneration ~= currentGuiGeneration then
		return
	end
	if not callOk or typeof(result) ~= "table" or result.ok ~= true then
		clearBody()
		label(body, "City list unavailable", UDim2.new(1, -32, 0, 44), UDim2.fromOffset(16, 24), Theme.TextSize.xl)
		label(
			body,
			if typeof(result) == "table" then result.message or "Please retry." else "Please retry.",
			UDim2.new(1, -32, 0, 72),
			UDim2.fromOffset(16, 72),
			Theme.TextSize.sm
		)
		local retryBtn: TextButton
		retryBtn = button(body, "Retry", UDim2.new(0, 16, 1, -68), UDim2.new(1, -32, 0, 52), function()
			if not retryBtn.Active then
				return
			end
			retryBtn.Active = false
			retryBtn.Text = "Retrying…"
			TitleMenuController.refresh()
		end)
		setMessage("Your city data has not been changed.", Theme.Colors.warning)
		return
	end
	if result.isGuest or result.waitingForHost then
		if result.isGuest and not result.waitingForHost then
			menuVisible = true
			if gui then
				gui.Enabled = false
			end
			return
		end
		clearBody()
		label(
			body,
			if result.waitingForHost then "Waiting for the host" else "Joining the host city",
			UDim2.new(1, -32, 0, 44),
			UDim2.fromOffset(16, 24),
			Theme.TextSize.xl
		)
		label(
			body,
			"The host chooses the city. Refresh if they don't arrive.",
			UDim2.new(1, -32, 0, 32),
			UDim2.fromOffset(16, 50),
			Theme.TextSize.sm
		)
		button(body, "Refresh", UDim2.fromOffset(16, 84), UDim2.new(0.42, -18, 0, 44), TitleMenuController.refresh)
		if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
			button(body, "Return to Lobby", UDim2.new(0.42, 8, 0, 84), UDim2.new(0.58, -24, 0, 44), returnToLobby)
		end
		setMessage("")
		return
	end
	slotSummaries = result.slots or {}
	setMessage(
		if result.temporaryStorage
			then "Studio preview: cities are temporary and will reset when this session ends."
			elseif result.migrationConflict then result.message
			else "Choose an empty slot for a new city or load one of your saved cities.",
		if result.temporaryStorage or result.migrationConflict then Theme.Colors.warning else Theme.Colors.textDim
	)
	renderSlots()
end

function TitleMenuController.init(remotes: any)
	activeRemotes = remotes
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local myGeneration = currentGuiGeneration + 1
	currentGuiGeneration = myGeneration
	menuVisible = true
	local existing = playerGui:FindFirstChild("CityTitleMenu")
	if existing then
		existing:Destroy()
	end
	gui = Instance.new("ScreenGui")
	gui.Name = "CityTitleMenu"
	gui.DisplayOrder = 1000
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Theme.Colors.bg
	overlay.BackgroundTransparency = 0.22
	local shade = Instance.new("UIGradient")
	shade.Color = ColorSequence.new(Theme.Colors.bg, Theme.Colors.surfaceRaised)
	shade.Rotation = 32
	shade.Parent = overlay
	local safePad = Instance.new("UIPadding")
	safePad.PaddingTop = UDim.new(0, 56)
	safePad.PaddingBottom = UDim.new(0, 16)
	safePad.Parent = overlay
	overlay.Active = true
	overlay.Parent = gui
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.9, 0.88)
	card.BackgroundColor3 = Theme.Colors.bgPanel
	Theme.applyPanelStyle(card, true)
	card.Parent = overlay
	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(200, 200)
	constraint.MaxSize = Vector2.new(680, 740)
	constraint.Parent = card
	local accentStrip = Instance.new("Frame")
	accentStrip.Size = UDim2.new(1, 0, 0, 4)
	accentStrip.BackgroundColor3 = Theme.Colors.accentPrimary
	accentStrip.BorderSizePixel = 0
	accentStrip.Parent = card
	local headerBanner = Instance.new("Frame")
	headerBanner.Name = "HeaderBanner"
	headerBanner.Position = UDim2.fromOffset(0, 4)
	headerBanner.Size = UDim2.new(1, 0, 0, 92)
	headerBanner.BackgroundColor3 = Color3.fromRGB(24, 34, 42)
	headerBanner.BorderSizePixel = 0
	headerBanner.ClipsDescendants = true
	headerBanner.Parent = card
	local hdrGrad = Instance.new("UIGradient")
	hdrGrad.Color = ColorSequence.new(Color3.fromRGB(22, 31, 40), Color3.fromRGB(32, 54, 62))
	hdrGrad.Rotation = 18
	hdrGrad.Parent = headerBanner
	-- Decorative vector skyline silhouette on right edge of header
	for idx, spec in
		{
			{ x = -196, w = 18, h = 48 },
			{ x = -174, w = 22, h = 72 },
			{ x = -148, w = 16, h = 42 },
			{ x = -128, w = 24, h = 88 },
			{ x = -100, w = 20, h = 58 },
			{ x = -76, w = 26, h = 78 },
			{ x = -46, w = 18, h = 50 },
		}
	do
		local twr = Instance.new("Frame")
		twr.Name = "SkylineSilhouette_" .. idx
		twr.AnchorPoint = Vector2.new(0, 1)
		twr.Position = UDim2.new(1, spec.x, 1, 0)
		twr.Size = UDim2.fromOffset(spec.w, spec.h)
		twr.BackgroundColor3 = Color3.fromRGB(16, 24, 31)
		twr.BackgroundTransparency = 0.25
		twr.BorderSizePixel = 0
		twr.ZIndex = 1
		twr.Parent = headerBanner
		local glow = Instance.new("Frame")
		glow.Position = UDim2.fromOffset(3, 8)
		glow.Size = UDim2.new(1, -6, 0, 3)
		glow.BackgroundColor3 = Color3.fromRGB(245, 208, 128)
		glow.BackgroundTransparency = 0.35
		glow.BorderSizePixel = 0
		glow.ZIndex = 1
		glow.Parent = twr
	end
	local cityMark = Components.vectorIcon(headerBanner, "Buildings", 32, Theme.Colors.accentPrimary)
	if cityMark then
		cityMark.AnchorPoint = Vector2.zero
		cityMark.Position = UDim2.fromOffset(Theme.Space.md, 14)
		cityMark.ZIndex = 2
	end
	local title =
		label(headerBanner, "City Foundry", UDim2.new(1, -134, 0, 34), UDim2.fromOffset(56, 10), Theme.TextSize.xl)
	title.Font = Theme.Font.bold
	title.ZIndex = 2
	local verLabel = label(
		headerBanner,
		"v" .. ReleaseConfig.VERSION,
		UDim2.fromOffset(64, 22),
		UDim2.new(1, -80, 0, 14),
		Theme.TextSize.caption
	)
	verLabel.Font = Theme.Font.mono
	verLabel.TextXAlignment = Enum.TextXAlignment.Center
	verLabel.TextColor3 = Theme.Colors.accentPrimary
	verLabel.BackgroundTransparency = 0
	verLabel.BackgroundColor3 = Color3.fromRGB(18, 26, 33)
	verLabel.ZIndex = 2
	Theme.applyCorner(verLabel, Theme.Radius.sm)
	local subtitle = label(
		headerBanner,
		"Build neighborhoods and explore your city on foot.",
		UDim2.new(1, -32, 0, 36),
		UDim2.fromOffset(16, 48),
		Theme.TextSize.caption
	)
	subtitle.TextColor3 = Theme.Colors.textSecondary
	subtitle.ZIndex = 2
	local divider = Instance.new("Frame")
	divider.Position = UDim2.fromOffset(16, 96)
	divider.Size = UDim2.new(1, -32, 0, 1)
	divider.BackgroundColor3 = Theme.Colors.stroke
	divider.BorderSizePixel = 0
	divider.Parent = card
	messageLabel = label(card, "Loading…", UDim2.new(1, -32, 0, 34), UDim2.new(0, 16, 1, -42), Theme.TextSize.caption)
	body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(16, 104)
	body.Size = UDim2.new(1, -32, 1, -156)
	body.BackgroundTransparency = 1
	body.Parent = card
	local returnErrorConnection = player:GetAttributeChangedSignal("CityLobbyReturnError"):Connect(function()
		local message = player:GetAttribute("CityLobbyReturnError")
		if myGeneration == currentGuiGeneration and gui and gui.Enabled and typeof(message) == "string" then
			setMessage(message, Theme.Colors.warning)
		end
	end)
	gui.Destroying:Once(function()
		returnErrorConnection:Disconnect()
	end)
	activeRemotes.SaveStatusUpdated.OnClientEvent:Connect(function(status)
		if
			myGeneration == currentGuiGeneration
			and typeof(status) == "table"
			and status.ready
			and not status.loading
			and gui
		then
			gui.Enabled = false
		end
	end)
	TitleMenuController.refresh()
	local statusOk, status = invoke("RequestSaveStatus")
	if
		statusOk
		and typeof(status) == "table"
		and status.ready
		and not status.loading
		and status.ownerUserId == player.UserId
	then
		menuVisible = false
		gui.Enabled = false
	end
	-- A lobby guest is notified when the current host leaves or a session closes.
	task.spawn(function()
		while myGeneration == currentGuiGeneration and gui and gui.Parent do
			task.wait(6)
			if myGeneration == currentGuiGeneration and gui and not gui.Enabled and menuVisible then
				local statusCallOk, latestStatus = invoke("RequestSaveStatus")
				if
					statusCallOk
					and typeof(latestStatus) == "table"
					and latestStatus.ownerUserId ~= nil
					and latestStatus.ownerUserId ~= player.UserId
				then
					menuVisible = false
					gui.Enabled = false
				elseif statusCallOk and typeof(latestStatus) == "table" and not latestStatus.ready then
					menuVisible = true
					if not gui.Enabled then
						gui.Enabled = true
						TitleMenuController.refresh()
					end
				end
			end
		end
	end)
end

return TitleMenuController
