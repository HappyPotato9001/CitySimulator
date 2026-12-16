--!strict
--[[
	Pure track-graph BFS pathfinding, arc-length polyline sampling, and
	bogie-chord articulation math. Zero Roblox APIs or external requires so
	luau-analyze and Lune can run directly.
]]

local RailGraphRules = {}

export type SegmentRef = {
	x: number,
	z: number,
	heading: number,
	shape: string,
	elevation: number?,
}

export type StationRef = {
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string?,
}

export type Point2D = { x: number, z: number, y: number? }

export type Polyline = {
	points: { Point2D },
	cumLen: { number },
	length: number,
}

export type JunctionBranches = {
	straight: SegmentRef?,
	branch: SegmentRef?,
}

local function headingVector(heading: number): (number, number)
	if heading == 0 then
		return 0, -1
	elseif heading == 90 then
		return 1, 0
	elseif heading == 180 then
		return 0, 1
	elseif heading == 270 then
		return -1, 0
	end
	return 0, -1
end

local function nextCell(x: number, z: number, heading: number, shape: string): (number, number, number)
	local fx, fz = headingVector(heading)
	local rx, rz = -fz, fx
	if shape == "CurveRight" then
		return x + fx + rx, z + fz + rz, (heading + 90) % 360
	elseif shape == "CurveLeft" then
		return x + fx - rx, z + fz - rz, (heading + 270) % 360
	end
	return x + fx, z + fz, heading
end

local function isStraightLike(shape: string): boolean
	return shape == "Straight" or shape == "LevelCrossing"
end

local function areConnected(segA: SegmentRef, segB: SegmentRef): boolean
	local ax, az, ah = nextCell(segA.x, segA.z, segA.heading, segA.shape)
	if ax == segB.x and az == segB.z and ah == segB.heading then
		return true
	end
	local bx, bz, bh = nextCell(segB.x, segB.z, segB.heading, segB.shape)
	if bx == segA.x and bz == segA.z and bh == segA.heading then
		return true
	end
	-- Allow bidirectional connection between opposing Straight/LevelCrossing tracks along the same axis.
	if isStraightLike(segA.shape) and isStraightLike(segB.shape) and math.abs(segA.heading - segB.heading) == 180 then
		if ax == segB.x and az == segB.z then
			return true
		end
		local fax, faz = headingVector(segA.heading)
		if segA.x - fax == segB.x and segA.z - faz == segB.z then
			return true
		end
	end
	return false
end

function RailGraphRules.stationThroughSegments(stations: { StationRef }): { SegmentRef }
	local out: { SegmentRef } = {}
	for _, stn in stations do
		local fx, fz = headingVector(stn.heading)
		local maxFwd = if stn.kind == "Terminal" then 11 else 13
		for fwd = 0, maxFwd do
			table.insert(out, {
				x = stn.anchorX + fx * fwd,
				z = stn.anchorZ + fz * fwd,
				heading = stn.heading,
				shape = "Straight",
				elevation = 0,
			})
		end
	end
	return out
end

function RailGraphRules.augmentWithStations(segments: { SegmentRef }, stations: { StationRef }): { SegmentRef }
	local out: { SegmentRef } = {}
	local occupied: { [string]: boolean } = {}
	for _, seg in segments do
		table.insert(out, seg)
		occupied[seg.x .. "," .. seg.z] = true
	end
	for _, stnSeg in RailGraphRules.stationThroughSegments(stations) do
		local key = stnSeg.x .. "," .. stnSeg.z
		if not occupied[key] then
			occupied[key] = true
			table.insert(out, stnSeg)
		end
	end
	return out
end

local function nearestSegmentIndex(segments: { SegmentRef }, tx: number, tz: number, maxDist: number): number?
	local bestIdx: number? = nil
	local bestDist = maxDist + 1
	for i, seg in segments do
		local d = math.abs(seg.x - tx) + math.abs(seg.z - tz)
		if d <= maxDist and d < bestDist then
			bestDist = d
			bestIdx = i
		end
	end
	return bestIdx
end

