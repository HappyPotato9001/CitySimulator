--!strict
--[[
	Pure active rotating contracts and dynamic event multiplier rules
	(rush hour, festivals, rain/snowstorm driving modifiers).
	Zero Roblox APIs so Lune can test directly.
]]

local ContractRules = {}

export type ContractCategory = "City" | "Rail" | "Event"
export type ContractMetric =
	"districtsConnectedByRail"
	| "onTimeStops"
	| "passengersCarried"
	| "perfectStopStreak"
	| "rainRushHourStops"
	| "populationDelta"
	| "stationsBuilt"
	| "happyTickCount"

export type ContractDef = {
	id: string,
	category: ContractCategory,
	title: string,
	description: string,
	metric: ContractMetric,
	target: number,
	rewardMoney: number,
	rewardCityXp: number,
	rewardDriverXp: number,
}

export type ActiveContract = {
	id: string,
	category: ContractCategory,
	title: string,
	description: string,
	metric: ContractMetric,
	target: number,
	progress: number,
	rewardMoney: number,
	rewardCityXp: number,
	rewardDriverXp: number,
	completed: boolean,
}

export type DynamicModifiers = {
	rushHourActive: boolean,
	rushHourLabel: string?,
	boardingMult: number,
	fareMult: number,
	brakeGripMult: number,
	weatherBonusMult: number,
	hazardousWeather: boolean,
}

ContractRules.CATALOG = {
	-- City contracts
	{
		id = "city_districts_rail",
		category = "City",
		title = "District Rail Link",
		description = "Connect 2 districts or stations with an active rail line.",
		metric = "districtsConnectedByRail",
		target = 2,
		rewardMoney = 4_500,
		rewardCityXp = 120,
		rewardDriverXp = 0,
	},
	{
		id = "city_station_expansion",
		category = "City",
		title = "Station Expansion",
		description = "Have at least 3 rail stations serving the city.",
		metric = "stationsBuilt",
		target = 3,
		rewardMoney = 6_000,
		rewardCityXp = 150,
		rewardDriverXp = 0,
	},
	{
		id = "city_growth_sprint",
		category = "City",
		title = "Neighborhood Growth",
		description = "Welcome 30 new residents to your city.",
		metric = "populationDelta",
		target = 30,
		rewardMoney = 5_000,
		rewardCityXp = 140,
		rewardDriverXp = 0,
	},
	-- Rail contracts
	{
		id = "rail_ontime_5",
		category = "Rail",
		title = "Punctual Service",
		description = "Complete 5 on-time station stops.",
		metric = "onTimeStops",
		target = 5,
		rewardMoney = 3_500,
		rewardCityXp = 90,
		rewardDriverXp = 120,
	},
	{
		id = "rail_carry_80",
		category = "Rail",
		title = "Commuter Wave",
		description = "Carry 80 passengers across your rail lines.",
		metric = "passengersCarried",
		target = 80,
		rewardMoney = 4_000,
		rewardCityXp = 110,
		rewardDriverXp = 100,
	},
	{
		id = "rail_perfect_3",
		category = "Rail",
		title = "Precision Engineer",
		description = "Hit a streak of 3 Perfect berth stops.",
		metric = "perfectStopStreak",
		target = 3,
		rewardMoney = 5_500,
		rewardCityXp = 120,
		rewardDriverXp = 180,
	},
	-- Event contracts
	{
		id = "event_rain_rush",
		category = "Event",
		title = "Storm Rush Driver",
		description = "Complete 2 smooth stops during Rain, Storm, or Snow.",
		metric = "rainRushHourStops",
		target = 2,
		rewardMoney = 6_500,
		rewardCityXp = 160,
		rewardDriverXp = 220,
	},
	{
		id = "event_happy_streak",
		category = "Event",
		title = "Civic Pride",
		description = "Keep city happiness at 60+ for 3 simulation updates.",
		metric = "happyTickCount",
		target = 3,
		rewardMoney = 4_000,
		rewardCityXp = 130,
		rewardDriverXp = 60,
	},
} :: { ContractDef }

local BY_CATEGORY: { [ContractCategory]: { ContractDef } } = {
	City = {},
	Rail = {},
	Event = {},
}
for _, def in ContractRules.CATALOG do
	table.insert(BY_CATEGORY[def.category], def)
