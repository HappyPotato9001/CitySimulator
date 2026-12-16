--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local LobbyQueue = require(ReplicatedStorage.Shared.LobbyQueue)
local Components = require(script.Parent.Parent.UI.Components)

local PublicLobbyController = {}

local function parseFirstOpenParty(raw: any, selfUserId: number): (number?, string?, number?)
	if typeof(raw) ~= "string" or raw == "" then
		return nil, nil, nil
	end
	for _, entryStr in string.split(raw, ";") do
		local parts = string.split(entryStr, "|")
		local hid = tonumber(parts[1])
		local hName = parts[2]
		local hSize = tonumber(parts[3])
		if hid and hid ~= selfUserId and hName and hSize then
			return hid, hName, hSize
		end
	end
	return nil, nil, nil
end

function PublicLobbyController.show(lobby: Instance)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui", 8)
	local readyRemote = lobby:WaitForChild("SetReady", 8)
	local partyRemoteInst = lobby:FindFirstChild("PartyAction")
		or (if typeof((lobby :: any).WaitForChild) == "function" then lobby:WaitForChild("PartyAction", 5) else nil)
	local partyRemote: RemoteEvent? = if partyRemoteInst and partyRemoteInst:IsA("RemoteEvent")
		then partyRemoteInst
		else nil
	assert(playerGui and readyRemote and readyRemote:IsA("RemoteEvent"), "Lobby not ready")
	if playerGui:FindFirstChild("CityLobbyHUD") then
		return
	end
	player.CameraMinZoomDistance = 4
	player.CameraMaxZoomDistance = 56
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "CityLobbyHUD"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 15
	gui.Parent = playerGui

	local card = Instance.new("Frame")
	card.Name = "QueueCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.new(0.92, 0, 1, -16)
	card.Active = true
	card.Parent = gui
	Theme.applyPanelStyle(card, true)
	local sizeCap = Instance.new("UISizeConstraint")
	sizeCap.MaxSize = Vector2.new(430, 386)
	sizeCap.Parent = card
	Theme.applyPadding(card, Theme.Space.md)

	local marker = Components.vectorIcon(card, "Buildings", 22, Theme.Colors.accentPrimary)
	if marker then
		marker.AnchorPoint = Vector2.zero
		marker.Position = UDim2.fromOffset(0, 3)
	end
	local title = Components.label(
		card,
		"Title",
		"City Foundry · Grand Plaza",
		UDim2.new(1, -142, 0, 28),
		UDim2.fromOffset(30, 0)
	)
	title.Font = Theme.Font.bold
	title.TextSize = Theme.TextSize.lg
	title.TextTruncate = Enum.TextTruncate.AtEnd

	local stageBadge = Instance.new("TextLabel")
	stageBadge.Name = "StageBadge"
	stageBadge.AnchorPoint = Vector2.new(1, 0)
	stageBadge.Position = UDim2.fromScale(1, 0)
	stageBadge.Size = UDim2.fromOffset(106, 24)
	stageBadge.BackgroundColor3 = Theme.Colors.surfaceRaised
	stageBadge.TextColor3 = Theme.Colors.textPrimary
	stageBadge.Font = Theme.Font.bold
	stageBadge.TextSize = 11
	stageBadge.Text = "IN PLAZA"
	stageBadge.BorderSizePixel = 0
	Theme.applyCorner(stageBadge, 12)
	stageBadge.Parent = card

	local counts = Components.label(card, "Counts", "", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 30))
	counts.TextColor3 = Theme.Colors.accentPrimary
	counts.TextSize = Theme.TextSize.sm

	local status = Components.label(card, "Status", "", UDim2.new(1, 0, 0, 48), UDim2.fromOffset(0, 52))
	status.TextWrapped = true
	status.TextYAlignment = Enum.TextYAlignment.Top
	status.TextColor3 = Theme.Colors.textSecondary

	-- Live Departures Roster box
	local rosterBox = Instance.new("Frame")
	rosterBox.Name = "RosterBox"
	rosterBox.Position = UDim2.fromOffset(0, 104)
	rosterBox.Size = UDim2.new(1, 0, 1, -228)
	rosterBox.BackgroundColor3 = Theme.Colors.bgAlt
	rosterBox.BorderSizePixel = 0
	Theme.applyCorner(rosterBox, Theme.Radius.sm)
	Theme.applyStroke(rosterBox, Theme.Colors.stroke, Theme.Stroke.hairline)
	Theme.applyPadding(rosterBox, 8)
	rosterBox.Parent = card

	local rosterHeader = Components.label(rosterBox, "RosterTitle", "LIVE DEPARTURES", UDim2.new(1, 0, 0, 16))
	rosterHeader.Font = Theme.Font.bold
	rosterHeader.TextSize = 11
	rosterHeader.TextColor3 = Theme.Colors.textDim

	local rosterBody = Components.label(
		rosterBox,
		"RosterText",
		"All 4 Departure Gates are open · Step into a gate to board",
		UDim2.new(1, 0, 1, -18),
		UDim2.fromOffset(0, 18)
	)
	rosterBody.TextSize = Theme.TextSize.caption
	rosterBody.TextYAlignment = Enum.TextYAlignment.Top
	rosterBody.TextWrapped = true
	rosterBody.TextColor3 = Theme.Colors.textPrimary

	-- Co-Op Party Controls row
	local partyRow = Instance.new("Frame")
	partyRow.Name = "PartyRow"
	partyRow.BackgroundTransparency = 1
	partyRow.Position = UDim2.new(0, 0, 1, -118)
	partyRow.Size = UDim2.new(1, 0, 0, 32)
	partyRow.Parent = card

	local hostBtn = Components.button(partyRow, "HostParty", "Open Co-Op (1/4)", UDim2.fromScale(0.49, 1))
	hostBtn.TextSize = Theme.TextSize.caption
	local joinBtn = Components.button(partyRow, "JoinParty", "Join Co-Op", UDim2.fromScale(0.49, 1), "primary")
	joinBtn.Position = UDim2.fromScale(0.51, 0)
	joinBtn.TextSize = Theme.TextSize.caption
	joinBtn.Visible = false

	local tip = Components.label(
		card,
		"Tip",
		"Tip: Try Skyline / Harbor / Sprint parkour, bounce pads by the fountain, or queue at Gate 1–4.",
		UDim2.new(1, 0, 0, 20),
		UDim2.new(0, 0, 1, -80)
	)
	tip.TextSize = Theme.TextSize.caption
	tip.TextColor3 = Theme.Colors.textDim
	tip.TextTruncate = Enum.TextTruncate.AtEnd

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 4)
	track.Position = UDim2.new(0, 0, 1, -55)
	track.BackgroundColor3 = Theme.Colors.bgAlt
	track.BorderSizePixel = 0
	Theme.applyCorner(track, 2)
	track.Parent = card
	local fill = Instance.new("Frame")
	fill.BackgroundColor3 = Theme.Colors.accentPrimary
	fill.BorderSizePixel = 0
	Theme.applyCorner(fill, 2)
	fill.Parent = track

	local ready = Components.button(card, "Ready", "Ready up", UDim2.new(0.62, -4, 0, 46), "primary")
	ready.Position = UDim2.new(0, 0, 1, -46)
	local explore = Components.button(card, "Explore", "Explore plaza", UDim2.new(0.38, -4, 0, 46))
	explore.Position = UDim2.new(0.62, 4, 1, -46)
	explore.TextWrapped = true

	local open = Components.button(gui, "OpenQueue", "City queue", UDim2.fromOffset(172, 46), "primary")
	open.AnchorPoint = Vector2.new(1, 0)
	open.Position = UDim2.new(1, -16, 0, 16)
	open.Visible = false
	local cancelPill = Components.button(gui, "CancelQueue", "Cancel queue", UDim2.fromOffset(132, 46))
	cancelPill.AnchorPoint = Vector2.new(1, 0)
	cancelPill.Position = UDim2.new(1, -196, 0, 16)
	cancelPill.BackgroundColor3 = Theme.Colors.danger
	cancelPill.TextColor3 = Color3.new(1, 1, 1)
	cancelPill.Font = Theme.Font.bold
	cancelPill.Visible = false

	explore.Activated:Connect(function()
		card.Visible = false
		open.Visible = true
	end)
	open.Activated:Connect(function()
		open.Visible = false
		card.Visible = true
	end)
	local function fitViewport()
		local desktop = gui.AbsoluteSize.X >= 850 and gui.AbsoluteSize.Y >= 400
		card.AnchorPoint = if desktop then Vector2.new(0, 0.5) else Vector2.new(0.5, 0.5)
		card.Position = if desktop then UDim2.new(0, 24, 0.5, 0) else UDim2.fromScale(0.5, 0.5)
		status.TextSize = if gui.AbsoluteSize.Y < 260 then Theme.TextSize.caption else Theme.TextSize.sm
		rosterBox.Visible = gui.AbsoluteSize.Y >= 320
		tip.Visible = gui.AbsoluteSize.Y >= 245
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitViewport)
	fitViewport()

	local busyUntil = 0
	local preview = lobby:GetAttribute("StudioPreview") == true
	local openPartyHostId: number? = nil

	local function render()
		local stage = player:GetAttribute("CityLobbyStage")
		local seconds = tonumber(player:GetAttribute("CityLobbySeconds")) or 0
		local pos = tonumber(player:GetAttribute("CityLobbyPosition")) or 0
		local gateIdx = tonumber(player:GetAttribute("CityLobbyGate")) or 0
		local eta = tonumber(player:GetAttribute("CityLobbyEta")) or seconds
		local errMsg = player:GetAttribute("CityLobbyError")
		local partyHost = tonumber(player:GetAttribute("CityLobbyPartyHost")) or 0
		local partyOpen = player:GetAttribute("CityLobbyPartyOpen") == true
		local partySize = tonumber(player:GetAttribute("CityLobbyPartySize")) or 0
		local inParty = partyHost ~= 0
		local isPartyGuest = inParty and partyHost ~= player.UserId

		local people = tonumber(lobby:GetAttribute("Connected")) or 0
		local queued = tonumber(lobby:GetAttribute("Queued")) or 0
		local connecting = tonumber(lobby:GetAttribute("Connecting")) or 0
		if connecting > 0 then
			counts.Text = string.format("%d in plaza · %d queued · %d launching", people, queued, connecting)
		else
			counts.Text = string.format("%d in plaza · %d queued", people, queued)
		end

		local rosterRaw = lobby:GetAttribute("QueueRoster")
		rosterBody.Text = if typeof(rosterRaw) == "string" and rosterRaw ~= ""
			then rosterRaw
			else "All 4 Departure Gates are open · Step into a gate to board"

		local parkourStage = player:GetAttribute("CityLobbyParkourStage")
		local parkourCourse = player:GetAttribute("CityLobbyParkourCourse")
		local parkourBest = tonumber(player:GetAttribute("CityLobbyParkourBest"))
		if typeof(parkourStage) == "string" and parkourStage ~= "" and stage ~= "Ready" and stage ~= "Connecting" then
			local courseTag = if typeof(parkourCourse) == "string" and parkourCourse ~= ""
				then parkourCourse
				else "Parkour"
			if parkourStage == "Running" then
				tip.Text = string.format("%s run active · hit checkpoint, then finish pad", courseTag)
			elseif parkourStage == "Checkpoint" then
				tip.Text = string.format("%s checkpoint unlocked · warp from the amber post anytime", courseTag)
			elseif parkourStage == "Finished" then
				tip.Text = if parkourBest
					then string.format("%s finished · best %0.2fs · try Harbor or Sprint next", courseTag, parkourBest)
					else string.format("%s finished · try another course or bounce pads", courseTag)
			else
				tip.Text =
					"Tip: Try Skyline / Harbor / Sprint parkour, bounce pads by the fountain, or queue at Gate 1–4."
			end
		else
			tip.Text =
				"Tip: Try Skyline / Harbor / Sprint parkour, bounce pads by the fountain, or queue at Gate 1–4."
		end

		-- Stage badge text & accent color
		if stage == "Connecting" then
			stageBadge.Text = "LAUNCHING"
			stageBadge.BackgroundColor3 = Theme.Colors.success
			stageBadge.TextColor3 = Color3.new(1, 1, 1)
		elseif stage == "Ready" then
			stageBadge.Text = if gateIdx > 0
				then string.format("GATE %d · #%d", gateIdx, math.max(1, pos))
				else string.format("QUEUE #%d", math.max(1, pos))
			stageBadge.BackgroundColor3 = Theme.Colors.warning
			stageBadge.TextColor3 = Color3.fromRGB(22, 26, 32)
		elseif stage == "Retry" then
			stageBadge.Text = "RETRY"
			stageBadge.BackgroundColor3 = Theme.Colors.danger
			stageBadge.TextColor3 = Color3.new(1, 1, 1)
		elseif typeof(parkourStage) == "string" and (parkourStage == "Running" or parkourStage == "Checkpoint") then
			stageBadge.Text = if typeof(parkourCourse) == "string" then string.upper(parkourCourse) else "PARKOUR"
			stageBadge.BackgroundColor3 = Theme.Colors.accentPrimary
			stageBadge.TextColor3 = Color3.new(1, 1, 1)
		elseif inParty then
			stageBadge.Text = string.format("CO-OP %d/%d", math.max(1, partySize), LobbyQueue.MAX_PARTY_SIZE)
			stageBadge.BackgroundColor3 = Theme.Colors.accentPrimary
			stageBadge.TextColor3 = Color3.new(1, 1, 1)
		else
			stageBadge.Text = "IN PLAZA"
			stageBadge.BackgroundColor3 = Theme.Colors.surfaceRaised
			stageBadge.TextColor3 = Theme.Colors.textPrimary
		end

		-- Co-Op Party Controls update
		local joinHid, joinName, joinSize = parseFirstOpenParty(lobby:GetAttribute("OpenParties"), player.UserId)
		openPartyHostId = joinHid
		if partyRemote == nil then
			partyRow.Visible = false
		elseif isPartyGuest then
			partyRow.Visible = true
			hostBtn.Size = UDim2.fromScale(1, 1)
			hostBtn.Text = string.format("Leave Co-Op Party (%d/%d)", math.max(2, partySize), LobbyQueue.MAX_PARTY_SIZE)
			joinBtn.Visible = false
		elseif partyOpen then
			partyRow.Visible = true
			hostBtn.Size = UDim2.fromScale(1, 1)
			hostBtn.Text =
				string.format("Close Co-Op (%d/%d) · Invite open", math.max(1, partySize), LobbyQueue.MAX_PARTY_SIZE)
			joinBtn.Visible = false
		else
			partyRow.Visible = true
			if joinHid and joinName and joinSize then
				hostBtn.Size = UDim2.fromScale(0.49, 1)
				hostBtn.Text = "Open Co-Op (1/4)"
				joinBtn.Visible = true
				joinBtn.Text = string.format("Join %s (%d/%d)", joinName, joinSize, LobbyQueue.MAX_PARTY_SIZE)
			else
				hostBtn.Size = UDim2.fromScale(1, 1)
				hostBtn.Text = if inParty
					then string.format("Open Co-Op (%d/%d)", partySize, LobbyQueue.MAX_PARTY_SIZE)
					else "Open Co-Op Party (1/4)"
				joinBtn.Visible = false
			end
		end

		Components.setEnabled(hostBtn, stage ~= "Connecting")
		Components.setEnabled(joinBtn, stage ~= "Connecting")

		track.Visible = stage == "Ready" or stage == "Connecting"
		local targetFrac = if stage == "Connecting" then 1 else math.clamp(1 - seconds / LobbyQueue.READY_DELAY, 0, 1)
		local targetSize = UDim2.fromScale(targetFrac, 1)
		local okTw = pcall(function()
			TweenService
				:Create(
					fill,
					TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = targetSize }
				)
				:Play()
		end)
		if not okTw then
			fill.Size = targetSize
		end

		local gateTag = if gateIdx > 0 then string.format("Gate %d · ", gateIdx) else ""
		local posPrefix = if pos > 0 then string.format("#%d · ", pos) else ""
		open.Text = if stage == "Ready"
			then (if seconds > 0
				then string.format("%s%s%ds", gateTag, posPrefix, seconds)
				else string.format("%s%sin queue", gateTag, posPrefix))
			elseif stage == "Connecting" then "Connecting…"
			elseif stage == "Retry" then "Retry city queue"
			elseif inParty then string.format("Co-Op %d/%d", math.max(1, partySize), LobbyQueue.MAX_PARTY_SIZE)
			else "City queue"

		local coopSuffix = if partyHost == player.UserId and partySize > 1
			then string.format(" (launching Co-Op %d/%d together)", partySize, LobbyQueue.MAX_PARTY_SIZE)
			else ""
		status.Text = if stage == "Connecting"
			then "Opening your private city server…"
			elseif stage == "Ready" then (if seconds > 0
				then string.format(
					"%s%sPrivate city opens in ~%ds%s. Cancel any time.",
					gateTag,
					posPrefix,
					math.max(seconds, eta),
					coopSuffix
				)
				else string.format(
					"%s%sWaiting for the next transfer slot (%ds est)%s.",
					gateTag,
					posPrefix,
					eta,
					coopSuffix
				))
			elseif stage == "Retry" then (if typeof(errMsg) == "string" and errMsg ~= ""
				then errMsg
				elseif preview then "Studio preview complete. Private servers open in the published experience."
				else "Roblox couldn't open your server. You can try again from this lobby.")
			elseif isPartyGuest then string.format(
				"Joined Co-Op party (%d/%d). Your party host will launch the departure gate.",
				math.max(2, partySize),
				LobbyQueue.MAX_PARTY_SIZE
			)
			else "Meet other mayors in Grand Plaza, form a Co-Op party, or queue for your private city."

		ready.Text = if stage == "Connecting"
			then "Connecting…"
			elseif isPartyGuest then "Waiting on host"
			elseif stage == "Ready" then "Cancel queue"
			elseif stage == "Retry" then (if seconds > 0 then "Try again in " .. seconds .. "s" else "Try again")
			else "Ready up"
		if stage == "Ready" then
			ready.BackgroundColor3 = Theme.Colors.danger
			ready.TextColor3 = Color3.new(1, 1, 1)
		elseif stage == "Retry" or stage == "Connecting" or isPartyGuest then
			ready.BackgroundColor3 = Theme.Colors.surfaceRaised
			ready.TextColor3 = Theme.Colors.textPrimary
		else
			ready.BackgroundColor3 = Theme.Colors.accentPrimary
			ready.TextColor3 = Color3.new(1, 1, 1)
		end
		cancelPill.Visible = stage == "Ready" and not card.Visible
		cancelPill.Text = if seconds > 0 then string.format("Cancel (%ds)", seconds) else "Cancel queue"
		Components.setEnabled(
			ready,
			stage ~= nil
				and not isPartyGuest
				and stage ~= "Connecting"
				and not (stage == "Retry" and seconds > 0)
				and (stage == "Ready" or os.clock() >= busyUntil)
		)
	end

	explore.Activated:Connect(render)
	open.Activated:Connect(render)
	cancelPill.Activated:Connect(function()
		if player:GetAttribute("CityLobbyStage") == "Ready" then
			readyRemote:FireServer(false)
			render()
		end
	end)
	ready.Activated:Connect(function()
		local stage = player:GetAttribute("CityLobbyStage")
		local isReady = stage == "Ready"
		if not isReady and (not ready.Active or os.clock() < busyUntil) then
			return
		end
		if not isReady then
			busyUntil = os.clock() + 0.4
		end
		readyRemote:FireServer(not isReady)
		render()
		task.delay(0.42, render)
	end)
	hostBtn.Activated:Connect(function()
		if not partyRemote or player:GetAttribute("CityLobbyStage") == "Connecting" then
			return
		end
		local partyHost = tonumber(player:GetAttribute("CityLobbyPartyHost")) or 0
		if partyHost ~= 0 and partyHost ~= player.UserId then
			partyRemote:FireServer({ kind = "leave" })
		else
			local isOpen = player:GetAttribute("CityLobbyPartyOpen") == true
			partyRemote:FireServer({ kind = "host", open = not isOpen })
		end
	end)
	joinBtn.Activated:Connect(function()
		if player:GetAttribute("CityLobbyStage") == "Connecting" then
			return
		end
		if partyRemote and openPartyHostId then
			partyRemote:FireServer({ kind = "join", hostId = openPartyHostId })
		end
	end)
	local escConn = UserInputService.InputBegan:Connect(function(input, processed)
		if
			not processed
			and input.KeyCode == Enum.KeyCode.Escape
			and player:GetAttribute("CityLobbyStage") == "Ready"
		then
			readyRemote:FireServer(false)
			render()
		end
	end)
	gui.Destroying:Once(function()
		escConn:Disconnect()
	end)
	for _, signal in
		{
			player:GetAttributeChangedSignal("CityLobbyStage"),
			player:GetAttributeChangedSignal("CityLobbySeconds"),
			player:GetAttributeChangedSignal("CityLobbyPosition"),
			player:GetAttributeChangedSignal("CityLobbyGate"),
			player:GetAttributeChangedSignal("CityLobbyEta"),
			player:GetAttributeChangedSignal("CityLobbyError"),
			player:GetAttributeChangedSignal("CityLobbyPartyHost"),
			player:GetAttributeChangedSignal("CityLobbyPartyOpen"),
			player:GetAttributeChangedSignal("CityLobbyPartySize"),
			lobby:GetAttributeChangedSignal("Connected"),
			lobby:GetAttributeChangedSignal("Queued"),
			lobby:GetAttributeChangedSignal("Connecting"),
			lobby:GetAttributeChangedSignal("QueueRoster"),
			lobby:GetAttributeChangedSignal("OpenParties"),
		}
	do
		local connection = signal:Connect(render)
		gui.Destroying:Once(function()
			connection:Disconnect()
		end)
	end
	render()
end

return PublicLobbyController
