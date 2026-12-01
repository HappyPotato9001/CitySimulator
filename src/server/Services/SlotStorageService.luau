--!strict
-- Index and per-slot session leases. This service never reads full city blobs.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local SlotStorageCore = require(ReplicatedStorage.Shared.SlotStorageCore)
local TextFilteringService = require(script.Parent.TextFilteringService)

local SlotStorageService = {}
local indexStore: GlobalDataStore? = nil
local lockStore: GlobalDataStore? = nil
local studioMemoryFallback = false
local cloudIndexRead = false
local freshRead = Instance.new("DataStoreGetOptions")
freshRead.UseCache = false
local memoryIndexes: { [number]: SlotStorageCore.SlotIndex } = {}
local memoryLeases: { [string]: any } = {}

local function studioFallbackAllowed(): boolean
	return RunService:IsStudio() and SaveConfig.ALLOW_MEMORY_FALLBACK
end

local function hasBudget(requestType: Enum.DataStoreRequestType): boolean
	local ok, budget = pcall(function()
		return DataStoreService:GetRequestBudgetForRequestType(requestType)
	end)
	return not ok or typeof(budget) ~= "number" or budget >= 1
end

local function readIndexWithRetry(userId: number): (boolean, any)
	local lastResult: any = nil
	for attempt = 1, 3 do
		if hasBudget(Enum.DataStoreRequestType.GetAsync) then
			local ok, value = pcall(function()
				return indexStore:GetAsync(SlotStorageCore.indexKey(userId), freshRead)
			end)
			if ok then
				return true, value
			end
			lastResult = value
		else
			lastResult = "Index read budget exhausted"
		end
		if attempt < 3 then
			task.wait(0.25 * attempt)
		end
	end
	return false, lastResult
end

local function enableStudioMemoryFallback(): boolean
	if cloudIndexRead or not studioFallbackAllowed() then
		return false
	end
	if not studioMemoryFallback then
		studioMemoryFallback = true
		warn("[SlotStorageService] DataStore access failed in Studio; city slots are temporary for this Studio session")
	end
	return true
end

local function readMemoryIndex(userId: number): SlotStorageCore.SlotIndex
	return memoryIndexes[userId] or SlotStorageCore.emptyIndex(userId)
end

local function writeMemorySummary(userId: number, summary: SlotStorageCore.SlotSummary): boolean
	local index = readMemoryIndex(userId)
	local copy = table.clone(index)
	copy.slots = table.clone(index.slots)
	copy.slots[summary.slot] = SlotStorageCore.mergeSummary(index.slots[summary.slot], summary)
	memoryIndexes[userId] = copy
	return true
end

local function acquireMemoryLease(userId: number, slot: number, token: string): boolean
	local key = SlotStorageCore.lockKey(userId, slot)
	local now = os.time()
	local lease, acquired = SlotStorageCore.acquireLease(memoryLeases[key], {
		token = token,
		jobId = game.JobId,
		expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
	}, now)
	memoryLeases[key] = lease
	return acquired and lease.token == token
end

function SlotStorageService.isUsingMemoryFallback(): boolean
	return studioMemoryFallback
end

local indexStoreOk, indexStoreResult = pcall(function()
	return DataStoreService:GetDataStore(SaveConfig.SLOT_INDEX_STORE_NAME)
end)
if indexStoreOk then
	indexStore = indexStoreResult
else
	warn("[SlotStorageService] Slot index DataStore unavailable:", indexStoreResult)
end

local lockStoreOk, lockStoreResult = pcall(function()
	return DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)
end)
if lockStoreOk then
	lockStore = lockStoreResult
else
	warn("[SlotStorageService] Lock DataStore unavailable:", lockStoreResult)
end

function SlotStorageService.getIndex(player: Player): (SlotStorageCore.SlotIndex?, string?)
	local userId = player.UserId
	if studioMemoryFallback then
		return readMemoryIndex(userId), nil
	end
	if not indexStore then
		if enableStudioMemoryFallback() then
			return readMemoryIndex(userId), nil
		end
		return nil, "City slot storage is unavailable. Please retry later."
	end
	local ok, value = readIndexWithRetry(userId)
	if not ok then
		if enableStudioMemoryFallback() then
			return readMemoryIndex(userId), nil
		end
		return nil, "Could not load city slots. Please retry."
	end
	cloudIndexRead = true
	if value == nil then
		return SlotStorageCore.emptyIndex(userId), nil
	end
	local index, validationError = SlotStorageCore.validateIndex(value, userId)
	if not index then
		return nil, validationError
	end
	local filteredIndex = table.clone(index)
	filteredIndex.slots = table.clone(index.slots)
	for slot, summary in filteredIndex.slots do
		if summary.occupied then
			local filtered = TextFilteringService.filterPublicName(player, summary.name, 32)
			summary = table.clone(summary)
			summary.name = filtered or string.format("City Slot %d", slot)
			filteredIndex.slots[slot] = summary
		end
	end
	return filteredIndex, nil
end

