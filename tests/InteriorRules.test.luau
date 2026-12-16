-- Run with lune run tests/InteriorRules.test.luau. Character and Instance behavior belongs in Studio.
local rules = require("../src/shared/InteriorRules")

local count = 0
local function check(label, condition)
	assert(condition, label)
	count += 1
	print("PASS " .. label)
end

check("Normal permits the third room", rules.canAdmit(false, 2, 0, false))
check("Normal rejects a fourth room", not rules.canAdmit(false, 3, 0, false))
check("Existing room admits an eighth occupant", rules.canAdmit(false, 3, 7, true))
check("Normal rejects a ninth occupant", not rules.canAdmit(false, 3, 8, true))
check("Low rejects a second room", not rules.canAdmit(true, 1, 0, false))
check("Low permits the fourth occupant", rules.canAdmit(true, 1, 3, true))
check("Low rejects a fifth occupant", not rules.canAdmit(true, 1, 4, true))
check("Known seed maps to a stable variant", rules.variant(12345) == 1 and rules.variant(-12345) == 1)
check("Different seeds vary the layout", rules.variant(12346) == 2)
check("Valid building ID accepted", rules.validId("b42"))
check("Empty and oversized IDs rejected", not rules.validId("") and not rules.validId(string.rep("x", 129)))
check(
	"Numeric, NaN, infinite and table IDs rejected",
	not rules.validId(42) and not rules.validId(0 / 0) and not rules.validId(math.huge) and not rules.validId({})
)
check("Front door reach includes the exact limit", rules.canReach(12, 0, 12))
check("Distant and behind-door positions rejected", not rules.canReach(12.01, 0, 12) and not rules.canReach(1, -1, 12))
check("Non-finite positions rejected", not rules.canReach(0 / 0, 1, 12) and not rules.canReach(1, math.huge, 12))
check(
	"Negative distance, -inf frontage, and NaN frontage rejected",
	not rules.canReach(-0.1, 1, 12) and not rules.canReach(1, -math.huge, 12) and not rules.canReach(1, 0 / 0, 12)
)
check(
	"Tower upper floor counts toward active room cap (Normal 3, Low 1)",
	rules.canAdmit(false, 2, 1, false)
		and not rules.canAdmit(false, 3, 1, false)
		and not rules.canAdmit(true, 1, 1, false)
)
local ReleaseConfig = require("../src/shared/ReleaseConfig")
check("Tower interiors flag defaults OFF", ReleaseConfig.ENABLE_TOWER_INTERIORS == false)
local bucket = { tokens = rules.BURST, updatedAt = 0 }
local admitted = 0
for _ = 1, rules.BURST do
	if rules.consume(bucket, 0) then
		admitted += 1
	end
end
check("Three requests fit in the burst", admitted == 3)
check("Fourth request is rejected", not rules.consume(bucket, 0))
check("One token refills after half a second", not rules.consume(bucket, 0.49) and rules.consume(bucket, 0.5))
check(
	"Reuses the vacated spawn without duplicating the third player's slot",
	rules.firstFreeSlot({ [1] = true, [3] = true }, 4) == 2
)
check("Full spawn rows have no free spot", rules.firstFreeSlot({ true, true, true, true }, 4) == nil)
local depth = 11.8
local matZ = rules.exitMatCenter(depth)
check("walking onto the exit mat returns to the street", rules.onExitMat(0, 3, matZ, depth))
for slot = 1, 8 do
	local x, z = rules.spawnOffset(slot, depth)
	check("entry spawn " .. slot .. " avoids the exit mat", not rules.onExitMat(x, 3.6, z, depth))
end
check("next room cannot trigger the mat", not rules.onExitMat(64, 3, matZ, depth))
print(string.format("%d interior checks passed", count))
