--!strict
--[[
	Pure Road Grid / City Block Builder helpers.
	Generates 4-sided perimeter road waypoints, deduplicated road cells, and
	interior zoning lot coordinates without Roblox APIs so Lune can test directly.
]]

local StreetGridRules = {}

export type GridCoord = {
	x: number,
	z: number,
}

export type RingCell = {
	x: number,
	z: number,
	dx: number,
	dz: number,
}

export type RingPlan = {
	cells: { RingCell },
	interiorLots: { GridCoord },
	radius: number,
	perimeterCount: number,
	valid: boolean,
	reason: string?,
}

export type GridBlockPlan = {
	waypoints: { GridCoord },
	cells: { GridCoord },
	interiorLots: { GridCoord },
	width: number,
	depth: number,
	perimeterCount: number,
	valid: boolean,
	reason: string?,
}

local function formatCost(amount: number): string
	local n = math.max(0, math.floor(amount + 0.5))
	local s = tostring(n)
	local formatted = string.gsub(s, "^(-?%d+)(%d%d%d)", "%1,%2")
	while true do
		local nextStr, count = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = nextStr
		if count == 0 then
			break
		end
	end
	return "$" .. formatted
end

function StreetGridRules.buildBlock(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	maxCells: number?
): GridBlockPlan
	local sx = math.floor(startX)
	local sz = math.floor(startZ)
	local ex = math.floor(endX)
	local ez = math.floor(endZ)

	local minX = math.min(sx, ex)
	local maxX = math.max(sx, ex)
	local minZ = math.min(sz, ez)
	local maxZ = math.max(sz, ez)

	local width = maxX - minX + 1
	local depth = maxZ - minZ + 1
	local cap = math.max(1, math.floor(maxCells or 64))

	local cells: { GridCoord } = {}
	local interiorLots: { GridCoord } = {}
	local waypoints: { GridCoord } = {}

	if width < 2 or depth < 2 then
		-- 1-cell wide drag falls back to an axis-aligned straight road segment.
		local dx = math.abs(ex - sx)
		local dz = math.abs(ez - sz)
		if dx >= dz then
			local step = if ex >= sx then 1 else -1
			for x = sx, ex, step do
				table.insert(cells, { x = x, z = sz })
			end
			waypoints = if sx == ex and sz == ez
				then { { x = sx, z = sz } }
				else { { x = sx, z = sz }, { x = ex, z = sz } }
		else
			local step = if ez >= sz then 1 else -1
			for z = sz, ez, step do
				table.insert(cells, { x = sx, z = z })
			end
			waypoints = { { x = sx, z = sz }, { x = sx, z = ez } }
		end
	else
		-- Closed 5-waypoint rectangle matching RoadService.placeRoad(cellsFromWaypoints)
		waypoints = {
			{ x = minX, z = minZ },
			{ x = maxX, z = minZ },
			{ x = maxX, z = maxZ },
			{ x = minX, z = maxZ },
			{ x = minX, z = minZ },
		}

		for x = minX, maxX do
			table.insert(cells, { x = x, z = minZ })
		end
		for z = minZ + 1, maxZ do
			table.insert(cells, { x = maxX, z = z })
		end
		for x = maxX - 1, minX, -1 do
			table.insert(cells, { x = x, z = maxZ })
		end
		for z = maxZ - 1, minZ + 1, -1 do
			table.insert(cells, { x = minX, z = z })
		end

		for x = minX + 1, maxX - 1 do
			for z = minZ + 1, maxZ - 1 do
				table.insert(interiorLots, { x = x, z = z })
			end
		end
	end

	local perimeterCount = #cells
	local valid = perimeterCount > 0 and perimeterCount <= cap
	local reason: string? = if not valid
		then string.format("Block too large (%d/%d road cells)", perimeterCount, cap)
		else nil

	return {
		waypoints = waypoints,
		cells = cells,
		interiorLots = interiorLots,
		width = width,
		depth = depth,
		perimeterCount = perimeterCount,
		valid = valid,
		reason = reason,
	}
end

