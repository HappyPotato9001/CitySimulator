--!strict
--[[
	Pure Part budgets, tier reductions, and deterministic livery rules for trains,
	tracks, halts, and level crossings. Zero Roblox APIs so Lune can test directly.
]]

local RailModelRules = {}

export type QualityTier = "Low" | "Medium" | "High" | "Far"
export type TrainStyle = "Commuter" | "Express" | "Freight"
export type Rgb = { number }

export type Livery = {
	name: string,
	body: Rgb,
	stripe: Rgb,
	roof: Rgb,
	accent: Rgb,
}

export type TierBudget = {
	Far: number,
	Low: number,
	Medium: number,
	High: number,
}

RailModelRules.TRAILER_SEAT_COUNT = 4
RailModelRules.TIERS = { "Far", "Low", "Medium", "High" } :: { QualityTier }

RailModelRules.CEILINGS = {
	powerCar = { Far = 5, Low = 28, Medium = 46, High = 64 },
	trailer = { Far = 4, Low = 22, Medium = 36, High = 52 },
	freightLoco = { Far = 5, Low = 24, Medium = 40, High = 56 },
	flatcar = { Far = 4, Low = 16, Medium = 26, High = 36 },
	smallHalt = { Far = 8, Low = 24, Medium = 42, High = 60 },
	throughStation = { Far = 14, Low = 40, Medium = 72, High = 100 },
	terminal = { Far = 16, Low = 48, Medium = 84, High = 120 },
	depot = { Far = 8, Low = 24, Medium = 42, High = 60 },
	trackSegment = { Far = 2, Low = 4, Medium = 8, High = 12 },
	crossingKit = { Far = 2, Low = 6, Medium = 12, High = 18 },
} :: { [string]: TierBudget }

RailModelRules.TWO_CAR_TRAIN_CEILINGS = {
	Far = 9,
	Low = 50,
	Medium = 82,
	High = 116,
} :: TierBudget

RailModelRules.TRACK_GEOMETRY = {
	GAUGE = 4,
	GAUGE_HALF = 2,
	BALLAST_HEIGHT = 0.30,
	BALLAST_Y = 0.15,
	SLEEPER_HEIGHT = 0.10,
	SLEEPER_Y = 0.35,
	RAIL_HEIGHT = 0.20,
	RAIL_Y = 0.50,
	RAIL_WIDTH = 0.22,
	RAIL_TOP_Y = 0.60,
	TRAIN_HALF_WIDTH = 4.3,
	TRAIN_TOP_Y = 12.4,
	CATENARY_MAST_X = -5.6,
	CATENARY_MAST_HEIGHT = 13.4,
	CATENARY_ARM_Y = 12.6,
}

local LIVERIES: { Livery } = {
	{
		name = "PearlTeal",
		body = { 224, 231, 227 },
		stripe = { 17, 111, 113 },
		roof = { 174, 182, 184 },
		accent = { 196, 206, 204 },
	},
	{
		name = "IvoryCobalt",
		body = { 235, 236, 232 },
		stripe = { 34, 86, 158 },
		roof = { 176, 184, 194 },
		accent = { 205, 212, 220 },
	},
	{
		name = "SilverCrimson",
		body = { 214, 220, 224 },
		stripe = { 172, 42, 46 },
		roof = { 154, 162, 168 },
		accent = { 190, 196, 202 },
	},
	{
		name = "MistAmber",
		body = { 228, 226, 218 },
		stripe = { 196, 118, 28 },
		roof = { 166, 168, 164 },
		accent = { 204, 202, 194 },
	},
	{
		name = "SlateEmerald",
		body = { 210, 218, 216 },
		stripe = { 28, 128, 86 },
		roof = { 150, 160, 158 },
		accent = { 188, 198, 195 },
	},
	{
		name = "SandIndigo",
		body = { 232, 226, 214 },
		stripe = { 62, 68, 148 },
		roof = { 168, 166, 162 },
		accent = { 208, 204, 196 },
	},
}

local COUNTS_BY_TIER: { [QualityTier]: { [string]: number } } = {
	Far = {
		powerCar = 5,
		trailer = 4,
		freightLoco = 5,
		flatcar = 4,
		smallHalt = 6,
		throughStation = 11,
		terminal = 12,
		depot = 6,
		trackSegment = 2,
		crossingKit = 2,
	},
	Low = {
		powerCar = 21,
		trailer = 21,
		freightLoco = 18,
		flatcar = 11,
		smallHalt = 16,
		throughStation = 22,
		terminal = 24,
		depot = 16,
		trackSegment = 4,
		crossingKit = 6,
	},
	Medium = {
		powerCar = 37,
		trailer = 36,
		freightLoco = 28,
		flatcar = 19,
		smallHalt = 26,
		throughStation = 36,
		terminal = 39,
		depot = 26,
		trackSegment = 8,
		crossingKit = 12,
	},
	High = {
		powerCar = 51,
		trailer = 52,
		freightLoco = 38,
		flatcar = 27,
		smallHalt = 38,
		throughStation = 46,
		terminal = 50,
		depot = 36,
		trackSegment = 12,
		crossingKit = 18,
	},
}

function RailModelRules.liveryForSeed(seed: number): Livery
	local normalized = if typeof(seed) == "number"
			and seed == seed
			and math.abs(seed) < math.huge
		then math.abs(math.floor(seed))
		else 0
	local idx = (normalized % #LIVERIES) + 1
	return LIVERIES[idx]
end

function RailModelRules.liveryForStyle(style: TrainStyle, seed: number): Livery
	if style == "Express" then
		local normalized = if typeof(seed) == "number"
				and seed == seed
				and math.abs(seed) < math.huge
			then math.abs(math.floor(seed))
			else 0
		return if (normalized % 2) == 0 then LIVERIES[2] else LIVERIES[3]
	elseif style == "Freight" then
		return LIVERIES[4]
	end
	return RailModelRules.liveryForSeed(seed)
end

function RailModelRules.partCounts(tier: QualityTier): { [string]: number }
	return COUNTS_BY_TIER[tier] or COUNTS_BY_TIER.Medium
end

return RailModelRules
