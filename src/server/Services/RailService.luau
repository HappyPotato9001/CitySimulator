--!strict
--[[
	Server-authoritative rail track, station, and line state.
	Maintains a separate rail graph and cell reservation table (never touches road A*).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailSaveRules = require(ReplicatedStorage.Shared.RailSaveRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local BuildingService = require(script.Parent.BuildingService)
local EconomyService = require(script.Parent.EconomyService)
local RailSimulationService = require(script.Parent.RailSimulationService)
local RoadService = require(script.Parent.RoadService)
local UtilityService = require(script.Parent.UtilityService)
local ZoningService = require(script.Parent.ZoningService)

local RailService = {}

local segments: { RailSaveRules.RailSegmentSave } = {}
local stations: { RailSaveRules.RailStationSave } = {}
local lines: { RailSaveRules.RailLineSave } = {}
local reservedCells: { [string]: string } = {}
local segmentCenters: { [string]: string } = {}
local modelsByTag: { [string]: Model } = {}
local graphRevision = 0

local function ensureRailFolder(): Folder
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local folder = parent:FindFirstChild("Rail")
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = "Rail"
	created.Parent = parent
	return created
end

local function spawnSegmentModel(tag: string, x: number, z: number, heading: number, shape: string, elevation: number?)
	if modelsByTag[tag] then
		modelsByTag[tag]:Destroy()
	end
	local elev = math.clamp(elevation or 0, 0, 2)
	local model = if shape == "LevelCrossing"
		then RailModelKit.buildLevelCrossing("Medium")
		else RailModelKit.buildTrackSegment(shape, "Medium", elev)
	model.Name = tag
	model:SetAttribute("RailShape", shape)
	model:SetAttribute("RailElevation", elev)
	local ax, az, ay = RailPlacementRules.placementAnchor(x, z, heading, "Segment", elev)
	local world = GridUtil.gridToWorld(ax, az, ay)
	model:PivotTo(CFrame.new(world) * CFrame.Angles(0, -math.rad(heading), 0))
	model.Parent = ensureRailFolder()
	modelsByTag[tag] = model
end

local function spawnStationModel(tag: string, anchorX: number, anchorZ: number, heading: number, kind: string?)
	if modelsByTag[tag] then
		modelsByTag[tag]:Destroy()
	end
	local seed = anchorX * 31 + anchorZ
	local model = if kind == "ThroughStation"
		then RailModelKit.buildThroughStation(seed, "Medium")
		elseif kind == "Terminal" then RailModelKit.buildTerminal(seed, "Medium")
		else RailModelKit.buildSmallHalt(seed, "Medium")
	model.Name = tag
	local ax, az, _ = RailPlacementRules.placementAnchor(anchorX, anchorZ, heading, "Station")
	local ox, oy, oz = RailPlacementRules.stationPivotOffset(kind)
	local worldCenter = GridUtil.gridToWorld(ax, az, 0)
	model:PivotTo(CFrame.new(worldCenter) * CFrame.Angles(0, -math.rad(heading), 0) * CFrame.new(ox, oy, oz))
	model.Parent = ensureRailFolder()
	modelsByTag[tag] = model
end

local function destroyModel(tag: string)
	local model = modelsByTag[tag]
	if model then
		model:Destroy()
		modelsByTag[tag] = nil
	end
end

local function isFiniteInt(value: any): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge and value % 1 == 0
end

local function cellKey(x: number, z: number): string
	return x .. "," .. z
end

local function hasConflict(
	cells: { RailPlacementRules.Cell },
	externalOccupied: { [string]: any }?,
	allowRoad: boolean?,
	allowAdjacentTracks: boolean?
): boolean
	for _, cell in cells do
		local tag = reservedCells[cellKey(cell.x, cell.z)]
		if tag then
			if not allowAdjacentTracks or string.sub(tag, 1, 4) == "stn:" then
				return true
			end
		end
	end
	if externalOccupied then
		local extOk = RailPlacementRules.checkOverlap(cells, externalOccupied)
		if not extOk then
			return true
		end
	end
	for _, cell in cells do
		if
			(not allowRoad and RoadService.hasRoad(cell.x, cell.z))
			or ZoningService.getZone(cell.x, cell.z) ~= nil
			or BuildingService.getBuildingAt(cell.x, cell.z) ~= nil
			or UtilityService.getFacilityAt(cell.x, cell.z) ~= nil
		then
			return true
		end
	end
	return false
end

local function reserveFootprint(cells: { RailPlacementRules.Cell }, ownerTag: string)
	for _, cell in cells do
		reservedCells[cellKey(cell.x, cell.z)] = ownerTag
	end
end

local function releaseTag(ownerTag: string)
	for key, tag in reservedCells do
		if tag == ownerTag then
			reservedCells[key] = nil
		end
	end
	for key, tag in segmentCenters do
		if tag == ownerTag then
			segmentCenters[key] = nil
		end
	end
end

function RailService.init()
	RailService.clearAll()
end

function RailService.clearAll()
	for _, model in modelsByTag do
		model:Destroy()
	end
	modelsByTag = {}
	segments = {}
	stations = {}
	lines = {}
	reservedCells = {}
	segmentCenters = {}
	graphRevision += 1
	RailSimulationService.clearAll()
end

function RailService.getGraphRevision(): number
	return graphRevision
end

function RailService.isCellReserved(x: number, z: number): boolean
	return reservedCells[cellKey(x, z)] ~= nil
end

local function insertSegment(
	x: number,
	z: number,
	heading: number,
	shape: string,
	externalOccupied: { [string]: any }?,
	deferSync: boolean?,
	elevation: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local elev = elevation or 0
	if
		not isFiniteInt(x)
		or not isFiniteInt(z)
		or not RailPlacementRules.VALID_HEADINGS[heading]
		or typeof(shape) ~= "string"
		or not RailPlacementRules.VALID_SHAPES[shape]
		or not RailPlacementRules.isValidElevation(elev)
	then
		return { ok = false, message = "Invalid rail track parameters" }
	end
	if #segments >= SaveConfig.MAX_RAIL_SEGMENTS then
		return { ok = false, message = "Rail segment limit reached" }
	end

	local hasRoadHere = RoadService.hasRoad(x, z)
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	local roadParallel = hasRoadHere
		and (RoadService.hasRoad(x + fx, z + fz) or RoadService.hasRoad(x - fx, z - fz))
		and not (RoadService.hasRoad(x + rx, z + rz) or RoadService.hasRoad(x - rx, z - rz))
	local effectiveShape, shapeOk, shapeErr =
		RailPlacementRules.resolveShapeForRoad(shape, hasRoadHere, roadParallel, elev)
	if not shapeOk then
		return { ok = false, message = shapeErr or "Cannot cross road here" }
	end

	local candRef: RailPlacementRules.SegmentRef = { x = x, z = z, heading = heading, shape = effectiveShape }
	for _, existing in segments do
		if RailPlacementRules.areConnected(candRef, existing :: any) then
			if not RailPlacementRules.isSlopeValid(elev, existing.elevation) then
				return { ok = false, message = "Elevation step too steep (max 1 level per track)" }
			end
		end
	end

	local cells = RailPlacementRules.segmentFootprint(x, z, heading, effectiveShape)
	if not RailPlacementRules.inBounds(cells, Config.MAP_CELLS) then
		return { ok = false, message = "Track footprint goes outside the map" }
	end
	if segmentCenters[cellKey(x, z)] then
		return { ok = false, message = "A rail track already occupies this cell" }
	end
	local allowRoad = effectiveShape == "LevelCrossing" or RailPlacementRules.allowsRoadOverpass(elev)
	if hasConflict(cells, externalOccupied, allowRoad, true) then
		return { ok = false, message = "Space is occupied by another road, building, or station" }
	end

	local cost = RailPlacementRules.COSTS[effectiveShape] or 0
	if cost > 0 and not EconomyService.trySpend(cost, "rail_segment_" .. effectiveShape) then
		return { ok = false, message = string.format("Need $%d to build track", cost) }
	end

	local tag = string.format("seg:%d,%d,%d", x, z, heading)
	reserveFootprint(cells, tag)
	segmentCenters[cellKey(x, z)] = tag
	table.insert(segments, {
		x = x,
		z = z,
		heading = heading,
		shape = effectiveShape,
		elevation = if elev > 0 then elev else nil,
	})
	spawnSegmentModel(tag, x, z, heading, effectiveShape, elev)
	if not deferSync then
		RailSimulationService.syncShuttleForStations(stations, segments)
		graphRevision += 1
	end
	return {
		ok = true,
		message = if effectiveShape == "LevelCrossing"
			then "Level crossing placed"
			elseif elev >= 1 then string.format("Elevated rail (L%d) placed", elev)
			else "Rail track placed",
	}
end

function RailService.placeSegment(
	x: number,
	z: number,
	heading: number,
	shape: string,
	externalOccupied: { [string]: any }?,
	elevation: number?
): Types.ActionResult
	return insertSegment(x, z, heading, shape, externalOccupied, false, elevation)
end

function RailService.placeSegmentChain(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	fallbackHeading: number,
	externalOccupied: { [string]: any }?,
	elevation: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local elev = elevation or 0
	if
		not isFiniteInt(startX)
		or not isFiniteInt(startZ)
		or not isFiniteInt(endX)
		or not isFiniteInt(endZ)
		or not RailPlacementRules.VALID_HEADINGS[fallbackHeading]
		or not RailPlacementRules.isValidElevation(elev)
	then
		return { ok = false, message = "Invalid rail chain parameters" }
	end
	local chain = RailPlacementRules.straightChain(
		startX,
		startZ,
		endX,
		endZ,
		RailPlacementRules.MAX_DRAG_SEGMENTS,
		fallbackHeading
	)
	local placed = 0
	local crossings = 0
	local lastErr: string? = nil
	for _, seg in chain do
		local res = insertSegment(seg.x, seg.z, seg.heading, seg.shape, externalOccupied, true, elev)
		if res.ok then
			placed += 1
			if res.message == "Level crossing placed" then
				crossings += 1
			end
		elseif not lastErr then
			lastErr = res.message
		end
	end
	if placed > 0 then
		RailSimulationService.syncShuttleForStations(stations, segments)
		graphRevision += 1
		local msg = if crossings > 0
			then string.format("Placed %d rail tracks (%d crossings)", placed, crossings)
			else string.format("Placed %d rail tracks", placed)
		return { ok = true, message = msg }
	end
	return { ok = false, message = lastErr or "Could not place rail track" }
end

function RailService.placeStation(
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string,
	externalOccupied: { [string]: any }?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if
		not isFiniteInt(anchorX)
		or not isFiniteInt(anchorZ)
		or not RailPlacementRules.VALID_HEADINGS[heading]
		or typeof(kind) ~= "string"
		or not RailPlacementRules.VALID_STATION_KINDS[kind]
	then
		return { ok = false, message = "Invalid station parameters" }
	end
	if #stations >= SaveConfig.MAX_RAIL_STATIONS then
		return { ok = false, message = "Rail station limit reached" }
	end

	local cells = RailPlacementRules.stationFootprint(anchorX, anchorZ, heading, kind)
	if not RailPlacementRules.inBounds(cells, Config.MAP_CELLS) then
		return { ok = false, message = "Station footprint goes outside the map" }
	end
	if hasConflict(cells, externalOccupied) then
		return { ok = false, message = "Station space is occupied" }
	end

	local cost = RailPlacementRules.COSTS[kind] or 0
	if cost > 0 and not EconomyService.trySpend(cost, "rail_station_" .. kind) then
		return { ok = false, message = string.format("Need $%d to build station", cost) }
	end

	local tag = string.format("stn:%d,%d", anchorX, anchorZ)
	reserveFootprint(cells, tag)
	table.insert(stations, {
		anchorX = anchorX,
		anchorZ = anchorZ,
		heading = heading,
		kind = kind,
	})
	spawnStationModel(tag, anchorX, anchorZ, heading, kind)
	RailSimulationService.syncShuttleForStations(stations, segments)
	graphRevision += 1
	return { ok = true, message = "Rail station placed" }
end

local function pruneLinesForStation(anchorX: number, anchorZ: number)
	local kept: { RailSaveRules.RailLineSave } = {}
	for _, line in lines do
		local referencesStation = false
		for _, stop in line.stopAnchors do
			if stop.x == anchorX and stop.z == anchorZ then
				referencesStation = true
				break
			end
		end
		if not referencesStation then
			table.insert(kept, line)
		end
	end
	lines = kept
end

function RailService.demolishAt(x: number, z: number): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if not isFiniteInt(x) or not isFiniteInt(z) then
		return { ok = false, message = "Invalid coordinates" }
	end
	local tag = reservedCells[cellKey(x, z)]
	if not tag then
		return { ok = false, message = "Nothing rail-built here" }
	end

	if string.sub(tag, 1, 4) == "stn:" then
		for i, stn in stations do
			if string.format("stn:%d,%d", stn.anchorX, stn.anchorZ) == tag then
				table.remove(stations, i)
				pruneLinesForStation(stn.anchorX, stn.anchorZ)
				releaseTag(tag)
				destroyModel(tag)
				RailSimulationService.syncShuttleForStations(stations, segments)
				local refund = RailPlacementRules.demolishRefund(stn.kind)
				if refund > 0 then
					EconomyService.refund(refund, "demolish_rail_station")
				end
				graphRevision += 1
				return { ok = true, message = "Rail station demolished" }
			end
		end
	elseif string.sub(tag, 1, 4) == "seg:" then
		for i, seg in segments do
			if string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading) == tag then
				table.remove(segments, i)
				releaseTag(tag)
				destroyModel(tag)
				RailSimulationService.syncShuttleForStations(stations, segments)
				local refund = RailPlacementRules.demolishRefund(seg.shape)
				if refund > 0 then
					EconomyService.refund(refund, "demolish_rail_segment")
				end
				graphRevision += 1
				return { ok = true, message = "Rail track demolished" }
			end
		end
	end

	return { ok = false, message = "Rail item not found" }
end

function RailService.exportState(): RailSaveRules.RailSaveData?
	if not ReleaseConfig.ENABLE_TRAINS then
		return nil
	end
	if #segments == 0 and #stations == 0 and #lines == 0 then
		return nil
	end
	return {
		segments = table.clone(segments),
		stations = table.clone(stations),
		lines = table.clone(lines),
	}
end

function RailService.restoreState(rail: RailSaveRules.RailSaveData?)
	RailService.clearAll()
	if not ReleaseConfig.ENABLE_TRAINS or not rail then
		return
	end
	for _, seg in rail.segments do
		local cells = RailPlacementRules.segmentFootprint(seg.x, seg.z, seg.heading, seg.shape)
		local tag = string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)
		reserveFootprint(cells, tag)
		segmentCenters[cellKey(seg.x, seg.z)] = tag
		table.insert(segments, table.clone(seg))
		spawnSegmentModel(tag, seg.x, seg.z, seg.heading, seg.shape, seg.elevation)
	end
	for _, stn in rail.stations do
		local cells = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, stn.kind)
		local tag = string.format("stn:%d,%d", stn.anchorX, stn.anchorZ)
		reserveFootprint(cells, tag)
		table.insert(stations, table.clone(stn))
		spawnStationModel(tag, stn.anchorX, stn.anchorZ, stn.heading, stn.kind)
	end
	for _, line in rail.lines do
		table.insert(lines, table.clone(line))
	end
	RailSimulationService.syncShuttleForStations(stations, segments)
	graphRevision += 1
end

function RailService.setLine(
	lineId: string,
	stopAnchors: { { x: number, z: number } },
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if typeof(lineId) ~= "string" or #lineId < 1 or #lineId > 40 or typeof(stopAnchors) ~= "table" then
		return { ok = false, message = "Invalid rail line definition" }
	end
	local testLines = table.clone(lines)
	local replaced = false
	local newEntry: RailSaveRules.RailLineSave = {
		id = lineId,
		stopAnchors = stopAnchors,
		trainCount = trainCount,
		dwellSeconds = dwellSeconds,
		headwaySeconds = headwaySeconds,
	}
	for i, existing in testLines do
		if existing.id == lineId then
			testLines[i] = newEntry
			replaced = true
			break
		end
	end
	if not replaced then
		table.insert(testLines, newEntry)
	end
	local validated, err = RailSaveRules.validate(
		{ segments = segments, stations = stations, lines = testLines },
		Config.MAP_CELLS,
		SaveConfig.MAX_RAIL_SEGMENTS,
		SaveConfig.MAX_RAIL_STATIONS,
		SaveConfig.MAX_RAIL_LINES
	)
	if not validated then
		return { ok = false, message = err or "Invalid rail line" }
	end
	lines = validated.lines
	graphRevision += 1
	return { ok = true, message = "Rail line updated" }
end

function RailService.deleteLine(lineId: string): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	for i, line in lines do
		if line.id == lineId then
			table.remove(lines, i)
			graphRevision += 1
			return { ok = true, message = "Rail line deleted" }
		end
	end
	return { ok = false, message = "Rail line not found" }
end

function RailService.spawnTrainAt(x: number, z: number): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if not isFiniteInt(x) or not isFiniteInt(z) then
		return { ok = false, message = "Invalid cell coordinates" }
	end
	return RailSimulationService.spawnPlayerTrain(x, z, stations, segments)
end

function RailService.despawnTrains(): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	return RailSimulationService.despawnAllTrains()
end

return RailService
