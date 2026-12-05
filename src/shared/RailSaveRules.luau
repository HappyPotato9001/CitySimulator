--!strict
--[[
	Pure save validation and lazy-schema gating for optional rail data (schema v6).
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
}

export type RailLineSave = {
	id: string,
	stopAnchors: { { x: number, z: number } },
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number,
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
	maxLines: number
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
		table.insert(stations, {
			anchorX = st.anchorX,
			anchorZ = st.anchorZ,
			heading = st.heading,
			kind = st.kind,
		})
	end

	local lines: { RailLineSave } = {}
	local seenLines: { [string]: boolean } = {}
	for _, line in rawLines do
		if typeof(line) ~= "table" then
			return nil, "Rail line must be a table"
		end
		if typeof(line.id) ~= "string" or #line.id < 1 or #line.id > 40 or seenLines[line.id] then
			return nil, "Rail line id is missing, too long, or duplicate"
		end
		seenLines[line.id] = true
		if typeof(line.stopAnchors) ~= "table" or #line.stopAnchors < 2 or #line.stopAnchors > 16 then
			return nil, "Rail line must have 2 to 16 stops"
		end
		if
			not isFiniteInt(line.trainCount)
			or line.trainCount < 1
			or line.trainCount > 2
			or not isFiniteInt(line.dwellSeconds)
			or line.dwellSeconds < 3
			or line.dwellSeconds > 30
			or not isFiniteInt(line.headwaySeconds)
			or line.headwaySeconds < 30
			or line.headwaySeconds > 600
		then
			return nil, "Rail line has invalid trainCount, dwellSeconds, or headwaySeconds"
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

return RailSaveRules
