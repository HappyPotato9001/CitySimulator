--!strict
-- Pure, retry-safe legacy copy protocol. The caller owns locks and DataStore I/O.

local SlotMigrationCore = {}

export type Adapter = {
	readLegacy: () -> (boolean, any, string?),
	readSlot: () -> (boolean, any, string?),
	writeSlotIfEmpty: (any) -> (boolean, any, string?),
	markMigrated: (any) -> boolean,
	validate: (any) -> (any?, string?),
	clone: (any) -> any,
	encode: (any) -> string,
}

local function checksum(value: string): string
	local a = 1
	local b = 0
	for index = 1, #value do
		a = (a + string.byte(value, index)) % 65521
		b = (b + a) % 65521
	end
	return string.format("%04x%04x", b, a)
end

function SlotMigrationCore.run(userId: number, sourceKey: string, adapter: Adapter): (string, string?)
	local legacyOk, rawLegacy, readLegacyError = adapter.readLegacy()
	if not legacyOk then
		return "retry", readLegacyError or "Legacy save read failed"
	end
	if rawLegacy == nil then
		return "empty", nil
	end
	local sourceSchemaVersion = if typeof(rawLegacy) == "table" then rawLegacy.schemaVersion else nil
	if typeof(sourceSchemaVersion) ~= "number" then
		return "invalid", "Legacy save has no schema version"
	end
	local validated, validationError = adapter.validate(rawLegacy)
	if not validated then
		return "invalid", validationError or "Legacy save is corrupt"
	end
	local normalizedSource = adapter.clone(validated)
	local sourceJson = adapter.encode(normalizedSource)
	local copyId = string.format("%s:%d:%d:%s", sourceKey, sourceSchemaVersion, #sourceJson, checksum(sourceJson))
	local expected = adapter.clone(normalizedSource)
	expected.migration = {
		sourceKey = sourceKey,
		sourceSchemaVersion = sourceSchemaVersion,
		copyId = copyId,
	}

	local slotOk, rawSlot, readSlotError = adapter.readSlot()
	if not slotOk then
		return "retry", readSlotError or "Slot 1 read failed"
	end
	if rawSlot ~= nil then
		local slot, slotError = adapter.validate(rawSlot)
		if not slot then
			return "conflict", slotError or "Slot 1 already contains unreadable data"
		end
		if typeof(slot.migration) ~= "table" or slot.migration.copyId ~= copyId then
			return "conflict", "Slot 1 already contains a city"
		end
		local candidate = adapter.clone(slot)
		candidate.migration = nil
		if adapter.encode(candidate) ~= sourceJson then
			return "conflict", "Slot 1 migration copy does not match the legacy city"
		end
	else
		local writeOk, concurrentValue, writeError = adapter.writeSlotIfEmpty(expected)
		if not writeOk then
			return "retry", writeError or "Slot 1 write failed"
		end
		if concurrentValue ~= nil then
			local concurrent, concurrentError = adapter.validate(concurrentValue)
			if not concurrent or typeof(concurrent.migration) ~= "table" or concurrent.migration.copyId ~= copyId then
				return "conflict", concurrentError or "Slot 1 was created by another session"
			end
		end
		local verifyOk, rawVerified, verifyError = adapter.readSlot()
		if not verifyOk or rawVerified == nil then
			return "retry", verifyError or "Slot 1 verification read failed"
		end
		local verified, verifiedError = adapter.validate(rawVerified)
		if not verified or typeof(verified.migration) ~= "table" or verified.migration.copyId ~= copyId then
			return "retry", verifiedError or "Slot 1 verification did not match"
		end
		local candidate = adapter.clone(verified)
		candidate.migration = nil
		if adapter.encode(candidate) ~= sourceJson then
			return "retry", "Slot 1 verification checksum did not match"
		end
	end

	if not adapter.markMigrated(expected) then
		return "retry", "City copied; slot index update will retry"
	end
	return "migrated", nil
end

return SlotMigrationCore