function StreetGridRules.formatSummary(plan: GridBlockPlan, displayName: string, costPerCell: number): string
	if not plan.valid then
		return plan.reason or "Block too large"
	end
	local cost = plan.perimeterCount * math.max(0, math.floor(costPerCell))
	if plan.width >= 2 and plan.depth >= 2 then
		return string.format(
			"%s · %s · %dx%d Block · %d roads · %d lots",
			formatCost(cost),
			displayName,
			plan.width,
			plan.depth,
			plan.perimeterCount,
			#plan.interiorLots
		)
	end
	return string.format("%s · %s · %d cells", formatCost(cost), displayName, plan.perimeterCount)
end

--- Builds a square roundabout/ring road perimeter around (centerX, centerZ) with
--- unit cardinal tangent vectors (dx, dz) forming a closed one-way loop.
function StreetGridRules.buildRing(
	centerX: number,
	centerZ: number,
	radius: number,
	clockwise: boolean?,
	maxCells: number?
): RingPlan
	local cx = math.floor(centerX)
	local cz = math.floor(centerZ)
	local r = math.floor(radius)
	local cap = math.max(1, math.floor(maxCells or 64))

	if r < 1 then
		return {
			cells = {},
			interiorLots = {},
			radius = r,
			perimeterCount = 0,
			valid = false,
			reason = "Ring radius must be at least 1",
		}
	end

	local minX, maxX = cx - r, cx + r
	local minZ, maxZ = cz - r, cz + r
	local cw = clockwise ~= false
	local cells: { RingCell } = {}

	if cw then
		-- Top edge: east (+1, 0)
		for x = minX, maxX - 1 do
			table.insert(cells, { x = x, z = minZ, dx = 1, dz = 0 })
		end
		-- Right edge: south (0, +1)
		for z = minZ, maxZ - 1 do
			table.insert(cells, { x = maxX, z = z, dx = 0, dz = 1 })
		end
		-- Bottom edge: west (-1, 0)
		for x = maxX, minX + 1, -1 do
			table.insert(cells, { x = x, z = maxZ, dx = -1, dz = 0 })
		end
		-- Left edge: north (0, -1)
		for z = maxZ, minZ + 1, -1 do
			table.insert(cells, { x = minX, z = z, dx = 0, dz = -1 })
		end
	else
		-- Left edge: south (0, +1)
		for z = minZ, maxZ - 1 do
			table.insert(cells, { x = minX, z = z, dx = 0, dz = 1 })
		end
		-- Bottom edge: east (+1, 0)
		for x = minX, maxX - 1 do
			table.insert(cells, { x = x, z = maxZ, dx = 1, dz = 0 })
		end
		-- Right edge: north (0, -1)
		for z = maxZ, minZ + 1, -1 do
			table.insert(cells, { x = maxX, z = z, dx = 0, dz = -1 })
		end
		-- Top edge: west (-1, 0)
		for x = maxX, minX + 1, -1 do
			table.insert(cells, { x = x, z = minZ, dx = -1, dz = 0 })
		end
	end

	local interiorLots: { GridCoord } = {}
	for x = minX + 1, maxX - 1 do
		for z = minZ + 1, maxZ - 1 do
			table.insert(interiorLots, { x = x, z = z })
		end
	end

	local perimeterCount = #cells
	local valid = perimeterCount > 0 and perimeterCount <= cap
	local reason: string? = if not valid
		then string.format("Ring too large (%d/%d road cells)", perimeterCount, cap)
		else nil

	return {
		cells = cells,
		interiorLots = interiorLots,
		radius = r,
		perimeterCount = perimeterCount,
		valid = valid,
		reason = reason,
	}
end

function StreetGridRules.formatRingSummary(plan: RingPlan, displayName: string, costPerCell: number): string
	if not plan.valid then
		return plan.reason or "Invalid ring"
	end
	local cost = plan.perimeterCount * math.max(0, math.floor(costPerCell))
	local size = plan.radius * 2 + 1
	return string.format(
		"%s · %s · %dx%d Ring · %d roads · %d lots",
		formatCost(cost),
		displayName,
		size,
		size,
		plan.perimeterCount,
		#plan.interiorLots
	)
end

return table.freeze(StreetGridRules)
