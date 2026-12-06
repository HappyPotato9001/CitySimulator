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

-- Straight drag-chain generation
local chainH, hEast = Rules.straightChain(10, 10, 14, 11)
check(
	"straightChain dominant +X heading is 90",
	hEast == 90 and #chainH == 5 and chainH[5].x == 14 and chainH[5].z == 10
)
local chainW, hWest = Rules.straightChain(10, 10, 7, 10)
check("straightChain -X heading is 270", hWest == 270 and #chainW == 4 and chainW[4].x == 7)
local chainN, hNorth = Rules.straightChain(10, 10, 10, 6)
check("straightChain -Z heading is 0", hNorth == 0 and #chainN == 5 and chainN[5].z == 6)
local chainS, hSouth = Rules.straightChain(10, 10, 10, 13)
check("straightChain +Z heading is 180", hSouth == 180 and #chainS == 4 and chainS[4].z == 13)
local chainCap, _ = Rules.straightChain(10, 10, 80, 10, 32)
check("straightChain respects explicit maxLen cap", #chainCap == 32)
local chainDefaultCap, _ = Rules.straightChain(10, 10, 400, 10)
check("straightChain defaults to MAX_DRAG_SEGMENTS (256)", Rules.MAX_DRAG_SEGMENTS == 256 and #chainDefaultCap == 256)
local chainSingle, hFallback = Rules.straightChain(5, 5, 5, 5, 32, 180)
check("straightChain zero-delta uses fallbackHeading", #chainSingle == 1 and hFallback == 180)

-- Endpoint snap heading
local snapList = {
	{ x = 20, z = 20, heading = 0, shape = "Straight" },
	{ x = 30, z = 30, heading = 0, shape = "CurveRight" },
	{ x = 40, z = 40, heading = 90, shape = "CurveLeft" },
}
local hStr, snapStr = Rules.snapHeading(20, 19, snapList, 90)
check("snapHeading aligns to straight exit", hStr == 0 and snapStr)
local hRear, snapRear = Rules.snapHeading(20, 21, snapList, 90)
check("snapHeading aligns to rear entry approach", hRear == 0 and snapRear)
local hCR, snapCR = Rules.snapHeading(31, 29, snapList, 0)
check("snapHeading aligns to CurveRight exit", hCR == 90 and snapCR)
local hCL, snapCL = Rules.snapHeading(41, 39, snapList, 180)
check("snapHeading aligns to CurveLeft exit", hCL == 0 and snapCL)
local snapStations = {
	{ anchorX = 60, anchorZ = 60, heading = 90, kind = "SmallHalt" },
	{ anchorX = 80, anchorZ = 80, heading = 0, kind = "Terminal" },
}
local hStnIn, snapStnIn = Rules.snapHeading(59, 60, {}, 0, snapStations)
check("snapHeading aligns to station entry approach", hStnIn == 90 and snapStnIn)
local hStnOut, snapStnOut = Rules.snapHeading(74, 60, {}, 0, snapStations)
check("snapHeading aligns to SmallHalt exit approach", hStnOut == 90 and snapStnOut)
local hTermBack, snapTermBack = Rules.snapHeading(80, 66, {}, 180, snapStations)
check("Terminal does not expose rear exit snap", hTermBack == 180 and not snapTermBack)
local hNone, snapNone = Rules.snapHeading(50, 50, snapList, 270, snapStations)
check("snapHeading falls back when unaligned", hNone == 270 and not snapNone)

-- Elevation ramp slope detection
local rampExisting = {
	{ x = 10, z = 10, heading = 0, shape = "Straight", elevation = 0 },
	{ x = 10, z = 8, heading = 0, shape = "Straight", elevation = 1 },
	{ x = 20, z = 20, heading = 0, shape = "Straight", elevation = 1 },
	{ x = 20, z = 18, heading = 0, shape = "Straight", elevation = 0 },
}
check(
	"rampSlopeForSegment detects upward ramp (0 -> 1)",
	Rules.rampSlopeForSegment({ x = 10, z = 9, heading = 0, shape = "Straight", elevation = 1 }, rampExisting) == 1
)
check(
	"rampSlopeForSegment detects downward ramp (1 -> 0)",
	Rules.rampSlopeForSegment({ x = 20, z = 19, heading = 0, shape = "Straight", elevation = 1 }, rampExisting) == -1
)
check(
	"rampSlopeForSegment returns 0 for ground or curved segments",
	Rules.rampSlopeForSegment({ x = 10, z = 9, heading = 0, shape = "Straight", elevation = 0 }, rampExisting) == 0
		and Rules.rampSlopeForSegment(
				{ x = 10, z = 9, heading = 0, shape = "CurveRight", elevation = 1 },
				rampExisting
			)
			== 0
)

-- Auto level-crossing resolution over roads
local shClear, okClearRoad, _ = Rules.resolveShapeForRoad("CurveLeft", false, false)
check("no road keeps original shape", shClear == "CurveLeft" and okClearRoad)
local shCross, okCross, errCross = Rules.resolveShapeForRoad("Straight", true, false)
check(
	"perpendicular road promotes Straight to LevelCrossing",
	shCross == "LevelCrossing" and okCross and errCross == nil
)
local _, okPar, errPar = Rules.resolveShapeForRoad("Straight", true, true)
check("parallel road rejects Straight track", not okPar and errPar ~= nil)
local _, okCurveRoad, errCurveRoad = Rules.resolveShapeForRoad("CurveRight", true, false)
check("curve over road rejected", not okCurveRoad and errCurveRoad ~= nil)

-- Shared placement anchor and station pivot alignment across all 4 headings
for _, h in { 0, 90, 180, 270 } do
	local sx, sz, sy = Rules.placementAnchor(20, 30, h, "Segment")
	check("segment placementAnchor preserves cell & 0.15 elevation at " .. h, sx == 20 and sz == 30 and sy == 0.15)
	local fx, fz = Rules.headingVector(h)
	local stx, stz, sty = Rules.placementAnchor(20, 30, h, "Station")
	check(
		"station placementAnchor advances 6.5 cells along heading " .. h,
		stx == 20 + fx * 6.5 and stz == 30 + fz * 6.5 and sty == 0.15
	)
end
local oxHalt, oyHalt, ozHalt = Rules.stationPivotOffset("SmallHalt")
check("SmallHalt pivot offset centered on trackbed", oxHalt == 0 and oyHalt == 0.15 and ozHalt == 0)
local oxThru, _, _ = Rules.stationPivotOffset("ThroughStation")
check("ThroughStation pivot offset compensates West platform", oxThru == -10)
local oxTerm, _, ozTerm = Rules.stationPivotOffset("Terminal")
check("Terminal pivot offset compensates concourse Z", oxTerm == 0 and ozTerm == -22)

-- Elevation, slope, and elevated road-overpass rules
check(
	"isValidElevation accepts 0, 1, 2 and rejects -1/3/1.5",
	Rules.isValidElevation(0)
		and Rules.isValidElevation(2)
		and not Rules.isValidElevation(-1)
		and not Rules.isValidElevation(3)
		and not Rules.isValidElevation(1.5)
)
check(
	"elevationHeight returns 0, 12, 24",
	Rules.elevationHeight(0) == 0 and Rules.elevationHeight(1) == 12 and Rules.elevationHeight(2) == 24
)
check(
	"isSlopeValid allows delta 0/1 and rejects jump 0->2",
	Rules.isSlopeValid(0, 1) and Rules.isSlopeValid(1, 2) and not Rules.isSlopeValid(0, 2)
)
check(
	"allowsRoadOverpass true only for elevation >= 1",
	not Rules.allowsRoadOverpass(0) and Rules.allowsRoadOverpass(1) and Rules.allowsRoadOverpass(2)
)
local shOver, okOver, errOver = Rules.resolveShapeForRoad("Straight", true, true, 1)
check(
	"elevated Straight passes over road without LevelCrossing conversion",
	shOver == "Straight" and okOver and errOver == nil
)
local _, _, ey1 = Rules.placementAnchor(20, 30, 0, "Segment", 1)
local _, _, ey2 = Rules.placementAnchor(20, 30, 0, "Segment", 2)
check("elevated placementAnchor raises Y by 12 and 24 studs", ey1 == 12.15 and ey2 == 24.15)

print(string.format("RailPlacementRules: %d checks passed", checks))
