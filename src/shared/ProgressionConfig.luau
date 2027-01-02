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
	requireActiveTrains: number?,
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
		description = "Welcome 25 residents by zoning homes along connected roads.",
		rewardMoney = 2_000,
		requirePopulation = 25,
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
		id = "first_railway",
		title = "First Railway",
		description = "Build tracks and launch your first train.",
		rewardMoney = 4_000,
		requireActiveTrains = 1,
	},
	{
		id = "jr_fleet_operator",
		title = "Rail Fleet Operator",
		description = "Operate 2 or more trains at once across your rail network.",
		rewardMoney = 8_000,
		requireActiveTrains = 2,
	},
	{
		id = "thriving_city",
		title = "Thriving City",
		description = "Reach 200 population with happiness above 55.",
		rewardMoney = 10_000,
		requirePopulation = 200,
		requireHappiness = 55,
	},
	{
		id = "metropolis_rising",
		title = "Metropolis Rising",
		description = "Grow your city to 500 residents with happiness above 60.",
		rewardMoney = 20_000,
		requirePopulation = 500,
		requireHappiness = 60,
	},
	{
		id = "master_rail_network",
		title = "Master Rail Network",
		description = "Operate 4 or more trains across your railway network.",
		rewardMoney = 18_000,
		requireActiveTrains = 4,
	},
	{
		id = "green_utilities",
		title = "Full Utility Grid",
		description = "Serve at least 90% of power, water, and sewage demand.",
		rewardMoney = 12_000,
		requirePowerServed = 90,
		requireWaterServed = 90,
		requireSewageServed = 90,
	},
	{
		id = "commercial_hub",
		title = "Commercial Powerhouse",
		description = "Fill 100 commercial jobs across busy retail corridors.",
		rewardMoney = 14_000,
		requireCommercialJobs = 100,
	},
} :: { MilestoneDef }

ProgressionConfig.TUTORIAL_STEPS = {
	{
		id = "camera",
		title = "Look around",
		description = "Move with WASD, hold right mouse to rotate, and scroll to zoom.",
	},
	{
		id = "roads",
		title = "Build a road",
		description = "Select the road tool, then drag across open land to build a street.",
	},
	{
		id = "zoning",
		title = "Zone for homes",
		description = "Select Residential, then drag over empty lots directly beside a road.",
	},
	{
		id = "buildings",
		title = "Watch your town grow",
		description = "Leave residential lots beside a road. Buildings appear as the city grows.",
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
		id = "rail_track",
		title = "Build a railway · optional",
		description = "Open Rail, lay connected tracks between two stations, and spawn a train.",
	},
	{
		id = "drive_train",
		title = "Drive a train · optional",
		description = "Press M to walk, board a train with F, and use W/S to drive and stop at berths.",
	},
	{
		id = "contracts_and_tiers",
		title = "Grow your city tier · optional",
		description = "Raise population, happiness, and transit ridership to unlock new roads, services, and express trains.",
	},
	{
		id = "save",
		title = "Saving · optional",
		description = "Your city autosaves. The status in the top bar shows whether your latest changes are saved.",
	},
}

return ProgressionConfig
