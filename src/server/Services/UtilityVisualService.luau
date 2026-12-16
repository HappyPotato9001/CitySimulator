--!strict
--[[
	Upgrades utility conduits and facilities in Workspace.City.Utilities with
	detailed procedural 3D models from UtilityVisualKit without modifying core
	UtilityService simulation logic.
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
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)

local MapService = require(script.Parent.MapService)
local UtilityVisualKit = require(script.Parent.UtilityVisualKit)

local UtilityVisualService = {}

local FOLDER_NETWORKS: { { folderName: string, kind: "Power" | "Water" | "Sewage" } } = {
	{ folderName = UtilityConfig.FOLDER_POWER, kind = "Power" },
	{ folderName = UtilityConfig.FOLDER_WATER, kind = "Water" },
	{ folderName = UtilityConfig.FOLDER_SEWAGE, kind = "Sewage" },
}

local nodesByNetwork: { [string]: { [string]: boolean } } = {
	Power = {},
	Water = {},
	Sewage = {},
}
local conduitParts: { [string]: { [string]: BasePart } } = {
	Power = {},
	Water = {},
	Sewage = {},
}
local facilityCellsByModel: { [Instance]: { { key: string, x: number, z: number } } } = {}

local function refreshConduit(kind: string, x: number, z: number)
	local key = GridUtil.cellKey(x, z)
	local part = conduitParts[kind][key]
	if not part or not part.Parent then
		return
	end
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = true
	part.CastShadow = false

	local old = part:FindFirstChild("ConduitVisual")
	if old then
		old:Destroy()
	end

	local nodes = nodesByNetwork[kind]
	local neighbors: UtilityVisualKit.Neighbors = {
		n = nodes[GridUtil.cellKey(x, z - 1)] == true,
		s = nodes[GridUtil.cellKey(x, z + 1)] == true,
		e = nodes[GridUtil.cellKey(x + 1, z)] == true,
		w = nodes[GridUtil.cellKey(x - 1, z)] == true,
	}
	local worldCenter = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT)
	local visual = UtilityVisualKit.buildConduitVisual(kind, worldCenter, Config.GRID_SIZE, neighbors)
	visual.Parent = part
end

local function refreshCellAndNeighbors(kind: string, x: number, z: number)
	refreshConduit(kind, x, z)
	for _, n in GridUtil.neighbors4(x, z) do
		if GridUtil.inBounds(n.x, n.z) then
			refreshConduit(kind, n.x, n.z)
		end
	end
end

local function upgradeConduit(kind: string, inst: BasePart)
	local gx = inst:GetAttribute("GridX")
	local gz = inst:GetAttribute("GridZ")
	if typeof(gx) ~= "number" or typeof(gz) ~= "number" then
		return
	end
	local key = GridUtil.cellKey(gx, gz)
	nodesByNetwork[kind][key] = true
	conduitParts[kind][key] = inst
	refreshCellAndNeighbors(kind, gx, gz)
end

local function upgradeFacility(kind: string, model: Model)
	local facKind = model:GetAttribute("FacilityKind")
	if typeof(facKind) ~= "string" then
		return
	end
	local primary = model.PrimaryPart or model:FindFirstChild("Body")
	if not primary or not primary:IsA("BasePart") then
		return
	end
	local ox = primary:GetAttribute("GridX")
	local oz = primary:GetAttribute("GridZ")
	if typeof(ox) ~= "number" or typeof(oz) ~= "number" then
		return
	end

	local def = UtilityConfig.FACILITIES[facKind]
	local sizeCells = if def then def.size else 1

	-- Hide legacy primitive parts while keeping Body as an intact collision/query hitbox
	for _, desc in model:GetChildren() do
		if desc:IsA("BasePart") then
			desc.Transparency = 1
			desc.CastShadow = false
			if desc.Name ~= "Body" then
				desc.CanCollide = false
				desc.CanQuery = false
			end
		elseif desc.Name == "FacilityVisual_" .. facKind or string.sub(desc.Name, 1, 15) == "FacilityVisual_" then
			desc:Destroy()
		end
	end

	local cx = ox + (sizeCells - 1) * 0.5
	local cz = oz + (sizeCells - 1) * 0.5
	local groundCenter = GridUtil.gridToWorld(cx, cz, Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET)
	local visual = UtilityVisualKit.buildFacilityVisual(facKind, groundCenter, sizeCells, Config.GRID_SIZE)
	visual.Parent = model

	local cells = {}
	for dx = 0, sizeCells - 1 do
		for dz = 0, sizeCells - 1 do
			local cellX, cellZ = ox + dx, oz + dz
			local k = GridUtil.cellKey(cellX, cellZ)
			nodesByNetwork[kind][k] = true
			table.insert(cells, { key = k, x = cellX, z = cellZ })
		end
	end
	facilityCellsByModel[model] = cells
	for _, c in cells do
		refreshCellAndNeighbors(kind, c.x, c.z)
	end
end

local function onChildAdded(kind: string, child: Instance)
	task.defer(function()
		if not child.Parent then
			return
		end
		if child:IsA("BasePart") and child:GetAttribute("UtilityConduit") == kind then
			upgradeConduit(kind, child)
		elseif child:IsA("Model") and child:GetAttribute("FacilityKind") ~= nil then
			upgradeFacility(kind, child)
		end
	end)
end

local function onChildRemoved(kind: string, child: Instance)
	if child:IsA("BasePart") then
		local gx = child:GetAttribute("GridX")
		local gz = child:GetAttribute("GridZ")
		if typeof(gx) == "number" and typeof(gz) == "number" then
			local key = GridUtil.cellKey(gx, gz)
			if conduitParts[kind][key] == child then
				conduitParts[kind][key] = nil
				nodesByNetwork[kind][key] = nil
				refreshCellAndNeighbors(kind, gx, gz)
			end
		end
	elseif child:IsA("Model") then
		local cells = facilityCellsByModel[child]
		if cells then
			facilityCellsByModel[child] = nil
			for _, c in cells do
				if not conduitParts[kind][c.key] then
					nodesByNetwork[kind][c.key] = nil
				end
			end
			for _, c in cells do
				refreshCellAndNeighbors(kind, c.x, c.z)
			end
		end
	end
end

function UtilityVisualService.init()
	local utilRoot = MapService.getFolder(Config.FOLDER_UTILITIES)
	for _, entry in FOLDER_NETWORKS do
		local sub = utilRoot:FindFirstChild(entry.folderName)
		if sub then
			for _, existing in sub:GetChildren() do
				onChildAdded(entry.kind, existing)
			end
			sub.ChildAdded:Connect(function(child)
				onChildAdded(entry.kind, child)
			end)
			sub.ChildRemoved:Connect(function(child)
				onChildRemoved(entry.kind, child)
			end)
		end
	end
	debugLog("[UtilityVisualService] Ready")
end

return UtilityVisualService
