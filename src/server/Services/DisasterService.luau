--!strict
--[[
	Phase 7 — controlled citywide disasters (storm, localized flood, major fire, outages).
	Does not wipe the city. Transient effects; not saved.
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

local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local CitySeasonRules = require(ReplicatedStorage.Shared.CitySeasonRules)
local SeasonalEventRules = require(ReplicatedStorage.Shared.SeasonalEventRules)
local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)

local MapService = require(script.Parent.MapService)
local BuildingService = require(script.Parent.BuildingService)
local IncidentService = require(script.Parent.IncidentService)

local DisasterService = {}

local cooldown = 0
local activeName: string? = nil
local activeTicksLeft = 0
local activeHappinessDelta = 0
local remotes: any = nil
local floodFolder: Folder? = nil
local stats = {
	storms = 0,
	floods = 0,
	majorFires = 0,
	outages = 0,
}

local function notify(msg: string, kind: string?)
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients(msg, kind or "warning")
	end
end

local function ensureFloodFolder(): Folder
	if floodFolder and floodFolder.Parent then
		return floodFolder
	end
	local city = MapService.getCityFolder()
	local f = Instance.new("Folder")
	f.Name = "DisasterFX"
	f.Parent = city
	floodFolder = f
	return f
end

local function clearFX()
	local f = ensureFloodFolder()
	f:ClearAllChildren()
end

local function spawnFloodMarkers(cx: number, cz: number, radius: number)
	local f = ensureFloodFolder()
	for dx = -radius, radius do
		for dz = -radius, radius do
			local x, z = cx + dx, cz + dz
			if GridUtil.inBounds(x, z) and math.max(math.abs(dx), math.abs(dz)) <= radius then
				local p = Instance.new("Part")
				p.Name = "Flood"
				p.Anchored = true
				p.CanCollide = false
				p.CanQuery = false
				p.CastShadow = false
				p.Material = Enum.Material.Glass
				p.Color = Color3.fromRGB(40, 90, 160)
				p.Transparency = 0.55
				p.Size = Vector3.new(Config.GRID_SIZE * 0.9, 0.35, Config.GRID_SIZE * 0.9)
				p.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 0.45)
				p.Parent = f
			end
		end
	end
end

function DisasterService.init(remoteMap: any?)
	remotes = remoteMap
	ensureFloodFolder()
	debugLog("[DisasterService] Ready (optional events)")
end

function DisasterService.getActive(): string?
	return activeName
end

function DisasterService.getActiveHappinessDelta(): number
	return activeHappinessDelta
end

function DisasterService.getStats()
	return table.clone(stats)
end

