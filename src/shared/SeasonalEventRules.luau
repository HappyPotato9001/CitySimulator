--!strict
--[[
	Pure seasonal city events (heatwave, cold snap, blackout). Transient, never saved.
	Zero Roblox APIs so Lune can test directly.
]]

local SeasonalEventRules = {}

export type EventId =
	"Heatwave"
	| "ColdSnap"
	| "HeavySnowstorm"
	| "SpringFestival"
	| "AutumnHarvestFair"
	| "TechBoom"
	| "Blackout"
	| "Earthquake"
	| "CherryBlossomRush"
	| "SummerFireworks"
	| "TyphoonAdvisory"
	| "WinterIllumination"
	| "GoldenWeekSurge"
	| "RailHeritageDay"

export type EventDef = {
	id: EventId,
	title: string,
	message: string,
	durationTicks: number,
	-- Share of buildings affected (0-1) and the activity multiplier cap applied to them.
	affectedShare: number,
	activityCap: number,
	happinessDelta: number,
	-- Chance per eligible roll (after grace period and cooldown).
	chance: number,
}

SeasonalEventRules.EVENTS = {
	Heatwave = {
		id = "Heatwave",
		title = "Heatwave",
		message = "A heatwave is straining the power grid. Add generation or enable Clean Air to keep homes cool.",
		durationTicks = 3,
		affectedShare = 0.2,
		activityCap = 0.6,
		happinessDelta = -3,
		chance = 0.03,
	},
	ColdSnap = {
		id = "ColdSnap",
		title = "Cold Snap",
		message = "A cold snap is raising heating demand. Check power coverage before the freeze deepens.",
		durationTicks = 3,
		affectedShare = 0.15,
		activityCap = 0.7,
		happinessDelta = -2,
		chance = 0.03,
	},
	Blackout = {
		id = "Blackout",
		title = "Rolling Blackout",
		message = "Rolling blackouts hit some blocks. More power plants or substations will prevent repeats.",
		durationTicks = 2,
		affectedShare = 0.25,
		activityCap = 0.3,
		happinessDelta = -4,
		chance = 0.015,
	},
	Earthquake = {
		id = "Earthquake",
		title = "Minor Earthquake",
		message = "A minor tremor rattled foundations. Services are inspecting affected blocks.",
		durationTicks = 2,
		affectedShare = 0.22,
		activityCap = 0.55,
		happinessDelta = -5,
		chance = 0.012,
	},
	SpringFestival = {
		id = "SpringFestival",
		title = "Spring Blossom Festival",
		message = "Citizens are celebrating the Spring Blossom Festival across city parks (+5 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 5,
		chance = 0.035,
	},
	AutumnHarvestFair = {
		id = "AutumnHarvestFair",
		title = "Autumn Harvest Fair",
		message = "The Autumn Harvest Fair is drawing cheerful crowds to local shops (+4 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 4,
		chance = 0.035,
	},
	HeavySnowstorm = {
		id = "HeavySnowstorm",
		title = "Blizzard Advisory",
		message = "Heavy snowfall is slowing commutes. Keep power and transit running until the storm clears.",
		durationTicks = 3,
		affectedShare = 0.18,
		activityCap = 0.65,
		happinessDelta = -3,
		chance = 0.025,
	},
	TechBoom = {
		id = "TechBoom",
		title = "Local Tech Boom",
		message = "Local startups are expanding — civic optimism is surging (+4 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 4,
		chance = 0.018,
	},
	CherryBlossomRush = {
		id = "CherryBlossomRush",
		title = "Cherry Blossom Rush",
		message = "Visitors are flocking to city parks and rail lines for blossom viewing (+5 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 5,
		chance = 0.03,
	},
	SummerFireworks = {
		id = "SummerFireworks",
		title = "Harbor Fireworks Night",
		message = "Evening crowds are packing waterfront stations for the fireworks finale (+5 happiness).",
		durationTicks = 2,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 5,
		chance = 0.03,
	},
	TyphoonAdvisory = {
		id = "TyphoonAdvisory",
		title = "Typhoon Advisory",
		message = "High winds and heavy rain are slowing commutes — smooth braking earns storm bonuses.",
		durationTicks = 2,
		affectedShare = 0.2,
		activityCap = 0.65,
		happinessDelta = -3,
		chance = 0.018,
	},
	WinterIllumination = {
		id = "WinterIllumination",
		title = "Winter Illumination",
		message = "Glowing avenues and station plazas brighten winter evenings (+4 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 4,
		chance = 0.03,
	},
	GoldenWeekSurge = {
		id = "GoldenWeekSurge",
		title = "Holiday Travel Surge",
		message = "Express trains are packed with holiday travelers — extra ticket demand citywide (+4 happiness).",
		durationTicks = 3,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 4,
		chance = 0.025,
	},
	RailHeritageDay = {
		id = "RailHeritageDay",
		title = "Rail Heritage Day",
		message = "Railfans are riding every line across the city (+5 happiness).",
		durationTicks = 2,
		affectedShare = 0,
		activityCap = 1,
		happinessDelta = 5,
		chance = 0.025,
	},
} :: { [string]: EventDef }

