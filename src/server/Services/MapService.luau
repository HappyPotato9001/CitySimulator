--!strict
--[[
	Creates the buildable ground plane and City folder hierarchy in Workspace.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local GridUtil = require(game:GetService("ReplicatedStorage").Shared.GridUtil)

local MapService = {}

local cityFolder: Folder? = nil

function MapService.init()
	-- Remove default Baseplate if Rojo placed one; we build our own ground.
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	local existing = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if existing then
		existing:Destroy()
	end

	local city = Instance.new("Folder")
	city.Name = Config.FOLDER_CITY
	city.Parent = Workspace
	cityFolder = city

	local groundFolder = Instance.new("Folder")
	groundFolder.Name = Config.FOLDER_GROUND
	groundFolder.Parent = city

	local roads = Instance.new("Folder")
	roads.Name = Config.FOLDER_ROADS
	roads.Parent = city

	local zones = Instance.new("Folder")
	zones.Name = Config.FOLDER_ZONES
	zones.Parent = city

	local buildings = Instance.new("Folder")
	buildings.Name = Config.FOLDER_BUILDINGS
	buildings.Parent = city

	local utilities = Instance.new("Folder")
	utilities.Name = Config.FOLDER_UTILITIES
	utilities.Parent = city

	local UtilityConfig = require(game:GetService("ReplicatedStorage").Shared.UtilityConfig)
	for _, name in { UtilityConfig.FOLDER_POWER, UtilityConfig.FOLDER_WATER, UtilityConfig.FOLDER_SEWAGE } do
		local sub = Instance.new("Folder")
		sub.Name = name
		sub.Parent = utilities
	end

	local vehicles = Instance.new("Folder")
	vehicles.Name = Config.FOLDER_VEHICLES
	vehicles.Parent = city

	local transit = Instance.new("Folder")
	transit.Name = Config.FOLDER_TRANSIT
	transit.Parent = city

	local TrafficConfig = require(game:GetService("ReplicatedStorage").Shared.TrafficConfig)
	local busStops = Instance.new("Folder")
	busStops.Name = TrafficConfig.FOLDER_BUS_STOPS
	busStops.Parent = transit

	local ServiceConfig = require(game:GetService("ReplicatedStorage").Shared.ServiceConfig)
	local SimulationConfig = require(game:GetService("ReplicatedStorage").Shared.SimulationConfig)
	for _, name in
		{
			ServiceConfig.FOLDER_SERVICES,
			ServiceConfig.FOLDER_DISTRICTS,
			ServiceConfig.FOLDER_INCIDENTS,
			SimulationConfig.FOLDER_PEDESTRIANS,
		}
	do
		local sub = Instance.new("Folder")
		sub.Name = name
		sub.Parent = city
	end

	local mapSize = GridUtil.mapStudSize()
	-- Roblox caps each Part dimension at 2048 studs. Tile the complete
	-- surface, including its wider border, on exact shared edges.
	local function tileLayer(
		name: string,
		width: number,
		height: number,
		y: number,
		material: Enum.Material,
		color: Color3,
		collidable: boolean
	)
		local count = math.ceil(width / 2048)
		local size = width / count
		for x = 1, count do
			for z = 1, count do
				local part = Instance.new("Part")
				part.Name = name
				part.Anchored = true
				part.Locked = true
				part.CanCollide = collidable
				part.Material = material
				part.Color = color
				part.Size = Vector3.new(size, height, size)
				part.Position = Vector3.new((x - 0.5) * size - width / 2, y, (z - 0.5) * size - width / 2)
				part.TopSurface = Enum.SurfaceType.Smooth
				part.BottomSurface = Enum.SurfaceType.Smooth
				part.Parent = groundFolder
			end
		end
	end
	tileLayer(
		"BuildSurface",
		mapSize,
		Config.GROUND_THICKNESS,
		Config.MAP_HEIGHT - Config.GROUND_THICKNESS / 2,
		Enum.Material.Grass,
		Color3.fromRGB(76, 128, 68),
		true
	)

	-- Give Roblox's character loader a stable spawn while the city loads.
	-- Manager mode hides the character locally; Citizen mode sets its own spawn.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "StartupSpawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.AllowTeamChangeOnTouch = false
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.Position = Vector3.new(0, Config.MAP_HEIGHT + 0.5, 0)
	spawn.Parent = city

	-- Subtle perimeter trim so map edge stays visible without a huge hidden slab.
	local function tileBorderStrip(
		axis: "X" | "Z",
		span: number,
		fixedCoord: number,
		stripWidth: number,
		height: number,
		y: number
	)
		local segCount = math.ceil(span / 2048)
		local segLen = span / segCount
		for i = 1, segCount do
			local along = (i - 0.5) * segLen - span / 2
			local part = Instance.new("Part")
			part.Name = "MapBorder"
			part.Anchored = true
			part.Locked = true
			part.CanCollide = false
			part.Material = Enum.Material.SmoothPlastic
			part.Color = Color3.fromRGB(45, 70, 40)
			if axis == "X" then
				part.Size = Vector3.new(segLen, height, stripWidth)
				part.Position = Vector3.new(along, y, fixedCoord)
			else
				part.Size = Vector3.new(stripWidth, height, segLen)
				part.Position = Vector3.new(fixedCoord, y, along)
			end
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
			part.Parent = groundFolder
		end
	end

	local borderY = Config.MAP_HEIGHT - Config.GROUND_THICKNESS - 0.2
	local half = mapSize / 2
	for _, sign in { -1, 1 } do
		tileBorderStrip("X", mapSize + 16, sign * (half + 2), 12, 0.5, borderY)
		tileBorderStrip("Z", math.max(16, mapSize - 8), sign * (half + 2), 12, 0.5, borderY)
	end

	-- Exterior coastal bay, sandy shore, trees, and distant hills (strictly outside buildable bounds).
	local scenery = Instance.new("Folder")
	scenery.Name = "Scenery"
	scenery.Parent = groundFolder

	local function makeDecorPart(
		className: "Part" | "WedgePart",
		name: string,
		size: Vector3,
		cf: CFrame,
		material: Enum.Material,
		color: Color3,
		reflectance: number?
	): BasePart
		local p = Instance.new(className) :: BasePart
		p.Name = name
		p.Anchored = true
		p.Locked = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = material
		p.Color = color
		p.Reflectance = reflectance or 0
		p.Size = size
		p.CFrame = cf
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = scenery
		return p
	end

	local function addTiledRect(
		name: string,
		minX: number,
		maxX: number,
		minZ: number,
		maxZ: number,
		topY: number,
		height: number,
		material: Enum.Material,
		color: Color3,
		reflectance: number?
	)
		local spanX = maxX - minX
		local spanZ = maxZ - minZ
		local nx = math.max(1, math.ceil(spanX / 2000))
		local nz = math.max(1, math.ceil(spanZ / 2000))
		local dx = spanX / nx
		local dz = spanZ / nz
		local cy = topY - height * 0.5
		for ix = 1, nx do
			for iz = 1, nz do
				local cx = minX + (ix - 0.5) * dx
				local cz = minZ + (iz - 0.5) * dz
				makeDecorPart(
					"Part",
					name,
					Vector3.new(dx, height, dz),
					CFrame.new(cx, cy, cz),
					material,
					color,
					reflectance
				)
			end
		end
	end

	local function addShoreFrame(
		name: string,
		innerHalf: number,
		bandWidth: number,
		topY: number,
		height: number,
		material: Enum.Material,
		color: Color3,
		reflectance: number?
	)
		local outerHalf = innerHalf + bandWidth
		addTiledRect(name, -outerHalf, outerHalf, -outerHalf, -innerHalf, topY, height, material, color, reflectance)
		addTiledRect(name, -outerHalf, outerHalf, innerHalf, outerHalf, topY, height, material, color, reflectance)
		addTiledRect(name, -outerHalf, -innerHalf, -innerHalf, innerHalf, topY, height, material, color, reflectance)
		addTiledRect(name, innerHalf, outerHalf, -innerHalf, innerHalf, topY, height, material, color, reflectance)
	end

	local wallColor = Color3.fromRGB(168, 174, 182)
	local sandColor = Color3.fromRGB(214, 198, 152)
	local shallowColor = Color3.fromRGB(58, 156, 188)
	local seaColor = Color3.fromRGB(36, 118, 168)

	addShoreFrame("SeawallCurb", half, 4, Config.MAP_HEIGHT + 0.35, 3.2, Enum.Material.Concrete, wallColor, 0)
	addShoreFrame("SandyShore", half + 4, 26, Config.MAP_HEIGHT - 1.2, 2.6, Enum.Material.Sand, sandColor, 0)
	addShoreFrame(
		"CoastalShallows",
		half + 30,
		72,
		Config.MAP_HEIGHT - 2.6,
		2.0,
		Enum.Material.SmoothPlastic,
		shallowColor,
		0.14
	)
	addShoreFrame(
		"CoastalBay",
		half + 102,
		1500,
		Config.MAP_HEIGHT - 2.6,
		2.0,
		Enum.Material.SmoothPlastic,
		seaColor,
		0.22
	)

	local function addCoastalRidge(
		cx: number,
		cz: number,
		width: number,
		depth: number,
		peakH: number,
		yawRad: number,
		tint: Color3
	)
		local baseY = Config.MAP_HEIGHT - 2.8
		local baseCf = CFrame.new(cx, baseY + peakH * 0.22, cz) * CFrame.Angles(0, yawRad, 0)
		makeDecorPart(
			"Part",
			"HorizonIsland",
			Vector3.new(width, peakH * 0.44, depth),
			baseCf,
			Enum.Material.SmoothPlastic,
			tint
		)
		local crestCf = CFrame.new(cx, baseY + peakH * 0.68, cz) * CFrame.Angles(0, yawRad, 0)
		makeDecorPart(
			"WedgePart",
			"HorizonRidge",
			Vector3.new(width * 0.68, peakH * 0.56, depth * 0.65),
			crestCf,
			Enum.Material.SmoothPlastic,
			tint
		)
	end

	local ridgeColorNear = Color3.fromRGB(64, 108, 72)
	local ridgeColorMid = Color3.fromRGB(96, 114, 126)
	local ridgeColorFar = Color3.fromRGB(118, 138, 158)
	local ridges = {
		{ x = -620, z = -(half + 460), w = 340, d = 170, h = 115, r = 0.18, c = ridgeColorNear },
		{ x = -120, z = -(half + 740), w = 480, d = 220, h = 175, r = -0.12, c = ridgeColorFar },
		{ x = 490, z = -(half + 520), w = 380, d = 190, h = 135, r = 0.35, c = ridgeColorMid },
		{ x = half + 480, z = -340, w = 300, d = 180, h = 110, r = 1.42, c = ridgeColorNear },
		{ x = half + 760, z = 260, w = 460, d = 230, h = 165, r = 1.72, c = ridgeColorFar },
		{ x = 220, z = half + 540, w = 390, d = 195, h = 128, r = 2.95, c = ridgeColorMid },
		{ x = -460, z = half + 680, w = 440, d = 210, h = 155, r = -2.85, c = ridgeColorFar },
		{ x = -(half + 500), z = 180, w = 320, d = 185, h = 118, r = -1.38, c = ridgeColorNear },
		{ x = -(half + 780), z = -420, w = 440, d = 220, h = 160, r = -1.75, c = ridgeColorFar },
	}
	for _, rg in ridges do
		addCoastalRidge(rg.x, rg.z, rg.w, rg.d, rg.h, rg.r, rg.c)
	end

	local treeTrunkColor = Color3.fromRGB(102, 74, 52)
	local treeLeafColor = Color3.fromRGB(64, 122, 74)
	local treeUpperLeafColor = Color3.fromRGB(92, 146, 92)
	local shoreCorner = half + 16
	local treeCoords = {
		{ x = -shoreCorner, z = -shoreCorner, scale = 1.0 },
		{ x = -shoreCorner + 14, z = -shoreCorner + 4, scale = 0.85 },
		{ x = -shoreCorner + 48, z = -shoreCorner - 2, scale = 0.95 },
		{ x = shoreCorner, z = -shoreCorner, scale = 1.05 },
		{ x = shoreCorner - 12, z = -shoreCorner - 3, scale = 0.85 },
		{ x = shoreCorner - 46, z = -shoreCorner - 2, scale = 0.9 },
		{ x = shoreCorner, z = shoreCorner, scale = 1.0 },
		{ x = shoreCorner - 4, z = shoreCorner - 14, scale = 0.88 },
		{ x = shoreCorner - 42, z = shoreCorner + 3, scale = 0.92 },
		{ x = -shoreCorner, z = shoreCorner, scale = 1.0 },
		{ x = -shoreCorner + 12, z = shoreCorner + 2, scale = 0.86 },
		{ x = -shoreCorner + 44, z = shoreCorner + 4, scale = 0.95 },
		{ x = -shoreCorner - 3, z = -30, scale = 1.0 },
		{ x = -shoreCorner - 4, z = 42, scale = 0.9 },
		{ x = shoreCorner + 3, z = -48, scale = 0.95 },
		{ x = shoreCorner + 4, z = 36, scale = 1.02 },
	}
	local shoreY = Config.MAP_HEIGHT - 1.2
	for _, tc in treeCoords do
		local sc = tc.scale
		makeDecorPart(
			"Part",
			"ShoreTrunk",
			Vector3.new(1.1 * sc, 5.2 * sc, 1.1 * sc),
			CFrame.new(tc.x, shoreY + 2.6 * sc, tc.z),
			Enum.Material.Wood,
			treeTrunkColor
		)
		local lower = makeDecorPart(
			"Part",
			"ShoreCanopy",
			Vector3.new(6.8 * sc, 6.2 * sc, 6.8 * sc),
			CFrame.new(tc.x, shoreY + 6.4 * sc, tc.z),
			Enum.Material.Grass,
			treeLeafColor
		)
		if lower:IsA("Part") then
			lower.Shape = Enum.PartType.Ball
		end
		local upper = makeDecorPart(
			"Part",
			"ShoreCanopyTop",
			Vector3.new(4.6 * sc, 4.4 * sc, 4.6 * sc),
			CFrame.new(tc.x + 0.8 * sc, shoreY + 8.6 * sc, tc.z - 0.6 * sc),
			Enum.Material.Grass,
			treeUpperLeafColor
		)
		if upper:IsA("Part") then
			upper.Shape = Enum.PartType.Ball
		end
	end

	-- Coastal slate boulders along the shoreline corners
	local rockColor = Color3.fromRGB(118, 122, 128)
	for idx, rc in
		{
			{ x = -(half + 24), z = -(half + 12), s = Vector3.new(5.5, 2.8, 4.2), y = 0.4 },
			{ x = -(half + 18), z = -(half + 25), s = Vector3.new(4.0, 2.2, 3.6), y = 1.1 },
			{ x = half + 25, z = -(half + 18), s = Vector3.new(6.2, 3.2, 4.8), y = 0.7 },
			{ x = half + 22, z = half + 22, s = Vector3.new(5.0, 2.6, 4.4), y = 2.0 },
			{ x = -(half + 24), z = half + 20, s = Vector3.new(5.8, 3.0, 4.5), y = 1.4 },
		}
	do
		makeDecorPart(
			"Part",
			"ShoreBoulder_" .. idx,
			rc.s,
			CFrame.new(rc.x, shoreY + rc.s.Y * 0.35, rc.z) * CFrame.Angles(0, rc.y, 0),
			Enum.Material.Slate,
			rockColor
		)
	end

	-- Regional Coastal Suspension Bridge on north exterior bay
	do
		local deckY = Config.MAP_HEIGHT + 7.5
		local seaY = Config.MAP_HEIGHT - 2.6
		local steelDark = Color3.fromRGB(54, 66, 78)
		local deckColor = Color3.fromRGB(64, 68, 74)
		local warmGlow = Color3.fromRGB(255, 224, 162)
		local spanStart = -(half + 6)
		local spanEnd = -(half + 320)
		local spanLen = spanStart - spanEnd
		local spanMidZ = (spanStart + spanEnd) * 0.5
		makeDecorPart(
			"Part",
			"BridgeApproach",
			Vector3.new(16, 4.5, 28),
			CFrame.new(0, Config.MAP_HEIGHT + 2.25, -(half + 18)),
			Enum.Material.Concrete,
			wallColor
		)
		makeDecorPart(
			"Part",
			"BridgeDeck",
			Vector3.new(15, 1.4, spanLen),
			CFrame.new(0, deckY, spanMidZ),
			Enum.Material.Concrete,
			deckColor
		)
		for _, sideX in { -7.2, 7.2 } do
			makeDecorPart(
				"Part",
				"BridgeGirder",
				Vector3.new(0.8, 1.8, spanLen),
				CFrame.new(sideX, deckY + 1.0, spanMidZ),
				Enum.Material.Metal,
				steelDark
			)
		end
		for _, towerZ in { -(half + 96), -(half + 228) } do
			makeDecorPart(
				"Part",
				"BridgePierFoundation",
				Vector3.new(22, deckY - seaY + 2, 11),
				CFrame.new(0, (deckY + seaY) * 0.5 - 1, towerZ),
				Enum.Material.Concrete,
				wallColor
			)
			for _, sideX in { -8.2, 8.2 } do
				makeDecorPart(
					"Part",
					"BridgeTower",
					Vector3.new(2.8, 42, 3.2),
					CFrame.new(sideX, deckY + 20, towerZ),
					Enum.Material.Metal,
					steelDark
				)
			end
			makeDecorPart(
				"Part",
				"BridgeCrossbeamTop",
				Vector3.new(19.2, 2.6, 2.6),
				CFrame.new(0, deckY + 38, towerZ),
				Enum.Material.Metal,
				steelDark
			)
			makeDecorPart(
				"Part",
				"BridgeCrossbeamMid",
				Vector3.new(18.6, 2.2, 2.2),
				CFrame.new(0, deckY + 21, towerZ),
				Enum.Material.Metal,
				steelDark
			)
		end
		for _, lz in { -(half + 48), -(half + 96), -(half + 144), -(half + 180), -(half + 228), -(half + 276) } do
			makeDecorPart(
				"Part",
				"BridgeLamp",
				Vector3.new(1.2, 0.7, 1.2),
				CFrame.new(0, deckY + 4.8, lz),
				Enum.Material.Neon,
				warmGlow
			)
		end
	end

	-- Harbor Lighthouse & Wooden Pier on northeast coastal headland
	do
		local lx = half + 54
		local lz = -(half + 44)
		local baseY = Config.MAP_HEIGHT - 1.4
		makeDecorPart(
			"Part",
			"LighthouseIsland",
			Vector3.new(28, 3.4, 28),
			CFrame.new(lx, baseY + 0.5, lz),
			Enum.Material.Slate,
			rockColor
		)
		makeDecorPart(
			"Part",
			"HarborPier",
			Vector3.new(6.5, 0.8, 34),
			CFrame.new(half + 42, Config.MAP_HEIGHT - 0.6, -(half + 28)) * CFrame.Angles(0, -0.52, 0),
			Enum.Material.Wood,
			Color3.fromRGB(134, 98, 66)
		)
		makeDecorPart(
			"Part",
			"LighthouseBase",
			Vector3.new(8.5, 4.5, 8.5),
			CFrame.new(lx, baseY + 4.2, lz),
			Enum.Material.Concrete,
			Color3.fromRGB(224, 224, 222)
		)
		makeDecorPart(
			"Part",
			"LighthouseBand",
			Vector3.new(7.4, 8.5, 7.4),
			CFrame.new(lx, baseY + 10.6, lz),
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(186, 62, 54)
		)
		makeDecorPart(
			"Part",
			"LighthouseUpper",
			Vector3.new(6.4, 7.5, 6.4),
			CFrame.new(lx, baseY + 18.5, lz),
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(236, 236, 232)
		)
		makeDecorPart(
			"Part",
			"LighthouseGallery",
			Vector3.new(8.0, 0.9, 8.0),
			CFrame.new(lx, baseY + 22.6, lz),
			Enum.Material.Metal,
			Color3.fromRGB(48, 56, 64)
		)
		makeDecorPart(
			"Part",
			"LighthouseLantern",
			Vector3.new(4.4, 3.6, 4.4),
			CFrame.new(lx, baseY + 24.8, lz),
			Enum.Material.Neon,
			Color3.fromRGB(255, 228, 165)
		)
		makeDecorPart(
			"Part",
			"LighthouseCap",
			Vector3.new(5.6, 2.2, 5.6),
			CFrame.new(lx, baseY + 27.6, lz),
			Enum.Material.Metal,
			Color3.fromRGB(168, 52, 46)
		)
	end

	-- Sailboats dotted across the outer coastal bay
	local bayY = Config.MAP_HEIGHT - 2.4
	for idx, sb in
		{
			{ x = -(half + 125), z = -(half + 140), rot = 0.6 },
			{ x = half + 135, z = -(half + 95), rot = -0.8 },
			{ x = -(half + 150), z = 110, rot = 1.9 },
			{ x = half + 120, z = half + 115, rot = -2.2 },
		}
	do
		local hullCf = CFrame.new(sb.x, bayY + 0.65, sb.z) * CFrame.Angles(0, sb.rot, 0)
		makeDecorPart(
			"Part",
			"SailboatHull_" .. idx,
			Vector3.new(3.6, 1.3, 9.2),
			hullCf,
			Enum.Material.SmoothPlastic,
			Color3.fromRGB(238, 240, 244)
		)
		makeDecorPart(
			"WedgePart",
			"SailboatSail_" .. idx,
			Vector3.new(0.35, 9.5, 5.6),
			hullCf * CFrame.new(0, 5.4, 0.3),
			Enum.Material.Fabric,
			Color3.fromRGB(252, 248, 240)
		)
	end

	debugLog(
		string.format("[MapService] Map ready: %dx%d cells (%.0f studs)", Config.MAP_CELLS, Config.MAP_CELLS, mapSize)
	)
end

function MapService.getCityFolder(): Folder
	assert(cityFolder, "MapService not initialized")
	return cityFolder
end

function MapService.getFolder(name: string): Folder
	local city = MapService.getCityFolder()
	local folder = city:FindFirstChild(name)
	if folder and folder:IsA("Folder") then
		return folder
	end
	local created = Instance.new("Folder")
	created.Name = name
	created.Parent = city
	return created
end

return MapService
