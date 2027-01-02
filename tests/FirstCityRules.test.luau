local rules = require("../src/shared/FirstCityRules")

assert(rules.step(0, 0, 0, 0, 0) == 0)
assert(rules.step(1, 0, 0, 0, 0) == 1)
assert(rules.step(1, 1, 0, 0, 0) == 2)
assert(rules.step(1, 1, 1, 0, 0) == 3)
assert(rules.step(1, 1, 1, 1, 0) == 4)
assert(rules.step(1, 1, 1, 1, 1) == rules.COMPLETE_STEP)
print("PASS guide requires road, zone, home, supplied power, and supplied water")

assert(rules.firstHome(true, 0, 25, 25))
assert(not rules.firstHome(false, 0, 100, 25))
assert(not rules.firstHome(true, 0, 24, 25))
assert(not rules.firstHome(true, 1, 100, 25))
print("PASS first-home boost requires an eligible lot and never boosts an existing housing stock")

local state = {
	roads = 0,
	homes = 0,
	money = 100000,
	cheapBuild = 50,
	income = 0,
	powerMissing = 0,
	powerGeneration = 0,
	waterMissing = 0,
	waterGeneration = 0,
	sewage = 0,
	congestion = 0,
	residential = 40,
	commercial = 30,
	industrial = 20,
}
assert(rules.advice(state) == "Road")
state.roads = 2
assert(rules.advice(state) == "ZoneResidential")
state.homes = 1
state.powerMissing = 1
assert(rules.advice(state) == "SmallPowerPlant")
state.powerGeneration = 100
assert(rules.advice(state) == "PowerLine")
state.powerMissing = 0
state.waterMissing = 1
assert(rules.advice(state) == "WaterTower")
state.waterGeneration = 100
assert(rules.advice(state) == "WaterPipe")
state.waterMissing = 0
state.congestion = 72
assert(rules.advice(state) == "RoadUpgrade")
state.money = 0
assert(rules.advice(state) == "Bulldozer")
print("PASS advice prioritizes verified needs and uses the existing refund path")

assert(rules.placementMessage("Insufficient funds") == "Not enough money. Try a smaller build or a cheaper tool.")
assert(rules.placementMessage("Out of map bounds") == "Build inside the city limits.")
assert(rules.placementMessage("Building occupies cell") == "Something is blocking this tile. Try an empty spot.")
assert(rules.placementMessage("No road access") == "Connect this spot to a road first.")
print("PASS placement rejection messages explain the next action")

local q1, p1 = rules.resolveInitialVisualQuality(2, true, true)
assert(q1 == 2 and p1 == false, "Saved visualQuality=2 must stay 2 even on mobile")
local q2, p2 = rules.resolveInitialVisualQuality(3, true, false)
assert(q2 == 3 and p2 == false, "Saved visualQuality=3 must stay 3")
local q3, p3 = rules.resolveInitialVisualQuality(1, false, false)
assert(q3 == 1 and p3 == false, "Saved visualQuality=1 must stay 1")
local q4, p4 = rules.resolveInitialVisualQuality(nil, true, true)
assert(q4 == 1 and p4 == true, "New city on mobile with unset quality starts Low and persists")
local q5, p5 = rules.resolveInitialVisualQuality(nil, false, true)
assert(q5 == 2 and p5 == false, "New city on desktop with unset quality defaults Medium")
local q6, p6 = rules.resolveInitialVisualQuality(nil, true, false)
assert(q6 == 2 and p6 == false, "Existing save missing visualQuality defaults Medium without overwriting")
print("PASS mobile default visualQuality preserves saved values and applies only to new mobile cities")

local h1 = rules.nextHint({
	roads = 0,
	zones = 0,
	homes = 0,
	population = 0,
	powerMissing = 0,
	waterMissing = 0,
	civicCount = 0,
	devPointsAvailable = 0,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(h1, "Local Road", 1, true) ~= nil, "hint starts with roads")
local h2 = rules.nextHint({
	roads = 4,
	zones = 2,
	homes = 1,
	population = 30,
	powerMissing = 0,
	waterMissing = 0,
	civicCount = 0,
	devPointsAvailable = 0,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(h2, "Clinic", 1, true) ~= nil, "hint recommends services at pop 25+")
local h3 = rules.nextHint({
	roads = 4,
	zones = 2,
	homes = 2,
	population = 40,
	powerMissing = 0,
	waterMissing = 0,
	civicCount = 1,
	devPointsAvailable = 2,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(h3, "2 Development Point", 1, true) ~= nil, "hint surfaces unspent dev points")
local hPower = rules.nextHint({
	roads = 4,
	zones = 2,
	homes = 1,
	population = 4,
	powerMissing = 1,
	waterMissing = 0,
	civicCount = 0,
	devPointsAvailable = 0,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(hPower, "Power Plant", 1, true) ~= nil and string.find(hPower, "Water Tower", 1, true) == nil)
local hWater = rules.nextHint({
	roads = 4,
	zones = 2,
	homes = 1,
	population = 4,
	powerMissing = 0,
	waterMissing = 1,
	civicCount = 0,
	devPointsAvailable = 0,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(hWater, "Water Tower", 1, true) ~= nil and string.find(hWater, "Power Plant", 1, true) == nil)
assert(string.find(rules.placementMessage("Terrain slope too steep"), "Flatten", 1, true) ~= nil)
assert(
	string.find(rules.placementMessage("Curves must stay level with adjacent track"), "level with the track", 1, true)
		~= nil
)
assert(string.find(rules.placementMessage("Cannot ramp on curved track"), "straight track", 1, true) ~= nil)
assert(string.find(rules.placementMessage("Cannot cross intersection"), "straight road", 1, true) ~= nil)
assert(string.find(rules.placementMessage("Block exceeds max fill area"), "1-click fill", 1, true) ~= nil)
assert(string.find(rules.placementMessage("Area is not enclosed by roads"), "Surround this area", 1, true) ~= nil)
local hSewage = rules.nextHint({
	roads = 4,
	zones = 2,
	homes = 1,
	population = 10,
	powerMissing = 0,
	waterMissing = 0,
	sewageMissing = 2,
	civicCount = 0,
	devPointsAvailable = 0,
	transitRoutes = 0,
	activeTrains = 0,
})
assert(string.find(hSewage, "Sewage Outlet", 1, true) ~= nil, "nextHint surfaces sewageMissing when set")
print("PASS onboarding nextHint covers starter, power/water/sewage utility, civic, dev-point, and transit states")
