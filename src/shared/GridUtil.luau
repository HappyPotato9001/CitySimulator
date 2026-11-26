--!strict
--[[
	Shared grid math utilities.
	Grid origin is at world (0, MAP_HEIGHT, 0) centered on the map.
	Cell (0,0) is the south-west corner of the map in grid space.
]]

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local GridUtil = {}

local halfMapStuds = (Config.MAP_CELLS * Config.GRID_SIZE) / 2

function GridUtil.cellKey(x: number, z: number): Types.CellKey
	return string.format("%d,%d", x, z)
end

function GridUtil.parseKey(key: Types.CellKey): (number, number)
	local sx, sz = string.match(key, "^(%-?%d+),(%-?%d+)$")
	assert(sx and sz, "Invalid cell key: " .. tostring(key))
	return tonumber(sx) :: number, tonumber(sz) :: number
end

function GridUtil.inBounds(x: number, z: number): boolean
	return x >= 0 and z >= 0 and x < Config.MAP_CELLS and z < Config.MAP_CELLS
end

--- World position → nearest grid cell indices (floored toward cell origin).
function GridUtil.worldToGrid(worldPos: Vector3): (number, number)
	local localX = worldPos.X + halfMapStuds
	local localZ = worldPos.Z + halfMapStuds
	local gx = math.floor(localX / Config.GRID_SIZE)
	local gz = math.floor(localZ / Config.GRID_SIZE)
	return gx, gz
end

--- Center of a grid cell in world space.
function GridUtil.gridToWorld(x: number, z: number, y: number?): Vector3
	local wx = (x + 0.5) * Config.GRID_SIZE - halfMapStuds
	local wz = (z + 0.5) * Config.GRID_SIZE - halfMapStuds
	return Vector3.new(wx, y or Config.MAP_HEIGHT, wz)
end

--- Clamp a world hit position onto the map surface and return grid coords.
function GridUtil.clampWorldToGrid(worldPos: Vector3): (number, number, Vector3)
	local gx, gz = GridUtil.worldToGrid(worldPos)
	gx = math.clamp(gx, 0, Config.MAP_CELLS - 1)
	gz = math.clamp(gz, 0, Config.MAP_CELLS - 1)
	return gx, gz, GridUtil.gridToWorld(gx, gz)
end

--- Axis-aligned straight path between two cells (Manhattan, no diagonals).
--- Prefers moving along the longer axis first when both axes differ —
--- for Phase 1 we force single-axis: if both differ, project onto major axis.
function GridUtil.straightPath(startX: number, startZ: number, endX: number, endZ: number): { Types.GridCoord }
	local path: { Types.GridCoord } = {}
	local dx = endX - startX
	local dz = endZ - startZ

	-- Force axis-aligned: if both change, keep the larger delta axis only.
	if dx ~= 0 and dz ~= 0 then
		if math.abs(dx) >= math.abs(dz) then
			dz = 0
			endZ = startZ
		else
			dx = 0
			endX = startX
		end
	end

	local steps = math.max(math.abs(dx), math.abs(dz))
	if steps == 0 then
		table.insert(path, { x = startX, z = startZ })
		return path
	end

	local stepX = if dx == 0 then 0 else (if dx > 0 then 1 else -1)
	local stepZ = if dz == 0 then 0 else (if dz > 0 then 1 else -1)

	for i = 0, steps do
		table.insert(path, {
			x = startX + stepX * i,
			z = startZ + stepZ * i,
		})
	end

	return path
end

--- Inclusive rectangle of cells.
function GridUtil.rectCells(minX: number, minZ: number, maxX: number, maxZ: number): { Types.GridCoord }
	if minX > maxX then
		minX, maxX = maxX, minX
	end
	if minZ > maxZ then
		minZ, maxZ = maxZ, minZ
	end

	local cells: { Types.GridCoord } = {}
	for x = minX, maxX do
		for z = minZ, maxZ do
			table.insert(cells, { x = x, z = z })
		end
	end
	return cells
end

function GridUtil.neighbors4(x: number, z: number): { Types.GridCoord }
	return {
		{ x = x + 1, z = z },
		{ x = x - 1, z = z },
		{ x = x, z = z + 1 },
		{ x = x, z = z - 1 },
	}
end

function GridUtil.mapHalfStuds(): number
	return halfMapStuds
end

function GridUtil.mapStudSize(): number
	return Config.MAP_CELLS * Config.GRID_SIZE
end

return GridUtil
