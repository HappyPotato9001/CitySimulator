--!strict
--[[
	Pure rail track and station footprint, connectivity, and cost/refund rules.
	Zero Roblox APIs so Lune can test everything headlessly.
]]

local RailPlacementRules = {}

export type Cell = { x: number, z: number }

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

export type OpenEndpoint = {
	x: number,
	z: number,
	heading: number,
	isStationPort: boolean,
}

RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH = 1 -- 3 cells (12 studs) wide
RailPlacementRules.DOUBLE_TRACK_SPACING_CELLS = RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH * 2 + 1
RailPlacementRules.SMALL_HALT_WIDTH = 5 -- 20 studs
RailPlacementRules.SMALL_HALT_LENGTH = 14 -- 56 studs
RailPlacementRules.REFUND_RATE = 0.25
RailPlacementRules.UNDO_SUPPORTED = false
RailPlacementRules.MAX_DRAG_SEGMENTS = 256
RailPlacementRules.MAX_CHAIN_SEGMENTS = 24
RailPlacementRules.ELEVATION_MIN = 0
RailPlacementRules.ELEVATION_MAX = 2
RailPlacementRules.ELEVATION_STEP_STUDS = 18

-- Pilot defaults to zero cost and zero upkeep until approved.
RailPlacementRules.COSTS = {
	Straight = 0,
	CurveLeft = 0,
	CurveRight = 0,
	LevelCrossing = 0,
	SmallHalt = 0,
	ThroughStation = 0,
	Terminal = 0,
	Depot = 0,
} :: { [string]: number }

RailPlacementRules.VALID_SHAPES = {
	Straight = true,
	CurveLeft = true,
	CurveRight = true,
	LevelCrossing = true,
}

RailPlacementRules.VALID_STATION_KINDS = {
	SmallHalt = true,
	ThroughStation = true,
	Terminal = true,
	Depot = true,
}

RailPlacementRules.VALID_HEADINGS = {
	[0] = true,
	[90] = true,
	[180] = true,
	[270] = true,
}

function RailPlacementRules.headingVector(heading: number): (number, number)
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

function RailPlacementRules.rightVector(heading: number): (number, number)
	local fx, fz = RailPlacementRules.headingVector(heading)
	return -fz, fx
end

function RailPlacementRules.headingsParallel(h1: number, h2: number): boolean
	return h1 == h2 or math.abs(h1 - h2) == 180
end

function RailPlacementRules.stationCenterlineCells(
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string?
): { Cell }
	local cells: { Cell } = {}
	local fx, fz = RailPlacementRules.headingVector(heading)
	local maxFwd = if kind == "Terminal"
		then RailPlacementRules.SMALL_HALT_LENGTH - 3
		else RailPlacementRules.SMALL_HALT_LENGTH - 1
	for fwd = 0, maxFwd do
		table.insert(cells, {
			x = anchorX + fx * fwd,
			z = anchorZ + fz * fwd,
		})
	end
	return cells
end

function RailPlacementRules.isStationCenterlineCell(
	x: number,
	z: number,
	heading: number,
	stations: { StationRef }?
): StationRef?
	if not stations then
		return nil
	end
	for _, stn in stations do
		if
			RailPlacementRules.VALID_HEADINGS[stn.heading] and RailPlacementRules.headingsParallel(heading, stn.heading)
		then
			local fx, fz = RailPlacementRules.headingVector(stn.heading)
			local maxFwd = if stn.kind == "Terminal"
				then RailPlacementRules.SMALL_HALT_LENGTH - 3
				else RailPlacementRules.SMALL_HALT_LENGTH - 1
			for fwd = 0, maxFwd do
				if stn.anchorX + fx * fwd == x and stn.anchorZ + fz * fwd == z then
					return stn
				end
			end
		end
	end
	return nil
end

