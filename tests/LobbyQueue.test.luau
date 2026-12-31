local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local lobbyQueue = require("../src/shared/LobbyQueue")
local ReturnToLobbyRules = require("../src/shared/ReturnToLobbyRules")
local LobbyParkourRules = require("../src/shared/LobbyParkourRules")
local PlayerScaleRules = require("../src/shared/PlayerScaleRules")

assert(lobbyQueue.isLobby(true, false, false, "", 0))
assert(not lobbyQueue.isLobby(true, false, false, "reserved-id", 0))
assert(lobbyQueue.isLobby(true, false, false, "vip-id", 123))
assert(not lobbyQueue.isLobby(true, true, false, "", 0))
assert(lobbyQueue.isLobby(true, true, true, "", 0))
assert(not lobbyQueue.isLobby(false, false, false, "", 0))

do
	local arrival =
		{ SourceGameId = 101, SourcePlaceId = 202, TeleportData = { cityQueueAttempt = 1, partyHostId = 30 } }
	local designated = lobbyQueue.getArrivalHost(arrival, 101, 202)
	assert(designated == 30)
	assert(not lobbyQueue.canClaimCitySlot(31, designated, 50, 49), "a guest can arrive before the host")
	assert(lobbyQueue.canClaimCitySlot(30, designated, 50, 49), "the chosen host can open their slot on arrival")
	assert(lobbyQueue.canClaimCitySlot(31, designated, 50, 50), "guests can recover if the host never arrives")
	assert(lobbyQueue.canClaimCitySlot(31, nil, 0, 20), "direct and Studio joins use the normal first player rule")
	assert(lobbyQueue.getArrivalHost(arrival, 102, 202) == nil)
	assert(lobbyQueue.getArrivalHost(arrival, 101, 203) == nil)
	arrival.TeleportData.partyHostId = math.huge
	assert(lobbyQueue.getArrivalHost(arrival, 101, 202) == nil)
end

assert(ReturnToLobbyRules.matchesAttempt({ cityLobbyReturnAttempt = 5 }, 5))
assert(not ReturnToLobbyRules.matchesAttempt({ cityLobbyReturnAttempt = 4 }, 5), "late failure cannot cancel a retry")
assert(not ReturnToLobbyRules.matchesAttempt({ cityQueueAttempt = 5 }, 5), "outbound failure is unrelated")
assert(string.find(ReturnToLobbyRules.transferFailureMessage(true), "City saved", 1, true))
assert(not string.find(ReturnToLobbyRules.transferFailureMessage(false), "City saved", 1, true))

local queue = lobbyQueue.new()
for userId = 1, lobbyQueue.MAX_TRANSFERS + 1 do
	lobbyQueue.add(queue, userId)
	assert(lobbyQueue.setReady(queue, userId, true, 1))
end
assert(lobbyQueue.takeNext(queue, 4.99) == nil)
for expected = 1, lobbyQueue.MAX_TRANSFERS do
	local userId, attempt = lobbyQueue.takeNext(queue, 5)
	assert(userId == expected and attempt == expected)
	assert(not lobbyQueue.setReady(queue, userId, false, 6))
end
assert(lobbyQueue.takeNext(queue, 5) == nil)
assert(lobbyQueue.fail(queue, 1, 1, 6))
assert(not lobbyQueue.setReady(queue, 1, true, 7))
assert(lobbyQueue.takeNext(queue, 7) == lobbyQueue.MAX_TRANSFERS + 1)
assert(lobbyQueue.setReady(queue, 1, true, 9))
assert(lobbyQueue.takeNext(queue, 13) == nil)
assert(lobbyQueue.takeNext(queue, 51) == 1)
assert(not lobbyQueue.fail(queue, 1, 1, 51), "a late failure cannot reset the new attempt")

