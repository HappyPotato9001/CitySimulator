--!strict
--[[
	Pure Part budgets, tier reductions, and deterministic livery rules for trains,
	tracks, halts, and level crossings. Zero Roblox APIs so Lune can test directly.
]]

local RailModelRules = {}

export type QualityTier = "Low" | "Medium" | "High" | "Far"
export type TrainStyle = "Commuter" | "Express" | "Subway" | "Freight"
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
		body = { 226, 152, 26 },
		stripe = { 42, 46, 52 },
		roof = { 54, 58, 64 },
		accent = { 240, 174, 42 },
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
		powerCar = 18,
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
		powerCar = 35,
		trailer = 36,
		freightLoco = 33,
		flatcar = 19,
		smallHalt = 26,
		throughStation = 36,
		terminal = 39,
		depot = 26,
		trackSegment = 8,
		crossingKit = 12,
	},
	High = {
		powerCar = 43,
		trailer = 52,
		freightLoco = 50,
		flatcar = 32,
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

RailModelRules.DISPLAY_NAMES = {
	Commuter = "E235",
	Express = "N700S",
	Subway = "Marunouchi 2000",
	Freight = "Freight",
} :: { [string]: string }

local passengerLiveries: { [string]: Livery } = {
	Commuter = {
		name = "LimeSilver",
		body = { 214, 221, 225 },
		stripe = { 136, 212, 38 },
		roof = { 126, 134, 140 },
		accent = { 146, 214, 52 },
	},
	Express = {
		name = "PorcelainBlue",
		body = { 246, 247, 250 },
		stripe = { 24, 68, 162 },
		roof = { 242, 244, 248 },
		accent = { 224, 232, 244 },
	},
	Subway = {
		name = "MetroScarlet",
		body = { 204, 24, 42 },
		stripe = { 248, 242, 226 },
		roof = { 176, 24, 38 },
		accent = { 196, 24, 40 },
	},
}

function RailModelRules.liveryForStyle(style: TrainStyle, _seed: number): Livery
	return passengerLiveries[style] or LIVERIES[4]
end

export type TrainModel = {
	id: string,
	displayName: string,
	category: "Commuter" | "LimitedExpress" | "Shinkansen",
	noseStyle: "FlatCommuter" | "SlopedCommuter" | "ExpressCab" | "AeroWingNose" | "LongNeedleNose",
	maxSpeed: number, -- game studs per second
	accel: number,
	bodyColor: Rgb,
	lowerColor: Rgb,
	stripePrimary: Rgb,
	stripeSecondary: Rgb,
	maskColor: Rgb,
	destLabel: string,
}

RailModelRules.DEFAULT_MODEL_ID = "E235_Yamanote"
local silver: Rgb = { 214, 219, 222 }
RailModelRules.TRAIN_MODELS = {
	{
		id = "E235_Yamanote",
		displayName = "E235-0 · Yamanote",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 38,
		accel = 11.5,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 154, 205, 50 },
		stripeSecondary = { 176, 224, 84 },
		maskColor = { 22, 26, 30 },
		destLabel = "LOOP LOCAL",
	},
	{
		id = "E233_Chuo",
		displayName = "E233-0 · Chuo",
		category = "Commuter",
		noseStyle = "SlopedCommuter",
		maxSpeed = 42,
		accel = 12.0,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 248, 74, 20 },
		stripeSecondary = { 255, 118, 48 },
		maskColor = { 24, 28, 34 },
		destLabel = "RAPID",
	},
	{
		id = "E233_Keihin",
		displayName = "E233-1000 · Keihin",
		category = "Commuter",
		noseStyle = "SlopedCommuter",
		maxSpeed = 38,
		accel = 12.0,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 0, 178, 229 },
		stripeSecondary = { 84, 208, 245 },
		maskColor = { 24, 30, 38 },
		destLabel = "BAY LOCAL",
	},
	{
		id = "E235_Yokosuka",
		displayName = "E235-1000 · Yokosuka",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 42,
		accel = 11.5,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 0, 102, 179 },
		stripeSecondary = { 232, 214, 176 },
		maskColor = { 24, 30, 36 },
		destLabel = "SUBURBAN",
	},
	{
		id = "Series323_Loop",
		displayName = "323 Series · Osaka Loop",
		category = "Commuter",
		noseStyle = "SlopedCommuter",
		maxSpeed = 40,
		accel = 12.0,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 242, 92, 28 },
		stripeSecondary = { 62, 39, 35 },
		maskColor = { 28, 26, 28 },
		destLabel = "WEST LOOP",
	},
	{
		id = "E259_Airport",
		displayName = "E259 · Airport Express",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 56,
		accel = 13.0,
		bodyColor = { 26, 28, 32 },
		lowerColor = { 245, 246, 248 },
		stripePrimary = { 200, 16, 46 },
		stripeSecondary = { 220, 32, 58 },
		maskColor = { 18, 20, 24 },
		destLabel = "AIRPORT",
	},
	{
		id = "E353_Alpine",
		displayName = "E353 · Alpine Express",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 58,
		accel = 13.5,
		bodyColor = { 248, 248, 250 },
		lowerColor = { 248, 248, 250 },
		stripePrimary = { 92, 62, 138 },
		stripeSecondary = { 164, 138, 202 },
		maskColor = { 28, 31, 36 },
		destLabel = "ALPINE",
	},
	{
		id = "N700S_Supreme",
		displayName = "N700S · Supreme",
		category = "Shinkansen",
		noseStyle = "AeroWingNose",
		maxSpeed = 76,
		accel = 15.5,
		bodyColor = { 250, 251, 254 },
		lowerColor = { 250, 251, 254 },
		stripePrimary = { 0, 64, 148 },
		stripeSecondary = { 0, 64, 148 },
		maskColor = { 22, 32, 46 },
		destLabel = "HIGH SPEED",
	},
	{
		id = "E5_Hayabusa",
		displayName = "E5 · Hayabusa",
		category = "Shinkansen",
		noseStyle = "LongNeedleNose",
		maxSpeed = 80,
		accel = 16.5,
		bodyColor = { 0, 118, 92 },
		lowerColor = { 244, 245, 246 },
		stripePrimary = { 224, 34, 128 },
		stripeSecondary = { 224, 34, 128 },
		maskColor = { 20, 34, 38 },
		destLabel = "NORTHBOUND",
	},
	{
		id = "E6_Komachi",
		displayName = "E6 · Komachi",
		category = "Shinkansen",
		noseStyle = "LongNeedleNose",
		maxSpeed = 78,
		accel = 16.0,
		bodyColor = { 196, 26, 52 },
		lowerColor = { 244, 245, 246 },
		stripePrimary = { 166, 172, 180 },
		stripeSecondary = { 166, 172, 180 },
		maskColor = { 24, 28, 34 },
		destLabel = "AKITA",
	},
	{
		id = "Metro_Bayliner",
		displayName = "Bayliner 400 · Coastal",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 40,
		accel = 12.2,
		bodyColor = { 236, 240, 244 },
		lowerColor = { 236, 240, 244 },
		stripePrimary = { 18, 136, 146 },
		stripeSecondary = { 76, 192, 198 },
		maskColor = { 22, 32, 38 },
		destLabel = "COASTAL",
	},
	{
		id = "Vista_Panorama",
		displayName = "Vista 900 · Panorama",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 60,
		accel = 13.8,
		bodyColor = { 28, 44, 72 },
		lowerColor = { 242, 244, 248 },
		stripePrimary = { 218, 168, 48 },
		stripeSecondary = { 244, 206, 96 },
		maskColor = { 18, 26, 40 },
		destLabel = "PANORAMA",
	},
} :: { TrainModel }

local byId: { [string]: TrainModel } = {}
for _, train in RailModelRules.TRAIN_MODELS do
	byId[train.id] = train
end

function RailModelRules.isTrainModelId(id: any): boolean
	return type(id) == "string" and byId[id] ~= nil
end

function RailModelRules.getTrainModel(id: string?): TrainModel
	return (if id then byId[id] else nil) or byId[RailModelRules.DEFAULT_MODEL_ID]
end

function RailModelRules.partCounts(tier: QualityTier): { [string]: number }
	return COUNTS_BY_TIER[tier] or COUNTS_BY_TIER.Medium
end

return RailModelRules
