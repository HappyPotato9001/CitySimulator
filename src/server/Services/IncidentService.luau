--!strict
--[[
	Phase 7 — fire / crime / medical incidents + emergency dispatch via road network.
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
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local BuildingService = require(script.Parent.BuildingService)
local PublicServiceService = require(script.Parent.PublicServiceService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
local IncidentService = {}

local incidents: { [string]: Types.CityIncident } = {}
local nextId = 1
local fireCooldown: { [string]: number } = {} -- buildingId → ticks remaining
local cellCooldown: { [Types.CellKey]: number } = {}
local remotes: any = nil
local tickCounter = 0

local function incidentFolder(): Folder
	return MapService.getFolder(ServiceConfig.FOLDER_INCIDENTS)
end

local function clearVisual(id: string)
	local folder = incidentFolder()
	local existing = folder:FindFirstChild(id)
	if existing then
		existing:Destroy()
	end
	for _, child in folder:GetChildren() do
		if child:GetAttribute("IncidentId") == id then
			child:Destroy()
		end
	end
end

local function attachVisual(inc: Types.CityIncident)
	clearVisual(inc.id)
	local folder = incidentFolder()
	local y = Config.MAP_HEIGHT + 7.5
	local pos = GridUtil.gridToWorld(inc.x, inc.z, y)

	local bb = Instance.new("BillboardGui")
	bb.Name = inc.id
	bb.Size = UDim2.fromOffset(28, 28)
	bb.StudsOffset = Vector3.new(0, 1.5, 0)
	bb.MaxDistance = 180
	bb.AlwaysOnTop = true
	bb.Parent = folder

	local part = Instance.new("Part")
	part.Name = "Adornee"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = pos
	part.Parent = bb

	bb.Adornee = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.08
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.BorderSizePixel = 0
	if inc.kind == "Fire" then
		label.BackgroundColor3 = ServiceConfig.FIRE_ENGINE_COLOR
		label.Text = "F"
		local flameCore = Instance.new("Part")
		flameCore.Name = "FlameCore"
		flameCore.Anchored = true
		flameCore.CanCollide = false
		flameCore.CanQuery = false
		flameCore.Material = Enum.Material.Neon
		flameCore.Color = Color3.fromRGB(255, 118, 28)
		flameCore.Transparency = 0.25
		flameCore.Size = Vector3.new(2.2, 0.5, 2.2)
		flameCore.Position = GridUtil.gridToWorld(inc.x, inc.z, Config.MAP_HEIGHT + 2.2)
		flameCore:SetAttribute("IncidentId", inc.id)
		flameCore.Parent = folder

		pcall(function()
			local fire = Instance.new("Fire")
			fire.Heat = 12
			fire.Size = 6
			fire.Color = Color3.fromRGB(255, 162, 46)
			fire.SecondaryColor = Color3.fromRGB(255, 68, 20)
			fire.Parent = flameCore

			local smoke = Instance.new("Smoke")
			smoke.Opacity = 0.42
			smoke.RiseVelocity = 6
			smoke.Size = 4
			smoke.Color = Color3.fromRGB(68, 70, 74)
			smoke.Parent = flameCore

			local glow = Instance.new("PointLight")
			glow.Color = Color3.fromRGB(255, 148, 56)
			glow.Brightness = 2
			glow.Range = 22
			glow.Parent = flameCore
		end)
	elseif inc.kind == "Crime" then
		label.BackgroundColor3 = ServiceConfig.POLICE_CAR_COLOR
		label.Text = "P"
	else
		label.BackgroundColor3 = Color3.fromRGB(200, 80, 100)
		label.Text = "H"
	end
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.28, 0)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(16, 20, 26)
	stroke.Thickness = 1.5
	stroke.Parent = label
	label.Parent = bb
end

local function notify(msg: string, kind: string?)
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients(msg, kind or "warning")
	end
end

local function nearestRoad(x: number, z: number): (number?, number?)
	if GridService.hasRoad(x, z) then
		return x, z
	end
	for _, n in GridUtil.neighbors4(x, z) do
		if GridService.hasRoad(n.x, n.z) then
			return n.x, n.z
		end
	end
	-- Expand search
	for r = 2, 4 do
		for dx = -r, r do
			for dz = -r, r do
				local nx, nz = x + dx, z + dz
				if GridUtil.inBounds(nx, nz) and GridService.hasRoad(nx, nz) then
					return nx, nz
				end
			end
		end
	end
	return nil, nil
end

local function tryDispatch(inc: Types.CityIncident): boolean
	local category: Types.ServiceBudgetKey = if inc.kind == "Fire"
		then "Fire"
		elseif inc.kind == "Crime" then "Police"
		else "Healthcare"
	local station = PublicServiceService.findNearestStation(category, inc.x, inc.z)
	if not station then
		return false
	end
	-- Still allow dispatch if station exists beyond coverage radius (slower resolve)

	local sx, sz = nearestRoad(station.x, station.z)
	local dx, dz = nearestRoad(inc.x, inc.z)
	if not sx or not sz or not dx or not dz then
		return false
	end

	local path = RoadNetworkService.findPath(sx, sz, dx, dz)
	if not path or #path < 2 then
		return false
	end

	local hint = if inc.kind == "Fire" then "fire" elseif inc.kind == "Crime" then "police" else "ambulance"
	local color = if inc.kind == "Fire"
		then ServiceConfig.FIRE_ENGINE_COLOR
		elseif inc.kind == "Crime" then ServiceConfig.POLICE_CAR_COLOR
		else ServiceConfig.AMBULANCE_COLOR

	local vid = TrafficSimulationService.spawnEmergency(path, hint, color, inc.id)
	if not vid then
		return false
	end
	inc.vehicleId = vid
	inc.stationId = station.id
	inc.state = "Responding"
	local eff = PublicServiceService.getEffectiveness(category)
	local base = if inc.kind == "Fire"
		then ServiceConfig.FIRE_BASE_EXTINGUISH_TICKS
		elseif inc.kind == "Crime" then ServiceConfig.CRIME_RESOLVE_TICKS
		else ServiceConfig.HEALTH_RESOLVE_TICKS
	inc.ticksToResolve = math.max(2, math.ceil(base / math.max(eff, 0.35)))
	return true
end

local function countKind(kind: Types.IncidentKind): number
	local n = 0
	for _, inc in incidents do
		if inc.kind == kind and inc.state ~= "Resolved" then
			n += 1
		end
	end
	return n
end

local function createIncident(kind: Types.IncidentKind, x: number, z: number, buildingId: string?): Types.CityIncident?
	local id = string.format("inc%d", nextId)
	nextId += 1
	local inc: Types.CityIncident = {
		id = id,
		kind = kind,
		state = "Active",
		x = x,
		z = z,
		buildingId = buildingId,
		severity = 0.4 + math.random() * 0.5,
		ticksActive = 0,
		ticksToResolve = 99,
		vehicleId = nil,
		stationId = nil,
	}
	incidents[id] = inc
	attachVisual(inc)
	tryDispatch(inc)
	local title = if kind == "Fire"
		then "Fire reported"
		elseif kind == "Crime" then "Crime reported"
		else "Medical emergency"
	notify(string.format("%s at (%d, %d)", title, x, z), "warning")
	return inc
end

function IncidentService.init(remoteMap: any?)
	remotes = remoteMap
	incidentFolder()
	debugLog("[IncidentService] Ready")
end

function IncidentService.getIncidents(): { Types.CityIncident }
	local list = {}
	for _, inc in incidents do
		if inc.state ~= "Resolved" then
			table.insert(list, inc)
		end
	end
	return list
end

function IncidentService.getActiveFireCount(): number
	return countKind("Fire")
end

function IncidentService.getActiveCrimeCount(): number
	return countKind("Crime")
end

function IncidentService.onEmergencyArrived(incidentId: string)
	local inc = incidents[incidentId]
	if not inc or inc.state == "Resolved" then
		return
	end
	inc.state = "Resolving"
end

function IncidentService.simulationTick()
	tickCounter += 1

	-- Decay cooldowns
	for id, t in fireCooldown do
		fireCooldown[id] = t - 1
		if fireCooldown[id] <= 0 then
			fireCooldown[id] = nil
		end
	end
	for key, t in cellCooldown do
		cellCooldown[key] = t - 1
		if cellCooldown[key] <= 0 then
			cellCooldown[key] = nil
		end
	end

	-- Spawn fires
	if countKind("Fire") < ServiceConfig.FIRE_MAX_ACTIVE then
		for _, b in BuildingService.getBuildings() do
			if b.status == "Abandoned" or not b.operational then
				continue
			end
			if fireCooldown[b.id] then
				continue
			end
			local dens = math.clamp(b.occupied / math.max(b.capacity, 1), 0, 1)
			local chance = ServiceConfig.FIRE_BASE_CHANCE + dens * ServiceConfig.FIRE_DENSITY_BONUS
			if b.zoneType == "Industrial" then
				chance *= ServiceConfig.FIRE_INDUSTRIAL_MULT
			end
			if PublicServiceService.isCovered("Fire", b.x, b.z) then
				chance *= 0.55
			end
			if math.random() < chance then
				createIncident("Fire", b.x, b.z, b.id)
				fireCooldown[b.id] = ServiceConfig.FIRE_COOLDOWN_TICKS
				if countKind("Fire") >= ServiceConfig.FIRE_MAX_ACTIVE then
					break
				end
			end
		end
	end

	-- Crime
	if countKind("Crime") < ServiceConfig.CRIME_MAX_ACTIVE then
		local risk = PublicServiceService.getCrimeRisk() / 100
		local chance = ServiceConfig.CRIME_BASE_CHANCE * (0.4 + risk)
		if math.random() < chance then
			local candidates = {}
			for _, b in BuildingService.getBuildings() do
				if b.zoneType == "Residential" or b.zoneType == "Commercial" then
					if b.occupied > 0 and not cellCooldown[GridUtil.cellKey(b.x, b.z)] then
						table.insert(candidates, b)
					end
				end
			end
			if #candidates > 0 then
				local b = candidates[math.random(1, #candidates)]
				createIncident("Crime", b.x, b.z, b.id)
				cellCooldown[GridUtil.cellKey(b.x, b.z)] = ServiceConfig.CRIME_COOLDOWN_TICKS
			end
		end
	end

	-- Medical
	if countKind("Medical") < ServiceConfig.HEALTH_MAX_ACTIVE then
		local hq = PublicServiceService.getHealthcareQuality()
		local chance = ServiceConfig.HEALTH_INCIDENT_CHANCE * (hq < 50 and 1.4 or 0.7)
		if math.random() < chance then
			local candidates = {}
			for _, b in BuildingService.getBuildings() do
				if b.zoneType == "Residential" and b.occupied > 0 then
					table.insert(candidates, b)
				end
			end
			if #candidates > 0 then
				local b = candidates[math.random(1, #candidates)]
				local key = GridUtil.cellKey(b.x, b.z)
				if not cellCooldown[key] then
					createIncident("Medical", b.x, b.z, b.id)
					cellCooldown[key] = ServiceConfig.HEALTH_COOLDOWN_TICKS
				end
			end
		end
	end

	-- Update active incidents
	local toRemove = {}
	for id, inc in incidents do
		inc.ticksActive += 1

		if inc.state == "Active" and not inc.vehicleId then
			tryDispatch(inc)
		end

		-- Check if emergency vehicle arrived (TrafficSimulationService marks via callback)
		if inc.state == "Responding" and inc.vehicleId then
			if TrafficSimulationService.hasArrived(inc.vehicleId) then
				inc.state = "Resolving"
			end
		end

		if inc.kind == "Fire" and inc.state ~= "Resolved" then
			-- Damage building while burning
			if inc.buildingId then
				local b = BuildingService.getBuildings()[inc.buildingId]
				if b then
					local dmg = ServiceConfig.FIRE_DAMAGE_PER_TICK * inc.severity
					if inc.state == "Resolving" then
						dmg *= 0.25
					elseif not PublicServiceService.isCovered("Fire", inc.x, inc.z) then
						dmg *= 1.35
					end
					b.abandonmentProgress = math.min(1, b.abandonmentProgress + dmg)
					if b.abandonmentProgress >= 1 then
						b.status = "Abandoned"
						b.operational = false
						b.occupied = 0
					end
				end
			end
		end

		if inc.state == "Resolving" then
			inc.ticksToResolve -= 1
			if inc.ticksToResolve <= 0 then
				inc.state = "Resolved"
				table.insert(toRemove, id)
				notify(string.format("%s resolved at (%d, %d)", inc.kind, inc.x, inc.z), "success")
			end
		elseif inc.state == "Active" or inc.state == "Responding" then
			-- Unhandled fire timeout → abandon
			if inc.kind == "Fire" and inc.ticksActive > 18 then
				inc.state = "Resolved"
				table.insert(toRemove, id)
				notify(string.format("Fire burned out at (%d, %d) — severe damage", inc.x, inc.z), "error")
			elseif inc.kind ~= "Fire" and inc.ticksActive > 14 then
				-- Crime/medical expire unresolved
				inc.state = "Resolved"
				table.insert(toRemove, id)
			end
		end
	end

	for _, id in toRemove do
		clearVisual(id)
		-- Clean smoke/flame parts
		for _, child in incidentFolder():GetChildren() do
			if child:GetAttribute("IncidentId") == id then
				child:Destroy()
			end
		end
		incidents[id] = nil
	end
end

function IncidentService.forceMajorFire()
	local list = {}
	for _, b in BuildingService.getBuildings() do
		if b.operational then
			table.insert(list, b)
		end
	end
	if #list == 0 then
		return
	end
	local b = list[math.random(1, #list)]
	createIncident("Fire", b.x, b.z, b.id)
end

function IncidentService.clearAll()
	for id in incidents do
		clearVisual(id)
	end
	incidentFolder():ClearAllChildren()
	incidents = {}
	fireCooldown = {}
	cellCooldown = {}
	nextId = 1
end

return IncidentService
