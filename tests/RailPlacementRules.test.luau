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
	"elevationHeight returns 0, 18, 36",
	Rules.elevationHeight(0) == 0 and Rules.elevationHeight(1) == 18 and Rules.elevationHeight(2) == 36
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
check("elevated placementAnchor raises Y by 18 and 36 studs", ey1 == 18.15 and ey2 == 36.15)

-- Magnetic track/station snapping, open endpoints, and train spawn centerline alignment
local sampleSegs = {
	{ x = 30, z = 20, heading = 90, shape = "Straight", elevation = 0 },
	{ x = 31, z = 20, heading = 90, shape = "CurveRight", elevation = 0 },
}
local sampleStns = {
	{ anchorX = 10, anchorZ = 20, heading = 90, kind = "SmallHalt" },
	{ anchorX = 50, anchorZ = 50, heading = 0, kind = "Terminal" },
}
local ports = Rules.collectOpenEndpoints(sampleSegs, sampleStns)
local hasSegExit, hasCurveExit, hasHaltEntry, hasHaltExit, hasTermExit = false, false, false, false, false
for _, p in ports do
	if p.x == 29 and p.z == 20 and p.heading == 90 and not p.isStationPort then
		hasSegExit = true
	elseif p.x == 32 and p.z == 21 and p.heading == 180 and not p.isStationPort then
		hasCurveExit = true
	elseif p.x == 9 and p.z == 20 and p.heading == 90 and p.isStationPort then
		hasHaltEntry = true
	elseif p.x == 24 and p.z == 20 and p.heading == 90 and p.isStationPort then
		hasHaltExit = true
	elseif p.x == 50 and p.z == 36 and p.heading == 0 and p.isStationPort then
		hasTermExit = true
	end
end
check(
	"collectOpenEndpoints emits open track/curve/station ports and excludes Terminal rear",
	hasSegExit and hasCurveExit and hasHaltEntry and hasHaltExit and not hasTermExit
)

local okPlatformClick, spX, spZ, spH, spE, spIsStn = Rules.snapTrainSpawnTarget(16, 18, sampleSegs, sampleStns, false)
check(
	"snapTrainSpawnTarget projects platform-side click onto SmallHalt track centerline",
	okPlatformClick and spX == 16 and spZ == 20 and spH == 90 and spE == 0 and spIsStn
)
local okFlip, spFlipX, spFlipZ, spFlipH = Rules.snapTrainSpawnTarget(30, 22, sampleSegs, sampleStns, true)
check(
	"snapTrainSpawnTarget snaps within 3 cells of track and supports 180-deg flip",
	okFlip and spFlipX == 30 and spFlipZ == 20 and spFlipH == 270
)
local okCurveBody, spCurX, spCurZ, spCurH = Rules.snapTrainSpawnTarget(32, 20, sampleSegs, sampleStns, false)
check(
	"snapTrainSpawnTarget resolves CurveRight 2nd body cell cleanly",
	okCurveBody and spCurX == 31 and spCurZ == 20 and spCurH == 90
)
local magX, magZ, magH, didMag =
	Rules.snapPlacementTarget("Segment", "Straight", 25, 21, sampleSegs, sampleStns, 0, false)
check(
	"snapPlacementTarget magnetically pulls nearby Straight track onto SmallHalt exit port",
	didMag and magX == 24 and magZ == 20 and magH == 90
)
local stnSnapX, stnSnapZ, stnSnapH, didStnSnap = Rules.snapPlacementTarget(
	"Station",
	"SmallHalt",
	30,
	21,
	{ { x = 30, z = 20, heading = 90, shape = "Straight", elevation = 0 } },
	nil,
	0,
	false
)
check(
	"snapPlacementTarget snaps SmallHalt entry/alignment onto nearby straight track end",
	didStnSnap and (stnSnapX == 31 or stnSnapX == 29) and stnSnapZ == 20 and stnSnapH == 90
)

-- R3: planTrackChain & parallelOffset
local axisChain = Rules.planTrackChain(10, 20, 15, 20, 90)
check(
	"planTrackChain returns straight chain for axis-aligned drag",
	#axisChain == 6 and axisChain[1].x == 10 and axisChain[6].x == 15 and axisChain[1].shape == "Straight"
)

