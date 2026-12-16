--!strict
--[[
	Shared placement validity helpers for honest client previews.
	Mirrors GridService rules without requiring server state — client uses
	Workspace attributes / known folders as a best-effort check; server remains authoritative.
]]

local Config = require(script.Parent.Config)
local GridUtil = require(script.Parent.GridUtil)
local LargeBuildingRules = require(script.Parent.LargeBuildingRules)
local RoadCatalog = require(script.Parent.RoadCatalog)
local Types = require(script.Parent.Types)
local UtilityConfig = require(script.Parent.UtilityConfig)

local PlacementRules = {}

export type CellFlags = {
	hasRoad: boolean?,
	hasBuilding: boolean?,
	hasZone: boolean?,
	hasUtility: boolean?,
	hasBusStop: boolean?,
	hasParking: boolean?,
	zoneType: string?,
	zoneDensity: string?,
	roadType: string?,
}

function PlacementRules.inBounds(x: number, z: number): boolean
	return GridUtil.inBounds(x, z)
end

function PlacementRules.canPlaceZoneFlags(flags: CellFlags): (boolean, string?)
	if flags.hasParking then
		return false, "Parking lot occupies cell"
	end
	if flags.hasRoad then
		return false, "Cannot zone over road"
	end
	if flags.hasBuilding then
		return false, "Building occupies cell"
	end
	if flags.hasUtility then
		return false, "Utility occupies cell"
	end
	if flags.hasBusStop then
		return false, "Bus stop occupies cell"
	end
	return true, nil
end

function PlacementRules.zoneRectTooLarge(cellCount: number): boolean
	return cellCount > Config.MAX_ZONE_AREA_CELLS
end

--- Best-effort occupancy from Workspace City folders (client preview only).
function PlacementRules.probeWorkspaceCell(x: number, z: number): CellFlags
	local Workspace = game:GetService("Workspace")
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local flags: CellFlags = {}
	if not city then
		return flags
	end

	local function scanFolder(name: string, attrCheck: (Instance) -> boolean?): boolean
		local folder = city:FindFirstChild(name)
		if not folder then
			return false
		end
		for _, child in folder:GetDescendants() do
			if child:IsA("BasePart") then
				local gx = child:GetAttribute("GridX")
				local gz = child:GetAttribute("GridZ")
				if gx == x and gz == z and attrCheck(child) then
					return true
				end
			end
		end
		return false
	end

	flags.hasRoad = scanFolder(Config.FOLDER_ROADS, function(p)
		return p:GetAttribute("IsRoad") == true
	end)
	flags.hasBuilding = scanFolder(Config.FOLDER_BUILDINGS, function(p)
		return p:GetAttribute("BuildingId") ~= nil
	end)
	flags.hasZone = scanFolder(Config.FOLDER_ZONES, function(p)
		return p:GetAttribute("IsZone") == true
	end)
	local zones = city:FindFirstChild(Config.FOLDER_ZONES)
	if zones then
		for _, child in zones:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("GridX") == x and child:GetAttribute("GridZ") == z then
				flags.zoneType = child:GetAttribute("ZoneType")
				break
			end
		end
	end
	flags.hasUtility = scanFolder(Config.FOLDER_UTILITIES, function(p)
		return p:GetAttribute("UtilityConduit") ~= nil
			or p:GetAttribute("FacilityId") ~= nil
			or p:GetAttribute("Network") ~= nil
	end)
	flags.hasBusStop = scanFolder(Config.FOLDER_TRANSIT, function(p)
		return p:GetAttribute("BusStopId") ~= nil
	end)
	local roads = city:FindFirstChild(Config.FOLDER_ROADS)
	if roads then
		for _, child in roads:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("GridX") == x and child:GetAttribute("GridZ") == z then
				flags.roadType = child:GetAttribute("RoadType")
				break
			end
		end
	end
	return flags
end

