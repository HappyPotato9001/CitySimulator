--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local RunService = game:GetService("RunService")

local LobbyQueue = require(ReplicatedStorage.Shared.LobbyQueue)
local okScale, PlayerScaleRules = pcall(function()
	return require(ReplicatedStorage.Shared.PlayerScaleRules)
end)
local okParkour, LobbyParkourRules = pcall(function()
	return require(ReplicatedStorage.Shared.LobbyParkourRules)
end)

local PublicLobbyService = {}

local LobbyPlaza = require(script.Parent.LobbyPlaza)

local GATE_IDLE_COLOR = Color3.fromRGB(62, 205, 190)
local GATE_READY_COLOR = Color3.fromRGB(240, 184, 72)
local GATE_LAUNCH_COLOR = Color3.fromRGB(88, 216, 140)

local function targetCharacterScale(): number
	if
		okScale
		and typeof(PlayerScaleRules) == "table"
		and typeof(PlayerScaleRules.PLAYER_CHARACTER_SCALE) == "number"
	then
		return PlayerScaleRules.PLAYER_CHARACTER_SCALE
	end
	return 0.61
end

local function scaleLobbyCharacter(character: Instance)
	local ok, humanoid = pcall(function()
		return character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 4)
	end)
	if not ok or not humanoid then
		return
	end
	local scale = targetCharacterScale()
	local scaled = pcall(function()
		(character :: any):ScaleTo(scale)
	end)
	if not scaled then
		pcall(function()
			for _, valueName in { "BodyDepthScale", "BodyHeightScale", "BodyWidthScale", "HeadScale" } do
				local val = humanoid:FindFirstChild(valueName)
				if val and val:IsA("NumberValue") then
					local base = val:GetAttribute("CityBaseScale")
					if typeof(base) ~= "number" or base <= 0 then
						base = val.Value
						val:SetAttribute("CityBaseScale", base)
					end
					val.Value = base * scale
				end
			end
		end)
	end
	if okScale and typeof(PlayerScaleRules) == "table" then
		pcall(function()
			if typeof(PlayerScaleRules.PLAYER_WALK_SPEED) == "number" then
				(humanoid :: Humanoid).WalkSpeed = PlayerScaleRules.PLAYER_WALK_SPEED
			end
			if typeof(PlayerScaleRules.PLAYER_JUMP_POWER) == "number" then
				local hum = humanoid :: Humanoid
				hum.UseJumpPower = true
				hum.JumpPower = PlayerScaleRules.PLAYER_JUMP_POWER
			end
		end)
	end
end

local function playerLabel(player: any, userId: number): string
	local ok, name = pcall(function()
		return player.DisplayName or player.Name
	end)
	if ok and typeof(name) == "string" and name ~= "" then
		return name
	end
	return "Mayor #" .. tostring(userId)
end

local function updateCharacterBadge(player: any, stage: string, seconds: number, position: number?)
	local okChar, character = pcall(function()
		return player.Character
	end)
	if not okChar or not character then
		return
	end
	local okHead, head = pcall(function()
		return character:FindFirstChild("Head")
	end)
	if not okHead or not head then
		return
	end
	local existing = head:FindFirstChild("LobbyStatusBadge")
	if stage ~= "Ready" and stage ~= "Connecting" then
		if existing then
			existing:Destroy()
		end
		return
	end
	local badge = existing
	local label: TextLabel? = nil
	if not badge then
		local bb = Instance.new("BillboardGui")
		bb.Name = "LobbyStatusBadge"
		bb.Size = UDim2.fromOffset(170, 34)
		bb.StudsOffset = Vector3.new(0, 2.4, 0)
		bb.AlwaysOnTop = true
		bb.MaxDistance = 75
		local txt = Instance.new("TextLabel")
		txt.Name = "BadgeText"
		txt.Size = UDim2.fromScale(1, 1)
		txt.BackgroundColor3 = Color3.fromRGB(22, 29, 36)
		txt.BackgroundTransparency = 0.2
		txt.Font = Enum.Font.GothamBold
		txt.TextSize = 13
		txt.TextColor3 = Color3.new(1, 1, 1)
		txt.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = txt
		txt.Parent = bb
		bb.Parent = head
		badge = bb
		label = txt
	else
		local found = badge:FindFirstChild("BadgeText")
		if found and found:IsA("TextLabel") then
			label = found
		end
	end
	if label then
		if stage == "Connecting" then
			label.Text = "Launching private city…"
			label.TextColor3 = GATE_LAUNCH_COLOR
		else
			local rankText = if position then string.format("#%d · ", position) else ""
			label.Text = if seconds > 0
				then string.format("Ready %s(%ds)", rankText, seconds)
				else string.format("In Queue %s", rankText)
			label.TextColor3 = GATE_READY_COLOR
		end
	end
