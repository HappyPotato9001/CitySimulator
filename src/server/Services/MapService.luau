--!strict
--[[
	Creates the buildable ground plane and City folder hierarchy in Workspace.
]]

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

	print(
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