-- One scan per preview update keeps a drag from scanning the city for each lot.
function PlacementRules.zonePreviewLookup(
	x1: number,
	z1: number,
	x2: number,
	z2: number
): { [Types.CellKey]: CellFlags }
	local city = game:GetService("Workspace"):FindFirstChild(Config.FOLDER_CITY)
	local cells: { [Types.CellKey]: CellFlags } = {}
	if not city then
		return cells
	end
	local minX, maxX = math.min(x1, x2) - 1, math.max(x1, x2) + 1
	local minZ, maxZ = math.min(z1, z2) - 1, math.max(z1, z2) + 1
	for _, name in
		{
			Config.FOLDER_ROADS,
			Config.FOLDER_ZONES,
			Config.FOLDER_BUILDINGS,
			Config.FOLDER_UTILITIES,
			Config.FOLDER_TRANSIT,
			"Landscaping",
		}
	do
		local folder = city:FindFirstChild(name)
		if not folder then
			continue
		end
		local nodes = if name == Config.FOLDER_UTILITIES or name == Config.FOLDER_TRANSIT
			then folder:GetDescendants()
			else folder:GetChildren()
		for _, node in nodes do
			local x, z = node:GetAttribute("GridX"), node:GetAttribute("GridZ")
			if typeof(x) ~= "number" or typeof(z) ~= "number" then
				continue
			end
			local kind = node:GetAttribute("FacilityKind")
			local facility = if typeof(kind) == "string" then UtilityConfig.FACILITIES[kind] else nil
			local span = if facility and node:GetAttribute("FacilityId")
				then facility.size
				elseif node:GetAttribute("BuildingTemplate") == LargeBuildingRules.TEMPLATE_ID then 2
				else 1
			for cx = math.max(x, minX), math.min(x + span - 1, maxX) do
				for cz = math.max(z, minZ), math.min(z + span - 1, maxZ) do
					local key = GridUtil.cellKey(cx, cz)
					local flags = cells[key] or {}
					cells[key] = flags
					if name == Config.FOLDER_ROADS and node:GetAttribute("IsRoad") == true then
						flags.hasRoad = true
						flags.roadType = node:GetAttribute("RoadType")
					elseif name == Config.FOLDER_ZONES and node:GetAttribute("IsZone") == true then
						flags.hasZone = true
						flags.zoneType = node:GetAttribute("ZoneType")
						flags.zoneDensity = node:GetAttribute("ZoneDensity")
					elseif name == Config.FOLDER_BUILDINGS and node:GetAttribute("BuildingId") ~= nil then
						flags.hasBuilding = true
					elseif
						name == Config.FOLDER_UTILITIES
						and (node:GetAttribute("UtilityConduit") ~= nil or node:GetAttribute("FacilityId") ~= nil)
					then
						flags.hasUtility = true
					elseif name == Config.FOLDER_TRANSIT and node:GetAttribute("BusStopId") ~= nil then
						flags.hasBusStop = true
					elseif node:GetAttribute("ParkingLot") == true then
						flags.hasParking = true
					end
				end
			end
		end
	end
	return cells
end

function PlacementRules.hasPreviewFrontage(x: number, z: number, cells: { [Types.CellKey]: CellFlags }): boolean
	for _, neighbor in GridUtil.neighbors4(x, z) do
		local flags = cells[GridUtil.cellKey(neighbor.x, neighbor.z)]
		if flags and flags.hasRoad and RoadCatalog.get(flags.roadType).allowsZoning then
			return true
		end
	end
	return false
end

function PlacementRules.canPreviewZone(x: number, z: number): boolean
	if not PlacementRules.inBounds(x, z) then
		return false
	end
	local flags = PlacementRules.probeWorkspaceCell(x, z)
	local ok = PlacementRules.canPlaceZoneFlags(flags)
	return ok
end

function PlacementRules.canPreviewOfficeTower(x: number, z: number, rotation: number): boolean
	local function inspectCell(cellX: number, cellZ: number): LargeBuildingRules.CellState
		local flags = PlacementRules.probeWorkspaceCell(cellX, cellZ)
		return {
			zoneType = flags.zoneType,
			hasRoad = flags.hasRoad,
			hasBuilding = flags.hasBuilding,
			hasUtility = flags.hasUtility,
			hasBusStop = flags.hasBusStop,
		}
	end
	local function eligibleRoad(cellX: number, cellZ: number): boolean
		local flags = PlacementRules.probeWorkspaceCell(cellX, cellZ)
		local def = RoadCatalog.get(if flags.roadType then flags.roadType else RoadCatalog.DEFAULT)
		return flags.hasRoad == true and def ~= nil and def.allowsZoning
	end
	local ok = LargeBuildingRules.validatePlacement(x, z, rotation, Config.MAP_CELLS, inspectCell, eligibleRoad)
	return ok
end

return PlacementRules
