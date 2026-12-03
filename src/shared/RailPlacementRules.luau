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
}

RailPlacementRules.SEGMENT_CORRIDOR_HALF_WIDTH = 1 -- 3 cells (12 studs) wide
RailPlacementRules.SMALL_HALT_WIDTH = 5 -- 20 studs
RailPlacementRules.SMALL_HALT_LENGTH = 14 -- 56 studs
RailPlacementRules.REFUND_RATE = 0.25
RailPlacementRules.UNDO_SUPPORTED = false

-- Pilot defaults to zero cost and zero upkeep until approved.
RailPlacementRules.COSTS = {
	Straight = 0,
	CurveLeft = 0,
	CurveRight = 0,
	LevelCrossing = 0,
	SmallHalt = 0,
	ThroughStation = 0,
	Terminal = 0,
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
	local halfWidth = if kind == "ThroughStation" or kind == "Terminal"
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

return RailPlacementRules
