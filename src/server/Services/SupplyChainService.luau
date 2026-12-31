--!strict
--[[
	Phase 9 — aggregate industrial production & commercial consumption.
	No per-building inventories; city-wide resource stocks.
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

local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local SupplyChainService = {}

local stocks: { [string]: number } = {}
local lastProduced: { [string]: number } = {}
local lastConsumed: { [string]: number } = {}
local shortageSeverity = 0 -- 0–1
local lastSnapshot: Types.SupplyChainStats? = nil
local tickCounter = 0

local function clampStock(n: number): number
	if n ~= n or n < 0 then
		return 0
	end
	return math.min(n, EconomyConfig.MAX_RESOURCE_STOCK)
end

function SupplyChainService.init()
	stocks = {}
	lastProduced = {}
	lastConsumed = {}
	for _, id in EconomyConfig.RESOURCE_ORDER do
		stocks[id] = 80 -- starter buffer so early commercial isn't crushed
		lastProduced[id] = 0
		lastConsumed[id] = 0
	end
	shortageSeverity = 0
	lastSnapshot = nil
	tickCounter = 0
	debugLog("[SupplyChainService] Ready")
end

function SupplyChainService.getStock(id: string): number
	return stocks[id] or 0
end

function SupplyChainService.getStocks(): { [string]: number }
	return table.clone(stocks)
end

function SupplyChainService.addStock(id: string, amount: number)
	if not EconomyConfig.RESOURCES[id] then
		return
	end
	if typeof(amount) ~= "number" or amount ~= amount or math.abs(amount) == math.huge or amount <= 0 then
		return
	end
	stocks[id] = clampStock((stocks[id] or 0) + amount)
end

function SupplyChainService.takeStock(id: string, amount: number): number
	local have = stocks[id] or 0
	local take = math.min(have, math.max(0, amount))
	stocks[id] = clampStock(have - take)
	return take
end

--- Run industrial production then commercial consumption. Returns shortage 0–1.
function SupplyChainService.simulationTick(
	industrialJobs: number,
	commercialJobs: number,
	activityMult: number,
	indProdMult: number,
	consumeMult: number
): number
	tickCounter += 1
	if tickCounter % EconomyConfig.SUPPLY_TICK_INTERVAL ~= 0 then
		return shortageSeverity
	end

	activityMult = math.clamp(activityMult or 1, 0.15, 1.5)
	indProdMult = math.max(0.1, indProdMult or 1)
	consumeMult = math.max(0.1, consumeMult or 1)

	for _, id in EconomyConfig.RESOURCE_ORDER do
		lastProduced[id] = 0
		lastConsumed[id] = 0
	end

	local jobs = math.max(0, industrialJobs)
	local prodScale = jobs * activityMult * indProdMult

	for _, rule in EconomyConfig.INDUSTRIAL_OUTPUT do
		local out = rule.rate * prodScale
		if rule.input and rule.inputPer then
			local need = rule.inputPer * prodScale
			local got = SupplyChainService.takeStock(rule.input, need)
			local ratio = if need > 0 then got / need else 1
			out *= ratio
		end
		SupplyChainService.addStock(rule.resource, out)
		lastProduced[rule.resource] = (lastProduced[rule.resource] or 0) + out
	end

	local comJobs = math.max(0, commercialJobs)
	local shortSum, shortN = 0, 0
	for _, rule in EconomyConfig.COMMERCIAL_CONSUME do
		local need = rule.rate * comJobs * consumeMult
		local got = SupplyChainService.takeStock(rule.resource, need)
		lastConsumed[rule.resource] = (lastConsumed[rule.resource] or 0) + got
		if need > 0.01 then
			shortSum += 1 - (got / need)
			shortN += 1
		end
	end
	shortageSeverity = if shortN > 0 then math.clamp(shortSum / shortN, 0, 1) else 0

	lastSnapshot = SupplyChainService.getStats()
	return shortageSeverity
end

function SupplyChainService.getShortageSeverity(): number
	return shortageSeverity
end

function SupplyChainService.getStats(): Types.SupplyChainStats
	local resources = {}
	for _, id in EconomyConfig.RESOURCE_ORDER do
		local def = EconomyConfig.RESOURCES[id]
		table.insert(resources, {
			id = id,
			displayName = if def then def.displayName else id,
			stock = math.floor((stocks[id] or 0) * 10) / 10,
			produced = math.floor((lastProduced[id] or 0) * 10) / 10,
			consumed = math.floor((lastConsumed[id] or 0) * 10) / 10,
		})
	end
	return {
		resources = resources,
		shortageSeverity = math.floor(shortageSeverity * 100) / 100,
		shortageNote = if shortageSeverity > 0.35
			then "Commercial goods shortage — retail efficiency down"
			elseif shortageSeverity > 0.1 then "Tight supply on some goods"
			else "Supply chain stable",
	}
end

function SupplyChainService.getLastStats(): Types.SupplyChainStats?
	return lastSnapshot or SupplyChainService.getStats()
end

function SupplyChainService.exportState(): { [string]: number }
	return SupplyChainService.getStocks()
end

function SupplyChainService.restoreState(raw: { [string]: number }?)
	SupplyChainService.init()
	if typeof(raw) ~= "table" then
		return
	end
	for id, v in raw do
		if EconomyConfig.RESOURCES[id] and typeof(v) == "number" then
			stocks[id] = clampStock(v)
		end
	end
end

return SupplyChainService