local function spawnTremorMarkers(samples: { { x: number, z: number } })
	local f = ensureFloodFolder()
	for i = 1, math.min(2, #samples) do
		local c = samples[i]
		local p = Instance.new("Part")
		p.Name = "TremorDust"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Slate
		p.Color = Color3.fromRGB(145, 132, 114)
		p.Transparency = 0.45
		p.Size = Vector3.new(Config.GRID_SIZE * 0.92, 0.28, Config.GRID_SIZE * 0.92)
		p.Position = GridUtil.gridToWorld(c.x, c.z, Config.MAP_HEIGHT + 0.32)
		p.Parent = f
	end
end

local function applySeasonalEvent(def: SeasonalEventRules.EventDef)
	activeName = def.title
	activeTicksLeft = def.durationTicks
	activeHappinessDelta = def.happinessDelta
	cooldown = ServiceConfig.DISASTER_COOLDOWN_TICKS
	local isPositive = def.happinessDelta > 0
	if not isPositive then
		stats.outages += 1
	end
	notify(def.message, if isPositive then "success" else "warning")
	if def.affectedShare <= 0 then
		return
	end
	local tremorCells: { { x: number, z: number } } = {}
	for _, b in BuildingService.getBuildings() do
		if b.utilities and math.random() < def.affectedShare then
			b.utilities.activityMultiplier = math.min(b.utilities.activityMultiplier, def.activityCap)
			if def.id == "Blackout" then
				b.utilities.powerSupplied = false
			elseif def.id == "Earthquake" and #tremorCells < 2 then
				table.insert(tremorCells, { x = b.x, z = b.z })
			end
		end
	end
	if def.id == "Earthquake" and #tremorCells > 0 then
		spawnTremorMarkers(tremorCells)
	end
end

function DisasterService.simulationTick(day: number?)
	if not ServiceConfig.DISASTERS_ENABLED then
		return
	end

	if activeTicksLeft > 0 then
		activeTicksLeft -= 1
		if activeTicksLeft <= 0 then
			local endMsg = if activeHappinessDelta > 0
				then string.format("%s has concluded", activeName or "City event")
				else string.format("%s has ended — services recovering", activeName or "Disaster")
			notify(endMsg, "info")
			activeName = nil
			activeHappinessDelta = 0
			clearFX()
		end
		return
	end

	if cooldown > 0 then
		cooldown -= 1
		return
	end

	local season = CitySeasonRules.resolveSeason(day or 1, nil, nil)
	local seasonal = SeasonalEventRules.pick(season.id, math.random())
	if seasonal then
		applySeasonalEvent(seasonal)
		return
	end

	local roll = math.random()
	if roll < ServiceConfig.STORM_CHANCE then
		activeName = "Severe Storm"
		activeTicksLeft = ServiceConfig.STORM_DURATION_TICKS
		cooldown = ServiceConfig.DISASTER_COOLDOWN_TICKS
		stats.storms += 1
		notify("A severe storm may disrupt services. Open Utilities to check coverage.", "warning")
		if math.random() < ServiceConfig.STORM_POWER_OUTAGE_CHANCE then
			stats.outages += 1
			notify("Storm damaged the power grid — check utilities", "error")
			-- Soft effect: temporarily stress buildings without deleting network
			for _, b in BuildingService.getBuildings() do
				if b.utilities and math.random() < 0.15 then
					b.utilities.powerSupplied = false
					b.utilities.activityMultiplier = math.min(b.utilities.activityMultiplier, 0.4)
				end
			end
		end
	elseif roll < ServiceConfig.STORM_CHANCE + ServiceConfig.FLOOD_CHANCE then
		activeName = "Localized Flooding"
		activeTicksLeft = 3
		cooldown = ServiceConfig.DISASTER_COOLDOWN_TICKS
		stats.floods += 1
		local buildings = BuildingService.getBuildings()
		local list = {}
		for _, b in buildings do
			table.insert(list, b)
		end
		if #list > 0 then
			local b = list[math.random(1, #list)]
			spawnFloodMarkers(b.x, b.z, ServiceConfig.FLOOD_RADIUS)
			notify(
				string.format("Flooding near (%d, %d). Wait for the water to recede before expanding there.", b.x, b.z),
				"warning"
			)
			-- Mild occupancy / attractiveness hit nearby
			for _, ob in buildings do
				if math.max(math.abs(ob.x - b.x), math.abs(ob.z - b.z)) <= ServiceConfig.FLOOD_RADIUS then
					ob.landValue = math.max(5, ob.landValue - 8)
					if ob.zoneType == "Residential" then
						ob.occupied = math.max(0, ob.occupied - 1)
					end
				end
			end
		else
			notify("Flood watch — no developed areas hit", "info")
		end
	elseif roll < ServiceConfig.STORM_CHANCE + ServiceConfig.FLOOD_CHANCE + ServiceConfig.MAJOR_FIRE_CHANCE then
		activeName = "Major Fire Event"
		activeTicksLeft = 2
		cooldown = ServiceConfig.DISASTER_COOLDOWN_TICKS
		stats.majorFires += 1
		notify(
			"A major fire has started. Check fire coverage and add a station near unprotected buildings.",
			"critical"
		)
		IncidentService.forceMajorFire()
		IncidentService.forceMajorFire()
	end
end

function DisasterService.clearAll()
	activeName = nil
	activeTicksLeft = 0
	activeHappinessDelta = 0
	cooldown = 0
	clearFX()
end

return DisasterService
