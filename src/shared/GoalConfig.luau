--!strict
--[[
	Phase 14 — optional city goals / challenges (evaluated from live sim state).
	Rewards granted once via GoalService + SaveDataService claimed set.
]]

local GoalConfig = {}

export type GoalDef = {
	id: string,
	title: string,
	description: string,
	category: string,
	rewardMoney: number,
	-- Conditions (all present must pass)
	requireHappiness: number?,
	requirePopulation: number?,
	requireNetIncome: number?, -- minimum net per tick
	requireCongestionMax: number?, -- overall congestion must be ≤ this
	requireFireCoverage: number?, -- 0–100 share
	requireTradeCapacity: number?, -- regional gate capacity > 0
	requireBusRoutes: number?,
	requireCleanliness: number?,
	requireWasteBacklogMax: number?,
}

GoalConfig.GOALS = {
	{
		id = "happy_town",
		title = "Content Citizens",
		description = "Raise city happiness to 60 or higher.",
		category = "Satisfaction",
		rewardMoney = 3_000,
		requireHappiness = 60,
	},
	{
		id = "balanced_books",
		title = "Balanced Books",
		description = "With 40 or more residents, earn enough in one budget update to cover your expenses.",
		category = "Economy",
		rewardMoney = 2_500,
		requireNetIncome = 0,
		requirePopulation = 40,
	},
	{
		id = "clear_roads",
		title = "Clear the Roads",
		description = "Keep overall congestion at or below 40% with at least 20 road cells.",
		category = "Traffic",
		rewardMoney = 2_500,
		requireCongestionMax = 40,
		requirePopulation = 30,
	},
	{
		id = "fire_ready",
		title = "Fire Ready",
		description = "Cover at least 50% of buildings with fire service.",
		category = "Services",
		rewardMoney = 3_500,
		requireFireCoverage = 50,
		requirePopulation = 25,
	},
	{
		id = "open_for_trade",
		title = "Open for Trade",
		description = "Build a regional gate to connect your city to trade.",
		category = "Regional",
		rewardMoney = 4_000,
		requireTradeCapacity = 1,
	},
	{
		id = "transit_link",
		title = "Transit Link",
		description = "Operate at least one bus route.",
		category = "Transport",
		rewardMoney = 3_000,
		requireBusRoutes = 1,
	},
	{
		id = "clean_city",
		title = "Clean City",
		description = "Reach cleanliness 70+ with waste backlog under 20.",
		category = "Environment",
		rewardMoney = 3_500,
		requireCleanliness = 70,
		requireWasteBacklogMax = 20,
		requirePopulation = 40,
	},
} :: { GoalDef }

GoalConfig.MAX_ACTIVE_DISPLAY = 7

-- Development stages (informational; based on real metrics)
GoalConfig.CITY_STAGES = {
	{ id = "settlement", title = "Small Settlement", minPop = 0, minHappy = 0, minRoads = 0 },
	{ id = "town", title = "Growing Town", minPop = 40, minHappy = 40, minRoads = 15 },
	{ id = "city", title = "Established City", minPop = 120, minHappy = 50, minRoads = 40 },
	{ id = "metro", title = "Large Metropolis", minPop = 250, minHappy = 55, minRoads = 80 },
	{ id = "regional", title = "Regional Center", minPop = 400, minHappy = 58, minRoads = 120 },
}

return GoalConfig
