--!strict
--[[
	Unified demolition: transit, utilities, roads, buildings, zones.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local RoadService = require(script.Parent.RoadService)
local ZoningService = require(script.Parent.ZoningService)
local BuildingService = require(script.Parent.BuildingService)
local UtilityService = require(script.Parent.UtilityService)
local TransitService = require(script.Parent.TransitService)
local PublicServiceService = require(script.Parent.PublicServiceService)
local TrafficControlService = require(script.Parent.TrafficControlService)
local TourismService = require(script.Parent.TourismService)
local MegaProjectService = require(script.Parent.MegaProjectService)
local LandscapingService = require(script.Parent.LandscapingService)

local BulldozeService = {}

function BulldozeService.bulldoze(_player: Player, x: number, z: number): Types.ActionResult
	x = math.floor(x)
	z = math.floor(z)

	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end

	local stopResult = TransitService.removeBusStop(x, z, true)
	if stopResult then
		return stopResult
	end

	local megaResult = MegaProjectService.removeAt(x, z, true)
	if megaResult then
		return megaResult
	end

	local treeResult = LandscapingService.removeAt(x, z, true)
	if treeResult then
		return treeResult
	end

	local attrResult = TourismService.removeAt(x, z, true)
	if attrResult then
		return attrResult
	end

	local civicResult = PublicServiceService.removeAt(x, z, true)
	if civicResult then
		return civicResult
	end

	local utilResult = UtilityService.removeAt(x, z, true)
	if utilResult then
		return utilResult
	end

	local tcResult = TrafficControlService.removeAt(x, z, true)
	if tcResult then
		return tcResult
	end

	local occ = GridService.get(x, z)

	if occ.hasRoad then
		TrafficControlService.removeAt(x, z, false)
		return RoadService.removeRoad(x, z, true)
	end

	if occ.buildingId and string.find(occ.buildingId, "mega_pad:", 1, true) == 1 then
		GridService.setBuilding(x, z, nil)
		return { ok = true, message = "Mega-project pad cleared" }
	end

	if occ.buildingId then
		local building = BuildingService.getBuildingAt(x, z)
		local isLargeBuilding = building ~= nil and building.largeBuilding ~= nil
		BuildingService.removeBuilding(x, z, true)
		if isLargeBuilding then
			return { ok = true, message = "Office tower demolished; all four Commercial zones are available again." }
		end
		ZoningService.removeZone(x, z, true)
		return { ok = true, message = "Building and zone removed" }
	end

	if occ.zoneType then
		ZoningService.removeZone(x, z, true)
		return { ok = true, message = "Zone removed" }
	end

	return { ok = false, message = "Nothing to bulldoze" }
end

return BulldozeService
