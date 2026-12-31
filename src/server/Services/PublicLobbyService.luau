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
local okTrainLoop, LobbyTrainLoopRules = pcall(function()
	return require(ReplicatedStorage.Shared.LobbyTrainLoopRules)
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

	-- Multi-course parkour + bounce pads + speed boost strips
	local parkourStart: { [number]: { courseId: string, t: number } } = {}
	local parkourCheckpoint: { [number]: { [string]: boolean } } = {}
	local parkourStageReached: { [number]: { [string]: number } } = {}
	local parkourBest: { [number]: { [string]: number } } = {}
	local parkourTouchCooldown: { [number]: number } = {}
	local parkourRecords: { [string]: { time: number, holder: string, medal: string } } = {}
	local bounceCooldown: { [number]: number } = {}
	local speedCooldown: { [number]: number } = {}
	local speedToken: { [number]: number } = {}

	local function serverNow(): number
		local okNow, t = pcall(function()
			return (workspace :: any):GetServerTimeNow()
		end)
		if okNow and typeof(t) == "number" then
			return t
		end
		return os.clock()
	end

	local function formatParkourTime(seconds: number): string
		if okParkour and LobbyParkourRules and typeof(LobbyParkourRules.formatTime) == "function" then
			return LobbyParkourRules.formatTime(seconds)
		end
		return string.format("%.2fs", math.max(0, seconds))
	end

	local function parkourMedalFor(courseId: string, seconds: number): string
		if okParkour and LobbyParkourRules and typeof(LobbyParkourRules.medalForTime) == "function" then
			return LobbyParkourRules.medalForTime(courseId, seconds)
		end
		return "None"
	end

	local podiumLeaderLine: TextLabel? = nil
	do
		local podium = plaza:FindFirstChild("ParkourPodium")
		local board = if podium then podium:FindFirstChild("PodiumBoard") else nil
		local display = if board then board:FindFirstChild("PodiumDisplay") else nil
		local line = if display then display:FindFirstChild("LeaderLine") else nil
		if line and line:IsA("TextLabel") then
			podiumLeaderLine = line
		end
	end

	local function refreshPodiumBoard()
		if not podiumLeaderLine then
			return
		end
		local lines = {}
		for _, id in { "Skyline", "Harbor", "Sprint" } do
			local rec = parkourRecords[id]
			if rec then
				local medalTag = if rec.medal ~= "" and rec.medal ~= "None" then (" [" .. rec.medal .. "]") else ""
				table.insert(
					lines,
					string.format("%s: %s · %s%s", id, rec.holder, formatParkourTime(rec.time), medalTag)
				)
			else
				table.insert(lines, string.format("%s: --", id))
			end
		end
		podiumLeaderLine.Text = table.concat(lines, "\n")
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
		local cpBeacon = courseModel:FindFirstChild("CheckpointBeacon")
		local cpSparkles = if cpBeacon then cpBeacon:FindFirstChild("CheckpointSparkles") else nil
		local finishSparkles = if finishCrown then finishCrown:FindFirstChild("FinishSparkles") else nil

		local totalStages = if okParkour
				and LobbyParkourRules
				and typeof(LobbyParkourRules.courseStageCount) == "function"
			then LobbyParkourRules.courseStageCount(courseId)
			else 10
		if totalStages <= 0 then
			for _, desc in courseModel:GetChildren() do
				local st = desc:GetAttribute("StageIndex")
				if typeof(st) == "number" and st > totalStages then
					totalStages = st
				end
			end
		end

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
					local reached = parkourStageReached[plr.UserId]
					if not reached then
						reached = {}
						parkourStageReached[plr.UserId] = reached
					end
					reached[courseId] = 0
					plr:SetAttribute("CityLobbyParkourCourse", courseId)
					plr:SetAttribute("CityLobbyParkourStage", "Running")
					plr:SetAttribute("CityLobbyParkourStageNum", 0)
					plr:SetAttribute("CityLobbyParkourTotal", totalStages)
					plr:SetAttribute("CityLobbyParkourStartClock", serverNow())
					plr:SetAttribute("CityLobbyParkourMedal", "")
				end)
			end)
		end

		for _, child in courseModel:GetChildren() do
			if child:IsA("BasePart") and string.sub(child.Name, 1, 5) == "Step_" then
				local stepIdx = tonumber(child:GetAttribute("StageIndex"))
				if stepIdx and stepIdx > 0 then
					pcall(function()
						child.Touched:Connect(function(hit)
							local plr = hitPlayer(hit)
							if not plr then
								return
							end
							local run = parkourStart[plr.UserId]
							if not run or run.courseId ~= courseId then
								return
							end
							local reached = parkourStageReached[plr.UserId]
							if not reached then
								reached = {}
								parkourStageReached[plr.UserId] = reached
							end
							if stepIdx > (reached[courseId] or 0) then
								reached[courseId] = stepIdx
								plr:SetAttribute("CityLobbyParkourStageNum", stepIdx)
							end
						end)
					end)
				end
			end
		end

		if checkpointPad and checkpointPad:IsA("BasePart") then
			local cpIdx = tonumber(checkpointPad:GetAttribute("StageIndex")) or 5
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
					local reached = parkourStageReached[plr.UserId]
					if not reached then
						reached = {}
						parkourStageReached[plr.UserId] = reached
					end
					if cpIdx > (reached[courseId] or 0) then
						reached[courseId] = cpIdx
						plr:SetAttribute("CityLobbyParkourStageNum", cpIdx)
					end
					if not cps[courseId] then
						cps[courseId] = true
						plr:SetAttribute("CityLobbyParkourStage", "Checkpoint")
						if cpSparkles and cpSparkles:IsA("ParticleEmitter") then
							pcall(function()
								cpSparkles:Emit(16)
							end)
						end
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
					local medal = parkourMedalFor(courseId, elapsed)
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
					plr:SetAttribute("CityLobbyParkourStageNum", totalStages)
					plr:SetAttribute("CityLobbyParkourTotal", totalStages)
					plr:SetAttribute("CityLobbyParkourLastTime", elapsed)
					plr:SetAttribute("CityLobbyParkourMedal", medal)
					plr:SetAttribute("CityLobbyParkourStartClock", 0)
					local rec = parkourRecords[courseId]
					if not rec or elapsed < rec.time then
						local holder = playerLabel(plr, uid)
						parkourRecords[courseId] = { time = elapsed, holder = holder, medal = medal }
						lobby:SetAttribute("ParkourRecordTime", elapsed)
						lobby:SetAttribute("ParkourRecordHolder", holder)
						lobby:SetAttribute("ParkourRecordCourse", courseId)
						lobby:SetAttribute("ParkourRecordMedal", medal)
						if recordLine and recordLine:IsA("TextLabel") then
							local medalSuffix = if medal ~= "None" then (" · " .. medal) else ""
							recordLine.Text = string.format(
								"Server Best: %s (%s%s)\nKeep jumping or return at summit!",
								holder,
								formatParkourTime(elapsed),
								medalSuffix
							)
						end
						refreshPodiumBoard()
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

	local speedFolder = plaza:FindFirstChild("LobbySpeedPads")
	if speedFolder then
		for _, pad in speedFolder:GetChildren() do
			if pad:IsA("BasePart") and pad:GetAttribute("SpeedMult") ~= nil then
				local mult = math.clamp(tonumber(pad:GetAttribute("SpeedMult")) or 1.45, 1.1, 2.2)
				local dur = math.clamp(tonumber(pad:GetAttribute("SpeedDuration")) or 3.0, 0.5, 6.0)
				pcall(function()
					pad.Touched:Connect(function(hit)
						local plr = hitPlayer(hit)
						if not plr then
							return
						end
						local uid = plr.UserId
						local now = os.clock()
						if now - (speedCooldown[uid] or -math.huge) < 1.2 then
							return
						end
						speedCooldown[uid] = now
						local baseSpeed = if okScale
								and typeof(PlayerScaleRules) == "table"
								and typeof(PlayerScaleRules.PLAYER_WALK_SPEED) == "number"
							then PlayerScaleRules.PLAYER_WALK_SPEED
							else 11.2
						local nextToken = (speedToken[uid] or 0) + 1
						speedToken[uid] = nextToken
						pcall(function()
							local char = plr.Character
							local hum = char and char:FindFirstChildOfClass("Humanoid")
							if hum then
								hum.WalkSpeed = math.min(28, baseSpeed * mult)
								task.delay(dur, function()
									if speedToken[uid] == nextToken and hum.Parent then
										hum.WalkSpeed = baseSpeed
									end
								end)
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
			if payload.open ~= nil and typeof(payload.open) ~= "boolean" then
				return
			end
			changed = LobbyQueue.setPartyOpen(queue, player.UserId, payload.open ~= false, now)
		elseif payload.kind == "join" then
			local hid = payload.hostId
			if
				typeof(hid) == "number"
				and hid == hid
				and math.abs(hid) < math.huge
				and math.floor(hid) == hid
				and hid > 0
			then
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

	-- Collect dynamic (moving / blinking) parkour pads
	type DynamicPadEntry = {
		pad: BasePart,
		trim: BasePart?,
		baseColor: Color3,
		trimColor: Color3,
		bx: number,
		by: number,
		bz: number,
		tx: number,
		ty: number,
		tz: number,
		spec: any,
	}
	local dynamicPads: { DynamicPadEntry } = {}
	for _, courseModel in plaza:GetChildren() do
		if courseModel:IsA("Model") and courseModel:FindFirstChild("StartPad") then
			for _, partInst in courseModel:GetChildren() do
				if partInst:IsA("BasePart") then
					local mAxis = partInst:GetAttribute("MotionAxis")
					local bPeriod = partInst:GetAttribute("BlinkPeriod")
					if typeof(mAxis) == "string" or typeof(bPeriod) == "number" then
						local trimInst = courseModel:FindFirstChild(partInst.Name .. "_Trim")
						local trimPart = if trimInst and trimInst:IsA("BasePart") then trimInst else nil
						local bx = tonumber(partInst:GetAttribute("BaseX")) or partInst.Position.X
						local by = tonumber(partInst:GetAttribute("BaseY")) or partInst.Position.Y
						local bz = tonumber(partInst:GetAttribute("BaseZ")) or partInst.Position.Z
						local tx = if trimPart
							then tonumber(trimPart:GetAttribute("BaseX")) or trimPart.Position.X
							else 0
						local ty = if trimPart
							then tonumber(trimPart:GetAttribute("BaseY")) or trimPart.Position.Y
							else 0
						local tz = if trimPart
							then tonumber(trimPart:GetAttribute("BaseZ")) or trimPart.Position.Z
							else 0
						table.insert(dynamicPads, {
							pad = partInst,
							trim = trimPart,
							baseColor = partInst.Color,
							trimColor = if trimPart then trimPart.Color else partInst.Color,
							bx = bx,
							by = by,
							bz = bz,
							tx = tx,
							ty = ty,
							tz = tz,
							spec = {
								id = partInst.Name,
								motion = if typeof(mAxis) == "string"
									then {
										axis = mAxis,
										amp = tonumber(partInst:GetAttribute("MotionAmp")) or 1.5,
										freq = tonumber(partInst:GetAttribute("MotionFreq")) or 1.4,
										phase = tonumber(partInst:GetAttribute("MotionPhase")) or 0,
									}
									else nil,
								blink = if typeof(bPeriod) == "number"
									then {
										period = bPeriod,
										duty = tonumber(partInst:GetAttribute("BlinkDuty")) or 0.6,
										phase = tonumber(partInst:GetAttribute("BlinkPhase")) or 0,
									}
									else nil,
							},
						})
					end
				end
			end
		end
	end

	-- Collect articulated ShowcaseTrain cars & rideable seats
	local loopCars: { Model } = {}
	local trainSeats: { Seat } = {}
	local seatRider: { [Seat]: Player } = {}
	if showcaseTrain and showcaseTrain:IsA("Model") then
		for _, carName in { "Car_1", "Car_2", "Car_3" } do
			local car = showcaseTrain:FindFirstChild(carName)
			if car and car:IsA("Model") and car.PrimaryPart then
				table.insert(loopCars, car)
			end
		end
		for _, desc in showcaseTrain:GetDescendants() do
			if desc:IsA("Seat") then
				table.insert(trainSeats, desc)
				pcall(function()
					desc:GetPropertyChangedSignal("Occupant"):Connect(function()
						local prev = seatRider[desc]
						if desc.Occupant == nil and prev then
							seatRider[desc] = nil
							prev:SetAttribute("CityLobbyRidingTrain", nil)
							pcall(function()
								local char = prev.Character
								local hrp = if char then char:FindFirstChild("HumanoidRootPart") else nil
								if hrp and hrp:IsA("BasePart") then
									hrp.AssemblyLinearVelocity = Vector3.zero
								end
								if char and char:IsA("Model") then
									char:PivotTo(CFrame.new(10.5, 3.2, 18.5))
								end
							end)
						end
					end)
				end)
			end
		end
	end

	local expressKiosk = plaza:FindFirstChild("LobbyExpressKiosk")
	local exBoard = if expressKiosk then expressKiosk:FindFirstChild("KioskBoard") else nil
	local boardTrainPrompt = if exBoard then exBoard:FindFirstChild("BoardLoopTrainPrompt") else nil
	if boardTrainPrompt and boardTrainPrompt:IsA("ProximityPrompt") then
		pcall(function()
			boardTrainPrompt.Triggered:Connect(function(plr)
				if plr:GetAttribute("CityLobbyRidingTrain") == true then
					return
				end
				local char = plr.Character
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				if not char or not hum or hum.Health <= 0 or hum.SeatPart ~= nil then
					return
				end
				local chosenSeat: Seat? = nil
				for _, s in trainSeats do
					if s.Occupant == nil then
						chosenSeat = s
						break
					end
				end
				if not chosenSeat then
					return
				end
				seatRider[chosenSeat] = plr
				plr:SetAttribute("CityLobbyRidingTrain", true)
				pcall(function()
					char:PivotTo(chosenSeat.CFrame * CFrame.new(0, 1.8, 0))
					chosenSeat:Sit(hum)
				end)
			end)
		end)
	end

	local trainDist = if okTrainLoop and LobbyTrainLoopRules then LobbyTrainLoopRules.STATION_DISTANCE else 72
	local trainSpeed = 16
	local trainDwell = 0

	pcall(function()
		local animConn: RBXScriptConnection? = nil
		animConn = RunService.Heartbeat:Connect(function(dt)
			if not lobby.Parent then
				if animConn then
					animConn:Disconnect()
					animConn = nil
				end
				return
			end
			local safeDt = math.min(dt or 0.016, 0.1)
			local t = os.clock()

			if okParkour and LobbyParkourRules and #dynamicPads > 0 then
				for _, entry in dynamicPads do
					if entry.spec.motion and typeof(LobbyParkourRules.sampleMotionOffset) == "function" then
						local dx, dy, dz = LobbyParkourRules.sampleMotionOffset(entry.spec, t)
						entry.pad.CFrame = CFrame.new(entry.bx + dx, entry.by + dy, entry.bz + dz)
						if entry.trim then
							entry.trim.CFrame = CFrame.new(entry.tx + dx, entry.ty + dy, entry.tz + dz)
						end
					end
					if entry.spec.blink and typeof(LobbyParkourRules.blinkState) == "function" then
						local bState = LobbyParkourRules.blinkState(entry.spec, t)
						if bState == "gone" then
							entry.pad.Transparency = 0.86
							entry.pad.CanCollide = false
							entry.pad.CanTouch = false
							if entry.trim then
								entry.trim.Transparency = 0.86
							end
						elseif bState == "warning" then
							entry.pad.Transparency = 0.25
							entry.pad.Color = Color3.fromRGB(255, 138, 64)
							entry.pad.CanCollide = true
							entry.pad.CanTouch = true
							if entry.trim then
								entry.trim.Transparency = 0
							end
						else
							entry.pad.Transparency = 0
							entry.pad.Color = entry.baseColor
							entry.pad.CanCollide = true
							entry.pad.CanTouch = true
							if entry.trim then
								entry.trim.Transparency = 0
								entry.trim.Color = entry.trimColor
							end
						end
					end
				end
			end

			if #loopCars > 0 and okTrainLoop and LobbyTrainLoopRules then
				local nextDist, nextSpd, nextDwell =
					LobbyTrainLoopRules.stepLoop(trainDist, trainSpeed, trainDwell, safeDt)
				trainDist, trainSpeed, trainDwell = nextDist, nextSpd, nextDwell
				local spacing = LobbyTrainLoopRules.CAR_SPACING
				for idx, car in loopCars do
					local pose = LobbyTrainLoopRules.samplePose(trainDist - (idx - 1) * spacing)
					car:PivotTo(CFrame.new(pose.x, 15.95, pose.z) * CFrame.Angles(0, pose.yaw, 0))
				end
			elseif showcaseTrain and showcaseTrain:IsA("Model") and showcaseTrain.PrimaryPart then
				local trainX = ((t * 28 + 110) % 220) - 110
				showcaseTrain:PivotTo(CFrame.new(trainX, 15.95, -84))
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
