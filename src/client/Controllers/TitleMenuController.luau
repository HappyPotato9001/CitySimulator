--!strict
-- Responsive pre-city menu. It displays index summaries only; city blobs stay server-side.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Config = require(ReplicatedStorage.Shared.Config)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Components = require(script.Parent.Parent.UI.Components)
local HarborBackdrop = require(script.Parent.Parent.UI.HarborBackdrop)
local TitleMenuController = {}

local gui: ScreenGui? = nil
local body: Frame? = nil
local pageScroll: ScrollingFrame
local pageHeight = 0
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
	local variant = if text == "Move to Recovery" then "danger" elseif text == "Retry" then "primary" else "default"
	local result = Components.button(parent, text:gsub("%s+", ""), text, size, variant)
	result.TextWrapped = true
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

local function fitPage()
	if body then
		local height = math.max(pageHeight, pageScroll.AbsoluteWindowSize.Y)
		body.Size = UDim2.new(1, -6, 0, height)
		pageScroll.CanvasSize = UDim2.fromOffset(0, height)
	end
end

local function clearBody(minimumHeight: number?)
	if body then
		for _, child in body:GetChildren() do
			child:Destroy()
		end
		pageScroll.CanvasPosition = Vector2.zero
		pageHeight = minimumHeight or 232
		fitPage()
	end
end

