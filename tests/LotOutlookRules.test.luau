local Rules = require("../src/shared/LotOutlookRules")

local zones = {
	firstHome = { zoneType = "Residential", x = 1, z = 3, buildingId = "b1" },
	residential = { zoneType = "Residential", x = 1, z = 4 },
	shop = { zoneType = "Commercial", x = 1, z = 5 },
	factory = { zoneType = "Industrial", x = 1, z = 6 },
	east = { zoneType = "Commercial", x = 5, z = 1 },
	west = { zoneType = "Commercial", x = 2, z = 7 },
	north = { zoneType = "Commercial", x = 2, z = 4 },
}
local demand = { residential = 25, commercial = 24, industrial = 65 }
local function frontage(key, x, z)
	assert(key ~= "firstHome", "An occupied lot does not need a growth check")
	assert(zones[key].x == x and zones[key].z == z)
	return x == 1
end

local total, homes, outlook = Rules.summarize(zones, demand, 25, frontage)
assert(total == 7 and homes == 2, "Zone counts must still include occupied lots")
assert(outlook.Residential.ready == 1 and outlook.Residential.blockedX == nil)
assert(outlook.Industrial.ready == 1 and outlook.Industrial.lowDemand == 0)
local shops = outlook.Commercial
assert(shops.ready == 0 and shops.needsRoad == 3 and shops.lowDemand == 1, "Frontage takes priority over demand")
assert(shops.blockedX == 2 and shops.blockedZ == 4, "Choose the lowest x, then lowest z")

demand.commercial = 40
local _, _, updated = Rules.summarize(zones, demand, 25, function()
	return true
end)
assert(updated.Commercial.ready == 4 and updated.Commercial.needsRoad == 0)
assert(updated.Commercial.blockedX == nil and updated.Commercial.blockedZ == nil)
assert(shops.needsRoad == 3, "A later snapshot must not alter a previous one")
local count, residential, empty = Rules.summarize({}, demand, 25, frontage)
assert(count == 0 and residential == 0)
assert(empty.Residential.ready == 0 and empty.Commercial.needsRoad == 0 and empty.Industrial.lowDemand == 0)
local boosts, problems = require("../src/shared/LotOutlookRules").growthFactors(
	{ zoneType = "Residential", landValue = 24, operational = true },
	{ demand = { residential = 60 }, happiness = 77 },
	{ healthcare = false },
	{ UPGRADE_MIN_DEMAND = 45, UPGRADE_MIN_HAPPINESS = 35, UPGRADE_MIN_LAND_VALUE = 30 }
)
assert(#boosts == 2 and problems[1] == "Land value 24 / 30" and problems[2] == "Needs healthcare")

local _, detachedProblems = Rules.growthFactors(
	{ zoneType = "Residential", level = 1, landValue = 50, operational = true },
	{ demand = { residential = 70 }, happiness = 80 },
	{ healthcare = false, education = false },
	{ BUILDING_MAX_LEVEL = 5, UPGRADE_MIN_DEMAND = 45, UPGRADE_MIN_HAPPINESS = 35, UPGRADE_MIN_LAND_VALUE = 30 },
	1
)
assert(
	detachedProblems[1] == "Capped at Lv 1 by lot density",
	"Detached L1 cap should appear first: " .. tostring(detachedProblems[1])
)
local _, aptProblems = Rules.growthFactors(
	{ zoneType = "Residential", level = 3, landValue = 60, operational = true },
	{ demand = { residential = 70 }, happiness = 80 },
	{ healthcare = true, fire = true, education = true },
	{ BUILDING_MAX_LEVEL = 5, UPGRADE_MIN_DEMAND = 45, UPGRADE_MIN_HAPPINESS = 35, UPGRADE_MIN_LAND_VALUE = 30 },
	3
)
assert(aptProblems[1] == "Capped at Lv 3 by lot density", "Apartments L3 cap should appear first")
local _, uncappedProblems = Rules.growthFactors(
	{ zoneType = "Residential", level = 2, landValue = 60, operational = true },
	{ demand = { residential = 70 }, happiness = 80 },
	{ healthcare = true, fire = true, education = true },
	{ BUILDING_MAX_LEVEL = 5, UPGRADE_MIN_DEMAND = 45, UPGRADE_MIN_HAPPINESS = 35, UPGRADE_MIN_LAND_VALUE = 30 },
	3
)
assert(#uncappedProblems == 0, "Below-cap apartment should not show density cap")
print("PASS vacant lot outlook, street access, demand threshold, density cap and map target")
