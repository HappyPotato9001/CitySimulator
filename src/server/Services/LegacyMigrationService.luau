--!strict
-- Copies legacy u_<UserId> data to empty slot 1 while preserving the source key.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SaveConfig = require(ReplicatedStorage.Shared.SaveConfig)
local SaveValidator = require(ReplicatedStorage.Shared.SaveValidator)
local SlotDataIntegrity = require(ReplicatedStorage.Shared.SlotDataIntegrity)
local SlotMigrationCore = require(ReplicatedStorage.Shared.SlotMigrationCore)
local SlotStorageCore = require(ReplicatedStorage.Shared.SlotStorageCore)
local SlotStorageService = require(script.Parent.SlotStorageService)
local TextFilteringService = require(script.Parent.TextFilteringService)

local LegacyMigrationService = {}
local cityStore: GlobalDataStore? = nil
local lockStore: GlobalDataStore? = nil

local cityStoreOk, cityStoreResult = pcall(function()
	return DataStoreService:GetDataStore(SaveConfig.DATASTORE_NAME)
end)
if cityStoreOk then
	cityStore = cityStoreResult
else
	warn("[LegacyMigrationService] City DataStore unavailable:", cityStoreResult)
end

local lockStoreOk, lockStoreResult = pcall(function()
	return DataStoreService:GetDataStore(SaveConfig.LOCK_STORE_NAME)
end)
if lockStoreOk then
	lockStore = lockStoreResult
else
	warn("[LegacyMigrationService] Lock DataStore unavailable:", lockStoreResult)
end

local function hasBudget(requestType: Enum.DataStoreRequestType): boolean
	local ok, budget = pcall(function()
		return DataStoreService:GetRequestBudgetForRequestType(requestType)
	end)
	return not ok or typeof(budget) ~= "number" or budget >= 1
end

local function acquireLegacyLock(userId: number, token: string): boolean
	if not lockStore or not hasBudget(Enum.DataStoreRequestType.UpdateAsync) then
		return false
	end
	local now = os.time()
	local candidate = {
		token = token,
		userId = userId,
		expiresAt = now + SaveConfig.LOCK_TTL_SECONDS,
		serverJobId = game.JobId,
	}
	local ok, result = pcall(function()
		return lockStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(existing)
			if typeof(existing) == "table" and typeof(existing.expiresAt) == "number" and existing.expiresAt > now then
				return nil
			end
			return candidate
		end)
	end)
	return ok and typeof(result) == "table" and result.token == token
end

local function releaseLegacyLock(userId: number, token: string)
	if not lockStore then
		return
	end
	pcall(function()
		lockStore:UpdateAsync(SlotStorageCore.indexKey(userId), function(existing)
			if typeof(existing) ~= "table" or existing.token ~= token then
				return nil
			end
			return SlotStorageCore.releaseLease(existing, token)
		end)
	end)
end

