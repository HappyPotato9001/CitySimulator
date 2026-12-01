--!strict
-- Pure, retryable slot delete/restore transaction. Roblox DataStore I/O is injected.

local SlotDeletionCore = {}

SlotDeletionCore.TOMBSTONE_VERSION = 1
SlotDeletionCore.MAX_CHANGED_RETRIES = 1

export type Tombstone = {
	_slotDeleteTombstone: number,
	ownerUserId: number,
	slot: number,
	backupKey: string,
	checksum: string,
	byteSize: number,
	deletedAt: number,
	appVersion: string,
	schemaVersion: number,
}

export type Adapter = {
	leaseValid: () -> boolean,
	readSlot: () -> (boolean, any),
	createAndVerifyBackup: (any, { byteSize: number, checksum: string }, number) -> (string?, string?),
	readBackup: (string) -> (boolean, any),
	fingerprint: (any) -> { byteSize: number, checksum: string },
	replaceWithTombstoneIfMatches: ({ byteSize: number, checksum: string }, Tombstone) -> boolean,
	writeEmptySummary: (boolean) -> boolean,
	validateCity: (any) -> boolean,
	getCityMetadata: (any) -> { appVersion: string, schemaVersion: number },
	now: () -> number,
	matches: (any, { byteSize: number, checksum: string }) -> boolean,
}

