--!strict
-- Geometry and zoning feedback derived from the existing one-cell lot.
local CityLotRules = {}

local STOREYS: { [string]: { number } } = {
	Residential = { 1, 2, 4, 6, 8 },
	Commercial = { 1, 2, 3, 6, 8 },
	Industrial = { 1, 1, 2, 2, 3 },
}

local FLOOR_HEIGHTS: { [string]: number } = {
	Residential = 6.5,
	Commercial = 6.8,
	Industrial = 7.6,
}

local GROUND_HEIGHTS: { [string]: number } = { Residential = 6.5, Commercial = 7.5, Industrial = 9.6 }

function CityLotRules.buildingDimensions(
	zone: string,
	level: number,
	gridSize: number,
	sizeScale: number,
	variant: number,
	themeHeight: number
): (number, number, number, number, number)
	local storeys = STOREYS[zone][level]
	local heightFactor = math.clamp(themeHeight, 0.96, 1.04)
	local ground = GROUND_HEIGHTS[zone] * heightFactor
	local upper = FLOOR_HEIGHTS[zone] * heightFactor
	-- Roof overhangs, stairs and facade trim share the lot with the body.
	local jitter = 1 + ((variant % 5) - 2) * 0.025
	local maxWidth = gridSize - 1.6
	local effectiveScale = math.min(0.95, sizeScale + 0.06)
	local width = math.min(math.max(gridSize * effectiveScale * jitter, gridSize * 0.7375), maxWidth)
	return width, ground + upper * (storeys - 1), storeys, ground, upper
end

function CityLotRules.rectangleArea(x1: number, z1: number, x2: number, z2: number): number
	return (math.abs(x2 - x1) + 1) * (math.abs(z2 - z1) + 1)
end

function CityLotRules.initialLevel(density: string?, pilotEnabled: boolean): number
	return if pilotEnabled and density == "Apartments" then 2 else 1
end

function CityLotRules.levelLimit(density: string?, pilotEnabled: boolean): number?
	if not pilotEnabled then
		return nil
	end
	if density == "Detached" then
		return 1
	end
	if density == "Apartments" then
		return 3
	end
	return nil
end

export type ServiceIssue = { count: number, x: number, z: number, occupied: number, connected: boolean }

-- Keep one map target per service, preferring the busiest affected building.
function CityLotRules.recordIssue(
	issues: { [string]: ServiceIssue },
	service: string,
	x: number,
	z: number,
	occupied: number,
	connected: boolean
)
	local issue = issues[service]
	if not issue then
		issues[service] = { count = 1, x = x, z = z, occupied = occupied, connected = connected }
		return
	end
	issue.count += 1
	if
		occupied > issue.occupied or (occupied == issue.occupied and (x < issue.x or (x == issue.x and z < issue.z)))
	then
		issue.x, issue.z = x, z
		issue.occupied = occupied
		issue.connected = connected
	end
end

return CityLotRules