function RailPlacementRules.canStationAbsorbSegment(
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string,
	seg: SegmentRef
): boolean
	if seg.shape ~= "Straight" or (seg.elevation or 0) ~= 0 then
		return false
	end
	if
		not RailPlacementRules.VALID_HEADINGS[heading] or not RailPlacementRules.headingsParallel(heading, seg.heading)
	then
		return false
	end
	local centerCells = RailPlacementRules.stationCenterlineCells(anchorX, anchorZ, heading, kind)
	for _, c in centerCells do
		if c.x == seg.x and c.z == seg.z then
			return true
		end
	end
	-- Also allow terminal concourse overlap on fwd = 0..13 for straight lines being upgraded to a terminal.
	if kind == "Terminal" then
		local fx, fz = RailPlacementRules.headingVector(heading)
		for fwd = 0, RailPlacementRules.SMALL_HALT_LENGTH - 1 do
			if anchorX + fx * fwd == seg.x and anchorZ + fz * fwd == seg.z then
				return true
			end
		end
	end
	return false
end

local function appendUnique(cells: { Cell }, seen: { [string]: boolean }, x: number, z: number)
	local key = x .. "," .. z
	if not seen[key] then
		seen[key] = true
		table.insert(cells, { x = x, z = z })
	end
end

function RailPlacementRules.segmentFootprint(x: number, z: number, heading: number, shape: string): { Cell }
	local cells: { Cell } = {}
	local seen: { [string]: boolean } = {}
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	local maxFwd = if shape == "CurveLeft" or shape == "CurveRight" then 1 else 0
	for fwd = 0, maxFwd do
		for lat = -RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH, RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH do
			appendUnique(cells, seen, x + fx * fwd + rx * lat, z + fz * fwd + rz * lat)
		end
	end
	return cells
end

function RailPlacementRules.stationFootprint(anchorX: number, anchorZ: number, heading: number, kind: string): { Cell }
	local cells: { Cell } = {}
	if not RailPlacementRules.VALID_STATION_KINDS[kind] then
		return cells
	end
	local seen: { [string]: boolean } = {}
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	local halfWidth = if kind == "ThroughStation"
			or kind == "Terminal"
			or kind == "Depot"
		then 3
		else math.floor(RailPlacementRules.SMALL_HALT_WIDTH / 2)
	for fwd = 0, RailPlacementRules.SMALL_HALT_LENGTH - 1 do
		for lat = -halfWidth, halfWidth do
			appendUnique(cells, seen, anchorX + fx * fwd + rx * lat, anchorZ + fz * fwd + rz * lat)
		end
	end
	return cells
end

function RailPlacementRules.inBounds(cells: { Cell }, mapCells: number): boolean
	if #cells == 0 then
		return false
	end
	for _, cell in cells do
		if cell.x < 0 or cell.x >= mapCells or cell.z < 0 or cell.z >= mapCells then
			return false
		end
	end
	return true
end

function RailPlacementRules.checkOverlap(cells: { Cell }, occupied: { [string]: any }): (boolean, string?)
	for _, cell in cells do
		local key = cell.x .. "," .. cell.z
		if occupied[key] then
			return false, key
		end
	end
	return true, nil
end

function RailPlacementRules.nextCell(x: number, z: number, heading: number, shape: string): (number, number, number)
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	if shape == "CurveRight" then
		return x + fx + rx, z + fz + rz, (heading + 90) % 360
	elseif shape == "CurveLeft" then
		return x + fx - rx, z + fz - rz, (heading + 270) % 360
	end
	return x + fx, z + fz, heading
end

function RailPlacementRules.areConnected(segA: SegmentRef, segB: SegmentRef): boolean
	local ax, az, ah = RailPlacementRules.nextCell(segA.x, segA.z, segA.heading, segA.shape)
	if ax == segB.x and az == segB.z and ah == segB.heading then
		return true
	end
	local bx, bz, bh = RailPlacementRules.nextCell(segB.x, segB.z, segB.heading, segB.shape)
	return bx == segA.x and bz == segA.z and bh == segA.heading
end

function RailPlacementRules.demolishRefund(kind: string): number
	if typeof(kind) ~= "string" then
		return 0
	end
	local cost = RailPlacementRules.COSTS[kind] or 0
	return math.floor(cost * RailPlacementRules.REFUND_RATE)
end