local function renderCredits()
	clearBody(456)
	if not body then
		return
	end
	local head =
		label(body, "Controls & credits", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 12), Theme.TextSize.xl)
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
	local info = label(body, summary, UDim2.new(1, -32, 0, 0), UDim2.fromOffset(16, 52), Theme.TextSize.sm)
	info.AutomaticSize = Enum.AutomaticSize.Y
	local function fitGuide()
		pageHeight = info.AbsoluteSize.Y + 140
		fitPage()
	end
	info:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGuide)
	fitGuide()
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
	if not Theme.isReducedMotion() then
		progTween = TweenService:Create(
			progFill,
			TweenInfo.new(3.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(0.92, 1) }
		)
		loadCard.Destroying:Once(function()
			if progTween then
				progTween:Cancel()
			end
		end)
		progTween:Play()
	end
	setMessage("Your city is being verified before it opens.")
	local callOk, result = invoke("SelectCitySlot", slot, action)
	if progTween then
		progTween:Cancel()
	end
	if callOk and typeof(result) == "table" and result.ok == true then
		progFill.Size = UDim2.fromScale(1, 1)
		setMessage(result.message or "City ready", Theme.Colors.success)
		menuVisible = false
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
	clearBody(296)
	label(body, "Move to recovery", UDim2.new(1, -32, 0, 40), UDim2.fromOffset(16, 12), Theme.TextSize.xl).Font =
		Theme.Font.bold
	label(
		body,
		"A recovery copy will be kept for at least 30 days. To continue, enter the exact city name below.\n" .. cityName,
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

local function blocked(summary: any): boolean
	return summary ~= nil and (summary.migrationState == "copying" or summary.migrationState == "conflict")
end

local function featuredSlot(): number?
	local latest: number? = nil
	local empty: number? = nil
	local savedAt = -1
	for slot = 1, 3 do
		local summary = slotSummaries[slot]
		if blocked(summary) then
			continue
		end
		if summary and summary.occupied then
			local stamp = tonumber(summary.lastSavedAt) or 0
			if not latest or stamp > savedAt then
				latest, savedAt = slot, stamp
			end
		elseif not empty then
			empty = slot
		end
	end
	return latest or empty
end

local function renderSlots()
	clearBody()
	local page = body
	if not page then
		return
	end
	local featured = featuredSlot()
	local heading = label(page, "Your cities", UDim2.new(1, -32, 0, 38), UDim2.fromOffset(16, 8), Theme.TextSize.title)
	heading.Font = Theme.Font.bold
	local rows = {}
	for slot = 1, 3 do
		local summary = slotSummaries[slot]
		local occupied = summary and summary.occupied == true
		local locked = blocked(summary)
		local highlight = slot == featured
		local row = Instance.new("Frame")
		row.Name = "Slot" .. slot
		Theme.applyPanelStyle(row)
		row.BackgroundColor3 = if highlight then Theme.Colors.bgActive else Theme.Colors.surface
		if highlight then
			Theme.applyStroke(row, Theme.Colors.accentPrimary, Theme.Stroke.strong)
		end
		row.Parent = page
		local badge =
			label(row, "SLOT " .. slot, UDim2.new(1, -24, 0, 16), UDim2.fromOffset(14, 10), Theme.TextSize.caption)
		badge.Font = Theme.Font.bold
		badge.TextColor3 = if locked
			then Theme.Colors.warning
			elseif highlight then Theme.Colors.accentPrimary
			else Theme.Colors.textMuted
		if highlight and occupied then
			badge.Text ..= "   /   LAST PLAYED"
		end

		local cityName = if occupied then tostring(summary.name or ("City " .. slot)) else "New city"
		local title = label(row, cityName, UDim2.new(), UDim2.fromOffset(14, 28), Theme.TextSize.lg)
		title.Font = Theme.Font.bold
		title.TextWrapped = false
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local detail = label(row, "", UDim2.new(), UDim2.fromOffset(14, 54), Theme.TextSize.caption)
		detail.TextColor3 = Theme.Colors.textSecondary
		detail.TextWrapped = false
		detail.TextTruncate = Enum.TextTruncate.AtEnd

		local action = if occupied then "Play" else "Create"
		local remove: TextButton? = nil
		if locked then
			title.Text = if summary.migrationState == "copying" then "Upgrading city" else "Review needed"
			detail.Text = "Refresh to check save status"
			action = "Refresh"
		elseif occupied then
			local population = math.max(0, math.floor(tonumber(summary.population) or 0))
			detail.Text = FormatUtil.compact(population) .. " residents"
			if summary.lastSavedAt then
				detail.Text ..= "  ·  " .. os.date("!%b %d, %Y", summary.lastSavedAt)
			end
			remove = button(row, "Remove", UDim2.new(), UDim2.fromOffset(76, 44), function()
				showDeleteConfirmation(slot, cityName)
			end)
			remove.TextColor3 = Theme.Colors.danger
			remove.TextSize = Theme.TextSize.caption
		else
			title.Text = if highlight then "Start your first city" else "Empty slot"
			detail.Text = FormatUtil.money(Config.STARTING_MONEY) .. " starting funds"
		end

		local play = Components.button(
			row,
			"OpenSlot",
			action,
			UDim2.fromOffset(88, 44),
			if highlight then "primary" else "default"
		)
		play.Activated:Connect(function()
			if locked then
				TitleMenuController.refresh()
			else
				chooseSlot(slot, if occupied then "Load" else "New")
			end
		end)
		local function position(y: number): number
			local stack = page.AbsoluteSize.X < (if remove then 464 else 358)
			local height = if stack then 136 else 86
			local inset = if stack then 28 elseif remove then 212 else 126
			row.Position = UDim2.fromOffset(16, y)
			row.Size = UDim2.new(1, -32, 0, height)
			title.Size = UDim2.new(1, -inset, 0, 24)
			detail.Size = UDim2.new(1, -inset, 0, 18)
			badge.Size = UDim2.new(1, -inset, 0, 16)
			play.Position = if stack
				then UDim2.fromOffset(12, 80)
				else UDim2.new(1, if remove then -184 else -100, 0, 21)
			play.Size = if stack then UDim2.new(1, if remove then -108 else -24, 0, 44) else UDim2.fromOffset(88, 44)
			if remove then
				remove.Position = UDim2.new(1, -88, 0, if stack then 80 else 21)
			end
			return y + height + Theme.Space.md
		end
		if highlight then
			table.insert(rows, 1, position)
		else
			table.insert(rows, position)
		end
	end
	local footer = Instance.new("Frame")
	footer.Size = UDim2.new(1, -32, 0, 44)
	footer.BackgroundTransparency = 1
	footer.Parent = page
	if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
		button(footer, "Return to lobby", UDim2.new(), UDim2.new(0.5, -4, 1, 0), returnToLobby).Name = "ReturnToLobby"
		button(footer, "Guide & credits", UDim2.new(0.5, 4, 0, 0), UDim2.new(0.5, -4, 1, 0), renderCredits)
	else
		button(footer, "Guide & credits", UDim2.new(), UDim2.fromScale(1, 1), renderCredits)
	end

	local function fitSlots()
		local y = 58
		for _, position in rows do
			y = position(y)
		end
		footer.Position = UDim2.fromOffset(16, y)
		pageHeight = y + 56
		fitPage()
	end
	-- This heading is destroyed on navigation, so the page owns its resize listener.
	heading:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSlots)
	fitSlots()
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
			UDim2.new(1, -32, 0, 50),
			UDim2.fromOffset(16, 70),
			Theme.TextSize.sm
		)
		button(body, "Refresh", UDim2.fromOffset(16, 132), UDim2.new(0.42, -18, 0, 44), TitleMenuController.refresh)
		if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
			button(body, "Return to Lobby", UDim2.new(0.42, 8, 0, 132), UDim2.new(0.58, -24, 0, 44), returnToLobby)
		end
		setMessage("")
		return
	end
	slotSummaries = result.slots or {}
	setMessage(
		if result.temporaryStorage
			then "Studio preview · Cities reset when this session ends."
			elseif result.migrationConflict then result.message
			else "Each slot holds one city.",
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
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	HarborBackdrop.mount(gui)

	local title = label(gui, "CITY", UDim2.new(), UDim2.new(), Theme.TextSize.display)
	local foundry = label(gui, "FOUNDRY", UDim2.new(), UDim2.new(), Theme.TextSize.display)
	for _, word in { title, foundry } do
		word.Font = Enum.Font.GothamBlack
		word.TextWrapped = false
		word.TextStrokeColor3 = Theme.Colors.bg
		word.TextStrokeTransparency = 0.75
	end
	foundry.TextColor3 = Color3.fromRGB(255, 229, 168)

	local card = Instance.new("Frame")
	card.Name = "CityPicker"
	Theme.applyPanelStyle(card, true)
	Theme.applyCorner(card, Theme.Radius.lg)
	card.Parent = gui
	pageScroll = Components.scrollArea(card, "Pages", UDim2.new(1, -12, 1, -54))
	pageScroll.Position = UDim2.fromOffset(9, 6)
	pageScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	pageScroll.ScrollBarThickness = 4
	body = Instance.new("Frame")
	body.BackgroundTransparency = 1
	body.Parent = pageScroll
	messageLabel = label(card, "Loading…", UDim2.new(1, -40, 0, 40), UDim2.new(0, 20, 1, -46), Theme.TextSize.caption)
	messageLabel.TextXAlignment = Enum.TextXAlignment.Center

	local function fitMenu()
		local size = gui.AbsoluteSize
		local wide = size.X >= 760
		local gutter = if size.Y < 480 then 8 else 24
		local cardWidth = if wide then math.clamp(math.floor(size.X * 0.47), 458, 564) else math.min(544, size.X - 24)
		local right = if wide then math.floor(size.X * 0.055) else (size.X - cardWidth) * 0.5
		local header = if wide then 0 else math.clamp(size.Y * 0.2, 46, 126)
		local cardHeight = math.min(486, size.Y - header - 2 * gutter)
		card.Size = UDim2.fromOffset(cardWidth, cardHeight)
		card.Position = UDim2.fromOffset(size.X - right - cardWidth, (size.Y + header - cardHeight) * 0.5)

		if wide then
			local space = size.X - cardWidth - 2 * right
			local fontSize = math.floor(math.min(90, space / 5.65, size.Y * 0.133))
			title.Text = "CITY"
			title.Position = UDim2.fromOffset(right, size.Y * 0.09)
			title.Size = UDim2.fromOffset(space, fontSize)
			title.TextSize = fontSize
			foundry.Visible = true
			foundry.Position = title.Position + UDim2.fromOffset(0, fontSize * 0.91)
			foundry.Size = title.Size
			foundry.TextSize = fontSize
		else
			title.Text = "CITY FOUNDRY"
			title.TextSize = math.floor(math.min(cardWidth / 8.5, header * 0.63))
			title.Position = UDim2.fromOffset(right, card.Position.Y.Offset - header)
			title.Size = UDim2.fromOffset(cardWidth, header)
			foundry.Visible = false
		end
	end
	pageScroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fitPage)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitMenu)
	fitMenu()
	local returnErrorConnection = player:GetAttributeChangedSignal("CityLobbyReturnError"):Connect(function()
		local message = player:GetAttribute("CityLobbyReturnError")
		if myGeneration == currentGuiGeneration and gui and gui.Enabled and typeof(message) == "string" then
			setMessage(message, Theme.Colors.warning)
		end
	end)
	local statusConnection = activeRemotes.SaveStatusUpdated.OnClientEvent:Connect(function(status)
		if
			myGeneration == currentGuiGeneration
			and typeof(status) == "table"
			and status.ready
			and not status.loading
			and gui
		then
			menuVisible = false
			gui.Enabled = false
		end
	end)
	gui.Destroying:Once(function()
		returnErrorConnection:Disconnect()
		statusConnection:Disconnect()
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
