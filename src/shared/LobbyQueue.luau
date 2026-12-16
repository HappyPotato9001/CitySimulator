--!strict
local LobbyQueue = {}

LobbyQueue.READY_DELAY = 4
LobbyQueue.RETRY_DELAY = 3
LobbyQueue.TELEPORT_TIMEOUT = 45
LobbyQueue.MAX_TRANSFERS = 4
LobbyQueue.ACTION_INTERVAL = 0.35
LobbyQueue.CANCEL_PAD_COOLDOWN = 3.5
LobbyQueue.GATE_COUNT = 4
LobbyQueue.MAX_PARTY_SIZE = 4
LobbyQueue.HOST_ARRIVAL_TIMEOUT = 30

export type Entry = {
	stage: "Idle" | "Ready" | "Connecting" | "Retry",
	deadline: number,
	lastAction: number,
	order: number,
	attempt: number,
	padLockUntil: number?,
	gateIndex: number?,
	partyHostId: number?,
	partyOpen: boolean?,
}

export type Queue = { entries: { [number]: Entry }, nextOrder: number, nextAttempt: number }

function LobbyQueue.isLobby(
	enabled: boolean,
	studio: boolean,
	studioPreview: boolean,
	privateServerId: string,
	privateOwnerId: number
): boolean
	if not enabled then
		return false
	end
	if studio then
		return studioPreview
	end
	return privateServerId == "" or privateOwnerId ~= 0
end

function LobbyQueue.getArrivalHost(joinData: any, universeId: number, placeId: number): number?
	if typeof(joinData) ~= "table" or joinData.SourceGameId ~= universeId or joinData.SourcePlaceId ~= placeId then
		return nil
	end
	local payload = joinData.TeleportData
	if typeof(payload) ~= "table" then
		return nil
	end
	local attempt, hostId = payload.cityQueueAttempt, payload.partyHostId
	if
		typeof(attempt) == "number"
		and attempt > 0
		and attempt % 1 == 0
		and typeof(hostId) == "number"
		and hostId > 0
		and hostId % 1 == 0
	then
		return hostId
	end
	return nil
end

function LobbyQueue.canClaimCitySlot(userId: number, hostId: number?, deadline: number, now: number): boolean
	return not hostId or userId == hostId or now >= deadline
end

function LobbyQueue.new(): Queue
	return { entries = {}, nextOrder = 0, nextAttempt = 0 }
end

function LobbyQueue.add(queue: Queue, userId: number)
	if not queue.entries[userId] then
		queue.entries[userId] = {
			stage = "Idle",
			deadline = 0,
			lastAction = -math.huge,
			order = 0,
			attempt = 0,
			padLockUntil = 0,
			gateIndex = nil,
			partyHostId = nil,
			partyOpen = false,
		}
	end
end

function LobbyQueue.getGateOccupant(queue: Queue, gateIndex: number): number?
	if gateIndex < 1 or gateIndex > LobbyQueue.GATE_COUNT then
		return nil
	end
	for userId, entry in queue.entries do
		if entry.gateIndex == gateIndex and (entry.stage == "Ready" or entry.stage == "Connecting") then
			return userId
		end
	end
	return nil
end

function LobbyQueue.assignGate(queue: Queue, userId: number, preferredGate: number?): number?
	local entry = queue.entries[userId]
	if not entry then
		return nil
	end
	if preferredGate and preferredGate >= 1 and preferredGate <= LobbyQueue.GATE_COUNT then
		local existing = LobbyQueue.getGateOccupant(queue, preferredGate)
		if existing == nil or existing == userId then
			entry.gateIndex = preferredGate
			return preferredGate
		end
	end
	if entry.gateIndex then
		local cur = LobbyQueue.getGateOccupant(queue, entry.gateIndex)
		if cur == nil or cur == userId then
			return entry.gateIndex
		end
	end
	for gateIdx = 1, LobbyQueue.GATE_COUNT do
		if LobbyQueue.getGateOccupant(queue, gateIdx) == nil then
			entry.gateIndex = gateIdx
			return gateIdx
		end
	end
	return nil
end

function LobbyQueue.getPartyMembers(queue: Queue, hostId: number): { number }
	local hostEntry = queue.entries[hostId]
	if not hostEntry or hostEntry.partyHostId ~= hostId then
		return {}
	end
	local members: { number } = {}
	for uid, entry in queue.entries do
		if uid ~= hostId and entry.partyHostId == hostId then
			table.insert(members, uid)
		end
	end
	table.sort(members)
	table.insert(members, 1, hostId)
	return members
end

