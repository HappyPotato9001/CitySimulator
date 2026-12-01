--!strict
-- Retry-safe staged migration. DataStore operations and validation are injected.

local SlotMigrationCore = {}

export type Fingerprint = { byteSize: number, checksum: string }
export type CopyState = {
	migrationState: string,
	copyId: string,
	copyChecksum: string,
	copySizeBytes: number,
	sourceSchemaVersion: number,
	stagingKey: string,
}
export type Adapter = {
	readLegacy: () -> (boolean, any, string?),
	readSlot: () -> (boolean, any, string?),
	readIndexState: () -> any,
	readStage: (string) -> (boolean, any, string?),
	writeStageIfEmpty: (string, any) -> (boolean, any, string?),
	writeCopyingIndex: (CopyState) -> boolean,
	writeSlotIfEmpty: (any) -> (boolean, any, string?),
	addMarker: (any, string, Fingerprint) -> boolean,
	markComplete: (any, string, Fingerprint) -> boolean,
	validate: (any) -> (any?, string?),
	clone: (any) -> any,
	fingerprint: (any) -> Fingerprint,
	serializedSize: (any) -> number,
	stageKey: (number, number, string, string) -> string,
}

local function sameFingerprint(left: Fingerprint, right: Fingerprint): boolean
	return left.byteSize == right.byteSize and left.checksum == right.checksum
end

local function makeExpected(
	source: any,
	sourceKey: string,
	schemaVersion: number,
	copyId: string,
	clone: (any) -> any
): any
	local expected = clone(source)
	expected.migration = { sourceKey = sourceKey, sourceSchemaVersion = schemaVersion, copyId = copyId }
	return expected
end

function SlotMigrationCore.attachMarkerForSave(blob: any, marker: any): any
	local saved = table.clone(blob)
	saved.migration = if typeof(marker) == "table" then table.clone(marker) else nil
	return saved
end