local lChain = Rules.planTrackChain(10, 20, 15, 24, 90)
local curveCount = 0
local lConnected = #lChain >= 3
for i, seg in lChain do
	if seg.shape == "CurveLeft" or seg.shape == "CurveRight" then
		curveCount += 1
	end
	if i < #lChain and not Rules.areConnected(seg, lChain[i + 1]) then
		lConnected = false
	end
end
check(
	"planTrackChain L-bend contains exactly one curve and connects continuously",
	curveCount == 1 and lConnected and lChain[#lChain].x == 15 and lChain[#lChain].z == 24
)

local cappedChain = Rules.planTrackChain(10, 20, 60, 40, 90)
check("planTrackChain enforces 24-segment cap", #cappedChain == 24 and Rules.MAX_CHAIN_SEGMENTS == 24)

local twinRight = Rules.parallelOffset(axisChain, 1)
check(
	"parallelOffset shifts straights 3 cells perpendicular preserving count and heading",
	#twinRight == #axisChain and twinRight[1].x == 10 and twinRight[1].z == 23 and twinRight[1].heading == 90
)

for _, heading in { 0, 90, 180, 270 } do
	for _, side in { -1, 1 } do
		local fx, fz = Rules.headingVector(heading)
		local rx, rz = Rules.rightVector(heading)
		local function bend(forward, across)
			return Rules.planTrackChain(
				25,
				25,
				25 + fx * forward + rx * across * side,
				25 + fz * forward + rz * across * side,
				heading
			)
		end
		local primary = bend(5, 4)
		for _, direction in { side, -side } do
			local twin = Rules.parallelOffset(primary, direction)
			local count = #primary - direction * side * 6
			check("both tangent lengths adjusted", #twin == count and #primary + count <= 24)
			check("start aligned", twin[1].x == 25 + rx * direction * 3 and twin[1].z == 25 + rz * direction * 3)
			local endX, endZ = Rules.rightVector(primary[#primary].heading)
			check(
				"end aligned",
				twin[count].x == primary[#primary].x + endX * direction * 3
					and twin[count].z == primary[#primary].z + endZ * direction * 3
			)
			for i = 2, count do
				check("twin connected", Rules.areConnected(twin[i - 1], twin[i]))
			end
		end
		check("short inner leg falls back to outer", #Rules.parallelOffset(bend(2, 3), side) == 11)
		check("no truncated twin if neither fits", #Rules.parallelOffset(bend(2, 10), side) == 0)
	end
end

check("DOUBLE_TRACK_SPACING_CELLS equals 3", Rules.DOUBLE_TRACK_SPACING_CELLS == 3)

local termStations = { { anchorX = 10, anchorZ = 20, heading = 90, kind = "Terminal" } }
check(
	"isStationCenterlineCell excludes Terminal concourse cells (fwd 12..13) while keeping fwd 11",
	Rules.isStationCenterlineCell(21, 20, 90, termStations) == termStations[1]
		and Rules.isStationCenterlineCell(22, 20, 90, termStations) == nil
		and Rules.isStationCenterlineCell(23, 20, 90, termStations) == nil
)

local crossShape, crossOk, crossErr = Rules.resolveShapeForRoad("Straight", true, false, 0, true)
local normalCross, normalCrossOk = Rules.resolveShapeForRoad("Straight", true, false, 0, false)
check(
	"resolveShapeForRoad rejects ground level crossing on road intersection",
	not crossOk
		and crossShape == "Straight"
		and type(crossErr) == "string"
		and string.find(crossErr, "intersection") ~= nil
		and normalCrossOk
		and normalCross == "LevelCrossing"
)

local elevSegs = { { x = 10, z = 20, heading = 0, shape = "Straight", elevation = 2 } }
local hSkip, snappedSkip = Rules.snapHeading(10, 19, elevSegs, 90, nil, 0)
local hMatch, snappedMatch = Rules.snapHeading(10, 19, elevSegs, 90, nil, 1)
check(
	"snapHeading skips segments with invalid slope delta and snaps within +/-1 elevation",
	not snappedSkip and hSkip == 90 and snappedMatch and hMatch == 0
)

check("demolishRefund guards non-string inputs", Rules.demolishRefund(nil :: any) == 0)

print(string.format("RailPlacementRules: %d checks passed", checks))
