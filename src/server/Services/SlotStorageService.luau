--!strict
-- Index and per-slot session leases. This service never reads full city blobs.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local SlotStorageCore = require(ReplicatedStorage.Shared.SlotStorageCore)
local TextFilteringService = require(script.Parent.TextFilteringService)

local SlotStorageService = {}
local indexStore = DataStoreService:GetDataStore(SaveConfig.SLOT_INDEX_STORE_NAME)
local lockStore = DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)

function SlotStorageService.getIndex(player: Player): (SlotStorageCore.SlotIndex?, string?)
	local userId = player.UserId
	local ok, value = pcall(function()
		return indexStore:GetAsync(SlotStorageCore.indexKey(userId))
	end)
	if not ok then
		return nil, "Could not load city slots. Please retry."
	end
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
	for attempt = 1, 3 do
		local validIndex = true
		local ok = pcall(function()
			indexStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(value)
				local index = if value == nil
					then SlotStorageCore.emptyIndex(userId)
					else SlotStorageCore.validateIndex(value, userId)
				if not index then
					validIndex = false
					return value
				end
				local copy = table.clone(index)
				copy.slots = table.clone(index.slots)
				copy.slots[safeSummary.slot] = safeSummary
				return copy
			end)
		end)
		if ok and validIndex then
			local verifyOk, updated = pcall(function()
				return indexStore:GetAsync(SlotStorageCore.indexKey(userId))
			end)
			local verified = if verifyOk then SlotStorageCore.validateIndex(updated, userId) else nil
			if verified and verified.slots[safeSummary.slot].occupied == safeSummary.occupied then
				return true
			end
		end
		if attempt < 3 then
			task.wait(0.2 * attempt)
		end
	end
	return false
end

function SlotStorageService.acquire(userId: number, slot: number, suppliedToken: string?): (string?, string?)
	local token = suppliedToken or HttpService:GenerateGUID(false)
	local now = os.time()
	local candidate = { token = token, jobId = game.JobId, expiresAt = now + SaveConfig.LOCK_TTL_SECONDS }
	local acquired = false
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			local lease, didAcquire = SlotStorageCore.acquireLease(existing, candidate, now)
			acquired = didAcquire
			return lease
		end)
	end)
	if not ok then
		return nil, "Could not reserve this city slot. Please retry."
	end
	if not acquired then
		return nil, "This city is open in another server. Close that session or try again later."
	end
	return token, nil
end

function SlotStorageService.release(userId: number, slot: number, token: string): boolean
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			return SlotStorageCore.releaseLease(existing, token)
		end)
	end)
	return ok
end

function SlotStorageService.refresh(userId: number, slot: number, token: string): boolean
	local now = os.time()
	local refreshed = false
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.lockKey(userId, slot), function(existing)
			local nextLease, didRefresh =
				SlotStorageCore.refreshLease(existing, token, now, SaveConfig.LOCK_TTL_SECONDS)
			refreshed = didRefresh
			return nextLease
		end)
	end)
	return ok and refreshed
end

return SlotStorageService
