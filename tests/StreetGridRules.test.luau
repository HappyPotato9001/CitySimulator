local Rules = require("../src/shared/StreetGridRules")

-- 4x4 city block (12 perimeter road cells, 4 interior lots)
local block = Rules.buildBlock(2, 4, 5, 7, 64)
assert(block.valid == true, "4x4 block should be valid")
assert(block.width == 4 and block.depth == 4, "Expected 4x4 dimensions")
assert(#block.waypoints == 5, "Expected 5 closed waypoints for 4-sided rectangle")
assert(
	block.waypoints[1].x == 2 and block.waypoints[1].z == 4 and block.waypoints[5].x == 2 and block.waypoints[5].z == 4,
	"Waypoints should form a closed loop"
)
assert(block.perimeterCount == 12 and #block.cells == 12, "4x4 perimeter should contain 12 unique cells")
assert(#block.interiorLots == 4, "4x4 block should contain 4 interior lots")

local seen = {}
for _, cell in block.cells do
	local key = string.format("%d,%d", cell.x, cell.z)
	assert(not seen[key], "Duplicate perimeter cell: " .. key)
	seen[key] = true
end

-- Reversed drag produces identical block dimensions and counts
local rev = Rules.buildBlock(5, 7, 2, 4, 64)
assert(rev.valid == true and rev.width == 4 and rev.depth == 4, "Reversed drag dimensions")
assert(rev.perimeterCount == 12 and #rev.interiorLots == 4, "Reversed drag counts")

-- 1D drag falls back cleanly to a straight road line with zero interior lots
local line = Rules.buildBlock(10, 3, 14, 3, 64)
assert(line.valid == true and line.width == 5 and line.depth == 1, "1D line dimensions")
assert(#line.waypoints == 2, "1D drag uses 2 endpoints")
assert(line.perimeterCount == 5 and #line.interiorLots == 0, "1D drag has 5 road cells and 0 interior lots")

-- Summary formatting
local summary = Rules.formatSummary(block, "Two-Lane Road", 100)
assert(summary == "$1,200 · Two-Lane Road · 4x4 Block · 12 roads · 4 lots", "Unexpected block summary: " .. summary)
local lineSummary = Rules.formatSummary(line, "Avenue", 150)
assert(lineSummary == "$750 · Avenue · 5 cells", "Unexpected line summary: " .. lineSummary)

-- Reject blocks exceeding max road cell cap
local huge = Rules.buildBlock(0, 0, 20, 20, 64)
assert(huge.valid == false, "21x21 perimeter (80 cells) exceeds 64 cap")
assert(huge.perimeterCount == 80, "Expected 80 perimeter cells for 21x21")
assert(type(huge.reason) == "string" and string.find(huge.reason, "80/64", 1, true) ~= nil, "Reason includes cap count")
assert(string.find(Rules.formatSummary(huge, "Street", 100), "80/64", 1, true) ~= nil, "Invalid summary returns reason")

-- Roundabout / ring road perimeter generator (CW & CCW closed unit-tangent loops)
for _, clockwise in { true, false } do
	local ring = Rules.buildRing(10, 10, 1, clockwise, 64)
	assert(ring.valid == true and ring.radius == 1, "radius=1 ring should be valid")
	assert(ring.perimeterCount == 8 and #ring.cells == 8, "radius=1 ring has 8 unique perimeter cells")
	assert(#ring.interiorLots == 1 and ring.interiorLots[1].x == 10 and ring.interiorLots[1].z == 10, "1 interior lot")
	local ringSeen = {}
	for i, cell in ring.cells do
		local k = string.format("%d,%d", cell.x, cell.z)
		assert(not ringSeen[k], "duplicate ring cell: " .. k)
		ringSeen[k] = true
		assert(math.abs(cell.dx) + math.abs(cell.dz) == 1, "ring tangent must be cardinal unit vector")
		local nextCell = ring.cells[(i % #ring.cells) + 1]
		assert(
			cell.x + cell.dx == nextCell.x and cell.z + cell.dz == nextCell.z,
			"ring tangent must point to next perimeter cell"
		)
	end
end
local ring2 = Rules.buildRing(10, 10, 2, true, 64)
assert(ring2.valid and ring2.perimeterCount == 16 and #ring2.interiorLots == 9, "radius=2 ring has 16 cells, 9 lots")
local badRing = Rules.buildRing(10, 10, 0, true, 64)
assert(not badRing.valid and badRing.reason ~= nil, "radius=0 ring rejected")
local bigRing = Rules.buildRing(10, 10, 10, true, 64)
assert(not bigRing.valid and bigRing.perimeterCount == 80, "radius=10 ring exceeds 64 cap")
local ringSummary = Rules.formatRingSummary(ring2, "Street", 50)
assert(
	string.find(ringSummary, "$800", 1, true) ~= nil
		and string.find(ringSummary, "5x5 Ring", 1, true) ~= nil
		and string.find(ringSummary, "16 roads", 1, true) ~= nil
		and string.find(ringSummary, "9 lots", 1, true) ~= nil,
	"formatRingSummary formats valid ring: " .. ringSummary
)
assert(
	string.find(Rules.formatRingSummary(bigRing, "Street", 50), "80/64", 1, true) ~= nil,
	"formatRingSummary returns reason on invalid ring"
)

print(
	"StreetGridRules: block waypoints, perimeter cells, interior lots, ring generator, fallback, and cap checks passed"
)
