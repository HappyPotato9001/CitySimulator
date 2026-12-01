-- Pure transaction tests; Roblox DataStore operations are represented by an adapter.
local SlotDeletionCore = require("../src/shared/SlotDeletionCore")
local SlotDataIntegrity = require("../src/shared/SlotDataIntegrity")

local checks = 0
local function check(label: string, ok: boolean)
	assert(ok, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function clone(value)
	if typeof(value) ~= "table" then
		return value
	end
	local result = {}
	for key, child in value do
		result[key] = clone(child)
	end
	return result
end

local function fixture(options: any?)
	options = options or {}
	local city: any = { schemaVersion = 4, ownerUserId = 7, cityName = "Test City", meta = { gameVersion = "0.2.0" } }
	local slot: any = city
	local backups: { [string]: any } = {}
	local backupKeys = {}
	local summaryEmpty = false
	local leaseCalls = 0
	local adapter: any = {
		leaseValid = function()
			leaseCalls += 1
			if options.leaseExpiresOnCall == leaseCalls then
				return false
			end
			return options.leaseValid ~= false
		end,
		readSlot = function()
			return true, slot
		end,
		createAndVerifyBackup = function(value, fingerprint, attempt)
			local key = "backup_" .. tostring(attempt + 1) .. "_" .. fingerprint.checksum
			if backups[key] == nil then
				backups[key] = clone(value)
			end
			table.insert(backupKeys, key)
			if options.interruptAfterBackup then
				options.interruptAfterBackup = false
				return nil, "simulated interruption after backup"
			end
			if not SlotDataIntegrity.matches(backups[key], fingerprint) then
				return nil, "backup mismatch"
			end
			return key
		end,
		readBackup = function(key)
			return true, backups[key]
		end,
		fingerprint = SlotDataIntegrity.fingerprint,
		matches = SlotDataIntegrity.matches,
		replaceWithTombstoneIfMatches = function(fingerprint, tombstone)
			if options.changeAfterBackup then
				options.changeAfterBackup = false
				slot = { schemaVersion = 4, ownerUserId = 7, cityName = "Newer City", meta = { gameVersion = "0.2.0" } }
			end
			if SlotDataIntegrity.matches(slot, fingerprint) then
				slot = tombstone
				return true
			end
			return false
		end,
		writeEmptySummary = function()
			if options.failSummaryOnce then
				options.failSummaryOnce = false
				return false
			end
			summaryEmpty = true
			return true
		end,
		validateCity = function(value)
			return typeof(value) == "table" and value.schemaVersion == 4
		end,
		getCityMetadata = function(value)
			return { appVersion = value.meta.gameVersion, schemaVersion = value.schemaVersion }
		end,
		now = function()
			return 1800000000
		end,
	}
	return adapter, function()
		return slot, backups, backupKeys, summaryEmpty
	end
end

do
	local adapter, inspect = fixture()
	local ok = SlotDeletionCore.delete(7, 2, adapter)
	local slot, backups, _, summaryEmpty = inspect()
	check(
		"delete stores verified backup then tombstones slot",
		ok and SlotDeletionCore.isTombstone(slot, 7, 2) and summaryEmpty
	)
	check(
		"tombstone includes backup checksum, deletedAt, app and schema versions",
		slot.checksum == SlotDataIntegrity.fingerprint(backups[slot.backupKey]).checksum
			and slot.deletedAt == 1800000000
			and slot.appVersion == "0.2.0"
			and slot.schemaVersion == 4
	)
	local restore = SlotDeletionCore.restoreTransform(7, 2, slot, backups[slot.backupKey], SlotDataIntegrity.matches)
	check("restore accepts the matching tombstone", restore(slot) == backups[slot.backupKey])
	check("restore refuses a live slot", restore({ schemaVersion = 4, cityName = "Live City" }) == nil)
	local repeatOk = SlotDeletionCore.delete(7, 2, adapter)
	local slotAfterRepeat, _, keysAfterRepeat = inspect()
	check(
		"repeated delete resumes without changing the tombstone",
		repeatOk
			and SlotDeletionCore.isTombstone(slotAfterRepeat, 7, 2)
			and slotAfterRepeat.backupKey == slot.backupKey
			and slotAfterRepeat.deletedAt == slot.deletedAt
			and #keysAfterRepeat == 1
	)
	local wrongTombstone = clone(slot)
	wrongTombstone.deletedAt += 1
	check("restore refuses a mismatched tombstone", restore(wrongTombstone) == nil)
	local badBackup = clone(backups[slot.backupKey])
	badBackup.cityName = "Tampered Backup"
	local badRestore = SlotDeletionCore.restoreTransform(7, 2, slot, badBackup, SlotDataIntegrity.matches)
	check("restore refuses a corrupt backup", badRestore(slot) == nil)
	local newCity = { schemaVersion = 4, ownerUserId = 7, cityName = "Fresh City", meta = { gameVersion = "0.2.0" } }
	local replaceFn = SlotDeletionCore.replaceTombstoneTransform(7, 2, slot, newCity)
	check("replaceTombstoneTransform atomically replaces matching tombstone", replaceFn(slot) == newCity)
	check(
		"replaceTombstoneTransform cancels if slot was restored concurrently",
		replaceFn(backups[slot.backupKey]) == nil
	)
	check("replaceTombstoneTransform cancels on mismatched tombstone", replaceFn(wrongTombstone) == nil)
end

do
	local maxUserId = 9007199254740992
	local key0 = SlotDeletionCore.backupKey(maxUserId, 3, 1800000000, 0, "deadbeef", "a1b2c3d4")
	local key1 = SlotDeletionCore.backupKey(maxUserId, 3, 1800000000, 1, "deadbeef", "a1b2c3d4")
	check("backupKey fits within 50 chars for 16-digit UserId", #key0 <= 50 and #key1 <= 50 and key0 ~= key1)
end

do
	local preservedFlag = false
	local adapter = fixture()
	local baseWriteEmpty = adapter.writeEmptySummary
	adapter.writeEmptySummary = function(preserveMigrationTombstone)
		preservedFlag = preserveMigrationTombstone == true
		return baseWriteEmpty(preserveMigrationTombstone)
	end
	local ok = SlotDeletionCore.delete(7, 1, adapter)
	check("deleting slot 1 requests preserving completed migration tombstone", ok and preservedFlag)
end

do
	local adapter, inspect = fixture({ interruptAfterBackup = true })
	local first = SlotDeletionCore.delete(7, 2, adapter)
	local beforeRetry = inspect()
	local second = SlotDeletionCore.delete(7, 2, adapter)
	check(
		"interruption after backup leaves live city and retry completes",
		not first and beforeRetry.cityName == "Test City" and second and SlotDeletionCore.isTombstone(inspect(), 7, 2)
	)
end

do
	local adapter, inspect = fixture({ failSummaryOnce = true })
	local first = SlotDeletionCore.delete(7, 2, adapter)
	local tombstone = inspect()
	local second = SlotDeletionCore.delete(7, 2, adapter)
	check(
		"interruption after tombstone finishes index on retry",
		not first and SlotDeletionCore.isTombstone(tombstone, 7, 2) and second and select(4, inspect())
	)
end

do
	local adapter, inspect = fixture({ changeAfterBackup = true })
	local ok = SlotDeletionCore.delete(7, 2, adapter)
	local slot, backups, keys = inspect()
	check(
		"slot race creates a newer verified backup before retry",
		ok
			and SlotDeletionCore.isTombstone(slot, 7, 2)
			and #keys == 2
			and backups[keys[1]].cityName == "Test City"
			and backups[keys[2]].cityName == "Newer City"
	)
	check("newer backup is never overwritten by older data", backups[keys[2]].cityName == "Newer City")
end

do
	local adapter, inspect = fixture({ leaseExpiresOnCall = 3 })
	local ok = SlotDeletionCore.delete(7, 2, adapter)
	check("lease expiry mid-delete prevents tombstone", not ok and inspect().cityName == "Test City")
end

print(string.format("%d pure deletion checks passed", checks))
