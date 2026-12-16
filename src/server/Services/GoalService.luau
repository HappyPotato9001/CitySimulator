--!strict
--[[
	Phase 14 — optional goals evaluated from authoritative simulation state.
	Claims are one-shot (persisted via SaveDataService).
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

local GoalConfig = require(ReplicatedStorage.Shared.GoalConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local EconomyService = require(script.Parent.EconomyService)
local BuildingService = require(script.Parent.BuildingService)
local RoadService = require(script.Parent.RoadService)
local HappinessService = require(script.Parent.HappinessService)
local PublicServiceService = require(script.Parent.PublicServiceService)
local TransitService = require(script.Parent.TransitService)
local TradeService = require(script.Parent.TradeService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)

local GoalService = {}

local remotes: any = nil
local grantingEnabled = false
local lastStageId = "settlement"

-- Lazy: avoids circular require with SaveDataService → SimulationService → GoalService
local function saveData(): any
	return require(script.Parent.SaveDataService)
end

local function evaluateGoal(def: GoalConfig.GoalDef): (boolean, number, string)
	local agg = BuildingService.computeAggregates()
	local svc = PublicServiceService.getStats()
	local trade = TradeService.getStats()
	local traffic = TrafficSimulationService.getStats()
	local budget = EconomyService.getLastBudget()
	local progress = 1
	local parts = {}

	local function need(have: number, want: number, name: string, invertMax: boolean?)
		if want == nil then
			return
		end
		local p: number
		if invertMax then
			-- want is a maximum (e.g. congestion ≤ 40)
			p = if have <= want then 1 else math.clamp(want / math.max(have, 1), 0, 1)
			table.insert(parts, string.format("%s %d≤%d", name, math.floor(have), want))
		else
			p = if want <= 0 then 1 else math.clamp(have / want, 0, 1)
			table.insert(parts, string.format("%s %d/%d", name, math.floor(have), want))
		end
		progress = math.min(progress, p)
	end

	if def.requireHappiness then
		need(HappinessService.get(), def.requireHappiness, "Happy")
	end
	if def.requirePopulation then
		need(agg.population, def.requirePopulation, "Pop")
	end
	if def.requireNetIncome ~= nil then
		local net = budget.netIncome
		local ok = net >= def.requireNetIncome
		progress = math.min(progress, if ok then 1 else 0)
		table.insert(parts, string.format("Net %+.0f", net))
	end
	if def.requireCongestionMax then
		need(traffic.overallCongestion, def.requireCongestionMax, "Cong", true)
	end
	if def.requireFireCoverage then
		need(svc.fireCoverageShare * 100, def.requireFireCoverage, "Fire%")
	end
	if def.requireTradeCapacity then
		need(trade.capacity, def.requireTradeCapacity, "Trade cap")
	end
	if def.requireBusRoutes then
		local routes = select(1, TransitService.getStatsExtras())
		need(routes, def.requireBusRoutes, "Routes")
	end
	if def.requireCleanliness then
		need(svc.cleanliness, def.requireCleanliness, "Clean")
	end
	if def.requireWasteBacklogMax ~= nil then
		need(svc.wasteBacklog, def.requireWasteBacklogMax, "Waste", true)
	end

	return progress >= 1 - 1e-6, progress, table.concat(parts, " · ")
end

function GoalService.init(remoteMap: any?)
	remotes = remoteMap
	grantingEnabled = false
	lastStageId = "settlement"
	debugLog("[GoalService] Optional goals ready")
end

function GoalService.onCityReady()
	grantingEnabled = true
end

function GoalService.setGranting(enabled: boolean)
	grantingEnabled = enabled
end

function GoalService.getSnapshot(): { Types.GoalProgress }
	local list = {}
	for _, def in GoalConfig.GOALS do
		local claimed = saveData().hasClaimedGoal(def.id)
		local done, progress, label = evaluateGoal(def)
		table.insert(list, {
			id = def.id,
			title = def.title,
			description = def.description,
			category = def.category,
			rewardMoney = def.rewardMoney,
			claimed = claimed,
			complete = done or claimed,
			progress = if claimed then 1 else progress,
			progressLabel = if claimed then "Claimed" elseif done then "Ready to claim" else label,
		})
	end
	return list
end

function GoalService.claim(player: Player, goalId: string): Types.ActionResult
	local SaveDataService = saveData()
	if not grantingEnabled or not SaveDataService.isReady() then
		return { ok = false, message = "City still loading" }
	end
	if not SaveDataService.isOwner(player) then
		return { ok = false, message = "Only the city host can claim goal rewards" }
	end
	local def: GoalConfig.GoalDef? = nil
	for _, g in GoalConfig.GOALS do
		if g.id == goalId then
			def = g
			break
		end
	end
	if not def then
		return { ok = false, message = "Unknown goal" }
	end
	if SaveDataService.hasClaimedGoal(goalId) then
		return { ok = false, message = "Reward already claimed" }
	end
	local done = evaluateGoal(def)
	if not done then
		return { ok = false, message = "Goal not complete yet" }
	end
	if not SaveDataService.addClaimedGoal(goalId) then
		return { ok = false, message = "Could not record claim" }
	end
	if def.rewardMoney > 0 then
		EconomyService.addMoney(def.rewardMoney, "Goal: " .. def.title)
	end
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients("Goal complete: " .. def.title, "success")
	end
	return {
		ok = true,
		message = string.format("Claimed %s (+$%d)", def.title, def.rewardMoney),
		money = EconomyService.getMoney(),
	}
end

--- Auto-announce completion (does not auto-claim money — player claims).
function GoalService.simulationTick()
	if not grantingEnabled then
		return
	end
	-- City stage transitions
	local stage = GoalService.getCityStage()
	if stage.id ~= lastStageId then
		local prev = lastStageId
		lastStageId = stage.id
		if prev ~= "settlement" or stage.id ~= "settlement" then
			local CityEventService = require(script.Parent.CityEventService)
			if CityEventService.pushExternal then
				CityEventService.pushExternal({
					key = "stage_" .. stage.id,
					eventType = "CityStage",
					severity = "success",
					title = "City stage: " .. stage.title,
					explanation = stage.explanation,
					suggestedAction = "Review new goals in the Event Center.",
					day = 0,
				})
			end
		end
	end
end

function GoalService.getCityStage(): Types.CityStageInfo
	local agg = BuildingService.computeAggregates()
	local happy = HappinessService.get()
	local roads = RoadService.getRoadCount()
	local current = GoalConfig.CITY_STAGES[1]
	for _, s in GoalConfig.CITY_STAGES do
		if agg.population >= s.minPop and happy >= s.minHappy and roads >= s.minRoads then
			current = s
		end
	end
	return {
		id = current.id,
		title = current.title,
		population = agg.population,
		happiness = math.floor(happy + 0.5),
		roadCount = roads,
		explanation = string.format(
			"%s — pop %d, happiness %d, roads %d",
			current.title,
			agg.population,
			math.floor(happy + 0.5),
			roads
		),
	}
end

function GoalService.resetStageTracking()
	lastStageId = GoalService.getCityStage().id
end

return GoalService