function RailGraphRules.findJunctionBranches(segments: { SegmentRef }, seg: SegmentRef): JunctionBranches
	local fx, fz = headingVector(seg.heading)
	local nx = seg.x + fx
	local nz = seg.z + fz
	local rx, rz = -fz, fx
	local branches: JunctionBranches = { straight = nil, branch = nil }
	for _, cand in segments do
		if cand ~= seg then
			if cand.x == nx and cand.z == nz and (cand.shape == "Straight" or cand.shape == "LevelCrossing") then
				branches.straight = cand
			elseif
				(cand.x == nx and cand.z == nz and (cand.shape == "CurveLeft" or cand.shape == "CurveRight"))
				or (
					(cand.shape == "CurveLeft" or cand.shape == "CurveRight")
					and ((cand.x == nx + rx and cand.z == nz + rz) or (cand.x == nx - rx and cand.z == nz - rz))
				)
			then
				branches.branch = cand
			end
		end
	end
	return branches
end

function RailGraphRules.chooseJunctionBranch(branches: JunctionBranches, preferBranch: boolean): SegmentRef?
	if preferBranch and branches.branch then
		return branches.branch
	end
	return branches.straight or branches.branch
end

--- Shortest ordered segment path between station coordinates via undirected BFS.
function RailGraphRules.findSegmentPath(
	segments: { SegmentRef },
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	maxAttachDist: number?
): { SegmentRef }?
	if #segments == 0 then
		return nil
	end
	local limit = maxAttachDist or 3
	local startIdx = nearestSegmentIndex(segments, startX, startZ, limit)
	local endIdx = nearestSegmentIndex(segments, endX, endZ, limit)
	if not startIdx or not endIdx then
		return nil
	end
	if startIdx == endIdx then
		return { segments[startIdx] }
	end

	local visited: { [number]: boolean } = { [startIdx] = true }
	local parent: { [number]: number } = {}
	local queue: { number } = { startIdx }
	local head = 1
	local found = false

	while head <= #queue do
		local cur = queue[head]
		head += 1
		if cur == endIdx then
			found = true
			break
		end
		local segA = segments[cur]
		for nxt, segB in segments do
			if not visited[nxt] and areConnected(segA, segB) then
				visited[nxt] = true
				parent[nxt] = cur
				table.insert(queue, nxt)
			end
		end
	end

	if not found then
		return nil
	end

	local rev: { SegmentRef } = {}
	local cur: number? = endIdx
	while cur do
		table.insert(rev, segments[cur])
		cur = parent[cur]
	end
	local path: { SegmentRef } = {}
	for i = #rev, 1, -1 do
		table.insert(path, rev[i])
	end
	return path
end

function RailGraphRules.segmentArcPoints(
	seg: SegmentRef,
	gridSize: number,
	originX: number?,
	originZ: number?
): { Point2D }
	local half = gridSize * 0.5
	local cx = (seg.x + 0.5) * gridSize + (originX or 0)
	local cz = (seg.z + 0.5) * gridSize + (originZ or 0)
	local fx, fz = headingVector(seg.heading)
	local rx, rz = -fz, fx

	local y = (seg.elevation or 0) * 12
	local function toWorld(localRight: number, localFwd: number): Point2D
		return {
			x = cx + rx * localRight + fx * localFwd,
			z = cz + rz * localRight + fz * localFwd,
			y = y,
		}
	end

	if seg.shape == "CurveLeft" or seg.shape == "CurveRight" then
		local sign = if seg.shape == "CurveRight" then 1 else -1
		local pts: { Point2D } = {
			toWorld(0, -half),
			toWorld(0, half),
		}
		for stepIdx = 1, 10 do
			local a = (stepIdx / 10) * (math.pi * 0.5)
			table.insert(pts, toWorld(sign * half * (1 - math.cos(a)), half * (1 + math.sin(a))))
		end
		return pts
	end

	return {
		toWorld(0, -half),
		toWorld(0, 0),
		toWorld(0, half),
	}
end

function RailGraphRules.stationCenterlinePoints(
	anchorX: number,
	anchorZ: number,
	heading: number,
	lengthCells: number,
	gridSize: number,
	originX: number?,
	originZ: number?
): { Point2D }
	local fx, fz = headingVector(heading)
	local cells = math.max(1, lengthCells)
	local startX = (anchorX + 0.5) * gridSize + (originX or 0) - fx * (gridSize * 0.5)
	local startZ = (anchorZ + 0.5) * gridSize + (originZ or 0) - fz * (gridSize * 0.5)
	local endX = startX + fx * cells * gridSize
	local endZ = startZ + fz * cells * gridSize
	return {
		{ x = startX, z = startZ, y = 0 },
		{ x = endX, z = endZ, y = 0 },
	}
end

