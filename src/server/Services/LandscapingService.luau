--!strict
--[[
	Phase 13 — decorative landscaping (trees / greenery) on empty cells.
	Avoids roads, buildings, and utility facilities. Persists with saves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local TerrainService = require(script.Parent.TerrainService)

local LandscapingService = {}

local TREE_COST = 75
local FOLDER = "Landscaping"
local MAX_TREES = 2500

type Tree = { x: number, z: number, model: Model? }

local trees: { [Types.CellKey]: Tree } = {}

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = FOLDER
	f.Parent = city
	return f
end

local function createTree(x: number, z: number): Model
	local model = Instance.new("Model")
	model.Name = "Tree_" .. GridUtil.cellKey(x, z)
	local yBase = TerrainService.getWorldY(x, z)
	local trunk = Instance.new("Part")
	trunk.Name = "Trunk"
	trunk.Anchored = true
	trunk.CanCollide = false
	trunk.CanQuery = false
	trunk.Material = Enum.Material.Wood
	trunk.Color = Color3.fromRGB(90, 60, 40)
	trunk.Size = Vector3.new(0.55, 2.2, 0.55)
	trunk.Position = GridUtil.gridToWorld(x, z, yBase + 1.1)
	trunk.Parent = model
	local canopy = Instance.new("Part")
	canopy.Name = "Canopy"
	canopy.Anchored = true
	canopy.CanCollide = false
	canopy.CanQuery = false
	canopy.Shape = Enum.PartType.Ball
	canopy.Material = Enum.Material.Grass
	canopy.Color = Color3.fromRGB(50, 120, 55)
	canopy.Size = Vector3.new(2.4, 2.4, 2.4)
	canopy.Position = GridUtil.gridToWorld(x, z, yBase + 2.8)
	canopy.Parent = model
	model.PrimaryPart = trunk
	model:SetAttribute("GridX", x)
	model:SetAttribute("GridZ", z)
	model:SetAttribute("Landscaping", "Tree")
	model.Parent = folder()
	return model
end

function LandscapingService.init()
	folder()
	trees = {}
	print("[LandscapingService] Decorative trees ready")
end

function LandscapingService.getTreeCost(): number
	return TREE_COST
end

function LandscapingService.hasTree(x: number, z: number): boolean
	return trees[GridUtil.cellKey(x, z)] ~= nil
end

function LandscapingService.placeTree(player: Player, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	local key = GridUtil.cellKey(x, z)
	if trees[key] then
		return { ok = false, message = "Tree already here" }
	end
	local count = 0
	for _ in trees do
		count += 1
	end
	if count >= MAX_TREES then
		return { ok = false, message = "Tree limit reached" }
	end
	local occ = GridService.get(x, z)
	if occ.hasRoad or occ.buildingId or occ.utilityFacilityId or occ.busStopId then
		return { ok = false, message = "Cannot plant on occupied cell" }
	end
	if not EconomyService.canAfford(TREE_COST) then
		return { ok = false, message = "Insufficient funds", cost = TREE_COST }
	end
	if not EconomyService.trySpend(TREE_COST, "Tree") then
		return { ok = false, message = "Insufficient funds", cost = TREE_COST }
	end
	trees[key] = { x = x, z = z, model = createTree(x, z) }
	return { ok = true, message = "Tree planted", cost = TREE_COST, money = EconomyService.getMoney() }
end

function LandscapingService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local key = GridUtil.cellKey(x, z)
	local t = trees[key]
	if not t then
		return nil
	end
	if t.model then
		t.model:Destroy()
	end
	trees[key] = nil
	if doRefund then
		EconomyService.refund(math.floor(TREE_COST * 0.25), "Tree remove")
	end
	return { ok = true, message = "Tree removed", money = EconomyService.getMoney() }
end

function LandscapingService.getGreenBonusNear(x: number, z: number, radius: number): number
	local bonus = 0
	local r2 = radius * radius
	for _, t in trees do
		local dx, dz = t.x - x, t.z - z
		if dx * dx + dz * dz <= r2 then
			bonus += 0.35
		end
	end
	return math.min(bonus, 8)
end

function LandscapingService.exportState(): { { x: number, z: number } }
	local list = {}
	for _, t in trees do
		table.insert(list, { x = t.x, z = t.z })
	end
	return list
end

function LandscapingService.restoreState(list: { any }?)
	LandscapingService.clearAll()
	if typeof(list) ~= "table" then
		return
	end
	for _, e in list do
		if typeof(e) == "table" and typeof(e.x) == "number" and typeof(e.z) == "number" then
			local x, z = math.floor(e.x), math.floor(e.z)
			if GridUtil.inBounds(x, z) and not GridService.hasRoad(x, z) and not GridService.hasBuilding(x, z) then
				local key = GridUtil.cellKey(x, z)
				if not trees[key] then
					trees[key] = { x = x, z = z, model = createTree(x, z) }
				end
			end
		end
	end
end

function LandscapingService.clearAll()
	for _, t in trees do
		if t.model then
			t.model:Destroy()
		end
	end
	trees = {}
end

function LandscapingService.getCount(): number
	local n = 0
	for _ in trees do
		n += 1
	end
	return n
end

return LandscapingService
