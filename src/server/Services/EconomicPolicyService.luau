--!strict
--[[
	Phase 9 — city specialization + mild economic event modifiers.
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

local CityDevelopmentRules = require(ReplicatedStorage.Shared.CityDevelopmentRules)
local Config = require(ReplicatedStorage.Shared.Config)
local CityProgressionRules = require(ReplicatedStorage.Shared.CityProgressionRules)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local EconomicPolicyService = {}

type ActiveEvent = {
	id: string,
	kind: string,
	title: string,
	explanation: string,
	ticksLeft: number,
	tourismMult: number?,
	indProdMult: number?,
	tradeCapacityMult: number?,
	importCostMult: number?,
	consumeMult: number?,
}

local specialization = "Balanced"
local activeEvents: { ActiveEvent } = {}
local activePolicies: { [string]: boolean } = {}
local unlockedNodes: { [string]: boolean } = {}
local grantedRank = 1
local currentCityLevel = 1
local nextEventId = 1
local remotes: any = nil

local function getSpec()
	return EconomyConfig.SPECIALIZATIONS[specialization] or EconomyConfig.SPECIALIZATIONS.Balanced
end

function EconomicPolicyService.init(remoteMap: any?)
	remotes = remoteMap
	specialization = "Balanced"
	activeEvents = {}
	activePolicies = {}
	unlockedNodes = {}
	grantedRank = 1
	currentCityLevel = 1
	nextEventId = 1
	debugLog("[EconomicPolicyService] Ready")
end

function EconomicPolicyService.setCurrentCityLevel(level: number)
	currentCityLevel = math.clamp(math.floor(level), grantedRank, #CityProgressionRules.LEVELS)
end

-- Gate only new construction. Restoring a pre-tree city must retain its assets.
function EconomicPolicyService.checkConstruction(kind: string, elevation: number?): string?
	local required = CityDevelopmentRules.requiredNode(kind, elevation)
	if required and not unlockedNodes[required.id] then
		return string.format(
			"Unlock %s in Development → %s (%d DP)",
			required.title,
			required.branch,
			required.costPoints
		)
	end
	return nil
end

function EconomicPolicyService.getDevEffects(): CityDevelopmentRules.AggregatedEffects
	return CityDevelopmentRules.aggregateEffects(unlockedNodes, activePolicies)
end

function EconomicPolicyService.isPolicyActive(policyId: string): boolean
	return activePolicies[policyId] == true
end

function EconomicPolicyService.residentialPolicy(district: Types.DistrictData?): (number, number, number)
	return CityDevelopmentRules.residentialPolicy(activePolicies, if district then district.policies else nil)
end

function EconomicPolicyService.setTaxRates(res: number, com: number, ind: number): (boolean, string?, Types.TaxRates?)
	for _, rate in { res, com, ind } do
		if
			typeof(rate) ~= "number"
			or rate ~= rate
			or math.abs(rate) == math.huge
			or rate % 1 ~= 0
			or rate < Config.TAX_RATE_MIN
			or rate > Config.TAX_RATE_MAX
		then
			return false, "Use whole percentages between 0 and 20", nil
		end
	end
	return require(script.Parent.EconomyService).setTaxRates(res, com, ind)
end

function EconomicPolicyService.togglePolicy(policyId: string): Types.ActionResult
	local def = CityDevelopmentRules.getPolicy(policyId)
	if not def then
		return { ok = false, message = "Unknown city policy" }
	end
	local enabled = not (activePolicies[policyId] == true)
	activePolicies[policyId] = if enabled then true else nil
	return {
		ok = true,
		message = def.title .. (if enabled then " enabled" else " disabled"),
	}
end

function EconomicPolicyService.unlockDevelopmentNode(nodeId: string, cityLevel: number): Types.ActionResult
	EconomicPolicyService.setCurrentCityLevel(cityLevel)
	local ok, reason = CityDevelopmentRules.canUnlock(nodeId, currentCityLevel, unlockedNodes)
	if not ok then
		return { ok = false, message = reason or "Cannot unlock development node" }
	end
	local def = CityDevelopmentRules.getNode(nodeId)
	unlockedNodes[nodeId] = true
	return {
		ok = true,
		message = "Unlocked " .. (if def then def.title else nodeId),
	}
end

function EconomicPolicyService.checkRankUpGrant(
	cityLevel: number,
	onGrant: (rank: number, amount: number, title: string) -> ()
)
	local lvl = math.clamp(math.floor(cityLevel), 1, #CityProgressionRules.LEVELS)
	EconomicPolicyService.setCurrentCityLevel(lvl)
	if lvl <= grantedRank then
		return
	end
	for rank = grantedRank + 1, lvl do
		local def = CityProgressionRules.LEVELS[rank]
		if def and def.grantMoney > 0 then
			onGrant(rank, def.grantMoney, def.title)
		end
	end
	grantedRank = lvl
end

function EconomicPolicyService.setSpecialization(id: string): Types.ActionResult
	if not EconomyConfig.SPECIALIZATIONS[id] then
		return { ok = false, message = "Unknown specialization" }
	end
	specialization = id
	local def = getSpec()
	return { ok = true, message = "Specialization: " .. def.displayName }
end

function EconomicPolicyService.getSpecialization(): string
	return specialization
end

function EconomicPolicyService.getSpecializationDef()
	return getSpec()
end

function EconomicPolicyService.getModifiers(): {
	indProdMult: number,
	comTaxMult: number,
	tourismMult: number,
	tradeCapacityMult: number,
	importCostMult: number,
	consumeMult: number,
	serviceDemandMult: number,
	pollutionHint: number,
	truckTrafficHint: number,
}
	local spec = getSpec()
	local m = {
		indProdMult = spec.indProdMult,
		comTaxMult = spec.comTaxMult,
		tourismMult = spec.tourismMult,
		tradeCapacityMult = spec.tradeCapacityMult,
		importCostMult = 1,
		consumeMult = 1,
		serviceDemandMult = spec.serviceDemandMult,
		pollutionHint = spec.pollutionHint,
		truckTrafficHint = spec.truckTrafficHint,
	}
	for _, ev in activeEvents do
		if ev.tourismMult then
			m.tourismMult *= ev.tourismMult
		end
		if ev.indProdMult then
			m.indProdMult *= ev.indProdMult
		end
		if ev.tradeCapacityMult then
			m.tradeCapacityMult *= ev.tradeCapacityMult
		end
		if ev.importCostMult then
			m.importCostMult *= ev.importCostMult
		end
		if ev.consumeMult then
			m.consumeMult *= ev.consumeMult
		end
	end
	local dev = EconomicPolicyService.getDevEffects()
	m.indProdMult *= dev.indProdMult
	m.comTaxMult *= dev.comTaxMult
	m.tradeCapacityMult *= dev.tradeCapMult
	return m
end

local function pickEventKind(): string?
	local total = 0
	for _, def in EconomyConfig.EVENTS do
		total += def.weight
	end
	if total <= 0 then
		return nil
	end
	local r = math.random() * total
	for kind, def in EconomyConfig.EVENTS do
		r -= def.weight
		if r <= 0 then
			return kind
		end
	end
	return nil
end

function EconomicPolicyService.tickEvents(_day: number)
	-- Expire
	for i = #activeEvents, 1, -1 do
		activeEvents[i].ticksLeft -= 1
		if activeEvents[i].ticksLeft <= 0 then
			local ended = activeEvents[i]
			table.remove(activeEvents, i)
			if remotes and remotes.Notify then
				remotes.Notify:FireAllClients(ended.title .. " ended", "info")
			end
		end
	end

	if #activeEvents >= 2 then
		return
	end
	if math.random() > EconomyConfig.EVENT_CHANCE_PER_TICK then
		return
	end
	local kind = pickEventKind()
	if not kind then
		return
	end
	-- Don't stack same kind
	for _, ev in activeEvents do
		if ev.kind == kind then
			return
		end
	end
	local def = EconomyConfig.EVENTS[kind]
	local ev: ActiveEvent = {
		id = "eco" .. tostring(nextEventId),
		kind = kind,
		title = def.title,
		explanation = def.explanation,
		ticksLeft = math.clamp(def.duration, 2, EconomyConfig.EVENT_MAX_DURATION),
		tourismMult = def.tourismMult,
		indProdMult = def.indProdMult,
		tradeCapacityMult = def.tradeCapacityMult,
		importCostMult = def.importCostMult,
		consumeMult = def.consumeMult,
	}
	nextEventId += 1
	table.insert(activeEvents, ev)
	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients(ev.title .. " — " .. ev.explanation, "warning")
	end
end

function EconomicPolicyService.getActiveEvents(): {
	{
		id: string,
		kind: string,
		title: string,
		explanation: string,
		ticksLeft: number,
	}
}
	local list = {}
	for _, ev in activeEvents do
		table.insert(list, {
			id = ev.id,
			kind = ev.kind,
			title = ev.title,
			explanation = ev.explanation,
			ticksLeft = ev.ticksLeft,
		})
	end
	return list
end

function EconomicPolicyService.getSnapshot(): Types.EconomyPolicySnapshot
	local spec = getSpec()
	local unlockedList = {}
	for id, active in unlockedNodes do
		if active then
			table.insert(unlockedList, id)
		end
	end
	table.sort(unlockedList)
	local policiesCopy: { [string]: boolean } = {}
	for id, active in activePolicies do
		if active then
			policiesCopy[id] = true
		end
	end
	local totalPts = CityDevelopmentRules.totalPointsForLevel(currentCityLevel)
	local availPts = CityDevelopmentRules.availablePoints(currentCityLevel, unlockedNodes)
	return {
		specialization = specialization,
		specializationName = spec.displayName,
		specializationDescription = spec.description,
		activeEvents = EconomicPolicyService.getActiveEvents(),
		modifiers = EconomicPolicyService.getModifiers(),
		cityPolicies = policiesCopy,
		unlockedNodes = unlockedList,
		grantedRank = grantedRank,
		devPointsTotal = totalPts,
		devPointsAvailable = availPts,
	}
end

function EconomicPolicyService.exportState(): {
	specialization: string,
	cityPolicies: { [string]: boolean }?,
	unlockedNodes: { string }?,
	grantedRank: number?,
}
	local out: {
		specialization: string,
		cityPolicies: { [string]: boolean }?,
		unlockedNodes: { string }?,
		grantedRank: number?,
	} =
		{ specialization = specialization }

	local policiesOut: { [string]: boolean } = {}
	local hasPol = false
	for id, active in activePolicies do
		if active then
			policiesOut[id] = true
			hasPol = true
		end
	end
	if hasPol then
		out.cityPolicies = policiesOut
	end

	local nodesOut = {}
	for id, active in unlockedNodes do
		if active then
			table.insert(nodesOut, id)
		end
	end
	if #nodesOut > 0 then
		table.sort(nodesOut)
		out.unlockedNodes = nodesOut
	end

	if grantedRank > 1 then
		out.grantedRank = grantedRank
	end
	return out
end

function EconomicPolicyService.restoreState(raw: any)
	activePolicies = {}
	unlockedNodes = {}
	grantedRank = 1
	currentCityLevel = 1
	if typeof(raw) == "table" then
		if typeof(raw.specialization) == "string" and EconomyConfig.SPECIALIZATIONS[raw.specialization] then
			specialization = raw.specialization
		else
			specialization = "Balanced"
		end
		if typeof(raw.cityPolicies) == "table" then
			for id, enabled in raw.cityPolicies do
				if typeof(id) == "string" and enabled == true and CityDevelopmentRules.getPolicy(id) then
					activePolicies[id] = true
				end
			end
		end
		if typeof(raw.unlockedNodes) == "table" then
			for _, id in raw.unlockedNodes do
				if typeof(id) == "string" and CityDevelopmentRules.getNode(id) then
					unlockedNodes[id] = true
				end
			end
		end
		if
			typeof(raw.grantedRank) == "number"
			and raw.grantedRank == raw.grantedRank
			and math.abs(raw.grantedRank) ~= math.huge
		then
			grantedRank = math.clamp(math.floor(raw.grantedRank), 1, #CityProgressionRules.LEVELS)
			currentCityLevel = grantedRank
		end
	else
		specialization = "Balanced"
	end
	activeEvents = {} -- events are transient
end

return EconomicPolicyService