local ORDER: { EventId } = {
	"Heatwave",
	"ColdSnap",
	"HeavySnowstorm",
	"SpringFestival",
	"AutumnHarvestFair",
	"TechBoom",
	"Blackout",
	"Earthquake",
	"CherryBlossomRush",
	"SummerFireworks",
	"TyphoonAdvisory",
	"WinterIllumination",
	"GoldenWeekSurge",
	"RailHeritageDay",
}

--- Which events are possible in a season.
function SeasonalEventRules.eligible(seasonId: string): { EventId }
	local out: { EventId } = {}
	for _, id in ORDER do
		if (id == "Heatwave" or id == "SummerFireworks") and seasonId ~= "Summer" then
			continue
		end
		if (id == "ColdSnap" or id == "HeavySnowstorm" or id == "WinterIllumination") and seasonId ~= "Winter" then
			continue
		end
		if
			(id == "SpringFestival" or id == "CherryBlossomRush" or id == "GoldenWeekSurge")
			and seasonId ~= "Spring"
		then
			continue
		end
		if
			(id == "AutumnHarvestFair" or id == "TyphoonAdvisory" or id == "RailHeritageDay")
			and seasonId ~= "Autumn"
		then
			continue
		end
		table.insert(out, id)
	end
	return out
end

function SeasonalEventRules.isPositive(eventId: string): boolean
	local def = SeasonalEventRules.EVENTS[eventId]
	return def ~= nil and def.happinessDelta >= 0
end

function SeasonalEventRules.ridershipMult(eventId: string): number
	if eventId == "GoldenWeekSurge" or eventId == "RailHeritageDay" then
		return 1.5
	elseif eventId == "CherryBlossomRush" or eventId == "SummerFireworks" or eventId == "SpringFestival" then
		return 1.35
	elseif eventId == "AutumnHarvestFair" or eventId == "WinterIllumination" then
		return 1.25
	end
	return 1.0
end

function SeasonalEventRules.weatherSeverity(eventId: string): number
	if eventId == "Earthquake" or eventId == "TyphoonAdvisory" then
		return 0.9
	elseif eventId == "HeavySnowstorm" or eventId == "Blackout" then
		return 0.75
	elseif eventId == "Heatwave" or eventId == "ColdSnap" then
		return 0.5
	end
	return 0
end

function SeasonalEventRules.getEventSummary(eventId: string): string
	local def = SeasonalEventRules.EVENTS[eventId]
	if not def then
		return "No active seasonal event"
	end
	return string.format("%s (%+d happy, %d ticks)", def.title, def.happinessDelta, def.durationTicks)
end

--- Deterministic pick: `roll` in [0,1). Returns nil when nothing triggers.
function SeasonalEventRules.pick(seasonId: string, roll: number): EventDef?
	local r = math.clamp(roll, 0, 0.999999)
	local acc = 0
	for _, id in SeasonalEventRules.eligible(seasonId) do
		local def = SeasonalEventRules.EVENTS[id]
		acc += def.chance
		if r < acc then
			return def
		end
	end
	return nil
end

return table.freeze(SeasonalEventRules)
