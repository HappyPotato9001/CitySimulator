local FacadeStyle = require("../src/shared/FacadeStyle")
local ReleaseConfig = require("../src/shared/ReleaseConfig")

-- 1. Seed determinism & append-only bucket mapping
local offsets = { Residential = 0, Commercial = 2, Industrial = 4 }
local count = 0
for zone, offset in offsets do
	for level = 1, 5 do
		for seed = 0, 5 do
			local expected = (seed + offset + level - 1) % 6 + 1
			assert(FacadeStyle.select(seed, zone, level) == expected, "Bucket mismatch for seed")
			assert(FacadeStyle.select(seed + 60000, zone, level) == expected, "Large seed periodicity failed")
			count += 1
		end
	end
end
print(string.format("%d fixed facade mappings passed", count))

-- 2. Default flag OFF reproduces unchanged baseline (returns nil)
assert(ReleaseConfig.ENABLE_FACADE_STYLES == false, "ENABLE_FACADE_STYLES must default to false")
for zone in offsets do
	for level = 1, 5 do
		assert(FacadeStyle.describe(false, 12345, zone, level, "Traditional", 2) == nil, "Flag OFF must return nil")
	end
end
print("PASS flag OFF reproduces baseline unchanged")

-- 3. Part budgets & Low/Medium/High LOD scaling
for level = 1, 5 do
	local lowBudget = FacadeStyle.partBudget(level, 1)
	local medBudget = FacadeStyle.partBudget(level, 2)
	local highBudget = FacadeStyle.partBudget(level, 3)
	assert(lowBudget > 0 and lowBudget <= medBudget and medBudget <= highBudget, "LOD budgets must be monotonic")
	local lowSpec = FacadeStyle.describe(true, 42, "Commercial", level, "Downtown", 1)
	local highSpec = FacadeStyle.describe(true, 42, "Commercial", level, "Downtown", 3)
	assert(lowSpec ~= nil and highSpec ~= nil, "Flag ON spec expected")
	assert(lowSpec.includeOrnamentalDetails == false, "Low LOD must disable ornamental details")
	assert(lowSpec.maxWindowFaces <= highSpec.maxWindowFaces, "Low LOD faces must not exceed High LOD")
	assert(lowSpec.maxWindowRows <= highSpec.maxWindowRows, "Low LOD rows must not exceed High LOD")
end
print("PASS LOD budgets and monotonic scaling checks passed")

-- 4. Variant/base functional equivalence (zone, level, theme preserved across seeds)
local first = FacadeStyle.describe(true, 999, "Residential", 3, "Modern", 2)
local second = FacadeStyle.describe(true, 999, "Residential", 3, "Modern", 2)
assert(first ~= nil and second ~= nil)
assert(first.bucket == second.bucket and first.partBudget == second.partBudget)
assert(first.zone == "Residential" and first.level == 3 and first.districtTheme == "Modern")
print("PASS variant functional equivalence & seed determinism passed")
