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

local function spawnSegmentModel(tag: string, x: number, z: number, heading: number, shape: string)
	if modelsByTag[tag] then
		modelsByTag[tag]:Destroy()
	end
	local model = RailModelKit.buildTrackSegment(shape, "Medium")
	model.Name = tag
	local world = GridUtil.gridToWorld(x, z, 0)
	model:PivotTo(CFrame.new(world) * CFrame.Angles(0, -math.rad(heading), 0) * CFrame.new(0, 0.15, 0))
	model.Parent = ensureRailFolder()
	modelsByTag[tag] = model
end

local function spawnStationModel(tag: string, anchorX: number, anchorZ: number, heading: number)
	if modelsByTag[tag] then
		modelsByTag[tag]:Destroy()
	end
	local model = RailModelKit.buildSmallHalt(anchorX * 31 + anchorZ, "Medium")
	model.Name = tag
	local fx, fz = RailPlacementRules.headingVector(heading)
	local worldCenter = GridUtil.gridToWorld(anchorX + fx * 6.5, anchorZ + fz * 6.5, 0)
	model:PivotTo(CFrame.new(worldCenter) * CFrame.Angles(0, -math.rad(heading), 0) * CFrame.new(-4.5, 1, 0))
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

local function hasConflict(cells: { RailPlacementRules.Cell }, externalOccupied: { [string]: any }?): boolean
	local ok = RailPlacementRules.checkOverlap(cells, reservedCells)
	if not ok then
		return true
	end
	if externalOccupied then
		local extOk = RailPlacementRules.checkOverlap(cells, externalOccupied)
		if not extOk then
			return true
		end
	end
	for _, cell in cells do
		if
			RoadService.hasRoad(cell.x, cell.z)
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
	graphRevision += 1
	RailSimulationService.clearAll()
end

function RailService.getGraphRevision(): number
	return graphRevision
end

function RailService.isCellReserved(x: number, z: number): boolean
	return reservedCells[cellKey(x, z)] ~= nil
end

function RailService.placeSegment(
	x: number,
	z: number,
	heading: number,
	shape: string,
	externalOccupied: { [string]: any }?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if
		not isFiniteInt(x)
		or not isFiniteInt(z)
		or not RailPlacementRules.VALID_HEADINGS[heading]
		or typeof(shape) ~= "string"
		or not RailPlacementRules.VALID_SHAPES[shape]
	then
		return { ok = false, message = "Invalid rail track parameters" }
	end
	if #segments >= SaveConfig.MAX_RAIL_SEGMENTS then
		return { ok = false, message = "Rail segment limit reached" }
	end

	local cells = RailPlacementRules.segmentFootprint(x, z, heading, shape)
	if not RailPlacementRules.inBounds(cells, Config.MAP_CELLS) then
		return { ok = false, message = "Track footprint goes outside the map" }
	end
	if hasConflict(cells, externalOccupied) then
		return { ok = false, message = "Space is occupied by another road, building, or rail" }
	end

	local cost = RailPlacementRules.COSTS[shape] or 0
	if cost > 0 and not EconomyService.trySpend(cost, "rail_segment_" .. shape) then
		return { ok = false, message = string.format("Need $%d to build track", cost) }
	end

	local tag = string.format("seg:%d,%d,%d", x, z, heading)
	reserveFootprint(cells, tag)
	table.insert(segments, {
		x = x,
		z = z,
		heading = heading,
		shape = shape,
	})
	spawnSegmentModel(tag, x, z, heading, shape)
	RailSimulationService.syncShuttleForStations(stations, segments)
	graphRevision += 1
	return { ok = true, message = "Rail track placed" }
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
	spawnStationModel(tag, anchorX, anchorZ, heading)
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
		table.insert(segments, table.clone(seg))
		spawnSegmentModel(tag, seg.x, seg.z, seg.heading, seg.shape)
	end
	for _, stn in rail.stations do
		local cells = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, stn.kind)
		local tag = string.format("stn:%d,%d", stn.anchorX, stn.anchorZ)
		reserveFootprint(cells, tag)
		table.insert(stations, table.clone(stn))
		spawnStationModel(tag, stn.anchorX, stn.anchorZ, stn.heading)
	end
	for _, line in rail.lines do
		table.insert(lines, table.clone(line))
	end
	RailSimulationService.syncShuttleForStations(stations, segments)
	graphRevision += 1
end

return RailService
