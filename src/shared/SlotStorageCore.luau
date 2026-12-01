--!strict
-- Pure slot key, index, and lease transitions. DataStore I/O lives in the server service.

local SlotStorageCore = {}

SlotStorageCore.SLOT_COUNT = 3
SlotStorageCore.INDEX_VERSION = 1
SlotStorageCore.DELETE_RETENTION_SECONDS = 30 * 24 * 60 * 60

export type SlotSummary = {
	slot: number,
	occupied: boolean,
	name: string?,
	population: number?,
	lastSavedAt: number?,
	schemaVersion: number?,
	gameVersion: string?,
	migrationState: string?,
	copyId: string?,
	copyChecksum: string?,
	copySizeBytes: number?,
	sourceSchemaVersion: number?,
	stagingKey: string?,
	retained: boolean?,
}

export type SlotIndex = {
	version: number,
	ownerUserId: number,
	slots: { SlotSummary },
}

export type Lease = {
	token: string,
	jobId: string,
	expiresAt: number,
}

function SlotStorageCore.cityKey(userId: number, slot: number): string
	assert(userId > 0 and userId % 1 == 0, "Invalid user id")
	assert(slot >= 1 and slot <= SlotStorageCore.SLOT_COUNT and slot % 1 == 0, "Invalid slot")
	return string.format("u_%d_s%d", userId, slot)
end

function SlotStorageCore.lockKey(userId: number, slot: number): string
	return SlotStorageCore.cityKey(userId, slot)
end

function SlotStorageCore.indexKey(userId: number): string
	assert(userId > 0 and userId % 1 == 0, "Invalid user id")
	return string.format("u_%d", userId)
end

function SlotStorageCore.deletedKey(userId: number, slot: number, deletedAt: number): string
	return string.format("u_%d_s%d_deleted_%d", userId, slot, deletedAt)
end

local function smallChecksum(value: string): string
	local a, b = 1, 0
	for index = 1, #value do
		a = (a + string.byte(value, index)) % 65521
		b = (b + a) % 65521
	end
	return string.format("%04x%04x", b, a)
end

