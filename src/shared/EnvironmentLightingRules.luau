--!strict
--[[
	Pure night/dusk/dawn/fog lighting calculations (zero Roblox APIs for Lune).
	Keeps night, dusk/dawn transitions, Fog, and Storm clearly readable.
]]

local EnvironmentLightingRules = {}

export type LightingInput = {
	dayPhase: number,
	dayNightEnabled: boolean,
	weatherEnabled: boolean,
	weatherId: string,
	baseBrightness: number,
	baseAmbient: { number },
	baseOutdoorAmbient: { number },
	baseFogEnd: number,
	clearBrightness: number,
	clearAmbient: { number },
	clearOutdoorAmbient: { number },
	clearFogEnd: number,
}

export type LightingOutput = {
	clockTime: number,
	nightFactor: number,
	brightness: number,
	ambient: { number },
	outdoorAmbient: { number },
	colorShiftTop: { number },
	exposureCompensation: number,
	fogColor: { number },
	fogStart: number,
	fogEnd: number,
}

EnvironmentLightingRules.NIGHT_MIN_BRIGHTNESS = 1.8
EnvironmentLightingRules.NIGHT_MIN_AMBIENT = { 122 / 255, 134 / 255, 154 / 255 }
EnvironmentLightingRules.NIGHT_MIN_OUTDOOR_AMBIENT = { 142 / 255, 158 / 255, 182 / 255 }
EnvironmentLightingRules.NIGHT_COLOR_SHIFT_TOP = { 175 / 255, 198 / 255, 238 / 255 }
EnvironmentLightingRules.NIGHT_EXPOSURE_COMPENSATION = 0.25
EnvironmentLightingRules.NIGHT_MIN_FOG_END = 1600

EnvironmentLightingRules.DAY_MIN_FOG_END = 1200
EnvironmentLightingRules.DAY_MIN_BRIGHTNESS = 1.15
EnvironmentLightingRules.DAY_MIN_AMBIENT = { 72 / 255, 80 / 255, 96 / 255 }
EnvironmentLightingRules.DAY_MIN_OUTDOOR_AMBIENT = { 92 / 255, 102 / 255, 120 / 255 }

local DAY_FOG_COLORS: { [string]: { number } } = {
	Fog = { 188 / 255, 198 / 255, 210 / 255 },
	Storm = { 125 / 255, 136 / 255, 154 / 255 },
	HeavyRain = { 142 / 255, 154 / 255, 170 / 255 },
	Rain = { 160 / 255, 172 / 255, 188 / 255 },
	Cloudy = { 176 / 255, 186 / 255, 200 / 255 },
	Clear = { 196 / 255, 212 / 255, 232 / 255 },
}

local NIGHT_FOG_COLORS: { [string]: { number } } = {
	Fog = { 78 / 255, 92 / 255, 118 / 255 },
	Storm = { 62 / 255, 74 / 255, 98 / 255 },
	HeavyRain = { 62 / 255, 74 / 255, 98 / 255 },
}
local DEFAULT_NIGHT_FOG = { 56 / 255, 70 / 255, 96 / 255 }

local function isFinite(n: number): boolean
	return typeof(n) == "number" and n == n and n > -math.huge and n < math.huge
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function lerpColor(a: { number }, b: { number }, t: number): { number }
	return {
		lerp(a[1] or 0, b[1] or 0, t),
		lerp(a[2] or 0, b[2] or 0, t),
		lerp(a[3] or 0, b[3] or 0, t),
	}
end

local function maxColor(a: { number }, b: { number }): { number }
	return {
		math.max(a[1] or 0, b[1] or 0),
		math.max(a[2] or 0, b[2] or 0),
		math.max(a[3] or 0, b[3] or 0),
	}
end

function EnvironmentLightingRules.nightFactorFromClock(clockTime: number): number
	local clock = if isFinite(clockTime) then clockTime % 24 else 14.5
	if clock >= 7.0 and clock <= 17.0 then
		return 0
	elseif clock > 17.0 and clock < 18.75 then
		return (clock - 17.0) / 1.75
	elseif clock >= 18.75 or clock <= 5.25 then
		return 1
	else
		return (7.0 - clock) / 1.75
	end
end

function EnvironmentLightingRules.fogColorForWeather(weatherId: string, nightFactor: number): { number }
	local t = math.clamp(if isFinite(nightFactor) then nightFactor else 0, 0, 1)
	local dayColor = DAY_FOG_COLORS[weatherId] or DAY_FOG_COLORS.Clear
	local nightColor = NIGHT_FOG_COLORS[weatherId] or DEFAULT_NIGHT_FOG
	return lerpColor(dayColor, nightColor, t)
