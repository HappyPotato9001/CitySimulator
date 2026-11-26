--!strict
-- Copies legacy u_<UserId> data to empty slot 1 while preserving the source key.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local SaveValidator = require(ReplicatedStorage.Shared.SaveValidator)
local SlotMigrationCore = require(ReplicatedStorage.Shared.SlotMigrationCore)
local SlotStorageCore = require(ReplicatedStorage.Shared.SlotStorageCore)
local SlotStorageService = require(script.Parent.SlotStorageService)
local TextFilteringService = require(script.Parent.TextFilteringService)

local LegacyMigrationService = {}
local cityStore = DataStoreService:GetDataStore(SaveConfig.DATASTORE_NAME)
local lockStore = DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)

local function acquireLegacyLock(userId: number, token: string): boolean
	local acquired = false
	local now = os.time()
	local ok = pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(existing)
			if typeof(existing) == "table" and typeof(existing.expiresAt) == "number" and existing.expiresAt > now then
				return existing
			end
			acquired = true
			return {
				token = token,
				userId = userId,
				expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
				serverJobId = game.JobId,
			}
		end)
	end)
	return ok and acquired
end

local function releaseLegacyLock(userId: number, token: string)
	pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(existing)
			if typeof(existing) == "table" and existing.token == token then
				return nil
			end
			return existing
		end)
	end)
end

local function canonicalEncode(value: any): string
	local valueType = typeof(value)
	if valueType ~= "table" then
		return HttpService:JSONEncode(value)
	end
	local arrayLength = #value
	local isArray = true
	for key in value do
		if typeof(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > arrayLength then
			isArray = false
			break
		end
	end
	local parts = {}
	if isArray then
		for index = 1, arrayLength do
			table.insert(parts, canonicalEncode(value[index]))
		end
		return "[" .. table.concat(parts, ",") .. "]"
	end
	local keys = {}
	for key in value do
		table.insert(keys, tostring(key))
	end
	table.sort(keys)
	for _, key in keys do
		table.insert(parts, HttpService:JSONEncode(key) .. ":" .. canonicalEncode(value[key]))
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

function LegacyMigrationService.migratePlayer(player: Player): (string, string?)
	local userId = player.UserId
	local existingIndex, indexError = SlotStorageService.getIndex(player)
	if not existingIndex then
		return "retry", indexError or "City slots could not be checked"
	end
	if existingIndex.slots[1].occupied then
		return "complete", nil
	end
	local legacyKey = SaveConfig.KEY_PREFIX .. tostring(userId)
	local legacyToken = HttpService:GenerateGUID(false)
	if not acquireLegacyLock(userId, legacyToken) then
		local latestIndex = SlotStorageService.getIndex(player)
		if latestIndex and latestIndex.slots[1].occupied then
			return "complete", nil
		end
		return "retry", "Your existing city is active in another server. Try again later."
	end
	local slotToken, lockMessage = SlotStorageService.acquire(userId, 1, legacyToken)
	if not slotToken then
		releaseLegacyLock(userId, legacyToken)
		local latestIndex = SlotStorageService.getIndex(player)
		if latestIndex and latestIndex.slots[1].occupied then
			return "complete", nil
		end
		return "retry", lockMessage
	end

	local lastSlotRead: any = nil
	local adapter: SlotMigrationCore.Adapter = {
		readLegacy = function()
			local ok, value = pcall(function()
				return cityStore:GetAsync(legacyKey)
			end)
			return ok, value, if ok then nil else tostring(value)
		end,
		readSlot = function()
			local ok, value = pcall(function()
				return cityStore:GetAsync(SlotStorageCore.cityKey(userId, 1))
			end)
			lastSlotRead = if ok then value else nil
			return ok, value, if ok then nil else tostring(value)
		end,
		writeSlotIfEmpty = function(value)
			local ok, result = pcall(function()
				return cityStore:UpdateAsync(SlotStorageCore.cityKey(userId, 1), function(existing)
					if existing ~= nil then
						return existing
					end
					return value
				end)
			end)
			return ok, result, if ok then nil else tostring(result)
		end,
		markMigrated = function(value)
			local name = if typeof(value.cityName) == "string" then value.cityName else "City"
			local filteredName = TextFilteringService.filterPublicName(player, name, 32)
			local population = 0
			if typeof(value.buildings) == "table" then
				for _, building in value.buildings do
					if typeof(building.occupied) == "number" then
						population += building.occupied
					end
				end
			end
			return SlotStorageService.writeSummary(player, {
				slot = 1,
				occupied = true,
				name = filteredName or "City Slot 1",
				population = population,
				lastSavedAt = if typeof(value.savedAt) == "number" then value.savedAt else os.time(),
				schemaVersion = value.schemaVersion,
				gameVersion = value.meta.gameVersion,
				migrationState = "complete",
			})
		end,
		validate = function(value)
			local ok, copy = pcall(function()
				return HttpService:JSONDecode(HttpService:JSONEncode(value))
			end)
			if not ok then
				return nil, "Save could not be copied safely"
			end
			local validated, issues = SaveValidator.validate(copy, userId)
			if not validated or #issues > 0 then
				return nil, table.concat(issues, "; ")
			end
			return validated, nil
		end,
		clone = function(value)
			return HttpService:JSONDecode(HttpService:JSONEncode(value))
		end,
		encode = function(value)
			return canonicalEncode(value)
		end,
	}

	local ok, result, message = pcall(function()
		return SlotMigrationCore.run(userId, legacyKey, adapter)
	end)
	SlotStorageService.release(userId, 1, slotToken)
	releaseLegacyLock(userId, legacyToken)
	if not ok then
		warn("[LegacyMigrationService] Migration attempt failed:", result)
		return "retry", "City migration could not finish. Please retry."
	end
	if result == "conflict" and lastSlotRead ~= nil then
		local existingCity = SaveValidator.validate(lastSlotRead, userId)
		if existingCity then
			local population = 0
			for _, building in existingCity.buildings do
				population += building.occupied
			end
			local filteredName = TextFilteringService.filterPublicName(player, existingCity.cityName, 32)
			SlotStorageService.writeSummary(player, {
				slot = 1,
				occupied = true,
				name = filteredName or "City Slot 1",
				population = population,
				lastSavedAt = existingCity.savedAt,
				schemaVersion = existingCity.schemaVersion,
				gameVersion = existingCity.meta.gameVersion,
				migrationState = "conflict",
			})
		end
	end
	if result == "conflict" then
		return "conflict", "Slot 1 already has a different city. Neither city was changed."
	end
	return result, message
end

return LegacyMigrationService
