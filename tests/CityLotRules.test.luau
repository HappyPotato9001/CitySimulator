local Rules = require("../src/shared/CityLotRules")
local Scale = require("../src/shared/PlayerScaleRules")

local issues = {}
Rules.recordIssue(issues, "Water", 3, 7, 4, true)
Rules.recordIssue(issues, "Water", 5, 1, 8, false)
Rules.recordIssue(issues, "Water", 2, 9, 8, true)
Rules.recordIssue(issues, "Road", 3, 7, 4, false)
assert(issues.Water.count == 3 and issues.Water.x == 2 and issues.Water.connected)
assert(issues.Road.count == 1 and issues.Road.z == 7)

assert(Rules.rectangleArea(5, 0, 5, 0) == 1, "a single painted cell counts once")
assert(Rules.rectangleArea(8, 2, 5, 6) == 20, "reverse drags use the same inclusive area")
assert(Rules.rectangleArea(0, 0, 255, 255) > 100, "oversize requests can be rejected before enumeration")

local scales = { 0.65, 0.72, 0.8, 0.88, 0.95 }
for _, zone in { "Residential", "Commercial", "Industrial" } do
	local previousStoreys = 0
	for level, scale in scales do
		for variant = 0, 4 do
			local width, height, storeys = Rules.buildingDimensions(zone, level, 16, scale, variant, 1.1)
			assert(width * 1.1 <= 16, "roof overhang must fit its lot")
			assert(width / 2 + 0.65 <= 8, "entrance and facade trim must fit their lot")
			assert(height / storeys >= Scale.DOOR_HEIGHT + 1.4, "each floor needs clearance above its door")
			assert(storeys >= previousStoreys, "upgrading cannot remove storeys")
			if variant == 4 then
				previousStoreys = storeys
			end
		end
	end
end

local _, homeHeight, homeFloors = Rules.buildingDimensions("Residential", 1, 16, 0.65, 0, 1)
local _, factoryHeight, factoryFloors = Rules.buildingDimensions("Industrial", 1, 16, 0.65, 0, 1)
assert(
	homeFloors == 1 and factoryFloors == 1 and factoryHeight > homeHeight,
	"starter factory has a taller working floor"
)
assert(Rules.initialLevel("Apartments", true) == 2 and Rules.levelLimit("Apartments", true) == 3)
assert(Rules.initialLevel("Detached", true) == 1 and Rules.levelLimit("Detached", true) == 1)
assert(Rules.initialLevel("Apartments", false) == 1 and Rules.levelLimit("Apartments", false) == nil)
assert(Rules.initialLevel(nil, true) == 1 and Rules.levelLimit(nil, true) == nil)

local neighbors = {}
local function activeZone(x, z)
	return neighbors[x .. "," .. z]
end
neighbors["10,10"] = "Industrial"
neighbors["12,11"] = "Commercial"
assert(Rules.neighborhoodGrowth("Residential", 10, 10, activeZone) == 1, "ignore self and distant shops")
neighbors["11,11"] = "Commercial"
assert(Rules.neighborhoodGrowth("Residential", 10, 10, activeZone) == 1.25, "diagonal shops are two steps away")
neighbors["11,10"] = "Commercial"
assert(Rules.neighborhoodGrowth("Residential", 10, 10, activeZone) == 1.25, "shop bonuses do not stack")
neighbors["10,9"] = "Industrial"
local factor, reason = Rules.neighborhoodGrowth("Residential", 10, 10, activeZone)
assert(factor == 0.75 and reason == "Industry next door", "adjacent industry overrides shop bonuses")
assert(Rules.neighborhoodGrowth("Industrial", 10, 10, activeZone) == 1.25, "factories cluster")
neighbors["10,9"] = nil
neighbors["10,8"] = "Industrial"
assert(Rules.neighborhoodGrowth("Residential", 10, 10, activeZone) == 1.25, "a one-cell buffer removes the penalty")
assert(Rules.neighborhoodGrowth("Commercial", 10, 10, activeZone) == 1, "shops need nearby homes for growth bonus")
neighbors["8,10"] = "Residential"
assert(Rules.neighborhoodGrowth("Commercial", 10, 10, activeZone) == 1.25, "shops benefit from nearby homes")
print("CityLotRules: scale, zone area and neighborhood growth checks passed")
