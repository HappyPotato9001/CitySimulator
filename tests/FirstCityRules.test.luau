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