function RailPlacementRules.straightChain(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	maxLen: number?,
	fallbackHeading: number?
): ({ SegmentRef }, number)
	local dx = endX - startX
	local dz = endZ - startZ
	if dx == 0 and dz == 0 then
		local h = if RailPlacementRules.VALID_HEADINGS[fallbackHeading :: number] then fallbackHeading :: number else 0
		return { { x = startX, z = startZ, heading = h, shape = "Straight" } }, h
	end

	local heading: number
	local stepX: number
	local stepZ: number
	local steps: number
	if math.abs(dx) >= math.abs(dz) then
		stepX = if dx > 0 then 1 else -1
		stepZ = 0
		heading = if dx > 0 then 90 else 270
		steps = math.abs(dx)
	else
		stepX = 0
		stepZ = if dz > 0 then 1 else -1
		heading = if dz > 0 then 180 else 0
		steps = math.abs(dz)
	end

	local cap = math.max(1, maxLen or RailPlacementRules.MAX_DRAG_SEGMENTS)
	local count = math.clamp(steps + 1, 1, cap)
	local out: { SegmentRef } = {}
	for i = 0, count - 1 do
		table.insert(out, {
			x = startX + stepX * i,
			z = startZ + stepZ * i,
			heading = heading,
			shape = "Straight",
		})
	end
	return out, heading
end

function RailPlacementRules.snapHeading(
	x: number,
	z: number,
	existing: { SegmentRef },
	fallbackHeading: number,
	stations: { StationRef }?,
	elevation: number?
): (number, boolean)
	-- 1. Forward exit of an existing segment
	for _, seg in existing do
		if elevation ~= nil and not RailPlacementRules.isSlopeValid(elevation, seg.elevation) then
			continue
		end
		local nx, nz, nh = RailPlacementRules.nextCell(seg.x, seg.z, seg.heading, seg.shape)
		if nx == x and nz == z and RailPlacementRules.VALID_HEADINGS[nh] then
			return nh, true
		end
	end
	-- 2. Rear entry approach of an existing segment
	for _, seg in existing do
		if elevation ~= nil and not RailPlacementRules.isSlopeValid(elevation, seg.elevation) then
			continue
		end
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		if seg.x - fx == x and seg.z - fz == z and RailPlacementRules.VALID_HEADINGS[seg.heading] then
			return seg.heading, true
		end
	end
	-- 3. Station entry/exit approaches & aligned station centerline cells (stations sit at elevation 0)
	if stations and (elevation == nil or RailPlacementRules.isSlopeValid(elevation, 0)) then
		for _, stn in stations do
			if RailPlacementRules.VALID_HEADINGS[stn.heading] then
				local fx, fz = RailPlacementRules.headingVector(stn.heading)
				if stn.anchorX - fx == x and stn.anchorZ - fz == z then
					return stn.heading, true
				end
				if stn.kind ~= "Terminal" then
					local exitX = stn.anchorX + fx * RailPlacementRules.SMALL_HALT_LENGTH
					local exitZ = stn.anchorZ + fz * RailPlacementRules.SMALL_HALT_LENGTH
					if exitX == x and exitZ == z then
						return stn.heading, true
					end
				end
				for fwd = 0, RailPlacementRules.SMALL_HALT_LENGTH - 1 do
					if stn.anchorX + fx * fwd == x and stn.anchorZ + fz * fwd == z then
						if stn.kind ~= "Terminal" or fwd <= RailPlacementRules.SMALL_HALT_LENGTH - 3 then
							return stn.heading, true
						end
					end
				end
			end
		end
	end
	return fallbackHeading, false
end

function RailPlacementRules.rampSlopeForSegment(seg: SegmentRef, existing: { SegmentRef }): number
	local elev = seg.elevation or 0
	if seg.shape ~= "Straight" or elev < 1 then
		return 0
	end
	local lowIn = false
	local lowOut = false
	local outX, outZ, outH = RailPlacementRules.nextCell(seg.x, seg.z, seg.heading, seg.shape)
	for _, other in existing do
		local otherElev = other.elevation or 0
		if otherElev == elev - 1 then
			local nx, nz, nh = RailPlacementRules.nextCell(other.x, other.z, other.heading, other.shape)
			if nx == seg.x and nz == seg.z and nh == seg.heading then
				lowIn = true
			end
			if other.x == outX and other.z == outZ and other.heading == outH then
				lowOut = true
			end
		end
	end
	if lowIn and not lowOut then
		return 1
	elseif lowOut and not lowIn then
		return -1
	end
	return 0
end

function RailPlacementRules.isValidElevation(elevation: any): boolean
	return typeof(elevation) == "number"
		and elevation == elevation
		and elevation % 1 == 0
		and elevation >= RailPlacementRules.ELEVATION_MIN
		and elevation <= RailPlacementRules.ELEVATION_MAX
