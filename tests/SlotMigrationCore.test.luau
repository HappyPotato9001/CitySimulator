-- Pure legacy-copy tests; run with `lune run tests/SlotMigrationCore.test.luau`.
local SlotMigrationCore = require("../src/shared/SlotMigrationCore")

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
	local adapter = {
		readLegacy = function()
			return true, legacy, nil
		end,
		readSlot = function()
			reads += 1
			if options.failReadNumber == reads then
				return false, nil, "injected read failure"
			end
			return true, slot, nil
		end,
		writeSlotIfEmpty = function(value)
			if slot == nil then
				slot = clone(value)
				return true, slot, nil
			end
			return true, slot, nil
		end,
		markMigrated = function()
			if options.failIndex then
				options.failIndex = false
				return false
			end
			indexMarked = true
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
		encode = encode,
	}
	return adapter, function()
		return slot, indexMarked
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
		first == "migrated" and second == "migrated" and marked and slot.migration.copyId ~= nil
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
	local adapter, inspect = makeAdapter(2, { failReadNumber = 2 })
	local first = SlotMigrationCore.run(99, "u_99", adapter)
	local afterFirst = inspect()
	local second = SlotMigrationCore.run(99, "u_99", adapter)
	local slot, marked = inspect()
	check(
		"mid-migration failure keeps copied slot retryable",
		first == "retry" and afterFirst ~= nil and second == "migrated" and marked and slot ~= nil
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

print(string.format("%d pure migration checks passed", checks))
