-- Pure unit tests for MilestoneTierRules (5-tier progression, gating, sandbox, retroactive sync).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/MilestoneTierRules.luau"), { debugName = "MilestoneTierRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

check("defines 5 progression tiers", #Rules.TIERS == 5)
check(
	"starter city starts at Tier 1",
	Rules.evaluateHighestTier({ population = 0, happiness = 40, totalRidership = 0 }) == 1
)

check(
	"Tier 2 allows active transit bypass when ridership < 25",
	Rules.evaluateHighestTier({ population = 60, happiness = 50, totalRidership = 5, hasActiveTransit = true }) == 2
)
check(
	"Tier 2 blocks without ridership or active transit",
	Rules.evaluateHighestTier({ population = 60, happiness = 50, totalRidership = 5, hasActiveTransit = false }) == 1
)

check(
	"Tier 3 unlocks at 180 pop, 55 happy, 150 riders",
	Rules.evaluateHighestTier({ population = 180, happiness = 55, totalRidership = 150 }) == 3
)
check(
	"Tier 4 unlocks at 400 pop, 60 happy, 500 riders",
	Rules.evaluateHighestTier({ population = 400, happiness = 60, totalRidership = 500 }) == 4
)
check(
	"Tier 5 unlocks at 800 pop, 65 happy, 1500 riders",
	Rules.evaluateHighestTier({ population = 800, happiness = 65, totalRidership = 1500 }) == 5
)

-- Asset tier mappings
check(
	"road tiers map Local=1, Avenue=2, Arterial=3, Highway=4",
	Rules.requiredTierForRoad("Local") == 1
		and Rules.requiredTierForRoad("Avenue") == 2
		and Rules.requiredTierForRoad("Arterial") == 3
		and Rules.requiredTierForRoad("Highway") == 4
)
check(
	"station tiers map SmallHalt=1, ThroughStation=2, Depot=3, Terminal=4",
	Rules.requiredTierForStation("SmallHalt") == 1
		and Rules.requiredTierForStation("ThroughStation") == 2
		and Rules.requiredTierForStation("Depot") == 3
		and Rules.requiredTierForStation("Terminal") == 4
)
check(
	"train tiers map E235=1, Freight=2, E259=3, N700S=4",
	Rules.requiredTierForTrain("E235_Yamanote", "Commuter") == 1
		and Rules.requiredTierForTrain("Freight", "Freight") == 2
		and Rules.requiredTierForTrain("E259_Narita", "Express") == 3
		and Rules.requiredTierForTrain("N700S_Shinkansen", "Express") == 4
)
check(
	"service & attraction tiers map correctly",
	Rules.requiredTierForService("Clinic") == 1
		and Rules.requiredTierForService("HighSchool") == 2
		and Rules.requiredTierForService("Hospital") == 3
		and Rules.requiredTierForService("University") == 4
		and Rules.requiredTierForAttraction("CityPark") == 2
		and Rules.requiredTierForAttraction("Museum") == 3
		and Rules.requiredTierForAttraction("Stadium") == 5
)

-- Gating vs Sandbox
local okLocked, lockedMsg = Rules.isUnlocked(4, 1, true, false)
check("gating blocks Tier 4 asset at Tier 1 with message", not okLocked and lockedMsg ~= nil and #lockedMsg > 0)
check("gating off bypasses lock", (Rules.isUnlocked(4, 1, false, false)) == true)
check("sandbox mode bypasses lock even when gating enabled", (Rules.isUnlocked(5, 1, true, true)) == true)

-- Retroactive sync never downgrades and advances earned tier
check(
	"syncRetroactiveTier never downgrades saved tier",
	Rules.syncRetroactiveTier(4, { population = 10, happiness = 40, totalRidership = 0 }) == 4
)
check(
	"syncRetroactiveTier advances legacy saved city silently",
	Rules.syncRetroactiveTier(1, { population = 450, happiness = 62, totalRidership = 600 }) == 4
)

print(string.format("MilestoneTierRules: %d checks passed", checks))
