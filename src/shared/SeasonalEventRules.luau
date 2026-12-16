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
}

--- Which events are possible in a season.
function SeasonalEventRules.eligible(seasonId: string): { EventId }
	local out: { EventId } = {}
	for _, id in ORDER do
		if id == "Heatwave" and seasonId ~= "Summer" then
			continue
		end
		if (id == "ColdSnap" or id == "HeavySnowstorm") and seasonId ~= "Winter" then
			continue
		end
		if id == "SpringFestival" and seasonId ~= "Spring" then
			continue
		end
		if id == "AutumnHarvestFair" and seasonId ~= "Autumn" then
			continue
		end
		table.insert(out, id)
	end
	return out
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
