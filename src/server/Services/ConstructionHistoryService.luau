--!strict
--[[
	Phase 13 — session undo/redo for supported construction ops.
	Does not persist across saves. Clears on world load.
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

local Types = require(ReplicatedStorage.Shared.Types)
local EconomyService = require(script.Parent.EconomyService)

local ConstructionHistoryService = {}

local MAX_DEPTH = 32

export type HistoryEntry = {
	label: string,
	undo: () -> boolean, -- returns true if applied
	redo: () -> boolean,
	costDelta: number, -- money change of the original op (spend is negative)
}

local undoStack: { HistoryEntry } = {}
local redoStack: { HistoryEntry } = {}
local recording = true -- suppress nested records during undo/redo

function ConstructionHistoryService.clear()
	undoStack = {}
	redoStack = {}
end

function ConstructionHistoryService.setRecording(value: boolean)
	recording = value
end

function ConstructionHistoryService.push(entry: HistoryEntry)
	if not recording then
		return
	end
	table.insert(undoStack, entry)
	while #undoStack > MAX_DEPTH do
		table.remove(undoStack, 1)
	end
	redoStack = {}
end

function ConstructionHistoryService.canUndo(): boolean
	return #undoStack > 0
end

function ConstructionHistoryService.canRedo(): boolean
	return #redoStack > 0
end

function ConstructionHistoryService.getStatus(): { undo: number, redo: number, undoLabel: string?, redoLabel: string? }
	return {
		undo = #undoStack,
		redo = #redoStack,
		undoLabel = if #undoStack > 0 then undoStack[#undoStack].label else nil,
		redoLabel = if #redoStack > 0 then redoStack[#redoStack].label else nil,
	}
end

function ConstructionHistoryService.undo(_player: Player): Types.ActionResult
	if #undoStack == 0 then
		return { ok = false, message = "Nothing to undo" }
	end
	local entry = table.remove(undoStack) :: HistoryEntry
	recording = false
	local ok = false
	local success, err = pcall(function()
		ok = entry.undo()
	end)
	recording = true
	if not success then
		warn("[ConstructionHistory] Undo error:", err)
		table.insert(undoStack, entry) -- put back
		return { ok = false, message = "Undo failed" }
	end
	if not ok then
		table.insert(undoStack, entry)
		return { ok = false, message = "Undo could not be applied safely" }
	end
	table.insert(redoStack, entry)
	return {
		ok = true,
		message = "Undid: " .. entry.label,
		money = EconomyService.getMoney(),
	}
end

function ConstructionHistoryService.redo(_player: Player): Types.ActionResult
	if #redoStack == 0 then
		return { ok = false, message = "Nothing to redo" }
	end
	local entry = table.remove(redoStack) :: HistoryEntry
	recording = false
	local ok = false
	local success, err = pcall(function()
		ok = entry.redo()
	end)
	recording = true
	if not success then
		warn("[ConstructionHistory] Redo error:", err)
		table.insert(redoStack, entry)
		return { ok = false, message = "Redo failed" }
	end
	if not ok then
		table.insert(redoStack, entry)
		return { ok = false, message = "Redo could not be applied safely" }
	end
	table.insert(undoStack, entry)
	return {
		ok = true,
		message = "Redid: " .. entry.label,
		money = EconomyService.getMoney(),
	}
end

--- Helper: record road placement (cells newly added).
type StrokeCell = { x: number, z: number, dx: number?, dz: number?, previous: Types.ZoneCellData? }

local function sameZone(cell: StrokeCell, current: Types.ZoneCellData?): boolean
	local old = cell.previous
	return (not old and not current)
		or (
			old ~= nil
			and current ~= nil
			and not current.buildingId
			and old.zoneType == current.zoneType
			and old.density == current.density
		)
end

function ConstructionHistoryService.recordRoadPlace(cells: { StrokeCell }, roadType: string, cost: number)
	if #cells == 0 then
		return
	end
	local RoadService = require(script.Parent.RoadService)
	local ZoningService = require(script.Parent.ZoningService)
	local GridService = require(script.Parent.GridService)
	local copied = table.clone(cells)
	ConstructionHistoryService.push({
		label = string.format("Road ×%d", #copied),
		costDelta = -cost,
		undo = function()
			for _, c in copied do
				if not RoadService.hasRoad(c.x, c.z) or RoadService.getRoadType(c.x, c.z) ~= roadType then
					return false
				end
			end
			for _, c in copied do
				RoadService.removeRoad(c.x, c.z, false)
				if c.previous then
					ZoningService.restoreZoneCell(c.x, c.z, c.previous.zoneType, c.previous.density)
				end
			end
			if cost > 0 then
				EconomyService.addMoney(cost, "undo_road")
			end
			return true
		end,
		redo = function()
			if cost > 0 and not EconomyService.canAfford(cost) then
				return false
			end
			for _, c in copied do
				if not GridService.canPlaceRoad(c.x, c.z) or not sameZone(c, ZoningService.getZone(c.x, c.z)) then
					return false
				end
			end
			if cost > 0 and not EconomyService.trySpend(cost, "redo_road") then
				return false
			end
			local elev = 0
			local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
			local def = RoadCatalog.get(roadType)
			if def.elevated then
				elev = 1
			end
			for _, c in copied do
				RoadService.restoreRoadCell(c.x, c.z, roadType, elev, c.dx, c.dz)
			end
			require(script.Parent.BuildingService).refreshNearbyStatuses(copied)
			require(script.Parent.TransitService).onRoadChanged()
			require(script.Parent.RoadNetworkService).notifyGraphChanged()
			return true
		end,
	})
end

function ConstructionHistoryService.recordZonePlace(
	cells: { StrokeCell },
	zoneType: string,
	cost: number,
	density: Types.ResidentialDensity?
)
	if #cells == 0 then
		return
	end
	local ZoningService = require(script.Parent.ZoningService)
	local GridService = require(script.Parent.GridService)
	local copied = table.clone(cells)
	ConstructionHistoryService.push({
		label = string.format("Zone %s ×%d", zoneType, #copied),
		costDelta = -cost,
		undo = function()
			for _, c in copied do
				local zone = ZoningService.getZone(c.x, c.z)
				if not zone or zone.zoneType ~= zoneType or zone.density ~= density or zone.buildingId then
					return false
				end
			end
			for _, c in copied do
				ZoningService.removeZone(c.x, c.z, false)
				if c.previous then
					ZoningService.restoreZoneCell(c.x, c.z, c.previous.zoneType, c.previous.density)
				end
			end
			if cost > 0 then
				EconomyService.addMoney(cost, "undo_zone")
			end
			return true
		end,
		redo = function()
			if cost > 0 and not EconomyService.canAfford(cost) then
				return false
			end
			for _, c in copied do
				if not GridService.canPlaceZone(c.x, c.z) or not sameZone(c, ZoningService.getZone(c.x, c.z)) then
					return false
				end
			end
			if cost > 0 and not EconomyService.trySpend(cost, "redo_zone") then
				return false
			end
			for _, c in copied do
				ZoningService.restoreZoneCell(c.x, c.z, zoneType, density)
			end
			return true
		end,
	})
end

--- Record terrain brush: previousHeights is { {x,z,h}, ... } before change.
function ConstructionHistoryService.recordTerrainEdit(
	previousHeights: { { x: number, z: number, h: number } },
	newHeights: { { x: number, z: number, h: number } },
	cost: number,
	label: string?
)
	if #previousHeights == 0 and #newHeights == 0 then
		return
	end
	local TerrainService = require(script.Parent.TerrainService)
	local RoadService = require(script.Parent.RoadService)
	local prev = table.clone(previousHeights)
	local nxt = table.clone(newHeights)
	local function applyList(list: { { x: number, z: number, h: number } })
		for _, e in list do
			TerrainService.setHeight(e.x, e.z, e.h or 0)
			if RoadService.hasRoad(e.x, e.z) then
				RoadService.refreshElevation(e.x, e.z)
			end
		end
	end
	ConstructionHistoryService.push({
		label = label or "Terrain edit",
		costDelta = -cost,
		undo = function()
			applyList(prev)
			if cost > 0 then
				EconomyService.addMoney(cost, "undo_terrain")
			end
			return true
		end,
		redo = function()
			if cost > 0 and not EconomyService.canAfford(cost) then
				return false
			end
			if cost > 0 and not EconomyService.trySpend(cost, "redo_terrain") then
				return false
			end
			applyList(nxt)
			return true
		end,
	})
end

function ConstructionHistoryService.recordRailChain(
	placedSegs: {
		{
			x: number,
			z: number,
			heading: number,
			shape: string,
			elevation: number?,
		}
	},
	cost: number
)
	if #placedSegs == 0 then
		return
	end
	local copied = {}
	for _, s in placedSegs do
		table.insert(copied, {
			x = s.x,
			z = s.z,
			heading = s.heading,
			shape = s.shape,
			elevation = s.elevation,
		})
	end
	ConstructionHistoryService.push({
		label = string.format("Rail ×%d", #copied),
		costDelta = -cost,
		undo = function()
			local RailService = require(script.Parent.RailService)
			if not RailService.removeSegmentsNoRefund(copied) then
				return false
			end
			if cost > 0 then
				EconomyService.addMoney(cost, "undo_rail_chain")
			end
			return true
		end,
		redo = function()
			local RailService = require(script.Parent.RailService)
			return RailService.restoreSegmentsExact(copied, cost)
		end,
	})
end

function ConstructionHistoryService.init()
	ConstructionHistoryService.clear()
	debugLog("[ConstructionHistoryService] Undo/redo ready (session)")
end

return ConstructionHistoryService