do
	local pq = lobbyQueue.new()
	for uid = 10, 12 do
		lobbyQueue.add(pq, uid)
		assert(lobbyQueue.setReady(pq, uid, true, uid))
	end
	assert(lobbyQueue.getPosition(pq, 10) == 1)
	assert(lobbyQueue.getPosition(pq, 11) == 2)
	assert(lobbyQueue.getPosition(pq, 12) == 3)
	assert(lobbyQueue.getPosition(pq, 99) == nil)
	local ordered = lobbyQueue.getQueuedList(pq)
	assert(#ordered == 3 and ordered[1] == 10 and ordered[2] == 11 and ordered[3] == 12)
	local total, readyCount, connectingCount = lobbyQueue.countByStage(pq)
	assert(total == 3 and readyCount == 3 and connectingCount == 0)
	local nextId = lobbyQueue.takeNext(pq, 20)
	assert(nextId == 10)
	local total2, ready2, conn2 = lobbyQueue.countByStage(pq)
	assert(total2 == 3 and ready2 == 2 and conn2 == 1)
	assert(lobbyQueue.getPosition(pq, 11) == 1)
	local ordered2 = lobbyQueue.getQueuedList(pq)
	assert(ordered2[1] == 10 and ordered2[2] == 11 and ordered2[3] == 12)
end

do
	local iq = lobbyQueue.new()
	lobbyQueue.add(iq, 77)
	assert(lobbyQueue.canAutoQueue(iq, 77, 10))
	assert(lobbyQueue.setReady(iq, 77, true, 10))
	-- Instant cancel works even 0.01s later (bypasses ACTION_INTERVAL)
	assert(lobbyQueue.setReady(iq, 77, false, 10.01), "accidental queue must cancel immediately")
	assert(not lobbyQueue.canAutoQueue(iq, 77, 11.0), "pad auto-queue must wait out cancel grace period")
	assert(not lobbyQueue.canAutoQueue(iq, 77, 13.5), "still inside 3.5s grace period boundary")
	assert(lobbyQueue.canAutoQueue(iq, 77, 13.52), "auto-queue re-enabled after cancel cooldown expires")
end

local function signal()
	local listeners = {}
	return {
		Connect = function(_, callback)
			table.insert(listeners, callback)
		end,
		fire = function(...)
			for _, callback in listeners do
				callback(...)
			end
		end,
	}
end

local placeId = 456
local now = 0
local worker
local calls = {}
local connected = {}
local studio = false
local requested = signal()
local failed = signal()
local function attributes(object)
	local values = {}
	function object:GetAttribute(key)
		return values[key]
	end
	function object:SetAttribute(key, value)
		values[key] = value
	end
	return object
end

local first = attributes({ UserId = 21 })
local second = attributes({ UserId = 22 })
local players = {
	PlayerAdded = signal(),
	PlayerRemoving = signal(),
	GetPlayers = function()
		return connected
	end,
	GetPlayerByUserId = function(_, userId)
		for _, player in connected do
			if player.UserId == userId then
				return player
			end
		end
		return nil
	end,
}
local fakeLobby = attributes({})
local root = roblox.Instance.new("Folder")
local services = {
	Lighting = roblox.Instance.new("Lighting"),
	Players = players,
	ReplicatedStorage = { Shared = { LobbyQueue = lobbyQueue, LobbyParkourRules = LobbyParkourRules } },
	RunService = {
		IsStudio = function()
			return studio
		end,
	},
	TeleportService = {
		TeleportInitFailed = failed,
		TeleportAsync = function(_, target, batch, options)
			assert(target == placeId and #batch >= 1 and options.ShouldReserveServer == true)
			table.insert(calls, { player = batch[1], batch = batch, options = options })
		end,
	},
}
local environment = table.clone(roblox)
environment.require = assert
environment.workspace = root
environment.script = {
	Parent = {
		LobbyPlaza = luau.load(fs.readFile("src/server/Services/LobbyPlaza.luau"), {
			environment = table.clone(roblox),
			injectGlobals = true,
		})(),
	},
}
environment.game = {
	PlaceId = placeId,
	GetService = function(_, name)
		return assert(services[name])
	end,
}
environment.os = {
	clock = function()
		return now
	end,
}
environment.task = {
	spawn = function(callback)
		local thread = coroutine.create(callback)
		local ok, result = coroutine.resume(thread)
		assert(ok, result)
		if coroutine.status(thread) ~= "dead" then
			worker = thread
		end
	end,
	wait = coroutine.yield,
}
environment.Instance = {
	new = function(class)
		if class == "Folder" then
			return fakeLobby
		elseif class == "RemoteEvent" then
			return { OnServerEvent = requested }
		elseif class == "TeleportOptions" then
			return {
				SetTeleportData = function(self, data)
					self.data = data
				end,
				GetTeleportData = function(self)
					return self.data
				end,
			}
		end
		return roblox.Instance.new(class)
	end,
}
environment.warn = function() end

local module = luau.load(fs.readFile("src/server/Services/PublicLobbyService.luau"), {
	debugName = "PublicLobbyService",
	environment = environment,
	injectGlobals = true,
})()
module.start()
local plaza = assert(root:FindFirstChild("Foundry Arrival Plaza"))
local spawn = assert(plaza:FindFirstChild("Lobby spawn"))
assert(spawn:IsA("SpawnLocation") and spawn.Anchored and spawn.Neutral)
assert(plaza:FindFirstChild("Pavilion roof") and plaza:FindFirstChild("City model plinth"))
assert(plaza:FindFirstChild("Reflecting water") and services.Lighting:FindFirstChildOfClass("Atmosphere"))
assert(plaza:FindFirstChild("Grand Central Terminal"), "missing terminal")
assert(plaza:FindFirstChild("Grand Fountain"), "missing fountain")
assert(plaza:FindFirstChild("Foundry Heritage Tower"), "missing Foundry Heritage Tower")
assert(plaza:FindFirstChild("Civic Exchange"), "missing Civic Exchange")
assert(plaza:FindFirstChild("Waterfront Cafe Row"), "missing Waterfront Cafe Row")
assert(plaza:FindFirstChild("Harborview Glass Spire"), "missing Harborview Glass Spire")
assert(plaza:FindFirstChild("Grand Conservatory"), "missing Grand Conservatory")
assert(plaza:FindFirstChild("Foundry Arcade Hall"), "missing Foundry Arcade Hall")
assert(plaza:FindFirstChild("WelcomeArch"), "missing WelcomeArch")
assert(plaza:FindFirstChild("GardenPergola"), "missing GardenPergola")
local miniParkour = assert(plaza:FindFirstChild("MiniParkour"), "missing MiniParkour")
assert(miniParkour:FindFirstChild("StartPad"), "missing MiniParkour StartPad")
assert(miniParkour:FindFirstChild("CheckpointPad"), "missing MiniParkour CheckpointPad")
local finishPad = assert(miniParkour:FindFirstChild("FinishPad"), "missing MiniParkour FinishPad")
assert(finishPad.CanTouch == true, "FinishPad should allow touch completion")
local pBoard = assert(miniParkour:FindFirstChild("ParkourBoard"), "missing ParkourBoard")
local pDisplay = assert(pBoard:FindFirstChild("ParkourBoardDisplay"), "missing ParkourBoardDisplay")
assert(pDisplay:FindFirstChild("RecordLine"), "missing ParkourBoardDisplay RecordLine")
local cpPost = assert(miniParkour:FindFirstChild("CheckpointPost"), "missing CheckpointPost")
assert(cpPost:FindFirstChild("CheckpointReturnPrompt"), "missing CheckpointReturnPrompt")
local finishTrophy = assert(miniParkour:FindFirstChild("FinishTrophy"), "missing FinishTrophy")
assert(finishTrophy:FindFirstChild("ReturnPlazaPrompt"), "missing ReturnPlazaPrompt")
local finishCrown = assert(miniParkour:FindFirstChild("FinishCrown"), "missing FinishCrown")
assert(finishCrown:FindFirstChild("FinishSparkles"), "missing FinishSparkles")
local harborClimb = assert(plaza:FindFirstChild("HarborClimb"), "missing HarborClimb course")
assert(harborClimb:FindFirstChild("StartPad") and harborClimb:FindFirstChild("FinishPad"), "HarborClimb pads")
local sprintCourse = assert(plaza:FindFirstChild("SprintZigZag"), "missing SprintZigZag course")
assert(sprintCourse:FindFirstChild("StartPad") and sprintCourse:FindFirstChild("FinishPad"), "SprintZigZag pads")
assert(plaza:FindFirstChild("LobbyBouncePads"), "missing LobbyBouncePads")
assert(plaza:FindFirstChild("LobbySpeedPads"), "missing LobbySpeedPads")
assert(plaza:FindFirstChild("WarmupParkour"), "missing WarmupParkour")
assert(plaza:FindFirstChild("CityModelShowcase"), "missing CityModelShowcase")
assert(plaza:FindFirstChild("PlazaClockTower"), "missing PlazaClockTower")
assert(plaza:FindFirstChild("HarborLighthouse"), "missing HarborLighthouse")
local parkourPodium = assert(plaza:FindFirstChild("ParkourPodium"), "missing ParkourPodium")
local podiumBoard = assert(parkourPodium:FindFirstChild("PodiumBoard"), "missing PodiumBoard")
local podiumDisplay = assert(podiumBoard:FindFirstChild("PodiumDisplay"), "missing PodiumDisplay")
assert(podiumDisplay:FindFirstChild("LeaderLine"), "missing PodiumDisplay LeaderLine")
assert(miniParkour:FindFirstChild("StartArchBanner"), "missing MiniParkour StartArchBanner")
local step1 = assert(miniParkour:FindFirstChild("Step_1"), "missing MiniParkour Step_1")
assert(step1:FindFirstChild("StageSign"), "missing Step_1 StageSign")

-- South benches sit outside reflecting pools (pools occupy Z in [8, 30])
for _, child in plaza:GetChildren() do
	if child.Name == "Bench seat" then
		assert(
			child.Position.Z < 8 or child.Position.Z > 30,
			"plaza bench must not sit inside reflecting pool at Z=" .. tostring(child.Position.Z)
		)
	end
end
local train = assert(plaza:FindFirstChild("ShowcaseTrain"), "missing ShowcaseTrain")
assert(train.PrimaryPart ~= nil and train.PrimaryPart.Name == "LeadBody", "ShowcaseTrain missing PrimaryPart")
assert(
	train:FindFirstChild("Car_1") and train:FindFirstChild("Car_2") and train:FindFirstChild("Car_3"),
	"ShowcaseTrain articulated cars"
)
local trainSeats = 0
for _, desc in train:GetDescendants() do
	if desc:IsA("Seat") then
		trainSeats += 1
	end
end
assert(trainSeats >= 6, "ShowcaseTrain must provide rideable seats")
local exKiosk = assert(plaza:FindFirstChild("LobbyExpressKiosk"), "missing LobbyExpressKiosk")
local exBoard = assert(exKiosk:FindFirstChild("KioskBoard"), "missing LobbyExpressKiosk KioskBoard")
assert(exBoard:FindFirstChild("BoardLoopTrainPrompt"), "missing BoardLoopTrainPrompt")
local ferry = assert(plaza:FindFirstChild("HarborFerry"), "missing HarborFerry")
assert(ferry.PrimaryPart ~= nil and ferry.PrimaryPart.Name == "FerryHull", "HarborFerry missing PrimaryPart")
assert(plaza:FindFirstChild("HarborViaduct"), "missing HarborViaduct")
local kiosk = assert(plaza:FindFirstChild("WelcomeKiosk"), "missing WelcomeKiosk")
assert(kiosk:FindFirstChild("KioskBoard") and kiosk.KioskBoard:FindFirstChild("KioskDisplay"), "missing KioskDisplay")
local benchSeat = plaza:FindFirstChild("PlazaSeat")
assert(benchSeat and benchSeat:IsA("Seat"), "benches must include usable PlazaSeat")
local fountain = plaza:FindFirstChild("Grand Fountain")
local plume = fountain and fountain:FindFirstChild("Water plume")
assert(plume and plume:FindFirstChild("FountainSpray"), "fountain missing FountainSpray particles")
local terminal = plaza:FindFirstChild("Grand Central Terminal")
local board = assert(terminal and terminal:FindFirstChild("DepartureBoard"), "missing departure board")
local boardDisplay = assert(board:FindFirstChild("BoardDisplay"), "missing board SurfaceGui")
local statusLine = assert(boardDisplay:FindFirstChild("StatusLine"), "missing board status line")
local queueLine = assert(boardDisplay:FindFirstChild("QueueLine"), "missing board queue line")
local gates = assert(plaza:FindFirstChild("DepartureGates"), "missing DepartureGates folder")
assert(#gates:GetChildren() == 4, "expected 4 departure gates")
for i = 1, 4 do
	local gate = assert(gates:FindFirstChild("Gate_" .. i), "missing Gate_" .. i)
	local pad = assert(gate:FindFirstChild("Pad"), "missing gate pad " .. i)
	local prompt = assert(pad:FindFirstChild("QueuePrompt"), "missing QueuePrompt on gate " .. i)
	assert(prompt.ActionText == "Queue / Cancel", "gate prompt should explain queue/cancel")
end
assert(#plaza:GetDescendants() <= 850, "lobby geometry should stay within budget, got " .. #plaza:GetDescendants())
local function step(time)
	now = time
	local ok, result = coroutine.resume(worker)
	assert(ok, result)
end

table.insert(connected, first)
table.insert(connected, second)
players.PlayerAdded.fire(first)
players.PlayerAdded.fire(second)
assert(fakeLobby:GetAttribute("Connected") == 2)
requested.fire(first, {})
assert(first:GetAttribute("CityLobbyStage") == "Idle")
requested.fire(first, true)
requested.fire(second, true)
assert(first:GetAttribute("CityLobbyPosition") == 1)
assert(second:GetAttribute("CityLobbyPosition") == 2)
assert(string.find(statusLine.Text, "2 in Plaza", 1, true), "departure board should show player counts")
step(1)
requested.fire(second, false)
assert(second:GetAttribute("CityLobbyStage") == "Idle" and fakeLobby:GetAttribute("Queued") == 1)
step(4)
assert(#calls == 1 and calls[1].player == first and first:GetAttribute("CityLobbyStage") == "Connecting")
assert(fakeLobby:GetAttribute("Connecting") == 1)
assert(string.find(queueLine.Text, "Launching", 1, true), "board queue line should show launching player")
requested.fire(second, true)
step(8)
assert(#calls == 2 and calls[2].player == second and calls[1].options ~= calls[2].options)
failed.fire(first, roblox.Enum.TeleportResult.Failure, "mock failure", placeId, calls[1].options)
assert(first:GetAttribute("CityLobbyStage") == "Retry" and second:GetAttribute("CityLobbyStage") == "Connecting")
step(11)
requested.fire(first, true)
step(15)
assert(#calls == 3 and calls[3].player == first)
failed.fire(first, roblox.Enum.TeleportResult.Failure, "late failure", placeId, calls[1].options)
assert(first:GetAttribute("CityLobbyStage") == "Connecting")
table.remove(connected, 2)
players.PlayerRemoving.fire(second)
assert(fakeLobby:GetAttribute("Connected") == 1)

do
	-- 1) Owner with ready city: saves first, then teleports
	local order = {}
	local r1 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			table.insert(order, "save")
			return true
		end,
		teleport = function()
			table.insert(order, "tp")
			return true
		end,
	})
	assert(r1.ok and r1.saved and #order == 2 and order[1] == "save" and order[2] == "tp")

	-- 2) Owner save fails: fails closed (must NOT teleport)
	local teleported2 = false
	local r2 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			return false, "DataStore unavailable"
		end,
		teleport = function()
			teleported2 = true
			return true
		end,
	})
	assert(not r2.ok and not r2.saved and not teleported2)
	assert(string.find(r2.message, "DataStore unavailable", 1, true))

	-- 3) Owner while autosave in progress: waits until isSaving clears, then saves and teleports
	local steps = 0
	local saved3, tp3 = false, false
	local r3 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return steps < 2
		end,
		waitStep = function()
			steps += 1
		end,
		maxWaitSteps = 5,
		saveCity = function()
			saved3 = true
			return true
		end,
		teleport = function()
			tp3 = true
			return true
		end,
	})
	assert(r3.ok and r3.saved and steps == 2 and saved3 and tp3)

	-- 4) Owner while autosave stays stuck past maxWaitSteps: fails closed without teleport
	local saved4, tp4 = false, false
	local r4 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return true
		end,
		waitStep = function() end,
		maxWaitSteps = 3,
		saveCity = function()
			saved4 = true
			return true
		end,
		teleport = function()
			tp4 = true
			return true
		end,
	})
	assert(not r4.ok and not r4.saved and not saved4 and not tp4)

	-- 5) Owner in Studio: saves city (saved = true) and reports Studio notice without teleport
	local tp5 = false
	local r5 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = true,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			return true
		end,
		teleport = function()
			tp5 = true
			return true
		end,
	})
	assert(not r5.ok and r5.saved and not tp5)

	-- 6) Owner when teleport fails after save: reports saved = true cleanly
	local r6 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			return true
		end,
		teleport = function()
			return false, "Teleport busy"
		end,
	})
	assert(not r6.ok and r6.saved)
	assert(string.find(r6.message, "City saved", 1, true))

	-- 7) City still loading: refuses cleanly without saving or teleporting
	local saved7, tp7 = false, false
	local r7 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = true,
		isReady = false,
		isLoading = true,
		isSaving = function()
			return false
		end,
		saveCity = function()
			saved7 = true
			return true
		end,
		teleport = function()
			tp7 = true
			return true
		end,
	})
	assert(not r7.ok and not r7.saved and not saved7 and not tp7)

	-- 8) Guest or Title Menu (isOwner=false): teleports without saving
	local saved8, tp8 = false, false
	local r8 = ReturnToLobbyRules.execute({
		enabled = true,
		isStudio = false,
		isOwner = false,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			saved8 = true
			return true
		end,
		teleport = function()
			tp8 = true
			return true
		end,
	})
	assert(r8.ok and not r8.saved and not saved8 and tp8)

	-- 9) Lobby disabled: refuses without saving or teleporting
	local saved9, tp9 = false, false
	local r9 = ReturnToLobbyRules.execute({
		enabled = false,
		isStudio = false,
		isOwner = true,
		isReady = true,
		isLoading = false,
		isSaving = function()
			return false
		end,
		saveCity = function()
			saved9 = true
			return true
		end,
		teleport = function()
			tp9 = true
			return true
		end,
	})
	assert(not r9.ok and not r9.saved and not saved9 and not tp9)
