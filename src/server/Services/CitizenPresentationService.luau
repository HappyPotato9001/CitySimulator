--!strict
--[[
	Phase 6F / 11 — limited visible pedestrian agents (presentation only).
	Does NOT drive population, economy, or employment.
	Destination-aware hops between home / work / shop / transit / recreation cells.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local RoadService = require(script.Parent.RoadService)
local BuildingService = require(script.Parent.BuildingService)

local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local CitizenPresentationService = {}

local qualityCapOverride: number? = nil
local lowQualityMode = false
local moveAccum = 0
local cachedDests: { { x: number, z: number, purpose: string } } = {}
local destDirty = true
local lastDestRebuild = 0

type PedRecord = {
	id: string,
	part: Part,
	head: BasePart?,
	from: Vector3,
	to: Vector3,
	t: number,
	speed: number,
	aliveUntil: number,
	inUse: boolean,
	purpose: string,
	mood: number, -- 0–100 presentation score derived from city happiness snapshot
	displayName: string,
}

local FIRST_NAMES = {
	"Alex",
	"Jordan",
	"Sam",
	"Casey",
	"Riley",
	"Morgan",
	"Taylor",
	"Quinn",
	"Avery",
	"Jamie",
	"Cameron",
	"Reese",
	"Parker",
	"Drew",
	"Skyler",
}

local pool: { PedRecord } = {}
local activeCount = 0
local nextId = 1
local connection: RBXScriptConnection? = nil
local paused = false
local lastSpawnClock = 0
local cityMood = 55

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(SimulationConfig.FOLDER_PEDESTRIANS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = SimulationConfig.FOLDER_PEDESTRIANS
	f.Parent = city
	return f
end

local function sidewalkPos(x: number, z: number): Vector3
	local y = Config.MAP_HEIGHT + SimulationConfig.PEDESTRIAN_Y
	local okT, TerrainService = pcall(function()
		return require(script.Parent.TerrainService)
	end)
	if okT and TerrainService and TerrainService.getWorldY then
		y = TerrainService.getWorldY(x, z) + SimulationConfig.PEDESTRIAN_Y
	end
	local center = GridUtil.gridToWorld(x, z, y)
	local side = if (x + z) % 2 == 0 then 1 else -1
	local off = SimulationConfig.PEDESTRIAN_SIDEWALK_OFFSET * side
	return center + Vector3.new(off, 0, off * 0.35)
end

local function syncAttributes(ped: PedRecord)
	ped.part:SetAttribute("CitizenId", ped.id)
	ped.part:SetAttribute("Purpose", ped.purpose)
	ped.part:SetAttribute("Mood", math.floor(ped.mood + 0.5))
	ped.part:SetAttribute("DisplayName", ped.displayName)
	ped.part:SetAttribute("Inspectable", true)
end

local function createFigure(parent: Instance, scale: number, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = "Ped"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = true -- allow citizen inspect raycasts
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = Vector3.new(
		SimulationConfig.PEDESTRIAN_SIZE.X * scale,
		SimulationConfig.PEDESTRIAN_SIZE.Y * scale,
		SimulationConfig.PEDESTRIAN_SIZE.Z * scale
	)
	part.Parent = parent

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = true
	head.CanCollide = false
	head.CanQuery = false
	head.CastShadow = false
	head.Shape = Enum.PartType.Ball
	head.Material = Enum.Material.SmoothPlastic
	head.Color = Color3.fromRGB(220, 185, 155)
	head.Size = Vector3.new(0.45, 0.45, 0.45) * scale
	head.Parent = part

	return part
end

function CitizenPresentationService.addInteriorFigure(parent: Instance, position: Vector3)
	local figure = createFigure(parent, 1, Color3.fromRGB(76, 109, 133))
	figure.Name = "Interior citizen"
	figure.CanQuery = false
	figure.Position = position
	local head = figure:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		head.Position = position + Vector3.new(0, figure.Size.Y / 2 + 0.18, 0)
	end
end

local function acquire(): PedRecord?
	for _, ped in pool do
		if not ped.inUse then
			return ped
		end
	end
	if #pool >= SimulationConfig.PEDESTRIAN_MAX_ACTIVE then
		return nil
	end
	local hues = {
		Color3.fromRGB(70, 110, 180),
		Color3.fromRGB(180, 90, 90),
		Color3.fromRGB(60, 140, 90),
		Color3.fromRGB(160, 130, 70),
		Color3.fromRGB(120, 90, 150),
		Color3.fromRGB(50, 50, 55),
		Color3.fromRGB(200, 180, 140),
	}
	local scale = 0.9 + ((nextId % 5) * 0.04)
	local part = createFigure(folder(), scale, hues[(nextId % #hues) + 1])
	part.Transparency = 1
	part.CanQuery = false
	local headInst = part:FindFirstChild("Head")
	local head = if headInst and headInst:IsA("BasePart") then headInst else nil
	if head then
		head.Transparency = 1
	end

	local ped: PedRecord = {
		id = string.format("p%d", nextId),
		part = part,
		head = head,
		from = Vector3.zero,
		to = Vector3.zero,
		t = 0,
		speed = SimulationConfig.PEDESTRIAN_SPEED * (0.85 + (nextId % 4) * 0.08),
		aliveUntil = 0,
		inUse = false,
		purpose = "Home",
		mood = cityMood,
		displayName = FIRST_NAMES[(nextId % #FIRST_NAMES) + 1] .. " #" .. tostring(nextId),
	}
	nextId += 1
	table.insert(pool, ped)
	return ped
end

local function release(ped: PedRecord)
	if ped.inUse then
		activeCount = math.max(0, activeCount - 1)
	end
	ped.inUse = false
	ped.part.Transparency = 1
	ped.part.CanCollide = false
	ped.part.CanQuery = false
	if ped.head then
		ped.head.Transparency = 1
	end
end

type Dest = { x: number, z: number, purpose: string }

function CitizenPresentationService.markDestinationsDirty()
	destDirty = true
end

local function collectDestinations(): { Dest }
	local now = os.clock()
	if not destDirty and (now - lastDestRebuild) < 2.0 then
		return cachedDests
	end
	destDirty = false
	lastDestRebuild = now
	local dests: { Dest } = {}
	for _, b in BuildingService.getBuildings() do
		if b.operational and b.occupied > 0 then
			local purpose = "Recreation"
			if b.zoneType == "Residential" then
				purpose = "Home"
			elseif b.zoneType == "Commercial" then
				purpose = if b.level >= 3 then "Work" else "Shop"
			elseif b.zoneType == "Industrial" then
				purpose = "Work"
			end
			table.insert(dests, { x = b.x, z = b.z, purpose = purpose })
		end
	end
	-- Transit / sidewalk activity from roads (sparse)
	local roads = RoadService.getAllRoadCells()
	if #roads > 0 then
		local step = math.max(1, math.floor(#roads / 40))
		for i = 1, #roads, step do
			local c = roads[i]
			table.insert(dests, { x = c.x, z = c.z, purpose = "Transit" })
		end
	end
	cachedDests = dests
	return dests
end

local function routineWeights(): { [string]: number }
	local phase = 0.35
	local okE, EnvironmentService = pcall(function()
		return require(script.Parent.EnvironmentService)
	end)
	if okE and EnvironmentService and EnvironmentService.getDayPhase then
		phase = EnvironmentService.getDayPhase()
	end
	local tableWeights = SimulationConfig.PED_ROUTINE
	if phase >= 0.22 and phase < 0.40 then
		return tableWeights.morning
	elseif phase >= 0.40 and phase < 0.58 then
		return tableWeights.midday
	elseif phase >= 0.58 and phase < 0.78 then
		return tableWeights.evening
	end
	return tableWeights.night
end

local function pickDest(exclude: Dest?): Dest?
	local dests = collectDestinations()
	if #dests == 0 then
		return nil
	end
	local weights = routineWeights()
	local total = 0
	local scored: { { d: Dest, w: number } } = {}
	for _, d in dests do
		local w = weights[d.purpose] or 1
		if exclude and d.x == exclude.x and d.z == exclude.z then
			w *= 0.15
		end
		total += w
		table.insert(scored, { d = d, w = w })
	end
	if total <= 0 then
		return dests[1]
	end
	local r = math.random() * total
	for _, s in scored do
		r -= s.w
		if r <= 0 then
			return s.d
		end
	end
	return dests[#dests]
end

local function spawnOne()
	local a = pickDest(nil)
	local b = pickDest(a)
	if not a or not b then
		return
	end
	local from = sidewalkPos(a.x, a.z)
	local to = sidewalkPos(b.x, b.z)
	if (to - from).Magnitude < 2 then
		to = from + Vector3.new(SimulationConfig.PEDESTRIAN_SIDEWALK_OFFSET, 0, 0)
	end

	local ped = acquire()
	if not ped then
		return
	end
	ped.inUse = true
	ped.from = from
	ped.to = to
	ped.t = 0
	ped.purpose = b.purpose
	ped.mood = math.clamp(cityMood + (math.random() - 0.5) * 20, 10, 100)
	ped.aliveUntil = os.clock() + SimulationConfig.PEDESTRIAN_LIFETIME_SECONDS
	ped.part.CFrame = CFrame.lookAt(from, Vector3.new(to.X, from.Y, to.Z))
	ped.part.Transparency = 0
	ped.part.CanQuery = true
	syncAttributes(ped)
	if ped.head then
		ped.head.Transparency = 0
		ped.head.CFrame = ped.part.CFrame * CFrame.new(0, ped.part.Size.Y * 0.55, 0)
	end
	activeCount += 1
end

function CitizenPresentationService.init()
	folder()
	if connection then
		return
	end
	moveAccum = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		if paused then
			return
		end
		local stepDt = dt
		if lowQualityMode then
			moveAccum += dt
			if moveAccum < 0.05 then
				return
			end
			stepDt = moveAccum
			moveAccum = 0
		end
		local now = os.clock()
		for _, ped in pool do
			if ped.inUse then
				if now >= ped.aliveUntil then
					release(ped)
					continue
				end
				local dist = (ped.to - ped.from).Magnitude
				local step = if dist > 0.01 then (ped.speed * stepDt) / dist else 1
				ped.t = math.min(1, ped.t + step)
				local pos = ped.from:Lerp(ped.to, ped.t)
				local look = Vector3.new(ped.to.X, pos.Y, ped.to.Z)
				if (look - pos).Magnitude > 0.05 then
					ped.part.CFrame = CFrame.lookAt(pos, look)
				else
					ped.part.Position = pos
				end
				if ped.head then
					ped.head.CFrame = ped.part.CFrame * CFrame.new(0, ped.part.Size.Y * 0.55, 0)
				end
				if ped.t >= 1 then
					local nextDest = pickDest(nil)
					if nextDest then
						ped.from = ped.to
						ped.to = sidewalkPos(nextDest.x, nextDest.z)
						ped.purpose = nextDest.purpose
						ped.t = 0
						syncAttributes(ped)
					else
						release(ped)
					end
				end
			end
		end
	end)
	print("[CitizenPresentationService] Destination-aware pedestrian pool ready")
end

function CitizenPresentationService.setPaused(p: boolean)
	paused = p
end

function CitizenPresentationService.setQuality(quality: number)
	local q = math.clamp(math.floor(quality), 1, 3)
	lowQualityMode = q <= 1
	if q <= 1 then
		qualityCapOverride = VisualConfig.PED_MAX_LOW
	elseif q >= 3 then
		qualityCapOverride = VisualConfig.PED_MAX_HIGH
	else
		qualityCapOverride = VisualConfig.PED_MAX_MED
	end
end

function CitizenPresentationService.syncFromAggregates(agg: Types.CityAggregates)
	destDirty = true
	local okH, HappinessService = pcall(function()
		return require(script.Parent.HappinessService)
	end)
	if okH and HappinessService and HappinessService.get then
		cityMood = HappinessService.get()
	end
	if agg.population < SimulationConfig.PEDESTRIAN_MIN_POPULATION then
		for _, ped in pool do
			if ped.inUse then
				release(ped)
			end
		end
		return
	end
	local qualityCap = qualityCapOverride or VisualConfig.PED_MAX_MED
	local target =
		math.clamp(math.floor(agg.population / 12), 0, math.min(SimulationConfig.PEDESTRIAN_MAX_ACTIVE, qualityCap))
	local now = os.clock()
	if now - lastSpawnClock < 0.8 then
		return
	end
	lastSpawnClock = now
	local spawned = 0
	while activeCount < target and spawned < SimulationConfig.PEDESTRIAN_SPAWN_PER_TICK do
		spawnOne()
		spawned += 1
	end
	if activeCount > target then
		for _, ped in pool do
			if activeCount <= target then
				break
			end
			if ped.inUse then
				release(ped)
			end
		end
	end
end

function CitizenPresentationService.clearAll()
	for _, ped in pool do
		release(ped)
		ped.part:Destroy()
	end
	pool = {}
	activeCount = 0
end

function CitizenPresentationService.getActiveCount(): number
	return activeCount
end

function CitizenPresentationService.getCitizenInfo(citizenId: string): {
	id: string,
	displayName: string,
	purpose: string,
	mood: number,
	note: string,
}?
	for _, ped in pool do
		if ped.inUse and ped.id == citizenId then
			local note = "Presentation agent — city population is tracked on buildings."
			if ped.purpose == "Home" then
				note = "Heading home. Residential demand shapes housing growth."
			elseif ped.purpose == "Work" then
				note = "Commuting to work. Jobs come from commercial/industrial occupancy."
			elseif ped.purpose == "Shop" then
				note = "Visiting shops. Commercial activity needs customers & power."
			elseif ped.purpose == "Transit" then
				note = "Using the street network. Buses serve formal transit stops."
			elseif ped.purpose == "Recreation" then
				note = "Out for leisure. Parks & happiness improve retention."
			end
			return {
				id = ped.id,
				displayName = ped.displayName,
				purpose = ped.purpose,
				mood = math.floor(ped.mood + 0.5),
				note = note,
			}
		end
	end
	return nil
end

function CitizenPresentationService.findNearestCitizen(worldPos: Vector3, maxDist: number): string?
	local bestId: string? = nil
	local bestD = maxDist
	for _, ped in pool do
		if ped.inUse then
			local d = (ped.part.Position - worldPos).Magnitude
			if d < bestD then
				bestD = d
				bestId = ped.id
			end
		end
	end
	return bestId
end

function CitizenPresentationService.queryCitizen(player: Player, citizenId: any): Types.ActionResult
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end
	local targetId = citizenId
	if targetId == nil then
		targetId = CitizenPresentationService.findNearestCitizen(root.Position, 24)
	end
	if typeof(targetId) ~= "string" then
		return { ok = false, message = "No citizen nearby" }
	end
	local citizen = CitizenPresentationService.getCitizenInfo(targetId)
	if not citizen then
		return { ok = false, message = "That citizen is no longer nearby" }
	end
	local foundPart: BasePart? = nil
	for _, ped in pool do
		if ped.inUse and ped.id == targetId then
			foundPart = ped.part
			break
		end
	end
	if not foundPart or (foundPart.Position - root.Position).Magnitude > 24 then
		return { ok = false, message = "Move closer to inspect this citizen" }
	end
	return { ok = true, citizen = citizen } :: any
end

return CitizenPresentationService
