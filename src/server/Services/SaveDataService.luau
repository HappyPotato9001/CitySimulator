--!strict
--[[
	Phase 5: DataStore persistence, session lock, autosave, world restore.

	Ownership model:
	- One shared Workspace city per server.
	- First joining player becomes session owner; their UserId keys the save.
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
local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local SaveValidator = require(ReplicatedStorage.Shared.SaveValidator)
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
local TradeService = require(script.Parent.TradeService)
local TourismService = require(script.Parent.TourismService)
local EconomicPolicyService = require(script.Parent.EconomicPolicyService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local StreetFurnitureService = require(script.Parent.StreetFurnitureService)
local MegaProjectService = require(script.Parent.MegaProjectService)
local LandscapingService = require(script.Parent.LandscapingService)
local ConstructionHistoryService = require(script.Parent.ConstructionHistoryService)
local PlayableVehicleService = require(script.Parent.PlayableVehicleService)

local SaveDataService = {}

local remotes: any = nil
local cityStore: DataStore? = nil
local lockStore: DataStore? = nil
local memoryFallback: { [string]: any } = {} -- Studio without API Services

local ownerPlayer: Player? = nil
local sessionToken: string = ""
local lockHeld = false
local dirty = false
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
local tutorialStep = 0
local tutorialComplete = false
local tutorialSkipped = false
local playerSettings: Types.PlayerSettings = SaveValidator.createEmpty(1).progression.settings :: Types.PlayerSettings
local autosaveThread: thread? = nil
local lockThread: thread? = nil
local progressionModule: any = nil
local initialized = false
local loadingPlayer: Player? = nil
local sessionEnded = false
local guestBuildAllowed = false

local function storeKey(userId: number): string
	return SaveConfig.KEY_PREFIX .. tostring(userId)
end

local function newToken(): string
	return string.format("%d_%d_%d", os.time(), math.random(1000, 9999), tick() * 1000)
end

local function jitterDelay(attempt: number): number
	local base = SaveConfig.RETRY_BASE_DELAY * (2 ^ (attempt - 1))
	local capped = math.min(base, SaveConfig.RETRY_MAX_DELAY)
	return capped * (0.75 + math.random() * 0.5)
end

local function withRetries(label: string, fn: () -> any): (boolean, any)
	local lastErr = nil
	for attempt = 1, SaveConfig.MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		warn(string.format("[SaveDataService] %s attempt %d failed: %s", label, attempt, tostring(result)))
		if attempt < SaveConfig.MAX_RETRIES then
			task.wait(jitterDelay(attempt))
		end
	end
	return false, lastErr
end

local function getAsync(key: string): (boolean, any)
	if cityStore then
		local ok, result = withRetries("GetAsync", function()
			return cityStore:GetAsync(key)
		end)
		if ok then
			return true, result
		end
		-- Studio: DataStore often errors when place isn't published / API flaky
		if IS_STUDIO and SaveConfig.ALLOW_MEMORY_FALLBACK then
			warn("[SaveDataService] DataStore GetAsync failed in Studio — using memory fallback")
			return true, memoryFallback[key]
		end
		return false, result
	end
	if SaveConfig.ALLOW_MEMORY_FALLBACK then
		return true, memoryFallback[key]
	end
	return false, "No DataStore"
end

local function setAsync(key: string, value: any): boolean
	if cityStore then
		local ok = withRetries("SetAsync", function()
			cityStore:SetAsync(key, value)
			return true
		end)
		return ok
	end
	if SaveConfig.ALLOW_MEMORY_FALLBACK then
		memoryFallback[key] = value
		return true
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

function SaveDataService.markDirty(reason: string?)
	if not ready or not loadSucceeded then
		return
	end
	dirty = true
	if reason and SaveConfig then
		-- rate-limit noise
	end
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

function SaveDataService.setTutorialStep(step: number)
	tutorialStep = math.max(0, math.floor(step))
	SaveDataService.markDirty("tutorial")
end

function SaveDataService.setTutorialComplete(skipped: boolean?)
	tutorialComplete = true
	if skipped then
		tutorialSkipped = true
	end
	SaveDataService.markDirty("tutorial_done")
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
	SaveDataService.markDirty("settings")
	broadcastStatus(nil)
end

function SaveDataService.setCityName(name: string)
	local nameLength = if typeof(name) == "string" then utf8.len(name) else nil
	if typeof(name) == "string" and nameLength and nameLength >= 1 and nameLength <= 40 then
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

local function captureBlob(): Types.SaveBlobV1
	local stopC, routeC = TransitService.getCounters()
	local util = UtilityService.exportState()
	local transit = TransitService.exportState()
	local now = os.time()
	local play = playtimeSeconds + math.max(0, now - sessionStartedAt)
	return {
		schemaVersion = SaveConfig.SCHEMA_VERSION,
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
		economy = {
			money = EconomyService.getMoney(),
			taxRates = EconomyService.getTaxRates(),
		},
		progression = {
			unlockedMilestones = table.clone(unlockedMilestones),
			tutorialStep = tutorialStep,
			tutorialComplete = tutorialComplete,
			tutorialSkipped = tutorialSkipped,
			settings = table.clone(playerSettings),
			claimedGoals = table.clone(claimedGoals),
		},
		roads = RoadService.exportRoads(),
		zones = ZoningService.exportZones(),
		utilities = util,
		buildings = BuildingService.exportBuildings(),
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
		tradeState = TradeService.exportState(),
		attractions = TourismService.exportState(),
		attractionNextId = TourismService.getNextId(),
		environment = EnvironmentService.exportState(),
		megaProjects = MegaProjectService.exportState(),
		megaNextId = MegaProjectService.getNextId(),
		landscaping = LandscapingService.exportState(),
	}
end

local function clearWorld()
	TrafficSimulationService.shutdown()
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
	ConstructionHistoryService.clear()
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
	tutorialStep = blob.progression.tutorialStep
	tutorialComplete = blob.progression.tutorialComplete
	tutorialSkipped = blob.progression.tutorialSkipped
	if blob.progression.settings then
		playerSettings = table.clone(blob.progression.settings)
		SaveDataService.setSettings(playerSettings)
	end

	EconomyService.setMoney(blob.economy.money, "restore")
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
		BuildingService.restoreBuilding(b)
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
	EnvironmentService.restoreState(blob.environment)
	MegaProjectService.restoreState(blob.megaProjects, blob.megaNextId)
	LandscapingService.restoreState(blob.landscaping)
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

local function tryAcquireLock(userId: number): boolean
	sessionToken = newToken()
	if not lockStore then
		-- Process-local memory saves do not need a cross-server lock. Never write
		-- to a cloud city store without the separate lock store available.
		lockHeld = cityStore == nil and SaveConfig.ALLOW_MEMORY_FALLBACK
		return lockHeld
	end
	local key = storeKey(userId)
	local ok, result = withRetries("LockUpdate", function()
		return lockStore:UpdateAsync(key, function(current)
			local now = os.time()
			if typeof(current) == "table" then
				local expires = current.expiresAt
				local token = current.token
				if typeof(expires) == "number" and expires > now and token ~= sessionToken then
					return nil -- conflict: keep existing
				end
			end
			return {
				token = sessionToken,
				userId = userId,
				expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
				serverJobId = game.JobId,
			}
		end)
	end)
	if ok and result ~= nil then
		lockHeld = true
		return true
	end
	-- Studio: never block play on lock store failures
	if IS_STUDIO then
		warn("[SaveDataService] Lock unavailable in Studio — continuing without cloud lock")
		lockHeld = true
		return true
	end
	lockHeld = false
	return false
end

local function refreshLock(): boolean
	if not lockHeld or not ownerPlayer then
		return false
	end
	if not lockStore then
		return cityStore == nil and SaveConfig.ALLOW_MEMORY_FALLBACK
	end
	local key = storeKey(ownerPlayer.UserId)
	local ok, result = pcall(function()
		return lockStore:UpdateAsync(key, function(current)
			if typeof(current) == "table" and current.token == sessionToken then
				current.expiresAt = os.time() + SaveConfig.LOCK_TTL_SECONDS
				return current
			end
			return nil
		end)
	end)
	if not ok or typeof(result) ~= "table" or result.token ~= sessionToken then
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
	if lockStore then
		pcall(function()
			lockStore:UpdateAsync(storeKey(userId), function(current)
				if typeof(current) == "table" and current.token == sessionToken then
					return nil
				end
				return current
			end)
		end)
	end
	lockHeld = false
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

function SaveDataService.saveNow(reason: string?): boolean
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
	if saving then
		return false
	end
	if not dirty and reason ~= "shutdown" and reason ~= "manual" then
		return true
	end

	saving = true
	lastMessage = "Saving…"
	broadcastStatus(nil)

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
	-- Verify lock still ours before write
	if not refreshLock() then
		saving = false
		lastSaveOk = false
		freezeAfterLockLoss()
		return false
	end

	local key = storeKey(ownerPlayer.UserId)
	local ok = setAsync(key, blob)
	saving = false
	if ok then
		dirty = false
		lastSaveOk = true
		lastSaveAt = os.time()
		playtimeSeconds = blob.playtimeSeconds
		sessionStartedAt = os.time()
		lastMessage = sizeWarning or "Saved"
		print(string.format("[SaveDataService] Saved city for %s (%s)", ownerPlayer.Name, reason or "auto"))
	else
		lastSaveOk = false
		lastMessage = "Save failed — last good save kept"
		warn("[SaveDataService] Save failed; DataStore not overwritten with empty data")
	end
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
			end
		end
		autosaveThread = nil
	end)
	lockThread = task.spawn(function()
		while ownerPlayer and lockHeld do
			task.wait(SaveConfig.LOCK_HEARTBEAT)
			if not refreshLock() then
				freezeAfterLockLoss()
				break
			end
		end
		lockThread = nil
	end)
end

local function finishReadySession(
	player: Player,
	blob: Types.SaveBlobV1,
	isNewCity: boolean,
	message: string,
	allowSave: boolean?
)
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

--- Studio / recovery: start a blank playable city so the loading overlay never sticks forever.
local function startFallbackCity(player: Player, reason: string)
	warn("[SaveDataService] Fallback city:", reason)
	local blob = SaveValidator.createEmpty(player.UserId, "New City")
	ownerPlayer = player
	EconomyService.setOwnerPlayer(player)
	clearWorld()
	local applyOk, applyErr = pcall(function()
		applyBlob(blob)
	end)
	if not applyOk then
		warn("[SaveDataService] Fallback apply failed:", applyErr)
		loading = false
		ready = true
		loadSucceeded = false
		lastMessage = "Playable (empty) — restore failed: " .. reason
		SimulationService.setSpeed(1)
		TrafficSimulationService.setPaused(false)
		SimulationService.setWorldReady(true)
		SimulationService.forceBroadcast()
		broadcastStatus(nil)
		EconomyService.notify(player, lastMessage, "warning")
		if progressionModule then
			progressionModule.onCityReady()
		end
		return
	end
	-- Prefer memory-only play when a cloud store exists (avoid wiping a good save)
	local canSave = cityStore == nil
	finishReadySession(player, blob, true, "Studio/fallback city (" .. reason .. ")", canSave)
end

function SaveDataService.beginSession(player: Player)
	if not initialized or player.Parent ~= Players then
		return
	end
	if sessionEnded then
		broadcastStatus(player)
		EconomyService.notify(player, lastMessage or "This city session has ended.", "warning")
		return
	end
	if loadingPlayer == player then
		return
	end
	if ownerPlayer then
		-- Guest join — notify status only
		broadcastStatus(player)
		EconomyService.notify(player, "Joined " .. cityName .. " (host: " .. ownerPlayer.Name .. ")", "info")
		return
	end

	loading = true
	loadingPlayer = player
	guestBuildAllowed = false
	ready = false
	loadSucceeded = false
	SimulationService.setWorldReady(false)
	SimulationService.setSpeed(0)
	TrafficSimulationService.setPaused(true)
	lastMessage = "Loading city…"
	ownerPlayer = player
	EconomyService.setOwnerPlayer(player)
	broadcastStatus(nil)

	if not tryAcquireLock(player.UserId) then
		lastMessage = "City is locked by another session."
		loading = false
		ownerPlayer = nil
		EconomyService.setOwnerPlayer(nil)
		broadcastStatus(player)
		EconomyService.notify(player, lastMessage, "error")
		-- Studio: still let the developer play a local city
		if IS_STUDIO then
			startFallbackCity(player, "session lock unavailable")
		end
		loadingPlayer = nil
		return
	end

	local key = storeKey(player.UserId)
	local ok, raw = getAsync(key)
	if player.Parent ~= Players or ownerPlayer ~= player then
		return
	end
	local blob: Types.SaveBlobV1

	if not ok then
		warn("[SaveDataService] GetAsync failed — Studio will use fallback city")
		if IS_STUDIO or cityStore == nil then
			startFallbackCity(player, "DataStore load failed")
		else
			loading = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			lastMessage = "Load failed — not starting a new city over your save. Retry later."
			broadcastStatus(nil)
			EconomyService.notify(player, lastMessage, "error")
		end
		loadingPlayer = nil
		return
	end

	local isNewCity = false
	if raw == nil then
		blob = SaveValidator.createEmpty(player.UserId, "New City")
		isNewCity = true
		lastMessage = "New city created"
	else
		local validated, issues = SaveValidator.validate(raw, player.UserId)
		if not validated then
			warn("[SaveDataService] Validation failed:", table.concat(issues, "; "))
			if IS_STUDIO then
				startFallbackCity(player, "save validation failed")
			else
				loading = false
				releaseLock()
				ownerPlayer = nil
				EconomyService.setOwnerPlayer(nil)
				lastMessage = "Save corrupt/unreadable — previous DataStore entry preserved. Not overwriting."
				broadcastStatus(nil)
				EconomyService.notify(player, lastMessage, "error")
			end
			loadingPlayer = nil
			return
		end
		if #issues > 0 then
			warn("[SaveDataService] Validation notes:", table.concat(issues, "; "))
		end
		blob = validated
		filterStoredNames(blob, player)
		lastMessage = "City loaded"
	end

	-- Apply to world (clear first only after successful validate)
	clearWorld()
	local applyOk, applyErr = pcall(function()
		applyBlob(blob)
	end)
	if not applyOk then
		warn("[SaveDataService] Apply failed:", applyErr)
		if IS_STUDIO then
			startFallbackCity(player, "restore apply error")
		else
			loading = false
			loadSucceeded = false
			releaseLock()
			ownerPlayer = nil
			EconomyService.setOwnerPlayer(nil)
			lastMessage = "Restore failed — save file not overwritten"
			broadcastStatus(nil)
			EconomyService.notify(player, lastMessage, "error")
		end
		loadingPlayer = nil
		return
	end

	if player.Parent == Players and ownerPlayer == player then
		finishReadySession(player, blob, isNewCity, lastMessage)
	end
	loadingPlayer = nil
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
	releaseLock()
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
	broadcastStatus(nil)
end

function SaveDataService.isSessionEnded(): boolean
	return sessionEnded
end

function SaveDataService.getStatusFor(player: Player): Types.SaveStatusSnapshot
	return {
		ready = ready,
		loading = loading,
		saving = saving,
		dirty = dirty,
		lastSaveOk = lastSaveOk,
		lastSaveAt = lastSaveAt,
		message = lastMessage,
		cityName = cityName,
		ownerUserId = if ownerPlayer then ownerPlayer.UserId else nil,
		isOwner = ownerPlayer == player,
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
		SaveDataService.endSession(player)
	end)

	local dsOk, store = pcall(function()
		return DataStoreService:GetDataStore(SaveConfig.DATASTORE_NAME)
	end)
	if dsOk then
		cityStore = store
	else
		warn("[SaveDataService] City DataStore unavailable:", store)
		if not SaveConfig.ALLOW_MEMORY_FALLBACK then
			error("DataStore required")
		end
		print("[SaveDataService] Using in-memory fallback (enable API Services for real saves)")
	end

	local lockOk, lstore = pcall(function()
		return DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)
	end)
	if lockOk then
		lockStore = lstore
	end

	game:BindToClose(function()
		local deadline = os.clock() + SaveConfig.BIND_TO_CLOSE_BUDGET
		if ownerPlayer and loadSucceeded then
			SaveDataService.saveNow("shutdown")
		end
		releaseLock()
		while os.clock() < deadline and saving do
			task.wait(0.1)
		end
	end)

	-- Process anyone who joined before the listener was connected. The session
	-- guard prevents a duplicate deferred PlayerAdded callback from loading twice.
	for _, p in Players:GetPlayers() do
		task.defer(function()
			SaveDataService.beginSession(p)
		end)
	end

	print("[SaveDataService] Ready (schema v" .. SaveConfig.SCHEMA_VERSION .. ")")
end

return SaveDataService