local function distSq2D(a: Point2D, b: Point2D): number
	local dx = a.x - b.x
	local dz = a.z - b.z
	return dx * dx + dz * dz
end

local function appendPointsOriented(dst: { Point2D }, pts: { Point2D }, rev: boolean)
	if rev then
		for i = #pts, 1, -1 do
			table.insert(dst, pts[i])
		end
	else
		for i = 1, #pts do
			table.insert(dst, pts[i])
		end
	end
end

function RailGraphRules.chainPoints(
	chain: { SegmentRef },
	gridSize: number,
	originX: number?,
	originZ: number?
): { Point2D }
	local out: { Point2D } = {}
	if #chain == 0 then
		return out
	end
	local segPtsList: { { Point2D } } = {}
	for i, seg in chain do
		segPtsList[i] = RailGraphRules.segmentArcPoints(seg, gridSize, originX, originZ)
	end
	if #segPtsList == 1 then
		appendPointsOriented(out, segPtsList[1], false)
		return out
	end
	local first = segPtsList[1]
	local second = segPtsList[2]
	if #first > 0 and #second > 0 then
		local dStart = math.min(distSq2D(first[1], second[1]), distSq2D(first[1], second[#second]))
		local dEnd = math.min(distSq2D(first[#first], second[1]), distSq2D(first[#first], second[#second]))
		appendPointsOriented(out, first, dStart < dEnd)
	end
	for i = 2, #segPtsList do
		local pts = segPtsList[i]
		if #pts > 0 then
			local prevPt = out[#out]
			local rev = distSq2D(pts[#pts], prevPt) < distSq2D(pts[1], prevPt)
			appendPointsOriented(out, pts, rev)
		end
	end
	return out
end

function RailGraphRules.buildPolyline(rawPoints: { Point2D }): Polyline
	local dedup: { Point2D } = {}
	for _, p in rawPoints do
		local prev = dedup[#dedup]
		local py = p.y or 0
		local prevY = if prev then (prev.y or 0) else 0
		if not prev or (p.x - prev.x) ^ 2 + (p.z - prev.z) ^ 2 + (py - prevY) ^ 2 >= 1e-6 then
			table.insert(dedup, { x = p.x, z = p.z, y = p.y })
		end
	end
	-- Collapse collinear intermediate points at matching elevation to avoid 16-stud boundary micro-kinks.
	local points: { Point2D } = {}
	for _, p in dedup do
		while #points >= 2 do
			local a = points[#points - 1]
			local b = points[#points]
			local ya = a.y or 0
			local yb = b.y or 0
			local yc = p.y or 0
			if math.abs(ya - yb) <= 1e-4 and math.abs(yb - yc) <= 1e-4 then
				local abx, abz = b.x - a.x, b.z - a.z
				local bcx, bcz = p.x - b.x, p.z - b.z
				local cross = math.abs(abx * bcz - abz * bcx)
				local dot = abx * bcx + abz * bcz
				local mag = math.sqrt(abx * abx + abz * abz) * math.sqrt(bcx * bcx + bcz * bcz)
				if mag > 1e-5 and cross <= mag * 1e-4 and dot > 0 then
					table.remove(points)
				else
					break
				end
			else
				break
			end
		end
		table.insert(points, p)
	end
	local cumLen: { number } = {}
	local total = 0
	for i = 1, #points do
		if i > 1 then
			local dx = points[i].x - points[i - 1].x
			local dz = points[i].z - points[i - 1].z
			total += math.sqrt(dx * dx + dz * dz)
		end
		cumLen[i] = total
	end
	return {
		points = points,
		cumLen = cumLen,
		length = total,
	}
end

-- Both position and elevation use the same interval at an exact seam.
function RailGraphRules.closestDistance(poly: Polyline, x: number, z: number): number
	local bestError, bestDistance = math.huge, 0
	for i = 2, #poly.points do
		local a, b = poly.points[i - 1], poly.points[i]
		local dx, dz = b.x - a.x, b.z - a.z
		local squared = dx * dx + dz * dz
		if squared > 0 then
			local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / squared, 0, 1)
			local err = (x - a.x - t * dx) ^ 2 + (z - a.z - t * dz) ^ 2
			if err < bestError then
				bestError = err
				bestDistance = poly.cumLen[i - 1] + t * math.sqrt(squared)
			end
		end
	end
	return bestDistance
end

local function segmentEndIndex(poly: Polyline, distance: number): number
	local first, last = 2, #poly.points
	while first < last do
		local mid = math.floor((first + last) / 2)
		if poly.cumLen[mid] < distance then
			first = mid + 1
		else
			last = mid
		end
	end
	return first
end

function RailGraphRules.samplePolyline(poly: Polyline, distance: number): (number, number, number, number)
	local pts = poly.points
	if #pts == 0 then
		return 0, 0, 0, -1
	end
	if #pts == 1 or poly.length <= 1e-5 then
		return pts[1].x, pts[1].z, 0, -1
	end

	local d = math.clamp(distance, 0, poly.length)
	local i = segmentEndIndex(poly, d)
	local segEnd = poly.cumLen[i]
	local segStart = poly.cumLen[i - 1]
	local segLen = segEnd - segStart
	local a = pts[i - 1]
	local b = pts[i]
	local dx = b.x - a.x
	local dz = b.z - a.z
	local mag = math.sqrt(dx * dx + dz * dz)
	local ux, uz = if mag > 1e-5 then dx / mag else 0, if mag > 1e-5 then dz / mag else -1
	local alpha = if segLen > 1e-5 then math.clamp((d - segStart) / segLen, 0, 1) else 0
	return a.x + dx * alpha, a.z + dz * alpha, ux, uz
end

function RailGraphRules.sampleBogieChord(
	poly: Polyline,
	centerDistance: number,
	halfWheelbase: number
): (number, number, number, number)
	local fx, fz, fdx, fdz = RailGraphRules.samplePolyline(poly, centerDistance + halfWheelbase)
	local rx, rz = RailGraphRules.samplePolyline(poly, centerDistance - halfWheelbase)
	local cdx = fx - rx
	local cdz = fz - rz
	local mag = math.sqrt(cdx * cdx + cdz * cdz)
	if mag > 1e-4 then
		return (fx + rx) * 0.5, (fz + rz) * 0.5, cdx / mag, cdz / mag
	end
	return fx, fz, fdx, fdz
end

function RailGraphRules.sampleCurvatureAndBank(
	poly: Polyline,
	distance: number,
	maxBankRad: number?
): (number, number, number)
	if #poly.points < 2 or poly.length <= 1e-5 then
		return 0, 0, 16
	end
	local d1 = math.max(0, distance - 4)
	local d2 = math.min(poly.length, distance + 4)
	local span = math.max(1, d2 - d1)
	local _, _, dx1, dz1 = RailGraphRules.samplePolyline(poly, d1)
	local _, _, dx2, dz2 = RailGraphRules.samplePolyline(poly, d2)
	local cross = dx1 * dz2 - dz1 * dx2
	local dot = dx1 * dx2 + dz1 * dz2
	local dTheta = math.atan2(cross, dot)
	local kappa = dTheta / span
	local maxBank = maxBankRad or math.rad(5)
	local bankRad = math.clamp(kappa / 0.08, -1, 1) * maxBank
	local speedLimit = if math.abs(kappa) > 0.02 then 11 else 16
	return kappa, bankRad, speedLimit
end

local function sampleYAt(poly: Polyline, distance: number): number
	local pts = poly.points
	if #pts == 0 then
		return 0
	end
	if #pts == 1 or poly.length <= 1e-5 then
		return pts[1].y or 0
	end
	local d = math.clamp(distance, 0, poly.length)
	local i = segmentEndIndex(poly, d)
	local segEnd = poly.cumLen[i]
	local segStart = poly.cumLen[i - 1]
	local segLen = segEnd - segStart
	local ya = pts[i - 1].y or 0
	local yb = pts[i].y or 0
	local alpha = if segLen > 1e-5 then math.clamp((d - segStart) / segLen, 0, 1) else 0
	return ya + (yb - ya) * alpha
end

function RailGraphRules.sampleGrade(poly: Polyline, distance: number): (number, number)
	if #poly.points < 2 or poly.length <= 1e-5 then
		return sampleYAt(poly, distance), 0
	end
	local d1 = math.max(0, distance - 4)
	local d2 = math.min(poly.length, distance + 4)
	local span = math.max(1, d2 - d1)
	local yCenter = sampleYAt(poly, distance)
	local yBack = sampleYAt(poly, d1)
	local yFwd = sampleYAt(poly, d2)
	local grade = math.clamp((yFwd - yBack) / span, -0.6, 0.6)
	return yCenter, grade
end

return RailGraphRules
