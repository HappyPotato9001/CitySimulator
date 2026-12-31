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
	elseif string.find(normalized, "curved", 1, true) then
		return "Elevation ramps must be placed on straight track."
	elseif string.find(normalized, "intersection", 1, true) then
		return "Level crossings need a straight road, not an intersection."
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