end

function EnvironmentLightingRules.computeLighting(input: LightingInput): LightingOutput
	if not input.dayNightEnabled then
		local fogEnd = if input.weatherEnabled
			then math.max(EnvironmentLightingRules.DAY_MIN_FOG_END, input.baseFogEnd)
			else input.clearFogEnd
		local fogColor = if input.weatherEnabled
			then EnvironmentLightingRules.fogColorForWeather(input.weatherId, 0)
			else EnvironmentLightingRules.fogColorForWeather("Clear", 0)
		return {
			clockTime = 14.5,
			nightFactor = 0,
			brightness = input.clearBrightness,
			ambient = { input.clearAmbient[1], input.clearAmbient[2], input.clearAmbient[3] },
			outdoorAmbient = {
				input.clearOutdoorAmbient[1],
				input.clearOutdoorAmbient[2],
				input.clearOutdoorAmbient[3],
			},
			colorShiftTop = { 0, 0, 0 },
			exposureCompensation = 0,
			fogColor = fogColor,
			fogStart = fogEnd * 0.25,
			fogEnd = fogEnd,
		}
	end

	local phase = if isFinite(input.dayPhase) then input.dayPhase % 1 else 0.35
	local clockTime = phase * 24
	local nightFactor = EnvironmentLightingRules.nightFactorFromClock(clockTime)
	local weatherFactor = if input.weatherEnabled then 1 else 0.3

	local dayBrightness =
		math.max(EnvironmentLightingRules.DAY_MIN_BRIGHTNESS, input.baseBrightness * (0.7 + 0.3 * weatherFactor))
	local nightBrightness = math.max(EnvironmentLightingRules.NIGHT_MIN_BRIGHTNESS, input.baseBrightness * 0.75)
	local brightness = lerp(dayBrightness, nightBrightness, nightFactor)

	local rawAmb = if input.weatherEnabled then input.baseAmbient else input.clearAmbient
	local rawOut = if input.weatherEnabled then input.baseOutdoorAmbient else input.clearOutdoorAmbient
	local dayAmb = maxColor(rawAmb, EnvironmentLightingRules.DAY_MIN_AMBIENT)
	local dayOut = maxColor(rawOut, EnvironmentLightingRules.DAY_MIN_OUTDOOR_AMBIENT)
	local nightAmb = maxColor(rawAmb, EnvironmentLightingRules.NIGHT_MIN_AMBIENT)
	local nightOut = maxColor(rawOut, EnvironmentLightingRules.NIGHT_MIN_OUTDOOR_AMBIENT)

	local ambient = lerpColor(dayAmb, nightAmb, nightFactor)
	local outdoorAmbient = lerpColor(dayOut, nightOut, nightFactor)
	local colorShiftTop = lerpColor({ 0, 0, 0 }, EnvironmentLightingRules.NIGHT_COLOR_SHIFT_TOP, nightFactor)
	local exposureCompensation = EnvironmentLightingRules.NIGHT_EXPOSURE_COMPENSATION * nightFactor

	local fogEnd: number
	local fogStart: number
	local fogColor: { number }
	if input.weatherEnabled then
		local dayFogEnd = math.max(EnvironmentLightingRules.DAY_MIN_FOG_END, input.baseFogEnd)
		local nightFogEnd = math.max(EnvironmentLightingRules.NIGHT_MIN_FOG_END, input.baseFogEnd)
		fogEnd = lerp(dayFogEnd, nightFogEnd, nightFactor)
		fogStart = fogEnd * lerp(0.25, 0.28, nightFactor)
		fogColor = EnvironmentLightingRules.fogColorForWeather(input.weatherId, nightFactor)
	else
		fogEnd = input.clearFogEnd
		fogStart = fogEnd * 0.28
		fogColor = EnvironmentLightingRules.fogColorForWeather("Clear", nightFactor)
	end

	return {
		clockTime = clockTime,
		nightFactor = nightFactor,
		brightness = brightness,
		ambient = ambient,
		outdoorAmbient = outdoorAmbient,
		colorShiftTop = colorShiftTop,
		exposureCompensation = exposureCompensation,
		fogColor = fogColor,
		fogStart = fogStart,
		fogEnd = fogEnd,
	}
end

return EnvironmentLightingRules
