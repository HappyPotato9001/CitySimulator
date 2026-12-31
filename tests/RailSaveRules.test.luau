--!strict
local Rules = require("../src/shared/RailSaveRules")

local stops = assert(Rules.decodeLineStops("7,2;0,0;11,4", 12))
assert(#stops == 3 and stops[1].x == 7 and stops[2].z == 0 and stops[3].x == 11)
for _, invalid in { "", "0,0", "1,3;", "0,0;00,0", "1,1;0,12", "0,2;-1,3", "0,1;3,1.5", "0,0;;1,2", {} } do
	assert(not Rules.decodeLineStops(invalid, 12))
end
local entries = {}
for i = 1, 16 do
	table.insert(entries, i .. ",0")
end
local route = table.concat(entries, ";")
assert(Rules.decodeLineStops(route, 20))
assert(not Rules.decodeLineStops(route .. ";17,0", 20))
assert(Rules.validLineOptions(1, nil, nil, nil))
assert(Rules.validLineOptions(3, 4, 0, "LOCAL"))
assert(Rules.validLineOptions(2, 2, 20, "EXPRESS"))
assert(not Rules.validLineOptions(4, 2, 5, nil))
assert(not Rules.validLineOptions(2, 3.5, 5, nil))
assert(not Rules.validLineOptions(2, 3, math.huge, nil))
assert(not Rules.validLineOptions(2, 3, 5, {}))

local line: any = { id = "Line 1", stopAnchors = stops, trainCount = 1, dwellSeconds = 8, headwaySeconds = 60 }
local rail: any = { lines = { line }, stations = {} }
for _, stop in stops do
	table.insert(rail.stations, { anchorX = stop.x, anchorZ = stop.z, heading = 0, kind = "SmallHalt" })
end
assert(assert(Rules.validate(rail, 12, 10, 3, 1)).lines[1].servicePattern == nil)
line.stopAnchors = { stops[3], stops[1] }
for _, pattern in { "EXPRESS", "LOCAL" } do
	line.servicePattern = pattern
	local saved = assert(Rules.validate(rail, 12, 10, 3, 1)).lines[1]
	assert(saved.servicePattern == pattern and saved.id == "Line 1")
	assert(#saved.stopAnchors == 2 and saved.stopAnchors[1].x == 11 and saved.stopAnchors[2].x == 7)
end
line.servicePattern = "other"
assert(not Rules.validate(rail, 12, 10, 3, 1))
line.servicePattern = "LOCAL"

-- Whitespace-only line IDs are rejected
line.id = "   "
assert(not Rules.validate(rail, 12, 10, 3, 1))
line.id = "Line 1"

-- Optional station custom name trims and normalizes blank strings to nil
rail.stations[1].name = "  Central Hub  "
rail.stations[2].name = "   "
local withNames = assert(Rules.validate(rail, 12, 10, 3, 1))
assert(withNames.stations[1].name == "Central Hub" and withNames.stations[2].name == nil)

-- Optional 6th isValidModelId validator rejects unknown trainModelId when supplied
line.trainModelId = "BogusTrain999"
assert(Rules.validate(rail, 12, 10, 3, 1) ~= nil)
local badModel, badModelErr = Rules.validate(rail, 12, 10, 3, 1, function(id)
	return id == "E235_Yamanote"
end)
assert(badModel == nil and badModelErr == "Rail line references unknown trainModelId")
line.trainModelId = "E235_Yamanote"
assert(Rules.validate(rail, 12, 10, 3, 1, function(id)
	return id == "E235_Yamanote"
end) ~= nil)

print("RailSaveRules: ordered stops, line options, legacy migration and service patterns passed")
