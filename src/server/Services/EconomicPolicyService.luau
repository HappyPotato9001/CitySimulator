--!strict
--[[
	Phase 9 — city specialization + mild economic event modifiers.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local nextEventId = 1
local remotes: any = nil

local function getSpec()
	return EconomyConfig.SPECIALIZATIONS[specialization] or EconomyConfig.SPECIALIZATIONS.Balanced
end

function EconomicPolicyService.init(remoteMap: any?)
	remotes = remoteMap
	specialization = "Balanced"
	activeEvents = {}
	nextEventId = 1
	print("[EconomicPolicyService] Ready")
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

function EconomicPolicyService.tickEvents(day: number)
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
	return {
		specialization = specialization,
		specializationName = spec.displayName,
		specializationDescription = spec.description,
		activeEvents = EconomicPolicyService.getActiveEvents(),
		modifiers = EconomicPolicyService.getModifiers(),
	}
end

function EconomicPolicyService.exportState(): { specialization: string }
	return { specialization = specialization }
end

function EconomicPolicyService.restoreState(raw: any)
	if
		typeof(raw) == "table"
		and typeof(raw.specialization) == "string"
		and EconomyConfig.SPECIALIZATIONS[raw.specialization]
	then
		specialization = raw.specialization
	else
		specialization = "Balanced"
	end
	activeEvents = {} -- events are transient
end

return EconomicPolicyService
