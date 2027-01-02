--!strict
--[[
	Pure validation for optional rail data and line requests.
	No Roblox APIs so Lune can test it directly.
	Active trains, speeds, drivers, and passengers are transient and never saved.
]]

local RailSaveRules = {}

export type RailSegmentSave = {
	x: number,
	z: number,
	heading: number,
	shape: string,
	elevation: number?,
}

export type RailStationSave = {
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string,
	name: string?,
}

export type RailLineSave = {
	id: string,
	stopAnchors: { { x: number, z: number } },
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number,
	trainModelId: string?,
	carCount: number?,
	ticketPrice: number?,
	servicePattern: ("LOCAL" | "EXPRESS")?,
}

export type RailSaveData = {
	segments: { RailSegmentSave },
	stations: { RailStationSave },
	lines: { RailLineSave },
}

RailSaveRules.VALID_SHAPES = {
	Straight = true,
	CurveLeft = true,
	CurveRight = true,
	LevelCrossing = true,
}

RailSaveRules.VALID_STATION_KINDS = {
	SmallHalt = true,
	ThroughStation = true,
	Terminal = true,
	Depot = true,
}

RailSaveRules.VALID_HEADINGS = {
	[0] = true,
	[90] = true,
	[180] = true,
	[270] = true,
}

local function isFiniteInt(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge and value % 1 == 0
end

local function inCellBounds(value: any, mapCells: number): boolean
	return isFiniteInt(value) and value >= 0 and value < mapCells
end

function RailSaveRules.validLineOptions(trainCount: any, cars: any, fare: any, pattern: any): boolean
	return isFiniteInt(trainCount)
		and trainCount >= 1
		and trainCount <= 3
		and (cars == nil or (isFiniteInt(cars) and cars >= 2 and cars <= 4))
		and (fare == nil or (isFiniteInt(fare) and fare >= 0 and fare <= 20))
		and (pattern == nil or pattern == "LOCAL" or pattern == "EXPRESS")
end

-- Both line commands use the same compact ordered list. Reject the entire
-- request on duplicate, invalid, or excess stops instead of silently pruning.
function RailSaveRules.decodeLineStops(encoded: any, mapCells: number): ({ { x: number, z: number } }?, string?)
	if typeof(encoded) ~= "string" or #encoded > 256 then
		return nil, "Invalid station list"
	end
	local entries = string.split(encoded, ";")
	if #entries < 2 or #entries > 16 then
		return nil, "Select 2 to 16 stations"
	end
	local seen: { [string]: boolean } = {}
	local stops: { { x: number, z: number } } = {}
	for _, pair in entries do
		local sx, sz = string.match(pair, "^(%d+),(%d+)$")
		local x, z = tonumber(sx), tonumber(sz)
		if not x or not z or not inCellBounds(x, mapCells) or not inCellBounds(z, mapCells) then
			return nil, "Invalid station stop coordinates"
		end
		local key = string.format("%d,%d", x, z)
		if seen[key] then
			return nil, "Select each station only once"
		end
		seen[key] = true
		table.insert(stops, { x = x, z = z })
	end
	return stops, nil
end

function RailSaveRules.hasRailData(rail: any): boolean
	if typeof(rail) ~= "table" then
		return rail ~= nil
	end
	for _ in rail do
		if typeof(rail.segments) == "table" and #rail.segments > 0 then
			return true
		end
		if typeof(rail.stations) == "table" and #rail.stations > 0 then
			return true
		end
		if typeof(rail.lines) == "table" and #rail.lines > 0 then
			return true
		end
		-- Any unexpected/non-empty payload still counts as rail data so nothing is silently dropped.
		if rail.segments == nil and rail.stations == nil and rail.lines == nil then
			return true
		end
	end
	return false
end

function RailSaveRules.canLoadRail(rail: any, featureEnabled: boolean): boolean
	return featureEnabled or not RailSaveRules.hasRailData(rail)
end

function RailSaveRules.validate(
	rail: any,
	mapCells: number,
	maxSegments: number,
	maxStations: number,
	maxLines: number,
	isValidModelId: ((string) -> boolean)?
): (RailSaveData?, string?)
	if rail == nil then
		return nil, nil
	end
	if typeof(rail) ~= "table" then
		return nil, "Rail save data must be a table"
	end
	if
		(rail.segments ~= nil and typeof(rail.segments) ~= "table")
		or (rail.stations ~= nil and typeof(rail.stations) ~= "table")
		or (rail.lines ~= nil and typeof(rail.lines) ~= "table")
	then
		return nil, "Rail save sections must be arrays"
	end

	local rawSegments = rail.segments or {}
	local rawStations = rail.stations or {}
	local rawLines = rail.lines or {}

	if #rawSegments > maxSegments then
		return nil, "Rail segment count exceeds cap"
	end
	if #rawStations > maxStations then
		return nil, "Rail station count exceeds cap"
	end
	if #rawLines > maxLines then
		return nil, "Rail line count exceeds cap"
	end

	local segments: { RailSegmentSave } = {}
	local seenSeg: { [string]: boolean } = {}
	for _, seg in rawSegments do
		if typeof(seg) ~= "table" then
			return nil, "Rail segment must be a table"
		end
		if
			not inCellBounds(seg.x, mapCells)
			or not inCellBounds(seg.z, mapCells)
			or not RailSaveRules.VALID_HEADINGS[seg.heading]
			or typeof(seg.shape) ~= "string"
			or not RailSaveRules.VALID_SHAPES[seg.shape]
		then
			return nil, "Rail segment has invalid coordinates, heading, or shape"
		end
		local elevation: number? = nil
		if seg.elevation ~= nil then
			if not isFiniteInt(seg.elevation) or seg.elevation < 0 or seg.elevation > 2 then
				return nil, "Rail segment has invalid elevation"
			end
			elevation = seg.elevation
		end
		local key = seg.x .. "," .. seg.z .. "," .. seg.heading
		if seenSeg[key] then
			return nil, "Duplicate rail segment"
		end
		seenSeg[key] = true
		table.insert(segments, {
			x = seg.x,
			z = seg.z,
			heading = seg.heading,
			shape = seg.shape,
			elevation = elevation,
		})
	end

	local stations: { RailStationSave } = {}
	local stationAnchors: { [string]: boolean } = {}
	for _, st in rawStations do
		if typeof(st) ~= "table" then
			return nil, "Rail station must be a table"
		end
		if
			not inCellBounds(st.anchorX, mapCells)
			or not inCellBounds(st.anchorZ, mapCells)
			or not RailSaveRules.VALID_HEADINGS[st.heading]
			or typeof(st.kind) ~= "string"
			or not RailSaveRules.VALID_STATION_KINDS[st.kind]
		then
			return nil, "Rail station has invalid anchor, heading, or kind"
		end
		local anchorKey = st.anchorX .. "," .. st.anchorZ
		if stationAnchors[anchorKey] then
			return nil, "Duplicate rail station anchor"
		end
		stationAnchors[anchorKey] = true
		local stationName: string? = nil
		if typeof(st.name) == "string" then
			local trimmed = string.match(st.name, "^%s*(.-)%s*$") or ""
			if #trimmed >= 1 and #trimmed <= 32 then
				stationName = trimmed
			end
		end
		table.insert(stations, {
			anchorX = st.anchorX,
			anchorZ = st.anchorZ,
			heading = st.heading,
			kind = st.kind,
			name = stationName,
		})
	end

	local lines: { RailLineSave } = {}
	local seenLines: { [string]: boolean } = {}
	for _, line in rawLines do
		if typeof(line) ~= "table" then
			return nil, "Rail line must be a table"
		end
		if
			typeof(line.id) ~= "string"
			or #line.id < 1
			or #line.id > 40
			or string.match(line.id, "%S") == nil
			or seenLines[line.id]
		then
			return nil, "Rail line id is missing, too long, or duplicate"
		end
		seenLines[line.id] = true
		if typeof(line.stopAnchors) ~= "table" or #line.stopAnchors < 2 or #line.stopAnchors > 16 then
			return nil, "Rail line must have 2 to 16 stops"
		end
		if
			not RailSaveRules.validLineOptions(line.trainCount, line.carCount, line.ticketPrice, line.servicePattern)
			or not isFiniteInt(line.dwellSeconds)
			or line.dwellSeconds < 3
			or line.dwellSeconds > 30
			or not isFiniteInt(line.headwaySeconds)
			or line.headwaySeconds < 30
			or line.headwaySeconds > 600
		then
			return nil, "Rail line has invalid fleet, fare, service pattern or timetable"
		end
		if
			line.trainModelId ~= nil
			and (typeof(line.trainModelId) ~= "string" or #line.trainModelId < 1 or #line.trainModelId > 40)
		then
			return nil, "Rail line has invalid trainModelId"
		end
		if line.trainModelId ~= nil and isValidModelId ~= nil and not isValidModelId(line.trainModelId) then
			return nil, "Rail line references unknown trainModelId"
		end
		local stops: { { x: number, z: number } } = {}
		local seenStops: { [string]: boolean } = {}
		for _, stop in line.stopAnchors do
			if typeof(stop) ~= "table" or not inCellBounds(stop.x, mapCells) or not inCellBounds(stop.z, mapCells) then
				return nil, "Rail line stop anchor out of bounds"
			end
			local sk = stop.x .. "," .. stop.z
			if not stationAnchors[sk] then
				return nil, "Rail line references missing station"
			end
			if seenStops[sk] then
				return nil, "Rail line has duplicate stop"
			end
			seenStops[sk] = true
			table.insert(stops, { x = stop.x, z = stop.z })
		end
		table.insert(lines, {
			id = line.id,
			stopAnchors = stops,
			trainCount = line.trainCount,
			dwellSeconds = line.dwellSeconds,
			headwaySeconds = line.headwaySeconds,
			trainModelId = line.trainModelId,
			carCount = line.carCount,
			ticketPrice = line.ticketPrice,
			servicePattern = line.servicePattern,
		})
	end

	if #segments == 0 and #stations == 0 and #lines == 0 then
		return nil, nil
	end

	return {
		segments = segments,
		stations = stations,
		lines = lines,
	}, nil
end

export type LinePreset = {
	id: string,
	label: string,
	trainModelId: string,
	carCount: number,
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number,
	ticketPrice: number,
	servicePattern: "LOCAL" | "EXPRESS",
}

RailSaveRules.LINE_PRESETS = {
	CommuterLocal = {
		id = "CommuterLocal",
		label = "Commuter Local",
		trainModelId = "E235_Yamanote",
		carCount = 4,
		trainCount = 2,
		dwellSeconds = 6,
		headwaySeconds = 20,
		ticketPrice = 4,
		servicePattern = "LOCAL",
	},
	SuburbanRapid = {
		id = "SuburbanRapid",
		label = "Suburban Rapid",
		trainModelId = "E233_Chuo",
		carCount = 4,
		trainCount = 2,
		dwellSeconds = 5,
		headwaySeconds = 18,
		ticketPrice = 6,
		servicePattern = "LOCAL",
	},
	AirportExpress = {
		id = "AirportExpress",
		label = "Airport Express",
		trainModelId = "E259_Airport",
		carCount = 4,
		trainCount = 1,
		dwellSeconds = 4,
		headwaySeconds = 24,
		ticketPrice = 10,
		servicePattern = "EXPRESS",
	},
	ShinkansenBullet = {
		id = "ShinkansenBullet",
		label = "Shinkansen Bullet",
		trainModelId = "N700S_Supreme",
		carCount = 4,
		trainCount = 1,
		dwellSeconds = 5,
		headwaySeconds = 28,
		ticketPrice = 16,
		servicePattern = "EXPRESS",
	},
	IndustrialFreight = {
		id = "IndustrialFreight",
		label = "Industrial Freight",
		trainModelId = "Freight",
		carCount = 4,
		trainCount = 1,
		dwellSeconds = 8,
		headwaySeconds = 32,
		ticketPrice = 0,
		servicePattern = "LOCAL",
	},
} :: { [string]: LinePreset }

function RailSaveRules.getLinePreset(id: string): LinePreset?
	return RailSaveRules.LINE_PRESETS[id]
end

function RailSaveRules.estimateLineCapacityPerHour(carCount: number, trainCount: number, headwaySec: number): number
	local hw = math.max(5, headwaySec)
	local cars = math.max(1, math.floor(carCount))
	local trains = math.max(1, math.floor(trainCount))
	local tripsPerHour = 3600 / hw
	return math.floor(tripsPerHour * cars * 24 * math.min(trains, 3))
end

function RailSaveRules.validateTicketPrice(price: any): (boolean, number)
	if isFiniteInt(price) and price >= 0 and price <= 20 then
		return true, price
	end
	return false, 4
end

function RailSaveRules.validateCarCount(cars: any, maxCars: number?): (boolean, number)
	local cap = if maxCars and maxCars >= 2 then math.floor(maxCars) else 4
	if isFiniteInt(cars) and cars >= 2 and cars <= cap then
		return true, cars
	end
	return false, 2
end

function RailSaveRules.validateDwellSeconds(dwell: any): (boolean, number)
	if typeof(dwell) == "number" and dwell == dwell and dwell >= 3 and dwell <= 30 then
		return true, dwell
	end
	return false, 6
end

function RailSaveRules.validateHeadwaySeconds(headway: any): (boolean, number)
	if typeof(headway) == "number" and headway == headway and headway >= 8 and headway <= 120 then
		return true, headway
	end
	return false, 20
end

function RailSaveRules.summarizeNetwork(railData: RailSaveData?): {
	segments: number,
	stations: number,
	lines: number,
}
	if not railData then
		return { segments = 0, stations = 0, lines = 0 }
	end
	return {
		segments = #railData.segments,
		stations = #railData.stations,
		lines = #railData.lines,
	}
end

function RailSaveRules.isExpressEligible(stopCount: number): boolean
	return isFiniteInt(stopCount) and stopCount >= 3
end

function RailSaveRules.defaultServicePattern(modelId: string?): "LOCAL" | "EXPRESS"
	if typeof(modelId) == "string" then
		if
			string.find(modelId, "N700", 1, true) ~= nil
			or string.find(modelId, "E5_", 1, true) ~= nil
			or string.find(modelId, "E6_", 1, true) ~= nil
			or string.find(modelId, "E7_", 1, true) ~= nil
			or string.find(modelId, "E259", 1, true) ~= nil
			or string.find(modelId, "Series500", 1, true) ~= nil
		then
			return "EXPRESS"
		end
	end
	return "LOCAL"
end

return RailSaveRules