function SlotDeletionCore.backupKey(
	ownerUserId: number,
	slot: number,
	deletedAt: number,
	counter: number,
	checksum: string,
	tokenTag: string?
): string
	assert(ownerUserId > 0 and ownerUserId % 1 == 0, "Invalid user id")
	assert(slot >= 1 and slot <= 3 and slot % 1 == 0, "Invalid slot")
	assert(#checksum == 8, "Invalid checksum")
	local timeHex = string.format("%x", math.max(0, math.floor(deletedAt)))
	local attemptTag = string.format("%x", math.max(0, math.floor(counter)))
	local tag = if typeof(tokenTag) == "string" and #tokenTag >= 4 then string.sub(tokenTag, 1, 4) else "0000"
	local key = string.format("u_%d_s%d_b%s_%s_%s_%s", ownerUserId, slot, timeHex, attemptTag, checksum, tag)
	if #key > 50 then
		key = string.format("u_%d_s%d_b%s_%s_%s", ownerUserId, slot, timeHex, attemptTag, checksum)
	end
	assert(#key <= 50, "Backup key exceeds DataStore 50-char limit")
	return key
end

function SlotDeletionCore.makeTombstone(
	ownerUserId: number,
	slot: number,
	backupKey: string,
	fingerprint: { byteSize: number, checksum: string },
	deletedAt: number,
	appVersion: string,
	schemaVersion: number
): Tombstone
	return {
		_slotDeleteTombstone = SlotDeletionCore.TOMBSTONE_VERSION,
		ownerUserId = ownerUserId,
		slot = slot,
		backupKey = backupKey,
		checksum = fingerprint.checksum,
		byteSize = fingerprint.byteSize,
		deletedAt = deletedAt,
		appVersion = appVersion,
		schemaVersion = schemaVersion,
	}
end

function SlotDeletionCore.isTombstone(value: any, ownerUserId: number?, slot: number?): boolean
	return typeof(value) == "table"
		and value._slotDeleteTombstone == SlotDeletionCore.TOMBSTONE_VERSION
		and typeof(value.ownerUserId) == "number"
		and (ownerUserId == nil or value.ownerUserId == ownerUserId)
		and typeof(value.slot) == "number"
		and (slot == nil or value.slot == slot)
		and typeof(value.backupKey) == "string"
		and #value.backupKey > 0
		and typeof(value.checksum) == "string"
		and #value.checksum == 8
		and typeof(value.byteSize) == "number"
		and value.byteSize > 0
		and typeof(value.deletedAt) == "number"
		and typeof(value.appVersion) == "string"
		and typeof(value.schemaVersion) == "number"
end

local function backupMatches(adapter: Adapter, tombstone: Tombstone): boolean
	local ok, backup = adapter.readBackup(tombstone.backupKey)
	return ok
		and adapter.matches(backup, { byteSize = tombstone.byteSize, checksum = tombstone.checksum })
		and adapter.validateCity(backup)
end

local function finishTombstone(
	adapter: Adapter,
	ownerUserId: number,
	slot: number,
	tombstone: Tombstone
): (boolean, string)
	if not SlotDeletionCore.isTombstone(tombstone, ownerUserId, slot) or not backupMatches(adapter, tombstone) then
		return false, "The recovery copy could not be verified; the slot was left unchanged."
	end
	if not adapter.leaseValid() then
		return false, "The city slot lock expired; retry the recovery step."
	end
	local preserveMigrationTombstone = slot == 1
	if not adapter.writeEmptySummary(preserveMigrationTombstone) then
		return false, "The city is backed up and marked for deletion; refresh and retry to finish."
	end
	return true, "City moved to a recovery backup retained for at least 30 days."
end

function SlotDeletionCore.delete(ownerUserId: number, slot: number, adapter: Adapter): (boolean, string)
	if not adapter.leaseValid() then
		return false, "This city slot is no longer locked by this server. Please retry."
	end
	local readOk, current = adapter.readSlot()
	if not readOk then
		return false, "City data could not be checked; nothing was deleted."
	end
	if SlotDeletionCore.isTombstone(current, ownerUserId, slot) then
		return finishTombstone(adapter, ownerUserId, slot, current)
	end
	if current == nil or not adapter.validateCity(current) then
		return false, "City data could not be verified; nothing was deleted."
	end

	for attempt = 0, SlotDeletionCore.MAX_CHANGED_RETRIES do
		if not adapter.leaseValid() then
			return false, "This city slot is no longer locked by this server. Please retry."
		end
		local fingerprint = adapter.fingerprint(current)
		local backupKey, backupError = adapter.createAndVerifyBackup(current, fingerprint, attempt)
		if not backupKey then
			return false, backupError or "A recovery copy could not be verified; the city was not deleted."
		end
		local metadata = adapter.getCityMetadata(current)
		local tombstone = SlotDeletionCore.makeTombstone(
			ownerUserId,
			slot,
			backupKey,
			fingerprint,
			adapter.now(),
			metadata.appVersion,
			metadata.schemaVersion
		)
		if not adapter.leaseValid() then
			return false, "The city slot lock expired; the city is safe and the delete can be retried."
		end
		adapter.replaceWithTombstoneIfMatches(fingerprint, tombstone)
		local verifyOk, after = adapter.readSlot()
		if not verifyOk then
			return false, "The delete is pending verification; the recovery copy is safe. Retry shortly."
		end
		if SlotDeletionCore.isTombstone(after, ownerUserId, slot) then
			return finishTombstone(adapter, ownerUserId, slot, after)
		end
		if after == nil or not adapter.validateCity(after) then
			return false, "The slot changed during deletion; no unverified data was removed."
		end
		if attempt >= SlotDeletionCore.MAX_CHANGED_RETRIES then
			return false, "The slot changed again during deletion; its current city was kept."
		end
		current = after
	end
	return false, "The city could not be deleted safely; retry later."
end

function SlotDeletionCore.replaceTombstoneTransform(
	ownerUserId: number,
	slot: number,
	expected: Tombstone,
	replacement: any
): (any) -> any?
	local validExpected = SlotDeletionCore.isTombstone(expected, ownerUserId, slot) and typeof(replacement) == "table"
	return function(current: any): any?
		if
			validExpected
			and SlotDeletionCore.isTombstone(current, ownerUserId, slot)
			and current.backupKey == expected.backupKey
			and current.checksum == expected.checksum
			and current.byteSize == expected.byteSize
			and current.deletedAt == expected.deletedAt
		then
			return replacement
		end
		return nil
	end
end

function SlotDeletionCore.restoreTransform(
	ownerUserId: number,
	slot: number,
	expected: Tombstone,
	backup: any,
	matches: (any, { byteSize: number, checksum: string }) -> boolean
): (any) -> any?
	local verifiedBackup = matches(backup, { byteSize = expected.byteSize, checksum = expected.checksum })
		and SlotDeletionCore.isTombstone(expected, ownerUserId, slot)
	return function(current: any): any?
		if
			verifiedBackup
			and SlotDeletionCore.isTombstone(current, ownerUserId, slot)
			and current.backupKey == expected.backupKey
			and current.checksum == expected.checksum
			and current.byteSize == expected.byteSize
			and current.deletedAt == expected.deletedAt
		then
			return backup
		end
		return nil
	end
end

return SlotDeletionCore
