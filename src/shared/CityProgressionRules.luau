--!strict
--[[
	Pure 10-tier City XP & level progression rules.
	Zero Roblox APIs so Lune can test directly.
]]

local CityProgressionRules = {}

export type CityLevelDef = {
	level: number,
	title: string,
	minXp: number,
	grantMoney: number,
}

export type CityXpInput = {
	population: number,
	roadCount: number,
	buildingCount: number,
	happiness: number,
	activeTrains: number?,
	unlockedMilestones: number?,
	totalRidership: number?,
	driverStops: number?,
}

export type CityLevelState = {
	level: number,
	title: string,
	xp: number,
	prevXp: number,
	nextXp: number,
	progress01: number,
	grantMoney: number,
	isMax: boolean,
}

CityProgressionRules.LEVELS = {
	{ level = 1, title = "Tiny Village", minXp = 0, grantMoney = 0 },
	{ level = 2, title = "Small Village", minXp = 120, grantMoney = 2000 },
	{ level = 3, title = "Large Village", minXp = 320, grantMoney = 4000 },
	{ level = 4, title = "Grand Village", minXp = 650, grantMoney = 7500 },
	{ level = 5, title = "Tiny Town", minXp = 1150, grantMoney = 12000 },
	{ level = 6, title = "Boom Town", minXp = 1900, grantMoney = 18000 },
	{ level = 7, title = "Busy Town", minXp = 3000, grantMoney = 25000 },
	{ level = 8, title = "Big City", minXp = 4600, grantMoney = 40000 },
	{ level = 9, title = "Grand City", minXp = 7000, grantMoney = 60000 },
	{ level = 10, title = "Megalopolis", minXp = 10500, grantMoney = 100000 },
} :: { CityLevelDef }

local function cleanNum(n: number?): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return 0
	end
	return math.max(0, n)
end

function CityProgressionRules.computeXp(input: CityXpInput): number
	local pop = cleanNum(input.population)
	local roads = cleanNum(input.roadCount)
	local buildings = cleanNum(input.buildingCount)
	local happiness = cleanNum(input.happiness)
	local trains = cleanNum(input.activeTrains)
	local milestones = cleanNum(input.unlockedMilestones)
	local ridership = cleanNum(input.totalRidership)
	local driverStops = cleanNum(input.driverStops)
	return math.floor(
		pop * 3
			+ roads * 6
			+ buildings * 14
			+ math.max(0, happiness - 40) * 4
			+ trains * 65
			+ milestones * 80
			+ ridership * 0.6
			+ driverStops * 15
	)
end

function CityProgressionRules.resolveLevel(xp: number): CityLevelState
	local cleanXp = math.floor(cleanNum(xp))
	local levels = CityProgressionRules.LEVELS
	local cur = levels[1]
	local nextDef: CityLevelDef? = levels[2]
	for i = #levels, 1, -1 do
		if cleanXp >= levels[i].minXp then
			cur = levels[i]
			nextDef = levels[i + 1]
			break
		end
	end
	local isMax = nextDef == nil
	local prevXp = cur.minXp
	local nextXp = if nextDef then nextDef.minXp else cur.minXp
	local span = math.max(1, nextXp - prevXp)
	local progress01 = if isMax then 1 else math.clamp((cleanXp - prevXp) / span, 0, 1)
	return {
		level = cur.level,
		title = cur.title,
		xp = cleanXp,
		prevXp = prevXp,
		nextXp = nextXp,
		progress01 = progress01,
		grantMoney = cur.grantMoney,
		isMax = isMax,
	}
end

export type NextMilestonePreview = {
	nextLevel: number?,
	nextTitle: string?,
	xpRemaining: number,
	nextGrantMoney: number,
}

function CityProgressionRules.nextMilestonePreview(state: CityLevelState): NextMilestonePreview
	local levels = CityProgressionRules.LEVELS
	if state.isMax or state.level >= #levels then
		return {
			nextLevel = nil,
			nextTitle = nil,
			xpRemaining = 0,
			nextGrantMoney = 0,
		}
	end
	local nextDef = levels[state.level + 1]
	if not nextDef then
		return {
			nextLevel = nil,
			nextTitle = nil,
			xpRemaining = 0,
			nextGrantMoney = 0,
		}
	end
	return {
		nextLevel = nextDef.level,
		nextTitle = nextDef.title,
		xpRemaining = math.max(0, nextDef.minXp - math.floor(cleanNum(state.xp))),
		nextGrantMoney = nextDef.grantMoney,
	}
end

return CityProgressionRules