end

local function makeActive(def: ContractDef): ActiveContract
	return {
		id = def.id,
		category = def.category,
		title = def.title,
		description = def.description,
		metric = def.metric,
		target = def.target,
		progress = 0,
		rewardMoney = def.rewardMoney,
		rewardCityXp = def.rewardCityXp,
		rewardDriverXp = def.rewardDriverXp,
		completed = false,
	}
end

function ContractRules.pickInitialContracts(): { ActiveContract }
	return {
		makeActive(BY_CATEGORY.City[1]),
		makeActive(BY_CATEGORY.Rail[1]),
		makeActive(BY_CATEGORY.Event[1]),
	}
end

function ContractRules.replaceCompleted(
	activeList: { ActiveContract },
	completedId: string,
	seed: number?
): { ActiveContract }
	local out: { ActiveContract } = {}
	local activeIds: { [string]: boolean } = {}
	for _, c in activeList do
		if c.id ~= completedId then
			activeIds[c.id] = true
		end
	end
	local s = math.max(1, math.floor(seed or 1))
	for _, c in activeList do
		if c.id ~= completedId then
			table.insert(out, c)
		else
			local pool = BY_CATEGORY[c.category]
			local picked: ContractDef = pool[1]
			for offset = 1, #pool do
				local idx = ((s + offset - 1) % #pool) + 1
				local cand = pool[idx]
				if cand.id ~= completedId and not activeIds[cand.id] then
					picked = cand
					break
				end
			end
			activeIds[picked.id] = true
			table.insert(out, makeActive(picked))
		end
	end
	return out
end

function ContractRules.evaluateProgress(contract: ActiveContract, metricValue: number): (ActiveContract, boolean)
	local cleanVal = if typeof(metricValue) == "number" and metricValue == metricValue
		then math.max(0, math.floor(metricValue))
		else 0
	local nextProgress = math.min(contract.target, math.max(contract.progress, cleanVal))
	local justCompleted = not contract.completed and nextProgress >= contract.target
	local updated: ActiveContract = {
		id = contract.id,
		category = contract.category,
		title = contract.title,
		description = contract.description,
		metric = contract.metric,
		target = contract.target,
		progress = nextProgress,
		rewardMoney = contract.rewardMoney,
		rewardCityXp = contract.rewardCityXp,
		rewardDriverXp = contract.rewardDriverXp,
		completed = contract.completed or nextProgress >= contract.target,
	}
	return updated, justCompleted
end

function ContractRules.computeDynamicModifiers(
	timeOfDayHours: number?,
	weatherId: string?,
	activeEventId: string?
): DynamicModifiers
	local hour = if typeof(timeOfDayHours) == "number" and timeOfDayHours == timeOfDayHours
		then (timeOfDayHours % 24)
		else 12
	local weather = if typeof(weatherId) == "string" then weatherId else "Clear"
	local ev = if typeof(activeEventId) == "string" then activeEventId else ""

	local morningRush = hour >= 7 and hour < 9.5
	local eveningRush = hour >= 16.5 and hour < 19.5
	local rushHourActive = morningRush or eveningRush
	local rushHourLabel: string? = if morningRush
		then "Morning Rush Hour"
		elseif eveningRush then "Evening Rush Hour"
		else nil

	local boardingMult = 1.0
	local fareMult = 1.0
	if rushHourActive then
		boardingMult *= 1.6
		fareMult *= 1.25
	end
	if ev == "SpringFestival" or ev == "AutumnHarvestFair" or ev == "TourismBoom" or ev == "VisitorSeason" then
		boardingMult *= 1.8
		fareMult *= 1.15
	end

	local hazardous = weather == "Rain" or weather == "Storm" or weather == "Snow" or ev == "HeavySnowstorm"
	local brakeGripMult = if hazardous then 0.85 else 1.0
	local weatherBonusMult = if hazardous then 1.35 else 1.0

	return {
		rushHourActive = rushHourActive,
		rushHourLabel = rushHourLabel,
		boardingMult = boardingMult,
		fareMult = fareMult,
		brakeGripMult = brakeGripMult,
		weatherBonusMult = weatherBonusMult,
		hazardousWeather = hazardous,
	}
end

return table.freeze(ContractRules)
