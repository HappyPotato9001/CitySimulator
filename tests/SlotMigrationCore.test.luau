-- Pure legacy-copy tests; run with `lune run tests/SlotMigrationCore.test.luau`.
local SlotMigrationCore = require("../src/shared/SlotMigrationCore")
local SlotDataIntegrity = require("../src/shared/SlotDataIntegrity")

local function clone(value)
	if typeof(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[clone(key)] = clone(child)
	end
	return copy
end

local function encode(value): string
	local function visit(current): string
		if typeof(current) == "table" then
			local keys = {}
			for key in current do
				table.insert(keys, key)
			end
			table.sort(keys, function(a, b)
				return tostring(a) < tostring(b)
			end)
			local parts = {}
			for _, key in keys do
				table.insert(parts, tostring(key) .. "=" .. visit(current[key]))
			end
			return "{" .. table.concat(parts, ",") .. "}"
		end
		return typeof(current) .. ":" .. tostring(current)
	end
	return visit(value)
end

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function makeAdapter(schemaVersion: number, options: any?)
	options = options or {}
	local legacy = {
		schemaVersion = schemaVersion,
		ownerUserId = 99,
		cityName = "Old City",
		roads = { { x = schemaVersion, z = 1 } },
	}
	local slot = nil
	local indexMarked = false
	local reads = 0
	local stage = nil
	local state = nil
	local legacyReads = 0
	local adapter = {
		readLegacy = function()
			legacyReads += 1
			return true, legacy, nil
		end,
		mutateLegacy = function(newName: string)
			legacy = clone(legacy)
			legacy.cityName = newName
		end,
		dropStage = function()
			stage = nil
		end,
		readIndexState = function()
			local summary = state or {}
			if indexMarked then
				summary = {
					migrationState = "complete",
					stagingKey = summary.stagingKey,
					copyChecksum = summary.copyChecksum,
					copySizeBytes = summary.copySizeBytes,
				}
			end
			return { slots = { summary } }
		end,
		readStage = function()
			if options.corruptStage then
				local bad = clone(stage)
				bad.cityName = "Corrupt Stage"
				return true, bad, nil
			end
			return true, stage, nil
		end,
		writeStageIfEmpty = function(_, value)
			if stage == nil then
				stage = clone(value)
			end
			return true, stage, nil
		end,
		writeCopyingIndex = function(value)
			if options.failCopying then
				options.failCopying = false
				return false
			end
			state = clone(value)
			return true
		end,
		readSlot = function()
			reads += 1
			if options.failReadNumber == reads then
				return false, nil, "injected read failure"
			end
			return true, slot, nil
		end,
		writeSlotIfEmpty = function(value)
			if options.failSlotWriteOnce then
				options.failSlotWriteOnce = false
				return false, nil, "simulated crash before slot write"
			end
			if slot == nil then
				slot = clone(value)
				if options.changeSlotAfterWrite then
					slot.cityName = "Changed during migration"
				end
				return true, slot, nil
			end
			return true, slot, nil
		end,
		addMarker = function(value)
			if options.failMarkerBeforeWrite then
				options.failMarkerBeforeWrite = false
				return false
			end
			if typeof(slot) ~= "table" then
				return false
			end
			slot.migration = clone(value.migration)
			if options.failMarkerAfterWrite then
				options.failMarkerAfterWrite = false
				return false
			end
			return true
		end,
		markComplete = function()
			if options.failIndex then
				options.failIndex = false
				return false
			end
			indexMarked = true
			if options.failAfterIndex then
				options.failAfterIndex = false
				return false
			end
			return true
		end,
		validate = function(value)
			if typeof(value) ~= "table" or options.corrupt then
				return nil, "corrupt fixture"
			end
			if typeof(value.schemaVersion) ~= "number" or value.schemaVersion < 1 or value.schemaVersion > 4 then
				return nil, "unsupported fixture version"
			end
			local valid = clone(value)
			valid.schemaVersion = 4
			return valid, nil
		end,
		clone = clone,
		fingerprint = function(value)
			return SlotDataIntegrity.fingerprint(value)
		end,
		serializedSize = function(value)
			return #SlotDataIntegrity.encode(value)
		end,
		stageKey = function(_, _, copyId, checksum)
			return "stage_" .. SlotDataIntegrity.checksum(copyId) .. "_" .. checksum
		end,
	}
	return adapter, function()
		return slot, indexMarked, stage, state, legacyReads
	end
end

for version = 1, 4 do
	local adapter, inspect = makeAdapter(version)
	local result, err = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"legacy v" .. version .. " copies and verifies",
		result == "migrated" and err == nil and slot.migration.sourceSchemaVersion == version
	)
	check("legacy v" .. version .. " updates index only after copy verification", marked)
end

do
	local adapter, inspect = makeAdapter(4, { corrupt = true })
	local result = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check("corrupt legacy is preserved without slot write", result == "invalid" and slot == nil and not marked)
end

do
	local adapter, inspect = makeAdapter(3)
	local legacyBeforeOk, legacyBeforeValue = adapter.readLegacy()
	local legacyBefore = encode(legacyBeforeValue)
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"migration double-run recognizes the same copy",
		first == "migrated" and second == "complete" and marked and slot.migration.copyId ~= nil
	)
	local legacyAfterOk, legacyAfterValue = adapter.readLegacy()
	check(
		"migration never changes the legacy source",
		legacyBeforeOk and legacyAfterOk and encode(legacyAfterValue) == legacyBefore
	)
end

do
	local adapter, inspect = makeAdapter(4)
	local existing = { schemaVersion = 4, ownerUserId = 99, cityName = "My Slot", roads = {} }
	adapter.readSlot = function()
		return true, existing, nil
	end
	local result = SlotMigrationCore.run(99, "u_99", adapter)
	local slot = inspect()
	check("valid occupied slot is never overwritten by legacy copy", result == "conflict" and slot == nil)
