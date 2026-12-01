--!strict
--[[
	Studio-only performance counters and in-memory synthetic visual city generator (Stage 3.8).
	Strictly gated by RunService:IsStudio(). Never touches saves, DataStores, or simulation state.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)

local StudioPerfHarness = {}

export type CityPreset = "small" | "medium" | "large"

export type PerfMetrics = {
	roadsParts: number,
	roadsInstances: number,
	buildingsParts: number,
	buildingsInstances: number,
	vehiclesParts: number,
	vehiclesInstances: number,
	pedestriansParts: number,
	pedestriansInstances: number,
	furnitureParts: number,
	furnitureInstances: number,
	syntheticParts: number,
	syntheticInstances: number,
	totalCityParts: number,
	totalCityInstances: number,
	activeVehicles: number,
	activeVehicleVisuals: number,
	activePedestrians: number,
	activeStreetLights: number,
}

local SYNTHETIC_FOLDER = "_SyntheticPerfPreview"
local LOG_INTERVAL = 30

local PRESETS: {
	[CityPreset]: { roads: number, buildings: number, avgBuildingParts: number, columns: number },
} = {
	small = { roads = 40, buildings = 30, avgBuildingParts = 16, columns = 10 },
	medium = { roads = 150, buildings = 120, avgBuildingParts = 28, columns = 18 },
	large = { roads = 350, buildings = 350, avgBuildingParts = 36, columns = 26 },
}

local connection: RBXScriptConnection? = nil
local serviceRefs: {
	TrafficSimulationService: any?,
	CitizenPresentationService: any?,
	StreetFurnitureService: any?,
} =
	{}

local function countSubtree(root: Instance?): (number, number)
	if not root then
		return 0, 0
	end
	local parts = 0
	local total = 0
	for _, inst in root:GetDescendants() do
		total += 1
		if inst:IsA("BasePart") then
			parts += 1
		end
	end
	return parts, total
end

function StudioPerfHarness.collectMetrics(): PerfMetrics
	local empty: PerfMetrics = {
		roadsParts = 0,
		roadsInstances = 0,
		buildingsParts = 0,
		buildingsInstances = 0,
		vehiclesParts = 0,
		vehiclesInstances = 0,
		pedestriansParts = 0,
		pedestriansInstances = 0,
		furnitureParts = 0,
		furnitureInstances = 0,
		syntheticParts = 0,
		syntheticInstances = 0,
		totalCityParts = 0,
		totalCityInstances = 0,
		activeVehicles = 0,
		activeVehicleVisuals = 0,
		activePedestrians = 0,
		activeStreetLights = 0,
	}
	if not RunService:IsStudio() then
		return empty
	end
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return empty
	end
	empty.roadsParts, empty.roadsInstances = countSubtree(city:FindFirstChild(Config.FOLDER_ROADS))
	empty.buildingsParts, empty.buildingsInstances = countSubtree(city:FindFirstChild(Config.FOLDER_BUILDINGS))
	empty.vehiclesParts, empty.vehiclesInstances = countSubtree(city:FindFirstChild(Config.FOLDER_VEHICLES))
	empty.pedestriansParts, empty.pedestriansInstances =
		countSubtree(city:FindFirstChild(SimulationConfig.FOLDER_PEDESTRIANS))
	empty.furnitureParts, empty.furnitureInstances = countSubtree(city:FindFirstChild(VisualConfig.FOLDER_FURNITURE))
	empty.syntheticParts, empty.syntheticInstances = countSubtree(city:FindFirstChild(SYNTHETIC_FOLDER))
	empty.totalCityParts, empty.totalCityInstances = countSubtree(city)

	local traffic = serviceRefs.TrafficSimulationService
	if traffic then
		if traffic.getActiveCount then
			empty.activeVehicles = traffic.getActiveCount()
		end
		if traffic.getActiveVisualCount then
			empty.activeVehicleVisuals = traffic.getActiveVisualCount()
		end
	end
	local ped = serviceRefs.CitizenPresentationService
	if ped and ped.getActiveCount then
		empty.activePedestrians = ped.getActiveCount()
	end
	local furn = serviceRefs.StreetFurnitureService
	if furn and furn.getLightCount then
		empty.activeStreetLights = furn.getLightCount()
	end
	return empty
end

function StudioPerfHarness.formatSummary(metrics: PerfMetrics): string
	return string.format(
		"[StudioPerf] CityParts=%d Inst=%d | BldgParts=%d RoadParts=%d FurnParts=%d | Veh=%d (vis=%d) Ped=%d Lights=%d SynthParts=%d",
		metrics.totalCityParts,
		metrics.totalCityInstances,
		metrics.buildingsParts,
		metrics.roadsParts,
		metrics.furnitureParts,
		metrics.activeVehicles,
		metrics.activeVehicleVisuals,
		metrics.activePedestrians,
		metrics.activeStreetLights,
		metrics.syntheticParts
	)
end

function StudioPerfHarness.clearSyntheticCity()
	if not RunService:IsStudio() then
		return
	end
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	local existing = city:FindFirstChild(SYNTHETIC_FOLDER)
	if existing then
		existing:Destroy()
	end
end

--- Builds an unsaved in-memory geometric proxy city in Workspace for Studio MicroProfiler stress checks.
function StudioPerfHarness.spawnSyntheticCity(presetName: CityPreset): PerfMetrics
	if not RunService:IsStudio() then
		return StudioPerfHarness.collectMetrics()
	end
	local preset = PRESETS[presetName] or PRESETS.small
	StudioPerfHarness.clearSyntheticCity()

	local city = Workspace:FindFirstChild(Config.FOLDER_CITY) or Workspace
	local root = Instance.new("Folder")
	root.Name = SYNTHETIC_FOLDER
	root:SetAttribute("StudioSyntheticOnly", true)
	root:SetAttribute("Preset", presetName)
	root.Parent = city

	local cols = preset.columns
	local offsetGridX = 4
	local offsetGridZ = 4
	for i = 1, preset.roads do
		local gx = offsetGridX + ((i - 1) % cols)
		local gz = offsetGridZ + math.floor((i - 1) / cols) * 2
		local world = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + Config.ROAD_Y_OFFSET)
		local road = Instance.new("Part")
		road.Name = "SynthRoad_" .. tostring(i)
		road.Anchored = true
		road.CanCollide = false
		road.CanQuery = false
		road.CastShadow = false
		road.Material = Enum.Material.Asphalt
		road.Size = Vector3.new(Config.GRID_SIZE * 0.96, Config.ROAD_HEIGHT, Config.GRID_SIZE * 0.96)
		road.Position = world
		road.Parent = root
	end

	for i = 1, preset.buildings do
		local gx = offsetGridX + ((i - 1) % cols)
		local gz = offsetGridZ + math.floor((i - 1) / cols) * 2 + 1
		local world = GridUtil.gridToWorld(gx, gz, Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET)
		local model = Instance.new("Model")
		model.Name = "SynthBldg_" .. tostring(i)
		local h = 8 + (i % 5) * 4
		local body = Instance.new("Part")
		body.Name = "Body"
		body.Anchored = true
		body.CanCollide = false
		body.CanQuery = false
		body.CastShadow = false
		body.Material = Enum.Material.SmoothPlastic
		body.Size = Vector3.new(Config.GRID_SIZE * 0.78, h, Config.GRID_SIZE * 0.78)
		body.Position = world + Vector3.new(0, h / 2, 0)
		body.Parent = model
		model.PrimaryPart = body
		local extraParts = math.max(0, preset.avgBuildingParts - 1)
		for p = 1, extraParts do
			local pane = Instance.new("Part")
			pane.Name = "Detail_" .. tostring(p)
			pane.Anchored = true
			pane.CanCollide = false
			pane.CanQuery = false
			pane.CastShadow = false
			pane.Material = Enum.Material.Glass
			pane.Size = Vector3.new(1.1, 0.7, 0.12)
			pane.Position = world
				+ Vector3.new(((p % 4) - 1.5) * 1.3, 2 + math.floor(p / 4) * 1.4, Config.GRID_SIZE * 0.4)
			pane.Parent = model
		end
		model.Parent = root
	end

	local metrics = StudioPerfHarness.collectMetrics()
	print(
		"[StudioPerf] Spawned synthetic preset '"
			.. presetName
			.. "' (in-memory, never saved): "
			.. StudioPerfHarness.formatSummary(metrics)
	)
	return metrics
end

function StudioPerfHarness.init(refs: {
	TrafficSimulationService: any?,
	CitizenPresentationService: any?,
	StreetFurnitureService: any?,
}?)
	if not RunService:IsStudio() then
		return
	end
	if refs then
		serviceRefs = refs
	end
	if connection then
		connection:Disconnect()
		connection = nil
	end
	local accum = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		accum += dt
		if accum < LOG_INTERVAL then
			return
		end
		accum = 0
		print(StudioPerfHarness.formatSummary(StudioPerfHarness.collectMetrics()))
	end)
	print("[StudioPerf] Studio performance counters active (Studio-only, never saved)")
end

function StudioPerfHarness.shutdown()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	StudioPerfHarness.clearSyntheticCity()
end

return StudioPerfHarness
