--!strict
--[[
	Server-authoritative rail track, station, and line state.
	Maintains a separate rail graph and cell reservation table (never touches road A*).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GridService = require(script.Parent.GridService)
local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailSaveRules = require(ReplicatedStorage.Shared.RailSaveRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local BuildingService = require(script.Parent.BuildingService)
local EconomyService = require(script.Parent.EconomyService)
local RailSimulationService = require(script.Parent.RailSimulationService)
local RailStationKit = require(script.Parent.RailStationKit)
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
	local rampSlope = RailPlacementRules.rampSlopeForSegment(
		{ x = x, z = z, heading = heading, shape = shape, elevation = elev },
		segments :: any
	)
	local model = if shape == "LevelCrossing"
		then RailModelKit.buildLevelCrossing("High")
		else RailModelKit.buildTrackSegment(shape, "High", elev, rampSlope)
	model.Name = tag
	model:SetAttribute("RailShape", shape)
	model:SetAttribute("RailElevation", elev)
	model:SetAttribute("RailRampSlope", rampSlope)
	local ax, az, ay = RailPlacementRules.placementAnchor(x, z, heading, "Segment", elev)
	local world = GridUtil.gridToWorld(ax, az, ay)
	if rampSlope ~= 0 then
		local step = RailPlacementRules.ELEVATION_STEP_STUDS
		local pitch = rampSlope * math.atan2(step, Config.GRID_SIZE)
		model:PivotTo(
			CFrame.new(world - Vector3.new(0, step * 0.5, 0))
				* CFrame.Angles(0, -math.rad(heading), 0)
				* CFrame.Angles(pitch, 0, 0)
		)
	else
		model:PivotTo(CFrame.new(world) * CFrame.Angles(0, -math.rad(heading), 0))
	end
	model.Parent = ensureRailFolder()
	modelsByTag[tag] = model
end

local function refreshRampsAround(refSeg: RailPlacementRules.SegmentRef?)
	for _, seg in segments do
		if not refSeg or RailPlacementRules.areConnected(refSeg, seg :: any) then
			local tag = string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)
			local existingModel = modelsByTag[tag]
			local elev = seg.elevation or 0
			local desiredSlope = RailPlacementRules.rampSlopeForSegment(seg :: any, segments :: any)
			if existingModel and existingModel:GetAttribute("RailRampSlope") ~= desiredSlope then
				spawnSegmentModel(tag, seg.x, seg.z, seg.heading, seg.shape, elev)
			end
		end
	end
end

local function stationDisplayLabel(stn: RailSaveRules.RailStationSave): string
	if typeof(stn.name) == "string" and #stn.name > 0 then
		return stn.name
	end
	local prefix = if stn.kind == "ThroughStation"
		then "Through"
		elseif stn.kind == "Terminal" then "Terminal"
		elseif stn.kind == "Depot" then "Depot"
		else "Station"
	return string.format("%s (%d,%d)", prefix, stn.anchorX, stn.anchorZ)
end

local function spawnStationModel(
	tag: string,
	anchorX: number,
	anchorZ: number,
	heading: number,
	kind: string?,
	stationIndex: number?
)
	if modelsByTag[tag] then
		modelsByTag[tag]:Destroy()
	end
	local resolvedKind = kind or "SmallHalt"
	local seed = anchorX * 31 + anchorZ
	local model = if resolvedKind == "ThroughStation"
		then RailModelKit.buildThroughStation(seed, "Medium")
		elseif resolvedKind == "Terminal" then RailModelKit.buildTerminal(seed, "Medium")
		elseif resolvedKind == "Depot" then RailModelKit.buildDepot(seed, "Medium")
		else RailModelKit.buildSmallHalt(seed, "Medium")
	model.Name = tag
	model:SetAttribute("RailHeading", heading)
	model:SetAttribute("RailStationKind", resolvedKind)
	model:SetAttribute("StationAnchorX", anchorX)
	model:SetAttribute("StationAnchorZ", anchorZ)
	local ax, az, _ = RailPlacementRules.placementAnchor(anchorX, anchorZ, heading, "Station")
	local ox, oy, oz = RailPlacementRules.stationPivotOffset(resolvedKind)
	local worldCenter = GridUtil.gridToWorld(ax, az, 0)
	local stationBaseCf = CFrame.new(worldCenter) * CFrame.Angles(0, -math.rad(heading), 0)
	model:PivotTo(stationBaseCf * CFrame.new(ox, oy, oz))
	local label = stationDisplayLabel({
		anchorX = anchorX,
		anchorZ = anchorZ,
		heading = heading,
		kind = resolvedKind,
	})
	model:SetAttribute("StationLabel", label)
	RailStationKit.enhanceStation(model, resolvedKind, stationBaseCf, stationIndex or #stations, label)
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
			or GridService.get(cell.x, cell.z).parking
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

-- Several adjacent corridors can share edge cells. Reclaim those cells after
-- deleting one corridor without overwriting any surviving station reservation.
local function restoreTrackReservations()
	for _, seg in segments do
		local tag = string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)
		for _, cell in RailPlacementRules.segmentFootprint(seg.x, seg.z, seg.heading, seg.shape) do
			local key = cellKey(cell.x, cell.z)
			reservedCells[key] = reservedCells[key] or tag
		end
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

local lastSpawnAtByCell: { [string]: number } = {}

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
	table.clear(lastSpawnAtByCell)
	graphRevision += 1
	RailSimulationService.clearAll()
end

function RailService.getGraphRevision(): number
	return graphRevision
end

function RailService.isCellReserved(x: number, z: number): boolean
	return reservedCells[cellKey(x, z)] ~= nil
end

local function validateSegmentCandidate(
	x: number,
	z: number,
	heading: number,
	shape: string,
	elevation: number?,
	externalOccupied: { [string]: any }?,
	batchSegs: { RailSaveRules.RailSegmentSave }?,
	batchCenters: { [string]: boolean }?
): (boolean, string, { RailPlacementRules.Cell }, number, string?)
	local elev = elevation or 0
	if
		not isFiniteInt(x)
		or not isFiniteInt(z)
		or not RailPlacementRules.VALID_HEADINGS[heading]
		or typeof(shape) ~= "string"
		or not RailPlacementRules.VALID_SHAPES[shape]
		or not RailPlacementRules.isValidElevation(elev)
	then
		return false, shape, {}, 0, "Invalid rail track parameters"
	end
	if elev > 0 then
		local lockReason = require(script.Parent.EconomicPolicyService).checkConstruction(shape, elev)
		if lockReason then
			return false, shape, {}, 0, lockReason
		end
	end
	local extraCount = if batchSegs then #batchSegs else 0
	if #segments + extraCount >= SaveConfig.MAX_RAIL_SEGMENTS then
		return false, shape, {}, 0, "Rail segment limit reached"
	end

	local hasRoadHere = RoadService.hasRoad(x, z)
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	local roadFwd = RoadService.hasRoad(x + fx, z + fz) or RoadService.hasRoad(x - fx, z - fz)
	local roadLat = RoadService.hasRoad(x + rx, z + rz) or RoadService.hasRoad(x - rx, z - rz)
	local roadParallel = hasRoadHere and roadFwd and not roadLat
	local roadIntersection = hasRoadHere and roadFwd and roadLat
	local effectiveShape, shapeOk, shapeErr =
		RailPlacementRules.resolveShapeForRoad(shape, hasRoadHere, roadParallel, elev, roadIntersection)
	if not shapeOk then
		return false, effectiveShape, {}, 0, shapeErr or "Cannot cross road here"
	end

	local candRef: RailPlacementRules.SegmentRef = { x = x, z = z, heading = heading, shape = effectiveShape }
	local function checkNeighborSlope(existing: RailSaveRules.RailSegmentSave): string?
		if not RailPlacementRules.areConnected(candRef, existing :: any) then
			return nil
		end
		if not RailPlacementRules.isSlopeValid(elev, existing.elevation) then
			return "Elevation step too steep (max 1 level per track)"
		end
		if (candRef.shape ~= "Straight" or existing.shape ~= "Straight") and elev ~= (existing.elevation or 0) then
			return "Curves must stay level with adjacent track"
		end
		return nil
	end
	for _, existing in segments do
		local slopeErr = checkNeighborSlope(existing)
		if slopeErr then
			return false, effectiveShape, {}, 0, slopeErr
		end
	end
	if batchSegs then
		for _, existing in batchSegs do
			local slopeErr = checkNeighborSlope(existing)
			if slopeErr then
				return false, effectiveShape, {}, 0, slopeErr
			end
		end
	end

	local cells = RailPlacementRules.segmentFootprint(x, z, heading, effectiveShape)
	if not RailPlacementRules.inBounds(cells, Config.MAP_CELLS) then
		return false, effectiveShape, cells, 0, "Track footprint goes outside the map"
	end
	local cKey = cellKey(x, z)
	if segmentCenters[cKey] or (batchCenters and batchCenters[cKey]) then
		return false, effectiveShape, cells, 0, "A rail track already occupies this cell"
	end
	local allowRoad = effectiveShape == "LevelCrossing" or RailPlacementRules.allowsRoadOverpass(elev)
	if hasConflict(cells, externalOccupied, allowRoad, true) then
		return false, effectiveShape, cells, 0, "Space is occupied by another road, building, or station"
	end

	local baseCost = RailPlacementRules.COSTS[effectiveShape] or 0
	local cost = math.floor(baseCost * (1 + elev * 0.5))
	return true, effectiveShape, cells, cost, nil
end

local function commitSegmentCandidate(
	x: number,
	z: number,
	heading: number,
	effectiveShape: string,
	elev: number,
	cells: { RailPlacementRules.Cell }
)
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
	refreshRampsAround({ x = x, z = z, heading = heading, shape = effectiveShape })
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
	local valid, effectiveShape, cells, cost, errMsg =
		validateSegmentCandidate(x, z, heading, shape, elev, externalOccupied, nil, nil)
	if not valid then
		return { ok = false, message = errMsg or "Invalid rail track" }
	end
	if cost > 0 and not EconomyService.trySpend(cost, "rail_segment_" .. effectiveShape) then
		return { ok = false, message = string.format("Need $%d to build track", cost) }
	end

	commitSegmentCandidate(x, z, heading, effectiveShape, elev, cells)
	if not deferSync then
		RailSimulationService.syncNetwork(stations, segments, lines, false)
		graphRevision += 1
	end
	return {
		ok = true,
		cost = cost,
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

function RailService.removeSegmentsNoRefund(segsToRemove: { RailSaveRules.RailSegmentSave }): boolean
	if not ReleaseConfig.ENABLE_TRAINS or #segsToRemove == 0 then
		return false
	end
	local targetTags: { [string]: RailSaveRules.RailSegmentSave } = {}
	for _, s in segsToRemove do
		targetTags[string.format("seg:%d,%d,%d", s.x, s.z, s.heading)] = s
	end
	local kept: { RailSaveRules.RailSegmentSave } = {}
	for _, seg in segments do
		local tag = string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)
		local expected = targetTags[tag]
		if not expected then
			table.insert(kept, seg)
		elseif expected.shape ~= seg.shape or (expected.elevation or 0) ~= (seg.elevation or 0) then
			return false
		end
	end
	if #segments - #kept ~= #segsToRemove then
		return false -- Already demolished or absorbed. Do not refund twice.
	end
	for tag in targetTags do
		releaseTag(tag)
		destroyModel(tag)
	end
	segments = kept
	restoreTrackReservations()
	refreshRampsAround(nil)
	RailSimulationService.syncNetwork(stations, segments, lines, true)
	graphRevision += 1
	return true
end

function RailService.restoreSegmentsExact(
	segsToRestore: { RailSaveRules.RailSegmentSave },
	expectedCost: number
): boolean
	if not ReleaseConfig.ENABLE_TRAINS or #segsToRestore == 0 then
		return false
	end
	local planned: { RailSaveRules.RailSegmentSave } = {}
	local centers: { [string]: boolean } = {}
	local footprints: { { RailPlacementRules.Cell } } = {}
	local cost = 0
	for _, s in segsToRestore do
		-- A crossing is the resolved result of placing a straight over a road.
		local shape = if s.shape == "LevelCrossing" then "Straight" else s.shape
		local valid, effectiveShape, cells, price =
			validateSegmentCandidate(s.x, s.z, s.heading, shape, s.elevation, nil, planned, centers)
		if not valid or effectiveShape ~= s.shape then
			return false
		end
		centers[cellKey(s.x, s.z)] = true
		table.insert(planned, s)
		table.insert(footprints, cells)
		cost += price
	end
	if cost ~= expectedCost or (cost > 0 and not EconomyService.trySpend(cost, "redo_rail_chain")) then
		return false
	end
	for index, s in planned do
		commitSegmentCandidate(s.x, s.z, s.heading, s.shape, s.elevation or 0, footprints[index])
	end
	RailSimulationService.syncNetwork(stations, segments, lines, false)
	graphRevision += 1
	return true
end

function RailService.placeSegmentChain(
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	fallbackHeading: number,
	externalOccupied: { [string]: any }?,
	elevation: number?,
	curved: boolean?,
	doubleTrack: boolean?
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
	local baseMax = if doubleTrack
		then math.floor(RailPlacementRules.MAX_CHAIN_SEGMENTS * 0.5)
		else RailPlacementRules.MAX_CHAIN_SEGMENTS
	local chain: { RailPlacementRules.SegmentRef }
	if curved then
		chain = RailPlacementRules.planTrackChain(startX, startZ, endX, endZ, fallbackHeading, baseMax)
	else
		local sChain = RailPlacementRules.straightChain(
			startX,
			startZ,
			endX,
			endZ,
			if doubleTrack then baseMax else RailPlacementRules.MAX_DRAG_SEGMENTS,
			fallbackHeading
		)
		chain = sChain
	end
	if doubleTrack then
		local twin = RailPlacementRules.parallelOffset(chain, 1)
		if #twin == 0 then
			return { ok = false, message = "Double track needs longer legs or a shorter drag" }
		end
		for _, tSeg in twin do
			table.insert(chain, tSeg)
		end
	end

	local connectedStation = false
	local alreadyAligned = 0
	local batchSegs: { RailSaveRules.RailSegmentSave } = {}
	local batchCenters: { [string]: boolean } = {}
	local validatedCandidates: {
		{
			x: number,
			z: number,
			heading: number,
			effectiveShape: string,
			elev: number,
			cells: { RailPlacementRules.Cell },
			cost: number,
		}
	} =
		{}
	local totalCost = 0
	for _, seg in chain do
		if elev == 0 and RailPlacementRules.isStationCenterlineCell(seg.x, seg.z, seg.heading, stations :: any) then
			connectedStation = true
			continue
		end
		local cKey = cellKey(seg.x, seg.z)
		local existingTag = segmentCenters[cKey]
		if existingTag or batchCenters[cKey] then
			local alignedExisting = false
			for _, ex in segments do
				if
					ex.x == seg.x
					and ex.z == seg.z
					and (ex.shape == "Straight" or ex.shape == "LevelCrossing")
					and (ex.elevation or 0) == elev
					and RailPlacementRules.headingsParallel(seg.heading, ex.heading)
				then
					alignedExisting = true
					break
				end
			end
			if alignedExisting then
				alreadyAligned += 1
				continue
			end
		end
		local valid, effectiveShape, cells, segCost, errMsg = validateSegmentCandidate(
			seg.x,
			seg.z,
			seg.heading,
			seg.shape,
			elev,
			externalOccupied,
			batchSegs,
			batchCenters
		)
		if not valid then
			return { ok = false, message = errMsg or "Could not place rail chain" }
		end
		batchCenters[cKey] = true
		table.insert(batchSegs, {
			x = seg.x,
			z = seg.z,
			heading = seg.heading,
			shape = effectiveShape,
			elevation = if elev > 0 then elev else nil,
		})
		table.insert(validatedCandidates, {
			x = seg.x,
			z = seg.z,
			heading = seg.heading,
			effectiveShape = effectiveShape,
			elev = elev,
			cells = cells,
			cost = segCost,
		})
		totalCost += segCost
	end

	if #validatedCandidates == 0 then
		if connectedStation or alreadyAligned > 0 then
			return {
				ok = true,
				message = if connectedStation
					then "Connected along existing station track"
					else "Track already connected here",
			}
		end
		return { ok = false, message = "Could not place rail track" }
	end

	if totalCost > 0 and not EconomyService.canAfford(totalCost) then
		return { ok = false, message = string.format("Need $%d to build track", totalCost) }
	end
	if totalCost > 0 and not EconomyService.trySpend(totalCost, "rail_chain") then
		return { ok = false, message = string.format("Need $%d to build track", totalCost) }
	end

	local crossings = 0
	local historyRecords: { { x: number, z: number, heading: number, shape: string, elevation: number? } } = {}
	for _, cand in validatedCandidates do
		commitSegmentCandidate(cand.x, cand.z, cand.heading, cand.effectiveShape, cand.elev, cand.cells)
		if cand.effectiveShape == "LevelCrossing" then
			crossings += 1
		end
		table.insert(historyRecords, {
			x = cand.x,
			z = cand.z,
			heading = cand.heading,
			shape = cand.effectiveShape,
			elevation = if cand.elev > 0 then cand.elev else nil,
		})
	end

	pcall(function()
		local ConstructionHistoryService = require(script.Parent.ConstructionHistoryService)
		if ConstructionHistoryService and ConstructionHistoryService.recordRailChain then
			ConstructionHistoryService.recordRailChain(historyRecords, totalCost)
		end
	end)

	RailSimulationService.syncNetwork(stations, segments, lines, false)
	graphRevision += 1
	local placed = #validatedCandidates
	local msg = if crossings > 0 and connectedStation
		then string.format("Placed %d rail tracks (%d crossings, connected to station)", placed, crossings)
		elseif crossings > 0 then string.format("Placed %d rail tracks (%d crossings)", placed, crossings)
		elseif connectedStation then string.format("Placed %d rail tracks (connected to station)", placed)
		else string.format("Placed %d rail tracks", placed)
	return { ok = true, message = msg }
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
	local lockReason = require(script.Parent.EconomicPolicyService).checkConstruction(kind)
	if lockReason then
		return { ok = false, message = lockReason }
	end
	local okProg, ProgressionService = pcall(function()
		return require(script.Parent.ProgressionService)
	end)
	if okProg and ProgressionService and ProgressionService.checkUnlock then
		local tierLock = ProgressionService.checkUnlock("Station", kind)
		if tierLock then
			return { ok = false, message = tierLock }
		end
	end
	if #stations >= SaveConfig.MAX_RAIL_STATIONS then
		return { ok = false, message = "Rail station limit reached" }
	end

	local cells = RailPlacementRules.stationFootprint(anchorX, anchorZ, heading, kind)
	if not RailPlacementRules.inBounds(cells, Config.MAP_CELLS) then
		return { ok = false, message = "Station footprint goes outside the map" }
	end

	-- Allow placing a station directly over aligned ground-level straight tracks on its centerline.
	local segByTag: { [string]: RailSaveRules.RailSegmentSave } = {}
	for _, seg in segments do
		segByTag[string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)] = seg
	end
	local absorbedTags: { [string]: RailSaveRules.RailSegmentSave } = {}
	for _, cell in cells do
		local occTag = segmentCenters[cellKey(cell.x, cell.z)] or reservedCells[cellKey(cell.x, cell.z)]
		if occTag then
			if string.sub(occTag, 1, 4) == "seg:" then
				local seg = segByTag[occTag]
				if seg and RailPlacementRules.canStationAbsorbSegment(anchorX, anchorZ, heading, kind, seg :: any) then
					absorbedTags[occTag] = seg
				else
					return { ok = false, message = "Station space is occupied by unaligned track" }
				end
			else
				return { ok = false, message = "Station space is occupied" }
			end
		end
		if
			RoadService.hasRoad(cell.x, cell.z)
			or ZoningService.getZone(cell.x, cell.z) ~= nil
			or BuildingService.getBuildingAt(cell.x, cell.z) ~= nil
			or UtilityService.getFacilityAt(cell.x, cell.z) ~= nil
			or GridService.get(cell.x, cell.z).parking
		then
			return { ok = false, message = "Station space is occupied" }
		end
	end
	if externalOccupied then
		local extOk = RailPlacementRules.checkOverlap(cells, externalOccupied)
		if not extOk then
			return { ok = false, message = "Station space is occupied" }
		end
	end

	local cost = RailPlacementRules.COSTS[kind] or 0
	if cost > 0 and not EconomyService.trySpend(cost, "rail_station_" .. kind) then
		return { ok = false, message = string.format("Need $%d to build station", cost) }
	end

	local absorbedCount = 0
	if next(absorbedTags) ~= nil then
		local keptSegments: { RailSaveRules.RailSegmentSave } = {}
		local refundTotal = 0
		for _, seg in segments do
			local segTag = string.format("seg:%d,%d,%d", seg.x, seg.z, seg.heading)
			if absorbedTags[segTag] then
				absorbedCount += 1
				releaseTag(segTag)
				destroyModel(segTag)
				local segCost = RailPlacementRules.COSTS[seg.shape] or 0
				if segCost > 0 then
					refundTotal += segCost
				end
			else
				table.insert(keptSegments, seg)
			end
		end
		segments = keptSegments
		restoreTrackReservations()
		if refundTotal > 0 then
			EconomyService.refund(refundTotal, "rail_station_replaced_track")
		end
	end

	local tag = string.format("stn:%d,%d", anchorX, anchorZ)
	reserveFootprint(cells, tag)
	table.insert(stations, {
		anchorX = anchorX,
		anchorZ = anchorZ,
		heading = heading,
		kind = kind,
	})
	spawnStationModel(tag, anchorX, anchorZ, heading, kind, #stations)
	RailSimulationService.syncNetwork(stations, segments, lines, false)
	graphRevision += 1
	return {
		ok = true,
		message = if absorbedCount > 0 then "Rail station connected into track" else "Rail station placed",
	}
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
	local tag = segmentCenters[cellKey(x, z)] or reservedCells[cellKey(x, z)]
	if not tag then
		return { ok = false, message = "Nothing rail-built here" }
	end

	if string.sub(tag, 1, 4) == "stn:" then
		for i, stn in stations do
			if string.format("stn:%d,%d", stn.anchorX, stn.anchorZ) == tag then
				table.remove(stations, i)
				pruneLinesForStation(stn.anchorX, stn.anchorZ)
				releaseTag(tag)
				restoreTrackReservations()
				destroyModel(tag)
				RailSimulationService.syncNetwork(stations, segments, lines, true)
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
				restoreTrackReservations()
				destroyModel(tag)
				refreshRampsAround(seg :: any)
				RailSimulationService.syncNetwork(stations, segments, lines, true)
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
	for idx, stn in rail.stations do
		local cells = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, stn.kind)
		local tag = string.format("stn:%d,%d", stn.anchorX, stn.anchorZ)
		reserveFootprint(cells, tag)
		table.insert(stations, table.clone(stn))
		spawnStationModel(tag, stn.anchorX, stn.anchorZ, stn.heading, stn.kind, idx)
	end
	for _, line in rail.lines do
		table.insert(lines, table.clone(line))
	end
	RailSimulationService.syncNetwork(stations, segments, lines, false)
	refreshRampsAround(nil)
	graphRevision += 1
end

function RailService.setLine(
	lineId: string,
	stopAnchors: { { x: number, z: number } },
	trainCount: number,
	dwellSeconds: number,
	headwaySeconds: number,
	trainModelId: string?,
	carCount: number?,
	ticketPrice: number?,
	servicePattern: RailSimulationRules.ServicePattern?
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
		trainModelId = trainModelId,
		carCount = carCount,
		ticketPrice = ticketPrice,
		servicePattern = servicePattern,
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
			RailSimulationService.despawnLineTrains(lineId)
			graphRevision += 1
			return { ok = true, message = "Rail line deleted" }
		end
	end
	return { ok = false, message = "Rail line not found" }
end

local function stationByAnchor(x: number, z: number): RailSaveRules.RailStationSave?
	for _, stn in stations do
		if stn.anchorX == x and stn.anchorZ == z then
			return stn
		end
	end
	return nil
end

local function stationProbes(stn: RailSaveRules.RailStationSave): { { x: number, z: number } }
	local fx, fz = RailPlacementRules.headingVector(stn.heading)
	return {
		{ x = stn.anchorX - fx, z = stn.anchorZ - fz },
		{ x = stn.anchorX + fx * 6, z = stn.anchorZ + fz * 6 },
		{ x = stn.anchorX + fx * 14, z = stn.anchorZ + fz * 14 },
	}
end

local function areStationsConnected(a: RailSaveRules.RailStationSave, b: RailSaveRules.RailStationSave): boolean
	if #segments == 0 then
		return false
	end
	local effectiveSegments = RailGraphRules.augmentWithStations(segments :: any, stations :: any)
	for _, p1 in stationProbes(a) do
		for _, p2 in stationProbes(b) do
			local path = RailGraphRules.findSegmentPath(effectiveSegments, p1.x, p1.z, p2.x, p2.z, 4)
			if path and #path > 0 then
				return true
			end
		end
	end
	return false
end

local function stopsConnected(stops: { { x: number, z: number } }): boolean
	if #stops < 2 or #stops > 16 then
		return false
	end
	for idx = 1, #stops - 1 do
		if stops[idx].x == stops[idx + 1].x and stops[idx].z == stops[idx + 1].z then
			return false
		end
		local first = stationByAnchor(stops[idx].x, stops[idx].z)
		local second = stationByAnchor(stops[idx + 1].x, stops[idx + 1].z)
		if not first or not second or not areStationsConnected(first, second) then
			return false
		end
	end
	return true
end

function RailService.getStationAt(x: number, z: number): (string?, Model?)
	local tag = reservedCells[cellKey(x, z)]
	if tag and string.sub(tag, 1, 4) == "stn:" then
		local model = modelsByTag[tag]
		local kind = if model then model:GetAttribute("RailStationKind") else nil
		return if typeof(kind) == "string" then kind else "Train station", model
	end
	return nil, nil
end

function RailService.getStations(): { { anchorX: number, anchorZ: number, kind: string } }
	local out = {}
	for _, stn in stations do
		table.insert(out, {
			anchorX = stn.anchorX,
			anchorZ = stn.anchorZ,
			kind = stn.kind,
		})
	end
	return out
end

function RailService.getNetworkSummary(): {
	segments: number,
	stations: number,
	lines: number,
	elevatedSegments: number,
	curveSegments: number,
	crossingSegments: number,
	curvatureRatio: number,
}
	local base = RailSaveRules.summarizeNetwork({
		segments = segments,
		stations = stations,
		lines = lines,
	})
	return {
		segments = base.segments,
		stations = base.stations,
		lines = base.lines,
		elevatedSegments = RailGraphRules.countElevatedSegments(segments),
		curveSegments = RailGraphRules.countCurveSegments(segments),
		crossingSegments = RailGraphRules.countCrossingSegments(segments),
		curvatureRatio = RailGraphRules.routeCurvatureRatio(segments),
	}
end

-- Pathfinding depends only on the rail graph. Passenger and train counts
-- still come from the live simulation for each overview request.
local cachedRevision = -1
local lineConnections: { [string]: boolean } = {}

function RailService.getOverview(): { [string]: any }
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local servedByKey: { [string]: { string } } = {}
	for _, line in lines do
		local seenForLine: { [string]: boolean } = {}
		for _, stop in line.stopAnchors do
			local sk = string.format("%d,%d", stop.x, stop.z)
			if not seenForLine[sk] then
				seenForLine[sk] = true
				local bucket = servedByKey[sk]
				if not bucket then
					bucket = {}
					servedByKey[sk] = bucket
				end
				table.insert(bucket, line.id)
			end
		end
	end
	local stationSummaries = {}
	local waitingByKey: { [string]: number } = {}
	for _, stn in stations do
		local sk = string.format("%d,%d", stn.anchorX, stn.anchorZ)
		local waiting = RailSimulationService.getStationWaiting(stn.anchorX, stn.anchorZ)
		waitingByKey[sk] = waiting
		table.insert(stationSummaries, {
			anchorX = stn.anchorX,
			anchorZ = stn.anchorZ,
			heading = stn.heading,
			kind = stn.kind,
			label = stationDisplayLabel(stn),
			waitingCommuters = waiting,
			servedByLines = if servedByKey[sk] then table.clone(servedByKey[sk]) else {},
		})
	end
	local activeCount = RailSimulationService.getActiveCount()
	local lineSummaries = {}
	if cachedRevision ~= graphRevision then
		table.clear(lineConnections)
		cachedRevision = graphRevision
	end
	for _, line in lines do
		if lineConnections[line.id] == nil then
			lineConnections[line.id] = stopsConnected(line.stopAnchors)
		end
		local connected = lineConnections[line.id]
		local fleet = RailModelRules.getFleetChoice(line.trainModelId)
		local stopLabels = {}
		for _, stop in line.stopAnchors do
			local stn = stationByAnchor(stop.x, stop.z)
			table.insert(stopLabels, if stn then stationDisplayLabel(stn) else string.format("(%d,%d)", stop.x, stop.z))
		end
		local lineTrains = RailSimulationService.getLineTrainCount(line.id)
		local stats = RailSimulationService.getLineStats(line.id)
		local waitingAtStops = 0
		for _, stop in line.stopAnchors do
			waitingAtStops += waitingByKey[string.format("%d,%d", stop.x, stop.z)] or 0
		end
		local status = if connected and lineTrains > 0 then "Active" elseif connected then "Ready" else "No Track"
		table.insert(lineSummaries, {
			id = line.id,
			trainCount = line.trainCount,
			activeTrains = lineTrains,
			dwellSeconds = line.dwellSeconds,
			headwaySeconds = line.headwaySeconds,
			trainModelId = line.trainModelId,
			stripePrimary = fleet.stripePrimary,
			servicePattern = line.servicePattern or (if fleet.trainType == "Express" then "EXPRESS" else "LOCAL"),
			carCount = line.carCount or 2,
			ticketPrice = line.ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE,
			ridership = stats.ridership,
			revenue = stats.revenue,
			onboard = stats.onboard,
			waitingCommuters = waitingAtStops,
			trainStatusSummary = stats.statusSummary,
			isFreight = line.trainModelId == "Freight",
			stopAnchors = table.clone(line.stopAnchors),
			stopSummary = table.concat(stopLabels, " ↔ "),
			status = status,
		})
	end
	return {
		ok = true,
		stations = stationSummaries,
		lines = lineSummaries,
		activeTrains = activeCount,
		maxTrains = RailSimulationService.getMaxTrains(),
		segmentCount = #segments,
	}
end

local function isValidLineModelId(modelId: any): boolean
	if modelId == nil then
		return true
	end
	if typeof(modelId) ~= "string" then
		return false
	end
	return modelId == "Subway" or modelId == "Freight" or RailModelRules.isTrainModelId(modelId)
end

local function isFiniteNum(v: any): boolean
	return typeof(v) == "number" and v == v and math.abs(v) < math.huge
end

function RailService.createLineFromAnchors(
	stopAnchors: { { x: number, z: number } },
	trainCount: number,
	carCount: number?,
	ticketPrice: number?,
	trainModelId: string?,
	servicePattern: RailSimulationRules.ServicePattern?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if #lines >= SaveConfig.MAX_RAIL_LINES then
		return { ok = false, message = "Maximum rail lines reached" }
	end
	if not isValidLineModelId(trainModelId) then
		return { ok = false, message = "Unknown train model for line" }
	end
	if
		not isFiniteNum(trainCount)
		or (carCount ~= nil and not isFiniteNum(carCount))
		or (ticketPrice ~= nil and not isFiniteNum(ticketPrice))
	then
		return { ok = false, message = "Invalid line parameters" }
	end
	if servicePattern ~= nil and servicePattern ~= "LOCAL" and servicePattern ~= "EXPRESS" then
		return { ok = false, message = "Invalid service pattern" }
	end
	if not stopsConnected(stopAnchors) then
		return { ok = false, message = "Connect the selected stations with tracks first." }
	end
	local existingIds: { [string]: boolean } = {}
	for _, line in lines do
		existingIds[line.id] = true
	end
	local idx = 1
	while existingIds["Line " .. tostring(idx)] do
		idx += 1
	end
	local id = "Line " .. tostring(idx)
	local count = math.clamp(math.floor(trainCount), 1, 3)
	local cars = math.clamp(math.floor(carCount or 2), 2, 4)
	local fare = math.clamp(math.floor(ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE), 0, 20)
	local fleet = RailModelRules.getFleetChoice(trainModelId)
	local pattern: RailSimulationRules.ServicePattern = servicePattern
		or (if fleet.trainType == "Express" then "EXPRESS" else "LOCAL")
	local res = RailService.setLine(id, stopAnchors, count, 8, 60, trainModelId, cars, fare, pattern)
	if res.ok then
		RailSimulationService.syncNetwork(stations, segments, lines, false)
		res.message = string.format("%s created (%d stops)", id, #stopAnchors)
	end
	return res
end

function RailService.updateLineConfig(
	lineId: string,
	trainCount: number?,
	carCount: number?,
	ticketPrice: number?,
	trainModelId: string?,
	servicePattern: RailSimulationRules.ServicePattern?,
	stops: { { x: number, z: number } }?,
	dwellSeconds: number?,
	headwaySeconds: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	if not isValidLineModelId(trainModelId) then
		return { ok = false, message = "Unknown train model for line" }
	end
	if
		(trainCount ~= nil and not isFiniteNum(trainCount))
		or (carCount ~= nil and not isFiniteNum(carCount))
		or (ticketPrice ~= nil and not isFiniteNum(ticketPrice))
		or (dwellSeconds ~= nil and not isFiniteNum(dwellSeconds))
		or (headwaySeconds ~= nil and not isFiniteNum(headwaySeconds))
	then
		return { ok = false, message = "Invalid line parameters" }
	end
	local target: RailSaveRules.RailLineSave? = nil
	for _, line in lines do
		if line.id == lineId then
			target = line
			break
		end
	end
	if not target then
		return { ok = false, message = "Rail line not found" }
	end
	local nextCount = math.clamp(math.floor(trainCount or target.trainCount), 1, 3)
	local nextCars = math.clamp(math.floor(carCount or target.carCount or 2), 2, 4)
	local nextFare = math.clamp(
		math.floor(
			if ticketPrice ~= nil then ticketPrice else (target.ticketPrice or RailSimulationRules.DEFAULT_TICKET_PRICE)
		),
		0,
		20
	)
	local nextDwell = if dwellSeconds ~= nil then math.clamp(math.floor(dwellSeconds), 4, 30) else target.dwellSeconds
	local nextHeadway = if headwaySeconds ~= nil
		then math.clamp(math.floor(headwaySeconds), 30, 180)
		else target.headwaySeconds
	local nextModel = if trainModelId ~= nil then trainModelId else target.trainModelId
	local fleetChanged = (nextModel ~= target.trainModelId) or (nextCars ~= (target.carCount or 2))
	local redispatch = fleetChanged or stops ~= nil
	if redispatch and RailSimulationService.isLineDriven(lineId) then
		return { ok = false, message = "Hand the train back to AI before changing this route or fleet." }
	end
	if stops and not stopsConnected(stops) then
		return { ok = false, message = "Connect each stop with track before saving." }
	end

	local res = RailService.setLine(
		target.id,
		stops or target.stopAnchors,
		nextCount,
		nextDwell,
		nextHeadway,
		nextModel,
		nextCars,
		nextFare,
		servicePattern or target.servicePattern
	)
	if res.ok then
		if redispatch then
			RailSimulationService.despawnLineTrains(target.id, true)
		end
		RailSimulationService.syncNetwork(stations, segments, lines, false)
		local fareText = if nextModel == "Freight"
			then "Freight"
			elseif nextFare == 0 then "Free"
			else ("$" .. tostring(nextFare))
		res.message = string.format("%s updated (%d trn · %dc · %s)", target.id, nextCount, nextCars, fareText)
	end
	return res
end

function RailService.spawnTrainAt(
	x: number,
	z: number,
	autoMode: boolean?,
	trainType: string?,
	carCount: number?,
	point: Vector2?,
	trainModelId: string?,
	preferredHeading: number?
): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	local spawnKey = string.format("%d,%d", math.floor(x), math.floor(z))
	local now = os.clock()
	if now - (lastSpawnAtByCell[spawnKey] or -math.huge) < 0.5 then
		return { ok = false, message = "A train is already spawning here — wait a moment" }
	end
	lastSpawnAtByCell[spawnKey] = now
	local resolvedType = if trainType == "Express"
		then "Express"
		elseif trainType == "Subway" then "Subway"
		elseif trainType == "Freight" then "Freight"
		else "Commuter"
	local okProg, ProgressionService = pcall(function()
		return require(script.Parent.ProgressionService)
	end)
	if okProg and ProgressionService and ProgressionService.checkUnlock then
		local trainLock = ProgressionService.checkUnlock("Train", trainModelId, resolvedType)
		if trainLock then
			return { ok = false, message = trainLock }
		end
	end
	local resolvedCars = math.clamp(math.floor(carCount or 2), 2, 4)
	if autoMode then
		local candidates: { { x: number, z: number, isStation: boolean } } = {}
		local seen: { [string]: boolean } = {}
		local function addCandidate(cx: number, cz: number, isStation: boolean)
			local key = tostring(cx) .. "," .. tostring(cz)
			if seen[key] then
				return
			end
			seen[key] = true
			table.insert(candidates, { x = cx, z = cz, isStation = isStation })
		end
		for _, stn in stations do
			addCandidate(stn.anchorX, stn.anchorZ, true)
		end
		for _, seg in segments do
			addCandidate(seg.x, seg.z, false)
		end
		if #candidates == 0 then
			return { ok = false, message = "Place at least one station or 2 connected tracks first." }
		end
		if isFiniteInt(x) and isFiniteInt(z) then
			table.sort(candidates, function(a, b)
				local scoreA = math.abs(a.x - x) + math.abs(a.z - z) + (if a.isStation then -4 else 0)
				local scoreB = math.abs(b.x - x) + math.abs(b.z - z) + (if b.isStation then -4 else 0)
				if scoreA ~= scoreB then
					return scoreA < scoreB
				end
				return a.isStation and not b.isStation
			end)
		end
		local lastResult: Types.ActionResult = {
			ok = false,
			message = "Place at least one station or 2 connected tracks first.",
		}
		local limit = math.min(#candidates, 64)
		for i = 1, limit do
			local cand = candidates[i]
			local res = RailSimulationService.spawnPlayerTrain(
				cand.x,
				cand.z,
				stations,
				segments,
				resolvedType :: any,
				resolvedCars,
				nil,
				trainModelId
			)
			if res.ok then
				return res
			end
			if string.find(res.message or "", "Maximum active trains", 1, true) then
				return res
			end
			lastResult = res
		end
		return lastResult
	end
	if not isFiniteInt(x) or not isFiniteInt(z) then
		return { ok = false, message = "Invalid cell coordinates" }
	end
	return RailSimulationService.spawnPlayerTrain(
		x,
		z,
		stations,
		segments,
		resolvedType :: any,
		resolvedCars,
		point,
		trainModelId,
		preferredHeading
	)
end

function RailService.despawnTrains(): Types.ActionResult
	if not ReleaseConfig.ENABLE_TRAINS then
		return { ok = false, message = "Trains are disabled in this version" }
	end
	return RailSimulationService.despawnAllTrains()
end

return RailService
