-- Pure 2x2 office-tower placement/refund checks; run with `lune run tests/LargeBuildingRules.test.luau`.
local LargeBuildingRules = require("../src/shared/LargeBuildingRules")

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local cells = {}
for _, cell in LargeBuildingRules.cells(40, 40) do
	cells[cell.x .. "," .. cell.z] = { zoneType = "Commercial" }
end
local roads = { ["40,39"] = true, ["42,40"] = true }
local function inspect(x: number, z: number)
	return cells[x .. "," .. z] or {}
end
local function road(x: number, z: number): boolean
	return roads[x .. "," .. z] == true
end

local valid, validReason = LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road)
check("2x2 Commercial placement with frontage succeeds", valid and validReason == nil)
check("footprint resolves to four unique cells", #LargeBuildingRules.cells(40, 40) == 4)
check("rotation turns the frontage edge", LargeBuildingRules.hasValidFrontage(40, 40, 90, road))
check("rotation rejects frontage on the wrong edge", not LargeBuildingRules.hasValidFrontage(40, 40, 180, road))

cells["41,41"].hasBuilding = true
local overlapOk = LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road)
check("overlap on any reserved cell is rejected", not overlapOk)
cells["41,41"].hasBuilding = nil

cells["41,41"].zoneType = "Residential"
local wrongZoneOk = LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road)
check("mixed zoning is rejected", not wrongZoneOk)
cells["41,41"].zoneType = "Commercial"

local edgeOk = LargeBuildingRules.validatePlacement(127, 127, 0, 128, inspect, road)
check("partial footprint at map edge is rejected", not edgeOk)
check("tower cost uses the four existing zone-cell prices", LargeBuildingRules.constructionCost(50) == 200)
check("refund uses the existing demolition rate", LargeBuildingRules.demolitionRefund(200, 0.1) == 20)
check(
	"demolish refund never exceeds construction cost (no money exploit)",
	LargeBuildingRules.demolitionRefund(200, 0.1) < LargeBuildingRules.constructionCost(50)
)
check(
	"all four cardinal rotations accepted and invalid/non-finite rotations rejected",
	LargeBuildingRules.isRotation(0)
		and LargeBuildingRules.isRotation(90)
		and LargeBuildingRules.isRotation(180)
		and LargeBuildingRules.isRotation(270)
		and not LargeBuildingRules.isRotation(45)
		and not LargeBuildingRules.isRotation(-90)
		and not LargeBuildingRules.isRotation(360)
		and not LargeBuildingRules.isRotation(0 / 0)
		and not LargeBuildingRules.isRotation(math.huge)
)
cells["40,41"].hasUtility = true
check(
	"utility overlap on footprint is rejected",
	not LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road)
)
cells["40,41"].hasUtility = nil
cells["40,41"].hasBusStop = true
check(
	"bus stop overlap on footprint is rejected",
	not LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road)
)
cells["40,41"].hasBusStop = nil
cells["40,41"].hasRoad = true
check("road overlap on footprint is rejected", not LargeBuildingRules.validatePlacement(40, 40, 0, 128, inspect, road))
cells["40,41"].hasRoad = nil

print(string.format("%d large-building rule checks passed", checks))