end

function RailPlacementRules.elevationHeight(elevation: number?): number
	return math.clamp(elevation or 0, RailPlacementRules.ELEVATION_MIN, RailPlacementRules.ELEVATION_MAX)
		* RailPlacementRules.ELEVATION_STEP_STUDS
end

function RailPlacementRules.isSlopeValid(elevA: number?, elevB: number?): boolean
	return math.abs((elevA or 0) - (elevB or 0)) <= 1
end

function RailPlacementRules.allowsRoadOverpass(elevation: number?): boolean
	return (elevation or 0) >= 1
end

function RailPlacementRules.resolveShapeForRoad(
	shape: string,
	hasRoad: boolean,
	roadIsParallel: boolean?,
	elevation: number?,
	roadIsIntersection: boolean?
): (string, boolean, string?)
	if not hasRoad then
		return shape, true, nil
	end
	if RailPlacementRules.allowsRoadOverpass(elevation) then
		return shape, true, nil
	end
	if shape ~= "Straight" then
		return shape, false, "Curves cannot cross roads"
	end
	if roadIsIntersection == true then
		return shape, false, "Cannot place level crossing on a road intersection"
	end
	if roadIsParallel == true then
		return "Straight", false, "Track cannot run parallel along a road"
	end
	return "LevelCrossing", true, nil
end

function RailPlacementRules.placementAnchor(
	anchorX: number,
	anchorZ: number,
	heading: number,
	action: string,
	elevation: number?
): (number, number, number)
	if action == "Station" then
		local fx, fz = RailPlacementRules.headingVector(heading)
		return anchorX + fx * 6.5, anchorZ + fz * 6.5, 0.15
	end
	return anchorX, anchorZ, 0.15 + RailPlacementRules.elevationHeight(elevation)
end

function RailPlacementRules.stationPivotOffset(kind: string?): (number, number, number)
	if kind == "ThroughStation" then
		return -10, 1, 0
	elseif kind == "Terminal" then
		return 0, 4, -22
	end
	return 0, 0.15, 0
end

function RailPlacementRules.collectOpenEndpoints(existing: { SegmentRef }, stations: { StationRef }?): { OpenEndpoint }
	local occupied: { [string]: boolean } = {}
	for _, seg in existing do
		occupied[seg.x .. "," .. seg.z] = true
		if seg.shape == "CurveLeft" or seg.shape == "CurveRight" then
			local fx, fz = RailPlacementRules.headingVector(seg.heading)
			occupied[(seg.x + fx) .. "," .. (seg.z + fz)] = true
		end
	end
	if stations then
		for _, stn in stations do
			if RailPlacementRules.VALID_HEADINGS[stn.heading] then
				local fx, fz = RailPlacementRules.headingVector(stn.heading)
				for fwd = 0, RailPlacementRules.SMALL_HALT_LENGTH - 1 do
					occupied[(stn.anchorX + fx * fwd) .. "," .. (stn.anchorZ + fz * fwd)] = true
				end
			end
		end
	end

	local endpoints: { OpenEndpoint } = {}
	local seen: { [string]: boolean } = {}
	local function pushPort(px: number, pz: number, heading: number, isStationPort: boolean)
		if not RailPlacementRules.VALID_HEADINGS[heading] then
			return
		end
		if occupied[px .. "," .. pz] then
			return
		end
		local key = string.format("%d,%d,%d", px, pz, heading)
		if seen[key] then
			return
		end
		seen[key] = true
		table.insert(endpoints, {
			x = px,
			z = pz,
			heading = heading,
			isStationPort = isStationPort,
		})
	end

	if stations then
		for _, stn in stations do
			if RailPlacementRules.VALID_HEADINGS[stn.heading] then
				local fx, fz = RailPlacementRules.headingVector(stn.heading)
				pushPort(stn.anchorX - fx, stn.anchorZ - fz, stn.heading, true)
				if stn.kind ~= "Terminal" then
					pushPort(
						stn.anchorX + fx * RailPlacementRules.SMALL_HALT_LENGTH,
						stn.anchorZ + fz * RailPlacementRules.SMALL_HALT_LENGTH,
						stn.heading,
						true
					)
				end
			end
		end
	end

	for _, seg in existing do
		if RailPlacementRules.VALID_HEADINGS[seg.heading] then
			local nx, nz, nh = RailPlacementRules.nextCell(seg.x, seg.z, seg.heading, seg.shape)
			pushPort(nx, nz, nh, false)
			local fx, fz = RailPlacementRules.headingVector(seg.heading)
			pushPort(seg.x - fx, seg.z - fz, seg.heading, false)
		end
	end

	return endpoints
