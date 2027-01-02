--!strict
--[[
	Pure 4-season climate & temperature cycle.
	60 in-game days per year (15 days per season), starting in Spring on Day 1.
	Zero Roblox APIs so Lune can test directly.
]]

local CitySeasonRules = {}

export type SeasonId = "Spring" | "Summer" | "Autumn" | "Winter"

export type SeasonInfo = {
	id: SeasonId,
	name: string,
	dayInSeason: number,
	daysPerSeason: number,
	temperatureC: number,
	tourismMult: number,
	utilityDemandMult: number,
	tint: { number },
	snowPrecip: boolean,
}

CitySeasonRules.DAYS_PER_SEASON = 15

local ORDER: { SeasonId } = { "Spring", "Summer", "Autumn", "Winter" }

local SEASON_META: {
	[SeasonId]: {
		name: string,
		baseTempC: number,
		tourismMult: number,
		tint: { number },
	},
} =
	{
		Spring = {
			name = "Spring",
			baseTempC = 15,
			tourismMult = 1.05,
			tint = { 1.0, 1.0, 1.0 },
		},
		Summer = {
			name = "Summer",
			baseTempC = 26,
			tourismMult = 1.15,
			tint = { 1.02, 1.0, 0.97 },
		},
		Autumn = {
			name = "Autumn",
			baseTempC = 12,
			tourismMult = 0.96,
			tint = { 1.03, 0.98, 0.93 },
		},
		Winter = {
			name = "Winter",
			baseTempC = -1,
			tourismMult = 0.88,
			tint = { 0.94, 0.97, 1.04 },
		},
	}

local WEATHER_TEMP_DELTA: { [string]: number } = {
	Clear = 1.5,
	Cloudy = -1.0,
	Fog = -1.5,
	Rain = -2.0,
	Storm = -4.0,
}

local function cleanNum(n: number?, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function CitySeasonRules.resolveSeason(day: number, dayPhase: number?, weatherId: string?): SeasonInfo
	local d = math.max(1, math.floor(cleanNum(day, 1)))
	local per = CitySeasonRules.DAYS_PER_SEASON
	local zeroDay = d - 1
	local seasonIdx = (math.floor(zeroDay / per) % #ORDER) + 1
	local id = ORDER[seasonIdx]
	local dayInSeason = (zeroDay % per) + 1
	local meta = SEASON_META[id]

	local phase = math.clamp(cleanNum(dayPhase, 0.35), 0, 1)
	local diurnal = -math.cos((phase - 0.58) * 2 * math.pi) * 4.5
	local weatherDelta = if typeof(weatherId) == "string" then (WEATHER_TEMP_DELTA[weatherId] or 0) else 0
	local temp = math.floor((meta.baseTempC + diurnal + weatherDelta) * 10 + 0.5) / 10

	return {
		id = id,
		name = meta.name,
		dayInSeason = dayInSeason,
		daysPerSeason = per,
		temperatureC = temp,
		tourismMult = meta.tourismMult,
		utilityDemandMult = CitySeasonRules.utilityDemandMultiplier(id),
		tint = table.clone(meta.tint),
		snowPrecip = id == "Winter" and temp <= 2,
	}
end

function CitySeasonRules.weatherWeightMultiplier(seasonId: SeasonId, weatherId: string): number
	if seasonId == "Winter" then
		if weatherId == "Cloudy" or weatherId == "Fog" then
			return 1.8
		elseif weatherId == "Storm" then
			return 1.5
		elseif weatherId == "Rain" then
			return 1.3
		end
		return 0.65
	elseif seasonId == "Summer" then
		if weatherId == "Clear" then
			return 1.8
		elseif weatherId == "Fog" then
			return 0.45
		elseif weatherId == "Rain" then
			return 0.65
		end
		return 0.9
	elseif seasonId == "Autumn" then
		if weatherId == "Rain" or weatherId == "Fog" then
			return 1.5
		elseif weatherId == "Cloudy" then
			return 1.3
		end
		return 0.85
	end
	-- Spring
	if weatherId == "Rain" then
		return 1.4
	elseif weatherId == "Clear" then
		return 1.2
	end
	return 1.0
end

--- Seasonal utility demand multiplier for winter heating and summer cooling.
function CitySeasonRules.utilityDemandMultiplier(seasonId: SeasonId): number
	if seasonId == "Winter" then
		return 1.12
	elseif seasonId == "Summer" then
		return 1.10
	end
	return 1.0
end

return table.freeze(CitySeasonRules)