function SlotStorageCore.migrationStageKey(userId: number, slot: number, copyId: string, sourceChecksum: string): string
	assert(userId > 0 and userId % 1 == 0, "Invalid user id")
	assert(slot >= 1 and slot <= SlotStorageCore.SLOT_COUNT and slot % 1 == 0, "Invalid slot")
	assert(#sourceChecksum == 8, "Invalid migration checksum")
	return string.format("u_%d_s%d_stage_%s_%s", userId, slot, smallChecksum(copyId), sourceChecksum)
end

function SlotStorageCore.emptyIndex(userId: number): SlotIndex
	local slots: { SlotSummary } = {}
	for slot = 1, SlotStorageCore.SLOT_COUNT do
		table.insert(slots, { slot = slot, occupied = false })
	end
	return { version = SlotStorageCore.INDEX_VERSION, ownerUserId = userId, slots = slots }
end

function SlotStorageCore.validateIndex(value: any, userId: number): (SlotIndex?, string?)
	if typeof(value) ~= "table" or value.version ~= SlotStorageCore.INDEX_VERSION or value.ownerUserId ~= userId then
		return nil, "Slot list is unavailable"
	end
	if typeof(value.slots) ~= "table" or #value.slots ~= SlotStorageCore.SLOT_COUNT then
		return nil, "Slot list is unavailable"
	end
	for slot = 1, SlotStorageCore.SLOT_COUNT do
		local summary = value.slots[slot]
		if typeof(summary) ~= "table" or summary.slot ~= slot or typeof(summary.occupied) ~= "boolean" then
			return nil, "Slot list is unavailable"
		end
		if
			summary.migrationState ~= nil
			and summary.migrationState ~= "complete"
			and summary.migrationState ~= "copying"
			and summary.migrationState ~= "conflict"
		then
			return nil, "Slot list is unavailable"
		end
		if summary.retained ~= nil and summary.retained ~= true then
			return nil, "Slot list is unavailable"
		end
		if summary.migrationState == "copying" then
			if
				summary.occupied
				or typeof(summary.copyId) ~= "string"
				or typeof(summary.copyChecksum) ~= "string"
				or #summary.copyChecksum ~= 8
				or typeof(summary.copySizeBytes) ~= "number"
				or summary.copySizeBytes <= 0
				or summary.copySizeBytes >= 4_194_304
				or typeof(summary.sourceSchemaVersion) ~= "number"
				or typeof(summary.stagingKey) ~= "string"
				or #summary.stagingKey == 0
			then
				return nil, "Slot list is unavailable"
			end
		end
		if summary.occupied then
			if
				typeof(summary.name) ~= "string"
				or typeof(summary.population) ~= "number"
				or typeof(summary.lastSavedAt) ~= "number"
				or typeof(summary.schemaVersion) ~= "number"
				or typeof(summary.gameVersion) ~= "string"
			then
				return nil, "Slot list is unavailable"
			end
		end
	end
	return value :: SlotIndex, nil
end

function SlotStorageCore.validateSummary(summary: SlotSummary): boolean
	if
		typeof(summary) ~= "table"
		or summary.slot < 1
		or summary.slot > SlotStorageCore.SLOT_COUNT
		or summary.slot % 1 ~= 0
	then
		return false
	end
	if summary.retained ~= nil and summary.retained ~= true then
		return false
	end
	if typeof(summary.occupied) ~= "boolean" then
		return false
	end
	if
		summary.migrationState ~= nil
		and summary.migrationState ~= "complete"
		and summary.migrationState ~= "copying"
		and summary.migrationState ~= "conflict"
	then
		return false
	end
	if summary.migrationState == "copying" then
		if
			summary.occupied
			or typeof(summary.copyId) ~= "string"
			or typeof(summary.copyChecksum) ~= "string"
			or #summary.copyChecksum ~= 8
			or typeof(summary.copySizeBytes) ~= "number"
			or summary.copySizeBytes <= 0
			or summary.copySizeBytes >= 4_194_304
			or typeof(summary.sourceSchemaVersion) ~= "number"
			or typeof(summary.stagingKey) ~= "string"
			or #summary.stagingKey == 0
		then
			return false
		end
	end
	return not summary.occupied
		or (
			typeof(summary.name) == "string"
			and typeof(summary.population) == "number"
			and typeof(summary.lastSavedAt) == "number"
			and typeof(summary.schemaVersion) == "number"
			and typeof(summary.gameVersion) == "string"
		)
end

function SlotStorageCore.mergeSummary(previous: SlotSummary, incoming: SlotSummary): SlotSummary
	local summary = table.clone(incoming)
	if previous.migrationState == "complete" then
		summary.migrationState = previous.migrationState
		summary.copyId = previous.copyId
		summary.copyChecksum = previous.copyChecksum
		summary.copySizeBytes = previous.copySizeBytes
		summary.sourceSchemaVersion = previous.sourceSchemaVersion
		summary.stagingKey = previous.stagingKey
		summary.retained = previous.retained
	end
	return summary
end

function SlotStorageCore.acquireLease(existing: any, candidate: Lease, now: number): (Lease?, boolean)
	if typeof(existing) == "table" and typeof(existing.expiresAt) == "number" and existing.expiresAt > now then
		return existing :: Lease, false
	end
	return candidate, true
end

function SlotStorageCore.releaseLease(existing: any, token: string): any
	if typeof(existing) == "table" and existing.token == token then
		-- Returning nil cancels UpdateAsync. An expired lease permits immediate reacquisition.
		local released = table.clone(existing)
		released.expiresAt = 0
		return released
	end
	return existing
end

function SlotStorageCore.refreshLease(existing: any, token: string, now: number, ttl: number): (Lease?, boolean)
	if
		typeof(existing) == "table"
		and existing.token == token
		and typeof(existing.expiresAt) == "number"
		and existing.expiresAt > now
	then
		local refreshed = table.clone(existing)
		refreshed.expiresAt = now + ttl
		return refreshed, true
	end
	return existing, false
end

function SlotStorageCore.canWrite(loadSucceeded: boolean, activeSlot: number?, targetSlot: number): boolean
	return loadSucceeded and activeSlot ~= nil and activeSlot == targetSlot
end

function SlotStorageCore.canNewCity(summary: SlotSummary): boolean
	return not summary.occupied and summary.migrationState ~= "copying"
end

function SlotStorageCore.deleteBackupExpiry(deletedAt: number): number
	return deletedAt + SlotStorageCore.DELETE_RETENTION_SECONDS
end

return SlotStorageCore