end

function RailPlacementRules.snapTrainSpawnTarget(
	tx: number,
	tz: number,
	existing: { SegmentRef },
	stations: { StationRef }?,
	flipHeading: boolean?
): (boolean, number, number, number, number, boolean)
	local function applyFlip(h: number): number
		return if flipHeading then (h + 180) % 360 else h
	end

	if stations then
		for _, stn in stations do
			if RailPlacementRules.VALID_HEADINGS[stn.heading] then
				local kind = stn.kind or "SmallHalt"
				local inFootprint = false
				local fp = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, kind)
				for _, c in fp do
					if c.x == tx and c.z == tz then
						inFootprint = true
						break
					end
				end
				local fx, fz = RailPlacementRules.headingVector(stn.heading)
				local nearCenter = false
				if not inFootprint then
					for fwd = 0, RailPlacementRules.SMALL_HALT_LENGTH - 1 do
						local cx = stn.anchorX + fx * fwd
						local cz = stn.anchorZ + fz * fwd
						if math.abs(cx - tx) + math.abs(cz - tz) <= 2 then
							nearCenter = true
							break
						end
					end
				end
				if inFootprint or nearCenter then
					local proj = (tx - stn.anchorX) * fx + (tz - stn.anchorZ) * fz
					local maxFwd = if kind == "Terminal" then 9 else 11
					local clampedFwd = math.clamp(math.round(proj), 1, maxFwd)
					return true,
						stn.anchorX + fx * clampedFwd,
						stn.anchorZ + fz * clampedFwd,
						applyFlip(stn.heading),
						0,
						true
				end
			end
		end
	end

	local bestExact: SegmentRef? = nil
	local bestNear: SegmentRef? = nil
	local bestNearDist = math.huge
	for _, seg in existing do
		local d = math.abs(seg.x - tx) + math.abs(seg.z - tz)
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		local onCurve = (seg.shape == "CurveLeft" or seg.shape == "CurveRight")
			and tx == seg.x + fx
			and tz == seg.z + fz
		if d == 0 or onCurve then
			bestExact = seg
			break
		end
		if d <= 3 and d < bestNearDist then
			bestNearDist = d
			bestNear = seg
		end
	end
	local chosen = bestExact or bestNear
	if chosen then
		return true, chosen.x, chosen.z, applyFlip(chosen.heading), chosen.elevation or 0, false
	end
	return false, tx, tz, 0, 0, false
end

