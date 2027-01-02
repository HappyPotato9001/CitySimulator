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
	{
		id = "growing_town",
		title = "Growing Town",
		description = "Reach 150 residents.",
		category = "Growth",
		rewardMoney = 4_000,
		requirePopulation = 150,
	},
	{
		id = "bustling_city",
		title = "Bustling City",
		description = "Reach 500 residents with happiness of 55 or higher.",
		category = "Growth",
		rewardMoney = 8_000,
		requirePopulation = 500,
		requireHappiness = 55,
	},
	{
		id = "profitable_metropolis",
		title = "Profitable Metropolis",
		description = "With 300 residents, earn at least $500 net per budget update.",
		category = "Economy",
		rewardMoney = 6_000,
		requireNetIncome = 500,
		requirePopulation = 300,
	},
	{
		id = "safe_streets",
		title = "Safe Streets",
		description = "Cover at least 80% of buildings with fire service.",
		category = "Services",
		rewardMoney = 6_000,
		requireFireCoverage = 80,
		requirePopulation = 100,
	},
	{
		id = "commuter_network",
		title = "Commuter Network",
		description = "Operate at least three bus routes.",
		category = "Transport",
		rewardMoney = 5_000,
		requireBusRoutes = 3,
	},
	{
		id = "free_flowing",
		title = "Free Flowing",
		description = "Keep congestion at or below 25% with 200 residents.",
		category = "Traffic",
		rewardMoney = 5_500,
		requireCongestionMax = 25,
		requirePopulation = 200,
	},
	{
		id = "spotless_city",
		title = "Spotless City",
		description = "Reach cleanliness 85+ with almost no waste backlog.",
		category = "Environment",
		rewardMoney = 6_000,
		requireCleanliness = 85,
		requireWasteBacklogMax = 5,
		requirePopulation = 100,
	},
	{
		id = "mega_pop",
		title = "Rising Metropolis",
		description = "Grow your city to 1,000 residents.",
		category = "Growth",
		rewardMoney = 18_000,
		requirePopulation = 1_000,
	},
	{
		id = "eco_surplus",
		title = "Economic Powerhouse",
		description = "With 500 residents, earn at least $1,200 net per budget update.",
		category = "Economy",
		rewardMoney = 14_000,
		requireNetIncome = 1_200,
		requirePopulation = 500,
	},
	{
		id = "happy_metropolis",
		title = "Happy Metropolis",
		description = "Reach 75 happiness with at least 400 residents.",
		category = "Satisfaction",
		rewardMoney = 15_000,
		requirePopulation = 400,
		requireHappiness = 75,
	},
	{
		id = "clean_megacity",
		title = "Zero-Waste City",
		description = "Reach cleanliness 90+ with almost no backlog at 300+ residents.",
		category = "Environment",
		rewardMoney = 12_000,
		requireCleanliness = 90,
		requireWasteBacklogMax = 2,
		requirePopulation = 300,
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
