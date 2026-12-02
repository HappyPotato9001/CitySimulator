-- Pure unit tests for RailPlacementRules: footprints, bounds, overlaps, connections, refunds.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/RailPlacementRules.luau"), { debugName = "RailPlacementRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function uniqueCount(cells): number
	local seen = {}
	local n = 0
	for _, c in cells do
		local k = c.x .. "," .. c.z
		assert(not seen[k], "Duplicate cell in footprint: " .. k)
		seen[k] = true
		n += 1
	end
	return n
end

-- Footprints across all 4 headings
for _, h in { 0, 90, 180, 270 } do
	local straight = Rules.segmentFootprint(20, 20, h, "Straight")
	local curveL = Rules.segmentFootprint(20, 20, h, "CurveLeft")
	local curveR = Rules.segmentFootprint(20, 20, h, "CurveRight")
	local halt = Rules.stationFootprint(20, 20, h, "SmallHalt")
	check("Straight footprint has 3 unique cells at heading " .. h, uniqueCount(straight) == 3)
	check("CurveLeft footprint has 6 unique cells at heading " .. h, uniqueCount(curveL) == 6)
	check("CurveRight footprint has 6 unique cells at heading " .. h, uniqueCount(curveR) == 6)
	check("SmallHalt footprint has 70 unique cells at heading " .. h, uniqueCount(halt) == 70)
end

-- Bounds checks
check("inBounds accepts interior halt", Rules.inBounds(Rules.stationFootprint(20, 20, 90, "SmallHalt"), 100))
check(
	"inBounds rejects partial halt near edge",
	not Rules.inBounds(Rules.stationFootprint(90, 20, 90, "SmallHalt"), 100)
)
check("inBounds rejects negative corridor cell", not Rules.inBounds(Rules.segmentFootprint(0, 20, 0, "Straight"), 100))

-- Overlap checks against occupied rail/road/building cells
local occupied = { ["20,20"] = true, ["25,19"] = true }
local okClear = Rules.checkOverlap(Rules.segmentFootprint(10, 10, 0, "Straight"), occupied)
local okHit, hitKey = Rules.checkOverlap(Rules.segmentFootprint(20, 20, 0, "Straight"), occupied)
check("checkOverlap passes on free cells", okClear)
check("checkOverlap rejects occupied cell", (not okHit) and hitKey == "20,20")

-- Tangent-continuous connectivity
local s1 = { x = 10, z = 10, heading = 0, shape = "Straight" }
local s2 = { x = 10, z = 9, heading = 0, shape = "CurveRight" }
local s3 = { x = 11, z = 8, heading = 90, shape = "Straight" }
local badHeading = { x = 10, z = 9, heading = 90, shape = "Straight" }
check("straight connects to next straight/curve", Rules.areConnected(s1, s2))
check("curveRight heading 0 exits into heading 90", Rules.areConnected(s2, s3))
check("mismatched heading rejected", not Rules.areConnected(s1, badHeading))

-- Refund balance & undo policy
check("undo explicitly disabled for rail pilot", Rules.UNDO_SUPPORTED == false)
for kind, cost in Rules.COSTS do
	local refund = Rules.demolishRefund(kind)
	check("refund <= cost for " .. kind, refund >= 0 and refund <= cost)
end
check("pilot costs and refunds are 0", Rules.COSTS.SmallHalt == 0 and Rules.demolishRefund("SmallHalt") == 0)

print(string.format("RailPlacementRules: %d checks passed", checks))
