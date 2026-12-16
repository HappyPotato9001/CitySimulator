--!strict
--[[
	Phase 6E / 14 — city events derived from real simulation state.
	Server-authoritative; cooldowns prevent spam. Transient (not saved).
	Phase 14: service capacity, weather, incident mirror, resolved history, event center.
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

local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local CityEventService = {}

local tickId = 0
local nextEventId = 1
local active: { Types.CityEvent } = {}
local resolvedHistory: { Types.CityEvent } = {}
local cooldownUntil: { [string]: number } = {} -- key → tickId
local lastPopMilestone = 0
local remotes: any = nil
local MAX_HISTORY = 24

local function severityRank(s: Types.CityEventSeverity): number
	if s == "critical" then
		return 3
	elseif s == "warning" then
		return 2
	elseif s == "success" then
		return 1
	end
	return 0
end

local function archive(ev: Types.CityEvent)
	local copy = table.clone(ev)
	copy.status = "resolved"
	table.insert(resolvedHistory, 1, copy)
	while #resolvedHistory > MAX_HISTORY do
		table.remove(resolvedHistory)
	end
end

local function tryPush(ev: Types.CityEvent): boolean
	local untilTick = cooldownUntil[ev.key]
	if untilTick and tickId < untilTick then
		return false
	end
	cooldownUntil[ev.key] = tickId + SimulationConfig.EVENT_COOLDOWN_TICKS

	-- Replace older same-key event if present
	for i = #active, 1, -1 do
		if active[i].key == ev.key then
			table.remove(active, i)
		end
	end
	ev.status = ev.status or "active"
	table.insert(active, 1, ev)
	while #active > SimulationConfig.EVENT_MAX_ACTIVE do
		local dropped = table.remove(active)
		if dropped then
			archive(dropped)
		end
	end

	if remotes and remotes.Notify then
		local kind = if ev.severity == "critical" or ev.severity == "warning"
			then ev.severity
			elseif ev.severity == "success" then "success"
			else "info"
		remotes.Notify:FireAllClients(ev.title .. " — " .. ev.explanation, kind)
	end
	return true
end

local function pushNew(partial: {
	key: string,
	eventType: string,
	severity: Types.CityEventSeverity,
	title: string,
	explanation: string,
	suggestedAction: string,
	day: number,
	x: number?,
	z: number?,
	category: string?,
	sourceId: string?,
	status: string?,
})
	local ev: Types.CityEvent = {
		id = string.format("ev%d", nextEventId),
		key = partial.key,
		eventType = partial.eventType,
		severity = partial.severity,
		title = partial.title,
		explanation = partial.explanation,
		suggestedAction = partial.suggestedAction,
		tick = tickId,
		day = partial.day,
		x = partial.x,
		z = partial.z,
		category = partial.category or partial.eventType,
		sourceId = partial.sourceId,
		status = partial.status or "active",
	}
	if tryPush(ev) then
		nextEventId += 1
	end
end

function CityEventService.pushExternal(partial: {
	key: string,
	eventType: string,
	severity: Types.CityEventSeverity,
	title: string,
	explanation: string,
	suggestedAction: string,
	day: number,
	x: number?,
	z: number?,
})
	pushNew(partial)
end

function CityEventService.init(remoteMap: any?)
	remotes = remoteMap
	tickId = 0
	nextEventId = 1
	active = {}
	resolvedHistory = {}
	cooldownUntil = {}
	lastPopMilestone = 0
	debugLog("[CityEventService] Ready (Phase 14 event center)")
end

function CityEventService.reset()
	tickId = 0
	nextEventId = 1
	active = {}
	resolvedHistory = {}
	cooldownUntil = {}
	lastPopMilestone = 0
end

function CityEventService.getActive(): { Types.CityEvent }
	local copy = {}
	for _, e in active do
		table.insert(copy, e)
	end
	return copy
end

function CityEventService.getHistory(): { Types.CityEvent }
	local copy = {}
	for _, e in resolvedHistory do
		table.insert(copy, e)
	end
	return copy
end

function CityEventService.dismiss(eventId: string): boolean
	for i = #active, 1, -1 do
		if active[i].id == eventId then
			archive(active[i])
			table.remove(active, i)
			return true
		end
	end
	return false
end

function CityEventService.getById(eventId: string): Types.CityEvent?
	for _, e in active do
		if e.id == eventId then
			return e
		end
	end
	return nil
end

--- Unified inbox for Event Center UI (active events + live incidents + weather).
function CityEventService.buildEventCenter(snapshot: Types.CityStateSnapshot): Types.EventCenterPayload
	local entries: { Types.EventCenterEntry } = {}
	for _, ev in active do
		table.insert(entries, {
			id = ev.id,
			kind = "CityEvent",
			severity = ev.severity,
			title = ev.title,
			explanation = ev.explanation,
			suggestedAction = ev.suggestedAction,
			status = ev.status or "active",
			category = ev.category or ev.eventType,
			x = ev.x,
			z = ev.z,
			day = ev.day,
		})
	end
	if snapshot.incidents then
		for _, inc in snapshot.incidents do
			if inc.state ~= "Resolved" then
				local sev: Types.CityEventSeverity = if inc.severity >= 0.7
					then "critical"
					elseif inc.severity >= 0.4 then "warning"
					else "info"
				local statusNote = if inc.state == "Responding"
					then "Unit dispatched"
					elseif inc.state == "OnScene" then "On scene"
					elseif inc.stationId then "Assigned"
					else "Awaiting dispatch"
				if not inc.vehicleId and inc.state == "Active" then
					statusNote = "No route / unit available"
				end
				table.insert(entries, {
					id = inc.id,
					kind = "Incident",
					severity = sev,
					title = inc.kind .. " incident",
					explanation = string.format(
						"%s at (%d,%d) — %s (severity %.0f%%)",
						inc.kind,
						inc.x,
						inc.z,
						statusNote,
						inc.severity * 100
					),
					suggestedAction = if not inc.vehicleId
						then "Build a nearer station or improve road access."
						else "Wait for response unit to finish.",
					status = string.lower(inc.state),
					category = "Emergency",
					x = inc.x,
					z = inc.z,
					day = snapshot.day,
				})
			end
		end
	end
	if snapshot.activeDisaster and snapshot.activeDisaster ~= "" then
		table.insert(entries, {
			id = "disaster",
			kind = "Disaster",
			severity = "critical",
			title = "Active disaster",
			explanation = tostring(snapshot.activeDisaster),
			suggestedAction = "Protect services and restore utilities after the event.",
			status = "active",
			category = "Disaster",
			day = snapshot.day,
		})
	end
	local env = snapshot.environment
	if env and (env.weatherId == "Storm" or env.weatherId == "HeavyRain" or env.weatherId == "Fog") then
		local effects = {}
		if env.roadSpeedMult and env.roadSpeedMult < 0.95 then
			table.insert(effects, string.format("roads ×%.2f", env.roadSpeedMult))
		end
		table.insert(entries, {
			id = "weather_" .. (env.weatherId or "wx"),
			kind = "Weather",
			severity = if env.weatherId == "Storm" then "warning" else "info",
			title = "Weather: " .. (env.weatherName or env.weatherId or "?"),
			explanation = if #effects > 0
				then "Active effects: " .. table.concat(effects, ", ")
				else "Adverse conditions affecting travel and tourism.",
			suggestedAction = "Expect slower traffic; tourism may dip until weather clears.",
			status = "active",
			category = "Weather",
			day = snapshot.day,
		})
	end

	table.sort(entries, function(a, b)
		return severityRank(a.severity) > severityRank(b.severity)
	end)

	local history = {}
	for i = 1, math.min(12, #resolvedHistory) do
		local ev = resolvedHistory[i]
		table.insert(history, {
			id = ev.id,
			kind = "CityEvent",
			severity = ev.severity,
			title = ev.title,
			explanation = ev.explanation,
			suggestedAction = ev.suggestedAction,
			status = "resolved",
			category = ev.category or ev.eventType,
			x = ev.x,
			z = ev.z,
			day = ev.day,
		})
	end

	return {
		active = entries,
		history = history,
		activeCount = #entries,
	}
end

function CityEventService.evaluate(snapshot: Types.CityStateSnapshot)
	tickId += 1
	local agg = snapshot.aggregates
	local budget = snapshot.budget
	local util = snapshot.utilities
	local traffic = snapshot.traffic
	local svc = snapshot.services

	-- Population milestones
	local step = SimulationConfig.EVENT_POP_MILESTONE_STEP
	if agg.population > 0 then
		local milestone = math.floor(agg.population / step) * step
		if milestone >= step and milestone > lastPopMilestone then
			lastPopMilestone = milestone
			pushNew({
				key = "pop_" .. tostring(milestone),
				eventType = "PopulationMilestone",
				category = "Milestone",
				severity = "success",
				title = "Population milestone",
				explanation = string.format("City population reached %d.", milestone),
				suggestedAction = "Zone more housing and jobs to sustain growth.",
				day = snapshot.day,
			})
		end
	end

	-- Unemployment
	if agg.availableWorkers >= 8 then
		local ratio = agg.unemployment / math.max(agg.availableWorkers, 1)
		if ratio >= SimulationConfig.EVENT_UNEMPLOYMENT_RATIO then
			pushNew({
				key = "unemployment",
				eventType = "EmploymentShortage",
				category = "Economy",
				severity = "warning",
				title = "High unemployment",
				explanation = string.format(
					"%d of %d workers lack jobs (%.0f%%).",
					agg.unemployment,
					agg.availableWorkers,
					ratio * 100
				),
				suggestedAction = "Zone commercial/industrial or lower job taxes.",
				day = snapshot.day,
			})
		end
	end

	-- Vacant jobs with workers available
	if agg.vacantJobs >= 10 and agg.unemployment <= 2 and agg.availableWorkers > 0 then
		pushNew({
			key = "labor_shortage",
			eventType = "LaborShortage",
			category = "Economy",
			severity = "info",
			title = "Labor shortage",
			explanation = string.format("%d job openings with few unemployed workers.", agg.vacantJobs),
			suggestedAction = "Expand residential zoning near workplaces.",
			day = snapshot.day,
		})
	end

	-- Demand spikes
	local d = snapshot.demand
	if d.residential >= 75 then
		pushNew({
			key = "demand_res",
			eventType = "DemandSpike",
			category = "Demand",
			severity = "info",
			title = "High residential demand",
			explanation = snapshot.demandReasons.residential,
			suggestedAction = "Zone more residential lots with road access.",
			day = snapshot.day,
		})
	end
	if d.commercial >= 75 then
		pushNew({
			key = "demand_com",
			eventType = "DemandSpike",
			category = "Demand",
			severity = "info",
			title = "High commercial demand",
			explanation = snapshot.demandReasons.commercial,
			suggestedAction = "Zone shops near residential areas.",
			day = snapshot.day,
		})
	end
	if d.industrial >= 75 then
		pushNew({
			key = "demand_ind",
			eventType = "DemandSpike",
			category = "Demand",
			severity = "info",
			title = "High industrial demand",
			explanation = snapshot.demandReasons.industrial,
			suggestedAction = "Zone industry with road and utility access.",
			day = snapshot.day,
		})
	end

	-- Budget deficit
	if budget and budget.netIncome <= SimulationConfig.EVENT_DEFICIT_NET then
		pushNew({
			key = "deficit",
			eventType = "BudgetDeficit",
			category = "Economy",
			severity = "critical",
			title = "Budget deficit",
			explanation = string.format("Net %+.0f / tick — expenses exceed income.", budget.netIncome),
			suggestedAction = "Raise taxes carefully or reduce services/maintenance load.",
			day = snapshot.day,
		})
	end

	-- Utility shortages
	if util then
		local function utilAlert(kind: string, stats: Types.UtilityNetworkStats)
			if stats.unsupplied >= SimulationConfig.EVENT_UTILITY_UNSUPPLIED_MIN then
				pushNew({
					key = "util_" .. kind,
					eventType = "UtilityShortage",
					category = "Utilities",
					severity = "warning",
					title = kind .. " shortage",
					explanation = string.format(
						"%d buildings under-supplied (demand %.0f / gen %.0f).",
						stats.unsupplied,
						stats.demand,
						stats.generation
					),
					suggestedAction = "Add " .. string.lower(kind) .. " capacity or extend the network.",
					day = snapshot.day,
				})
			end
		end
		utilAlert("Power", util.power)
		utilAlert("Water", util.water)
		utilAlert("Sewage", util.sewage)
	end

	-- Traffic congestion
	if traffic and traffic.overallCongestion >= SimulationConfig.EVENT_CONGESTION_THRESHOLD then
		pushNew({
			key = "congestion",
			eventType = "TrafficCongestion",
			category = "Traffic",
			severity = "warning",
			title = "Heavy traffic",
			explanation = string.format(
				"Overall congestion %d%% across %d segments.",
				traffic.overallCongestion,
				traffic.congestedSegments
			),
			suggestedAction = "Add roads, bus routes, or balance jobs vs housing.",
			day = snapshot.day,
		})
	end

	-- Abandoned buildings
	if agg.abandonedCount >= 3 and agg.buildingCount > 0 then
		local share = agg.abandonedCount / agg.buildingCount
		if share >= 0.12 then
			pushNew({
				key = "abandoned",
				eventType = "AbandonmentWave",
				category = "Housing",
				severity = "warning",
				title = "Buildings abandoned",
				explanation = string.format(
					"%d abandoned buildings (%.0f%% of stock).",
					agg.abandonedCount,
					share * 100
				),
				suggestedAction = "Improve demand, happiness, utilities, and road access.",
				day = snapshot.day,
			})
		end
	end

	-- Phase 14 — public service capacity
	if svc and agg.buildingCount >= 8 then
		if svc.fireCoverageShare < 0.35 and agg.population >= 30 then
			pushNew({
				key = "svc_fire",
				eventType = "ServiceCapacity",
				category = "Services",
				severity = "warning",
				title = "Low fire coverage",
				explanation = string.format(
					"Only %.0f%% of buildings covered by fire service.",
					svc.fireCoverageShare * 100
				),
				suggestedAction = "Place Fire Stations near dense residential areas.",
				day = snapshot.day,
			})
		end
		if svc.healthcareCoverageShare < 0.35 and agg.population >= 40 then
			pushNew({
				key = "svc_health",
				eventType = "ServiceCapacity",
				category = "Services",
				severity = "warning",
				title = "Healthcare gaps",
				explanation = string.format(
					"Healthcare covers %.0f%% of buildings (quality %d).",
					svc.healthcareCoverageShare * 100,
					math.floor(svc.healthcareQuality)
				),
				suggestedAction = "Add a Clinic or Hospital with road access.",
				day = snapshot.day,
			})
		end
		if svc.wasteBacklog >= 40 then
			pushNew({
				key = "svc_waste",
				eventType = "ServiceCapacity",
				category = "Services",
				severity = "warning",
				title = "Waste backlog",
				explanation = string.format(
					"Backlog %.0f (processed %.0f / generated %.0f).",
					svc.wasteBacklog,
					svc.wasteProcessed,
					svc.wasteGenerated
				),
				suggestedAction = "Build waste facilities or raise Waste budget.",
				day = snapshot.day,
			})
		end
		if svc.educationCoverageShare < 0.3 and agg.population >= 50 then
			pushNew({
				key = "svc_edu",
				eventType = "ServiceCapacity",
				category = "Services",
				severity = "info",
				title = "Education underserved",
				explanation = string.format(
					"Education coverage %.0f%% · skill level %d.",
					svc.educationCoverageShare * 100,
					math.floor(svc.educationLevel)
				),
				suggestedAction = "Place schools near residential districts.",
				day = snapshot.day,
			})
		end
	end

	-- Regional trade missing for larger cities
	local trade = snapshot.trade
	if trade and trade.capacity <= 0 and agg.population >= 60 then
		pushNew({
			key = "no_trade",
			eventType = "RegionalLink",
			category = "Regional",
			severity = "info",
			title = "No regional trade link",
			explanation = "City has no operational regional gate — imports/exports idle.",
			suggestedAction = "Place a Regional Gate (Tourism toolbar) on an edge road.",
			day = snapshot.day,
		})
	end

	-- Weather storm alert (deduped by cooldown)
	local env = snapshot.environment
	if env and env.weatherId == "Storm" then
		pushNew({
			key = "wx_storm",
			eventType = "SevereWeather",
			category = "Weather",
			severity = "warning",
			title = "Severe storm",
			explanation = "Storm reducing road speeds and tourism.",
			suggestedAction = "Expect delays; avoid expanding traffic-sensitive routes now.",
			day = snapshot.day,
		})
	end

	-- Undispatched incidents
	if snapshot.incidents then
		for _, inc in snapshot.incidents do
			if inc.state == "Active" and not inc.vehicleId and inc.ticksActive >= 2 then
				pushNew({
					key = "nodispatch_" .. inc.kind,
					eventType = "DispatchFailure",
					category = "Emergency",
					severity = "critical",
					title = "Cannot dispatch " .. inc.kind,
					explanation = string.format("No suitable unit/route for %s at (%d,%d).", inc.kind, inc.x, inc.z),
					suggestedAction = "Add stations, restore road access, or clear congestion.",
					day = snapshot.day,
					x = inc.x,
					z = inc.z,
					sourceId = inc.id,
				})
			end
		end
	end

	table.sort(active, function(a, b)
		return severityRank(a.severity) > severityRank(b.severity)
	end)
end

return CityEventService
