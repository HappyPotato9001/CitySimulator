local Rules = require("../src/shared/ToolPickerRules")

-- 1. Roads mapped by displayName & fallback
local avenue = Rules.resolveFromSelection({ kind = "road", displayName = "Wide Avenue", roadStats = {} })
assert(avenue ~= nil and avenue.tool == "Road" and avenue.roadType == "Avenue" and avenue.label == "Wide Avenue")

local defaultRoad = Rules.resolveFromSelection({ kind = "road" })
assert(defaultRoad ~= nil and defaultRoad.tool == "Road" and defaultRoad.roadType == "Standard")

-- 2. Zones & buildings (including Apartments density)
local resZone = Rules.resolveFromSelection({ kind = "zone", zoneType = "Residential" })
assert(resZone ~= nil and resZone.tool == "ZoneResidential" and resZone.label == "Residential")

local aptBldg = Rules.resolveFromSelection({
	kind = "building",
	zoneType = "Residential",
	displayName = "Neighborhood Apartments",
	building = { level = 2 },
})
assert(aptBldg ~= nil and aptBldg.tool == "ZoneApartments" and aptBldg.label == "Apartments")

local comBldg = Rules.resolveFromSelection({ kind = "building", zoneType = "Commercial" })
assert(comBldg ~= nil and comBldg.tool == "ZoneCommercial")

local indZone = Rules.resolveFromSelection({ kind = "zone", zoneType = "Industrial" })
assert(indZone ~= nil and indZone.tool == "ZoneIndustrial")

-- 3. Utilities, conduits, civics, bus stops, and parking
local plant = Rules.resolveFromSelection({
	kind = "utility_facility",
	facilityKind = "SmallPowerPlant",
	displayName = "Power Plant",
})
assert(plant ~= nil and plant.tool == "SmallPowerPlant" and plant.label == "Power Plant")

local pipe = Rules.resolveFromSelection({ kind = "utility_conduit", utilityKind = "Water" })
assert(pipe ~= nil and pipe.tool == "WaterPipe" and pipe.label == "Water Pipe")

local clinic = Rules.resolveFromSelection({ kind = "civic", civicKind = "Clinic", displayName = "Medical Clinic" })
assert(clinic ~= nil and clinic.tool == "Clinic" and clinic.label == "Medical Clinic")

local stop = Rules.resolveFromSelection({ kind = "bus_stop" })
assert(stop ~= nil and stop.tool == "BusStop")

local parking = Rules.resolveFromSelection({ kind = "parking" })
assert(parking ~= nil and parking.tool == "ParkingLot")

-- 4. Empty or invalid selections return nil
assert(Rules.resolveFromSelection({ kind = "empty" }) == nil, "Empty lot returns nil")
assert(Rules.resolveFromSelection(nil) == nil, "nil returns nil")

print("ToolPickerRules: roads, zones/buildings, utilities, conduits, civics, stops, and nil checks passed")
