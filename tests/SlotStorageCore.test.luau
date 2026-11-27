-- Pure slot storage tests; run with `lune run tests/SlotStorageCore.test.luau`.
local SlotStorageCore = require("../src/shared/SlotStorageCore")

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

check("slot city keys are distinct", SlotStorageCore.cityKey(42, 1) ~= SlotStorageCore.cityKey(42, 2))
check("slot key stays separate from legacy key", SlotStorageCore.cityKey(42, 1) ~= "u_42")
check("index has exactly three empty slots", #SlotStorageCore.emptyIndex(42).slots == 3)
check("empty slot allows new city", SlotStorageCore.canNewCity(SlotStorageCore.emptyIndex(42).slots[1]))
check("occupied slot disallows new city", not SlotStorageCore.canNewCity({ slot = 1, occupied = true }))
check(
	"copying migration slot blocks new city",
	not SlotStorageCore.canNewCity({ slot = 1, occupied = false, migrationState = "copying" })
)
local migrationTombstone = { slot = 1, occupied = false, migrationState = "complete" }
check("empty slot may retain completed migration tombstone", SlotStorageCore.validateSummary(migrationTombstone))

local index = SlotStorageCore.emptyIndex(42)
local validIndex, indexError = SlotStorageCore.validateIndex(index, 42)
check("valid index belongs to owner", validIndex ~= nil and indexError == nil)
local wrongOwner = SlotStorageCore.validateIndex(index, 7)
check("index rejects another owner", wrongOwner == nil)

local oldLease = { token = "first", jobId = "job-a", expiresAt = 500 }
local competingLease = { token = "second", jobId = "job-b", expiresAt = 600 }
local retained, acquired = SlotStorageCore.acquireLease(oldLease, competingLease, 400)
check("active lease contention never steals lock", not acquired and retained.token == "first")
local replacement, expiredAcquired = SlotStorageCore.acquireLease(oldLease, competingLease, 500)
check("expired lease can be replaced", expiredAcquired and replacement.token == "second")
check("wrong token cannot release lease", SlotStorageCore.releaseLease(oldLease, "second").token == "first")
check("owner token releases lease", SlotStorageCore.releaseLease(oldLease, "first") == nil)
local renewed, renewedOk = SlotStorageCore.refreshLease(oldLease, "first", 450, 90)
check("lease owner can renew only their lease", renewedOk and renewed.expiresAt == 540)
local unchanged, renewalDenied = SlotStorageCore.refreshLease(oldLease, "second", 450, 90)
check("other session cannot renew lease", not renewalDenied and unchanged.token == "first")

check("failed load blocks all writes", not SlotStorageCore.canWrite(false, 1, 1))
check("write cannot target an inactive slot", not SlotStorageCore.canWrite(true, 1, 2))
check("write can target the successfully loaded slot", SlotStorageCore.canWrite(true, 2, 2))

local deletedAt = 1_800_000_000
check(
	"soft-delete backup retention is at least 30 days",
	SlotStorageCore.deleteBackupExpiry(deletedAt) - deletedAt >= 30 * 24 * 60 * 60
)

print(string.format("%d pure slot checks passed", checks))
