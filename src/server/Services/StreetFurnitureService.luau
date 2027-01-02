--!strict
--[[
	Phase 10 — streetlights, trees, and benches.
	Sparse, deterministic placement keyed by road cells. Regenerates on demand.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Log)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)

local MapService = require(script.Parent.MapService)

local StreetFurnitureService = {}

local built = false
local lightParts: { BasePart } = {}
local pointLights: { PointLight } = {}
local lightsOn = false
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
	collide: boolean?,
	shape: Enum.PartType?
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
	if shape then
		p.Shape = shape
	end
	p.Position = pos
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function StreetFurnitureService.init()
	folder()
	lightParts = {}
	pointLights = {}
	built = false
	dirty = true
	Log.debug("[StreetFurnitureService] Ready")
end

function StreetFurnitureService.markDirty()
	dirty = true
end

function StreetFurnitureService.clear()
	local f = folder()
	f:ClearAllChildren()
	lightParts = {}
	pointLights = {}
	built = false
	dirty = true
end

function StreetFurnitureService.rebuild()
	if not enabled then
		StreetFurnitureService.clear()
		return
	end
	local RoadService = require(script.Parent.RoadService)
	local f = folder()
	f:ClearAllChildren()
	lightParts = {}
	pointLights = {}

	local cells = RoadService.getAllRoadCells()
	table.sort(cells, function(a, b)
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.z < b.z
	end)
	local roadGraph = if RoadService.getGraph then RoadService.getGraph() else nil
	local lights, trees, benches, hydrants = 0, 0, 0, 0
	local quality = currentQuality
	local maxLights = if quality <= 1 then 40 elseif quality >= 3 then 160 else VisualConfig.MAX_STREET_LIGHTS
	local maxTrees = if quality <= 1 then 50 elseif quality >= 3 then 240 else VisualConfig.MAX_STREET_TREES
	local maxBenches = if quality <= 1 then 0 elseif quality >= 3 then 80 else VisualConfig.MAX_BENCHES
	local maxHydrants = if quality <= 1 then 0 elseif quality >= 3 then 50 else 28

	for _, cell in cells do
		local x, z = cell.x, cell.z
		if roadGraph then
			local edges = roadGraph[GridUtil.cellKey(x, z)]
			if edges then
				local degree = 0
				for _ in edges do
					degree += 1
					if degree >= 3 then
						break
					end
				end
				if degree >= 3 then
					-- Keep crosswalks and sightlines clear at 3-way and 4-way intersections
					continue
				end
			end
		end
		local rType = RoadService.getRoadType(x, z)
		local def = RoadCatalog.get(rType)
		local walk = RoadService.getPedestrianSurface(x, z)
		if not walk then
			continue
		end
		local cellCenter = GridUtil.gridToWorld(x, z, walk.Y)
		local stripRunsZ = math.abs(walk.X - cellCenter.X) > math.abs(walk.Z - cellCenter.Z)
		local tangent = if stripRunsZ then Vector3.zAxis else Vector3.xAxis
		local layout = PlayerScaleRules.roadLayout(rType, Config.GRID_SIZE)
		local inward = if rType == "Pedestrian"
			then (Vector3.new(-tangent.Z, 0, tangent.X)) * (layout.roadWidth * 0.4)
			else Vector3.new(math.sign(cellCenter.X - walk.X), 0, math.sign(cellCenter.Z - walk.Z))
		local outward = -inward
		local h = hash(x, z, 7)
		local themeId = themeAt(x, z)
		local theme = VisualConfig.ARCH_THEMES[themeId] or VisualConfig.ARCH_THEMES.Traditional

		-- Streetlights (mounted near curb with overhanging cantilevered arm toward road)
		if lights < maxLights and (h % VisualConfig.LIGHT_EVERY_N_CELLS == 0) and rType ~= "Pedestrian" then
			local lampBasePos = walk + inward * (layout.sidewalkWidth * 0.26) - tangent * 3.8
			makePart(
				f,
				"LampPlinth",
				Vector3.new(0.55, 0.5, 0.55),
				lampBasePos + Vector3.new(0, 0.25, 0),
				Color3.fromRGB(58, 64, 72),
				Enum.Material.Metal
			)
			local pole = makePart(
				f,
				"LampPole",
				Vector3.new(0.24, PlayerScaleRules.LAMP_HEIGHT, 0.24),
				lampBasePos + Vector3.new(0, PlayerScaleRules.LAMP_HEIGHT / 2, 0),
				VisualConfig.LAMP_POLE,
				Enum.Material.Metal
			)
			makePart(
				f,
				"LampArm",
				if math.abs(inward.X) > math.abs(inward.Z)
					then Vector3.new(1.6, 0.16, 0.16)
					else Vector3.new(0.16, 0.16, 1.6),
				pole.Position + inward * 0.72 + Vector3.new(0, PlayerScaleRules.LAMP_HEIGHT / 2 - 0.08, 0),
				VisualConfig.LAMP_POLE,
				Enum.Material.Metal
			)
			local head = makePart(
				f,
				"LampHead",
				Vector3.new(0.75, 0.24, 0.55),
				pole.Position + inward * 1.45 + Vector3.new(0, PlayerScaleRules.LAMP_HEIGHT / 2 - 0.18, 0),
				if lightsOn then VisualConfig.LAMP_GLOW else Color3.fromRGB(80, 80, 85),
				Enum.Material.Neon
			)
			head:SetAttribute("StreetLight", true)
			head:AddTag("CityStreetLight")
			head.Transparency = if lightsOn then 0.05 else 0.35
			if quality >= 2 and #pointLights < 48 then
				local pl = Instance.new("PointLight")
				pl.Name = "LampLight"
				pl.Color = VisualConfig.LAMP_GLOW
				pl.Range = 22
				pl.Brightness = 0.85
				pl.Enabled = lightsOn
				pl.Parent = head
				table.insert(pointLights, pl)
			end
			table.insert(lightParts, head)
			lights += 1
		end

		-- Layered rounded street trees placed on the OUTER sidewalk away from road lanes
		if
			trees < maxTrees
			and theme.streetTrees
			and def.allowsZoning
			and rType ~= "Highway"
			and layout.sidewalkWidth >= 2.5
			and (h % VisualConfig.TREE_EVERY_N_CELLS == 1)
		then
			local treePos = walk + outward * (layout.sidewalkWidth * 0.24) + tangent * 3.6
			makePart(
				f,
				"TreeGrate",
				Vector3.new(1.6, 0.08, 1.6),
				treePos + Vector3.new(0, 0.04, 0),
				Color3.fromRGB(54, 58, 64),
				Enum.Material.Metal
			)
			local trunkH = PlayerScaleRules.TREE_TRUNK_HEIGHT
			makePart(
				f,
				"Trunk",
				Vector3.new(0.75, trunkH, 0.75),
				treePos + Vector3.new(0, trunkH * 0.5, 0),
				VisualConfig.TREE_TRUNK,
				Enum.Material.Wood
			)
			local crownBase = treePos + Vector3.new(0, trunkH + 1.0, 0)
			makePart(
				f,
				"Foliage",
				Vector3.new(6.4, 5.8, 6.4),
				crownBase,
				VisualConfig.TREE_FOLIAGE,
				Enum.Material.Grass,
				false,
				Enum.PartType.Ball
			)
			makePart(
				f,
				"FoliageCrown",
				Vector3.new(5.0, 4.4, 5.0),
				crownBase + Vector3.new(0, 2.3, 0),
				VisualConfig.TREE_FOLIAGE:Lerp(Color3.fromRGB(115, 168, 92), 0.35),
				Enum.Material.Grass,
				false,
				Enum.PartType.Ball
			)
			makePart(
				f,
				"FoliageSide",
				Vector3.new(4.6, 4.2, 4.6),
				crownBase + outward * 0.85 + Vector3.new(0, 0.55, 0),
				VisualConfig.TREE_FOLIAGE:Lerp(Color3.fromRGB(48, 96, 54), 0.3),
				Enum.Material.Grass,
				false,
				Enum.PartType.Ball
			)
			trees += 1
		end

		-- Benches (outer sidewalk with slatted backrest facing street)
		if
			benches < maxBenches
			and theme.streetBenches
			and def.allowsPedestrians
			and layout.sidewalkWidth >= 2.5
			and (
				h % VisualConfig.FURNITURE_EVERY_N_CELLS
				== (if VisualConfig.FURNITURE_EVERY_N_CELLS > 2 then 2 else 1)
			)
		then
			local benchPos = walk + outward * (layout.sidewalkWidth * 0.22)
			makePart(
				f,
				"Bench",
				if stripRunsZ then Vector3.new(1.1, 0.24, 3.8) else Vector3.new(3.8, 0.24, 1.1),
				benchPos + Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT, 0),
				VisualConfig.BENCH_COLOR,
				Enum.Material.Wood
			)
			makePart(
				f,
				"BenchBack",
				if stripRunsZ then Vector3.new(0.18, 0.85, 3.8) else Vector3.new(3.8, 0.85, 0.18),
				benchPos + outward * 0.46 + Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT + 0.5, 0),
				VisualConfig.BENCH_COLOR,
				Enum.Material.Wood
			)
			for _, sign in { -1, 1 } do
				makePart(
					f,
					"Bench leg",
					Vector3.new(0.28, PlayerScaleRules.BENCH_HEIGHT, 0.28),
					benchPos + tangent * (sign * 1.4) + Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT / 2, 0),
					VisualConfig.LAMP_POLE,
					Enum.Material.Metal
				)
			end
			local seat = Instance.new("Seat")
			seat.Name = "SidewalkSeat"
			seat.Size = if stripRunsZ then Vector3.new(1.0, 0.35, 3.2) else Vector3.new(3.2, 0.35, 1.0)
			seat.Position = benchPos + Vector3.new(0, PlayerScaleRules.BENCH_HEIGHT + 0.2, 0)
			seat.Anchored = true
			seat.CanCollide = false
			seat.Transparency = 1
			seat.Parent = f
			makePart(
				f,
				"StreetBin",
				Vector3.new(0.65, 1.1, 0.65),
				benchPos + tangent * 2.4 + Vector3.new(0, 0.55, 0),
				Color3.fromRGB(58, 66, 76),
				Enum.Material.Metal
			)
			benches += 1
		end

		-- Curbside fire hydrants on outer sidewalk
		if
			hydrants < maxHydrants
			and def.allowsZoning
			and rType ~= "Highway"
			and layout.sidewalkWidth >= 2.5
			and (h % 9 == 4)
		then
			local hPos = walk + outward * (layout.sidewalkWidth * 0.25) - tangent * 3.4
			local hydrant = makePart(
				f,
				"FireHydrant",
				Vector3.new(1.15, 0.52, 0.52),
				hPos + Vector3.new(0, 0.575, 0),
				Color3.fromRGB(198, 42, 38),
				Enum.Material.Metal,
				false,
				Enum.PartType.Cylinder
			)
			hydrant.CFrame = CFrame.new(hPos + Vector3.new(0, 0.575, 0)) * CFrame.Angles(0, 0, math.rad(90))
			makePart(
				f,
				"HydrantCap",
				Vector3.new(0.62, 0.22, 0.62),
				hPos + Vector3.new(0, 1.18, 0),
				Color3.fromRGB(224, 228, 232),
				Enum.Material.Metal
			)
			hydrants += 1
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
	lightsOn = on == true
	for _, p in lightParts do
		if p.Parent then
			p.Material = Enum.Material.Neon
			p.Color = if on then VisualConfig.LAMP_GLOW else Color3.fromRGB(80, 80, 85)
			p.Transparency = if on then 0.05 else 0.55
		end
	end
	for _, pl in pointLights do
		if pl.Parent then
			pl.Enabled = lightsOn
		end
	end
end

function StreetFurnitureService.getLightCount(): number
	return #lightParts
end

return StreetFurnitureService
