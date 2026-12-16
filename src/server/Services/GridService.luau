--!strict
--[[
	Per-cell occupancy: road, zone, building, utility conduits & facilities.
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

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = {}

export type Occupancy = {
	hasRoad: boolean,
	zoneType: Types.ZoneType?,
	buildingId: string?,
	utilityConduit: Types.UtilityNetworkKind?,
	utilityFacilityId: string?,
	busStopId: string?,
	parking: boolean?,
}

local cells: { [Types.CellKey]: Occupancy } = {}

local function getOrCreate(key: Types.CellKey): Occupancy
	local occ = cells[key]
	if not occ then
		occ = {
			hasRoad = false,
			zoneType = nil,
			buildingId = nil,
			utilityConduit = nil,
			utilityFacilityId = nil,
			busStopId = nil,
		}
		cells[key] = occ
	end
	return occ
end

function GridService.init()
	table.clear(cells)
	debugLog(string.format("[GridService] Ready (%d x %d)", Config.MAP_CELLS, Config.MAP_CELLS))
end

function GridService.inBounds(x: number, z: number): boolean
	return GridUtil.inBounds(x, z)
end

function GridService.get(x: number, z: number): Occupancy
	local key = GridUtil.cellKey(x, z)
	return cells[key]
		or {
			hasRoad = false,
			zoneType = nil,
			buildingId = nil,
			utilityConduit = nil,
			utilityFacilityId = nil,
			busStopId = nil,
		}
end

function GridService.setRoad(x: number, z: number, hasRoad: boolean)
	assert(GridUtil.inBounds(x, z), "setRoad out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).hasRoad = hasRoad
end

function GridService.setZone(x: number, z: number, zoneType: Types.ZoneType?)
	assert(GridUtil.inBounds(x, z), "setZone out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).zoneType = zoneType
end

function GridService.setBuilding(x: number, z: number, buildingId: string?)
	assert(GridUtil.inBounds(x, z), "setBuilding out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).buildingId = buildingId
end

function GridService.setUtilityConduit(x: number, z: number, kind: Types.UtilityNetworkKind?)
	assert(GridUtil.inBounds(x, z), "setUtilityConduit out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).utilityConduit = kind
end

function GridService.setUtilityFacility(x: number, z: number, facilityId: string?)
	assert(GridUtil.inBounds(x, z), "setUtilityFacility out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).utilityFacilityId = facilityId
end

function GridService.setBusStop(x: number, z: number, busStopId: string?)
	assert(GridUtil.inBounds(x, z), "setBusStop out of bounds")
	getOrCreate(GridUtil.cellKey(x, z)).busStopId = busStopId
end

function GridService.setParking(x: number, z: number, present: boolean)
	getOrCreate(GridUtil.cellKey(x, z)).parking = if present then true else nil
end

function GridService.hasRoad(x: number, z: number): boolean
	return GridService.get(x, z).hasRoad
end

function GridService.hasZone(x: number, z: number): boolean
	return GridService.get(x, z).zoneType ~= nil
end

function GridService.hasBuilding(x: number, z: number): boolean
	return GridService.get(x, z).buildingId ~= nil
end

function GridService.hasUtility(x: number, z: number): boolean
	local occ = GridService.get(x, z)
	return occ.utilityConduit ~= nil or occ.utilityFacilityId ~= nil
end

function GridService.hasRoadAccess(x: number, z: number): boolean
	if GridService.hasRoad(x, z) then
		return false
	end
	local RoadService = require(script.Parent.RoadService)
	local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
	for _, n in GridUtil.neighbors4(x, z) do
		if GridUtil.inBounds(n.x, n.z) and GridService.hasRoad(n.x, n.z) then
			local rType = RoadService.getRoadType(n.x, n.z)
			local def = RoadCatalog.get(rType)
			-- Highway / elevated do not grant zoning frontage; pedestrian paths do
			if def.allowsZoning then
				return true
			end
		end
	end
	return false
end

function GridService.hasEligibleZoningRoad(x: number, z: number): boolean
	if not GridUtil.inBounds(x, z) or not GridService.hasRoad(x, z) then
		return false
	end
	local RoadService = require(script.Parent.RoadService)
	local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
	local def = RoadCatalog.get(RoadService.getRoadType(x, z))
	return def.allowsZoning
end

function GridService.canPlaceRoad(x: number, z: number): (boolean, string?)
	if not GridUtil.inBounds(x, z) then
		return false, "Out of map bounds"
	end
	local occ = GridService.get(x, z)
	if occ.parking then
		return false, "Parking lot occupies cell"
	end
	if occ.hasRoad then
		return false, "Road already exists"
	end
	if occ.buildingId then
		return false, "Building occupies cell"
	end
	if occ.utilityFacilityId or occ.utilityConduit then
		return false, "Utility occupies cell"
	end
	if occ.busStopId then
		return false, "Bus stop occupies cell"
	end
	return true, nil
end

function GridService.canPlaceZone(x: number, z: number): (boolean, string?)
	if not GridUtil.inBounds(x, z) then
		return false, "Out of map bounds"
	end
	local occ = GridService.get(x, z)
	if occ.parking then
		return false, "Parking lot occupies cell"
	end
	if occ.hasRoad then
		return false, "Cannot zone over road"
	end
	if occ.buildingId then
		return false, "Building occupies cell"
	end
	if occ.utilityFacilityId or occ.utilityConduit then
		return false, "Utility occupies cell"
	end
	if occ.busStopId then
		return false, "Bus stop occupies cell"
	end
	return true, nil
end

function GridService.canPlaceUtility(x: number, z: number): (boolean, string?)
	if not GridUtil.inBounds(x, z) then
		return false, "Out of map bounds"
	end
	local occ = GridService.get(x, z)
	if occ.parking then
		return false, "Parking lot occupies cell"
	end
	if occ.hasRoad then
		return false, "Cannot place utility on road"
	end
	if occ.buildingId then
		return false, "Building occupies cell"
	end
	if occ.utilityFacilityId then
		return false, "Facility occupies cell"
	end
	if occ.utilityConduit then
		return false, "Conduit already exists"
	end
	if occ.busStopId then
		return false, "Bus stop occupies cell"
	end
	return true, nil
end

function GridService.canPlaceBusStop(x: number, z: number): (boolean, string?)
	if not GridUtil.inBounds(x, z) then
		return false, "Out of map bounds"
	end
	local occ = GridService.get(x, z)
	if occ.parking then
		return false, "Parking lot occupies cell"
	end
	if occ.hasRoad then
		return false, "Place bus stop beside the road, not on it"
	end
	if occ.buildingId then
		return false, "Building occupies cell"
	end
	if occ.utilityFacilityId or occ.utilityConduit then
		return false, "Utility occupies cell"
	end
	if occ.busStopId then
		return false, "Bus stop already exists"
	end
	return true, nil
end

function GridService.forEach(callback: (key: Types.CellKey, occ: Occupancy) -> ())
	for key, occ in cells do
		callback(key, occ)
	end
end

return GridService
