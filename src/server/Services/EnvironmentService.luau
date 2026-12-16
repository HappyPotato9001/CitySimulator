--!strict
--[[
	Phase 10 — authoritative day-phase + weather state.
	Client EnvironmentController applies Lighting / particles.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CitySeasonRules = require(ReplicatedStorage.Shared.CitySeasonRules)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local EnvironmentService = {}

local dayPhase = 0.35 -- start mid-morning
local currentDay = 1
local weatherId = "Clear"
local weatherTicksLeft = 8
local manualOverride: string? = nil
local roadSpeedMult = 1
local remotes: any = nil
local connection: RBXScriptConnection? = nil
local paused = false
local cycleSpeed = 1 -- scales day progression

local function pickWeather(): string
	if manualOverride and VisualConfig.WEATHER[manualOverride] then
		return manualOverride
	end
	local season = CitySeasonRules.resolveSeason(currentDay, dayPhase, weatherId)
	local total = 0
	for id, def in VisualConfig.WEATHER do
		total += def.weight * CitySeasonRules.weatherWeightMultiplier(season.id, id)
	end
	local r = math.random() * total
	for id, def in VisualConfig.WEATHER do
		r -= def.weight * CitySeasonRules.weatherWeightMultiplier(season.id, id)
		if r <= 0 then
			return id
		end
	end
	return "Clear"
end

local function applyWeatherStats()
	local def = VisualConfig.WEATHER[weatherId] or VisualConfig.WEATHER.Clear
	roadSpeedMult = def.roadSpeedMult
end

local function broadcast()
	if remotes and remotes.EnvironmentUpdated then
		remotes.EnvironmentUpdated:FireAllClients(EnvironmentService.getSnapshot())
	end
end

function EnvironmentService.init(remoteMap: any?)
	remotes = remoteMap
	dayPhase = 0.35
	currentDay = 1
	weatherId = "Clear"
	weatherTicksLeft = 8
	manualOverride = nil
	paused = false
	cycleSpeed = 1
	applyWeatherStats()

	if connection then
		connection:Disconnect()
	end
	local accum = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		if paused then
			return
		end
		local period = math.max(30, VisualConfig.DAY_SECONDS_REAL / math.max(cycleSpeed, 0.25))
		dayPhase = (dayPhase + dt / period) % 1
		accum += dt
		if accum >= 2 then
			accum = 0
			broadcast()
		end
	end)
	debugLog("[EnvironmentService] Day/night + weather ready")
end

function EnvironmentService.setPaused(p: boolean)
	paused = p
end

function EnvironmentService.setCycleSpeed(mult: number)
	cycleSpeed = math.clamp(mult, 0.25, 4)
end

function EnvironmentService.getDayPhase(): number
	return dayPhase
end

function EnvironmentService.isNight(): boolean
	return dayPhase >= VisualConfig.NIGHT_START or dayPhase < VisualConfig.NIGHT_END
end

function EnvironmentService.shouldStreetlightsOn(): boolean
	return dayPhase >= VisualConfig.STREETLIGHT_ON_FROM or dayPhase < VisualConfig.STREETLIGHT_ON_TO
end

function EnvironmentService.getWeatherId(): string
	return weatherId
end

function EnvironmentService.getRoadSpeedMult(): number
	return roadSpeedMult
end

--- Multiplier for tourism arrivals (1 = neutral).
function EnvironmentService.getTourismMult(): number
	local def = VisualConfig.WEATHER[weatherId] or VisualConfig.WEATHER.Clear
	local season = CitySeasonRules.resolveSeason(currentDay, dayPhase, weatherId)
	return (def.tourismMult or 1) * season.tourismMult
end

--- Small happiness target adjustment from weather (points).
function EnvironmentService.getHappinessDelta(): number
	local def = VisualConfig.WEATHER[weatherId] or VisualConfig.WEATHER.Clear
	return def.happinessDelta or 0
end

function EnvironmentService.getActiveEffects(): { string }
	local def = VisualConfig.WEATHER[weatherId] or VisualConfig.WEATHER.Clear
	local effects = {}
	if def.roadSpeedMult < 0.99 then
		table.insert(effects, string.format("Road speeds ×%.2f", def.roadSpeedMult))
	end
	if math.abs((def.tourismMult or 1) - 1) > 0.02 then
		table.insert(effects, string.format("Tourism ×%.2f", def.tourismMult))
	end
	if (def.happinessDelta or 0) ~= 0 then
		table.insert(effects, string.format("Mood %+d", def.happinessDelta))
	end
	if def.visibility < 0.7 then
		table.insert(effects, "Reduced visibility")
	end
	return effects
end

function EnvironmentService.setManualWeather(id: string?): Types.ActionResult
	if id == nil or id == "" or id == "Auto" then
		manualOverride = nil
		return { ok = true, message = "Weather set to automatic" }
	end
	if not VisualConfig.WEATHER[id] then
		return { ok = false, message = "Unknown weather" }
	end
	manualOverride = id
	weatherId = id
	local def = VisualConfig.WEATHER[id]
	weatherTicksLeft = math.floor((def.minTicks + def.maxTicks) / 2)
	applyWeatherStats()
	broadcast()
	return { ok = true, message = "Weather: " .. def.displayName }
end

--- Called once per city sim tick for weather duration / rolls.
function EnvironmentService.simulationTick(simSpeed: number, day: number?)
	if typeof(day) == "number" then
		currentDay = math.max(1, math.floor(day))
	end
	cycleSpeed = math.max(0.25, simSpeed)
	if manualOverride then
		weatherId = manualOverride
		applyWeatherStats()
		broadcast()
		return
	end
	weatherTicksLeft -= 1
	if weatherTicksLeft <= 0 then
		weatherId = pickWeather()
		local def = VisualConfig.WEATHER[weatherId]
		weatherTicksLeft = math.random(def.minTicks, def.maxTicks)
		applyWeatherStats()
		if remotes and remotes.Notify and weatherId ~= "Clear" and weatherId ~= "Cloudy" then
			remotes.Notify:FireAllClients("Weather: " .. def.displayName, "info")
		end
	end
	broadcast()
end

function EnvironmentService.getSnapshot(): Types.EnvironmentSnapshot
	local def = VisualConfig.WEATHER[weatherId] or VisualConfig.WEATHER.Clear
	local season = CitySeasonRules.resolveSeason(currentDay, dayPhase, weatherId)
	return {
		dayPhase = math.floor(dayPhase * 1000) / 1000,
		isNight = EnvironmentService.isNight(),
		streetlightsOn = EnvironmentService.shouldStreetlightsOn(),
		weatherId = weatherId,
		weatherName = def.displayName,
		roadSpeedMult = roadSpeedMult,
		rainRate = def.rainRate,
		fogEnd = def.fogEnd,
		brightness = def.brightness,
		wind = def.wind,
		visibility = def.visibility,
		ambient = { def.ambient.R, def.ambient.G, def.ambient.B },
		outdoorAmbient = { def.outdoorAmbient.R, def.outdoorAmbient.G, def.outdoorAmbient.B },
		ticksLeft = weatherTicksLeft,
		manualOverride = manualOverride ~= nil,
		seasonId = season.id,
		seasonName = season.name,
		temperatureC = season.temperatureC,
		snowPrecip = season.snowPrecip,
	}
end

function EnvironmentService.exportState(): { weatherId: string?, dayPhase: number?, cycleSpeed: number? }
	return {
		weatherId = if manualOverride then manualOverride else nil,
		dayPhase = dayPhase,
		cycleSpeed = cycleSpeed,
	}
end

function EnvironmentService.restoreState(raw: any)
	if typeof(raw) ~= "table" then
		return
	end
	if typeof(raw.dayPhase) == "number" then
		dayPhase = math.clamp(raw.dayPhase, 0, 0.999)
	end
	if typeof(raw.cycleSpeed) == "number" then
		cycleSpeed = math.clamp(raw.cycleSpeed, 0.25, 4)
	end
	if typeof(raw.weatherId) == "string" and VisualConfig.WEATHER[raw.weatherId] then
		manualOverride = raw.weatherId
		weatherId = raw.weatherId
		applyWeatherStats()
	end
end

return EnvironmentService
