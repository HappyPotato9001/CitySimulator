--!strict
--[[
	Phase 5: DataStore persistence, session lock, autosave, world restore.

	Ownership model:
	- One shared Workspace city per server.
	- The party host has first choice of city slot in a reserved city.
	- Otherwise the first available player chooses; their UserId keys the save.
	- Guests may build on the shared city; only the owner's DataStore is written.
	- Session lock (separate DataStore) prevents two servers from overwriting
	  the same owner save. Stale locks expire after LOCK_TTL_SECONDS without refresh.
	- Failed loads NEVER auto-save an empty city over existing data.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local IS_STUDIO = RunService:IsStudio()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Log = require(ReplicatedStorage.Shared.Log)
local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local LobbyQueue = require(ReplicatedStorage.Shared.LobbyQueue)
local SaveValidator = require(ReplicatedStorage.Shared.SaveValidator)
local SlotStorageCore = require(ReplicatedStorage.Shared.SlotStorageCore)
local SlotDataIntegrity = require(ReplicatedStorage.Shared.SlotDataIntegrity)
local SlotDeletionCore = require(ReplicatedStorage.Shared.SlotDeletionCore)
local SlotMigrationCore = require(ReplicatedStorage.Shared.SlotMigrationCore)
local SlotStorageService = require(script.Parent.SlotStorageService)
local LegacyMigrationService = require(script.Parent.LegacyMigrationService)
local Types = require(ReplicatedStorage.Shared.Types)
local TextFilteringService = require(script.Parent.TextFilteringService)

local EconomyService = require(script.Parent.EconomyService)
local RoadService = require(script.Parent.RoadService)
local ZoningService = require(script.Parent.ZoningService)
local BuildingService = require(script.Parent.BuildingService)
local UtilityService = require(script.Parent.UtilityService)
local TransitService = require(script.Parent.TransitService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
local SimulationService = require(script.Parent.SimulationService)
local LandValueService = require(script.Parent.LandValueService)
local HappinessService = require(script.Parent.HappinessService)
local PublicServiceService = require(script.Parent.PublicServiceService)
local DistrictService = require(script.Parent.DistrictService)
local IncidentService = require(script.Parent.IncidentService)
local DisasterService = require(script.Parent.DisasterService)
local TerrainService = require(script.Parent.TerrainService)
local TrafficControlService = require(script.Parent.TrafficControlService)
local SupplyChainService = require(script.Parent.SupplyChainService)
local LocalEconomyService = require(script.Parent.LocalEconomyService)
local TradeService = require(script.Parent.TradeService)
local TourismService = require(script.Parent.TourismService)
local EconomicPolicyService = require(script.Parent.EconomicPolicyService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local StreetFurnitureService = require(script.Parent.StreetFurnitureService)
local MegaProjectService = require(script.Parent.MegaProjectService)
local LandscapingService = require(script.Parent.LandscapingService)
local ConstructionHistoryService = require(script.Parent.ConstructionHistoryService)
local PlayableVehicleService = require(script.Parent.PlayableVehicleService)
local RailService = require(script.Parent.RailService)

local SaveDataService = {}

local remotes: any = nil
local cityStore: DataStore? = nil
local lockStore: DataStore? = nil
local freshRead = Instance.new("DataStoreGetOptions")
freshRead.UseCache = false
local memoryFallback: { [string]: any } = {} -- Studio without API Services
local memoryLocks: { [string]: any } = {}
local usingStudioMemoryLock = false

local ownerPlayer: Player? = nil
local sessionToken: string = ""
local lockHeld = false
local dirty = false
local editRevision = 0
local saving = false
local loading = false
local ready = false
local loadSucceeded = false
local lastSaveOk: boolean? = nil
local lastSaveAt: number? = nil
local lastMessage: string? = nil
local cityName = "New City"
local playtimeSeconds = 0
local sessionStartedAt = 0
local createdAt = 0
local unlockedMilestones: { string } = {}
local claimedGoals: { string } = {}
local highestTier = 1
local totalRidership = 0
local savedSandboxMode = false
local tutorialStep = 0
local tutorialComplete = false
local tutorialSkipped = false
local playerSettings: Types.PlayerSettings = SaveValidator.createEmpty(1).progression.settings :: Types.PlayerSettings
local autosaveThread: thread? = nil
local progressionModule: any = nil
local initialized = false
local loadingPlayer: Player? = nil
local sessionEnded = false
local guestBuildAllowed = false
local activeSlot: number? = nil
local lobbyPlayer: Player? = nil
local arrivalHostId: number? = nil
local arrivalHostDeadline = 0
local slotSummaryDirty = false
local activeMigrationState: string? = nil
local activeMigrationMarker: { sourceKey: string, sourceSchemaVersion: number, copyId: string }? = nil
local activeMigrationCleanup: {
	copyId: string?,
	copyChecksum: string?,
	copySizeBytes: number?,
	sourceSchemaVersion: number?,
	stagingKey: string?,
	retained: boolean?,
}? =
	nil

local function cityKey(userId: number, slot: number): string
	return SlotStorageCore.cityKey(userId, slot)
end

local function lockKey(userId: number, slot: number): string
	return SlotStorageCore.lockKey(userId, slot)
end

local function newToken(): string
	return string.format("%d_%d_%d", os.time(), math.random(1000, 9999), tick() * 1000)
end

local function jitterDelay(attempt: number): number
	local base = SaveConfig.RETRY_BASE_DELAY * (2 ^ (attempt - 1))
	local capped = math.min(base, SaveConfig.RETRY_MAX_DELAY)
	return capped * (0.75 + math.random() * 0.5)
end

local function withRetries(label: string, fn: () -> any, deadline: number?): (boolean, any)
	local lastErr = nil
	for attempt = 1, SaveConfig.MAX_RETRIES do
		if deadline and os.clock() >= deadline then
			return false, "Deadline exceeded"
		end
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		warn(string.format("[SaveDataService] %s attempt %d failed: %s", label, attempt, tostring(result)))
		if attempt < SaveConfig.MAX_RETRIES then
			local delaySeconds = jitterDelay(attempt)
			if deadline then
				local remaining = deadline - os.clock()
				if remaining <= 0 then
					return false, "Deadline exceeded"
				end
				task.wait(math.min(delaySeconds, remaining))
			else
				task.wait(delaySeconds)
			end
		end
	end
	return false, lastErr
end

local function getAsync(key: string): (boolean, any)
	if IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK and usingStudioMemoryLock then
		return true, memoryFallback[key]
	end
	if cityStore then
		local ok, result = withRetries("GetAsync", function()
			if DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.GetAsync) < 1 then
				error("City read budget exhausted")
			end
			return cityStore:GetAsync(key, freshRead)
		end)
		if ok then
			return true, result
		end
		return false, result
	end
	return false, "No DataStore"
end

local function setAsync(key: string, value: any, deadline: number?): boolean
	if usingStudioMemoryLock and IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK then
		memoryFallback[key] = value
		return true
	end
	if cityStore then
		local ok = withRetries("SetAsync", function()
			if DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.SetIncrementAsync) < 1 then
				error("City write budget exhausted")
			end
			cityStore:SetAsync(key, value)
			return true
		end, deadline)
		if ok then
			return true
		end
		return false
	end
	return false
end

local function broadcastStatus(toPlayer: Player?)
	if not remotes then
		return
	end
	local snap: Types.SaveStatusSnapshot = {
		ready = ready,
		loading = loading,
		saving = saving,
		dirty = dirty,
		lastSaveOk = lastSaveOk,
		lastSaveAt = lastSaveAt,
		message = lastMessage,
		cityName = cityName,
		ownerUserId = if ownerPlayer then ownerPlayer.UserId else nil,
		isOwner = toPlayer ~= nil and ownerPlayer ~= nil and toPlayer == ownerPlayer,
		guestBuildAllowed = guestBuildAllowed,
		schemaVersion = SaveConfig.SCHEMA_VERSION,
		tutorialStep = tutorialStep,
		tutorialComplete = tutorialComplete or tutorialSkipped,
		settings = if toPlayer ~= nil and toPlayer == ownerPlayer then table.clone(playerSettings) else nil,
	}
	if toPlayer then
		remotes.SaveStatusUpdated:FireClient(toPlayer, snap)
	else
		for _, player in Players:GetPlayers() do
			snap.isOwner = ownerPlayer ~= nil and player == ownerPlayer
			snap.settings = if snap.isOwner then table.clone(playerSettings) else nil
			remotes.SaveStatusUpdated:FireClient(player, snap)
		end
	end
end

function SaveDataService.markDirty(_reason: string?)
	if not ready or not loadSucceeded then
		return
	end
	dirty = true
	editRevision += 1
end

function SaveDataService.isReady(): boolean
	return ready
end

function SaveDataService.isOwner(player: Player): boolean
	return ownerPlayer ~= nil and player == ownerPlayer
end

function SaveDataService.areGuestsAllowedToBuild(): boolean
	return guestBuildAllowed and not sessionEnded
end

function SaveDataService.setGuestBuildPermission(player: Player, allowed: boolean): boolean
	if player ~= ownerPlayer or sessionEnded then
		return false
	end
	guestBuildAllowed = allowed
	broadcastStatus(nil)
	return true
end

function SaveDataService.getOwner(): Player?
	return ownerPlayer
end

function SaveDataService.getProgressionState(): {
	unlocked: { string },
	tutorialStep: number,
	tutorialComplete: boolean,
	tutorialSkipped: boolean,
	settings: Types.PlayerSettings,
	cityName: string,
}
	return {
		unlocked = table.clone(unlockedMilestones),
		tutorialStep = tutorialStep,
		tutorialComplete = tutorialComplete,
		tutorialSkipped = tutorialSkipped,
		settings = table.clone(playerSettings),
		cityName = cityName,
	}
end

function SaveDataService.setTutorialProgress(step: number, complete: boolean, skipped: boolean)
	tutorialStep = step
	tutorialComplete = complete
	tutorialSkipped = skipped
	SaveDataService.markDirty("tutorial")
end

function SaveDataService.setSettings(settings: Types.PlayerSettings)
	playerSettings = settings
	if settings.streetFurniture == false then
		StreetFurnitureService.setEnabled(false)
	else
		StreetFurnitureService.setEnabled(true)
	end
	local okPed, CitizenPresentationService = pcall(function()
		return require(script.Parent.CitizenPresentationService)
	end)
	if okPed and CitizenPresentationService and CitizenPresentationService.setQuality then
		CitizenPresentationService.setQuality(settings.visualQuality or 2)
	end
	if ReleaseConfig.ENABLE_TRAINS then
		local okRailSim, RailSimulationService = pcall(function()
			return require(script.Parent.RailSimulationService)
		end)
		if okRailSim and RailSimulationService and RailSimulationService.setQuality then
			RailSimulationService.setQuality(settings.visualQuality or 2)
		end
	end
	SaveDataService.markDirty("settings")
	broadcastStatus(nil)
end

function SaveDataService.setCityName(name: string, player: Player?)
	local nameLength = if typeof(name) == "string" then utf8.len(name) else nil
	if
		player ~= nil
		and SaveDataService.isOwner(player)
		and typeof(name) == "string"
		and nameLength
		and nameLength >= 1
		and nameLength <= 40
	then
		cityName = name
		SaveDataService.markDirty("rename")
	end
end

function SaveDataService.addUnlockedMilestone(id: string)
	for _, existing in unlockedMilestones do
		if existing == id then
			return false
		end
	end
	table.insert(unlockedMilestones, id)
	SaveDataService.markDirty("milestone")
	return true
end

function SaveDataService.hasMilestone(id: string): boolean
	for _, existing in unlockedMilestones do
		if existing == id then
			return true
		end
	end
	return false
end

function SaveDataService.addClaimedGoal(id: string): boolean
	for _, existing in claimedGoals do
		if existing == id then
			return false
		end
	end
	table.insert(claimedGoals, id)
	SaveDataService.markDirty("goal")
	return true
end

function SaveDataService.hasClaimedGoal(id: string): boolean
	for _, existing in claimedGoals do
		if existing == id then
			return true
		end
	end
	return false
end

function SaveDataService.getHighestTier(): number
	return highestTier
end

function SaveDataService.setHighestTier(tier: number)
	local clamped = math.clamp(math.floor(tier), 1, 5)
	if clamped > highestTier then
		highestTier = clamped
		SaveDataService.markDirty("milestone_tier")
	end
end

function SaveDataService.getTotalRidership(): number
	return totalRidership
end

function SaveDataService.addTotalRidership(delta: number)
	if typeof(delta) ~= "number" or delta ~= delta or delta <= 0 then
		return
	end
	totalRidership = math.min(100_000_000, totalRidership + math.floor(delta))
end

function SaveDataService.isSandboxMode(): boolean
	return savedSandboxMode
end

function SaveDataService.setSandboxMode(enabled: boolean)
	local flag = enabled == true
	if savedSandboxMode ~= flag then
		savedSandboxMode = flag
		SaveDataService.markDirty("sandbox")
	end
end

local function captureBlob(): Types.SaveBlobV1
	local stopC, routeC = TransitService.getCounters()
	local util = UtilityService.exportState()
	local transit = TransitService.exportState()
	local now = os.time()
	local play = playtimeSeconds + math.max(0, now - sessionStartedAt)
	local buildings = BuildingService.exportBuildings()
	local rail = if ReleaseConfig.ENABLE_TRAINS then RailService.exportState() else nil
	local blob: Types.SaveBlobV1 = {
		schemaVersion = SaveValidator.schemaVersionForBlob(buildings, rail),
		cityName = cityName,
		ownerUserId = if ownerPlayer then ownerPlayer.UserId else 0,
		createdAt = if createdAt > 0 then createdAt else now,
		savedAt = now,
		playtimeSeconds = play,
		meta = {
			gameVersion = ReleaseConfig.VERSION,
			day = SimulationService.getDay(),
			simSpeed = SimulationService.getSpeed(),
			counters = {
				building = BuildingService.getNextId(),
				facility = UtilityService.getNextFacilityId(),
				busStop = stopC,
				busRoute = routeC,
			},
		},
		economy = (function()
			local economy: any = {
				money = EconomyService.getMoney(),
				taxRates = EconomyService.getTaxRates(),
			}
			-- Additive optional fields: written only once a bond was ever taken,
			-- so ordinary save blobs stay byte-identical.
			local bond = EconomyService.getBondState()
			if bond.taken > 0 or bond.remaining > 0 then
				economy.bondRemaining = bond.remaining
				economy.bondsTaken = bond.taken
			end
			return economy
		end)(),
		progression = (function()
			local prog: any = {
				unlockedMilestones = table.clone(unlockedMilestones),
				tutorialStep = tutorialStep,
				tutorialComplete = tutorialComplete,
				tutorialSkipped = tutorialSkipped,
				settings = table.clone(playerSettings),
				claimedGoals = table.clone(claimedGoals),
			}
			-- Additive optional fields: keep ordinary saves byte-identical when default.
			if highestTier > 1 then
				prog.highestTier = highestTier
			end
			if totalRidership > 0 then
				prog.totalRidership = totalRidership
			end
			if savedSandboxMode then
				prog.sandboxMode = true
			end
			return prog
		end)(),
		roads = RoadService.exportRoads(),
		zones = ZoningService.exportZones(),
		utilities = util,
		buildings = buildings,
		transit = transit,
		services = {
			budgets = PublicServiceService.getBudgets(),
			civic = PublicServiceService.exportState().civic,
		},
		districts = DistrictService.exportState(),
		wasteBacklog = PublicServiceService.getWasteBacklog(),
		terrain = TerrainService.exportHeights(),
		trafficControls = TrafficControlService.exportState(),
		economyPolicy = EconomicPolicyService.exportState(),
		resourceStocks = SupplyChainService.exportState(),
		localGoods = LocalEconomyService.exportState(),
		tradeState = TradeService.exportState(),
		attractions = TourismService.exportState(),
		attractionNextId = TourismService.getNextId(),
		environment = EnvironmentService.exportState(),
		megaProjects = MegaProjectService.exportState(),
		megaNextId = MegaProjectService.getNextId(),
		landscaping = LandscapingService.exportState(),
		rail = rail,
	}
	return SlotMigrationCore.attachMarkerForSave(blob, activeMigrationMarker)
end

local function writeSlotSummary(blob: Types.SaveBlobV1): boolean
	if not ownerPlayer or not activeSlot then
		return false
	end
	local population = 0
	for _, building in blob.buildings do
		population += building.occupied
	end
	return SlotStorageService.writeSummary(ownerPlayer, {
		slot = activeSlot,
		occupied = true,
		name = blob.cityName,
		population = population,
		lastSavedAt = blob.savedAt,
		schemaVersion = blob.schemaVersion,
		gameVersion = blob.meta.gameVersion,
		migrationState = activeMigrationState,
		copyId = if activeMigrationCleanup then activeMigrationCleanup.copyId else nil,
		copyChecksum = if activeMigrationCleanup then activeMigrationCleanup.copyChecksum else nil,
		copySizeBytes = if activeMigrationCleanup then activeMigrationCleanup.copySizeBytes else nil,
		sourceSchemaVersion = if activeMigrationCleanup then activeMigrationCleanup.sourceSchemaVersion else nil,
		stagingKey = if activeMigrationCleanup then activeMigrationCleanup.stagingKey else nil,
		retained = if activeMigrationCleanup then activeMigrationCleanup.retained else nil,
	})
end

local function clearWorld()
	TrafficSimulationService.shutdown()
	LocalEconomyService.restoreState(nil)
	TransitService.clearAll()
	TourismService.clearAll()
	TradeService.clearAll()
	BuildingService.clearAll()
	UtilityService.clearAll()
	ZoningService.clearAll()
	TrafficControlService.clearAll()
	TerrainService.clearAll()
	RoadService.clearAll()
	PublicServiceService.clearAll()
	DistrictService.clearAll()
	IncidentService.clearAll()
	DisasterService.clearAll()
	MegaProjectService.clearAll()
	LandscapingService.clearAll()
	RailService.clearAll()
	ConstructionHistoryService.clear()
	highestTier = 1
	totalRidership = 0
	savedSandboxMode = false
	EconomyService.setSandboxMode(false)
	SupplyChainService.init()
	EconomicPolicyService.init(remotes)
	RoadNetworkService.init()
	TrafficSimulationService.init()
	SimulationService.resetPhase6Transient()
end

local function applyBlob(blob: Types.SaveBlobV1)
	cityName = blob.cityName
	createdAt = blob.createdAt
	playtimeSeconds = blob.playtimeSeconds
	unlockedMilestones = table.clone(blob.progression.unlockedMilestones)
	claimedGoals = if typeof(blob.progression.claimedGoals) == "table"
		then table.clone(blob.progression.claimedGoals)
		else {}
	highestTier = if typeof(blob.progression.highestTier) == "number"
		then math.clamp(math.floor(blob.progression.highestTier), 1, 5)
		else 1
	totalRidership = if typeof(blob.progression.totalRidership) == "number"
		then math.max(0, math.floor(blob.progression.totalRidership))
		else 0
	savedSandboxMode = blob.progression.sandboxMode == true
	EconomyService.setSandboxMode(savedSandboxMode)
	tutorialStep = blob.progression.tutorialStep
	tutorialComplete = blob.progression.tutorialComplete
	tutorialSkipped = blob.progression.tutorialSkipped
	if blob.progression.settings then
		playerSettings = table.clone(blob.progression.settings)
		SaveDataService.setSettings(playerSettings)
	end

	EconomyService.setMoney(blob.economy.money, "restore")
	EconomyService.setBondState(blob.economy.bondRemaining, blob.economy.bondsTaken)
	EconomyService.setTaxRates(
		blob.economy.taxRates.residential,
		blob.economy.taxRates.commercial,
		blob.economy.taxRates.industrial
	)

	SimulationService.setDay(blob.meta.day)
	SimulationService.setSpeed(0) -- keep paused until ready

	BuildingService.setNextId(blob.meta.counters.building)
	UtilityService.setNextFacilityId(blob.meta.counters.facility)
	TransitService.setCounters(blob.meta.counters.busStop, blob.meta.counters.busRoute)

	TerrainService.restoreHeights(blob.terrain)
	RoadService.restoreRoads(blob.roads)
	TrafficControlService.restore(blob.trafficControls)
	ZoningService.restoreZones(blob.zones)
	EconomicPolicyService.restoreState(blob.economyPolicy)
	SupplyChainService.restoreState(blob.resourceStocks)
	TradeService.restoreState(blob.tradeState)
	TourismService.restoreState(blob.attractions, blob.attractionNextId)

	for _, cell in blob.utilities.conduits.Power do
		UtilityService.restoreConduit("Power", cell.x, cell.z)
	end
	for _, cell in blob.utilities.conduits.Water do
		UtilityService.restoreConduit("Water", cell.x, cell.z)
	end
	for _, cell in blob.utilities.conduits.Sewage do
		UtilityService.restoreConduit("Sewage", cell.x, cell.z)
	end
	for _, fac in blob.utilities.facilities do
		UtilityService.restoreFacility(fac)
	end

	for _, b in blob.buildings do
		local restored = BuildingService.restoreBuilding(b)
		if b.largeBuilding and not restored then
			error("Large building restore failed")
		end
	end

	RoadNetworkService.notifyGraphChanged()

	for _, s in blob.transit.stops do
		TransitService.restoreStop(s)
	end
	for _, r in blob.transit.routes do
		TransitService.restoreRoute(r)
	end

	if blob.services then
		PublicServiceService.setBudgets(blob.services.budgets)
		if blob.services.civic then
			for _, c in blob.services.civic do
				PublicServiceService.restoreCivic(c)
			end
		end
	end
	if typeof(blob.wasteBacklog) == "number" then
		PublicServiceService.setWasteBacklog(blob.wasteBacklog)
	end
	DistrictService.restoreDistricts(blob.districts)
	LocalEconomyService.restoreState(blob.localGoods)
	EnvironmentService.restoreState(blob.environment)
	MegaProjectService.restoreState(blob.megaProjects, blob.megaNextId)
	LandscapingService.restoreState(blob.landscaping)
	RailService.restoreState(blob.rail)
	ConstructionHistoryService.clear()
	if playerSettings.streetFurniture == false then
		StreetFurnitureService.setEnabled(false)
	end

	-- Recompute derived state (no income yet — worldReady still false)
	local buildings = BuildingService.getBuildings()
	UtilityService.simulationTick(buildings)
	BuildingService.syncUtilityVisuals()
	LandValueService.updateAll(buildings, HappinessService.get(), BuildingService.getBuildingAt)
	BuildingService.computeAggregates()
end

local function filterStoredNames(blob: Types.SaveBlobV1, player: Player)
	local filteredCityName = TextFilteringService.filterPublicName(player, blob.cityName, 40)
	if filteredCityName then
		blob.cityName = filteredCityName
	else
		blob.cityName = "City"
		warn("[SaveDataService] Replaced a saved city name because filtering failed")
	end

	for index, district in blob.districts do
		local filteredName = TextFilteringService.filterPublicName(player, district.name, 32)
		if filteredName then
			district.name = filteredName
		else
			district.name = "District " .. tostring(index)
			warn("[SaveDataService] Replaced a saved district name because filtering failed")
		end
	end

	for index, route in blob.transit.routes do
		local filteredName = TextFilteringService.filterPublicName(player, route.name, 32)
		if filteredName then
			route.name = filteredName
		else
			route.name = "Route " .. tostring(index)
			warn("[SaveDataService] Replaced a saved route name because filtering failed")
		end
	end
end

local function acquireStudioMemoryLock(key: string, userId: number): boolean
	local firstFallbackLock = not usingStudioMemoryLock
	usingStudioMemoryLock = true
	local now = os.time()
	local lease, acquired = SlotStorageCore.acquireLease(memoryLocks[key], {
		token = sessionToken,
		userId = userId,
		jobId = game.JobId,
		expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
	}, now)
	memoryLocks[key] = lease
	lockHeld = acquired and lease.token == sessionToken
	if firstFallbackLock then
		warn(
			"[SaveDataService] Session lock uses Studio-only memory fallback; saves will not persist after Studio closes"
		)
	end
	return lockHeld
end

local function tryAcquireLock(userId: number, slot: number): boolean
	sessionToken = newToken()
	local key = lockKey(userId, slot)
	if
		IS_STUDIO
		and SaveConfig.ALLOW_MEMORY_FALLBACK
		and (usingStudioMemoryLock or SlotStorageService.isUsingMemoryFallback())
	then
		return acquireStudioMemoryLock(key, userId)
	end
	if not lockStore then
		if IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK then
			return acquireStudioMemoryLock(key, userId)
		end
		lockHeld = false
		return false
	end
	local ok, result = withRetries("LockUpdate", function()
		return lockStore:UpdateAsync(key, function(current)
			local now = os.time()
			if typeof(current) == "table" and typeof(current.expiresAt) == "number" and current.expiresAt > now then
				return nil
			end
			return {
				token = sessionToken,
				userId = userId,
				expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
				serverJobId = game.JobId,
			}
		end)
	end)
	if ok and typeof(result) == "table" and result.token == sessionToken then
		lockHeld = true
		return true
	end
	-- Do not bypass a lock conflict, or a failed lock request, with a local lease.
	-- The title-menu index check already selects the Studio fallback when cloud
	-- storage is unavailable; getting here means the cloud lock must be honored.
	lockHeld = false
	return false
end

local function refreshLock(): boolean
	if not lockHeld or not ownerPlayer or not activeSlot then
		return false
	end
	if usingStudioMemoryLock and IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK then
		local key = lockKey(ownerPlayer.UserId, activeSlot)
		local refreshed, ok =
			SlotStorageCore.refreshLease(memoryLocks[key], sessionToken, os.time(), SaveConfig.LOCK_TTL_SECONDS)
		memoryLocks[key] = refreshed
		if not ok then
			lockHeld = false
		end
		return ok
	end
	if not lockStore then
		return cityStore == nil and SaveConfig.ALLOW_MEMORY_FALLBACK
	end
	local key = lockKey(ownerPlayer.UserId, activeSlot)
	local now = os.time()
	local didRefresh = false
	local ok, result = pcall(function()
		return lockStore:UpdateAsync(key, function(current)
			local refreshed, owned =
				SlotStorageCore.refreshLease(current, sessionToken, now, SaveConfig.LOCK_TTL_SECONDS)
			didRefresh = owned
			if not owned then
				return nil
			end
			return refreshed
		end)
	end)
	if
		not ok
		or not didRefresh
		or typeof(result) ~= "table"
		or result.token ~= sessionToken
		or result.expiresAt <= now
	then
		lockHeld = false
		return false
	end
	return true
end

local function releaseLock()
	if not lockHeld or not ownerPlayer then
		lockHeld = false
		return
	end
	local userId = ownerPlayer.UserId
	local slot = activeSlot
	if usingStudioMemoryLock and slot then
		local key = lockKey(userId, slot)
		memoryLocks[key] = SlotStorageCore.releaseLease(memoryLocks[key], sessionToken)
	elseif lockStore and slot then
		pcall(function()
			lockStore:UpdateAsync(lockKey(userId, slot), function(current)
				if typeof(current) ~= "table" or current.token ~= sessionToken then
					return nil
				end
				return SlotStorageCore.releaseLease(current, sessionToken)
			end)
		end)
	end
	lockHeld = false
	activeSlot = nil
end

local function freezeAfterLockLoss()
	lockHeld = false
	if sessionEnded then
		return
	end
	sessionEnded = true
	ready = true
	loading = false
	loadSucceeded = false
	lastSaveOk = false
	lastMessage = "City session lock lost — this city is read-only. Rejoin to continue."
	SimulationService.setSpeed(0)
	TrafficSimulationService.setPaused(true)
	EnvironmentService.setPaused(true)
	for _, remainingPlayer in Players:GetPlayers() do
		pcall(PlayableVehicleService.releasePlayer, remainingPlayer)
	end
	SimulationService.setWorldReady(false)
	broadcastStatus(nil)
end

function SaveDataService.saveNow(reason: string?, deadline: number?): boolean
	if not ownerPlayer or not loadSucceeded then
		lastMessage = "Cannot save: city not loaded for an owner"
		broadcastStatus(nil)
		return false
	end
	if not lockHeld then
		lastMessage = "Cannot save: session lock not held"
		broadcastStatus(nil)
		return false
	end
	if activeSlot == 1 and activeMigrationState == "copying" then
		lastMessage = "Finishing your city upgrade. Please retry shortly."
		broadcastStatus(nil)
		return false
	end
	if saving then
		return false
	end
	if not dirty and reason ~= "shutdown" and reason ~= "manual" then
		return true
	end

	saving = true
	lastMessage = "Saving…"
	broadcastStatus(nil)

	local writer = ownerPlayer
	local revision = editRevision
	local blob = captureBlob()
	local sizeWarning: string? = nil
	local encodeOk, encoded = pcall(function()
		return HttpService:JSONEncode(blob)
	end)
	if not encodeOk or typeof(encoded) ~= "string" then
		saving = false
		lastSaveOk = false
		lastMessage = "Save could not be serialized — last good save kept"
		warn("[SaveDataService] JSON serialization failed; DataStore not overwritten")
		broadcastStatus(nil)
		return false
	end
	local saveBytes = #encoded
	if saveBytes >= SaveConfig.SAVE_WARNING_BYTES then
		sizeWarning = string.format(
			"Save is large (%d%% of DataStore limit)",
			math.floor(saveBytes / SaveConfig.MAX_SAVE_BYTES * 100)
		)
		lastMessage = sizeWarning
		warn(
			string.format(
				"[SaveDataService] Save size %d bytes (%.1f%% of per-key limit)",
				saveBytes,
				saveBytes / SaveConfig.MAX_SAVE_BYTES * 100
			)
		)
	end
	if saveBytes >= SaveConfig.MAX_SAVE_BYTES then
		saving = false
		lastSaveOk = false
		lastMessage =
			string.format("Save too large (%d bytes); remove city items before saving. Last good save kept.", saveBytes)
		warn(
			string.format(
				"[SaveDataService] Refusing oversized %d-byte save (limit %d)",
				saveBytes,
				SaveConfig.MAX_SAVE_BYTES
			)
		)
		broadcastStatus(nil)
		return false
	end
	if deadline and os.clock() >= deadline then
		saving = false
		lastSaveOk = false
		return false
	end
	-- Verify lock still ours before write
	if not refreshLock() then
		saving = false
		lastSaveOk = false
		freezeAfterLockLoss()
		return false
	end

	if not activeSlot or not SlotStorageCore.canWrite(loadSucceeded, activeSlot, activeSlot) then
		saving = false
		lastSaveOk = false
		lastMessage = "Cannot save: no successfully loaded city slot"
		broadcastStatus(nil)
		return false
	end
	if writer ~= ownerPlayer then
		saving = false
		return false
	end
	local key = cityKey(writer.UserId, activeSlot)
	local ok = setAsync(key, blob, deadline)
	if ok then
		dirty = editRevision ~= revision
		lastSaveOk = true
		lastSaveAt = os.time()
		playtimeSeconds = blob.playtimeSeconds
		sessionStartedAt = os.time()
		slotSummaryDirty = not writeSlotSummary(blob)
		lastMessage = if slotSummaryDirty
			then "City saved; its slot summary will retry updating"
			else sizeWarning or "Saved"
		if slotSummaryDirty then
			warn("[SaveDataService] City save succeeded, but slot index summary update failed")
		end
		Log.debug(string.format("[SaveDataService] Saved city for %s (%s)", writer.Name, reason or "auto"))
	else
		lastSaveOk = false
		lastMessage = "Save failed — last good save kept"
		warn("[SaveDataService] Save failed; DataStore not overwritten with empty data")
	end
	saving = false
	broadcastStatus(nil)
	return ok
end

local function startBackgroundLoops()
	if autosaveThread then
		return
	end
	autosaveThread = task.spawn(function()
		while ownerPlayer do
			task.wait(SaveConfig.AUTOSAVE_INTERVAL)
			if ownerPlayer and dirty and ready and loadSucceeded then
				SaveDataService.saveNow("autosave")
			elseif ownerPlayer and slotSummaryDirty and ready and loadSucceeded then
				slotSummaryDirty = not writeSlotSummary(captureBlob())
			end
		end
		autosaveThread = nil
	end)
	task.spawn(function()
		while ownerPlayer and lockHeld do
			task.wait(SaveConfig.LOCK_HEARTBEAT)
			if not refreshLock() then
				freezeAfterLockLoss()
				break
			end
		end
	end)
end

local function finishReadySession(
	player: Player,
	blob: Types.SaveBlobV1,
	isNewCity: boolean,
	message: string,
	allowSave: boolean?
)
	activeMigrationMarker = if typeof(blob.migration) == "table" then table.clone(blob.migration) else nil
	sessionStartedAt = os.time()
	loading = false
	ready = true
	-- allowSave == false means playable but never write over DataStore
	loadSucceeded = if allowSave == false then false else true
	dirty = isNewCity and loadSucceeded
	lastMessage = message
	SimulationService.setSpeed(if blob.meta.simSpeed > 0 then blob.meta.simSpeed else 1)
	TrafficSimulationService.setPaused(false)
	SimulationService.setWorldReady(true)
	SimulationService.forceBroadcast()
	startBackgroundLoops()
	broadcastStatus(nil)
	EconomyService.notify(player, message .. ": " .. cityName, if loadSucceeded then "success" else "warning")
	if progressionModule then
		progressionModule.onCityReady()
	end
end

local function claimLobbyHost(player: Player): boolean
	if lobbyPlayer then
		return lobbyPlayer == player
	end
	if
		ReleaseConfig.ENABLE_PUBLIC_LOBBY
		and not IS_STUDIO
		and game.PrivateServerId ~= ""
		and game.PrivateServerOwnerId == 0
	then
		if not arrivalHostId then
			arrivalHostId = LobbyQueue.getArrivalHost(player:GetJoinData(), game.GameId, game.PlaceId)
			if arrivalHostId then
				arrivalHostDeadline = os.clock() + LobbyQueue.HOST_ARRIVAL_TIMEOUT
			end
		end
		if not LobbyQueue.canClaimCitySlot(player.UserId, arrivalHostId, arrivalHostDeadline, os.clock()) then
			return false
		end
	end
	lobbyPlayer = player
	return true
end

--- Studio / recovery: start a blank playable city so the loading overlay never sticks forever.
function SaveDataService.beginSession(player: Player, requestedSlot: number?, action: string?): (boolean, string)
	if not initialized or player.Parent ~= Players then
		return false, "Save system is still starting"
	end
	if sessionEnded then
		broadcastStatus(player)
		EconomyService.notify(player, lastMessage or "This city session has ended.", "warning")
		return false, lastMessage or "This city session has ended"
	end
	if loadingPlayer == player then
		return false, "City selection is already loading"
	end
	if lobbyPlayer == player and activeSlot ~= nil and not ownerPlayer then
		return false, lastMessage or "Return to the title menu and retry"
	end
	if ownerPlayer then
		-- Guest join — notify status only
		broadcastStatus(player)
		EconomyService.notify(player, "Joined " .. cityName .. " (host: " .. ownerPlayer.Name .. ")", "info")
		return true, "Joined the host city"
	end
	if not claimLobbyHost(player) then
		return false, "Waiting for the host to choose a city"
	end
	if not requestedSlot or (action ~= "Load" and action ~= "New") then
		return false, "Choose a city slot"
	end
	if requestedSlot < 1 or requestedSlot > SlotStorageCore.SLOT_COUNT or requestedSlot % 1 ~= 0 then
		return false, "Choose one of the available city slots"
	end
	if action ~= "New" and action ~= "Load" then
		return false, "Choose New City or Load"
	end
	local actionIndex, actionIndexError = SlotStorageService.getIndex(player)
	if not actionIndex then
		return false, actionIndexError or "Could not verify your city slots. Please retry."
	end
	local summary = actionIndex.slots[requestedSlot]
	if summary.migrationState == "copying" then
		return false, "Finishing your city upgrade. Please retry shortly."
	end
	if summary.migrationState == "conflict" then
		return false, "This city needs review before it can be opened. Its saved data was left unchanged."
	end
	local summaryOccupied = summary.occupied
	local slotProbe: any = nil
	if
		cityStore
		and not SlotStorageService.isUsingMemoryFallback()
		and (action == "New" or action == "Load" and not summaryOccupied)
	then
		local probeOk, probeValue = pcall(function()
			return cityStore:GetAsync(cityKey(player.UserId, requestedSlot), freshRead)
		end)
		if not probeOk then
			return false, "Could not verify that city slot. Please retry."
		end
		slotProbe = probeValue
	end
	local verifiedDeleteTombstone: any = nil
	if slotProbe ~= nil and SlotDeletionCore.isTombstone(slotProbe, player.UserId, requestedSlot) then
		local backupOk, backup = pcall(function()
			return cityStore:GetAsync(slotProbe.backupKey, freshRead)
		end)
		if
			not backupOk
			or not SlotDataIntegrity.matches(backup, {
				byteSize = slotProbe.byteSize,
				checksum = slotProbe.checksum,
			})
		then
			return false, "That deleted city is waiting for recovery. No data was changed."
		end
		local validatedBackup, backupIssues = SaveValidator.validate(backup, player.UserId)
		if not validatedBackup or #backupIssues > 0 then
			return false, "That deleted city could not be verified for recovery. No data was changed."
		end
		verifiedDeleteTombstone = slotProbe
		slotProbe = nil
	end
	if slotProbe ~= nil and not summaryOccupied then
		local probeBlob, probeIssues = SaveValidator.validate(slotProbe, player.UserId)
		if not probeBlob or #probeIssues > 0 then
			return false, "That city needs recovery before it can be loaded. No data was changed."
		end
		local probePopulation = 0
		for _, building in probeBlob.buildings do
			probePopulation += building.occupied
		end
		local probeName = TextFilteringService.filterPublicName(player, probeBlob.cityName, 32)
		local repaired = SlotStorageService.writeSummary(player, {
			slot = requestedSlot,
			occupied = true,
			name = probeName or ("City Slot " .. tostring(requestedSlot)),
			population = probePopulation,
			lastSavedAt = probeBlob.savedAt,
			schemaVersion = probeBlob.schemaVersion,
			gameVersion = probeBlob.meta.gameVersion,
			migrationState = nil,
		})
		if not repaired then
			return false, "The city exists, but its slot summary could not be repaired. Please retry."
		end
		return false, "The slot summary was repaired. Refresh the city list and try again."
	end
	if not summaryOccupied and action == "Load" then
		return false, "That slot is empty. Choose New City instead."
	end
	if action == "New" and (summaryOccupied or (slotProbe ~= nil and verifiedDeleteTombstone == nil)) then
		return false, "That slot is occupied. Load it or move it to recovery first."
	end
	if player.Parent ~= Players or lobbyPlayer ~= player or ownerPlayer or loading or sessionEnded then
		return false, "City selection was interrupted. Refresh your city list and try again."
	end
	activeSlot = requestedSlot
	activeMigrationState = nil
	activeMigrationMarker = nil
	activeMigrationCleanup = nil

	loading = true
	loadingPlayer = player
	guestBuildAllowed = false
	ready = false
	loadSucceeded = false
	SimulationService.setWorldReady(false)
	SimulationService.setSpeed(0)
	TrafficSimulationService.setPaused(true)
	lastMessage = if action == "New" then "Creating city…" else "Loading city…"
	ownerPlayer = player
	EconomyService.setOwnerPlayer(player)
	broadcastStatus(nil)

	if not tryAcquireLock(player.UserId, requestedSlot) then
		lastMessage = "This city is open in another server. Close that session or try again later."
		loading = false
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		broadcastStatus(player)
		EconomyService.notify(player, lastMessage, "error")
		loadingPlayer = nil
		activeSlot = nil
		lobbyPlayer = nil
		return false, lastMessage
	end
	local verifiedIndex, verifiedIndexError = SlotStorageService.getIndex(player)
	if not verifiedIndex then
		lastMessage = verifiedIndexError or "Could not verify the city slot. Nothing was changed."
		loading = false
		releaseLock()
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		broadcastStatus(player)
		loadingPlayer = nil
		activeSlot = nil
		lobbyPlayer = nil
		return false, lastMessage
	end
	local verifiedSummary = verifiedIndex.slots[requestedSlot]
	activeMigrationState = verifiedSummary.migrationState
	if activeMigrationState == "complete" and verifiedSummary.stagingKey then
		activeMigrationCleanup = {
			copyId = verifiedSummary.copyId,
			copyChecksum = verifiedSummary.copyChecksum,
			copySizeBytes = verifiedSummary.copySizeBytes,
			sourceSchemaVersion = verifiedSummary.sourceSchemaVersion,
			stagingKey = verifiedSummary.stagingKey,
			retained = verifiedSummary.retained,
		}
	end
	if (action == "New" and verifiedSummary.occupied) or (action == "Load" and not verifiedSummary.occupied) then
		lastMessage = if action == "New"
			then "That slot became occupied. Refresh and choose Load or Delete."
			else "That slot became empty. Refresh and choose New City."
		loading = false
		releaseLock()
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		broadcastStatus(player)
		loadingPlayer = nil
		activeSlot = nil
		lobbyPlayer = nil
		return false, lastMessage
	end
	local key = cityKey(player.UserId, requestedSlot)
	local precreatedNewBlob: Types.SaveBlobV1? = nil
	if action == "New" and verifiedDeleteTombstone then
		local candidateBlob = SaveValidator.createEmpty(player.UserId, "New City")
		local candidateFingerprint = SlotDataIntegrity.fingerprint(candidateBlob)
		local transform = SlotDeletionCore.replaceTombstoneTransform(
			player.UserId,
			requestedSlot,
			verifiedDeleteTombstone,
			candidateBlob
		)
		local replaceOk, replacedValue = pcall(function()
			return cityStore:UpdateAsync(key, transform)
		end)
		local verifyOk, afterReplace = pcall(function()
			return cityStore:GetAsync(key, freshRead)
		end)
		if
			not replaceOk
			or not verifyOk
			or not SlotDataIntegrity.matches(replacedValue, candidateFingerprint)
			or not SlotDataIntegrity.matches(afterReplace, candidateFingerprint)
		then
			lastMessage = "The deleted slot changed during recovery. No new city was created."
			loading = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			broadcastStatus(player)
			loadingPlayer = nil
			activeSlot = nil
			lobbyPlayer = nil
			return false, lastMessage
		end
		precreatedNewBlob = candidateBlob
	end

	local blob: Types.SaveBlobV1
	local isNewCity = false
	if precreatedNewBlob then
		if player.Parent ~= Players or ownerPlayer ~= player then
			loading = false
			loadSucceeded = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			activeSlot = nil
			lobbyPlayer = nil
			loadingPlayer = nil
			return false, "City selection was cancelled"
		end
		blob = precreatedNewBlob
		isNewCity = true
		lastMessage = "New city created"
	else
		local ok, raw = getAsync(key)
		if player.Parent ~= Players or ownerPlayer ~= player then
			loading = false
			loadSucceeded = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			activeSlot = nil
			lobbyPlayer = nil
			loadingPlayer = nil
			return false, "City selection was cancelled"
		end
		if not ok then
			warn("[SaveDataService] Slot read failed; no city was started")
			loading = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			lastMessage = "City could not be loaded — nothing was written. Retry or return to the menu."
			broadcastStatus(nil)
			EconomyService.notify(player, lastMessage, "error")
			loadingPlayer = nil
			activeSlot = nil
			lobbyPlayer = nil
			return false, lastMessage
		end
		if action == "New" and raw ~= nil then
			loading = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			lastMessage = "That slot became occupied. Refresh and choose Load or Delete."
			broadcastStatus(player)
			loadingPlayer = nil
			activeSlot = nil
			lobbyPlayer = nil
			return false, lastMessage
		elseif action == "Load" and (raw == nil or SlotDeletionCore.isTombstone(raw, player.UserId, requestedSlot)) then
			loading = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			lastMessage = "That slot became empty. Refresh and choose New City."
			broadcastStatus(player)
			loadingPlayer = nil
			activeSlot = nil
			lobbyPlayer = nil
			return false, lastMessage
		end
		if raw == nil then
			blob = SaveValidator.createEmpty(player.UserId, "New City")
			isNewCity = true
			lastMessage = "New city created"
		else
			local validated, issues = SaveValidator.validate(raw, player.UserId)
			if not validated then
				warn("[SaveDataService] Validation failed:", table.concat(issues, "; "))
				loading = false
				releaseLock()
				ownerPlayer = nil
				EconomyService.setOwnerPlayer(nil)
				lastMessage = "City data could not be read — nothing was written. Retry or return to the menu."
				broadcastStatus(nil)
				EconomyService.notify(player, lastMessage, "error")
				loadingPlayer = nil
				activeSlot = nil
				lobbyPlayer = nil
				return false, lastMessage
			end
			if #issues > 0 then
				warn("[SaveDataService] Validation notes:", table.concat(issues, "; "))
			end
			blob = validated
			if not SaveValidator.canLoadLargeBuildings(blob.buildings, ReleaseConfig.ENABLE_LARGE_BUILDINGS) then
				loading = false
				loadSucceeded = false
				releaseLock()
				ownerPlayer = nil
				EconomyService.setOwnerPlayer(nil)
				lastMessage =
					"This city has a large office tower, but large buildings are disabled in this version. No data was changed."
				broadcastStatus(nil)
				EconomyService.notify(player, lastMessage, "error")
				loadingPlayer = nil
				activeSlot = nil
				lobbyPlayer = nil
				return false, lastMessage
			end
			if not SaveValidator.canLoadRail(blob.rail, ReleaseConfig.ENABLE_TRAINS) then
				loading = false
				loadSucceeded = false
				releaseLock()
				ownerPlayer = nil
				EconomyService.setOwnerPlayer(nil)
				lastMessage =
					"This city has rail tracks or stations, but trains are disabled in this version. No data was changed."
				broadcastStatus(nil)
				EconomyService.notify(player, lastMessage, "error")
				loadingPlayer = nil
				activeSlot = nil
				lobbyPlayer = nil
				return false, lastMessage
			end
			filterStoredNames(blob, player)
			lastMessage = "City loaded"
		end
	end

	-- Apply to world (clear first only after successful validate)
	clearWorld()
	local applyOk, applyErr = pcall(function()
		applyBlob(blob)
	end)
	if not applyOk then
		warn("[SaveDataService] Apply failed:", applyErr)
		loading = false
		loadSucceeded = false
		releaseLock()
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		lastMessage = "City restore failed — saved data was not overwritten. Retry or return to the menu."
		broadcastStatus(nil)
		EconomyService.notify(player, lastMessage, "error")
		loadingPlayer = nil
		activeSlot = nil
		lobbyPlayer = nil
		return false, lastMessage
	end

	if player.Parent == Players and ownerPlayer == player then
		finishReadySession(player, blob, isNewCity, lastMessage)
	end
	loadingPlayer = nil
	return true, lastMessage
end

function SaveDataService.endSession(player: Player)
	if player ~= ownerPlayer then
		return
	end
	if loadingPlayer == player then
		loadingPlayer = nil
		loading = false
		ready = false
		loadSucceeded = false
		releaseLock()
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		SimulationService.setWorldReady(false)
		lobbyPlayer = nil
		local remainingPlayers = Players:GetPlayers()
		for _, nextPlayer in remainingPlayers do
			task.defer(function()
				SaveDataService.beginSession(nextPlayer)
			end)
			break
		end
		return
	end
	local finalSaveOk = if loadSucceeded then SaveDataService.saveNow("leave") else false
	if finalSaveOk or not loadSucceeded then
		releaseLock()
	else
		-- Keep the lease until its normal expiry so another server cannot load a stale
		-- city while the guests in this frozen session still see the unsaved world.
		lockHeld = false
	end
	ownerPlayer = nil
	EconomyService.setOwnerPlayer(nil)
	ready = true
	loading = false
	loadSucceeded = false
	sessionEnded = true
	guestBuildAllowed = false
	SimulationService.setSpeed(0)
	TrafficSimulationService.setPaused(true)
	EnvironmentService.setPaused(true)
	for _, remainingPlayer in Players:GetPlayers() do
		pcall(PlayableVehicleService.releasePlayer, remainingPlayer)
	end
	SimulationService.setWorldReady(false)
	lastMessage = if finalSaveOk
		then "Host left — city saved and this session has ended."
		else "Host left — session ended; the last successful save was preserved."
	for _, guest in Players:GetPlayers() do
		if guest ~= player then
			guest:SetAttribute("CityFinalSaveSucceeded", finalSaveOk)
		end
	end
	broadcastStatus(nil)
end

function SaveDataService.isSessionEnded(): boolean
	return sessionEnded
end

function SaveDataService.isLobbyHost(player: Player): boolean
	return lobbyPlayer == player and ownerPlayer == nil
end

function SaveDataService.getSlotIndexFor(player: Player): any
	if ownerPlayer and ownerPlayer ~= player then
		return { ok = true, isGuest = true, waitingForHost = false }
	end
	if not claimLobbyHost(player) then
		return { ok = true, isGuest = true, waitingForHost = true }
	end
	if sessionEnded then
		return {
			ok = false,
			message = lastMessage or "The host ended this city session. Rejoin a server to start a new city.",
		}
	end
	if lobbyPlayer == player and activeSlot == nil then
		lastMessage = "Choose a city slot"
	end
	local migrationState, migrationError = LegacyMigrationService.migratePlayer(player)
	if migrationState == "conflict" then
		local conflictIndex = SlotStorageService.getIndex(player)
		if conflictIndex then
			return {
				ok = true,
				isHost = true,
				migrationConflict = true,
				message = migrationError or "Your legacy city and slot 1 both contain data. Neither was replaced.",
				title = "City Foundry",
				slots = conflictIndex.slots,
			}
		end
	end
	if migrationState == "retry" or migrationState == "invalid" then
		return { ok = false, message = migrationError or "Finishing your city upgrade. Please retry shortly." }
	end
	local index, indexError = SlotStorageService.getIndex(player)
	if not index then
		return { ok = false, message = indexError or "Could not load your city slots. Please retry." }
	end
	if migrationState == "complete" and index.slots[1].occupied and index.slots[1].migrationState ~= "complete" then
		return { ok = false, message = "Finishing your city upgrade. Please retry shortly." }
	end
	return {
		ok = true,
		isHost = true,
		title = "City Foundry",
		slots = index.slots,
		temporaryStorage = SlotStorageService.isUsingMemoryFallback(),
	}
end

function SaveDataService.selectCitySlot(player: Player, slot: number, action: string): (boolean, string)
	if ownerPlayer then
		return false, "This server already has an active city. You will join as a guest."
	end
	if lobbyPlayer and lobbyPlayer ~= player then
		return false, "Only the lobby host can choose a city slot"
	end
	if typeof(slot) ~= "number" or typeof(action) ~= "string" then
		return false, "Invalid city selection"
	end
	return SaveDataService.beginSession(player, slot, action)
end

function SaveDataService.deleteCitySlot(player: Player, slot: number, typedName: string): any
	if ownerPlayer or lobbyPlayer ~= player then
		return { ok = false, message = "Return to the title screen before deleting a city" }
	end
	if
		typeof(slot) ~= "number"
		or slot % 1 ~= 0
		or slot < 1
		or slot > SlotStorageCore.SLOT_COUNT
		or typeof(typedName) ~= "string"
		or #typedName > 80
	then
		return { ok = false, message = "Invalid delete request" }
	end
	local index, indexError = SlotStorageService.getIndex(player)
	local summary = if index then index.slots[slot] else nil
	if not summary or not summary.occupied or typeof(summary.name) ~= "string" then
		return { ok = false, message = indexError or "That city slot is empty" }
	end
	local filteredConfirmation = TextFilteringService.filterPublicName(player, typedName, 32)
	if filteredConfirmation ~= summary.name then
		return { ok = false, message = "The confirmation must match the city name" }
	end
	if not cityStore then
		return { ok = false, message = "Cloud storage is unavailable; the city was not deleted" }
	end
	if ownerPlayer == player and activeSlot == slot then
		return { ok = false, message = "This city is active in your current session. Leave it before deleting." }
	end
	local lockToken, lockError = SlotStorageService.acquire(player.UserId, slot)
	if not lockToken then
		return { ok = false, message = lockError or "That city is open in another server" }
	end
	local key = cityKey(player.UserId, slot)
	local backupCounter = 0
	local adapter: SlotDeletionCore.Adapter = {
		leaseValid = function()
			return SlotStorageService.refresh(player.UserId, slot, lockToken)
		end,
		readSlot = function()
			local ok, value = pcall(function()
				return cityStore:GetAsync(key, freshRead)
			end)
			return ok, value
		end,
		createAndVerifyBackup = function(value, fingerprint, attempt)
			local now = os.time()
			local tokenChecksum = SlotDataIntegrity.checksum(lockToken)
			local keyOk, backupKey = pcall(
				SlotDeletionCore.backupKey,
				player.UserId,
				slot,
				now,
				attempt + backupCounter,
				fingerprint.checksum,
				tokenChecksum
			)
			backupCounter += 1
			if not keyOk or typeof(backupKey) ~= "string" or #backupKey > 50 then
				return nil, "A recovery copy key could not be created safely."
			end
			local writeOk, stored = pcall(function()
				return cityStore:UpdateAsync(backupKey, function(existing)
					if existing ~= nil then
						return nil
					end
					return value
				end)
			end)
			if not writeOk or not SlotDataIntegrity.matches(stored, fingerprint) then
				return nil, "A unique recovery copy could not be created."
			end
			local verifyOk, backup = pcall(function()
				return cityStore:GetAsync(backupKey, freshRead)
			end)
			if not verifyOk or not SlotDataIntegrity.matches(backup, fingerprint) then
				return nil, "The recovery copy did not verify; the city was not deleted."
			end
			return backupKey
		end,
		readBackup = function(backupKey)
			local ok, value = pcall(function()
				return cityStore:GetAsync(backupKey, freshRead)
			end)
			return ok, value
		end,
		fingerprint = SlotDataIntegrity.fingerprint,
		matches = SlotDataIntegrity.matches,
		replaceWithTombstoneIfMatches = function(fingerprint, tombstone)
			local ok, result = pcall(function()
				return cityStore:UpdateAsync(key, function(current)
					if not SlotDataIntegrity.matches(current, fingerprint) then
						return nil
					end
					return tombstone
				end)
			end)
			return ok and SlotDeletionCore.isTombstone(result, player.UserId, slot)
		end,
		writeEmptySummary = function(preserveMigrationTombstone)
			local currentIndex = SlotStorageService.getIndex(player)
			local currentSummary = if currentIndex then currentIndex.slots[slot] else nil
			if not currentSummary then
				return false
			end
			local preserve = preserveMigrationTombstone and slot == 1 and currentSummary.migrationState == "complete"
			if not currentSummary.occupied then
				return not preserve or currentSummary.migrationState == "complete"
			end
			return SlotStorageService.writeSummary(player, {
				slot = slot,
				occupied = false,
				migrationState = if preserve then "complete" else nil,
				copyId = if preserve then currentSummary.copyId else nil,
				copyChecksum = if preserve then currentSummary.copyChecksum else nil,
				copySizeBytes = if preserve then currentSummary.copySizeBytes else nil,
				sourceSchemaVersion = if preserve then currentSummary.sourceSchemaVersion else nil,
				stagingKey = if preserve then currentSummary.stagingKey else nil,
				retained = if preserve then currentSummary.retained else nil,
			})
		end,
		validateCity = function(value)
			if typeof(value) ~= "table" or value._slotDeleteTombstone ~= nil then
				return false
			end
			local ok, cloned = pcall(function()
				return HttpService:JSONDecode(HttpService:JSONEncode(value))
			end)
			if not ok then
				return false
			end
			local validated, issues = SaveValidator.validate(cloned, player.UserId)
			return validated ~= nil and #issues == 0
		end,
		getCityMetadata = function(value)
			return {
				appVersion = if typeof(value.meta) == "table" and typeof(value.meta.gameVersion) == "string"
					then value.meta.gameVersion
					else "unknown",
				schemaVersion = if typeof(value.schemaVersion) == "number"
					then value.schemaVersion
					else SaveConfig.SCHEMA_VERSION,
			}
		end,
		now = os.time,
	}
	local deleteOk, deleteMessage = SlotDeletionCore.delete(player.UserId, slot, adapter)
	if SlotStorageService.refresh(player.UserId, slot, lockToken) then
		SlotStorageService.release(player.UserId, slot, lockToken)
	end
	return { ok = deleteOk, message = deleteMessage }
end
function SaveDataService.getStatusFor(player: Player): Types.SaveStatusSnapshot & { ownerUserId: number? }
	return {
		ready = ready,
		loading = loading,
		saving = saving,
		dirty = dirty,
		lastSaveOk = lastSaveOk,
		lastSaveAt = lastSaveAt,
		message = lastMessage,
		cityName = cityName,
		ownerUserId = if ownerPlayer then ownerPlayer.UserId elseif lobbyPlayer then lobbyPlayer.UserId else nil,
		isOwner = ownerPlayer == player,
		isLobbyHost = lobbyPlayer == player and ownerPlayer == nil,
		guestBuildAllowed = guestBuildAllowed,
		schemaVersion = SaveConfig.SCHEMA_VERSION,
		tutorialStep = tutorialStep,
		tutorialComplete = tutorialComplete or tutorialSkipped,
		settings = if ownerPlayer == player then table.clone(playerSettings) else nil,
	}
end

function SaveDataService.init(remoteMap: any, progression: any?)
	remotes = remoteMap
	progressionModule = progression
	if initialized then
		return
	end
	initialized = true

	-- Attach lifecycle listeners before any DataStore calls or yielding work.
	-- A player can join during server bootstrap, before this service is initialized.
	Players.PlayerAdded:Connect(function(player)
		task.defer(function()
			SaveDataService.beginSession(player)
		end)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if ownerPlayer == player then
			SaveDataService.endSession(player)
		elseif lobbyPlayer == player then
			lobbyPlayer = nil
			if player.UserId == arrivalHostId then
				arrivalHostDeadline = 0
			end
			sessionEnded = false
			for _, nextPlayer in Players:GetPlayers() do
				if nextPlayer ~= player then
					lobbyPlayer = nextPlayer
					break
				end
			end
		end
	end)

	local dsOk = false
	local store: any = nil
	for attempt = 1, 3 do
		dsOk, store = pcall(function()
			return DataStoreService:GetDataStore(SaveConfig.DATASTORE_NAME)
		end)
		if dsOk then
			break
		end
		if attempt < 3 then
			task.wait(0.5)
		end
	end
	if dsOk then
		cityStore = store
	else
		warn("[SaveDataService] City DataStore unavailable:", store)
		if IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK then
			Log.debug("[SaveDataService] Using Studio in-memory fallback (enable API Services for real saves)")
		else
			cityStore = nil
			lastMessage = "Save service unavailable — changes may not persist right now."
			broadcastStatus(nil)
		end
	end

	local lockOk, lstore = pcall(function()
		return DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)
	end)
	if lockOk then
		lockStore = lstore
	end

	game:BindToClose(function()
		local function notifyAll(msg: string, level: string)
			lastMessage = msg
			broadcastStatus(nil)
			for _, connected in Players:GetPlayers() do
				pcall(EconomyService.notify, connected, msg, level)
			end
		end

		if ownerPlayer and loadSucceeded then
			notifyAll("Server updating — saving your city…", "warning")
		end
		local deadline = os.clock() + SaveConfig.BIND_TO_CLOSE_BUDGET
		while os.clock() < deadline and saving do
			task.wait(0.1)
		end
		if saving or os.clock() >= deadline then
			if ownerPlayer and loadSucceeded then
				notifyAll("Server updating — your last saved city was preserved.", "warning")
			end
			return
		end
		if ownerPlayer and loadSucceeded then
			local writeDeadline = os.clock() + 14
			local saved = SaveDataService.saveNow("shutdown", writeDeadline)
			if not saved then
				notifyAll("Server updating — your last saved city was preserved.", "warning")
				return
			end
			notifyAll("Server updating, your city is saved.", "success")
		end
		releaseLock()
	end)

	-- Process anyone who joined before the listener was connected. The session
	-- guard prevents a duplicate deferred PlayerAdded callback from loading twice.
	for _, p in Players:GetPlayers() do
		task.defer(function()
			SaveDataService.beginSession(p)
		end)
	end

	Log.debug("[SaveDataService] Ready (schema v" .. SaveConfig.SCHEMA_VERSION .. ")")
end

return SaveDataService
