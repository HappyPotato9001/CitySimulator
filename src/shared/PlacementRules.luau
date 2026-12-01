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

local PlacementRules = {}

export type CellFlags = {
	hasRoad: boolean?,
	hasBuilding: boolean?,
	hasZone: boolean?,
	hasUtility: boolean?,
	hasBusStop: boolean?,
	zoneType: string?,
	roadType: string?,
}

function PlacementRules.inBounds(x: number, z: number): boolean
	return GridUtil.inBounds(x, z)
end

function PlacementRules.canPlaceZoneFlags(flags: CellFlags): (boolean, string?)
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
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local zones = if city then city:FindFirstChild(Config.FOLDER_ZONES) else nil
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
	local roads = if city then city:FindFirstChild(Config.FOLDER_ROADS) else nil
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