end

-- Pure gate assignment, ETA estimation & Co-Op party tests
do
	local gq = lobbyQueue.new()
	for uid = 1, 5 do
		lobbyQueue.add(gq, uid)
		assert(lobbyQueue.setReady(gq, uid, true, 10 + uid * 0.1))
	end
	assert(lobbyQueue.getGateOccupant(gq, 1) == 1)
	assert(lobbyQueue.getGateOccupant(gq, 2) == 2)
	assert(lobbyQueue.getGateOccupant(gq, 3) == 3)
	assert(lobbyQueue.getGateOccupant(gq, 4) == 4)
	assert(gq.entries[5].gateIndex == nil, "5th queued player waits without taking an occupied gate")
	assert(
		lobbyQueue.estimateWaitSeconds(gq, 5, 11) > lobbyQueue.estimateWaitSeconds(gq, 1, 11),
		"ETA increases beyond MAX_TRANSFERS"
	)
	assert(lobbyQueue.setReady(gq, 2, false, 12))
	assert(lobbyQueue.getGateOccupant(gq, 2) == nil, "cancelling frees Gate 2")
	assert(lobbyQueue.assignGate(gq, 5, 2) == 2, "Gate 2 can now be assigned to player 5")

	-- Co-Op Party creation, max size 4, takeNextBatch & host leave
	local cq = lobbyQueue.new()
	for uid = 101, 105 do
		lobbyQueue.add(cq, uid)
	end
	assert(lobbyQueue.setPartyOpen(cq, 101, true, 1))
	assert(lobbyQueue.joinParty(cq, 102, 101, 2))
	assert(lobbyQueue.joinParty(cq, 103, 101, 2))
	assert(lobbyQueue.joinParty(cq, 104, 101, 2))
	assert(not lobbyQueue.joinParty(cq, 105, 101, 2), "Co-Op party capped at 4 players")
	local members = lobbyQueue.getPartyMembers(cq, 101)
	assert(#members == 4 and members[1] == 101)
	assert(lobbyQueue.setReady(cq, 101, true, 5))
	local batch, attempt = lobbyQueue.takeNextBatch(cq, 9)
	assert(batch and #batch == 4 and attempt == 1, "takeNextBatch launches full 4-player Co-Op party together")
	for _, uid in batch do
		assert(cq.entries[uid].stage == "Connecting")
	end
	assert(lobbyQueue.failBatch(cq, batch, attempt, 10))
	for _, uid in batch do
		assert(cq.entries[uid].stage == "Retry")
	end
	lobbyQueue.remove(cq, 101)
	assert(cq.entries[102].partyHostId == nil, "removing host cleanly releases party members")
end

-- Live PublicLobbyService per-gate labels, QueueRoster, OpenParties & 2-player Co-Op batch launch
do
	local third = attributes({ UserId = 23 })
	table.insert(connected, third)
	players.PlayerAdded.fire(third)
	local fourth = attributes({ UserId = 24 })
	table.insert(connected, fourth)
	players.PlayerAdded.fire(fourth)

	requested.fire(third, { kind = "host", open = true })
	assert(third:GetAttribute("CityLobbyPartyOpen") == true and third:GetAttribute("CityLobbyPartySize") == 1)
	assert(
		string.find(tostring(fakeLobby:GetAttribute("OpenParties")), "23|", 1, true),
		"OpenParties lists hosted party"
	)

	requested.fire(fourth, { kind = "join", hostId = 23 })
	assert(fourth:GetAttribute("CityLobbyPartyHost") == 23 and third:GetAttribute("CityLobbyPartySize") == 2)

	now = 16
	requested.fire(third, true)
	local gateIdx = third:GetAttribute("CityLobbyGate")
	assert(gateIdx >= 1 and gateIdx <= 4, "queued party assigned a Departure Gate")
	local assignedGate = gates:FindFirstChild("Gate_" .. gateIdx)
	local signLbl = assignedGate
		and assignedGate:FindFirstChild("Gate sign")
		and assignedGate["Gate sign"].Label:FindFirstChildOfClass("TextLabel")
	assert(signLbl and string.find(signLbl.Text, "CO%-OP 2/4"), "Gate sign displays live Co-Op occupant status")
	assert(
		string.find(tostring(fakeLobby:GetAttribute("QueueRoster")), "Co%-Op 2/4"),
		"QueueRoster reflects Co-Op group"
	)

	local callsBefore = #calls
	step(22)
	assert(
		#calls == callsBefore + 1 and #calls[#calls].batch == 2,
		"TeleportAsync launches both Co-Op party members together"
	)
end

-- LobbyParkourRules geometry, bounds, reachability, and timer formatting
do
	assert(#LobbyParkourRules.COURSES == 3, "lobby ships Skyline + Harbor + Sprint courses")
	assert(#LobbyParkourRules.PLATFORMS == 11, "MiniParkour has Start + 9 steps + Finish (11 pads)")
	assert(#LobbyParkourRules.BOUNCE_PADS >= 3, "bounce pads for plaza fun")
	assert(#LobbyParkourRules.WARMUP_PILLARS >= 4, "warmup pillars near Welcome Arch")
	for _, course in LobbyParkourRules.COURSES do
		assert(#course.platforms >= 8, "course has enough pads: " .. course.id)
		for i, plat in course.platforms do
			if i > 1 then
				local prev = course.platforms[i - 1]
				assert(
					LobbyParkourRules.isStepReachable(
						prev,
						plat,
						PlayerScaleRules.PLAYER_WALK_SPEED,
						PlayerScaleRules.PLAYER_JUMP_POWER
					),
					"parkour jump unreachable for scaled lobby avatar: "
						.. course.id
						.. " "
						.. prev.id
						.. " -> "
						.. plat.id
				)
			end
		end
	end
	for i, plat in LobbyParkourRules.PLATFORMS do
		assert(plat.x >= 18 and plat.x <= 50, "parkour platform X stays inside SE courtyard: " .. plat.id)
		assert(plat.z >= 32 and plat.z <= 55, "parkour platform Z stays inside SE courtyard: " .. plat.id)
	end
	-- Harbor / Sprint must stay clear of Grand Central Terminal (body X ∈ [-24, 24])
	local harbor = assert(LobbyParkourRules.getCourse("Harbor"), "Harbor course")
	local sprint = assert(LobbyParkourRules.getCourse("Sprint"), "Sprint course")
	for _, plat in harbor.platforms do
		assert(plat.x - plat.sx * 0.5 >= 26, "Harbor stays east of Grand Central: " .. plat.id)
	end
	for _, plat in sprint.platforms do
		assert(plat.x + plat.sx * 0.5 <= -26, "Sprint stays west of Grand Central: " .. plat.id)
	end
	assert(LobbyParkourRules.formatTime(12.345) == "12.35s")
	assert(LobbyParkourRules.formatTime(-5) == "0.00s")
	assert(LobbyParkourRules.formatTime(0 / 0) == "0.00s")
	assert(#LobbyParkourRules.SPEED_PADS >= 2, "lobby speed pads configured")
	assert(LobbyParkourRules.courseStageCount("Skyline") == 10, "Skyline has 10 stages")
	assert(LobbyParkourRules.courseStageCount("Harbor") == 12, "Harbor has 12 stages")
	assert(LobbyParkourRules.courseStageCount("Sprint") == 12, "Sprint has 12 stages")
	assert(LobbyParkourRules.courseStageCount("Unknown") == 0, "Unknown course stage count is 0")
	assert(LobbyParkourRules.medalForTime("Skyline", 11.5) == "Gold", "Skyline Gold medal threshold")
	assert(LobbyParkourRules.medalForTime("Skyline", 17.5) == "Silver", "Skyline Silver medal threshold")
	assert(LobbyParkourRules.medalForTime("Skyline", 25.0) == "Bronze", "Skyline Bronze medal threshold")
	assert(LobbyParkourRules.medalForTime("Skyline", 45.0) == "None", "Skyline slow time gets None")
	assert(LobbyParkourRules.medalForTime("Skyline", 0 / 0) == "None", "NaN time returns None")

	local movingCount, blinkCount = 0, 0
	for _, course in LobbyParkourRules.COURSES do
		for _, plat in course.platforms do
			if plat.motion then
				movingCount += 1
				local dx, dy, dz = LobbyParkourRules.sampleMotionOffset(plat, math.pi / (2 * plat.motion.freq))
				assert(math.abs(dx) + math.abs(dy) + math.abs(dz) > 0.1, "moving pad translates cleanly")
			end
			if plat.blink then
				blinkCount += 1
				assert(LobbyParkourRules.blinkState(plat, -plat.blink.phase + 0.05) == "solid", "blink solid phase")
				assert(
					LobbyParkourRules.blinkState(plat, -plat.blink.phase + plat.blink.period * (plat.blink.duty - 0.05))
						== "warning",
					"blink warning phase"
				)
				assert(
					LobbyParkourRules.blinkState(plat, -plat.blink.phase + plat.blink.period * 0.95) == "gone",
					"blink gone phase"
				)
			end
		end
	end
	assert(movingCount >= 4 and blinkCount >= 6, "courses feature moving and blinking hazard platforms")
end

print(
	"Lobby queue: plaza construction, multi parkour, bounce pads, routing, per-gate tracking, FIFO, cancellation, Co-Op parties, ReturnToLobby save guard, and failure recovery passed."
)