function LobbyQueue.leaveParty(queue: Queue, userId: number): boolean
	local entry = queue.entries[userId]
	if not entry or entry.partyHostId == nil then
		return false
	end
	local hostId = entry.partyHostId
	if hostId == userId then
		entry.partyHostId = nil
		entry.partyOpen = false
		for uid, other in queue.entries do
			if other.partyHostId == userId then
				other.partyHostId = nil
				if uid == userId then
					other.partyOpen = false
				end
			end
		end
	else
		entry.partyHostId = nil
		local hostEntry = queue.entries[hostId]
		if hostEntry and not hostEntry.partyOpen then
			local remaining = 0
			for uid, other in queue.entries do
				if uid ~= hostId and other.partyHostId == hostId then
					remaining += 1
				end
			end
			if remaining == 0 then
				hostEntry.partyHostId = nil
			end
		end
	end
	return true
end

function LobbyQueue.setPartyOpen(queue: Queue, hostId: number, open: boolean, now: number): boolean
	local entry = queue.entries[hostId]
	if not entry or entry.stage == "Connecting" then
		return false
	end
	if open then
		if now - entry.lastAction < LobbyQueue.ACTION_INTERVAL then
			return false
		end
		entry.lastAction = now
		if entry.partyHostId ~= nil and entry.partyHostId ~= hostId then
			LobbyQueue.leaveParty(queue, hostId)
		end
		entry.partyHostId = hostId
		entry.partyOpen = true
		return true
	end
	entry.partyOpen = false
	local hasGuests = false
	for uid, other in queue.entries do
		if uid ~= hostId and other.partyHostId == hostId then
			hasGuests = true
			break
		end
	end
	if not hasGuests then
		entry.partyHostId = nil
	end
	return true
end

function LobbyQueue.joinParty(queue: Queue, userId: number, hostId: number, now: number): boolean
	if userId == hostId then
		return false
	end
	local entry = queue.entries[userId]
	local host = queue.entries[hostId]
	if not entry or not host then
		return false
	end
	if entry.stage == "Connecting" or host.stage == "Connecting" then
		return false
	end
	if host.partyHostId ~= hostId or host.partyOpen ~= true then
		return false
	end
	if #LobbyQueue.getPartyMembers(queue, hostId) >= LobbyQueue.MAX_PARTY_SIZE then
		return false
	end
	if now - entry.lastAction < LobbyQueue.ACTION_INTERVAL then
		return false
	end
	if entry.partyHostId ~= nil then
		LobbyQueue.leaveParty(queue, userId)
	end
	entry.stage = "Idle"
	entry.gateIndex = nil
	entry.partyHostId = hostId
	entry.partyOpen = false
	entry.lastAction = now
	return true
end

function LobbyQueue.remove(queue: Queue, userId: number)
	LobbyQueue.leaveParty(queue, userId)
	queue.entries[userId] = nil
end

function LobbyQueue.setReady(queue: Queue, userId: number, ready: boolean, now: number): boolean
	local entry = queue.entries[userId]
	if not entry then
		return false
	end
	if entry.stage == "Connecting" or (entry.stage == "Retry" and now < entry.deadline) then
		return false
	end
	if not ready and entry.stage == "Ready" then
		-- Allow immediate cancellation without ACTION_INTERVAL lag and lock pad auto-queue briefly.
		entry.lastAction = now
		entry.stage = "Idle"
		entry.gateIndex = nil
		entry.padLockUntil = now + LobbyQueue.CANCEL_PAD_COOLDOWN
		return true
	end
	if now - entry.lastAction < LobbyQueue.ACTION_INTERVAL then
		return false
	end
	entry.lastAction = now
	if ready and (entry.stage == "Idle" or entry.stage == "Retry") then
		if entry.partyHostId ~= nil and entry.partyHostId ~= userId then
			LobbyQueue.leaveParty(queue, userId)
		end
		queue.nextOrder += 1
		entry.order = queue.nextOrder
		entry.stage = "Ready"
		entry.deadline = now + LobbyQueue.READY_DELAY
		entry.padLockUntil = 0
		if entry.gateIndex == nil then
			LobbyQueue.assignGate(queue, userId, nil)
		end
		return true
	end
	return false
end

function LobbyQueue.canAutoQueue(queue: Queue, userId: number, now: number): boolean
	local entry = queue.entries[userId]
	if not entry then
		return false
	end
	if entry.stage ~= "Idle" and entry.stage ~= "Retry" then
		return false
	end
	if entry.stage == "Retry" and now < entry.deadline then
		return false
	end
	if (entry.padLockUntil or 0) > now then
		return false
	end
	return (now - entry.lastAction) >= LobbyQueue.ACTION_INTERVAL
end

