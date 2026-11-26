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
	{ id = "camera", title = "Camera", description = "Pan with WASD, rotate with right mouse, scroll to zoom." },
	{ id = "roads", title = "Roads", description = "Press 1 and drag to place a road." },
	{ id = "zoning", title = "Zoning", description = "Press 2–4 and drag to zone Residential, Commercial, or Industrial." },
	{ id = "buildings", title = "Growth", description = "Zone beside a road and wait for buildings to appear." },
	{ id = "budget", title = "Budget", description = "Open Budget (B) to review income and expenses." },
	{ id = "utilities", title = "Utilities", description = "Press U — place power lines and a plant near your homes." },
	{ id = "sewage", title = "Sewage", description = "Add sewage pipes and an outlet or treatment plant." },
	{ id = "transit", title = "Transit", description = "Press T — place bus stops and create a route." },
	{ id = "save", title = "Saving", description = "Your city autosaves. Watch the save indicator in the top bar." },
}

return ProgressionConfig
