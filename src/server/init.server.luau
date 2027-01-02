--!strict
--[[
	City Simulator — Server bootstrap.
	Critical path: map + remotes first so the client never sits on a bare Baseplate
	if a later optional service fails to require/init.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared", 30)
if not Shared then
	error("[Server] ReplicatedStorage.Shared missing — is Rojo connected?")
end

local Remotes = require(Shared:WaitForChild("Remotes"))
local Config = require(Shared:WaitForChild("Config"))
local ReleaseConfig = require(Shared:WaitForChild("ReleaseConfig"))
local Log = require(Shared:WaitForChild("Log"))
local Types = require(Shared:WaitForChild("Types"))
local ProgressionConfig = require(Shared:WaitForChild("ProgressionConfig"))
local CityProgressionRules = require(Shared:WaitForChild("CityProgressionRules"))
local RailModelRules = require(Shared:WaitForChild("RailModelRules"))
local RailPlacementRules = require(Shared:WaitForChild("RailPlacementRules"))
local RailSaveRules = require(Shared:WaitForChild("RailSaveRules"))
local ReturnToLobbyRules = require(Shared:WaitForChild("ReturnToLobbyRules"))
local GridUtil = require(Shared:WaitForChild("GridUtil"))
local BulldozeAreaRules = require(Shared:WaitForChild("BulldozeAreaRules"))

local Services = script:WaitForChild("Services")

local function safeRequire(name: string): any?
	local mod = Services:FindFirstChild(name)
	if not mod then
		warn("[Server] Missing service module:", name)
		return nil
	end
	local ok, result = pcall(require, mod)
	if not ok then
		warn("[Server] Failed to require", name, ":", result)
		return nil
	end
	return result
end

do
	local LobbyQueue = require(Shared:WaitForChild("LobbyQueue"))
	local isLobby = LobbyQueue.isLobby(
		ReleaseConfig.ENABLE_PUBLIC_LOBBY,
		RunService:IsStudio(),
		ReleaseConfig.ENABLE_STUDIO_LOBBY_PREVIEW,
		game.PrivateServerId,
		game.PrivateServerOwnerId
	)
	local mode = Instance.new("StringValue")
	mode.Name = "CityServerMode"
	mode.Value = if isLobby then "Lobby" else "City"
	mode.Parent = ReplicatedStorage
	if isLobby then
		require(Services.PublicLobbyService).start()
		return
	end
end

----------------------------------------------------------------------
-- CRITICAL: world + remotes before heavy systems
----------------------------------------------------------------------
local MapService = require(Services.MapService)
local GridService = require(Services.GridService)

Log.debug("[Server] City Simulator starting (critical boot)...")
MapService.init()
GridService.init()
local remotes = Remotes.initServer()
Log.debug("[Server] Map + CityRemotes ready")

----------------------------------------------------------------------
-- Remaining services (isolated failures should not erase the map)
----------------------------------------------------------------------
local EconomyService = safeRequire("EconomyService") :: any
local RoadService = safeRequire("RoadService") :: any
local ZoningService = safeRequire("ZoningService") :: any
local BuildingService = safeRequire("BuildingService") :: any
local BulldozeService = safeRequire("BulldozeService") :: any
local SimulationService = safeRequire("SimulationService") :: any
local DemandService = safeRequire("DemandService") :: any
local HappinessService = safeRequire("HappinessService") :: any
local LandValueService = safeRequire("LandValueService") :: any
local UtilityService = safeRequire("UtilityService") :: any
local UtilityVisualService = safeRequire("UtilityVisualService") :: any
local RoadNetworkService = safeRequire("RoadNetworkService") :: any
local TrafficSimulationService = safeRequire("TrafficSimulationService") :: any
local TransitService = safeRequire("TransitService") :: any
local SaveDataService = safeRequire("SaveDataService") :: any
local TextFilteringService = safeRequire("TextFilteringService") :: any
local ProgressionService = safeRequire("ProgressionService") :: any
local ContractService = safeRequire("ContractService") :: any
local PublicServiceService = safeRequire("PublicServiceService") :: any
local DistrictService = safeRequire("DistrictService") :: any
local LocalEconomyService = safeRequire("LocalEconomyService") :: any
local TerrainService = safeRequire("TerrainService") :: any
local TrafficControlService = safeRequire("TrafficControlService") :: any
local SupplyChainService = safeRequire("SupplyChainService") :: any
local TradeService = safeRequire("TradeService") :: any
local TourismService = safeRequire("TourismService") :: any
local EconomicPolicyService = safeRequire("EconomicPolicyService") :: any
local EnvironmentService = safeRequire("EnvironmentService") :: any
local StreetFurnitureService = safeRequire("StreetFurnitureService") :: any
local PlayableVehicleService = safeRequire("PlayableVehicleService") :: any
local InteriorService = safeRequire("InteriorService") :: any
local GameplayModeService = safeRequire("GameplayModeService") :: any
local ConstructionHistoryService = safeRequire("ConstructionHistoryService") :: any
local CitizenPresentationService = safeRequire("CitizenPresentationService") :: any
local MegaProjectService = safeRequire("MegaProjectService") :: any
local RailService = safeRequire("RailService") :: any
local RailSimulationService = safeRequire("RailSimulationService") :: any
local LandscapingService = safeRequire("LandscapingService") :: any
local GoalService = safeRequire("GoalService") :: any
local CityEventService = safeRequire("CityEventService") :: any
local IncidentService = safeRequire("IncidentService") :: any
local DisasterService = safeRequire("DisasterService") :: any
local ReleaseAnalytics = safeRequire("ReleaseAnalytics") :: any

local initResults: { [string]: boolean } = {}
local function safeInit(label: string, fn: (() -> ())?)
	if not fn then
		warn("[Server] Init skipped; module unavailable:", label)
		initResults[label] = false
		return
	end
	local ok, err = pcall(fn)
	if not ok then
		warn("[Server] Init failed:", label, err)
		initResults[label] = false
		if ReleaseAnalytics and ReleaseAnalytics.recordServerError then
			ReleaseAnalytics.recordServerError("Init:" .. label)
		end
		return
	end
	initResults[label] = true
	return true
end

if not EconomyService or not SimulationService or not SaveDataService then
	warn("[Server] CORE services missing — placement/economy may be unavailable")
end

safeInit("Economy", function()
	EconomyService.init(remotes)
end)
safeInit("Terrain", function()
	TerrainService.init()
end)
safeInit("Road", function()
	RoadService.init()
end)
safeInit("RoadNetwork", function()
	RoadNetworkService.init()
end)
safeInit("TrafficControl", function()
	TrafficControlService.init()
end)
safeInit("Zoning", function()
	ZoningService.init()
end)
safeInit("Building", function()
	BuildingService.init()
end)
safeInit("Demand", function()
	DemandService.init()
end)
safeInit("Happiness", function()
	HappinessService.init()
end)
safeInit("LandValue", function()
	LandValueService.init()
end)
safeInit("Utility", function()
	UtilityService.init(remotes)
end)
if UtilityVisualService and UtilityVisualService.init then
	safeInit("UtilityVisual", function()
		UtilityVisualService.init()
	end)
end
safeInit("TrafficSim", function()
	TrafficSimulationService.init()
end)
safeInit("Transit", function()
	TransitService.init(remotes)
end)
safeInit("PublicService", function()
	PublicServiceService.init()
end)
safeInit("District", function()
	DistrictService.init()
end)
safeInit("SupplyChain", function()
	SupplyChainService.init()
end)
safeInit("Trade", function()
	TradeService.init()
end)
safeInit("Tourism", function()
	TourismService.init()
end)
safeInit("EconomicPolicy", function()
	EconomicPolicyService.init(remotes)
end)
safeInit("Environment", function()
	EnvironmentService.init(remotes)
end)
safeInit("StreetFurniture", function()
	StreetFurnitureService.init()
end)
safeInit("CityEvent", function()
	CityEventService.init(remotes)
end)
safeInit("CitizenPresentation", function()
	CitizenPresentationService.init()
end)
safeInit("Incident", function()
	IncidentService.init(remotes)
end)
safeInit("Disaster", function()
	DisasterService.init(remotes)
end)
safeInit("PlayableVehicle", function()
	PlayableVehicleService.init()
end)
safeInit("RailSimulation", function()
	if RailSimulationService and RailSimulationService.init then
		RailSimulationService.init()
	end
end)
safeInit("Interior", function()
	InteriorService.init(SaveDataService.getOwner, function()
		local owner = SaveDataService.getOwner()
		if not owner then
			return false
		end
		local settings = SaveDataService.getStatusFor(owner).settings
		return settings ~= nil and settings.visualQuality == 1
	end, SaveDataService.isSessionEnded)
end)
safeInit("GameplayMode", function()
	GameplayModeService.init(remotes)
end)
safeInit("ConstructionHistory", function()
	ConstructionHistoryService.init()
end)
safeInit("MegaProject", function()
	MegaProjectService.init(remotes)
end)
safeInit("Landscaping", function()
	LandscapingService.init()
end)
safeInit("Goal", function()
	GoalService.init(remotes)
end)
safeInit("Simulation", function()
	SimulationService.init(remotes)
end)
safeInit("Progression", function()
	ProgressionService.init(remotes)
end)
if ContractService and ContractService.init then
	safeInit("Contract", function()
		ContractService.init(remotes)
	end)
end
safeInit("SaveData", function()
	SaveDataService.init(remotes, ProgressionService)
end)
if ReleaseAnalytics and ReleaseAnalytics.init then
	safeInit("ReleaseAnalytics", function()
		ReleaseAnalytics.init()
	end)
end
if RunService:IsStudio() then
	local StudioPerfHarness = safeRequire("StudioPerfHarness") :: any
	if StudioPerfHarness and StudioPerfHarness.init then
		safeInit("StudioPerfHarness", function()
			StudioPerfHarness.init({
				TrafficSimulationService = TrafficSimulationService,
				CitizenPresentationService = CitizenPresentationService,
				StreetFurnitureService = StreetFurnitureService,
			})
		end)
	end
end

local requiredServices = {
	{ "Economy", EconomyService },
	{ "Terrain", TerrainService },
	{ "Road", RoadService },
	{ "RoadNetwork", RoadNetworkService },
	{ "TrafficControl", TrafficControlService },
	{ "Zoning", ZoningService },
	{ "Building", BuildingService },
	{ "Demand", DemandService },
	{ "Happiness", HappinessService },
	{ "LandValue", LandValueService },
	{ "Utility", UtilityService },
	{ "TrafficSim", TrafficSimulationService },
	{ "Transit", TransitService },
	{ "PublicService", PublicServiceService },
	{ "District", DistrictService },
	{ "SupplyChain", SupplyChainService },
	{ "Trade", TradeService },
	{ "Tourism", TourismService },
	{ "EconomicPolicy", EconomicPolicyService },
	{ "Environment", EnvironmentService },
	{ "StreetFurniture", StreetFurnitureService },
	{ "PlayableVehicle", PlayableVehicleService },
	{ "Interior", InteriorService },
	{ "GameplayMode", GameplayModeService },
	{ "ConstructionHistory", ConstructionHistoryService },
	{ "MegaProject", MegaProjectService },
	{ "Landscaping", LandscapingService },
	{ "CityEvent", CityEventService },
	{ "CitizenPresentation", CitizenPresentationService },
	{ "Incident", IncidentService },
	{ "Disaster", DisasterService },
	{ "Goal", GoalService },
	{ "Simulation", SimulationService },
	{ "Progression", ProgressionService },
	{ "SaveData", SaveDataService },
}
local startupFailures = {}
for _, entry in requiredServices do
	local label = entry[1] :: string
	if entry[2] == nil or initResults[label] ~= true then
		table.insert(startupFailures, label)
	end
end
if #startupFailures > 0 then
	error("[Server] Required systems failed to load or initialize: " .. table.concat(startupFailures, ", "))
end
safeInit("Trade.refresh", function()
	TradeService.refreshEdgeConnections()
end)
safeInit("StreetFurniture.build", function()
	StreetFurnitureService.markDirty()
	StreetFurnitureService.ensureBuilt()
end)

----------------------------------------------------------------------
-- Per-player, per-remote token buckets. This covers every inbound endpoint,
-- including read requests, while allowing short UI bursts.
local remoteBuckets: { [number]: { [string]: { tokens: number, updatedAt: number } } } = {}
local REMOTE_BUCKET_CAPACITY = 5
local REMOTE_BUCKET_REFILL_PER_SECOND = 3
local GLOBAL_BUCKET_CAPACITY = 60
local GLOBAL_BUCKET_REFILL_PER_SECOND = 30

local function consumeBucket(
	bucket: { tokens: number, updatedAt: number },
	capacity: number,
	refill: number,
	now: number
): boolean
	bucket.tokens = math.min(capacity, bucket.tokens + (now - bucket.updatedAt) * refill)
	bucket.updatedAt = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function rateOk(player: Player, remoteName: string): boolean
	local userId = player.UserId
	local now = os.clock()
	local playerBuckets = remoteBuckets[userId]
	if not playerBuckets then
		playerBuckets = {}
		remoteBuckets[userId] = playerBuckets
	end
	local globalBucket = playerBuckets.__global
	if not globalBucket then
		globalBucket = { tokens = GLOBAL_BUCKET_CAPACITY, updatedAt = now }
		playerBuckets.__global = globalBucket
	end
	if not consumeBucket(globalBucket, GLOBAL_BUCKET_CAPACITY, GLOBAL_BUCKET_REFILL_PER_SECOND, now) then
		return false
	end
	local bucket = playerBuckets[remoteName]
	local capacity = if remoteName == "AircraftInput"
		then 24
		elseif remoteName == "TrainControl" then 4
		elseif remoteName == "RequestManualSave" then 1
		else REMOTE_BUCKET_CAPACITY
	local refill = if remoteName == "AircraftInput"
		then 20
		elseif remoteName == "TrainControl" then 12
		elseif remoteName == "RequestManualSave" then 0.2
		else REMOTE_BUCKET_REFILL_PER_SECOND
	if remoteName == "EnterInterior" or remoteName == "ExitInterior" then
		local rules = require(ReplicatedStorage.Shared.InteriorRules)
		if not bucket then
			bucket = { tokens = rules.BURST, updatedAt = now }
			playerBuckets[remoteName] = bucket
		end
		return rules.consume(bucket, now)
	end
	if not bucket then
		bucket = { tokens = capacity, updatedAt = now }
		playerBuckets[remoteName] = bucket
	end
	return consumeBucket(bucket, capacity, refill, now)
end

Players.PlayerRemoving:Connect(function(player)
	remoteBuckets[player.UserId] = nil
	if ReleaseConfig.ENABLE_LOCAL_ECONOMY and DistrictService then
		DistrictService.setActiveDistrict(nil, player.UserId)
	end
end)

local function worldGate(): Types.ActionResult?
	if SimulationService and SimulationService.isWorldReady and not SimulationService.isWorldReady() then
		return { ok = false, message = "City still loading — please wait" }
	end
	return nil
end

local function afterMutate()
	if SaveDataService and SaveDataService.markDirty then
		SaveDataService.markDirty("mutate")
	end
end

-- Bound attacker-controlled argument trees before any endpoint reaches a service.
local function safeRemoteValue(value: any, depth: number, budget: { count: number }): boolean
	budget.count += 1
	if budget.count > 2048 or depth > 8 then
		return false
	end
	local valueType = typeof(value)
	if valueType == "number" then
		return value == value and math.abs(value) < math.huge and math.abs(value) <= 1_000_000_000
	elseif valueType == "string" then
		return #value <= 256
	elseif valueType == "table" then
		local count = 0
		for key, item in value do
			count += 1
			if count > 512 then
				return false
			end
			local keyType = typeof(key)
			if keyType ~= "string" and keyType ~= "number" then
				return false
			end
			if keyType == "number" and (key ~= key or math.abs(key) == math.huge or math.abs(key) > 1_000_000_000) then
				return false
			end
			if keyType == "string" and #key > 128 then
				return false
			end
			if not safeRemoteValue(item, depth + 1, budget) then
				return false
			end
		end
		return true
	end
	return valueType == "boolean" or value == nil
end

local function safeRemoteArgs(...: any): boolean
	local args = table.pack(...)
	local budget = { count = 0 }
	for i = 1, args.n do
		if not safeRemoteValue(args[i], 0, budget) then
			return false
		end
	end
	return true
end

local READ_ONLY_AFTER_HOST_LEAVE: { [string]: boolean } = {
	RequestState = true,
	RequestSaveStatus = true,
	RequestSlotIndex = true,
	SelectCitySlot = true,
	RequestMilestones = true,
	QuerySelection = true,
	QueryCitizen = true,
	RequestNearestVehicle = true,
	RequestGarageInfo = true,
	GetConstructionHistory = true,
	RequestEventCenter = true,
	ExitVehicle = true,
	ExitInterior = true,
	SetGameplayMode = true,
	ReturnToLobby = true,
}

-- Read-only city queries and player-local activities are safe for guests.
-- Every other RemoteFunction is owner-only unless explicitly buildable below.
local GUEST_READ_ONLY: { [string]: boolean } = {
	RequestState = true,
	RequestSaveStatus = true,
	RequestMilestones = true,
	QuerySelection = true,
	QueryCitizen = true,
	RequestNearestVehicle = true,
	RequestGarageInfo = true,
	GetConstructionHistory = true,
	RequestEventCenter = true,
}

local SLOT_MENU_ACTIONS: { [string]: boolean } = {
	RequestSlotIndex = true,
	SelectCitySlot = true,
	DeleteCitySlot = true,
}

local GUEST_PLAYER_ACTIONS: { [string]: boolean } = {
	SetGameplayMode = true,
	EnterVehicle = true,
	ExitVehicle = true,
	EnterInterior = true,
	ExitInterior = true,
	ReturnToLobby = true,
}

local GUEST_BUILD_ACTIONS: { [string]: boolean } = {
	PlaceRoad = true,
	UpgradeRoad = true,
	SetRoadType = true,
	PlaceTrafficControl = true,
	ModifyTerrain = true,
	PlaceZone = true,
	Bulldoze = true,
	PlaceUtilityLine = true,
	PlaceUtilityFacility = true,
	PlaceBusStop = true,
	CreateBusRoute = true,
	DeleteBusRoute = true,
	PlaceCivic = true,
	UpgradeCivic = true,
	CreateDistrict = true,
	PaintDistrict = true,
	SetActiveDistrict = ReleaseConfig.ENABLE_LOCAL_ECONOMY,
	PlaceAttraction = true,
	PlaceRegionalGate = true,
	PlaceMegaProject = true,
	PlaceOfficeTower = true,
	PlaceRail = true,
	PlaceTree = true,
}

local PRE_READY_ALLOWED: { [string]: boolean } = {
	RequestSlotIndex = true,
	SelectCitySlot = true,
	DeleteCitySlot = true,
	RequestState = true,
	RequestSaveStatus = true,
	RequestMilestones = true,
	QuerySelection = true,
	QueryCitizen = true,
	RequestNearestVehicle = true,
	RequestGarageInfo = true,
	GetConstructionHistory = true,
	RequestEventCenter = true,
	ExitVehicle = true,
	ExitInterior = true,
	SetGameplayMode = true,
	ReturnToLobby = true,
}

local function bindRF(remote: RemoteFunction, name: string, handler: (Player, ...any) -> any)
	remote.OnServerInvoke = function(player: Player, ...)
		if not rateOk(player, name) then
			return { ok = false, message = "Too many requests; please slow down" }
		end
		if not safeRemoteArgs(...) then
			return { ok = false, message = "Invalid request data" }
		end
		if
			SaveDataService
			and SaveDataService.isSessionEnded
			and SaveDataService.isSessionEnded()
			and not READ_ONLY_AFTER_HOST_LEAVE[name]
		then
			return { ok = false, message = "The host ended this city session. Rejoin a server to start a new city." }
		end
		if
			SaveDataService
			and SaveDataService.isOwner
			and not SaveDataService.isOwner(player)
			and not SLOT_MENU_ACTIONS[name]
		then
			if SaveDataService.isLobbyHost and SaveDataService.isLobbyHost(player) then
				return { ok = false, message = "Choose a city slot before using city controls" }
			end
			-- Read overview and active-driver actions share PlaceRail with host-controlled construction.
			local railAction = if name == "PlaceRail" then select(1, ...) else nil
			local railOverview = railAction == "GetOverview"
			local railDriverAction = player:GetAttribute("IsTrainDriver") == true
				and (railAction == "SwitchJunction" or railAction == "CoupleTrain" or railAction == "UncoupleTrain")
			local playerLocal = GUEST_READ_ONLY[name] == true
				or GUEST_PLAYER_ACTIONS[name] == true
				or railOverview
				or railDriverAction
			local guestBuild = GUEST_BUILD_ACTIONS[name] == true
			if not playerLocal and not (guestBuild and SaveDataService.areGuestsAllowedToBuild()) then
				return {
					ok = false,
					message = if guestBuild
						then "The city host has set guest building to view-only"
						else "Only the city host can manage this city",
				}
			end
		elseif not SaveDataService then
			-- If persistence/ownership did not initialize, fail closed on mutations.
			if not GUEST_READ_ONLY[name] and not GUEST_PLAYER_ACTIONS[name] then
				return { ok = false, message = "City ownership is unavailable; this action is disabled" }
			end
		end
		if not PRE_READY_ALLOWED[name] then
			local gate = worldGate()
			if gate then
				return gate
			end
		end
		local ok, result = pcall(handler, player, ...)
		if not ok then
			warn("[Server]", name, "error:", result)
			if ReleaseAnalytics and ReleaseAnalytics.recordServerError then
				ReleaseAnalytics.recordServerError("Remote:" .. name)
			end
			return { ok = false, message = "Server error: " .. name }
		end
		return result
	end
end

----------------------------------------------------------------------
-- Placement / construction remotes
----------------------------------------------------------------------
bindRF(remotes.PlaceRoad, "PlaceRoad", function(player, startX, startZ, endX, endZ, roadType, waypoints)
	local gate = worldGate()
	if gate then
		return gate
	end
	if
		typeof(startX) ~= "number"
		or typeof(startZ) ~= "number"
		or typeof(endX) ~= "number"
		or typeof(endZ) ~= "number"
		or (roadType ~= nil and typeof(roadType) ~= "string")
		or (waypoints ~= nil and typeof(waypoints) ~= "table")
	then
		return { ok = false, message = "Invalid road arguments" }
	end
	local rType = if typeof(roadType) == "string" then roadType else nil
	local pts = if typeof(waypoints) == "table" then waypoints else nil
	local result = RoadService.placeRoad(player, startX, startZ, endX, endZ, rType, pts)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
		if ReleaseAnalytics and ReleaseAnalytics.record then
			ReleaseAnalytics.record(player, "FirstRoad", true)
		end
	end
	return result
end)

bindRF(remotes.UpgradeRoad, "UpgradeRoad", function(player, x, z, toType)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" or typeof(toType) ~= "string" then
		return { ok = false, message = "Invalid upgrade arguments" }
	end
	local result = RoadService.upgradeRoad(player, x, z, toType)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
	end
	return result
end)

bindRF(remotes.SetRoadType, "SetRoadType", function(_player, roadType)
	if typeof(roadType) ~= "string" then
		return { ok = false, message = "Invalid road type" }
	end
	if not RoadService.setActiveRoadType(roadType) then
		return { ok = false, message = "Unknown road type" }
	end
	return { ok = true, message = "Road type: " .. roadType, roadType = roadType }
end)

bindRF(remotes.PlaceTrafficControl, "PlaceTrafficControl", function(player, kind, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(kind) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid traffic control arguments" }
	end
	local result = TrafficControlService.place(player, kind, x, z)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
		if result.turnRuleChanged then
			TransitService.onRoadChanged()
		end
	end
	return result
end)

bindRF(remotes.ModifyTerrain, "ModifyTerrain", function(player, mode, x, z, radius, strength)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(mode) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid terrain arguments" }
	end
	if mode ~= "Raise" and mode ~= "Lower" and mode ~= "Flatten" and mode ~= "Level" and mode ~= "Smooth" then
		return { ok = false, message = "Invalid terrain mode" }
	end
	local r = if typeof(radius) == "number"
			and radius == radius
			and math.abs(radius) < math.huge
		then math.clamp(math.floor(radius), 1, 6)
		else 2
	local s = if typeof(strength) == "number"
			and strength == strength
			and math.abs(strength) < math.huge
		then math.clamp(strength, 0.1, 4.0)
		else 1
	local result = TerrainService.modify(player, mode, x, z, r, s)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.PlaceZone, "PlaceZone", function(player, minX, minZ, maxX, maxZ, zoneType, density, roadsideOnly)
	local gate = worldGate()
	if gate then
		return gate
	end
	if
		typeof(minX) ~= "number"
		or typeof(minZ) ~= "number"
		or typeof(maxX) ~= "number"
		or typeof(maxZ) ~= "number"
		or typeof(zoneType) ~= "string"
		or (density ~= nil and density ~= "Detached" and density ~= "Apartments")
		or (roadsideOnly ~= nil and typeof(roadsideOnly) ~= "boolean")
	then
		return { ok = false, message = "Invalid zone arguments" }
	end
	local result = ZoningService.placeZones(player, minX, minZ, maxX, maxZ, zoneType, density, roadsideOnly)
	if result and result.ok then
		afterMutate()
		if ReleaseAnalytics and ReleaseAnalytics.record then
			ReleaseAnalytics.record(player, "FirstZone", true)
		end
	end
	return result
end)

bindRF(remotes.Bulldoze, "Bulldoze", function(player, x, z, endX, endZ)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid bulldoze arguments" }
	end
	if endX ~= nil or endZ ~= nil then
		if typeof(endX) ~= "number" or typeof(endZ) ~= "number" then
			return { ok = false, message = "Invalid area bulldoze arguments" }
		end
		local plan = BulldozeAreaRules.planArea(x, z, endX, endZ)
		if not plan.valid then
			return { ok = false, message = plan.reason or "Demolish area too large" }
		end
		local cleared = 0
		for cx = plan.minX, plan.maxX do
			for cz = plan.minZ, plan.maxZ do
				if GridUtil.inBounds(cx, cz) then
					local res = BulldozeService.bulldoze(player, cx, cz)
					if
						(not res or not res.ok)
						and ReleaseConfig.ENABLE_TRAINS
						and RailService
						and RailService.isCellReserved
					then
						if RailService.isCellReserved(cx, cz) then
							res = RailService.demolishAt(cx, cz)
						end
					end
					if res and res.ok then
						cleared += 1
					end
				end
			end
		end
		if cleared > 0 then
			afterMutate()
			SimulationService.markStreetChange()
			return {
				ok = true,
				cellsPlaced = cleared,
				message = string.format("Demolished %d tile%s", cleared, if cleared == 1 then "" else "s"),
			}
		end
		return { ok = false, message = "Nothing to demolish in selected area" }
	end
	local result = BulldozeService.bulldoze(player, x, z)
	if (not result or not result.ok) and ReleaseConfig.ENABLE_TRAINS and RailService and RailService.isCellReserved then
		if RailService.isCellReserved(x, z) then
			result = RailService.demolishAt(x, z)
		end
	end
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
	end
	return result
end)

bindRF(remotes.PlaceUtilityLine, "PlaceUtilityLine", function(player, kind, startX, startZ, endX, endZ)
	local gate = worldGate()
	if gate then
		return gate
	end
	if
		typeof(kind) ~= "string"
		or typeof(startX) ~= "number"
		or typeof(startZ) ~= "number"
		or typeof(endX) ~= "number"
		or typeof(endZ) ~= "number"
	then
		return { ok = false, message = "Invalid utility line arguments" }
	end
	local result = UtilityService.placeConduitLine(player, kind, startX, startZ, endX, endZ)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.PlaceUtilityFacility, "PlaceUtilityFacility", function(player, kind, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(kind) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid utility facility arguments" }
	end
	local result = UtilityService.placeFacility(player, kind, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.PlaceBusStop, "PlaceBusStop", function(player, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid bus stop coordinates" }
	end
	local result = TransitService.placeBusStop(player, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.CreateBusRoute, "CreateBusRoute", function(player, stopIds, name)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(stopIds) ~= "table" or (name ~= nil and typeof(name) ~= "string") then
		return { ok = false, message = "Invalid bus route arguments" }
	end
	local filteredName: string? = nil
	if name ~= nil then
		if not TextFilteringService then
			return { ok = false, message = "Name checking is unavailable. Please try again later." }
		end
		local filterError
		filteredName, filterError = TextFilteringService.filterPublicName(player, name, 32)
		if not filteredName then
			return { ok = false, message = filterError }
		end
	end
	local result = TransitService.createRoute(player, stopIds, filteredName)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
	end
	return result
end)

bindRF(remotes.DeleteBusRoute, "DeleteBusRoute", function(player, routeId)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(routeId) ~= "string" then
		return { ok = false, message = "Invalid bus route id" }
	end
	local result = TransitService.deleteRoute(player, routeId)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
	end
	return result
end)

bindRF(remotes.SetTaxRates, "SetTaxRates", function(player, r, c, i)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can set taxes" }
	end
	if typeof(r) ~= "number" or typeof(c) ~= "number" or typeof(i) ~= "number" then
		return { ok = false, message = "Invalid tax rates" }
	end
	local ok, msg, rates = EconomicPolicyService.setTaxRates(r, c, i)
	if ok then
		afterMutate()
		SimulationService.forceBroadcast()
		return { ok = true, message = msg or "Taxes updated", taxRates = rates, money = EconomyService.getMoney() }
	end
	return { ok = false, message = msg or "Could not set taxes" }
end)

-- Emergency bond: owner-only (default-deny for guests in bindRF), blocked before
-- world ready, no client arguments. All eligibility is computed on the server.
bindRF(remotes.TakeEmergencyBond, "TakeEmergencyBond", function(player)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can take a bond" }
	end
	local ok, msg = EconomyService.issueEmergencyBond()
	if ok then
		afterMutate()
	end
	return { ok = ok, message = msg, money = EconomyService.getMoney() }
end)

bindRF(remotes.QuerySelection, "QuerySelection", function(_player, x, z)
	if typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { kind = "empty", x = 0, z = 0, message = "Invalid selection" }
	end
	return SimulationService.querySelection(x, z)
end)

bindRF(remotes.RequestState, "RequestState", function(_player)
	if not SimulationService then
		return { ok = false, message = "Simulation unavailable" }
	end
	return SimulationService.getState()
end)

remotes.SetSimSpeed.OnServerEvent:Connect(function(player: Player, speed: any)
	if not rateOk(player, "SetSimSpeed") or not safeRemoteArgs(speed) then
		return
	end
	if SaveDataService and SaveDataService.isSessionEnded and SaveDataService.isSessionEnded() then
		return
	end
	if SimulationService and SimulationService.isWorldReady and not SimulationService.isWorldReady() then
		return
	end
	if typeof(speed) ~= "number" or speed ~= speed or math.abs(speed) == math.huge then
		return
	end
	if not SaveDataService.isOwner(player) then
		return
	end
	SimulationService.setSpeed(speed)
end)

remotes.SetUtilityOverlay.OnServerEvent:Connect(function(player: Player, _kind: any)
	if not rateOk(player, "SetUtilityOverlay") or not safeRemoteArgs(_kind) then
		return
	end
	if typeof(_kind) ~= "string" or #_kind > 32 then
		return
	end
	-- client-side overlay only; acknowledged for compatibility
end)

remotes.SetTool.OnServerEvent:Connect(function(player: Player, _tool: any)
	if not rateOk(player, "SetTool") or not safeRemoteArgs(_tool) then
		return
	end
	if typeof(_tool) ~= "string" or #_tool > 32 then
		return
	end
	-- Client-only selection state; no server mutation.
end)

----------------------------------------------------------------------
-- Phase 5+ remotes (guarded)
----------------------------------------------------------------------
bindRF(remotes.RequestSaveStatus, "RequestSaveStatus", function(player)
	if not SaveDataService then
		return {
			ready = true,
			loading = false,
			saving = false,
			dirty = false,
			message = "Save system unavailable — play without persistence",
			cityName = "City",
			isOwner = true,
			tutorialStep = 0,
			tutorialComplete = true,
		}
	end
	return SaveDataService.getStatusFor(player)
end)

bindRF(remotes.RequestSlotIndex, "RequestSlotIndex", function(player)
	if not SaveDataService then
		warn("[Server] RequestSlotIndex failed for", player.UserId, ": SaveDataService unavailable")
		return { ok = false, message = "City slot service is unavailable" }
	end
	local result = SaveDataService.getSlotIndexFor(player)
	if typeof(result) ~= "table" or result.ok ~= true then
		warn(
			"[Server] RequestSlotIndex failed for",
			player.UserId,
			":",
			if typeof(result) == "table" then result.message else "Invalid result"
		)
	end
	return result
end)

bindRF(remotes.SelectCitySlot, "SelectCitySlot", function(player, slot, action)
	if not SaveDataService then
		return { ok = false, message = "City slot service is unavailable" }
	end
	local ok, message = SaveDataService.selectCitySlot(player, slot, action)
	return { ok = ok, message = message }
end)

bindRF(remotes.DeleteCitySlot, "DeleteCitySlot", function(player, slot, typedName)
	if not SaveDataService then
		return { ok = false, message = "City slot service is unavailable" }
	end
	return SaveDataService.deleteCitySlot(player, slot, typedName)
end)

bindRF(remotes.RequestManualSave, "RequestManualSave", function(player)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can save" }
	end
	local ok = SaveDataService.saveNow("manual")
	return { ok = ok, message = if ok then "Saved" else "Save failed", status = SaveDataService.getStatusFor(player) }
end)

bindRF(remotes.SetGuestBuildPermission, "SetGuestBuildPermission", function(player, allowed)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can change guest permissions" }
	end
	if typeof(allowed) ~= "boolean" then
		return { ok = false, message = "Invalid guest permission" }
	end
	local ok = SaveDataService.setGuestBuildPermission(player, allowed)
	for _, p in game:GetService("Players"):GetPlayers() do
		if p:GetAttribute("IsTrainDriver") == true then
			p:SetAttribute("CityRole", "Train Engineer")
		elseif SaveDataService.isOwner(p) then
			p:SetAttribute("CityRole", "Mayor")
		elseif allowed then
			p:SetAttribute("CityRole", "Planner")
		else
			p:SetAttribute("CityRole", "Passenger")
		end
	end
	return {
		ok = ok,
		message = if ok
			then (if allowed then "Guests can build in this city" else "Guests can view this city")
			else "Could not update guest permission",
		guestBuildAllowed = SaveDataService.areGuestsAllowedToBuild(),
	}
end)

bindRF(remotes.ToggleSandboxMode, "ToggleSandboxMode", function(player, enabled)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can toggle Sandbox Mode" }
	end
	if typeof(enabled) ~= "boolean" then
		return { ok = false, message = "Invalid Sandbox Mode flag" }
	end
	EconomyService.setSandboxMode(enabled)
	SaveDataService.setSandboxMode(enabled)
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients(
			if enabled
				then "Sandbox Mode ON — all tiers unlocked & unlimited funds"
				else "Sandbox Mode OFF — normal economy & progression active",
			"info"
		)
	end
	afterMutate()
	return {
		ok = true,
		sandboxMode = enabled,
		message = if enabled then "Sandbox Mode enabled" else "Sandbox Mode disabled",
	}
end)

bindRF(remotes.SetPlayerSettings, "SetPlayerSettings", function(player, settings)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can save settings" }
	end
	if typeof(settings) ~= "table" then
		return { ok = false, message = "Invalid settings" }
	end
	local function boolSetting(key: string, default: boolean): boolean?
		local value = settings[key]
		if value == nil then
			return default
		end
		return if typeof(value) == "boolean" then value else nil
	end
	local function numberSetting(key: string, default: number): number?
		local value = settings[key]
		if value == nil then
			return default
		end
		return if typeof(value) == "number" and value == value and math.abs(value) < math.huge then value else nil
	end
	local uiSounds = boolSetting("uiSounds", false)
	local reducedMotion = boolSetting("reducedMotion", false)
	local tooltips = boolSetting("tooltips", true)
	local tutorialSkipped = boolSetting("tutorialSkipped", false)
	local dayNightEnabled = boolSetting("dayNightEnabled", true)
	local weatherEnabled = boolSetting("weatherEnabled", true)
	local streetFurniture = boolSetting("streetFurniture", true)
	local ambientAudio = boolSetting("ambientAudio", false)
	local cameraSpeed = numberSetting("cameraSpeed", 1)
	local maxVehicleVisuals = numberSetting("maxVehicleVisuals", 80)
	local tutorialStep = numberSetting("tutorialStep", 0)
	local visualQuality = numberSetting("visualQuality", 2)
	if
		uiSounds == nil
		or reducedMotion == nil
		or tooltips == nil
		or tutorialSkipped == nil
		or dayNightEnabled == nil
		or weatherEnabled == nil
		or streetFurniture == nil
		or ambientAudio == nil
		or cameraSpeed == nil
		or maxVehicleVisuals == nil
		or tutorialStep == nil
		or visualQuality == nil
	then
		return { ok = false, message = "Invalid settings values" }
	end
	local normalizedSettings: Types.PlayerSettings = {
		uiSounds = uiSounds,
		reducedMotion = reducedMotion,
		tooltips = tooltips,
		cameraSpeed = math.clamp(cameraSpeed, 0.5, 2),
		maxVehicleVisuals = math.clamp(math.floor(maxVehicleVisuals), 10, 200),
		tutorialSkipped = tutorialSkipped,
		tutorialStep = math.clamp(math.floor(tutorialStep), 0, #ProgressionConfig.TUTORIAL_STEPS),
		visualQuality = math.clamp(math.floor(visualQuality), 1, 3),
		dayNightEnabled = dayNightEnabled,
		weatherEnabled = weatherEnabled,
		streetFurniture = streetFurniture,
		ambientAudio = ambientAudio,
	}
	SaveDataService.setSettings(normalizedSettings)
	if TrafficSimulationService and TrafficSimulationService.setQuality then
		TrafficSimulationService.setQuality(normalizedSettings.visualQuality :: number)
	end
	if StreetFurnitureService and StreetFurnitureService.setQuality then
		StreetFurnitureService.setQuality(normalizedSettings.visualQuality :: number)
		StreetFurnitureService.ensureBuilt()
	end
	if CitizenPresentationService and CitizenPresentationService.setQuality then
		CitizenPresentationService.setQuality(normalizedSettings.visualQuality :: number)
	end
	afterMutate()
	return { ok = true, message = "Settings saved", settings = SaveDataService.getStatusFor(player).settings }
end)

bindRF(remotes.SetTutorialProgress, "SetTutorialProgress", function(player, step, complete, skipped)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can update tutorial" }
	end
	if typeof(step) ~= "number" or step ~= math.floor(step) or step < 0 or step > #ProgressionConfig.TUTORIAL_STEPS then
		return { ok = false, message = "Invalid tutorial step" }
	end
	if typeof(complete) ~= "boolean" or typeof(skipped) ~= "boolean" or (skipped and not complete) then
		return { ok = false, message = "Invalid tutorial state" }
	end
	if not complete and step ~= 0 then
		return { ok = false, message = "The guide advances as you build your city." }
	end
	if complete and not skipped then
		local rules = require(ReplicatedStorage.Shared.FirstCityRules)
		local state = SimulationService.getState()
		local utilities = state.utilities
		local verified = rules.step(
			state.roadCount or 0,
			state.residentialZoneCount or 0,
			state.aggregates.residentialBuildings,
			if utilities then utilities.power.supplied else 0,
			if utilities then utilities.water.supplied else 0
		)
		if verified ~= rules.COMPLETE_STEP or step ~= rules.COMPLETE_STEP then
			return { ok = false, message = "Build a home and connect power and water to finish the guide." }
		end
	end
	SaveDataService.setTutorialProgress(step, complete, skipped)
	if complete and not skipped and ReleaseAnalytics and ReleaseAnalytics.record then
		ReleaseAnalytics.record(player, "TutorialComplete", true)
	end
	return { ok = true, message = "Tutorial updated", status = SaveDataService.getStatusFor(player) }
end)

bindRF(remotes.RequestMilestones, "RequestMilestones", function(_player)
	return ProgressionService.getMilestoneSnapshot()
end)

bindRF(remotes.SetCityName, "SetCityName", function(player, name)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can rename the city" }
	end
	if not TextFilteringService then
		return { ok = false, message = "Name checking is unavailable. Please try again later." }
	end
	local filteredName, filterError = TextFilteringService.filterPublicName(player, name, 40)
	if not filteredName then
		return { ok = false, message = filterError }
	end
	SaveDataService.setCityName(filteredName, player)
	afterMutate()
	return { ok = true, message = "City renamed", cityName = filteredName }
end)

bindRF(remotes.PlaceCivic, "PlaceCivic", function(player, kind, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(kind) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid civic building arguments" }
	end
	local result = PublicServiceService.placeCivic(player, kind, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.SetServiceBudgets, "SetServiceBudgets", function(player, budgets)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can set budgets" }
	end
	if not PublicServiceService.setBudgets(budgets) then
		return { ok = false, message = "Use a valid service and funding between 50% and 150%" }
	end
	afterMutate()
	SimulationService.forceBroadcast()
	return { ok = true, message = "Budgets updated", budgets = PublicServiceService.getBudgets() }
end)

bindRF(remotes.CreateDistrict, "CreateDistrict", function(player, name)
	if name ~= nil and typeof(name) ~= "string" then
		return { ok = false, message = "Invalid district name" }
	end
	local filteredName: string? = nil
	if name ~= nil then
		if not TextFilteringService then
			return { ok = false, message = "Name checking is unavailable. Please try again later." }
		end
		local filterError
		filteredName, filterError = TextFilteringService.filterPublicName(player, name, 32)
		if not filteredName then
			return { ok = false, message = filterError }
		end
	end
	local result =
		DistrictService.createDistrict(filteredName, if ReleaseConfig.ENABLE_LOCAL_ECONOMY then player.UserId else nil)
	if result and result.ok then
		afterMutate()
		if ReleaseConfig.ENABLE_LOCAL_ECONOMY then
			SimulationService.forceBroadcast()
		end
	end
	return result
end)

bindRF(remotes.PaintDistrict, "PaintDistrict", function(player, cells, erase)
	if typeof(cells) ~= "table" or (erase ~= nil and typeof(erase) ~= "boolean") then
		return { ok = false, message = "Invalid district paint arguments" }
	end
	local result = DistrictService.paintCells(
		cells,
		erase == true,
		if ReleaseConfig.ENABLE_LOCAL_ECONOMY then player.UserId else nil
	)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.SetDistrictPolicies, "SetDistrictPolicies", function(_player, districtId, policies)
	if typeof(districtId) ~= "string" or #districtId == 0 or #districtId > 64 or typeof(policies) ~= "table" then
		return { ok = false, message = "Invalid district policies" }
	end
	local district = DistrictService.getDistrict(districtId)
	local oldCurb = district and district.policies.ClearCurbParking == true
	local oldHours = district and district.policies.DaytimeDeliveries == true
	local result = DistrictService.setPolicies(districtId, policies)
	if result and result.ok then
		afterMutate()
		if
			ReleaseConfig.ENABLE_LOCAL_ECONOMY
			and LocalEconomyService
			and district
			and (
				oldCurb ~= (district.policies.ClearCurbParking == true)
				or oldHours ~= (district.policies.DaytimeDeliveries == true)
			)
		then
			LocalEconomyService.markChange(districtId)
		end
		SimulationService.forceBroadcast()
	end
	return result
end)

bindRF(remotes.RenameDistrict, "RenameDistrict", function(player, districtId, name)
	if typeof(districtId) ~= "string" or typeof(name) ~= "string" then
		return { ok = false, message = "Invalid rename arguments" }
	end
	if not TextFilteringService then
		return { ok = false, message = "Name checking is unavailable. Please try again later." }
	end
	local filteredName, filterError = TextFilteringService.filterPublicName(player, name, 32)
	if not filteredName then
		return { ok = false, message = filterError }
	end
	local result = DistrictService.renameDistrict(districtId, filteredName)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.DeleteDistrict, "DeleteDistrict", function(_player, districtId)
	if typeof(districtId) ~= "string" or #districtId < 1 or #districtId > 64 then
		return { ok = false, message = "Invalid district" }
	end
	local result = DistrictService.deleteDistrict(districtId)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.SetActiveDistrict, "SetActiveDistrict", function(player, districtId)
	if districtId ~= nil and (typeof(districtId) ~= "string" or #districtId > 64) then
		return { ok = false, message = "Invalid district" }
	end
	local id = if typeof(districtId) == "string" then districtId else nil
	return DistrictService.setActiveDistrict(id, if ReleaseConfig.ENABLE_LOCAL_ECONOMY then player.UserId else nil)
end)

bindRF(remotes.PlaceAttraction, "PlaceAttraction", function(player, kind, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(kind) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid attraction arguments" }
	end
	local result = TourismService.place(player, kind, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.PlaceRegionalGate, "PlaceRegionalGate", function(player, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid regional gate coordinates" }
	end
	local result = TradeService.placeConnection(player, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.SetSpecialization, "SetSpecialization", function(player, spec)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can set specialization" }
	end
	if typeof(spec) ~= "string" or #spec < 1 or #spec > 64 then
		return { ok = false, message = "Invalid specialization" }
	end
	local result = EconomicPolicyService.setSpecialization(spec)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.SetAutoTrade, "SetAutoTrade", function(player, enabled)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can set auto-trade" }
	end
	if typeof(enabled) ~= "boolean" then
		return { ok = false, message = "Invalid auto-trade setting" }
	end
	TradeService.setAutoTrade(enabled)
	afterMutate()
	return { ok = true, message = if enabled then "Auto-trade on" else "Auto-trade off", autoTrade = enabled }
end)

bindRF(remotes.UpgradeCivic, "UpgradeCivic", function(player, civicId, upgradeId, enabled)
	local gate = worldGate()
	if gate then
		return gate
	end
	if
		typeof(civicId) ~= "string"
		or #civicId < 1
		or #civicId > 64
		or typeof(upgradeId) ~= "string"
		or #upgradeId < 1
		or #upgradeId > 64
		or (enabled ~= nil and typeof(enabled) ~= "boolean")
	then
		return { ok = false, message = "Invalid service upgrade arguments" }
	end
	local result = PublicServiceService.upgradeCivic(player, civicId, upgradeId, enabled ~= false)
	if result and result.ok then
		afterMutate()
		SimulationService.forceBroadcast()
	end
	return result
end)

bindRF(remotes.ToggleCityPolicy, "ToggleCityPolicy", function(player, policyId)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can toggle city policies" }
	end
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(policyId) ~= "string" or #policyId < 1 or #policyId > 64 then
		return { ok = false, message = "Invalid policy id" }
	end
	local result = EconomicPolicyService.togglePolicy(policyId)
	if result and result.ok then
		afterMutate()
		SimulationService.forceBroadcast()
	end
	return result
end)

bindRF(remotes.UnlockDevelopmentNode, "UnlockDevelopmentNode", function(player, nodeId)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can unlock development nodes" }
	end
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(nodeId) ~= "string" or #nodeId < 1 or #nodeId > 64 then
		return { ok = false, message = "Invalid development node" }
	end
	local level = SimulationService.getCurrentCityLevel()
	local result = EconomicPolicyService.unlockDevelopmentNode(nodeId, level)
	if result and result.ok then
		afterMutate()
		SimulationService.forceBroadcast()
	end
	return result
end)

bindRF(remotes.SetWeather, "SetWeather", function(player, weatherId)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can set weather" }
	end
	if weatherId ~= nil and (typeof(weatherId) ~= "string" or #weatherId < 1 or #weatherId > 64) then
		return { ok = false, message = "Invalid weather setting" }
	end
	return EnvironmentService.setManualWeather(weatherId)
end)

bindRF(remotes.RebuildStreetFurniture, "RebuildStreetFurniture", function(player)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the host can rebuild furniture" }
	end
	StreetFurnitureService.markDirty()
	StreetFurnitureService.ensureBuilt()
	return { ok = true, message = "Street furniture rebuilt" }
end)

bindRF(remotes.SetGameplayMode, "SetGameplayMode", function(player, mode)
	if typeof(mode) ~= "string" then
		return { ok = false, message = "Invalid mode" }
	end
	if mode ~= "Citizen" and player:GetAttribute("RidingTrainId") ~= nil and RailSimulationService then
		RailSimulationService.exitPlayer(player, "mode")
	end
	return GameplayModeService.setMode(player, mode)
end)

bindRF(remotes.EnterVehicle, "EnterVehicle", function(player, vehicleId)
	if typeof(vehicleId) ~= "string" or #vehicleId == 0 or #vehicleId > 64 then
		return { ok = false, message = "Invalid vehicle" }
	end
	if
		(vehicleId == "train" or string.sub(vehicleId, 1, 6) == "train_")
		and RailSimulationService
		and RailSimulationService.boardPlayer
	then
		return RailSimulationService.boardPlayer(player)
	end
	return PlayableVehicleService.enterVehicle(player, vehicleId)
end)

bindRF(remotes.ExitVehicle, "ExitVehicle", function(player)
	if player:GetAttribute("RidingTrainId") ~= nil and RailSimulationService and RailSimulationService.exitPlayer then
		RailSimulationService.exitPlayer(player, "exit")
		return { ok = true, message = "Exited train" }
	end
	return PlayableVehicleService.exitVehicle(player)
end)

remotes.TrainControl.OnServerEvent:Connect(
	function(
		player: Player,
		seq: any,
		throttle: any,
		brake: any,
		doors: any,
		lights: any,
		horn: any,
		reverser: any,
		emergency: any
	)
		if
			not rateOk(player, "TrainControl")
			or not safeRemoteArgs(seq, throttle, brake, doors, lights, horn, reverser, emergency)
		then
			return
		end
		if not ReleaseConfig.ENABLE_TRAINS or not RailSimulationService then
			return
		end
		if SaveDataService and SaveDataService.isSessionEnded and SaveDataService.isSessionEnded() then
			return
		end
		RailSimulationService.handleControl(player, seq, throttle, brake, doors, lights, horn, reverser, emergency)
	end
)

remotes.AircraftInput.OnServerEvent:Connect(
	function(player: Player, throttle: any, pitch: any, yaw: any, roll: any, ascend: any)
		if not rateOk(player, "AircraftInput") or not safeRemoteArgs(throttle, pitch, yaw, roll, ascend) then
			return
		end
		if SaveDataService and SaveDataService.isSessionEnded and SaveDataService.isSessionEnded() then
			return
		end
		if
			typeof(throttle) ~= "number"
			or typeof(pitch) ~= "number"
			or typeof(yaw) ~= "number"
			or typeof(roll) ~= "number"
			or typeof(ascend) ~= "number"
		then
			return
		end
		PlayableVehicleService.setAircraftInput(player, throttle, pitch, yaw, roll, ascend)
	end
)

bindRF(remotes.EnterInterior, "EnterInterior", function(player, buildingId, ...)
	if select("#", ...) ~= 0 or typeof(buildingId) ~= "string" or #buildingId == 0 or #buildingId > 128 then
		return { ok = false, message = "Invalid building" }
	end
	local gate = worldGate()
	if gate then
		return gate
	end
	if GameplayModeService.getMode(player) ~= "Citizen" or PlayableVehicleService.getOccupancy(player) then
		return { ok = false, message = "Switch to Citizen mode and walk up to the door" }
	end
	return InteriorService.enter(player, buildingId)
end)

bindRF(remotes.ExitInterior, "ExitInterior", function(player, ...)
	if select("#", ...) ~= 0 then
		return { ok = false, message = "Invalid exit request" }
	end
	return InteriorService.exit(player)
end)

bindRF(remotes.RequestNearestVehicle, "RequestNearestVehicle", function(player, target)
	if target ~= nil and typeof(target) ~= "string" then
		return { ok = false, message = "Invalid vehicle target" }
	end
	return PlayableVehicleService.getNearestVehicleInfo(player, target)
end)

bindRF(remotes.QueryCitizen, "QueryCitizen", function(player, citizenId)
	if citizenId ~= nil and typeof(citizenId) ~= "string" then
		return { ok = false, message = "Invalid citizen id" }
	end
	return CitizenPresentationService.queryCitizen(player, citizenId)
end)

bindRF(remotes.PurchaseVehicle, "PurchaseVehicle", function(player)
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can purchase vehicles from the treasury" }
	end
	local result = PlayableVehicleService.purchasePersonalCar(player)
	if result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.RecoverVehicle, "RecoverVehicle", function(player, vehicleId)
	if SimulationService and not SimulationService.isWorldReady() then
		return { ok = false, message = "City still loading" }
	end
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can recover vehicles (treasury cost)" }
	end
	local id = if typeof(vehicleId) == "string" then vehicleId else nil
	local result = PlayableVehicleService.recoverVehicle(player, id)
	if result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.RequestGarageInfo, "RequestGarageInfo", function(player)
	return { ok = true, garage = PlayableVehicleService.getGarageInfo(player) }
end)

bindRF(remotes.UndoConstruction, "UndoConstruction", function(player)
	local gate = worldGate()
	if gate then
		return gate
	end
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can undo" }
	end
	local result = ConstructionHistoryService.undo(player)
	if result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.RedoConstruction, "RedoConstruction", function(player)
	local gate = worldGate()
	if gate then
		return gate
	end
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can redo" }
	end
	local result = ConstructionHistoryService.redo(player)
	if result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.GetConstructionHistory, "GetConstructionHistory", function(_player)
	return { ok = true, status = ConstructionHistoryService.getStatus() }
end)

bindRF(remotes.PlaceMegaProject, "PlaceMegaProject", function(player, kind, x, z)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(kind) ~= "string" or typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid mega-project arguments" }
	end
	local result = MegaProjectService.place(player, kind, x, z)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.PlaceOfficeTower, "PlaceOfficeTower", function(player, x, z, rotation)
	local gate = worldGate()
	if gate then
		return gate
	end
	if
		typeof(x) ~= "number"
		or typeof(z) ~= "number"
		or typeof(rotation) ~= "number"
		or x % 1 ~= 0
		or z % 1 ~= 0
		or x < 0
		or z < 0
		or x >= Config.MAP_CELLS
		or z >= Config.MAP_CELLS
	then
		return { ok = false, message = "Choose a valid tower position" }
	end
	local result = BuildingService.placeOfficeTower(player, x, z, rotation)
	if result and result.ok then
		afterMutate()
	end
	return result
end)

bindRF(
	remotes.PlaceRail,
	"PlaceRail",
	function(player, action, x, z, heading, kindOrShape, elevation, hitX, hitZ, trainModelId, servicePattern, stopList)
		if not ReleaseConfig.ENABLE_TRAINS or not RailService then
			return { ok = false, message = "Trains are disabled in this version" }
		end
		if action ~= "GetOverview" then
			local gate = worldGate()
			if gate then
				return gate
			end
		end
		if
			typeof(action) ~= "string"
			or typeof(x) ~= "number"
			or typeof(z) ~= "number"
			or typeof(heading) ~= "number"
			or typeof(kindOrShape) ~= "string"
			or x % 1 ~= 0
			or z % 1 ~= 0
			or x < 0
			or z < 0
			or x >= Config.MAP_CELLS
			or z >= Config.MAP_CELLS
		then
			return { ok = false, message = "Invalid rail placement arguments" }
		end
		local elev = if elevation == nil then 0 else elevation
		if not RailPlacementRules.isValidElevation(elev) then
			return { ok = false, message = "Invalid rail elevation" }
		end
		local result: Types.ActionResult
		if action == "Segment" then
			result = RailService.placeSegment(x, z, heading, kindOrShape, nil, elev :: number)
		elseif action == "Chain" then
			local exStr, ezStr, flagsStr = string.match(kindOrShape, "^(%-?%d+),(%-?%d+),([CD]+)$")
			if not exStr then
				exStr, ezStr = string.match(kindOrShape, "^(%-?%d+),(%-?%d+)$")
			end
			local ex = if exStr then tonumber(exStr) else nil
			local ez = if ezStr then tonumber(ezStr) else nil
			if
				not ex
				or not ez
				or ex % 1 ~= 0
				or ez % 1 ~= 0
				or ex < 0
				or ez < 0
				or ex >= Config.MAP_CELLS
				or ez >= Config.MAP_CELLS
			then
				return { ok = false, message = "Invalid rail chain coordinates" }
			end
			local curved = flagsStr ~= nil and string.find(flagsStr, "C", 1, true) ~= nil
			local doubleTrack = flagsStr ~= nil and string.find(flagsStr, "D", 1, true) ~= nil
			result = RailService.placeSegmentChain(x, z, ex, ez, heading, nil, elev :: number, curved, doubleTrack)
		elseif action == "Station" then
			result = RailService.placeStation(x, z, heading, kindOrShape)
		elseif action == "Demolish" then
			result = RailService.demolishAt(x, z)
		elseif action == "SpawnTrain" then
			if
				trainModelId ~= nil
				and (typeof(trainModelId) ~= "string" or not RailModelRules.isTrainModelId(trainModelId))
			then
				return { ok = false, message = "Unknown train model" }
			end
			local parts = string.split(kindOrShape, ":")
			local autoMode = parts[1] == "Auto"
			local trainType = "Commuter"
			local carCount = 2
			for _, part in parts do
				if part == "Express" or part == "Subway" or part == "Freight" or part == "Commuter" then
					trainType = part
				else
					local n = tonumber(part)
					if n and n >= 2 and n <= 4 then
						carCount = math.floor(n)
					end
				end
			end
			local point: Vector2? = nil
			if hitX ~= nil or hitZ ~= nil then
				local halfMap = Config.MAP_CELLS * Config.GRID_SIZE * 0.5
				if
					typeof(hitX) ~= "number"
					or typeof(hitZ) ~= "number"
					or math.floor((hitX + halfMap) / Config.GRID_SIZE) ~= x
					or math.floor((hitZ + halfMap) / Config.GRID_SIZE) ~= z
				then
					return { ok = false, message = "Invalid track click" }
				end
				point = Vector2.new(hitX, hitZ)
			end
			local spawnHeading = if RailPlacementRules.VALID_HEADINGS[heading] then heading else nil
			result = RailService.spawnTrainAt(x, z, autoMode, trainType, carCount, point, trainModelId, spawnHeading)
		elseif action == "SwitchJunction" then
			return RailSimulationService.toggleJunction(player)
		elseif action == "CoupleTrain" then
			return RailSimulationService.coupleTrain(player)
		elseif action == "UncoupleTrain" then
			return RailSimulationService.uncoupleTrain(player)
		elseif action == "DespawnTrain" then
			result = RailService.despawnTrains()
		elseif action == "GetOverview" then
			local overview = RailService.getOverview()
			overview.canManage = SaveDataService.isOwner(player) or SaveDataService.areGuestsAllowedToBuild()
			return overview
		elseif action == "CreateLine" or action == "UpdateLine" then
			if
				not RailSaveRules.validLineOptions(heading, hitX, hitZ, servicePattern)
				or (trainModelId ~= nil and typeof(trainModelId) ~= "string")
				or x ~= 0
				or z ~= 0
				or elev ~= 0
			then
				return { ok = false, message = "Invalid rail fleet, fare or service pattern" }
			end
			if action == "CreateLine" then
				if stopList ~= nil or servicePattern ~= nil then
					return { ok = false, message = "Unexpected line options" }
				end
				local anchors, reason = RailSaveRules.decodeLineStops(kindOrShape, Config.MAP_CELLS)
				if not anchors then
					return { ok = false, message = reason }
				end
				result = RailService.createLineFromAnchors(anchors, heading, hitX, hitZ, trainModelId)
			else
				if #kindOrShape < 1 or #kindOrShape > 40 then
					return { ok = false, message = "Invalid rail line identifier" }
				end
				local stops = nil
				if stopList ~= nil then
					local anchors, reason = RailSaveRules.decodeLineStops(stopList, Config.MAP_CELLS)
					if not anchors then
						return { ok = false, message = reason }
					end
					stops = anchors
				end
				result =
					RailService.updateLineConfig(kindOrShape, heading, hitX, hitZ, trainModelId, servicePattern, stops)
			end
		elseif action == "DeleteLine" then
			if #kindOrShape < 1 or #kindOrShape > 40 then
				return { ok = false, message = "Invalid rail line identifier" }
			end
			result = RailService.deleteLine(kindOrShape)
		else
			return { ok = false, message = "Unknown rail action" }
		end
		if result and result.ok then
			afterMutate()
			SimulationService.markStreetChange()
		end
		return result
	end
)

bindRF(remotes.PlaceTree, "PlaceTree", function(player, x, z, kind)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(x) ~= "number" or typeof(z) ~= "number" then
		return { ok = false, message = "Invalid tree arguments" }
	end
	local result = LandscapingService.placeTree(player, x, z, kind)
	if result and result.ok then
		afterMutate()
		SimulationService.markStreetChange()
	end
	return result
end)

bindRF(remotes.DismissCityEvent, "DismissCityEvent", function(_player, eventId)
	if typeof(eventId) ~= "string" or #eventId < 1 or #eventId > 64 then
		return { ok = false, message = "Invalid event id" }
	end
	if CityEventService and CityEventService.dismiss(eventId) then
		return { ok = true, message = "Alert dismissed" }
	end
	return { ok = false, message = "Event not found" }
end)

bindRF(remotes.ClaimGoal, "ClaimGoal", function(player, goalId)
	local gate = worldGate()
	if gate then
		return gate
	end
	if typeof(goalId) ~= "string" or #goalId < 1 or #goalId > 64 then
		return { ok = false, message = "Invalid goal" }
	end
	local result = GoalService.claim(player, goalId)
	if result.ok then
		afterMutate()
	end
	return result
end)

bindRF(remotes.RequestEventCenter, "RequestEventCenter", function(_player)
	local state = SimulationService.getState()
	return {
		ok = true,
		eventCenter = if CityEventService then CityEventService.buildEventCenter(state) else {},
		goals = GoalService.getSnapshot(),
		cityStage = GoalService.getCityStage(),
	}
end)

do
	type LobbyReturnAttempt = { id: number, saved: boolean, failed: boolean }
	local returningToLobby: { [number]: LobbyReturnAttempt } = {}
	local nextReturnAttempt = 0
	local TeleportService = game:GetService("TeleportService")

	local function reportReturnFailure(player: Player, attempt: LobbyReturnAttempt)
		if returningToLobby[player.UserId] ~= attempt then
			return
		end
		attempt.failed = true
		returningToLobby[player.UserId] = nil
		player:SetAttribute("CityLobbyReturnError", ReturnToLobbyRules.transferFailureMessage(attempt.saved))
	end

	if ReleaseConfig.ENABLE_PUBLIC_LOBBY then
		Players.PlayerRemoving:Connect(function(player)
			returningToLobby[player.UserId] = nil
		end)
		TeleportService.TeleportInitFailed:Connect(function(player, result, _message, placeId, options)
			local attempt = returningToLobby[player.UserId]
			if
				attempt
				and placeId == game.PlaceId
				and options
				and result ~= Enum.TeleportResult.IsTeleporting
				and ReturnToLobbyRules.matchesAttempt(options:GetTeleportData(), attempt.id)
			then
				reportReturnFailure(player, attempt)
			end
		end)
	end

	bindRF(remotes.ReturnToLobby, "ReturnToLobby", function(player)
		local uid = player.UserId
		if returningToLobby[uid] then
			return { ok = false, saved = false, message = "Already saving and returning to lobby…" }
		end
		nextReturnAttempt += 1
		local attempt: LobbyReturnAttempt = { id = nextReturnAttempt, saved = false, failed = false }
		returningToLobby[uid] = attempt
		player:SetAttribute("CityLobbyReturnError", nil)
		local okExec, result = pcall(function()
			local status = if SaveDataService and SaveDataService.getStatusFor
				then SaveDataService.getStatusFor(player)
				else nil
			return ReturnToLobbyRules.execute({
				enabled = ReleaseConfig.ENABLE_PUBLIC_LOBBY,
				isStudio = RunService:IsStudio(),
				isOwner = SaveDataService ~= nil and SaveDataService.isOwner ~= nil and SaveDataService.isOwner(player),
				isReady = SaveDataService ~= nil and SaveDataService.isReady ~= nil and SaveDataService.isReady(),
				isLoading = status ~= nil and status.loading == true,
				isSaving = function()
					local s = if SaveDataService and SaveDataService.getStatusFor
						then SaveDataService.getStatusFor(player)
						else nil
					return s ~= nil and s.saving == true
				end,
				waitStep = function()
					task.wait(0.2)
				end,
				maxWaitSteps = 30,
				saveCity = function()
					if not SaveDataService or not SaveDataService.saveNow then
						return false, "Save service unavailable"
					end
					local okSave, saved = pcall(function()
						return SaveDataService.saveNow("manual")
					end)
					if okSave and saved == true then
						attempt.saved = true
						return true, nil
					end
					local st = if SaveDataService.getStatusFor then SaveDataService.getStatusFor(player) else nil
					local msg = if st and typeof(st.message) == "string" and st.message ~= "" then st.message else nil
					return false, msg
				end,
				teleport = function()
					if returningToLobby[uid] ~= attempt or player.Parent ~= Players then
						return false
					end
					task.delay(ReturnToLobbyRules.TRANSFER_TIMEOUT, function()
						reportReturnFailure(player, attempt)
					end)
					local okTp, errTp = pcall(function()
						local options = Instance.new("TeleportOptions")
						options:SetTeleportData({ cityLobbyReturnAttempt = attempt.id })
						TeleportService:TeleportAsync(game.PlaceId, { player }, options)
					end)
					if not okTp then
						Log.debug("[Server] Lobby return transfer failed:", errTp)
					end
					return okTp and not attempt.failed
				end,
			})
		end)
		if (not okExec or not result.ok) and returningToLobby[uid] == attempt then
			returningToLobby[uid] = nil
		end
		if not okExec then
			warn("[Server] ReturnToLobby error:", result)
			return { ok = false, saved = false, message = "Could not return to lobby right now. Please try again." }
		end
		return result
	end)
end

local function ensureLeaderstats(player: Player)
	if player:FindFirstChild("leaderstats") then
		return
	end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local pop = Instance.new("IntValue")
	pop.Name = "Population"
	pop.Value = 0
	pop.Parent = stats
	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Value = 0
	cash.Parent = stats
	local rank = Instance.new("StringValue")
	rank.Name = "Rank"
	rank.Value = "Lv.1 Tiny Village"
	rank.Parent = stats
	stats.Parent = player
end

for _, plr in Players:GetPlayers() do
	ensureLeaderstats(plr)
end
Players.PlayerAdded:Connect(ensureLeaderstats)

task.spawn(function()
	while true do
		task.wait(2)
		if #Players:GetPlayers() == 0 or (SimulationService.isWorldReady and not SimulationService.isWorldReady()) then
			continue
		end
		local okCash, cashVal = pcall(function()
			return math.floor(EconomyService.getMoney())
		end)
		local okPop, aggVal = pcall(function()
			return BuildingService.computeAggregates()
		end)
		local okRoads, roadVal = pcall(function()
			return RoadService.getRoadCount()
		end)
		local okHappy, happyVal = pcall(function()
			return HappinessService.get()
		end)
		local popNum = if okPop and typeof(aggVal) == "table" then math.floor(aggVal.population or 0) else 0
		local bldNum = if okPop and typeof(aggVal) == "table" then math.floor(aggVal.buildingCount or 0) else 0
		local roadNum = if okRoads and typeof(roadVal) == "number" then roadVal else 0
		local happyNum = if okHappy and typeof(happyVal) == "number" then happyVal else 55
		local trainNum = if ReleaseConfig.ENABLE_TRAINS
				and RailSimulationService
				and RailSimulationService.getActiveCount
			then RailSimulationService.getActiveCount()
			else 0
		local xp = CityProgressionRules.computeXp({
			population = popNum,
			roadCount = roadNum,
			buildingCount = bldNum,
			happiness = happyNum,
			activeTrains = trainNum,
		})
		local lvl = CityProgressionRules.resolveLevel(xp)
		local cashNum = if okCash and typeof(cashVal) == "number" then cashVal else 0
		local rankStr = string.format("Lv.%d %s", lvl.level, lvl.title)
		for _, plr in Players:GetPlayers() do
			local ls = plr:FindFirstChild("leaderstats")
			if ls then
				local pVal = ls:FindFirstChild("Population")
				local cVal = ls:FindFirstChild("Cash")
				local rVal = ls:FindFirstChild("Rank")
				if pVal and pVal:IsA("IntValue") then
					pVal.Value = popNum
				end
				if cVal and cVal:IsA("IntValue") then
					cVal.Value = cashNum
				end
				if rVal and rVal:IsA("StringValue") then
					rVal.Value = rankStr
				end
			end
		end
	end
end)

Log.debug("[Server] City Simulator ready — map, remotes, and core systems online.")
Log.debug(string.format("[Server] Sim tick=%ds | Start $%d", Config.SIM_TICK_INTERVAL, Config.STARTING_MONEY))
Log.debug("[Server] If client shows only Baseplate: reconnect Rojo plugin and press Play again.")