function SlotStorageService.writeSummary(player: Player, summary: SlotStorageCore.SlotSummary): boolean
	if not SlotStorageCore.validateSummary(summary) then
		return false
	end
	if not indexStore then
		if not enableStudioMemoryFallback() then
			return false
		end
	end
	local userId = player.UserId
	local safeSummary = table.clone(summary)
	if safeSummary.occupied then
		local filtered, filterError = TextFilteringService.filterPublicName(player, safeSummary.name, 32)
		if not filtered then
			warn("[SlotStorageService] City name was not stored because Roblox filtering failed:", filterError)
			return false
		end
		safeSummary.name = filtered
	end
	if studioMemoryFallback then
		return writeMemorySummary(userId, safeSummary)
	end
	for attempt = 1, 3 do
		local validIndex = true
		local expected = safeSummary
		local ok = false
		if hasBudget(Enum.DataStoreRequestType.UpdateAsync) then
			ok = pcall(function()
				local updated = indexStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(value)
					local index = if value == nil
						then SlotStorageCore.emptyIndex(userId)
						else SlotStorageCore.validateIndex(value, userId)
					if not index then
						validIndex = false
						return nil
					end
					local copy = table.clone(index)
					copy.slots = table.clone(index.slots)
					expected = SlotStorageCore.mergeSummary(index.slots[safeSummary.slot], safeSummary)
					copy.slots[safeSummary.slot] = expected
					return copy
				end)
				local verifiedIndex = SlotStorageCore.validateIndex(updated, userId)
				validIndex = validIndex and verifiedIndex ~= nil
			end)
		end
		if ok and validIndex then
			local verifyOk, updated = readIndexWithRetry(userId)
			local verified = if verifyOk then SlotStorageCore.validateIndex(updated, userId) else nil
			if
				verified
				and verified.slots[safeSummary.slot].occupied == safeSummary.occupied
				and verified.slots[safeSummary.slot].name == safeSummary.name
				and verified.slots[safeSummary.slot].population == safeSummary.population
				and verified.slots[safeSummary.slot].lastSavedAt == safeSummary.lastSavedAt
				and verified.slots[safeSummary.slot].schemaVersion == safeSummary.schemaVersion
				and verified.slots[safeSummary.slot].gameVersion == safeSummary.gameVersion
				and verified.slots[safeSummary.slot].retained == expected.retained
				and verified.slots[safeSummary.slot].migrationState == expected.migrationState
				and verified.slots[safeSummary.slot].copyId == expected.copyId
				and verified.slots[safeSummary.slot].copyChecksum == expected.copyChecksum
				and verified.slots[safeSummary.slot].copySizeBytes == expected.copySizeBytes
				and verified.slots[safeSummary.slot].sourceSchemaVersion == expected.sourceSchemaVersion
				and verified.slots[safeSummary.slot].stagingKey == expected.stagingKey
			then
				return true
			end
		end
		if attempt < 3 then
			task.wait(0.2 * attempt)
		end
	end
	return false
end

function SlotStorageService.getIndexState(userId: number): SlotStorageCore.SlotIndex?
	if studioMemoryFallback then
		return readMemoryIndex(userId)
	end
	if not indexStore then
		if enableStudioMemoryFallback() then
			return readMemoryIndex(userId)
		end
		return nil
	end
	local ok, value = readIndexWithRetry(userId)
	if not ok then
		if enableStudioMemoryFallback() then
			return readMemoryIndex(userId)
		end
		return nil
	end
	cloudIndexRead = true
	if value == nil then
		return SlotStorageCore.emptyIndex(userId)
	end
	return SlotStorageCore.validateIndex(value, userId)
end

function SlotStorageService.acquire(userId: number, slot: number, suppliedToken: string?): (string?, string?)
	local token = suppliedToken or HttpService:GenerateGUID(false)
	local now = os.time()
	if studioMemoryFallback then
		if acquireMemoryLease(userId, slot, token) then
			return token, nil
		end
		return nil, "This city is open in another Studio session."
	end
	if not lockStore then
		if enableStudioMemoryFallback() and acquireMemoryLease(userId, slot, token) then
			return token, nil
		end
		return nil, "City session locks are unavailable. Please retry later."
	end
	local candidate = { token = token, jobId = game.JobId, expiresAt = now + SaveConfig.LOCK_TTL_SECONDS }
	local acquired = false
	local finalLease: any = nil
	local ok = pcall(function()
		finalLease = lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			local lease, didAcquire = SlotStorageCore.acquireLease(existing, candidate, now)
			acquired = didAcquire
			if not didAcquire then
				return nil
			end
			return lease
		end)
	end)
	if not ok then
		return nil, "Could not reserve this city slot. Please retry."
	end
	if not acquired or typeof(finalLease) ~= "table" or finalLease.token ~= token then
		return nil, "This city is open in another server. Close that session or try again later."
	end
	return token, nil
end

function SlotStorageService.release(userId: number, slot: number, token: string): boolean
	if studioMemoryFallback then
		local key = SlotStorageCore.lockKey(userId, slot)
		memoryLeases[key] = SlotStorageCore.releaseLease(memoryLeases[key], token)
		return true
	end
	if not lockStore then
		return false
	end
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			if typeof(existing) ~= "table" or existing.token ~= token then
				return nil
			end
			return SlotStorageCore.releaseLease(existing, token)
		end)
	end)
	return ok
end

function SlotStorageService.refresh(userId: number, slot: number, token: string): boolean
	if studioMemoryFallback then
		local key = SlotStorageCore.lockKey(userId, slot)
		local refreshed, ok =
			SlotStorageCore.refreshLease(memoryLeases[key], token, os.time(), SaveConfig.LOCK_TTL_SECONDS)
		memoryLeases[key] = refreshed
		return ok
	end
	if not lockStore then
		return false
	end
	local now = os.time()
	local refreshed = false
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			local nextLease, didRefresh =
				SlotStorageCore.refreshLease(existing, token, now, SaveConfig.LOCK_TTL_SECONDS)
			refreshed = didRefresh
			if not didRefresh then
				return nil
			end
			return nextLease
		end)
	end)
	return ok and refreshed
end

return SlotStorageService
