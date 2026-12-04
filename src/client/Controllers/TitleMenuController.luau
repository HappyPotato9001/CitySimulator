--!strict
-- Responsive pre-city menu. It displays index summaries only; city blobs stay server-side.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Components = require(script.Parent.Parent.UI.Components)
local TitleMenuController = {}

local gui: ScreenGui? = nil
local body: Frame? = nil
local messageLabel: TextLabel? = nil
local activeRemotes: any = nil
local slotSummaries: { any } = {}
local selectedPage = "Slots"
local requestGeneration = 0
local currentGuiGeneration = 0
local menuVisible = true

local function label(parent: Instance, text: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local result = Instance.new("TextLabel")
	result.BackgroundTransparency = 1
	result.Position = position
	result.Size = size
	result.Font = Theme.Font.medium
	result.TextSize = textSize
	result.TextColor3 = Theme.Colors.text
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
	label(body, "CREDITS", UDim2.new(1, -32, 0, 34), UDim2.fromOffset(16, 12), Theme.TextSize.xl)
	label(
		body,
		string.format("City Foundry · v%s\nDeveloped by the CitySimulator team.", ReleaseConfig.VERSION),
		UDim2.new(1, -32, 0, 110),
		UDim2.fromOffset(16, 54),
		Theme.TextSize.md
	)
	button(body, "Back to Cities", UDim2.new(0, 16, 1, -68), UDim2.new(1, -32, 0, 52), function()
		selectedPage = "Slots"
		TitleMenuController.refresh()
	end)
end

local function chooseSlot(slot: number, action: string)
	if not body then
		return
	end
	selectedPage = "Loading"
	clearBody()
	label(
		body,
		if action == "New" then "Creating city…" else "Loading city…",
		UDim2.new(1, -32, 0, 48),
		UDim2.fromOffset(16, 24),
		Theme.TextSize.xl
	)
	setMessage("Your city is being checked before it opens.")
	local callOk, result = invoke("SelectCitySlot", slot, action)
	if callOk and typeof(result) == "table" and result.ok == true then
		setMessage(result.message or "City ready", Theme.Colors.success)
		if gui then
			gui.Enabled = false
		end
		return
	end
	selectedPage = "Slots"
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
		selectedPage = "Slots"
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
			selectedPage = "Slots"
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
		selectedPage = "Slots"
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
	for slot = 1, 3 do
		local summary = slotSummaries[slot]
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -8, 0, 120)
		Theme.applyPanelStyle(row, false)
		row.LayoutOrder = slot
		row.Parent = scroll
		local primary: TextButton
		local deleteButton: TextButton? = nil
		local nameLabel: TextLabel
		local detail: TextLabel
		if summary and summary.migrationState == "copying" then
			nameLabel =
				label(row, "City Slot " .. slot, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 8), Theme.TextSize.md)
			detail = label(
				row,
				"Finishing your city upgrade",
				UDim2.new(1, -24, 0, 26),
				UDim2.fromOffset(12, 36),
				Theme.TextSize.caption
			)
			primary = button(row, "Refresh", UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 44), function()
				TitleMenuController.refresh()
			end)
		elseif summary and summary.migrationState == "conflict" then
			nameLabel =
				label(row, "City Slot " .. slot, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 8), Theme.TextSize.md)
			detail = label(
				row,
				"Needs review — saved data unchanged",
				UDim2.new(1, -24, 0, 26),
				UDim2.fromOffset(12, 36),
				Theme.TextSize.caption
			)
			primary = button(row, "Refresh", UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 44), function()
				TitleMenuController.refresh()
			end)
		elseif summary and summary.occupied then
			local cityName = tostring(summary.name or ("City Slot " .. slot))
			local population = math.max(0, math.floor(tonumber(summary.population) or 0))
			nameLabel = label(row, cityName, UDim2.new(1, -24, 0, 28), UDim2.fromOffset(12, 6), Theme.TextSize.md)
			nameLabel.TextWrapped = false
			nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
			nameLabel.Font = Theme.Font.bold
			detail = label(
				row,
				string.format("Slot %d · %d residents · %s", slot, population, formatSavedTime(summary.lastSavedAt)),
				UDim2.new(1, -24, 0, 26),
				UDim2.fromOffset(12, 34),
				Theme.TextSize.caption
			)
			primary = button(row, "Continue city", UDim2.fromOffset(12, 64), UDim2.new(1, -110, 0, 44), function()
				chooseSlot(slot, "Load")
			end)
			deleteButton = button(row, "Delete", UDim2.new(1, -90, 0, 64), UDim2.fromOffset(78, 44), function()
				showDeleteConfirmation(slot, cityName)
			end)
		else
			nameLabel =
				label(row, "Empty slot " .. slot, UDim2.new(1, -24, 0, 32), UDim2.fromOffset(12, 10), Theme.TextSize.lg)
			detail = label(
				row,
				"Start with a new map",
				UDim2.new(1, -24, 0, 22),
				UDim2.fromOffset(12, 38),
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
			local inset = if wide then (if deleteButton then 244 else 156) else 24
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
	button(footer, "Credits", UDim2.new(1, -88, 0, 0), UDim2.fromOffset(88, 44), function()
		selectedPage = "Credits"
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
	selectedPage = "Loading"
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
			"Guests join the active shared city and cannot load another player's save.",
			UDim2.new(1, -32, 0, 68),
			UDim2.fromOffset(16, 74),
			Theme.TextSize.sm
		)
		setMessage("The host controls city selection.")
		return
	end
	slotSummaries = result.slots or {}
	selectedPage = "Slots"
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
	local cityMark = Components.vectorIcon(card, "Buildings", 30, Theme.Colors.accentPrimary)
	if cityMark then
		cityMark.AnchorPoint = Vector2.zero
		cityMark.Position = UDim2.fromOffset(Theme.Space.md, 18)
	end
	local title = label(card, "City Foundry", UDim2.new(1, -150, 0, 34), UDim2.fromOffset(56, 12), Theme.TextSize.title)
	title.Font = Theme.Font.bold
	local verLabel = label(
		card,
		"v" .. ReleaseConfig.VERSION,
		UDim2.fromOffset(72, 24),
		UDim2.new(1, -88, 0, 16),
		Theme.TextSize.caption
	)
	verLabel.TextXAlignment = Enum.TextXAlignment.Right
	verLabel.TextColor3 = Theme.Colors.accentPrimary
	local subtitle = label(
		card,
		"Build neighborhoods, run express trains, and explore your city on foot.",
		UDim2.new(1, -72, 0, 20),
		UDim2.fromOffset(56, 44),
		Theme.TextSize.caption
	)
	subtitle.TextColor3 = Theme.Colors.textSecondary
	local quickStrip = label(
		card,
		"Pick a slot  ·  Build roads & homes  ·  Press M to walk, drive, or board trains",
		UDim2.new(1, -32, 0, 24),
		UDim2.fromOffset(16, 70),
		Theme.TextSize.caption
	)
	quickStrip.TextColor3 = Theme.Colors.textDim
	local divider = Instance.new("Frame")
	divider.Position = UDim2.fromOffset(16, 98)
	divider.Size = UDim2.new(1, -32, 0, 1)
	divider.BackgroundColor3 = Theme.Colors.stroke
	divider.BorderSizePixel = 0
	divider.Parent = card
	messageLabel = label(card, "Loading…", UDim2.new(1, -32, 0, 34), UDim2.new(0, 16, 1, -42), Theme.TextSize.caption)
	body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(16, 106)
	body.Size = UDim2.new(1, -32, 1, -158)
	body.BackgroundTransparency = 1
	body.Parent = card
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
