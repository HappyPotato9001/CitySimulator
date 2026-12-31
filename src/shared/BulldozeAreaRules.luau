--!strict
--[[
	Pure Area Bulldoze planning and validation rules.
	Zero Roblox APIs so Lune tests validate directly alongside server/client handlers.
]]

local BulldozeAreaRules = {}

BulldozeAreaRules.MAX_AREA_CELLS = 36

export type AreaPlan = {
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	width: number,
	depth: number,
	area: number,
	valid: boolean,
	reason: string?,
}

local function isFiniteNumber(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) ~= math.huge
end

function BulldozeAreaRules.planArea(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	maxCells: number?
): AreaPlan
	if not (isFiniteNumber(startX) and isFiniteNumber(startZ) and isFiniteNumber(endX) and isFiniteNumber(endZ)) then
		return {
			minX = 0,
			minZ = 0,
			maxX = 0,
			maxZ = 0,
			width = 0,
			depth = 0,
			area = 0,
			valid = false,
			reason = "Invalid demolish coordinates",
		}
	end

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
	local area = width * depth
	local cap = if isFiniteNumber(maxCells)
		then math.max(1, math.floor(maxCells :: number))
		else BulldozeAreaRules.MAX_AREA_CELLS
	local valid = area > 0 and area <= cap
	local reason: string? = if not valid then string.format("Demolish area too large (%d/%d tiles)", area, cap) else nil

	return {
		minX = minX,
		minZ = minZ,
		maxX = maxX,
		maxZ = maxZ,
		width = width,
		depth = depth,
		area = area,
		valid = valid,
		reason = reason,
	}
end

function BulldozeAreaRules.formatSummary(plan: AreaPlan): string
	if not plan.valid then
		return plan.reason or "Demolish area too large"
	end
	if plan.area == 1 then
		return "Demolish · 1 tile"
	end
	return string.format("Demolish · %dx%d · %d tiles", plan.width, plan.depth, plan.area)
end

return table.freeze(BulldozeAreaRules)
