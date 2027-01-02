-- Pure unit tests for RailGraphRules: BFS pathfinding, polyline arc-length
-- sampling, and bogie-chord articulation through curves.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Graph = luau.load(fs.readFile("src/shared/RailGraphRules.luau"), { debugName = "RailGraphRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function near(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- Connected straight + 90-degree curve chain
local segments = {
	{ x = 10, z = 10, heading = 0, shape = "Straight" },
	{ x = 10, z = 9, heading = 0, shape = "CurveRight" },
	{ x = 11, z = 8, heading = 90, shape = "Straight" },
	{ x = 12, z = 8, heading = 90, shape = "Straight" },
}
local path = Graph.findSegmentPath(segments, 10, 10, 12, 8)
check("finds shortest connected path across straight + curve", path ~= nil and #path == 4)
check("returns nil on disconnected track", Graph.findSegmentPath(segments, 10, 10, 80, 80) == nil)
check("returns nil on empty track list", Graph.findSegmentPath({}, 10, 10, 12, 8) == nil)
check(
	"rejects stations farther than maxAttachDist (3 cells) from tracks",
	Graph.findSegmentPath(segments, 10, 15, 12, 8) == nil
)

-- Segment arc polyline generation (straight & curves)
local straightArc = Graph.segmentArcPoints({ x = 10, z = 10, heading = 0, shape = "Straight" }, 16, 0, 0)
check(
	"straight segmentArcPoints returns 3 centerline points across cell",
	#straightArc == 3
		and near(straightArc[1].x, 168, 1e-4)
		and near(straightArc[1].z, 176, 1e-4)
		and near(straightArc[3].z, 160, 1e-4)
)
local curveRightArc = Graph.segmentArcPoints({ x = 10, z = 10, heading = 0, shape = "CurveRight" }, 16, 0, 0)
check(
	"CurveRight segmentArcPoints returns 12 points ending on +X,+Z exit edge",
	#curveRightArc == 12 and near(curveRightArc[12].x, 176, 1e-4) and near(curveRightArc[12].z, 152, 1e-4)
)
local curveLeftArc = Graph.segmentArcPoints({ x = 10, z = 10, heading = 0, shape = "CurveLeft" }, 16, 0, 0)
check(
	"CurveLeft segmentArcPoints returns 12 points ending on -X,-Z exit edge",
	#curveLeftArc == 12 and near(curveLeftArc[12].x, 160, 1e-4) and near(curveLeftArc[12].z, 152, 1e-4)
)

-- Polyline arc-length & sampling across a 90-degree bend
local poly = Graph.buildPolyline({
	{ x = 0, z = 0 },
	{ x = 0, z = 0 }, -- duplicate point should deduplicate
	{ x = 0, z = -100 },
	{ x = 100, z = -100 },
})
check("polyline deduplicates and computes total length 200", #poly.points == 3 and near(poly.length, 200, 1e-4))

local sx, sz, sdx, sdz = Graph.samplePolyline(poly, 0)
check(
	"start sample matches origin and unit -Z tangent",
	near(sx, 0, 1e-4) and near(sz, 0, 1e-4) and near(sdx, 0, 1e-4) and near(sdz, -1, 1e-4)
)

local mx, mz, mdx, mdz = Graph.samplePolyline(poly, 150)
check(
	"second leg sample sits at (50, -100) facing +X",
	near(mx, 50, 1e-4) and near(mz, -100, 1e-4) and near(mdx, 1, 1e-4) and near(mdz, 0, 1e-4)
)

-- Bogie chord articulation through the 90-degree corner at distance 100
local bx, bz, bdx, bdz = Graph.sampleBogieChord(poly, 100, 6)
local mag = math.sqrt(bdx * bdx + bdz * bdz)
check("bogie chord stays finite and unit-length across curve", near(mag, 1, 1e-4) and bx > 0 and bz < -90)

-- Curve banking, curvature speed limits, and elevation grade sampling
local kapStr, bankStr, limStr = Graph.sampleCurvatureAndBank(poly, 40)
local kapCrv, bankCrv, limCrv = Graph.sampleCurvatureAndBank(poly, 100)
check(
	"straight has zero bank and 16 speed limit; curve banks up to 5 deg with 11 limit",
	near(kapStr, 0, 1e-4)
		and near(bankStr, 0, 1e-4)
		and limStr == 16
		and math.abs(kapCrv) > 0.02
		and math.abs(bankCrv) <= math.rad(5) + 1e-6
		and limCrv == 11
)
local slopePoly = Graph.buildPolyline({
	{ x = 0, z = 0, y = 0 },
	{ x = 0, z = -32, y = 12 },
})
local yMid, gradeMid = Graph.sampleGrade(slopePoly, 16)
check("sampleGrade interpolates elevation and positive uphill slope", near(yMid, 6, 0.5) and gradeMid > 0.2)

-- Multi-cell straight polyline collapses boundary vertices, stays upright with zero lateral drift & constant spacing
local multiStraight = {
	{ x = 5, z = 10, heading = 0, shape = "Straight" },
	{ x = 5, z = 9, heading = 0, shape = "Straight" },
	{ x = 5, z = 8, heading = 0, shape = "Straight" },
	{ x = 5, z = 7, heading = 0, shape = "Straight" },
	{ x = 5, z = 6, heading = 0, shape = "Straight" },
}
local reversedChain = {
	{ x = 5, z = 6, heading = 0, shape = "Straight" },
	{ x = 5, z = 7, heading = 0, shape = "Straight" },
	{ x = 5, z = 8, heading = 0, shape = "Straight" },
	{ x = 5, z = 9, heading = 0, shape = "Straight" },
	{ x = 5, z = 10, heading = 0, shape = "Straight" },
}
local straightPoly = Graph.buildPolyline(Graph.chainPoints(multiStraight, 16, 0, 0))
local revPoly = Graph.buildPolyline(Graph.chainPoints(reversedChain, 16, 0, 0))
check(
	"multi-cell straight polyline collapses collinear vertices and eliminates sawtooth length",
	#straightPoly.points == 2
		and near(straightPoly.length, 80, 1e-4)
		and #revPoly.points == 2
		and near(revPoly.length, 80, 1e-4)
)
local straightClean = true
for d = 34, 74, 2 do
	local sx1, _, _, sdz1 = Graph.sampleBogieChord(straightPoly, d, 6)
	local sx2, _, _, sdz2 = Graph.sampleBogieChord(straightPoly, d - 28, 7.5)
	local k, b = Graph.sampleCurvatureAndBank(straightPoly, d)
	if
		math.abs(sx1 - sx2) > 1e-4
		or math.abs(sdz1 + 1) > 1e-4
		or math.abs(sdz2 + 1) > 1e-4
		or math.abs(k) > 1e-5
		or math.abs(b) > 1e-5
	then
		straightClean = false
		break
	end
end
check("straight 5-cell run has zero lateral offset, zero bank/roll, and constant car alignment", straightClean)

-- Junction branch discovery & selection (Straight vs CurveRight/CurveLeft branch)
local juncSegs = {
	{ x = 5, z = 10, heading = 0, shape = "Straight" },
	{ x = 5, z = 9, heading = 0, shape = "Straight" },
	{ x = 6, z = 9, heading = 90, shape = "CurveRight" },
}
local junc = Graph.findJunctionBranches(juncSegs, juncSegs[1])
check(
	"findJunctionBranches locates both straight continuation and side branch",
	junc.straight ~= nil
		and junc.straight.x == 5
		and junc.straight.z == 9
		and junc.branch ~= nil
		and junc.branch.x == 6
		and junc.branch.z == 9
)
local pickedStr = Graph.chooseJunctionBranch(junc, false)
local pickedBr = Graph.chooseJunctionBranch(junc, true)
check(
	"chooseJunctionBranch selects Straight or Branch based on driver switch preference",
	pickedStr ~= nil and pickedStr.x == 5 and pickedBr ~= nil and pickedBr.x == 6
)

-- S-curve centerline accuracy (< 0.1 studs) & tangent continuity across 16-stud seams
local sChain = {
	{ x = 5, z = 10, heading = 0, shape = "Straight" },
	{ x = 5, z = 9, heading = 0, shape = "CurveRight" },
	{ x = 6, z = 8, heading = 90, shape = "Straight" },
	{ x = 7, z = 8, heading = 90, shape = "CurveLeft" },
}
local sPoly = Graph.buildPolyline(Graph.chainPoints(sChain, 16, 0, 0))
local maxCenterlineErr = 0
local minStepDot = 1
local prevTx: number?, prevTz: number? = nil, nil
local d = 0
while d <= sPoly.length do
	local px, pz, tx, tz = Graph.samplePolyline(sPoly, d)
	local err: number
	if px <= 88 + 1e-3 and pz >= 144 - 1e-3 then
		err = math.abs(px - 88)
	elseif px < 96 - 1e-4 then
		err = math.abs(math.sqrt((px - 96) ^ 2 + (pz - 144) ^ 2) - 8)
	elseif px <= 128 + 1e-3 and pz >= 136 - 1e-3 then
		err = math.abs(pz - 136)
	else
		err = math.abs(math.sqrt((px - 128) ^ 2 + (pz - 128) ^ 2) - 8)
	end
	if err > maxCenterlineErr then
		maxCenterlineErr = err
	end
	if prevTx and prevTz then
		local dot = prevTx * tx + prevTz * tz
		if dot < minStepDot then
			minStepDot = dot
		end
	end
	prevTx, prevTz = tx, tz
	d += 0.5
end
check(
	"Straight->CurveRight->Straight->CurveLeft stays within 0.1 studs of true centerline with smooth tangents",
	maxCenterlineErr <= 0.1 and minStepDot > 0.96
)

local seam = Graph.buildPolyline({ { x = 0, z = 0 }, { x = 0.0003, z = 0.0004 }, { x = 0.0009, z = 0.0009 } })
check("seam tolerance uses distance in studs", #seam.points == 2)

local elbow = Graph.buildPolyline({ { x = 0, z = 0 }, { x = 0, z = 100 }, { x = 100, z = 100 } })
check("spawn click projects onto the selected route leg", Graph.closestDistance(elbow, 42, 99) == 142)
check("spawn click beyond the buffer stays on track", Graph.closestDistance(elbow, 105, 100) == 200)

local stnPts = Graph.stationCenterlinePoints(10, 10, 0, 10, 16, 0, 0)
check(
	"stationCenterlinePoints spans full 160-stud station centerline",
	near(stnPts[1].x, 168, 1e-4) and near(stnPts[1].z, 176, 1e-4) and near(stnPts[2].z, 16, 1e-4)
)

-- Opposing-heading curve-to-straight joins, track extension past stations, and Terminal buffer stop
local curveR = { x = 20, z = 10, heading = 0, shape = "CurveRight" }
local stnOppR = { x = 21, z = 9, heading = 270, shape = "Straight" }
local curveL = { x = 20, z = 10, heading = 0, shape = "CurveLeft" }
local stnOppL = { x = 19, z = 9, heading = 90, shape = "Straight" }
check(
	"areSegmentsConnected links opposing-heading CurveRight and CurveLeft to straight/station tracks",
	Graph.areSegmentsConnected(curveR, stnOppR) and Graph.areSegmentsConnected(curveL, stnOppL)
)

local extStations = {
	{ anchorX = 10, anchorZ = 20, heading = 90, kind = "SmallHalt" },
	{ anchorX = 30, anchorZ = 20, heading = 90, kind = "SmallHalt" },
	{ anchorX = 50, anchorZ = 20, heading = 90, kind = "Terminal" },
}
local extTracks = {}
for x = 24, 29 do
	table.insert(extTracks, { x = x, z = 20, heading = 90, shape = "Straight" })
end
for x = 44, 49 do
	table.insert(extTracks, { x = x, z = 20, heading = 90, shape = "Straight" })
end
local augExt = Graph.augmentWithStations(extTracks, extStations)
local twoStnPath = Graph.findSegmentPath(augExt, 16, 20, 36, 20, 4)
assert(twoStnPath ~= nil, "expected path between station 1 and station 2")
local extendedPath = Graph.extendPathThroughStation(twoStnPath, extStations[1], true)
extendedPath = Graph.extendPathThroughStation(extendedPath, extStations[2], false)
extendedPath = Graph.extendPathAlongConnectedTrack(extendedPath, augExt, true, extStations)
extendedPath = Graph.extendPathAlongConnectedTrack(extendedPath, augExt, false, extStations)
local maxExtendedX = -math.huge
for _, seg in extendedPath do
	if seg.x > maxExtendedX then
		maxExtendedX = seg.x
	end
end
check(
	"extendPathAlongConnectedTrack continues past SmallHalt 2 onto connected track and stops before Terminal concourse",
	maxExtendedX == 57
)

local chainSegs = {}
for x = 24, 29 do
	table.insert(chainSegs, { x = x, z = 20, heading = 90, shape = "Straight" })
end
table.insert(chainSegs, { x = 44, z = 20, heading = 90, shape = "CurveRight" })
table.insert(chainSegs, { x = 45, z = 21, heading = 180, shape = "Straight" })
table.insert(chainSegs, { x = 45, z = 22, heading = 180, shape = "Straight" })
local augChain = Graph.augmentWithStations(chainSegs, { extStations[1], extStations[2] })
local traced = Graph.traceConnectedChain(
	{ x = 25, z = 20, heading = 90, shape = "Straight" },
	augChain,
	{ extStations[1], extStations[2] }
)
local hasStartStn, hasDownstreamCurveEnd = false, false
for _, seg in traced do
	if seg.x == 10 and seg.z == 20 then
		hasStartStn = true
	end
	if seg.x == 45 and seg.z == 22 then
		hasDownstreamCurveEnd = true
	end
end
check(
	"traceConnectedChain traces continuously through stations and downstream curves",
	hasStartStn and hasDownstreamCurveEnd
)

-- 200-segment straight + curve network exercises 3x3 spatial cell index in findSegmentPath
local largeSegs = {}
for x = 1, 100 do
	table.insert(largeSegs, { x = x, z = 10, heading = 90, shape = "Straight" })
end
table.insert(largeSegs, { x = 101, z = 10, heading = 90, shape = "CurveRight" })
for z = 11, 109 do
	table.insert(largeSegs, { x = 102, z = z, heading = 180, shape = "Straight" })
end
local largePath = Graph.findSegmentPath(largeSegs, 1, 10, 102, 109, 1)
check(
	"findSegmentPath finds exact 200-segment path via spatial cell index",
	largePath ~= nil
		and #largePath == 200
		and largePath[1].x == 1
		and largePath[1].z == 10
		and largePath[200].x == 102
		and largePath[200].z == 109
)
local tracedLarge = Graph.traceConnectedChain(largeSegs[50], largeSegs)
local tFirst, tLast = tracedLarge[1], tracedLarge[#tracedLarge]
local endsMatch = (tFirst.x == 1 and tFirst.z == 10 and tLast.x == 102 and tLast.z == 109)
	or (tFirst.x == 102 and tFirst.z == 109 and tLast.x == 1 and tLast.z == 10)
check("traceConnectedChain traces full 200-segment chain via spatial cell lookup", #tracedLarge == 200 and endsMatch)

print(string.format("RailGraphRules: %d checks passed", checks))
