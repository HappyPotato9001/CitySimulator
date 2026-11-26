--!strict
--[[
	Milestone definitions for Phase 5 progression.
	Conditions are evaluated server-side from live city stats.
]]

local ProgressionConfig = {}

export type MilestoneDef = {
	id: string,
	title: string,
	description: string,
	rewardMoney: number,
	-- condition keys interpreted by ProgressionService
	requireRoads: number?,
	requireZones: number?,
	requirePopulation: number?,
	requireCommercialJobs: number?,
	requireIndustrialJobs: number?,
	requirePowerServed: number?, -- 0–100 share
	requireWaterServed: number?,
	requireSewageServed: number?,
	requireBusRoutes: number?,
	requireHappiness: number?,
}

ProgressionConfig.MILESTONES = {
	{
		id = "first_steps",
		title = "First Steps",
		description = "Build your first road and zone a lot.",
		rewardMoney = 500,
		requireRoads = 1,
		requireZones = 1,
	},
	{
		id = "growing_neighborhood",
		title = "Growing Neighborhood",
		description = "Reach 50 residents.",
		rewardMoney = 2_000,
		requirePopulation = 50,
	},
	{
		id = "local_business",
		title = "Local Business District",
		description = "Fill 20 commercial jobs.",
		rewardMoney = 2_500,
		requireCommercialJobs = 20,
	},
	{
		id = "industrial_center",
		title = "Industrial Center",
		description = "Fill 20 industrial jobs.",
		rewardMoney = 2_500,
		requireIndustrialJobs = 20,
	},
	{
		id = "electrified",
		title = "Electrified City",
		description = "Supply power to at least 50% of demand on a live network.",
		rewardMoney = 3_000,
		requirePowerServed = 50,
	},
	{
		id = "water_for_all",
		title = "Water for Everyone",
		description = "Supply water to at least 50% of connected demand.",
		rewardMoney = 3_000,
		requireWaterServed = 50,
	},
	{
		id = "wastewater",
		title = "Wastewater Managed",
		description = "Treat at least 50% of generated sewage.",
		rewardMoney = 3_000,
		requireSewageServed = 50,
	},
	{
		id = "transit_pioneer",
		title = "Transit Pioneer",
		description = "Operate a valid bus route.",
		rewardMoney = 4_000,
		requireBusRoutes = 1,
	},
	{
		id = "thriving_city",
		title = "Thriving City",
		description = "Reach 200 population with happiness above 55.",
		rewardMoney = 10_000,
		requirePopulation = 200,
		requireHappiness = 55,
	},
} :: { MilestoneDef }

ProgressionConfig.TUTORIAL_STEPS = {
	{
		id = "camera",
		title = "Look around",
		description = "Drag the map to look around. Use two fingers to zoom, or scroll on computer.",
	},
	{
		id = "roads",
		title = "Connect a road",
		description = "Choose Roads from the bottom Build menu, then drag across the open plot.",
	},
	{
		id = "zoning",
		title = "Choose a home area",
		description = "Choose Zones from Build, select Residential, and drag beside your road.",
	},
	{
		id = "buildings",
		title = "Watch your town grow",
		description = "Keep residential lots beside a road. Your first home and residents arrive as the city updates.",
	},
	{
		id = "budget",
		title = "Understand your budget · optional",
		description = "Open Budget from the city menu to see where money comes from and goes.",
	},
	{
		id = "utilities",
		title = "Power · optional",
		description = "Open Utilities and connect a power source to homes that need electricity.",
	},
	{
		id = "sewage",
		title = "Water and sewage · optional",
		description = "Connect water and sewage networks to improve services as your town grows.",
	},
	{
		id = "transit",
		title = "Public transit · optional",
		description = "Add bus stops and connect them with a route when your town is ready.",
	},
	{
		id = "save",
		title = "Saving · optional",
		description = "Your city autosaves. The status in the top bar shows whether your latest changes are saved.",
	},
}

return ProgressionConfig
