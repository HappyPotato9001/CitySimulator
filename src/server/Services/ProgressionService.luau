--!strict
--[[
	Milestone evaluation and tutorial tracking (Phase 5).
	Unlocks once; rewards granted only on first unlock (not on load).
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

local ProgressionConfig = require(ReplicatedStorage.Shared.ProgressionConfig)
local MilestoneTierRules = require(ReplicatedStorage.Shared.MilestoneTierRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local RoadService = require(script.Parent.RoadService)
local ZoningService = require(script.Parent.ZoningService)
local UtilityService = require(script.Parent.UtilityService)
local TransitService = require(script.Parent.TransitService)
local HappinessService = require(script.Parent.HappinessService)
local SaveDataService = require(script.Parent.SaveDataService)

local ProgressionService = {}

local remotes: any = nil
local grantingEnabled = false -- false during restore; true after city ready

local function utilShare(stats: Types.UtilityNetworkStats): number
	if stats.demand <= 0 then
		return if stats.facilityCount + stats.conduitCount > 0 then 100 else 0
	end
	return math.clamp(math.floor(100 * stats.supplied / stats.demand + 0.5), 0, 100)
end

local function evaluate(def: any): (boolean, number, string)
	local agg = BuildingService.computeAggregates()
	local util = UtilityService.getStats()
	local progress = 1
	local labelParts = {}

	local function need(have: number, want: number, name: string)
		if want <= 0 then
			return
		end
		local p = math.clamp(have / want, 0, 1)
		progress = math.min(progress, p)
		table.insert(labelParts, string.format("%s %d/%d", name, math.floor(have), want))
	end

	if def.requireRoads then
		need(RoadService.getRoadCount(), def.requireRoads, "Roads")
	end
	if def.requireZones then
		need(ZoningService.getZoneCount(), def.requireZones, "Zones")
	end
	if def.requirePopulation then
		need(agg.population, def.requirePopulation, "Pop")
	end
	if def.requireCommercialJobs then
		need(agg.commercialJobsFilled, def.requireCommercialJobs, "Com jobs")
	end
	if def.requireIndustrialJobs then
		need(agg.industrialJobsFilled, def.requireIndustrialJobs, "Ind jobs")
	end
	if def.requirePowerServed then
		-- Only count if power network exists
		local share = if util.power.facilityCount + util.power.conduitCount > 0 then utilShare(util.power) else 0
		need(share, def.requirePowerServed, "Power %")
	end
	if def.requireWaterServed then
		local share = if util.water.facilityCount + util.water.conduitCount > 0 then utilShare(util.water) else 0
		need(share, def.requireWaterServed, "Water %")
	end
	if def.requireSewageServed then
		local share = if util.sewage.facilityCount + util.sewage.conduitCount > 0 then utilShare(util.sewage) else 0
		need(share, def.requireSewageServed, "Sewage %")
	end
	if def.requireBusRoutes then
		local active = select(1, TransitService.getStatsExtras())
		need(active, def.requireBusRoutes, "Routes")
	end
	if def.requireActiveTrains then
		local activeTrains = 0
		if ReleaseConfig.ENABLE_TRAINS then
			local okSim, RailSimulationService = pcall(function()
				return require(script.Parent.RailSimulationService)
			end)
			if okSim and RailSimulationService and RailSimulationService.getActiveCount then
				activeTrains = RailSimulationService.getActiveCount()
			end
		end
		need(activeTrains, def.requireActiveTrains, "Trains")
	end
	if def.requireHappiness then
		need(HappinessService.get(), def.requireHappiness, "Happy")
	end

	local done = progress >= 1 - 1e-6
	return done, progress, table.concat(labelParts, " · ")
end

function ProgressionService.getMilestoneSnapshot(): { Types.MilestoneProgress }
	local list = {}
	for _, def in ProgressionConfig.MILESTONES do
		local unlocked = SaveDataService.hasMilestone(def.id)
		local done, progress, label = evaluate(def)
		table.insert(list, {
			id = def.id,
			title = def.title,
			description = def.description,
			unlocked = unlocked,
			rewardMoney = def.rewardMoney,
			progress = if unlocked then 1 else progress,
			progressLabel = if unlocked then "Unlocked" else label,
		})
		-- silence unused
		local _ = done
	end
	return list
end

local function getTierInput(): MilestoneTierRules.TierInput
	local agg = BuildingService.computeAggregates()
	local activeRoutes = select(1, TransitService.getStatsExtras())
	local activeTrains = 0
	local riders = SaveDataService.getTotalRidership()
	if ReleaseConfig.ENABLE_TRAINS then
		local okSim, RailSimulationService = pcall(function()
			return require(script.Parent.RailSimulationService)
		end)
		if okSim and RailSimulationService then
			if RailSimulationService.getActiveCount then
				activeTrains = RailSimulationService.getActiveCount()
			end
			if RailSimulationService.getProgressionStats then
				riders = math.max(riders, RailSimulationService.getProgressionStats().totalRidership)
			end
		end
	end
	return {
		population = agg.population,
		happiness = HappinessService.get(),
		totalRidership = riders,
		hasActiveTransit = activeRoutes > 0 or activeTrains > 0,
	}
end

function ProgressionService.getHighestTier(): number
	return SaveDataService.getHighestTier()
end

function ProgressionService.checkUnlock(category: string, key: string?, extra: string?): string?
	local req = 1
	if category == "Road" then
		req = MilestoneTierRules.requiredTierForRoad(key)
	elseif category == "Station" then
		req = MilestoneTierRules.requiredTierForStation(key)
	elseif category == "Train" then
		req = MilestoneTierRules.requiredTierForTrain(key, extra)
	elseif category == "Service" then
		req = MilestoneTierRules.requiredTierForService(key)
	elseif category == "Attraction" then
		req = MilestoneTierRules.requiredTierForAttraction(key)
	end
	local ok, reason = MilestoneTierRules.isUnlocked(
		req,
		SaveDataService.getHighestTier(),
		ReleaseConfig.ENABLE_PROGRESSION_GATING,
		EconomyService.isSandboxMode()
	)
	return if ok then nil else reason
end

function ProgressionService.syncRetroactiveUnlocks()
	local synced = MilestoneTierRules.syncRetroactiveTier(SaveDataService.getHighestTier(), getTierInput())
	if synced > SaveDataService.getHighestTier() then
		SaveDataService.setHighestTier(synced)
		debugLog("[ProgressionService] Retroactive tier sync ->", synced)
	end
end

function ProgressionService.checkMilestones()
	if not grantingEnabled or not SaveDataService.isReady() then
		return
	end
	local prevTier = SaveDataService.getHighestTier()
	local nextTier = MilestoneTierRules.evaluateHighestTier(getTierInput())
	if nextTier > prevTier then
		SaveDataService.setHighestTier(nextTier)
		local def = MilestoneTierRules.getTier(nextTier)
		if def.grantMoney > 0 and not EconomyService.isSandboxMode() then
			EconomyService.addMoney(def.grantMoney, "Tier " .. tostring(nextTier) .. ": " .. def.title)
		end
		if remotes and remotes.MilestoneTierUnlocked then
			remotes.MilestoneTierUnlocked:FireAllClients({
				tier = def.tier,
				id = def.id,
				title = def.title,
				grantMoney = def.grantMoney,
				unlocksSummary = def.unlocksSummary,
			})
		end
	end
	for _, def in ProgressionConfig.MILESTONES do
		if SaveDataService.hasMilestone(def.id) then
			continue
		end
		local done = evaluate(def)
		if done then
			if SaveDataService.addUnlockedMilestone(def.id) then
				if def.rewardMoney > 0 then
					EconomyService.addMoney(def.rewardMoney, "Milestone: " .. def.title)
				end
				if remotes then
					remotes.MilestoneUnlocked:FireAllClients({
						id = def.id,
						title = def.title,
						description = def.description,
						rewardMoney = def.rewardMoney,
					})
				end
			end
		end
	end
end

function ProgressionService.onCityReady()
	grantingEnabled = true
	-- Silently unlock any tier already earned by legacy saves without double-granting cash.
	ProgressionService.syncRetroactiveUnlocks()
	-- Do NOT grant milestones on load — only check going forward
	local okG, GoalService = pcall(function()
		return require(script.Parent.GoalService)
	end)
	if okG and GoalService then
		GoalService.onCityReady()
		GoalService.resetStageTracking()
	end
end

function ProgressionService.setGranting(enabled: boolean)
	grantingEnabled = enabled
end

function ProgressionService.init(remoteMap: any)
	remotes = remoteMap
	grantingEnabled = false
	debugLog("[ProgressionService] Ready")
end

return ProgressionService
