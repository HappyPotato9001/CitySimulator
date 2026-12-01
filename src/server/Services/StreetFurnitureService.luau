--!strict
--[[
	Phase 10 — sidewalks, streetlights, trees, benches, crosswalks.
	Sparse, deterministic placement keyed by road cells. Regenerates on demand.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Log)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)

local StreetFurnitureService = {}

local built = false
local lightParts: { BasePart } = {}
local dirty = true
local enabled = true
local currentQuality = VisualConfig.DEFAULT_QUALITY
local districtServiceCache: any = nil
local districtServiceLoaded = false

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(VisualConfig.FOLDER_FURNITURE)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = VisualConfig.FOLDER_FURNITURE
	f.Parent = city
	return f
end

local function hash(x: number, z: number, salt: number): number
	local n = x * 73856093 + z * 19349663 + salt * 83492791
	n = bit32.bxor(n, bit32.rshift(n, 13))
	return math.abs(n)
end

local function themeAt(x: number, z: number): string
	if not districtServiceLoaded then
		districtServiceLoaded = true
		local ok, svc = pcall(function()
			return require(script.Parent.DistrictService)
		end)
		if ok then
			districtServiceCache = svc
		end
	end
	if districtServiceCache and districtServiceCache.getArchThemeAt then
		return districtServiceCache.getArchThemeAt(x, z)
	end
	return VisualConfig.DEFAULT_ARCH_THEME
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	pos: Vector3,
	color: Color3,
	material: Enum.Material,
	collide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = false
	p.CastShadow = false
	p.Material = material
	p.Color = color
	p.Size = size
	p.Position = pos
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function StreetFurnitureService.init()
	folder()
	lightParts = {}
	built = false
	dirty = true
	print("[StreetFurnitureService] Ready")
end

function StreetFurnitureService.markDirty()
	dirty = true
end

function StreetFurnitureService.clear()
	local f = folder()
	f:ClearAllChildren()
	lightParts = {}
	built = false
	dirty = true
end

