--!strict
local FirstCityRules = {}
FirstCityRules.COMPLETE_STEP = 5

export type Advice =
	"Road"
	| "ZoneResidential"
	| "ZoneCommercial"
	| "ZoneIndustrial"
	| "Bulldozer"
	| "SmallPowerPlant"
	| "PowerLine"
	| "WaterTower"
	| "WaterPipe"
	| "SewagePipe"
	| "RoadUpgrade"

function FirstCityRules.advice(s: {
	roads: number,
	homes: number,
	money: number,
	cheapBuild: number,
	income: number,
	powerMissing: number,
	powerGeneration: number,
	waterMissing: number,
	waterGeneration: number,
	sewage: number,
	congestion: number,
	residential: number,
	commercial: number,
	industrial: number,
}): Advice
	if s.money < s.cheapBuild and s.income <= 0 then
		return "Bulldozer"
	elseif s.roads <= 0 then
		return "Road"
	elseif s.homes <= 0 then
		return "ZoneResidential"
	elseif s.powerMissing > 0 then
		return if s.powerGeneration > 0 then "PowerLine" else "SmallPowerPlant"
	elseif s.waterMissing > 0 then
		return if s.waterGeneration > 0 then "WaterPipe" else "WaterTower"
	elseif s.sewage > 0 then
		return "SewagePipe"
	elseif s.congestion >= 70 then
		return "RoadUpgrade"
	elseif s.residential >= s.commercial and s.residential >= s.industrial then
		return "ZoneResidential"
	elseif s.commercial >= s.industrial then
		return "ZoneCommercial"
	end
	return "ZoneIndustrial"
end

function FirstCityRules.step(roads: number, zones: number, homes: number, power: number, water: number): number
	if roads <= 0 then
		return 0
	elseif zones <= 0 then
		return 1
	elseif homes <= 0 then
		return 2
	elseif power <= 0 then
		return 3
	elseif water <= 0 then
		return 4
	end
	return FirstCityRules.COMPLETE_STEP
end

function FirstCityRules.firstHome(eligible: boolean, homes: number, demand: number, minimum: number): boolean
	return eligible and homes == 0 and demand >= minimum
end

--- Resolves initial visual quality without overwriting any saved preference.
--- Missing/nil visualQuality defaults to Medium (2), except a brand-new city on a
--- mobile touch-only client starts on Low (1) and persists once via SetPlayerSettings.
function FirstCityRules.resolveInitialVisualQuality(
	savedQuality: number?,
	isMobile: boolean,
	isNewCity: boolean
): (number, boolean)
	if typeof(savedQuality) == "number" and savedQuality == savedQuality then
		return math.clamp(math.floor(savedQuality), 1, 3), false
	end
	if isNewCity and isMobile then
		return 1, true
	end
	return 2, false
end

function FirstCityRules.placementMessage(message: string): string
	local normalized = string.lower(message)
	if string.find(normalized, "insufficient", 1, true) or string.find(normalized, "not enough money", 1, true) then
		return "Not enough money. Try a smaller build or a cheaper tool."
	elseif
		string.find(normalized, "out of bounds", 1, true) or string.find(normalized, "out of map bounds", 1, true)
	then
		return "Build inside the city limits."
	elseif string.find(normalized, "no valid cells", 1, true) then
		return "Choose empty land beside a road."
	elseif string.find(normalized, "nothing to bulldoze", 1, true) then
		return "There is nothing to remove on this tile."
	elseif string.find(normalized, "occupies cell", 1, true) or string.find(normalized, "footprint", 1, true) then
		return "Something is blocking this tile. Try an empty spot."
	elseif string.find(normalized, "road access", 1, true) then
		return "Connect this spot to a road first."
	elseif string.find(normalized, "invalid zone", 1, true) then
		return "Choose Residential, Commercial, or Industrial zoning."
	elseif string.find(normalized, "too steep", 1, true) or string.find(normalized, "slope", 1, true) then
		return "Terrain is too steep here. Flatten the land or use a bridge."
	elseif string.find(normalized, "curves must stay level", 1, true) then
		return "Curves must stay level with the track they connect to."
	elseif string.find(normalized, "curved", 1, true) then
		return "Elevation ramps must be placed on straight track."
	elseif string.find(normalized, "exceeds max fill area", 1, true) then
		return "This block is too large for 1-click fill — drag a smaller zone instead."
	elseif string.find(normalized, "not enclosed by roads", 1, true) then
		return "Surround this area with roads to use 1-click block fill."
	elseif string.find(normalized, "intersection", 1, true) then
		return "Level crossings need a straight road, not an intersection."
	elseif string.find(normalized, "unlocks at tier", 1, true) then
		return "Grow your city tier to unlock this, or toggle Sandbox Mode in Settings."
	elseif string.find(normalized, "already spawning", 1, true) then
		return "Another train is spawning on this tile — wait a moment."
	elseif string.find(normalized, "longer track", 1, true) then
		return "Extend this track before spawning a longer train."
	elseif string.find(normalized, "station limit", 1, true) then
		return "Maximum station count reached for this city."
	elseif string.find(normalized, "view-only", 1, true) then
		return "The host has set building to view-only. You can still ride or drive trains!"
	elseif string.find(normalized, "only the city host", 1, true) then
		return "Only the city host can change that setting."
	elseif string.find(normalized, "too many requests", 1, true) then
		return "Slow down a moment and try again."
	elseif string.find(normalized, "utilities occupy", 1, true) then
		return "Remove the power or water line here first."
	elseif string.find(normalized, "place at least one station", 1, true) then
		return "Lay track and place a station first before spawning a train."
	elseif string.find(normalized, "invalid rail elevation", 1, true) then
		return "Choose ground level or a valid viaduct elevation step."
	end
	return message
end

function FirstCityRules.nextHint(s: {
	roads: number,
	zones: number,
	homes: number,
	population: number,
	powerMissing: number,
	waterMissing: number,
	sewageMissing: number?,
	civicCount: number,
	devPointsAvailable: number,
	transitRoutes: number,
	activeTrains: number,
}): string
	if s.roads <= 0 then
		return "Start by dragging a Local Road across open terrain from the Roads dock."
	elseif s.zones <= 0 or s.homes <= 0 then
		return "Paint Residential lots beside your road so the first homes move in."
	elseif s.powerMissing > 0 then
		return "Place a Power Plant and link unpowered buildings with Power Lines."
	elseif s.waterMissing > 0 then
		return "Place a Water Tower and connect unwatered buildings with Water Pipes."
	elseif (s.sewageMissing or 0) > 0 then
		return "Place a Sewage Outlet and connect unserved buildings with Sewage Pipes."
	elseif s.population >= 25 and s.civicCount <= 0 then
		return "Place a Clinic or Elementary School from Services to lift city happiness."
	elseif s.devPointsAvailable > 0 then
		return string.format(
			"You have %d Development Point(s) ready — open Progression to unlock a city upgrade!",
			s.devPointsAvailable
		)
	elseif s.population >= 60 and s.transitRoutes <= 0 and s.activeTrains <= 0 then
		return "Open Transit to link neighborhoods with Bus Stops or a passenger rail line."
	end
	return "Expand civic wings in the Inspector or press M to explore at street level."
end

return FirstCityRules