function RailPlacementRules.snapPlacementTarget(
	action: string,
	_kind: string,
	tx: number,
	tz: number,
	existing: { SegmentRef },
	stations: { StationRef }?,
	fallbackHeading: number,
	manualRotate: boolean?
): (number, number, number, boolean)
	if action == "Station" then
		local endpoints = RailPlacementRules.collectOpenEndpoints(existing, stations)
		local bestTrackPort: OpenEndpoint? = nil
		local bestTrackDist = math.huge
		local bestAnyPort: OpenEndpoint? = nil
		local bestAnyDist = math.huge
		for _, port in endpoints do
			local d = math.abs(port.x - tx) + math.abs(port.z - tz)
			if d <= 2 then
				if not port.isStationPort and d < bestTrackDist then
					bestTrackDist = d
					bestTrackPort = port
				end
				if d < bestAnyDist then
					bestAnyDist = d
					bestAnyPort = port
				end
			end
		end
		local chosenPort = bestTrackPort or bestAnyPort
		if chosenPort then
			local resolvedH = if manualRotate then fallbackHeading else chosenPort.heading
			return chosenPort.x, chosenPort.z, resolvedH, true
		end

		local bestSeg: SegmentRef? = nil
		local bestSegDist = math.huge
		for _, seg in existing do
			if
				(seg.elevation or 0) == 0
				and seg.shape == "Straight"
				and RailPlacementRules.VALID_HEADINGS[seg.heading]
			then
				local d = math.abs(seg.x - tx) + math.abs(seg.z - tz)
				if d <= 2 and d < bestSegDist then
					bestSegDist = d
					bestSeg = seg
				end
			end
		end
		if bestSeg then
			local opposite = (bestSeg.heading + 180) % 360
			local resolvedH = if manualRotate and fallbackHeading == opposite then opposite else bestSeg.heading
			local fx, fz = RailPlacementRules.headingVector(resolvedH)
			return bestSeg.x - fx * 6, bestSeg.z - fz * 6, resolvedH, true
		end
		return tx, tz, fallbackHeading, false
	elseif action == "Segment" then
		local snappedH, isExact = RailPlacementRules.snapHeading(tx, tz, existing, fallbackHeading, stations)
		if isExact then
			return tx, tz, if manualRotate then fallbackHeading else snappedH, true
		end
		local endpoints = RailPlacementRules.collectOpenEndpoints(existing, stations)
		local bestPort: OpenEndpoint? = nil
		local bestDist = math.huge
		for _, port in endpoints do
			local d = math.abs(port.x - tx) + math.abs(port.z - tz)
			if d <= 2 then
				if
					d < bestDist or (d == bestDist and bestPort and port.isStationPort and not bestPort.isStationPort)
				then
					bestDist = d
					bestPort = port
				end
			end
		end
		if bestPort then
			return bestPort.x, bestPort.z, if manualRotate then fallbackHeading else bestPort.heading, true
		end
	end
	return tx, tz, fallbackHeading, false
end

--[[ Plans a connected straight or L-bend chain capped at MAX_CHAIN_SEGMENTS (24). ]]
function RailPlacementRules.planTrackChain(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	startHeading: number,
	maxLen: number?
): { SegmentRef }
	local cap = math.clamp(
		math.floor(maxLen or RailPlacementRules.MAX_CHAIN_SEGMENTS),
		1,
		RailPlacementRules.MAX_CHAIN_SEGMENTS
	)
	local dx = endX - startX
	local dz = endZ - startZ
	if dx == 0 or dz == 0 then
		local straight = RailPlacementRules.straightChain(startX, startZ, endX, endZ, cap, startHeading)
		return straight
	end

	local h1: number
	if RailPlacementRules.VALID_HEADINGS[startHeading] then
		local fx0, fz0 = RailPlacementRules.headingVector(startHeading)
		if dx * fx0 + dz * fz0 > 0 then
			h1 = startHeading
		else
			h1 = if math.abs(dx) >= math.abs(dz) then (if dx > 0 then 90 else 270) else (if dz > 0 then 180 else 0)
		end
	else
		h1 = if math.abs(dx) >= math.abs(dz) then (if dx > 0 then 90 else 270) else (if dz > 0 then 180 else 0)
	end

	local fx, fz = RailPlacementRules.headingVector(h1)
	local rx, rz = RailPlacementRules.rightVector(h1)
	local fwdDist = dx * fx + dz * fz
	local latDist = dx * rx + dz * rz
	if fwdDist <= 0 or latDist == 0 then
		local fallback = RailPlacementRules.straightChain(startX, startZ, endX, endZ, cap, h1)
		return fallback
	end

	local out: { SegmentRef } = {}
	for k = 0, fwdDist - 2 do
		if #out >= cap then
			return out
		end
		table.insert(out, {
			x = startX + fx * k,
			z = startZ + fz * k,
			heading = h1,
			shape = "Straight",
		})
	end

	if #out >= cap then
		return out
	end
	local curveShape = if latDist > 0 then "CurveRight" else "CurveLeft"
	local curveX = startX + fx * (fwdDist - 1)
	local curveZ = startZ + fz * (fwdDist - 1)
	table.insert(out, {
		x = curveX,
		z = curveZ,
		heading = h1,
		shape = curveShape,
	})

	local nx, nz, nh = RailPlacementRules.nextCell(curveX, curveZ, h1, curveShape)
	local nfx, nfz = RailPlacementRules.headingVector(nh)
	for step = 0, math.abs(latDist) - 1 do
		if #out >= cap then
			break
		end
		table.insert(out, {
			x = nx + nfx * step,
			z = nz + nfz * step,
			heading = nh,
			shape = "Straight",
		})
	end
	return out