function LobbyQueue.fail(queue: Queue, userId: number, attempt: number, now: number): boolean
	local entry = queue.entries[userId]
	if not entry or entry.stage ~= "Connecting" or entry.attempt ~= attempt then
		return false
	end
	entry.stage = "Retry"
	entry.gateIndex = nil
	entry.deadline = now + LobbyQueue.RETRY_DELAY
	return true
end

function LobbyQueue.failBatch(queue: Queue, userIds: { number }, attempt: number, now: number): boolean
	local anyFailed = false
	for _, uid in userIds do
		if LobbyQueue.fail(queue, uid, attempt, now) then
			anyFailed = true
		end
	end
	return anyFailed
end

function LobbyQueue.takeNext(queue: Queue, now: number): (number?, number?)
	local slots = LobbyQueue.MAX_TRANSFERS
	local first: Entry? = nil
	local firstId: number? = nil
	for userId, entry in queue.entries do
		if entry.stage == "Connecting" then
			if entry.deadline <= now then
				LobbyQueue.fail(queue, userId, entry.attempt, now)
			else
				slots -= 1
			end
		elseif entry.stage == "Ready" and entry.deadline <= now and (not first or entry.order < first.order) then
			first, firstId = entry, userId
		end
	end
	if not first or slots <= 0 then
		return nil, nil
	end
	queue.nextAttempt += 1
	first.stage = "Connecting"
	first.attempt = queue.nextAttempt
	first.deadline = now + LobbyQueue.TELEPORT_TIMEOUT
	return firstId, first.attempt
end

function LobbyQueue.takeNextBatch(queue: Queue, now: number): ({ number }?, number?)
	local firstId, attempt = LobbyQueue.takeNext(queue, now)
	if not firstId or not attempt then
		return nil, nil
	end
	local entry = queue.entries[firstId]
	local batch: { number } = { firstId }
	if entry and entry.partyHostId == firstId then
		local members = LobbyQueue.getPartyMembers(queue, firstId)
		if #members > 1 then
			batch = members
			for i = 2, #members do
				local mEntry = queue.entries[members[i]]
				if mEntry and mEntry.stage ~= "Connecting" then
					mEntry.stage = "Connecting"
					mEntry.attempt = attempt
					mEntry.deadline = now + LobbyQueue.TELEPORT_TIMEOUT
					mEntry.gateIndex = entry.gateIndex
				end
			end
		end
	end
	return batch, attempt
end

function LobbyQueue.getPosition(queue: Queue, userId: number): number?
	local entry = queue.entries[userId]
	if not entry or entry.stage ~= "Ready" then
		return nil
	end
	local rank = 1
	for otherId, other in queue.entries do
		if otherId ~= userId and other.stage == "Ready" and other.order < entry.order then
			rank += 1
		end
	end
	return rank
end

function LobbyQueue.estimateWaitSeconds(queue: Queue, userId: number, now: number): number
	local entry = queue.entries[userId]
	if not entry then
		return 0
	end
	if entry.stage == "Retry" then
		return math.max(0, math.ceil(entry.deadline - now))
	end
	if entry.stage == "Ready" then
		local base = math.max(0, math.ceil(entry.deadline - now))
		local pos = LobbyQueue.getPosition(queue, userId) or 1
		if pos > LobbyQueue.MAX_TRANSFERS then
			local waveOffset = math.ceil((pos - LobbyQueue.MAX_TRANSFERS) / LobbyQueue.MAX_TRANSFERS)
			return base + waveOffset * LobbyQueue.READY_DELAY
		end
		return base
	end
	return 0
end

function LobbyQueue.getQueuedList(queue: Queue): { number }
	local connecting: { { id: number, order: number } } = {}
	local ready: { { id: number, order: number } } = {}
	for userId, entry in queue.entries do
		if entry.stage == "Connecting" then
			table.insert(connecting, { id = userId, order = entry.order })
		elseif entry.stage == "Ready" then
			table.insert(ready, { id = userId, order = entry.order })
		end
	end
	local function byOrder(a: { id: number, order: number }, b: { id: number, order: number }): boolean
		if a.order == b.order then
			return a.id < b.id
		end
		return a.order < b.order
	end
	table.sort(connecting, byOrder)
	table.sort(ready, byOrder)
	local result: { number } = {}
	for _, item in connecting do
		table.insert(result, item.id)
	end
	for _, item in ready do
		table.insert(result, item.id)
	end
	return result
end

function LobbyQueue.countByStage(queue: Queue): (number, number, number)
	local total, ready, connecting = 0, 0, 0
	for _, entry in queue.entries do
		total += 1
		if entry.stage == "Ready" then
			ready += 1
		elseif entry.stage == "Connecting" then
			connecting += 1
		end
	end
	return total, ready, connecting
end

return table.freeze(LobbyQueue)
