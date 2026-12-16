--!strict
--[[
	Phase 8 — grid-compatible terrain heights (not Roblox Terrain API).
	Each cell stores an integer height level; ground/road Y offset from it.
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
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)

local TerrainService = {}

local heights: { [Types.CellKey]: number } = {}
local visualParts: { [Types.CellKey]: BasePart } = {}
local dirty = false

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild("TerrainHeights")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "TerrainHeights"
	f.Parent = city
	return f
end

function TerrainService.init()
	folder()
	debugLog("[TerrainService] Grid height map ready")
end

function TerrainService.getHeight(x: number, z: number): number
	return heights[GridUtil.cellKey(x, z)] or 0
end

function TerrainService.getWorldY(x: number, z: number): number
	return Config.MAP_HEIGHT + TerrainService.getHeight(x, z) * RoadCatalog.ELEVATION_STEP
end

local function syncVisual(x: number, z: number)
	local h = TerrainService.getHeight(x, z)
	local key = GridUtil.cellKey(x, z)
	local existing = visualParts[key]
	if h <= 0 then
		if existing then
			existing:Destroy()
			visualParts[key] = nil
		end
		return
	end
	if not existing then
		local p = Instance.new("Part")
		p.Name = "Terrain_" .. key
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Ground
		p.Color = Color3.fromRGB(90, 110, 70)
		p.Parent = folder()
		visualParts[key] = p
		existing = p
	end
	local step = RoadCatalog.ELEVATION_STEP
	existing.Size = Vector3.new(Config.GRID_SIZE * 0.98, step * h, Config.GRID_SIZE * 0.98)
	existing.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + (step * h) / 2 - 0.05)
	existing.Transparency = 0.35
end

function TerrainService.setHeight(x: number, z: number, height: number)
	height = math.clamp(math.floor(height), RoadCatalog.TERRAIN_MIN_HEIGHT, RoadCatalog.TERRAIN_MAX_HEIGHT)
	local key = GridUtil.cellKey(x, z)
	if height <= 0 then
		heights[key] = nil
	else
		heights[key] = height
	end
	syncVisual(x, z)
	dirty = true
end

local function cellsInBrush(cx: number, cz: number, radius: number): { Types.GridCoord }
	local list = {}
	radius = math.clamp(math.floor(radius), 0, RoadCatalog.TERRAIN_MAX_BRUSH)
	for dx = -radius, radius do
		for dz = -radius, radius do
			if dx * dx + dz * dz <= radius * radius + 0.1 then
				local x, z = cx + dx, cz + dz
				if GridUtil.inBounds(x, z) then
					table.insert(list, { x = x, z = z })
				end
			end
		end
	end
	return list
end

function TerrainService.modify(
	_player: Player,
	mode: string,
	cx: number,
	cz: number,
	radius: number,
	strength: number?
): Types.ActionResult
	cx, cz = math.floor(cx), math.floor(cz)
	if not GridUtil.inBounds(cx, cz) then
		return { ok = false, message = "Out of bounds" }
	end
	local cells = cellsInBrush(cx, cz, radius)
	local delta = math.clamp(math.floor(strength or 1), 1, 2)
	local costPer = if mode == "Raise"
		then RoadCatalog.TERRAIN_RAISE_COST
		elseif mode == "Lower" then RoadCatalog.TERRAIN_LOWER_COST
		else RoadCatalog.TERRAIN_FLATTEN_COST
	local cost = #cells * costPer * delta
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	-- Protect buildings: refuse if brush covers a building cell
	for _, c in cells do
		if GridService.hasBuilding(c.x, c.z) then
			return { ok = false, message = "Terrain brush overlaps a building" }
		end
	end

	if not EconomyService.trySpend(cost, "Terrain edit") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local previousHeights = {}
	for _, c in cells do
		table.insert(previousHeights, { x = c.x, z = c.z, h = TerrainService.getHeight(c.x, c.z) })
	end

	local target = TerrainService.getHeight(cx, cz)
	if mode == "Flatten" then
		target = TerrainService.getHeight(cx, cz)
	end

	for _, c in cells do
		local h = TerrainService.getHeight(c.x, c.z)
		if mode == "Raise" then
			TerrainService.setHeight(c.x, c.z, h + delta)
		elseif mode == "Lower" then
			TerrainService.setHeight(c.x, c.z, h - delta)
		elseif mode == "Flatten" or mode == "Level" then
			TerrainService.setHeight(c.x, c.z, target)
		elseif mode == "Smooth" then
			local sum, n = 0, 0
			for _, ncell in GridUtil.neighbors4(c.x, c.z) do
				sum += TerrainService.getHeight(ncell.x, ncell.z)
				n += 1
			end
			sum += h
			n += 1
			TerrainService.setHeight(c.x, c.z, math.floor(sum / n + 0.5))
		end
	end

	local newHeights = {}
	for _, c in cells do
		table.insert(newHeights, { x = c.x, z = c.z, h = TerrainService.getHeight(c.x, c.z) })
	end

	-- Refresh road heights if present
	local RoadService = require(script.Parent.RoadService)
	for _, c in cells do
		if GridService.hasRoad(c.x, c.z) then
			RoadService.refreshElevation(c.x, c.z)
		end
	end

	local okH, ConstructionHistoryService = pcall(function()
		return require(script.Parent.ConstructionHistoryService)
	end)
	if okH and ConstructionHistoryService and ConstructionHistoryService.recordTerrainEdit then
		ConstructionHistoryService.recordTerrainEdit(previousHeights, newHeights, cost, "Terrain " .. mode)
	end

	return {
		ok = true,
		message = string.format("Terrain %s (%d cells)", mode, #cells),
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function TerrainService.exportHeights(): { { x: number, z: number, h: number } }
	local list = {}
	for key, h in heights do
		if h > 0 then
			local x, z = GridUtil.parseKey(key)
			table.insert(list, { x = x, z = z, h = h })
		end
	end
	return list
end

function TerrainService.restoreHeights(list: { { x: number, z: number, h: number } }?)
	heights = {}
	for _, p in visualParts do
		p:Destroy()
	end
	visualParts = {}
	if not list then
		return
	end
	for _, e in list do
		if typeof(e) == "table" and typeof(e.x) == "number" and typeof(e.z) == "number" then
			TerrainService.setHeight(e.x, e.z, e.h or 0)
		end
	end
end

function TerrainService.clearAll()
	TerrainService.restoreHeights({})
end

function TerrainService.isDirty(): boolean
	return dirty
end

function TerrainService.clearDirty()
	dirty = false
end

return TerrainService