end

local function buildPlaza(): Model
	local plaza = LobbyPlaza.build(workspace, if okParkour then LobbyParkourRules else nil)
	local lighting = game:GetService("Lighting")
	pcall(function()
		lighting.ClockTime = 16.3
		lighting.Brightness = 2.4
		lighting.GlobalShadows = true
		lighting.Ambient = Color3.fromRGB(108, 114, 126)
		lighting.OutdoorAmbient = Color3.fromRGB(148, 152, 160)
	end)
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Color = Color3.fromRGB(208, 226, 228)
	atmosphere.Decay = Color3.fromRGB(124, 148, 158)
	atmosphere.Density = 0.22
	atmosphere.Haze = 0.85
	atmosphere.Parent = lighting
	pcall(function()
		local bloom = Instance.new("BloomEffect")
		bloom.Intensity = 0.35
		bloom.Size = 18
		bloom.Threshold = 1.05
		bloom.Parent = lighting

		local rays = Instance.new("SunRaysEffect")
		rays.Intensity = 0.08
		rays.Spread = 0.5
		rays.Parent = lighting

		local cc = Instance.new("ColorCorrectionEffect")
		cc.Saturation = 0.08
		cc.Contrast = 0.06
		cc.Parent = lighting

		local terrain = workspace:FindFirstChildOfClass("Terrain")
		if terrain then
			local clouds = Instance.new("Clouds")
			clouds.Cover = 0.45
			clouds.Density = 0.6
			clouds.Color = Color3.fromRGB(252, 240, 224)
			clouds.Parent = terrain
		end
	end)
	return plaza
end

