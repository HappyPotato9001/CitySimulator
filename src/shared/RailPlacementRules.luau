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

RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH = 1 -- 3 cells (12 studs) wide
RailPlacementRules.SMALL_HALT_WIDTH = 5 -- 20 studs
RailPlacementRules.SMALL_HALT_LENGTH = 14 -- 56 studs
RailPlacementRules.REFUND_RATE = 0.25
RailPlacementRules.UNDO_SUPPORTED = false
RailPlacementRules.MAX_DRAG_SEGMENTS = 256
RailPlacementRules.ELEVATION_MIN = 0
RailPlacementRules.ELEVATION_MAX = 2
RailPlacementRules.ELEVATION_STEP_STUDS = 12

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
			local maxFwd = RailPlacementRules.SMALL_HALT_LENGTH - 1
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
	stations: { StationRef }?
): (number, boolean)
	-- 1. Forward exit of an existing segment
	for _, seg in existing do
		local nx, nz, nh = RailPlacementRules.nextCell(seg.x, seg.z, seg.heading, seg.shape)
		if nx == x and nz == z and RailPlacementRules.VALID_HEADINGS[nh] then
			return nh, true
		end
	end
	-- 2. Rear entry approach of an existing segment
	for _, seg in existing do
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		if seg.x - fx == x and seg.z - fz == z and RailPlacementRules.VALID_HEADINGS[seg.heading] then
			return seg.heading, true
		end
	end
	-- 3. Station entry/exit approaches & aligned station centerline cells
	if stations then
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
	elevation: number?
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

return RailPlacementRules
