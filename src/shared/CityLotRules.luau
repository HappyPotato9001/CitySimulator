--!strict
-- Geometry and zoning feedback derived from the existing one-cell lot.
local CityLotRules = {}

local STOREYS: { [string]: { number } } = {
	Residential = { 1, 2, 4, 7, 10 },
	Commercial = { 1, 2, 4, 7, 10 },
	Industrial = { 1, 2, 2, 3, 4 },
}

local FLOOR_HEIGHTS: { [string]: number } = {
	Residential = 10.5,
	Commercial = 11.5,
	Industrial = 13.0,
}

local GROUND_HEIGHTS: { [string]: number } = { Residential = 10.5, Commercial = 12.5, Industrial = 15.0 }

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
	local maxWidth = gridSize - 3.2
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

local GROWTH_PARTNERS: { [string]: { zone: string, reason: string } } = {
	Residential = { zone = "Commercial", reason = "Shops nearby" },
	Commercial = { zone = "Residential", reason = "Homes nearby" },
	Industrial = { zone = "Industrial", reason = "Industry nearby" },
}

-- Check shared edges first. A factory next door takes priority over any shop bonus.
local ADJACENT = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local TWO_STEPS = { { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }

function CityLotRules.neighborhoodGrowth(
	zone: string,
	x: number,
	z: number,
	operationalZoneAt: (number, number) -> string?
): (number, string?)
	local partner = GROWTH_PARTNERS[zone]
	local hasPartner = false
	for _, offset in ADJACENT do
		local neighbor = operationalZoneAt(x + offset[1], z + offset[2])
		if zone == "Residential" and neighbor == "Industrial" then
			return 0.75, "Industry next door"
		end
		if neighbor == partner.zone then
			hasPartner = true
		end
	end
	if hasPartner then
		return 1.25, partner.reason
	end
	for _, offset in TWO_STEPS do
		if operationalZoneAt(x + offset[1], z + offset[2]) == partner.zone then
			return 1.25, partner.reason
		end
	end
	return 1, nil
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