end

--[[ Offsets a segment chain laterally by 3 cells per corridor width for twin tracks. ]]
function RailPlacementRules.parallelOffset(segments: { SegmentRef }, side: number): { SegmentRef }
	local sign = if side < 0 then -1 else 1
	local width = RailPlacementRules.DOUBLE_TRACK_SPACING_CELLS
	local first, last = segments[1], segments[#segments]
	if not first or not last then
		return {}
	end
	local function offset(seg: SegmentRef, direction: number): (number, number)
		local rx, rz = RailPlacementRules.rightVector(seg.heading)
		return seg.x + rx * width * direction, seg.z + rz * width * direction
	end
	-- A planned L has one curve. Intersect the two offset tangents by
	-- replanning between their endpoints. Both legs grow or shrink by width.
	for i, seg in segments do
		if seg.shape ~= "CurveLeft" and seg.shape ~= "CurveRight" then
			continue
		end
		local bend = if seg.shape == "CurveRight" then 1 else -1
		for _, direction in { sign, -sign } do
			local delta = -direction * bend * width
			local count = #segments + 2 * delta
			if
				i + delta < 1
				or #segments - i + delta < 1
				or count + #segments > RailPlacementRules.MAX_CHAIN_SEGMENTS
			then
				continue
			end
			local sx, sz = offset(first, direction)
			local ex, ez = offset(last, direction)
			local twin = RailPlacementRules.planTrackChain(sx, sz, ex, ez, first.heading)
			if #twin == count and twin[i + delta].shape == seg.shape then
				for _, piece in twin do
					piece.elevation = first.elevation
				end
				return twin
			end
		end
		return {} -- Never commit a disconnected or truncated companion track.
	end
	local shifted: { SegmentRef } = {}
	for _, seg in segments do
		local x, z = offset(seg, sign)
		table.insert(shifted, {
			x = x,
			z = z,
			heading = seg.heading,
			shape = seg.shape,
			elevation = seg.elevation,
		})
	end
	return shifted
end

function RailPlacementRules.minimumCurveRadiusStuds(trainCategory: string?): number
	if trainCategory == "Shinkansen" then
		return 96
	elseif trainCategory == "LimitedExpress" then
		return 64
	end
	return 32
end

function RailPlacementRules.elevationHeightStuds(elevationLevel: number): number
	local e = if typeof(elevationLevel) == "number" and elevationLevel == elevationLevel
		then math.clamp(math.floor(elevationLevel), RailPlacementRules.ELEVATION_MIN, RailPlacementRules.ELEVATION_MAX)
		else 0
	return e * RailPlacementRules.ELEVATION_STEP_STUDS
end

function RailPlacementRules.canPlaceCrossingAtElevation(elevation: number): boolean
	return elevation == 0
end

function RailPlacementRules.stationPlatformLengthStuds(kind: string?): number
	if kind == "Terminal" then
		return 140
	elseif kind == "ThroughStation" then
		return 120
	elseif kind == "Depot" then
		return 96
	end
	return 112
end

function RailPlacementRules.maxRecommendedCarsForStation(kind: string?): number
	if kind == "Terminal" or kind == "ThroughStation" then
		return 8
	end
	return 4
end

function RailPlacementRules.doubleTrackOffsetStuds(): number
	return RailPlacementRules.DOUBLE_TRACK_SPACING_CELLS * 16
end

function RailPlacementRules.rampClearanceCells(fromElev: number, toElev: number): number
	return math.abs(math.floor(toElev) - math.floor(fromElev)) * 3
end

function RailPlacementRules.trackMaintenancePerSegment(shape: string?, elevation: number?): number
	local base = if shape == "LevelCrossing" then 1.5 elseif shape == "Straight" then 0.5 else 0.8
	local elev = if typeof(elevation) == "number" then math.max(0, math.floor(elevation)) else 0
	return base + elev * 0.6
end

function RailPlacementRules.stationMaintenancePerTick(kind: string?): number
	if kind == "Terminal" then
		return 24
	elseif kind == "ThroughStation" then
		return 14
	elseif kind == "Depot" then
		return 12
	end
	return 6
end

function RailPlacementRules.catenaryClearanceHeight(): number
	return 16.2
end

return RailPlacementRules