end

do
	local adapter, inspect = makeAdapter(2, { failReadNumber = 3 })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local afterFirst = inspect()
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"mid-migration failure resumes from stage without replacing verified slot",
		first == "retry" and afterFirst ~= nil and second == "migrated" and marked and slot ~= nil
	)
end

do
	local adapter, inspect = makeAdapter(4, { failMarkerBeforeWrite = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local markerless = clone(inspect())
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local marked = inspect()
	check(
		"crash after markerless verification resumes into marker step",
		first == "retry"
			and markerless ~= nil
			and markerless.migration == nil
			and second == "migrated"
			and marked.migration ~= nil
	)
end

do
	local adapter, inspect = makeAdapter(4, { changeSlotAfterWrite = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"markerless slot checksum conflict stops without overwrite",
		first == "retry" and second == "conflict" and slot.cityName == "Changed during migration" and not marked
	)
end

do
	local adapter, inspect = makeAdapter(4, { failIndex = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"index failure retries without replacing verified slot",
		first == "retry" and second == "migrated" and marked and slot ~= nil
	)
end

do
	local adapter, inspect = makeAdapter(4, { failCopying = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local slot1, _, stage1 = inspect()
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot2, marked2 = inspect()
	check(
		"crash after verified stage write safely retries",
		first == "retry" and slot1 == nil and stage1 ~= nil and second == "migrated" and slot2 ~= nil and marked2
	)
end

do
	local adapter, inspect = makeAdapter(4, { failMarkerAfterWrite = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local _, _, _, _, legacyReadsBeforeRetry = inspect()
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked, _, _, legacyReadsAfterRetry = inspect()
	check(
		"crash after marker write resumes only from staging",
		first == "retry"
			and second == "migrated"
			and slot ~= nil
			and marked
			and legacyReadsBeforeRetry == 1
			and legacyReadsAfterRetry == 1
	)
end

do
	local adapter, inspect = makeAdapter(4, { failAfterIndex = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local _, marked, stage = inspect()
	check(
		"crash after completed index retains staging",
		first == "retry" and second == "complete" and marked and stage ~= nil
	)
end

do
	local options = { failIndex = true, corruptStage = false }
	local adapter, inspect = makeAdapter(4, options)
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	options.corruptStage = true
	local slotBefore, markedBefore = inspect()
	local retry = SlotMigrationCore.run(99, "u_99", adapter)
	local slotAfter, markedAfter = inspect()
	check(
		"corrupt stage fails closed during copying retry",
		first == "retry"
			and slotBefore ~= nil
			and not markedBefore
			and retry == "retry"
			and slotAfter == slotBefore
			and not markedAfter
	)
end

do
	local adapter, inspect = makeAdapter(4, { corruptStage = true })
	local result = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked, _, state = inspect()
	check(
		"bad initial staging read leaves slot and index untouched",
		result == "retry" and slot == nil and not marked and state == nil
	)
end

do
	local adapter, inspect = makeAdapter(4)
	adapter.readIndexState = function()
		return nil
	end
	local result = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, _, stage, _, reads = inspect()
	check(
		"failed index read prevents legacy read and all copying",
		result == "retry" and slot == nil and stage == nil and reads == 0
	)
end

do
	local marker = { sourceKey = "u_99", sourceSchemaVersion = 2, copyId = "stable-copy" }
	local snapshot = SlotMigrationCore.attachMarkerForSave({ cityName = "Autosave City" }, marker)
	marker.copyId = "mutated"
	check("migration marker survives autosave snapshot without aliasing", snapshot.migration.copyId == "stable-copy")
end

do
	local adapter, inspect = makeAdapter(4)
	assert(SlotMigrationCore.run(99, "u_99", adapter) == "migrated")
	local original, _, stage = inspect()
	assert(stage ~= nil)
	for key in adapter do
		if key ~= "readIndexState" then
			adapter[key] = function()
				error("completed migration unexpectedly called " .. key)
			end
		end
	end
	for _, action in { "retry", "rejoin" } do
		local result = SlotMigrationCore.run(99, "u_99", adapter)
		local slot, _, retained = inspect()
		check(
			action .. " after complete ignores stage and performs no write",
			result == "complete" and original == slot and retained == stage
		)
	end
end

do
	local adapter, inspect = makeAdapter(4, { failSlotWriteOnce = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local slotAfterFirst, _, stageAfterFirst, stateAfterFirst, readsAfterFirst = inspect()
	-- Interleave: mutate legacy mid-migration after copying index is persisted
	adapter.mutateLegacy("Legacy Edited Mid-Migration")
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slotAfterSecond, markedAfterSecond, _, _, readsAfterSecond = inspect()
	check(
		"legacy changing mid-migration: staging wins and legacy is never reread",
		first == "retry"
			and slotAfterFirst == nil
			and stageAfterFirst ~= nil
			and stateAfterFirst.migrationState == "copying"
			and second == "migrated"
			and markedAfterSecond
			and slotAfterSecond.cityName == "Old City"
			and readsAfterFirst == 1
			and readsAfterSecond == 1
	)
end

do
	local adapter, inspect = makeAdapter(4, { failSlotWriteOnce = true })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	adapter.dropStage()
	local retry = SlotMigrationCore.run(99, "u_99", adapter)
	local slotAfter, markedAfter, _, _, readsAfter = inspect()
	check(
		"missing staging during copying retry fails closed without rereading legacy",
		first == "retry" and retry == "retry" and slotAfter == nil and not markedAfter and readsAfter == 1
	)
end

print(string.format("%d pure migration checks passed", checks))
