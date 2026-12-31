--!strict
--[[
	Zoning storage and visuals. Zones are separate from building instances.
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

local CityLotRules = require(ReplicatedStorage.Shared.CityLotRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)

local ZoningService = {}

local zoneParts: { [Types.CellKey]: BasePart } = {}
local zoneData: { [Types.CellKey]: Types.ZoneCellData } = {}

local VALID_ZONES: { [string]: boolean } = {
	Residential = true,
	Commercial = true,
	Industrial = true,
}

local function zonesFolder(): Folder
	return MapService.getFolder(Config.FOLDER_ZONES)
end

local function createZonePart(
	x: number,
	z: number,
	zoneType: Types.ZoneType,
	density: Types.ResidentialDensity?
): BasePart
	local part = Instance.new("Part")
	part.Name = string.format("Zone_%s_%d_%d", zoneType, x, z)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = Config.ZONE_TRANSPARENCY
	part.Color = Config.ZONE_COLORS[zoneType]
	part.Size = Vector3.new(Config.GRID_SIZE * 0.92, Config.ZONE_HEIGHT, Config.GRID_SIZE * 0.92)
	part.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + Config.ZONE_Y_OFFSET)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute("GridX", x)
	part:SetAttribute("GridZ", z)
	part:SetAttribute("ZoneType", zoneType)
	part:SetAttribute("ZoneDensity", density)
	part:SetAttribute("IsZone", true)

	-- Subtle border for top-down readability
	local border = Instance.new("SelectionBox")
	border.Name = "ZoneOutline"
	border.Adornee = part
	border.Color3 = Config.ZONE_COLORS[zoneType]
	border.LineThickness = 0.03
	border.Transparency = 0.35
	border.Parent = part

	part.Parent = zonesFolder()
	return part
end

function ZoningService.init()
	table.clear(zoneParts)
	table.clear(zoneData)
	debugLog("[ZoningService] Ready")
end

function ZoningService.getZone(x: number, z: number): Types.ZoneCellData?
	return zoneData[GridUtil.cellKey(x, z)]
end

function ZoningService.setBuildingId(x: number, z: number, buildingId: string?)
	local key = GridUtil.cellKey(x, z)
	local data = zoneData[key]
	if data then
		data.buildingId = buildingId
	end
	-- Dim zone under building.
	local part = zoneParts[key]
	if part then
		local zt = data and data.zoneType
		if zt then
			if buildingId then
				part.Transparency = 0.85
				part.Color = Config.ZONE_COLORS_EMPTY[zt]
			else
				part.Transparency = Config.ZONE_TRANSPARENCY
				part.Color = Config.ZONE_COLORS[zt]
			end
		end
	end
end

function ZoningService.removeZone(x: number, z: number, doRefund: boolean): boolean
	local key = GridUtil.cellKey(x, z)
	local data = zoneData[key]
	if not data then
		return false
	end

	-- Destroy building first if present.
	if data.buildingId then
		local BuildingService = require(script.Parent.BuildingService)
		BuildingService.removeBuilding(x, z, doRefund)
	end

	local part = zoneParts[key]
	if part then
		part:Destroy()
		zoneParts[key] = nil
	end
	zoneData[key] = nil
	GridService.setZone(x, z, nil)

	if doRefund then
		local refund = math.floor(Config.ZONE_COST_PER_CELL * Config.BULLDOZE_ZONE_REFUND_PERCENT)
		EconomyService.refund(refund, "Zone demolition refund")
	end
	return true
end

function ZoningService.placeZones(
	player: Player,
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	zoneType: string,
	density: Types.ResidentialDensity?,
	roadsideOnly: boolean?
): Types.ActionResult
	minX = math.floor(minX)
	minZ = math.floor(minZ)
	maxX = math.floor(maxX)
	maxZ = math.floor(maxZ)

	if not VALID_ZONES[zoneType] then
		return { ok = false, message = "Invalid zone type" }
	end
	local zt = zoneType :: Types.ZoneType
	if
		density ~= nil
		and (
			not ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT
			or zt ~= "Residential"
			or (density ~= "Apartments" and density ~= "Detached")
		)
	then
		return { ok = false, message = "Invalid residential density" }
	end

	if not GridUtil.inBounds(minX, minZ) or not GridUtil.inBounds(maxX, maxZ) then
		-- Allow partial rects: clamp instead of hard fail.
		minX = math.clamp(minX, 0, Config.MAP_CELLS - 1)
		minZ = math.clamp(minZ, 0, Config.MAP_CELLS - 1)
		maxX = math.clamp(maxX, 0, Config.MAP_CELLS - 1)
		maxZ = math.clamp(maxZ, 0, Config.MAP_CELLS - 1)
	end

	if CityLotRules.rectangleArea(minX, minZ, maxX, maxZ) > Config.MAX_ZONE_AREA_CELLS then
		return {
			ok = false,
			message = string.format("Zone area too large (max %d cells)", Config.MAX_ZONE_AREA_CELLS),
		}
	end

	local cells = GridUtil.rectCells(minX, minZ, maxX, maxZ)
	local newCells = {}
	local blocked: Types.GridCoord? = nil
	local blockedReason: string? = nil
	for _, cell in cells do
		local existing = zoneData[GridUtil.cellKey(cell.x, cell.z)]
		if existing and existing.zoneType == zt and existing.density == density and not existing.buildingId then
			-- Same zone already — skip (no charge).
			continue
		end
		local can, reason = GridService.canPlaceZone(cell.x, cell.z)
		if existing and (existing.density ~= nil or density ~= nil) then
			can = false
			reason = "Clear the existing zoning before changing density"
		end
		if can then
			-- Replacing a different empty zone is allowed.
			table.insert(newCells, cell)
		elseif reason and not blocked then
			blocked = cell
			blockedReason = reason
		end
	end

	-- Resolve frontage against the current road network before charging or changing any lots.
	local placeable = {}
	local skipped = 0
	local firstSkipped: Types.GridCoord? = nil
	for _, cell in newCells do
		if GridService.hasRoad(cell.x, cell.z) or GridService.hasBuilding(cell.x, cell.z) then
			continue
		end
		if roadsideOnly and not GridService.hasRoadAccess(cell.x, cell.z) then
			skipped += 1
			firstSkipped = firstSkipped or cell
			continue
		end
		table.insert(placeable, cell)
	end

	if #placeable == 0 then
		if firstSkipped then
			return {
				ok = false,
				message = string.format("%d skipped. Zone beside a road or turn off Roadside only.", skipped),
				blockedX = firstSkipped.x,
				blockedZ = firstSkipped.z,
			}
		end
		if blocked then
			return {
				ok = false,
				message = blockedReason or "No valid cells to zone",
				blockedX = blocked.x,
				blockedZ = blocked.z,
			}
		end
		return { ok = false, message = "No valid cells to zone" }
	end

	-- Charge only for cells that aren't already this zone type.
	local chargeCells = {}
	for _, cell in placeable do
		local existing = zoneData[GridUtil.cellKey(cell.x, cell.z)]
		if not existing or existing.zoneType ~= zt then
			table.insert(chargeCells, cell)
		end
	end

	local cost = #chargeCells * Config.ZONE_COST_PER_CELL
	if cost > 0 and not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for zoning.", "error")
		return { ok = false, message = "Insufficient funds", cost = cost, money = EconomyService.getMoney() }
	end

	if cost > 0 and not EconomyService.trySpend(cost, zt .. " zoning") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local placed = 0
	local requiresRoad = 0
	local placedCells = {}
	for _, cell in placeable do
		local key = GridUtil.cellKey(cell.x, cell.z)
		local existing = zoneData[key]

		if existing and existing.zoneType ~= zt then
			-- Remove old zone visual; keep no building (canPlace ensures none).
			ZoningService.removeZone(cell.x, cell.z, false)
		elseif existing and existing.zoneType == zt then
			continue
		end

		zoneData[key] = {
			x = cell.x,
			z = cell.z,
			zoneType = zt,
			density = density,
			buildingId = nil,
		}
		GridService.setZone(cell.x, cell.z, zt)
		zoneParts[key] = createZonePart(cell.x, cell.z, zt, density)
		placed += 1
		if not roadsideOnly and not GridService.hasRoadAccess(cell.x, cell.z) then
			requiresRoad += 1
		end
		table.insert(placedCells, { x = cell.x, z = cell.z, previous = existing })
	end

	-- Mark lots without road access so BuildingService / indicators can react.
	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses(placeable)

	local okH, ConstructionHistoryService = pcall(function()
		return require(script.Parent.ConstructionHistoryService)
	end)
	if okH and ConstructionHistoryService and ConstructionHistoryService.recordZonePlace then
		ConstructionHistoryService.recordZonePlace(placedCells, zt, cost, density)
	end

	local message = string.format("Zoned %d %s lots", placed, string.lower(zt))
	if skipped > 0 then
		message ..= string.format(". %d skipped without road frontage.", skipped)
	elseif requiresRoad > 0 then
		message ..= string.format(". %d need a road.", requiresRoad)
	end
	return {
		ok = true,
		message = message,
		cost = cost,
		money = EconomyService.getMoney(),
		cellsPlaced = placed,
	}
end

function ZoningService.restoreZoneCell(x: number, z: number, zoneType: string, density: Types.ResidentialDensity?)
	if not VALID_ZONES[zoneType] then
		return
	end
	if not GridUtil.inBounds(x, z) or GridService.hasRoad(x, z) or GridService.hasBuilding(x, z) then
		return
	end
	local zt = zoneType :: Types.ZoneType
	local key = GridUtil.cellKey(x, z)
	if zoneData[key] then
		ZoningService.removeZone(x, z, false)
	end
	zoneData[key] = { x = x, z = z, zoneType = zt, density = density, buildingId = nil }
	GridService.setZone(x, z, zt)
	zoneParts[key] = createZonePart(x, z, zt, density)
end

function ZoningService.getAllZones(): { [Types.CellKey]: Types.ZoneCellData }
	return zoneData
end

function ZoningService.getZoneCount(): (number, number)
	local total = 0
	local residential = 0
	for _, cell in zoneData do
		total += 1
		if cell.zoneType == "Residential" then
			residential += 1
		end
	end
	return total, residential
end

--- Empty zoned lots suitable for development.
function ZoningService.getDevelopableLots(): { Types.ZoneCellData }
	local lots = {}
	for _, data in zoneData do
		if data.buildingId == nil then
			table.insert(lots, data)
		end
	end
	return lots
end

function ZoningService.exportZones(): {
	{
		x: number,
		z: number,
		zoneType: Types.ZoneType,
		buildingId: string?,
		density: Types.ResidentialDensity?,
	}
}
	local list = {}
	for _, data in zoneData do
		table.insert(list, {
			x = data.x,
			z = data.z,
			zoneType = data.zoneType,
			density = data.density,
			buildingId = data.buildingId,
		})
	end
	return list
end

--- Restore zone cells without charging (buildingId linked later).
function ZoningService.restoreZones(zones: {
	{
		x: number,
		z: number,
		zoneType: Types.ZoneType,
		buildingId: string?,
		density: Types.ResidentialDensity?,
	}
})
	for _, z in zones do
		local x, zz = math.floor(z.x), math.floor(z.z)
		if not GridUtil.inBounds(x, zz) then
			continue
		end
		if not VALID_ZONES[z.zoneType] then
			continue
		end
		if GridService.hasRoad(x, zz) then
			continue
		end
		local key = GridUtil.cellKey(x, zz)
		if zoneData[key] then
			continue
		end
		zoneData[key] = {
			x = x,
			z = zz,
			zoneType = z.zoneType,
			density = z.density,
			buildingId = nil, -- linked when buildings restore
		}
		GridService.setZone(x, zz, z.zoneType)
		zoneParts[key] = createZonePart(x, zz, z.zoneType, z.density)
	end
end

function ZoningService.clearAll()
	local keys = {}
	for key in zoneData do
		table.insert(keys, key)
	end
	for _, key in keys do
		local x, z = GridUtil.parseKey(key)
		ZoningService.removeZone(x, z, false)
	end
end

return ZoningService