function SlotMigrationCore.run(userId: number, sourceKey: string, adapter: Adapter): (string, string?)
	local index = adapter.readIndexState()
	local summary = if typeof(index) == "table" and typeof(index.slots) == "table" then index.slots[1] else nil
	if typeof(summary) ~= "table" then
		return "retry", "City slots could not be verified. Please retry."
	end
	if typeof(summary) == "table" and summary.migrationState == "complete" then
		return "complete", nil
	end
	local resuming = typeof(summary) == "table" and summary.migrationState == "copying"
	if not resuming and typeof(summary) == "table" and summary.occupied then
		return "conflict", "Slot 1 already contains a city. Neither city was changed."
	end
	if not resuming then
		local preflightOk, preflightSlot, preflightError = adapter.readSlot()
		if not preflightOk then
			return "retry", preflightError or "Slot 1 could not be checked"
		end
		if preflightSlot ~= nil then
			return "conflict", "Slot 1 already contains data. Neither city was changed."
		end
	end
	local source: any
	local sourceSchemaVersion: number
	local copyId: string
	local stageKey: string
	local expectedFingerprint: Fingerprint

	if resuming then
		copyId = summary.copyId
		stageKey = summary.stagingKey
		sourceSchemaVersion = summary.sourceSchemaVersion
		expectedFingerprint = { byteSize = summary.copySizeBytes, checksum = summary.copyChecksum }
		local stageOk, staged, stageError = adapter.readStage(stageKey)
		if not stageOk or staged == nil then
			return "retry", stageError or "The migration recovery copy is missing. Support must review this slot."
		end
		source = staged
		if not sameFingerprint(adapter.fingerprint(source), expectedFingerprint) then
			return "retry", "The migration recovery copy could not be verified. Support must review this slot."
		end
	else
		local legacyOk, rawLegacy, legacyError = adapter.readLegacy()
		if not legacyOk then
			return "retry", legacyError or "Legacy save read failed"
		end
		if rawLegacy == nil then
			return "empty", nil
		end
		local rawSchemaVersion: any = if typeof(rawLegacy) == "table" then rawLegacy.schemaVersion else nil
		if typeof(rawSchemaVersion) ~= "number" then
			return "invalid", "Legacy save has no schema version"
		end
		sourceSchemaVersion = rawSchemaVersion :: number
		local validated, validationError = adapter.validate(rawLegacy)
		if not validated then
			return "invalid", validationError or "Legacy save is corrupt"
		end
		source = adapter.clone(validated)
		expectedFingerprint = adapter.fingerprint(source)
		if expectedFingerprint.byteSize <= 0 or adapter.serializedSize(source) >= 4_194_304 then
			return "invalid", "This city is too large to copy safely. Nothing was changed."
		end
		copyId = string.format("%s:%d:%s", sourceKey, sourceSchemaVersion, expectedFingerprint.checksum)
		stageKey = adapter.stageKey(userId, 1, copyId, expectedFingerprint.checksum)
		local stageWriteOk, staged, stageWriteError = adapter.writeStageIfEmpty(stageKey, source)
		if not stageWriteOk or staged == nil then
			return "retry", stageWriteError or "A migration recovery copy could not be written."
		end
		if not sameFingerprint(adapter.fingerprint(staged), expectedFingerprint) then
			return "retry", "The migration recovery copy did not verify. Nothing was changed."
		end
		local readOk, stored, readError = adapter.readStage(stageKey)
		if not readOk or stored == nil or not sameFingerprint(adapter.fingerprint(stored), expectedFingerprint) then
			return "retry", readError or "The stored recovery copy did not verify. Slot 1 was left unchanged."
		end
		source = stored
		local state: CopyState = {
			migrationState = "copying",
			copyId = copyId,
			copyChecksum = expectedFingerprint.checksum,
			copySizeBytes = expectedFingerprint.byteSize,
			sourceSchemaVersion = sourceSchemaVersion,
			stagingKey = stageKey,
		}
		if not adapter.writeCopyingIndex(state) then
			return "retry", "Migration is prepared and will retry. The city is unchanged."
		end
	end

	local markerlessExpected = adapter.clone(source)
	local markedExpected = makeExpected(source, sourceKey, sourceSchemaVersion, copyId, adapter.clone)
	if
		adapter.serializedSize(markerlessExpected) >= 4_194_304
		or adapter.serializedSize(markedExpected) >= 4_194_304
	then
		return "invalid", "This city is too large to copy safely. Nothing was changed."
	end
	local slotOk, rawSlot, slotError = adapter.readSlot()
	if not slotOk then
		return "retry", slotError or "Slot 1 read failed"
	end
	if rawSlot ~= nil then
		if typeof(rawSlot) ~= "table" then
			return "conflict", "Slot 1 already contains a different city. Neither city was changed."
		end
		if typeof(rawSlot.migration) == "table" and rawSlot.migration.copyId ~= copyId then
			return "conflict", "Slot 1 already contains a different city. Neither city was changed."
		end
		local markerless = adapter.clone(rawSlot)
		markerless.migration = nil
		local actual = adapter.fingerprint(markerless)
		if not sameFingerprint(actual, expectedFingerprint) then
			return "conflict", "Slot 1 migration copy does not match the verified recovery copy."
		end
	else
		local writeOk, concurrent, writeError = adapter.writeSlotIfEmpty(markerlessExpected)
		if not writeOk then
			return "retry", writeError or "Slot 1 write failed"
		end
		if concurrent ~= nil and (typeof(concurrent) ~= "table") then
			return "conflict", "Slot 1 was created by another session"
		end
		local verifyOk, verified, verifyError = adapter.readSlot()
		if not verifyOk or verified == nil then
			return "retry", verifyError or "Slot 1 verification read failed"
		end
		if typeof(verified) ~= "table" then
			return "retry", "Slot 1 verification did not match"
		end
		local markerless = adapter.clone(verified)
		if typeof(markerless.migration) == "table" and markerless.migration.copyId ~= copyId then
			return "conflict", "Slot 1 verification found a different migration marker"
		end
		markerless.migration = nil
		if not sameFingerprint(adapter.fingerprint(markerless), expectedFingerprint) then
			return "retry", "Slot 1 verification checksum did not match"
		end
	end

	if not adapter.addMarker(markedExpected, stageKey, expectedFingerprint) then
		return "retry", "City copy is verified; its migration marker will retry"
	end
	if not adapter.markComplete(markedExpected, stageKey, expectedFingerprint) then
		return "retry", "City copy is verified; its slot summary will retry"
	end
	return "migrated", nil
end

return SlotMigrationCore