function PublicLobbyService.start()
	local queue = LobbyQueue.new()
	local readyLastAction: { [number]: number } = {}
	local partyLastAction: { [number]: number } = {}
	local studio = RunService:IsStudio()
	local lobby = Instance.new("Folder")
	lobby.Name = "CityLobby"
	lobby:SetAttribute("StudioPreview", studio)
	local request = Instance.new("RemoteEvent")
	request.Name = "SetReady"
	request.Parent = lobby
	local partyRemote = Instance.new("RemoteEvent")
	partyRemote.Name = "PartyAction"
	partyRemote.Parent = lobby

	local plaza = buildPlaza()
	local statusLine: TextLabel? = nil
	local queueLine: TextLabel? = nil
	local gateEntries: { { index: number, pad: Part, signLabel: TextLabel? } } = {}

	local terminal = plaza:FindFirstChild("Grand Central Terminal")
	if terminal then
		local board = terminal:FindFirstChild("DepartureBoard")
		local display = if board then board:FindFirstChild("BoardDisplay") else nil
		if display then
			local s = display:FindFirstChild("StatusLine")
			local q = display:FindFirstChild("QueueLine")
			if s and s:IsA("TextLabel") then
				statusLine = s
			end
			if q and q:IsA("TextLabel") then
				queueLine = q
			end
		end
	end

	local function setAttrIfChanged(inst: any, attr: string, value: any)
		if inst:GetAttribute(attr) ~= value then
			inst:SetAttribute(attr, value)
		end
	end

	-- Multi-course parkour + bounce pads
	local parkourStart: { [number]: { courseId: string, t: number } } = {}
	local parkourCheckpoint: { [number]: { [string]: boolean } } = {}
	local parkourBest: { [number]: { [string]: number } } = {}
	local parkourTouchCooldown: { [number]: number } = {}
	local parkourRecords: { [string]: { time: number, holder: string } } = {}
	local bounceCooldown: { [number]: number } = {}

	local function formatParkourTime(seconds: number): string
		if okParkour and LobbyParkourRules and typeof(LobbyParkourRules.formatTime) == "function" then
			return LobbyParkourRules.formatTime(seconds)
		end
		return string.format("%.2fs", math.max(0, seconds))
	end

	local function hitPlayer(hit: Instance): Player?
		if not hit or not hit.Parent then
			return nil
		end
		local okPlr, plr = pcall(function()
			return Players:GetPlayerFromCharacter(hit.Parent)
		end)
		if okPlr and plr then
			return plr
		end
		return nil
	end

	local function touchDebounced(uid: number): boolean
		local now = os.clock()
		if now - (parkourTouchCooldown[uid] or -math.huge) < 0.45 then
			return false
		end
		parkourTouchCooldown[uid] = now
		return true
	end

	local function teleportToPad(player: Player, targetPad: Instance?)
		if not targetPad or not targetPad:IsA("BasePart") then
			return
		end
		pcall(function()
			local char = player.Character
			if char and char:IsA("Model") then
				char:PivotTo(CFrame.new(targetPad.Position + Vector3.new(0, 3.2, 0)))
			end
		end)
	end

	local function wireParkourCourse(courseModel: Instance)
		local courseId = (courseModel:GetAttribute("CourseId") :: any) or courseModel.Name
		if typeof(courseId) ~= "string" then
			courseId = courseModel.Name
		end
		local startPad = courseModel:FindFirstChild("StartPad")
		local checkpointPad = courseModel:FindFirstChild("CheckpointPad")
		local finishPad = courseModel:FindFirstChild("FinishPad")
		local board = courseModel:FindFirstChild("ParkourBoard")
		local boardDisplay = if board then board:FindFirstChild("ParkourBoardDisplay") else nil
		local recordLine = if boardDisplay then boardDisplay:FindFirstChild("RecordLine") else nil
		local cpPost = courseModel:FindFirstChild("CheckpointPost")
		local cpPrompt = if cpPost then cpPost:FindFirstChild("CheckpointReturnPrompt") else nil
		local finishTrophy = courseModel:FindFirstChild("FinishTrophy")
		local retPrompt = if finishTrophy then finishTrophy:FindFirstChild("ReturnPlazaPrompt") else nil
		local finishCrown = courseModel:FindFirstChild("FinishCrown")
		local finishSparkles = if finishCrown then finishCrown:FindFirstChild("FinishSparkles") else nil

		if startPad and startPad:IsA("BasePart") then
			pcall(function()
				startPad.Touched:Connect(function(hit)
					local plr = hitPlayer(hit)
					if not plr or not touchDebounced(plr.UserId) then
						return
					end
					parkourStart[plr.UserId] = { courseId = courseId, t = os.clock() }
					local cps = parkourCheckpoint[plr.UserId]
					if not cps then
						cps = {}
						parkourCheckpoint[plr.UserId] = cps
					end
					cps[courseId] = false
					plr:SetAttribute("CityLobbyParkourCourse", courseId)
					plr:SetAttribute("CityLobbyParkourStage", "Running")
				end)
			end)
		end

		if checkpointPad and checkpointPad:IsA("BasePart") then
			pcall(function()
				checkpointPad.Touched:Connect(function(hit)
					local plr = hitPlayer(hit)
					if not plr or not touchDebounced(plr.UserId) then
						return
					end
					local run = parkourStart[plr.UserId]
					if not run or run.courseId ~= courseId then
						return
					end
					local cps = parkourCheckpoint[plr.UserId]
					if not cps then
						cps = {}
						parkourCheckpoint[plr.UserId] = cps
					end
					if not cps[courseId] then
						cps[courseId] = true
						plr:SetAttribute("CityLobbyParkourStage", "Checkpoint")
					end
				end)
			end)
		end

		if finishPad and finishPad:IsA("BasePart") then
			pcall(function()
				finishPad.Touched:Connect(function(hit)
					local plr = hitPlayer(hit)
					if not plr or not touchDebounced(plr.UserId) then
						return
					end
					local uid = plr.UserId
					local run = parkourStart[uid]
					if not run or run.courseId ~= courseId then
						return
					end
					parkourStart[uid] = nil
					local elapsed = math.max(0.1, os.clock() - run.t)
					local bestMap = parkourBest[uid]
					if not bestMap then
						bestMap = {}
						parkourBest[uid] = bestMap
					end
					local prevBest = bestMap[courseId]
					if not prevBest or elapsed < prevBest then
						bestMap[courseId] = elapsed
						plr:SetAttribute("CityLobbyParkourBest", elapsed)
					end
					plr:SetAttribute("CityLobbyParkourCourse", courseId)
					plr:SetAttribute("CityLobbyParkourStage", "Finished")
					local rec = parkourRecords[courseId]
					if not rec or elapsed < rec.time then
						local holder = playerLabel(plr, uid)
						parkourRecords[courseId] = { time = elapsed, holder = holder }
						lobby:SetAttribute("ParkourRecordTime", elapsed)
						lobby:SetAttribute("ParkourRecordHolder", holder)
						lobby:SetAttribute("ParkourRecordCourse", courseId)
						if recordLine and recordLine:IsA("TextLabel") then
							recordLine.Text = string.format(
								"Server Best: %s (%s)\nKeep jumping or return at summit!",
								holder,
								formatParkourTime(elapsed)
							)
						end
					end
					if finishSparkles and finishSparkles:IsA("ParticleEmitter") then
						pcall(function()
							finishSparkles:Emit(28)
						end)
					end
				end)
			end)
		end

		if cpPrompt and cpPrompt:IsA("ProximityPrompt") then
			pcall(function()
				cpPrompt.Triggered:Connect(function(plr)
					local cps = parkourCheckpoint[plr.UserId]
					if cps and cps[courseId] then
						teleportToPad(plr, checkpointPad)
					end
				end)
			end)
		end

		if retPrompt and retPrompt:IsA("ProximityPrompt") then
			pcall(function()
				retPrompt.Triggered:Connect(function(plr)
					teleportToPad(plr, startPad)
				end)
			end)
		end
	end

	for _, child in plaza:GetChildren() do
		if child:IsA("Model") and child:FindFirstChild("StartPad") and child:FindFirstChild("FinishPad") then
			wireParkourCourse(child)
		end
	end

	local bounceFolder = plaza:FindFirstChild("LobbyBouncePads")
	if bounceFolder then
		for _, pad in bounceFolder:GetChildren() do
			if pad:IsA("BasePart") and pad:GetAttribute("BounceBoost") ~= nil then
				local boost = tonumber(pad:GetAttribute("BounceBoost")) or 72
				pcall(function()
					pad.Touched:Connect(function(hit)
						local plr = hitPlayer(hit)
						if not plr then
							return
						end
						local uid = plr.UserId
						local now = os.clock()
						if now - (bounceCooldown[uid] or -math.huge) < 0.7 then
							return
						end
						bounceCooldown[uid] = now
						pcall(function()
							local char = plr.Character
							local root = char and char:FindFirstChild("HumanoidRootPart")
							if root and root:IsA("BasePart") then
								local vel = root.AssemblyLinearVelocity
								root.AssemblyLinearVelocity = Vector3.new(vel.X, math.max(vel.Y, boost), vel.Z)
							end
						end)
					end)
				end)
			end
		end
	end

	local function publish()
		local now = os.clock()
		local connected, queued, connecting = 0, 0, 0
		local openParties: { string } = {}
		for userId, entry in queue.entries do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				connected += 1
				if entry.stage == "Ready" then
					queued += 1
				elseif entry.stage == "Connecting" then
					connecting += 1
				end
				local seconds = if entry.stage == "Ready" or entry.stage == "Retry"
					then math.max(0, math.ceil(entry.deadline - now))
					else 0
				local pos = LobbyQueue.getPosition(queue, userId)
				local eta = LobbyQueue.estimateWaitSeconds(queue, userId, now)
				local partySize = if entry.partyHostId then #LobbyQueue.getPartyMembers(queue, entry.partyHostId) else 0
				setAttrIfChanged(player, "CityLobbyStage", entry.stage)
				setAttrIfChanged(player, "CityLobbySeconds", seconds)
				setAttrIfChanged(player, "CityLobbyPosition", pos or 0)
				setAttrIfChanged(player, "CityLobbyGate", entry.gateIndex or 0)
				setAttrIfChanged(player, "CityLobbyEta", eta)
				setAttrIfChanged(player, "CityLobbyPartyHost", entry.partyHostId or 0)
				setAttrIfChanged(player, "CityLobbyPartyOpen", entry.partyOpen == true)
				setAttrIfChanged(player, "CityLobbyPartySize", partySize)
				updateCharacterBadge(player, entry.stage, seconds, pos)
				if
					entry.partyHostId == userId
					and entry.partyOpen == true
					and entry.stage ~= "Connecting"
					and partySize < LobbyQueue.MAX_PARTY_SIZE
				then
					local cleanName = string.gsub(playerLabel(player, userId), "[|;]", " ")
					table.insert(openParties, string.format("%d|%s|%d", userId, cleanName, partySize))
				end
			end
		end
		table.sort(openParties)
		setAttrIfChanged(lobby, "Connected", connected)
		setAttrIfChanged(lobby, "Queued", queued)
		setAttrIfChanged(lobby, "Connecting", connecting)
		setAttrIfChanged(lobby, "OpenParties", table.concat(openParties, ";"))

		local ordered = LobbyQueue.getQueuedList(queue)
		local rosterRows: { string } = {}
		local boardNames: { string } = {}
		for idx, uid in ordered do
			local plr = Players:GetPlayerByUserId(uid)
			local ent = queue.entries[uid]
			local labelText = if plr then playerLabel(plr, uid) else ("Mayor #" .. tostring(uid))
			local gateText = if ent and ent.gateIndex then ("Gate " .. tostring(ent.gateIndex) .. " · ") else ""
			local pSize = if ent and ent.partyHostId == uid then #LobbyQueue.getPartyMembers(queue, uid) else 1
			local coopTag = if pSize > 1 then string.format(" Co-Op %d/%d", pSize, LobbyQueue.MAX_PARTY_SIZE) else ""
			if idx <= 4 then
				if ent and ent.stage == "Connecting" then
					table.insert(rosterRows, string.format("%s%s%s · Launching", gateText, labelText, coopTag))
				else
					local rem = if ent then math.max(0, math.ceil(ent.deadline - now)) else 0
					table.insert(rosterRows, string.format("%s%s%s · %ds", gateText, labelText, coopTag, rem))
				end
			end
			if idx <= 3 then
				if ent and ent.stage == "Connecting" then
					table.insert(boardNames, labelText .. " (Launching)")
				else
					table.insert(boardNames, string.format("#%d %s", idx, labelText))
				end
			end
		end
		if #ordered > 3 then
			table.insert(boardNames, string.format("+%d more", #ordered - 3))
		end
		setAttrIfChanged(lobby, "QueueRoster", table.concat(rosterRows, "\n"))

		if statusLine then
			statusLine.Text = string.format("%d in Plaza · %d Ready · %d Launching", connected, queued, connecting)
		end
		if queueLine then
			if #boardNames == 0 then
				queueLine.Text = "Step into a Departure Gate or click Ready up to launch"
			else
				queueLine.Text = "Next Departures: " .. table.concat(boardNames, " · ")
			end
		end

		for _, g in gateEntries do
			local occId = LobbyQueue.getGateOccupant(queue, g.index)
			local occEntry = if occId then queue.entries[occId] else nil
			if occId and occEntry then
				local occPlr = Players:GetPlayerByUserId(occId)
				local occName = if occPlr then playerLabel(occPlr, occId) else ("Mayor #" .. tostring(occId))
				local rem = math.max(0, math.ceil(occEntry.deadline - now))
				local pSize = if occEntry.partyHostId == occId then #LobbyQueue.getPartyMembers(queue, occId) else 1
				if occEntry.stage == "Connecting" then
					g.pad.Color = GATE_LAUNCH_COLOR
					if g.signLabel then
						g.signLabel.Text = string.format("GATE %d · LAUNCHING", g.index)
					end
				else
					g.pad.Color = GATE_READY_COLOR
					if g.signLabel then
						g.signLabel.Text = if pSize > 1
							then string.format(
								"GATE %d · CO-OP %d/%d (%ds)",
								g.index,
								pSize,
								LobbyQueue.MAX_PARTY_SIZE,
								rem
							)
							else string.format("GATE %d · %s (%ds)", g.index, occName, rem)
					end
				end
			else
				g.pad.Color = GATE_IDLE_COLOR
				if g.signLabel then
					g.signLabel.Text = string.format("GATE %d · OPEN", g.index)
				end
			end
		end
	end

	local gatesFolder = plaza:FindFirstChild("DepartureGates")
	if gatesFolder then
		for _, gate in gatesFolder:GetChildren() do
			local gateIdx = tonumber(string.match(gate.Name, "%d+")) or (#gateEntries + 1)
			local pad = gate:FindFirstChild("Pad")
			local signPart = gate:FindFirstChild("Gate sign")
			local labelGui = if signPart then signPart:FindFirstChild("Label") else nil
			local signLabel = if labelGui then labelGui:FindFirstChildOfClass("TextLabel") else nil
			if pad and pad:IsA("Part") then
				table.insert(gateEntries, { index = gateIdx, pad = pad, signLabel = signLabel })
				local prompt = pad:FindFirstChild("QueuePrompt")
				if prompt and prompt:IsA("ProximityPrompt") then
					pcall(function()
						prompt.Triggered:Connect(function(player: Player)
							local tNow = os.clock()
							local entry = queue.entries[player.UserId]
							local wantReady = not entry or entry.stage ~= "Ready"
							if LobbyQueue.setReady(queue, player.UserId, wantReady, tNow) then
								if wantReady then
									LobbyQueue.assignGate(queue, player.UserId, gateIdx)
								end
								player:SetAttribute("CityLobbyError", "")
								publish()
							end
						end)
					end)
				end
				pcall(function()
					pad.Touched:Connect(function(hit: BasePart)
						local char = hit and hit.Parent
						if not char then
							return
						end
						local okP, player = pcall(function()
							return Players:GetPlayerFromCharacter(char)
						end)
						if okP and player then
							local tNow = os.clock()
							if LobbyQueue.canAutoQueue(queue, player.UserId, tNow) then
								if LobbyQueue.setReady(queue, player.UserId, true, tNow) then
									LobbyQueue.assignGate(queue, player.UserId, gateIdx)
									player:SetAttribute("CityLobbyError", "")
									publish()
								end
							end
						end
					end)
				end)
			end
		end
	end

	local function joined(player: Player)
		LobbyQueue.add(queue, player.UserId)
		player:SetAttribute("CityLobbyError", "")
		pcall(function()
			if player.CharacterAdded then
				player.CharacterAdded:Connect(function(character)
					scaleLobbyCharacter(character)
					publish()
				end)
			end
			if player.Character then
				scaleLobbyCharacter(player.Character)
			end
		end)
		publish()
	end
	Players.PlayerAdded:Connect(joined)
	Players.PlayerRemoving:Connect(function(player)
		readyLastAction[player.UserId] = nil
		partyLastAction[player.UserId] = nil
		parkourStart[player.UserId] = nil
		parkourCheckpoint[player.UserId] = nil
		parkourBest[player.UserId] = nil
		parkourTouchCooldown[player.UserId] = nil
		LobbyQueue.remove(queue, player.UserId)
		publish()
	end)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	request.OnServerEvent:Connect(function(player, ready)
		if typeof(ready) ~= "boolean" then
			return
		end
		local now = os.clock()
		if ready and now - (readyLastAction[player.UserId] or -math.huge) < 0.2 then
			return
		end
		if ready then
			readyLastAction[player.UserId] = now
		end
		if LobbyQueue.setReady(queue, player.UserId, ready, now) then
			player:SetAttribute("CityLobbyError", "")
			publish()
		end
	end)
	partyRemote.OnServerEvent:Connect(function(player, payload)
		if typeof(payload) ~= "table" or typeof(payload.kind) ~= "string" then
			return
		end
		local now = os.clock()
		if now - (partyLastAction[player.UserId] or -math.huge) < 0.25 then
			return
		end
		partyLastAction[player.UserId] = now
		local changed = false
		if payload.kind == "host" then
			changed = LobbyQueue.setPartyOpen(queue, player.UserId, payload.open ~= false, now)
		elseif payload.kind == "join" then
			local hid = payload.hostId
			if typeof(hid) == "number" and hid == hid and math.abs(hid) < math.huge and math.floor(hid) == hid then
				changed = LobbyQueue.joinParty(queue, player.UserId, hid, now)
			end
		elseif payload.kind == "leave" then
			changed = LobbyQueue.leaveParty(queue, player.UserId)
		end
		if changed then
			player:SetAttribute("CityLobbyError", "")
			publish()
		end
	end)
	TeleportService.TeleportInitFailed:Connect(function(player, result, _message, placeId, options)
		if placeId ~= game.PlaceId or not options or result == Enum.TeleportResult.IsTeleporting then
			return
		end
		local data = options:GetTeleportData()
		if
			typeof(data) == "table"
			and typeof(data.cityQueueAttempt) == "number"
			and LobbyQueue.fail(queue, player.UserId, data.cityQueueAttempt, os.clock())
		then
			warn("[PublicLobby] City teleport did not start:", result.Name)
			player:SetAttribute("CityLobbyError", "Teleport interrupted (" .. result.Name .. "). Ready to retry.")
			publish()
		end
	end)
	publish()
	lobby.Parent = ReplicatedStorage

	local showcaseTrain = plaza:FindFirstChild("ShowcaseTrain")
	local harborFerry = plaza:FindFirstChild("HarborFerry")
	pcall(function()
		local animConn: RBXScriptConnection? = nil
		animConn = RunService.Heartbeat:Connect(function()
			if not lobby.Parent then
				if animConn then
					animConn:Disconnect()
					animConn = nil
				end
				return
			end
			local t = os.clock()
			if showcaseTrain and showcaseTrain:IsA("Model") and showcaseTrain.PrimaryPart then
				local trainX = ((t * 28 + 110) % 220) - 110
				showcaseTrain:PivotTo(CFrame.new(trainX, 16.4, -84))
			end
			if harborFerry and harborFerry:IsA("Model") and harborFerry.PrimaryPart then
				local ferryX = 115 - ((t * 6) % 230)
				local waveY = -1.6 + math.sin(t * 1.6) * 0.16
				harborFerry:PivotTo(CFrame.new(ferryX, waveY, -124))
			end
		end)
	end)

	task.spawn(function()
		while lobby.Parent do
			local batchIds, attempt = LobbyQueue.takeNextBatch(queue, os.clock())
			if batchIds and attempt then
				local batchPlayers: { Player } = {}
				for _, uid in batchIds do
					local plr = Players:GetPlayerByUserId(uid)
					if plr then
						table.insert(batchPlayers, plr)
					end
				end
				if #batchPlayers > 0 then
					local transferIds, transferAttempt = batchIds, attempt
					local hostId = transferIds[1]
					task.spawn(function()
						local ok = not studio
							and pcall(function()
								local options = Instance.new("TeleportOptions")
								options.ShouldReserveServer = true
								options:SetTeleportData({
									cityQueueAttempt = transferAttempt,
									partyHostId = hostId,
								})
								TeleportService:TeleportAsync(game.PlaceId, batchPlayers, options)
							end)
						if not ok then
							for _, p in batchPlayers do
								p:SetAttribute(
									"CityLobbyError",
									if studio
										then "Studio preview only — private servers launch when published."
										else "Server launch delayed — retry available in 3s."
								)
							end
							if LobbyQueue.failBatch(queue, transferIds, transferAttempt, os.clock()) then
								publish()
							end
						end
					end)
				else
					for _, uid in batchIds do
						LobbyQueue.remove(queue, uid)
					end
				end
			end
			publish()
			task.wait(0.25)
		end
	end)
end

return PublicLobbyService
