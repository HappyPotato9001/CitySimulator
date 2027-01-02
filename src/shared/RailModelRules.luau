--!strict
--[[
	Pure Part budgets, tier reductions, and deterministic livery rules for trains,
	tracks, halts, and level crossings. Zero Roblox APIs so Lune can test directly.
]]

local RailModelRules = {}

export type QualityTier = "Low" | "Medium" | "High" | "Far"
export type TrainStyle = "Commuter" | "Express" | "Subway" | "Freight"
export type SeatStyle = "LongitudinalBench" | "TransverseExpress" | "ShinkansenRecliner" | "PanoramaLounge"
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
	trailer = { Far = 4, Low = 28, Medium = 48, High = 64 },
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
	Low = 56,
	Medium = 94,
	High = 128,
} :: TierBudget

RailModelRules.TRACK_GEOMETRY = {
	GAUGE = 4.8,
	GAUGE_HALF = 2.4,
	BALLAST_HEIGHT = 0.48,
	BALLAST_Y = 0.24,
	SLEEPER_HEIGHT = 0.16,
	SLEEPER_Y = 0.56,
	RAIL_HEIGHT = 0.32,
	RAIL_Y = 0.80,
	RAIL_WIDTH = 0.30,
	RAIL_TOP_Y = 0.96,
	TRAIN_HALF_WIDTH = 5.4,
	TRAIN_TOP_Y = 14.2,
	CATENARY_MAST_X = -7.0,
	CATENARY_MAST_HEIGHT = 16.2,
	CATENARY_ARM_Y = 15.2,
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
	{
		name = "SunsetCoral",
		body = { 238, 234, 228 },
		stripe = { 214, 92, 74 },
		roof = { 168, 172, 178 },
		accent = { 235, 168, 148 },
	},
	{
		name = "AlpineGlacier",
		body = { 236, 240, 244 },
		stripe = { 46, 128, 178 },
		roof = { 174, 184, 196 },
		accent = { 198, 220, 238 },
	},
	{
		name = "SakuraRose",
		body = { 242, 236, 238 },
		stripe = { 206, 108, 142 },
		roof = { 178, 174, 180 },
		accent = { 236, 190, 206 },
	},
	{
		name = "HarborGold",
		body = { 228, 232, 234 },
		stripe = { 196, 148, 38 },
		roof = { 158, 166, 174 },
		accent = { 230, 196, 98 },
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
		powerCar = 25,
		trailer = 28,
		freightLoco = 22,
		flatcar = 15,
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
	Freight = {
		name = "MistAmber",
		body = { 226, 152, 26 },
		stripe = { 42, 46, 52 },
		roof = { 54, 58, 64 },
		accent = { 240, 174, 42 },
	},
}

function RailModelRules.liveryForStyle(style: TrainStyle, _seed: number): Livery
	return passengerLiveries[style] or passengerLiveries.Freight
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
		maxSpeed = 52,
		accel = 16.5,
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
		maxSpeed = 56,
		accel = 17.5,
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
		maxSpeed = 52,
		accel = 17.0,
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
		maxSpeed = 56,
		accel = 16.5,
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
		maxSpeed = 54,
		accel = 17.0,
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
		maxSpeed = 76,
		accel = 19.5,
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
		maxSpeed = 80,
		accel = 20.5,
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
		maxSpeed = 114,
		accel = 24.0,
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
		maxSpeed = 128,
		accel = 27.0,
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
		maxSpeed = 120,
		accel = 25.5,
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
		maxSpeed = 58,
		accel = 17.5,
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
		maxSpeed = 84,
		accel = 21.0,
		bodyColor = { 28, 44, 72 },
		lowerColor = { 242, 244, 248 },
		stripePrimary = { 218, 168, 48 },
		stripeSecondary = { 244, 206, 96 },
		maskColor = { 18, 26, 40 },
		destLabel = "PANORAMA",
	},
	{
		id = "Metro_NightSleeper",
		displayName = "Starlight 700 · Night Sleeper",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 86,
		accel = 20.0,
		bodyColor = { 20, 30, 56 },
		lowerColor = { 24, 34, 62 },
		stripePrimary = { 226, 186, 86 },
		stripeSecondary = { 246, 220, 138 },
		maskColor = { 14, 20, 36 },
		destLabel = "SLEEPER",
	},
	{
		id = "Shinkansen_Apex",
		displayName = "Apex 900 · Mag-Aero",
		category = "Shinkansen",
		noseStyle = "LongNeedleNose",
		maxSpeed = 134,
		accel = 28.0,
		bodyColor = { 240, 246, 252 },
		lowerColor = { 226, 234, 242 },
		stripePrimary = { 0, 194, 214 },
		stripeSecondary = { 82, 226, 240 },
		maskColor = { 18, 28, 42 },
		destLabel = "SUPER EXPRESS",
	},
	{
		id = "E231_Sobu",
		displayName = "E231-500 · Sobu",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 52,
		accel = 16.0,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 242, 206, 24 },
		stripeSecondary = { 255, 228, 86 },
		maskColor = { 26, 28, 32 },
		destLabel = "LOCAL",
	},
	{
		id = "E233_Saikyo",
		displayName = "E233-7000 · Saikyo",
		category = "Commuter",
		noseStyle = "SlopedCommuter",
		maxSpeed = 56,
		accel = 17.5,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 0, 148, 88 },
		stripeSecondary = { 46, 184, 122 },
		maskColor = { 22, 28, 30 },
		destLabel = "COMMUTER RAPID",
	},
	{
		id = "E233_Keiyo",
		displayName = "E233-5000 · Keiyo",
		category = "Commuter",
		noseStyle = "SlopedCommuter",
		maxSpeed = 56,
		accel = 17.5,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 208, 36, 56 },
		stripeSecondary = { 236, 76, 92 },
		maskColor = { 28, 24, 28 },
		destLabel = "BAYSIDE",
	},
	{
		id = "E235_Joban",
		displayName = "E235-600 · Joban",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 58,
		accel = 18.0,
		bodyColor = silver,
		lowerColor = silver,
		stripePrimary = { 0, 158, 122 },
		stripeSecondary = { 112, 214, 182 },
		maskColor = { 20, 28, 28 },
		destLabel = "SPECIAL RAPID",
	},
	{
		id = "Series205_Harbor",
		displayName = "205 Series · Harbor Classic",
		category = "Commuter",
		noseStyle = "FlatCommuter",
		maxSpeed = 48,
		accel = 15.0,
		bodyColor = { 206, 212, 216 },
		lowerColor = { 206, 212, 216 },
		stripePrimary = { 132, 92, 62 },
		stripeSecondary = { 214, 178, 92 },
		maskColor = { 34, 32, 30 },
		destLabel = "HARBOR",
	},
	{
		id = "E261_Sapphire",
		displayName = "E261 · Sapphire Coastal",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 82,
		accel = 21.0,
		bodyColor = { 24, 58, 108 },
		lowerColor = { 236, 240, 246 },
		stripePrimary = { 84, 174, 224 },
		stripeSecondary = { 196, 224, 244 },
		maskColor = { 18, 28, 44 },
		destLabel = "COASTAL LTD",
	},
	{
		id = "E657_Hitachi",
		displayName = "E657 · Hitachi Express",
		category = "LimitedExpress",
		noseStyle = "ExpressCab",
		maxSpeed = 84,
		accel = 21.5,
		bodyColor = { 246, 242, 238 },
		lowerColor = { 246, 242, 238 },
		stripePrimary = { 186, 62, 74 },
		stripeSecondary = { 226, 118, 128 },
		maskColor = { 26, 24, 30 },
		destLabel = "LIMITED EXP",
	},
	{
		id = "E7_Kagayaki",
		displayName = "E7 · Kagayaki",
		category = "Shinkansen",
		noseStyle = "AeroWingNose",
		maxSpeed = 122,
		accel = 25.5,
		bodyColor = { 246, 246, 244 },
		lowerColor = { 246, 246, 244 },
		stripePrimary = { 0, 82, 162 },
		stripeSecondary = { 188, 134, 56 },
		maskColor = { 20, 32, 52 },
		destLabel = "HOKURIKU",
	},
	{
		id = "N700A_Nozomi",
		displayName = "N700A · Nozomi",
		category = "Shinkansen",
		noseStyle = "AeroWingNose",
		maxSpeed = 118,
		accel = 24.5,
		bodyColor = { 248, 249, 252 },
		lowerColor = { 248, 249, 252 },
		stripePrimary = { 0, 74, 158 },
		stripeSecondary = { 48, 122, 206 },
		maskColor = { 20, 30, 44 },
		destLabel = "NOZOMI",
	},
	{
		id = "Series500_Aero",
		displayName = "500 Series · Aero Tube",
		category = "Shinkansen",
		noseStyle = "LongNeedleNose",
		maxSpeed = 130,
		accel = 26.5,
		bodyColor = { 204, 212, 222 },
		lowerColor = { 204, 212, 222 },
		stripePrimary = { 36, 78, 156 },
		stripeSecondary = { 216, 222, 232 },
		maskColor = { 22, 32, 48 },
		destLabel = "AERO BULLET",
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

function RailModelRules.seatStyleForModel(design: TrainModel?, style: TrainStyle?): SeatStyle
	if design then
		if design.category == "Shinkansen" then
			return "ShinkansenRecliner"
		elseif design.id == "Vista_Panorama" then
			return "PanoramaLounge"
		elseif design.category == "LimitedExpress" then
			return "TransverseExpress"
		end
	elseif style == "Express" then
		return "ShinkansenRecliner"
	end
	return "LongitudinalBench"
end

function RailModelRules.partCounts(tier: QualityTier): { [string]: number }
	return COUNTS_BY_TIER[tier] or COUNTS_BY_TIER.Medium
end

export type FleetCategory = "All" | "Commuter" | "Express" | "Bullet" | "Metro" | "Freight"

export type FleetChoice = {
	id: string,
	displayName: string,
	shortName: string,
	category: FleetCategory,
	categoryLabel: string,
	trainType: TrainStyle,
	modelId: string?,
	maxSpeed: number?,
	bodyColor: Rgb,
	lowerColor: Rgb,
	stripePrimary: Rgb,
	stripeSecondary: Rgb,
}

export type FleetCategoryInfo = {
	id: FleetCategory,
	label: string,
}

RailModelRules.FLEET_CATEGORIES = {
	{ id = "All", label = "All" },
	{ id = "Commuter", label = "Commuter" },
	{ id = "Express", label = "Express" },
	{ id = "Bullet", label = "Bullet" },
	{ id = "Metro", label = "Metro" },
	{ id = "Freight", label = "Freight" },
} :: { FleetCategoryInfo }

local CATEGORY_SPECS: {
	{
		sourceCategory: string,
		fleetCategory: FleetCategory,
		categoryLabel: string,
		trainType: TrainStyle,
	}
} =
	{
		{ sourceCategory = "Commuter", fleetCategory = "Commuter", categoryLabel = "Commuter", trainType = "Commuter" },
		{
			sourceCategory = "LimitedExpress",
			fleetCategory = "Express",
			categoryLabel = "Express",
			trainType = "Express",
		},
		{ sourceCategory = "Shinkansen", fleetCategory = "Bullet", categoryLabel = "Bullet", trainType = "Express" },
	}

local FLEET_CHOICES: { FleetChoice } = {}
for _, spec in CATEGORY_SPECS do
	for _, model in RailModelRules.TRAIN_MODELS do
		if model.category == spec.sourceCategory then
			local short = string.split(model.displayName, " · ")[1] or model.displayName
			table.insert(FLEET_CHOICES, {
				id = model.id,
				displayName = model.displayName,
				shortName = short,
				category = spec.fleetCategory,
				categoryLabel = spec.categoryLabel,
				trainType = spec.trainType,
				modelId = model.id,
				maxSpeed = model.maxSpeed,
				bodyColor = model.bodyColor,
				lowerColor = model.lowerColor,
				stripePrimary = model.stripePrimary,
				stripeSecondary = model.stripeSecondary,
			})
		end
	end
end

local STYLE_EXTRAS: {
	{
		style: TrainStyle,
		shortName: string,
		category: FleetCategory,
		categoryLabel: string,
		stripePrimary: Rgb,
		stripeSecondary: Rgb,
	}
} =
	{
		{
			style = "Subway",
			shortName = "Marunouchi",
			category = "Metro",
			categoryLabel = "Metro",
			stripePrimary = { 214, 48, 58 },
			stripeSecondary = { 248, 242, 226 },
		},
		{
			style = "Freight",
			shortName = "Freight",
			category = "Freight",
			categoryLabel = "Freight",
			stripePrimary = { 226, 152, 26 },
			stripeSecondary = { 54, 58, 64 },
		},
	}

for _, extra in STYLE_EXTRAS do
	local liv = RailModelRules.liveryForStyle(extra.style, 0)
	table.insert(FLEET_CHOICES, {
		id = extra.style,
		displayName = RailModelRules.DISPLAY_NAMES[extra.style],
		shortName = extra.shortName,
		category = extra.category,
		categoryLabel = extra.categoryLabel,
		trainType = extra.style,
		modelId = nil,
		maxSpeed = nil,
		bodyColor = liv.body,
		lowerColor = liv.body,
		stripePrimary = extra.stripePrimary,
		stripeSecondary = extra.stripeSecondary,
	})
end

local fleetById: { [string]: FleetChoice } = {}
local fleetIndexById: { [string]: number } = {}
for idx, choice in FLEET_CHOICES do
	fleetById[choice.id] = choice
	fleetIndexById[choice.id] = idx
end

export type FreightCargoKind = "Intermodal" | "Tanker" | "Timber" | "SteelCoil"

local FREIGHT_CARGO_VARIANTS: { FreightCargoKind } = { "Intermodal", "Tanker", "Timber", "SteelCoil" }

--[[ Deterministically selects freight flatcar cargo variety without adding extra Parts. ]]
function RailModelRules.freightCargoVariant(seed: number): FreightCargoKind
	if typeof(seed) ~= "number" or seed ~= seed or math.abs(seed) >= math.huge then
		return "Intermodal"
	end
	local norm = math.abs(math.floor(seed))
	return FREIGHT_CARGO_VARIANTS[(norm % #FREIGHT_CARGO_VARIANTS) + 1]
end

--[[ Returns fleet choices filtered by category, or all 16 choices when omitted / "All". ]]
function RailModelRules.getFleetChoices(category: FleetCategory?): { FleetChoice }
	local out: { FleetChoice } = {}
	local wantAll = category == nil or category == "All"
	for _, choice in FLEET_CHOICES do
		if wantAll or choice.category == category then
			table.insert(out, choice)
		end
	end
	return out
end

--[[ Resolves the active FleetChoice from an optional model ID and train style, defaulting to E235_Yamanote. ]]
function RailModelRules.getFleetChoice(modelId: string?, trainType: string?): FleetChoice
	if modelId and fleetById[modelId] then
		return fleetById[modelId]
	end
	if trainType and fleetById[trainType] then
		return fleetById[trainType]
	end
	return FLEET_CHOICES[1]
end

--[[ Steps forward or backward through all fleet choices with wraparound. ]]
function RailModelRules.cycleFleetChoice(currentModelId: string?, currentTrainType: string?, delta: number): FleetChoice
	local current = RailModelRules.getFleetChoice(currentModelId, currentTrainType)
	local idx = fleetIndexById[current.id] or 1
	local step = if delta < 0 then -1 else 1
	local nextIdx = ((idx - 1 + step) % #FLEET_CHOICES) + 1
	return FLEET_CHOICES[nextIdx]
end

return RailModelRules