function LegacyMigrationService.migratePlayer(player: Player): (string, string?)
	local userId = player.UserId
	local existingIndex, indexError = SlotStorageService.getIndex(player)
	if not existingIndex then
		return "retry", indexError or "City slots could not be checked"
	end
	if SlotStorageService.isUsingMemoryFallback() then
		-- Studio without API access has no cloud legacy data to migrate. Keep the
		-- preview isolated and do not attempt cloud locks or migration writes.
		return "empty", nil
	end
	if not cityStore or not lockStore then
		return "retry", "City storage is unavailable. Please retry later."
	end
	if existingIndex.slots[1].migrationState == "complete" then
		return "complete", nil
	end
	if existingIndex.slots[1].migrationState == "conflict" and existingIndex.slots[1].copyId then
		return "conflict", "Slot 1 needs review. Its city data was left unchanged."
	end
	local legacyKey = SaveConfig.KEY_PREFIX .. tostring(userId)
	local legacyToken = HttpService:GenerateGUID(false)
	if not acquireLegacyLock(userId, legacyToken) then
		local latestIndex = SlotStorageService.getIndex(player)
		if latestIndex and latestIndex.slots[1].migrationState == "complete" then
			return "complete", nil
		end
		return "retry", "Your existing city is active in another server. Try again later."
	end
	local slotToken, lockMessage = SlotStorageService.acquire(userId, 1, legacyToken)
	if not slotToken then
		releaseLegacyLock(userId, legacyToken)
		local latestIndex = SlotStorageService.getIndex(player)
		if latestIndex and latestIndex.slots[1].migrationState == "complete" then
			return "complete", nil
		end
		return "retry", lockMessage
	end

	local lastSlotRead: any = nil
	local fresh = Instance.new("DataStoreGetOptions")
	fresh.UseCache = false
	local function writeCityIfEmpty(key: string, value: any): (boolean, any, string?)
		if not hasBudget(Enum.DataStoreRequestType.UpdateAsync) then
			return false, nil, "City write budget exhausted. Please retry shortly."
		end
		local present: any = nil
		local ok, result = pcall(function()
			return cityStore:UpdateAsync(key, function(existing)
				present = existing
				if existing == nil then
					return value
				end
				return nil
			end)
		end)
		return ok, if ok then result or present else nil, if ok then nil else tostring(result)
	end
	local adapter: SlotMigrationCore.Adapter = {
		readLegacy = function()
			if not hasBudget(Enum.DataStoreRequestType.GetAsync) then
				return false, nil, "City read budget exhausted. Please retry shortly."
			end
			local ok, value = pcall(function()
				return cityStore:GetAsync(legacyKey, fresh)
			end)
			return ok, value, if ok then nil else tostring(value)
		end,
		readSlot = function()
			if not hasBudget(Enum.DataStoreRequestType.GetAsync) then
				return false, nil, "City read budget exhausted. Please retry shortly."
			end
			local ok, value = pcall(function()
				return cityStore:GetAsync(SlotStorageCore.cityKey(userId, 1), fresh)
			end)
			lastSlotRead = if ok then value else nil
			return ok, value, if ok then nil else tostring(value)
		end,
		readIndexState = function()
			return SlotStorageService.getIndexState(userId)
		end,
		readStage = function(key)
			if not hasBudget(Enum.DataStoreRequestType.GetAsync) then
				return false, nil, "City read budget exhausted. Please retry shortly."
			end
			local ok, value = pcall(function()
				return cityStore:GetAsync(key, fresh)
			end)
			return ok, value, if ok then nil else tostring(value)
		end,
		writeStageIfEmpty = function(key, value)
			local ok, stored, message = writeCityIfEmpty(key, value)
			if ok and SlotDataIntegrity.encode(stored) ~= SlotDataIntegrity.encode(value) then
				return false, nil, "The staging key contains a different city. Support must review this slot."
			end
			return ok, stored, message
		end,
		writeCopyingIndex = function(state)
			return SlotStorageService.writeSummary(player, {
				slot = 1,
				occupied = false,
				migrationState = "copying",
				copyId = state.copyId,
				copyChecksum = state.copyChecksum,
				copySizeBytes = state.copySizeBytes,
				sourceSchemaVersion = state.sourceSchemaVersion,
				stagingKey = state.stagingKey,
			})
		end,
		writeSlotIfEmpty = function(value)
			return writeCityIfEmpty(SlotStorageCore.cityKey(userId, 1), value)
		end,
		addMarker = function(value, _stageKey, expectedFingerprint)
			local key = SlotStorageCore.cityKey(userId, 1)
			local alreadyMarked = false
			local updateOk, updateResult = pcall(function()
				return cityStore:UpdateAsync(key, function(current)
					if typeof(current) ~= "table" then
						return nil
					end
					if typeof(current.migration) == "table" then
						if current.migration.copyId ~= value.migration.copyId then
							return nil
						end
						local markerlessCheck = HttpService:JSONDecode(HttpService:JSONEncode(current))
						markerlessCheck.migration = nil
						if not SlotDataIntegrity.matches(markerlessCheck, expectedFingerprint) then
							return nil
						end
						alreadyMarked = true
						return nil
					end
					local markerless = HttpService:JSONDecode(HttpService:JSONEncode(current))
					markerless.migration = nil
					if not SlotDataIntegrity.matches(markerless, expectedFingerprint) then
						return nil
					end
					local marked = HttpService:JSONDecode(HttpService:JSONEncode(current))
					marked.migration = value.migration
					return marked
				end)
			end)
			if not updateOk then
				return false
			end
			if
				not alreadyMarked
				and (
					typeof(updateResult) ~= "table"
					or typeof(updateResult.migration) ~= "table"
					or updateResult.migration.copyId ~= value.migration.copyId
				)
			then
				return false
			end
			local verifyOk, verified = pcall(function()
				return cityStore:GetAsync(key, fresh)
			end)
			if not verifyOk or typeof(verified) ~= "table" or typeof(verified.migration) ~= "table" then
				return false
			end
			local verifyCopy = HttpService:JSONDecode(HttpService:JSONEncode(verified))
			verifyCopy.migration = nil
			if
				verified.migration.copyId ~= value.migration.copyId
				or not SlotDataIntegrity.matches(verifyCopy, expectedFingerprint)
			then
				return false
			end
			return true
		end,
		markComplete = function(value, stageKey, expectedFingerprint)
			local key = SlotStorageCore.cityKey(userId, 1)
			local verifyOk, verified = pcall(function()
				return cityStore:GetAsync(key, fresh)
			end)
			if
				not verifyOk
				or typeof(verified) ~= "table"
				or typeof(verified.migration) ~= "table"
				or verified.migration.copyId ~= value.migration.copyId
			then
				return false
			end
			local verifyCopy = HttpService:JSONDecode(HttpService:JSONEncode(verified))
			verifyCopy.migration = nil
			if not SlotDataIntegrity.matches(verifyCopy, expectedFingerprint) then
				return false
			end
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
			local completed = SlotStorageService.writeSummary(player, {
				slot = 1,
				occupied = true,
				name = filteredName or "City Slot 1",
				population = population,
				lastSavedAt = if typeof(value.savedAt) == "number" then value.savedAt else os.time(),
				schemaVersion = value.schemaVersion,
				gameVersion = value.meta.gameVersion,
				migrationState = "complete",
				copyId = value.migration.copyId,
				copyChecksum = expectedFingerprint.checksum,
				copySizeBytes = expectedFingerprint.byteSize,
				sourceSchemaVersion = value.migration.sourceSchemaVersion,
				stagingKey = stageKey,
				retained = true,
			})
			if not completed then
				return false
			end
			local index = SlotStorageService.getIndexState(userId)
			local summary = if index then index.slots[1] else nil
			if
				not summary
				or summary.migrationState ~= "complete"
				or summary.copyId ~= value.migration.copyId
				or summary.retained ~= true
				or summary.stagingKey ~= stageKey
				or summary.copyChecksum ~= expectedFingerprint.checksum
			then
				return false
			end
			return true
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
		fingerprint = function(value)
			return SlotDataIntegrity.fingerprint(value)
		end,
		serializedSize = function(value)
			return #HttpService:JSONEncode(value)
		end,
		stageKey = function(ownerId, slot, copyId, checksum)
			return SlotStorageCore.migrationStageKey(ownerId, slot, copyId, checksum)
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
		local previousIndex = SlotStorageService.getIndexState(userId)
		local previousSummary = if previousIndex then previousIndex.slots[1] else nil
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
				copyId = if previousSummary and previousSummary.migrationState == "copying"
					then previousSummary.copyId
					else nil,
				copyChecksum = if previousSummary and previousSummary.migrationState == "copying"
					then previousSummary.copyChecksum
					else nil,
				copySizeBytes = if previousSummary and previousSummary.migrationState == "copying"
					then previousSummary.copySizeBytes
					else nil,
				sourceSchemaVersion = if previousSummary and previousSummary.migrationState == "copying"
					then previousSummary.sourceSchemaVersion
					else nil,
				stagingKey = if previousSummary and previousSummary.migrationState == "copying"
					then previousSummary.stagingKey
					else nil,
			})
		end
	end
	if result == "conflict" then
		if lastSlotRead == nil then
			local currentIndex = SlotStorageService.getIndexState(userId)
			local currentSummary = if currentIndex then currentIndex.slots[1] else nil
			if currentSummary and currentSummary.occupied and currentSummary.migrationState ~= "conflict" then
				local flagged = table.clone(currentSummary)
				flagged.migrationState = "conflict"
				SlotStorageService.writeSummary(player, flagged)
			end
		end
		return "conflict", "Slot 1 already has a different city. Neither city was changed."
	end
	return result, message
end

return LegacyMigrationService