function StreetFurnitureService.rebuild()
	if not enabled then
		StreetFurnitureService.clear()
		return
	end
	local RoadService = require(script.Parent.RoadService)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	local TerrainService = require(script.Parent.TerrainService)
	local f = folder()
	f:ClearAllChildren()
	lightParts = {}

	local cells = RoadService.getAllRoadCells()
	local lights, trees, benches = 0, 0, 0
	local quality = currentQuality
	local maxLights = if quality <= 1 then 40 elseif quality >= 3 then 160 else VisualConfig.MAX_STREET_LIGHTS
	local maxTrees = if quality <= 1 then 50 elseif quality >= 3 then 240 else VisualConfig.MAX_STREET_TREES
	local maxBenches = if quality <= 1 then 0 elseif quality >= 3 then 80 else VisualConfig.MAX_BENCHES
	local stripeStep = if quality <= 1 then 2 else 1

	for _, cell in cells do
		local x, z = cell.x, cell.z
		local rType = RoadService.getRoadType(x, z)
		local def = RoadCatalog.get(rType)
		local yBase = TerrainService.getWorldY(x, z)
		local center = GridUtil.gridToWorld(x, z, yBase + 0.12)
		local h = hash(x, z, 7)
		local themeId = themeAt(x, z)
		local theme = VisualConfig.ARCH_THEMES[themeId] or VisualConfig.ARCH_THEMES.Traditional

		-- Sidewalks for zoning-friendly roads (both sides along X or Z inferred from neighbors)
		if def.allowsPedestrians and def.allowsZoning and rType ~= "Highway" then
			local w = VisualConfig.SIDEWALK_WIDTH
			local gs = Config.GRID_SIZE
			local half = gs * 0.5 * def.widthScale
			-- Place two sidewalk strips offset on X and Z sides when adjacent is not road
			if not GridService.hasRoad(x + 1, z) then
				makePart(
					f,
					"SW",
					Vector3.new(w, 0.12, gs * 0.92),
					center + Vector3.new(half * 0.55 + w * 0.35, 0, 0),
					VisualConfig.SIDEWALK_COLOR,
					Enum.Material.Concrete,
					true
				)
			end
			if not GridService.hasRoad(x - 1, z) then
				makePart(
					f,
					"SW",
					Vector3.new(w, 0.12, gs * 0.92),
					center + Vector3.new(-(half * 0.55 + w * 0.35), 0, 0),
					VisualConfig.SIDEWALK_COLOR,
					Enum.Material.Concrete,
					true
				)
			end
			if not GridService.hasRoad(x, z + 1) then
				makePart(
					f,
					"SW",
					Vector3.new(gs * 0.92, 0.12, w),
					center + Vector3.new(0, 0, half * 0.55 + w * 0.35),
					VisualConfig.SIDEWALK_COLOR,
					Enum.Material.Concrete,
					true
				)
			end
			if not GridService.hasRoad(x, z - 1) then
				makePart(
					f,
					"SW",
					Vector3.new(gs * 0.92, 0.12, w),
					center + Vector3.new(0, 0, -(half * 0.55 + w * 0.35)),
					VisualConfig.SIDEWALK_COLOR,
					Enum.Material.Concrete,
					true
				)
			end
		end

		-- Crosswalks at intersections (degree >= 3)
		local degree = RoadNetworkService.getDegree(GridUtil.cellKey(x, z))
		if degree >= 3 and def.allowsPedestrians then
			for i = 0, 3, stripeStep do
				local stripe = makePart(
					f,
					"XW",
					Vector3.new(Config.GRID_SIZE * 0.12, 0.08, Config.GRID_SIZE * 0.55),
					center + Vector3.new(-Config.GRID_SIZE * 0.22 + i * Config.GRID_SIZE * 0.14, 0.02, 0),
					VisualConfig.CROSSWALK_COLOR,
					Enum.Material.SmoothPlastic
				)
				stripe.Transparency = 0.15
			end
		end

		-- Streetlights
		if lights < maxLights and (h % VisualConfig.LIGHT_EVERY_N_CELLS == 0) and rType ~= "Pedestrian" then
			local pole = makePart(
				f,
				"LampPole",
				Vector3.new(0.22, 5.2, 0.22),
				center + Vector3.new(Config.GRID_SIZE * 0.38, 2.5, Config.GRID_SIZE * 0.38),
				VisualConfig.LAMP_POLE,
				Enum.Material.Metal
			)
			local head = makePart(
				f,
				"LampHead",
				Vector3.new(0.7, 0.35, 0.7),
				pole.Position + Vector3.new(0, 2.7, 0),
				VisualConfig.LAMP_GLOW,
				Enum.Material.Neon
			)
			head:SetAttribute("StreetLight", true)
			head:AddTag("CityStreetLight")
			head.Transparency = 0.35
			table.insert(lightParts, head)
			lights += 1
		end

		-- Trees
		if
			trees < maxTrees
			and theme.streetTrees
			and def.allowsZoning
			and rType ~= "Highway"
			and (h % VisualConfig.TREE_EVERY_N_CELLS == 1)
		then
			local offset = Vector3.new(Config.GRID_SIZE * 0.42, 0, -Config.GRID_SIZE * 0.35)
			local trunk = makePart(
				f,
				"Trunk",
				Vector3.new(0.35, 2.2, 0.35),
				center + offset + Vector3.new(0, 1.1, 0),
				VisualConfig.TREE_TRUNK,
				Enum.Material.Wood
			)
			makePart(
				f,
				"Foliage",
				Vector3.new(2.2, 2.0, 2.2),
				trunk.Position + Vector3.new(0, 1.8, 0),
				VisualConfig.TREE_FOLIAGE,
				Enum.Material.Grass
			)
			trees += 1
		end

		-- Benches
		if
			benches < maxBenches
			and theme.streetBenches
			and def.allowsPedestrians
			and (h % VisualConfig.FURNITURE_EVERY_N_CELLS == 2)
		then
			makePart(
				f,
				"Bench",
				Vector3.new(1.8, 0.35, 0.55),
				center + Vector3.new(-Config.GRID_SIZE * 0.4, 0.4, Config.GRID_SIZE * 0.4),
				VisualConfig.BENCH_COLOR,
				Enum.Material.Wood
			)
			benches += 1
		end
	end

	built = true
	dirty = false
	Log.debug(string.format("[StreetFurnitureService] Rebuilt lights=%d trees=%d benches=%d", lights, trees, benches))
end

function StreetFurnitureService.setQuality(quality: number)
	local q = math.clamp(math.floor(quality), 1, 3)
	if q ~= currentQuality then
		currentQuality = q
		dirty = true
	end
end

function StreetFurnitureService.getQuality(): number
	return currentQuality
end

function StreetFurnitureService.setEnabled(value: boolean)
	enabled = value == true
	if not enabled then
		StreetFurnitureService.clear()
	else
		dirty = true
	end
end

function StreetFurnitureService.isEnabled(): boolean
	return enabled
end

function StreetFurnitureService.ensureBuilt()
	if not enabled then
		return
	end
	if dirty or not built then
		StreetFurnitureService.rebuild()
	end
end

function StreetFurnitureService.setLightsEnabled(on: boolean)
	for _, p in lightParts do
		if p.Parent then
			p.Material = Enum.Material.Neon
			p.Color = if on then VisualConfig.LAMP_GLOW else Color3.fromRGB(80, 80, 85)
			p.Transparency = if on then 0.05 else 0.55
		end
	end
end

function StreetFurnitureService.getLightCount(): number
	return #lightParts
end

return StreetFurnitureService
