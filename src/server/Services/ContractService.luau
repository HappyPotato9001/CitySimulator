--!strict
--[[
	Server-authoritative rotating active contracts and co-op reward payouts.
	Gated by ReleaseConfig.ENABLE_CONTRACTS_AND_RUSH_HOUR (safe default false).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ContractRules = require(ReplicatedStorage.Shared.ContractRules)
local Log = require(ReplicatedStorage.Shared.Log)
local RailDriverRules = require(ReplicatedStorage.Shared.RailDriverRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)

local ContractService = {}

local remotes: any = nil
local activeContracts: { ContractRules.ActiveContract } = ContractRules.pickInitialContracts()
local rotationSeed = 1
local startPopulation: number? = nil
local onTimeStops = 0
local maxPerfectStreak = 0
local rainRushStops = 0
local happyTicks = 0
local totalPassengers = 0
local driverXpByUserId: { [number]: number } = {}
local hooksConnected = false

local function awardDriverXp(player: Player?, xpGain: number)
	if not player or xpGain <= 0 then
		return
	end
	local uid = player.UserId
	local nextXp = (driverXpByUserId[uid] or 0) + math.floor(xpGain)
	driverXpByUserId[uid] = nextXp
	player:SetAttribute("DriverXp", nextXp)
	player:SetAttribute("DriverRank", RailDriverRules.driverRankForXp(nextXp))
end

local function broadcast()
	if remotes and remotes.ContractUpdated then
		remotes.ContractUpdated:FireAllClients({
			enabled = ReleaseConfig.ENABLE_CONTRACTS_AND_RUSH_HOUR,
			contracts = activeContracts,
		})
	end
end

local function completeContract(contract: ContractRules.ActiveContract, triggerPlayer: Player?)
	local okEcon, EconomyService = pcall(function()
		return require(script.Parent.EconomyService)
	end)
	if okEcon and EconomyService and EconomyService.addMoney and contract.rewardMoney > 0 then
		EconomyService.addMoney(contract.rewardMoney, "Contract: " .. contract.title)
	end
	if contract.rewardDriverXp > 0 then
		if triggerPlayer then
			awardDriverXp(triggerPlayer, contract.rewardDriverXp)
		else
			for _, p in Players:GetPlayers() do
				if p:GetAttribute("IsTrainDriver") == true then
					awardDriverXp(p, contract.rewardDriverXp)
				end
			end
		end
	end
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients(
			string.format("Contract complete: %s (+$%d)", contract.title, contract.rewardMoney),
			"success"
		)
	end
	rotationSeed += 1
	activeContracts = ContractRules.replaceCompleted(activeContracts, contract.id, rotationSeed)
	if remotes and remotes.ContractUpdated then
		remotes.ContractUpdated:FireAllClients({
			enabled = ReleaseConfig.ENABLE_CONTRACTS_AND_RUSH_HOUR,
			completedTitle = contract.title,
			rewardMoney = contract.rewardMoney,
			contracts = activeContracts,
		})
	end
end

local function metricValue(metric: ContractRules.ContractMetric, citySnap: any?): number
	if metric == "onTimeStops" then
		return onTimeStops
	elseif metric == "perfectStopStreak" then
		return maxPerfectStreak
	elseif metric == "rainRushHourStops" then
		return rainRushStops
	elseif metric == "passengersCarried" then
		return if citySnap and typeof(citySnap.passengersCarried) == "number"
			then citySnap.passengersCarried
			else totalPassengers
	elseif metric == "stationsBuilt" then
		return if citySnap and typeof(citySnap.stationsBuilt) == "number" then citySnap.stationsBuilt else 0
	elseif metric == "districtsConnectedByRail" then
		return if citySnap and typeof(citySnap.districtsConnectedByRail) == "number"
			then citySnap.districtsConnectedByRail
			else 0
	elseif metric == "populationDelta" then
		if citySnap and typeof(citySnap.population) == "number" then
			if startPopulation == nil then
				startPopulation = citySnap.population
			end
			return math.max(0, citySnap.population - (startPopulation :: number))
		end
		return 0
	elseif metric == "happyTickCount" then
		return happyTicks
	end
	return 0
end

local function evaluateAll(citySnap: any?, triggerPlayer: Player?)
	if not ReleaseConfig.ENABLE_CONTRACTS_AND_RUSH_HOUR then
		return
	end
	local changed = false
	local completed: { ContractRules.ActiveContract } = {}
	for i, c in activeContracts do
		local val = metricValue(c.metric, citySnap)
		local updated, justCompleted = ContractRules.evaluateProgress(c, val)
		if updated.progress ~= c.progress or updated.completed ~= c.completed then
			changed = true
		end
		activeContracts[i] = updated
		if justCompleted then
			table.insert(completed, updated)
		end
	end
	for _, c in completed do
		completeContract(c, triggerPlayer)
	end
	if changed and #completed == 0 then
		broadcast()
	end
end

function ContractService.init(remoteMap: any)
	remotes = remoteMap
	activeContracts = ContractRules.pickInitialContracts()
	rotationSeed = 1
	startPopulation = nil
	onTimeStops = 0
	maxPerfectStreak = 0
	rainRushStops = 0
	happyTicks = 0
	totalPassengers = 0
	table.clear(driverXpByUserId)
	if not hooksConnected then
		hooksConnected = true
		Players.PlayerRemoving:Connect(function(player)
			driverXpByUserId[player.UserId] = nil
		end)
	end
	Log.debug("[ContractService] Ready")
end

function ContractService.getActiveContracts(): { ContractRules.ActiveContract }
	return table.clone(activeContracts)
end

function ContractService.awardDriverXp(player: Player?, xpGain: number)
	awardDriverXp(player, xpGain)
end

function ContractService.getDriverXp(player: Player): number
	return driverXpByUserId[player.UserId] or 0
end

function ContractService.recordDriverStop(
	player: Player?,
	scorecard: RailDriverRules.ArrivalScorecard,
	hazardousWeather: boolean
)
	if scorecard.onTime then
		onTimeStops += 1
	end
	if scorecard.nextStreak > maxPerfectStreak then
		maxPerfectStreak = scorecard.nextStreak
	end
	if hazardousWeather and scorecard.smoothBraking then
		rainRushStops += 1
	end
	evaluateAll(nil, player)
end

function ContractService.simulationTick(citySnap: {
	population: number?,
	happiness: number?,
	stationsBuilt: number?,
	districtsConnectedByRail: number?,
	passengersCarried: number?,
})
	if typeof(citySnap.happiness) == "number" and citySnap.happiness >= 60 then
		happyTicks += 1
	end
	if typeof(citySnap.passengersCarried) == "number" then
		totalPassengers = math.max(totalPassengers, math.floor(citySnap.passengersCarried))
	end
	evaluateAll(citySnap, nil)
end

return ContractService
