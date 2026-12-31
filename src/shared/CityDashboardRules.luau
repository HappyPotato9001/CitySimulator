--!strict
--[[
	Pure city dashboard calculations: tax sentiment, steppers, income/expense shares,
	top factor extraction, and 20-view live Info View summaries.
	Zero Roblox APIs so Lune tests validate directly.
]]

local CityDashboardRules = {}

local function estimateSkilledPct(educationLevel: number): number
	local e = math.clamp(educationLevel, 0, 100) / 100
	local highlyShare = math.clamp((e - 0.35) * 0.52, 0, 0.34)
	local wellShare = math.clamp((e - 0.12) * 0.58, 0, 0.38)
	local educatedShare = math.clamp(0.18 + e * 0.45 - highlyShare * 0.35, 0.10, 0.55)
	local usedShare = highlyShare + wellShare + educatedShare
	if usedShare > 1 then
		highlyShare /= usedShare
		wellShare /= usedShare
	end
	return math.floor(math.clamp(wellShare + highlyShare, 0, 1) * 100 + 0.5)
end

local function estimateLivingStandard(landValue: number, employmentRate: number, avgTax: number): string
	local score = math.clamp(
		(math.clamp(landValue, 0, 100) / 100) * 0.45
			+ math.clamp(employmentRate, 0, 1) * 0.40
			+ math.clamp((14 - math.clamp(avgTax, 0, 20)) / 14, 0, 1) * 0.15,
		0,
		1
	)
	if score >= 0.78 then
		return "Affluent"
	elseif score >= 0.62 then
		return "Prosperous"
	elseif score >= 0.45 then
		return "Comfortable"
	elseif score >= 0.28 then
		return "Modest"
	end
	return "Struggling"
end

-- The city bar reserves 132 pixels for margins, the menu and its gap. At
-- compact widths, give money the widest share so large balances remain readable.
function CityDashboardRules.hudLayout(width: number): (boolean, boolean, boolean, boolean)
	local space = math.max(0, width - 132)
	local identity = space >= 610
	local weather = space >= 775
	local speeds = space >= 982
	return not identity, identity, weather, speeds
end

export type Tone = "success" | "info" | "neutral" | "warning" | "danger"

export type TaxSentiment = {
	label: string,
	tone: Tone,
}

export type InfoViewDef = {
	id: string,
	shortLabel: string,
	title: string,
	category: string,
	lowLabel: string,
	highLabel: string,
}

export type InfoViewSummary = {
	id: string,
	title: string,
	category: string,
	meter01: number,
	meterLabel: string,
	lowLabel: string,
	highLabel: string,
	detail: string,
}

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

local networks = {
	{ key = "power", name = "Power", link = "power lines", facility = "power generation" },
	{ key = "water", name = "Water", link = "water pipes", facility = "water supply" },
	{ key = "sewage", name = "Sewage", link = "sewage pipes", facility = "sewage treatment" },
}

function CityDashboardRules.growthReading(state: any)
	local housing = state.aggregates or {}
	local vacancies = cleanNum(housing.residentialVacant, 0)
	local seekers = cleanNum(state.unemployment, 0)
	local openings = cleanNum(state.vacantJobs, 0)
	local congestion = cleanNum(state.traffic and state.traffic.overallCongestion, 0)
	local advice = "Housing and jobs are in balance. Check demand before expanding."
	if state.roadCount == 0 then
		advice = "Lay a local street to give your first homes road access."
	elseif state.residentialZoneCount == 0 and state.population == 0 then
		advice = "Paint residential lots along a street to attract your first residents."
	elseif seekers > 0 and openings > 0 then
		advice = "Jobs are open while residents need work. Inspect workplaces for service and access problems."
	elseif seekers > 0 then
		advice = "Workers need jobs. Zone shops or industry on serviced streets."
	elseif openings > 0 and vacancies == 0 then
		advice = "Employers need workers and housing is full. Add apartments near jobs."
	elseif openings > 0 then
		advice = "Housing has room for new workers. Check residential demand and access to jobs."
	elseif congestion >= 60 then
		advice = "Open Traffic & Transit and inspect the busiest road before adding more traffic."
	elseif state.population == 0 then
		advice = "Inspect an empty residential lot for the next step toward move-in."
	end
	local largestGap = 0
	for _, network in networks do
		local stats = state.utilities and state.utilities[network.key]
		if stats and stats.demand > 0 then
			local missing = math.max(0, stats.demand - stats.supplied)
			local gap = missing / stats.demand
			if gap > largestGap then
				largestGap = gap
				local action = if stats.disconnectedBuildings > 0
					then "Connect " .. network.link .. " to unserved buildings."
					elseif stats.generation < stats.demand then "Expand " .. network.facility .. "."
					else "Check the " .. network.key .. " network for isolated sections."
				advice = string.format("%s meets %.0f%% of demand. %s", network.name, 100 * (1 - gap), action)
			end
		end
	end
	return {
		tick = state.tickId or 0,
		day = state.day,
		population = state.population,
		vacancies = vacancies,
		seekers = seekers,
		openings = openings,
		congestion = math.round(congestion),
		issues = housing.serviceIssues or {},
		advice = advice,
	}
end

export type GrowthReading = typeof(CityDashboardRules.growthReading({}))

function CityDashboardRules.growthComparison(current: GrowthReading, baseline: GrowthReading?): string
	local values = string.format(
		"%d housing spaces free · %d seeking work · %d jobs open",
		current.vacancies,
		current.seekers,
		current.openings
	)
	if not baseline then
		return values
	end
	if current.tick <= baseline.tick then
		return values .. "\nWaiting for the next simulation tick…"
	end
	local changes: { string } = {}
	local services: { string } = { "Road", "Power", "Water", "Sewage" }
	for _, service in services do
		local previous = baseline.issues[service]
		local latest = current.issues[service]
		if previous or latest then
			local before = if previous then cleanNum(previous.count, 0) else 0
			local after = if latest then cleanNum(latest.count, 0) else 0
			table.insert(changes, service .. " " .. tostring(before) .. " → " .. tostring(after))
		end
	end
	return values
		.. string.format(
			"\nSince day %d · %+d residents · %+d free spaces · %+d seeking work · %+d open jobs · %+d congestion points",
			baseline.day,
			current.population - baseline.population,
			current.vacancies - baseline.vacancies,
			current.seekers - baseline.seekers,
			current.openings - baseline.openings,
			current.congestion - baseline.congestion
		)
		.. (if #changes > 0 then "\nBuildings affected · " .. table.concat(changes, " · ") else "")
end

function CityDashboardRules.taxSentiment(rate: number): TaxSentiment
	local r = math.clamp(cleanNum(rate, 9), 0, 20)
	if r <= 5 then
		return { label = "Stimulus", tone = "success" }
	elseif r <= 8 then
		return { label = "Low", tone = "info" }
	elseif r <= 11 then
		return { label = "Balanced", tone = "neutral" }
	elseif r <= 14 then
		return { label = "High", tone = "warning" }
	end
	return { label = "Punitive", tone = "danger" }
end

function CityDashboardRules.stepTaxRate(current: number, delta: number): number
	local cur = cleanNum(current, 9)
	local d = cleanNum(delta, 0)
	return math.clamp(math.floor(cur + d + 0.5), 0, 20)
end

CityDashboardRules.fundingCategories = { "Power", "Water", "Healthcare", "Education", "Transit", "Safety", "Waste" }

function CityDashboardRules.fundingFor(budgets: any, key: string): number
	if key == "Safety" then
		return (budgets.Fire + budgets.Police) * 0.5
	end
	return budgets[key] or 1
end

-- Preserve historic separate Fire and Police settings until Safety is moved.
function CityDashboardRules.validateFunding(raw: any): { [string]: number }?
	if typeof(raw) ~= "table" or not next(raw) then
		return nil
	end
	local changes: { [string]: number } = {}
	for key, value in raw do
		if typeof(value) ~= "number" or value ~= value or value < 0.5 or value > 1.5 then
			return nil
		end
		if key == "Safety" then
			if raw.Fire ~= nil or raw.Police ~= nil then
				return nil
			end
			changes.Fire = value
			changes.Police = value
		elseif key == "Fire" or key == "Police" or table.find(CityDashboardRules.fundingCategories, key) then
			changes[key] = value
		else
			return nil
		end
	end
	return changes
end

function CityDashboardRules.fundingHappiness(budgets: any, active: { [string]: boolean }): number
	local delta = 0
	for _, key in CityDashboardRules.fundingCategories do
		if active[key] then
			delta += (CityDashboardRules.fundingFor(budgets, key) - 1) * 3
		end
	end
	return delta
end

function CityDashboardRules.stepServiceBudget(current: number, delta: number): number
	local cur = cleanNum(current, 1.0)
	local d = cleanNum(delta, 0)
	local stepped = math.floor((cur + d) * 20 + 0.5) / 20
	return math.clamp(stepped, 0.5, 1.5)
end

-- One tick advances DAYS_PER_TICK simulated days. Bond payments are deducted
-- after operating net, so include them once when reporting treasury cashflow.
function CityDashboardRules.cashflow(b: any, daysPerTick: number)
	local days = math.max(0.01, cleanNum(daysPerTick, 1))
	local rows = {}
	local function row(label: string, income: number?, cost: number?)
		local earned = cleanNum(income, 0) / days
		local spent = cleanNum(cost, 0) / days
		table.insert(rows, { label = label, income = earned, upkeep = spent, net = earned - spent })
	end
	row("Residential", b.residentialTax, nil)
	row("Commercial", b.commercialTax, nil)
	row("Industrial", b.industrialTax, nil)
	row("Transit", b.ticketRevenue, b.transitMaintenance)
	row("Tourism", b.tourismRevenue, b.tourismMaintenance)
	row("Trade", b.exportRevenue, (b.importCost or 0) + (b.connectionMaintenance or 0))
	row("Roads", nil, b.roadMaintenance)
	row("Lots + policies", nil, b.buildingMaintenance)
	row("Power", nil, b.powerMaintenance)
	row("Water + sewage", nil, (b.waterMaintenance or 0) + (b.sewageMaintenance or 0))
	row("Safety", nil, (b.fireMaintenance or 0) + (b.policeMaintenance or 0))
	row("Healthcare", nil, b.healthcareMaintenance)
	row("Education", nil, b.educationMaintenance)
	row("Waste", nil, b.wasteMaintenance)
	row("Bond payment", nil, b.bondRepayment)
	local expense = (b.totalExpenses or 0) + (b.bondRepayment or 0)
	row("Per day", b.totalIncome, expense)
	row("Per hour", (b.totalIncome or 0) / 24, expense / 24)
	return rows
end

function CityDashboardRules.incomeExpenseShares(
	income: number,
	expense: number
): { incomeShare: number, expenseShare: number, net: number }
	local inc = math.max(0, cleanNum(income, 0))
	local exp = math.max(0, cleanNum(expense, 0))
	local denom = math.max(1, inc, exp)
	return {
		incomeShare = math.clamp(inc / denom, 0, 1),
		expenseShare = math.clamp(exp / denom, 0, 1),
		net = inc - exp,
	}
end

function CityDashboardRules.topFactors(
	factors: { { label: string, delta: number } }?,
	limit: number?
): { { label: string, delta: number } }
	local out: { { label: string, delta: number } } = {}
	if typeof(factors) ~= "table" then
		return out
	end
	for _, f in factors do
		if typeof(f) == "table" and typeof(f.label) == "string" and typeof(f.delta) == "number" then
			local d = f.delta
			if d == d and math.abs(d) ~= math.huge and math.abs(d) >= 0.25 then
				table.insert(out, { label = f.label, delta = d })
			end
		end
	end
	table.sort(out, function(a: { label: string, delta: number }, b: { label: string, delta: number })
		if math.abs(a.delta) == math.abs(b.delta) then
			return a.label < b.label
		end
		return math.abs(a.delta) > math.abs(b.delta)
	end)
	local maxCount = math.max(0, math.floor(cleanNum(limit, 8)))
	if #out > maxCount then
		local trimmed: { { label: string, delta: number } } = {}
		for i = 1, maxCount do
			table.insert(trimmed, out[i])
		end
		return trimmed
	end
	return out
end

CityDashboardRules.INFO_VIEWS = {
	{
		id = "Power",
		shortLabel = "Power",
		title = "Electricity Grid",
		category = "Utilities",
		lowLabel = "Outage",
		highLabel = "Powered",
	},
	{
		id = "Water",
		shortLabel = "Water",
		title = "Water Supply",
		category = "Utilities",
		lowLabel = "Dry",
		highLabel = "Supplied",
	},
	{
		id = "Sewage",
		shortLabel = "Sewage",
		title = "Sewage & Drainage",
		category = "Utilities",
		lowLabel = "Backed up",
		highLabel = "Treated",
	},
	{
		id = "Traffic",
		shortLabel = "Traffic",
		title = "Traffic Flow",
		category = "Mobility",
		lowLabel = "Congested",
		highLabel = "Free flow",
	},
	{
		id = "RoadTypes",
		shortLabel = "Roads",
		title = "Road Hierarchy",
		category = "Mobility",
		lowLabel = "Local",
		highLabel = "Arterial",
	},
	{
		id = "Zoning",
		shortLabel = "Zoning",
		title = "Zone Districts",
		category = "Planning",
		lowLabel = "Unzoned",
		highLabel = "Developed",
	},
	{
		id = "Density",
		shortLabel = "Density",
		title = "Building Density",
		category = "Planning",
		lowLabel = "Low-rise",
		highLabel = "High-rise",
	},
	{
		id = "Occupancy",
		shortLabel = "Occup.",
		title = "Occupancy Rate",
		category = "Planning",
		lowLabel = "Vacant",
		highLabel = "Full",
	},
	{
		id = "LandValue",
		shortLabel = "Land Val",
		title = "Land Value",
		category = "Economy",
		lowLabel = "Low value",
		highLabel = "Prime",
	},
	{
		id = "Districts",
		shortLabel = "Dist.",
		title = "City Districts",
		category = "Planning",
		lowLabel = "Unassigned",
		highLabel = "District",
	},
	{
		id = "Happiness",
		shortLabel = "Happy",
		title = "Citizen Happiness",
		category = "Wellbeing",
		lowLabel = "Upset",
		highLabel = "Thriving",
	},
	{
		id = "Fire",
		shortLabel = "Fire",
		title = "Fire Safety Coverage",
		category = "Services",
		lowLabel = "Unprotected",
		highLabel = "Covered",
	},
	{
		id = "Police",
		shortLabel = "Police",
		title = "Police Protection",
		category = "Services",
		lowLabel = "Unpatrolled",
		highLabel = "Patrolled",
	},
	{
		id = "Crime",
		shortLabel = "Crime",
		title = "Crime Risk",
		category = "Services",
		lowLabel = "Safe",
		highLabel = "High risk",
	},
	{
		id = "Healthcare",
		shortLabel = "Health",
		title = "Healthcare Coverage",
		category = "Services",
		lowLabel = "Unserved",
		highLabel = "Covered",
	},
	{
		id = "Education",
		shortLabel = "Edu",
		title = "Education Coverage",
		category = "Services",
		lowLabel = "Low edu",
		highLabel = "Covered",
	},
	{
		id = "Waste",
		shortLabel = "Waste",
		title = "Waste Management",
		category = "Services",
		lowLabel = "Backlog",
		highLabel = "Clean",
	},
	{
		id = "Pollution",
		shortLabel = "Pollute",
		title = "Air & Noise Pollution",
		category = "Environment",
		lowLabel = "Clean",
		highLabel = "Polluted",
	},
	{
		id = "Slope",
		shortLabel = "Slope",
		title = "Terrain Elevation",
		category = "Environment",
		lowLabel = "Lowland",
		highLabel = "Highland",
	},
	{
		id = "Status",
		shortLabel = "Status",
		title = "Building Status",
		category = "Planning",
		lowLabel = "Issue",
		highLabel = "Operational",
	},
} :: { InfoViewDef }

local DEF_BY_ID: { [string]: InfoViewDef } = {}
for _, def in CityDashboardRules.INFO_VIEWS do
	DEF_BY_ID[def.id] = def
end

local function pctRatio(num: any, den: any): number
	local n = math.max(0, cleanNum(num, 0))
	local d = math.max(0, cleanNum(den, 0))
	if d <= 0 then
		return 1
	end
	return math.clamp(n / d, 0, 1)
end

function CityDashboardRules.flowRatio(cell: { avgSpeed: number?, speedLimit: number?, congestion: number }): number
	if cell.speedLimit and cell.speedLimit > 0 and cell.avgSpeed then
		return math.clamp(cell.avgSpeed / cell.speedLimit, 0, 1)
	end
	return 1 - math.clamp(cell.congestion / 100, 0, 1)
end

function CityDashboardRules.infoViewSummary(viewId: string, snap: any?): InfoViewSummary
	local def = DEF_BY_ID[viewId]
		or {
			id = viewId,
			shortLabel = viewId,
			title = viewId,
			category = "City",
			lowLabel = "Low",
			highLabel = "High",
		}
	local util = if snap and typeof(snap.utilities) == "table" then snap.utilities else nil
	local agg = if snap and typeof(snap.aggregates) == "table" then snap.aggregates else nil
	local svc = if snap and typeof(snap.services) == "table" then snap.services else nil
	local ops = if snap and typeof(snap.businessOps) == "table" then snap.businessOps else nil

	local meter01 = 0.5
	local meterLabel = "No data yet"
	local detail = "Run simulation to populate live city readings."

	if viewId == "Power" then
		local net = util and util.power
		meter01 = if net then pctRatio(net.supplied, net.demand) else 0
		meterLabel = string.format("%d%% served", math.floor(meter01 * 100 + 0.5))
		detail = if net
			then string.format("Supply %d / Demand %d MW", math.floor(net.generation or 0), math.floor(net.demand or 0))
			else "Place a Power Plant and connect Power Lines."
	elseif viewId == "Water" then
		local net = util and util.water
		meter01 = if net then pctRatio(net.supplied, net.demand) else 0
		meterLabel = string.format("%d%% served", math.floor(meter01 * 100 + 0.5))
		detail = if net
			then string.format("Supply %d / Demand %d kL", math.floor(net.generation or 0), math.floor(net.demand or 0))
			else "Place a Water Tower and connect Water Pipes."
	elseif viewId == "Sewage" then
		local net = util and util.sewage
		meter01 = if net then pctRatio(net.supplied, net.demand) else 0
		meterLabel = string.format("%d%% treated", math.floor(meter01 * 100 + 0.5))
		detail = if net
			then string.format("Capacity %d / Demand %d", math.floor(net.generation or 0), math.floor(net.demand or 0))
			else "Connect Sewage Pipes to a treatment plant."
	elseif viewId == "Traffic" then
		local traffic = snap and snap.traffic
		local cong =
			math.clamp(cleanNum((traffic and traffic.overallCongestion) or (ops and ops.congestion), 0), 0, 100)
		meter01 = 1 - cong / 100
		if snap and snap.congestionOverlay and snap.roadCount and snap.roadCount > 0 then
			local lost = 0
			for _, cell in snap.congestionOverlay do
				lost += 1 - CityDashboardRules.flowRatio(cell)
			end
			meter01 = math.clamp(1 - lost / snap.roadCount, 0, 1)
		end
		meterLabel = string.format("%d%% flow", math.floor(meter01 * 100 + 0.5))
		local active = if snap and typeof(snap.traffic) == "table" then cleanNum(snap.traffic.activeVehicles, 0) else 0
		local routes = if snap and typeof(snap.traffic) == "table" then cleanNum(snap.traffic.activeRoutes, 0) else 0
		if routes > 0 then
			detail = string.format(
				"Congestion %d%% · %d vehicles · %d transit routes",
				math.floor(cong),
				math.floor(active),
				math.floor(routes)
			)
		else
			detail = string.format("Congestion %d%% · %d active vehicles", math.floor(cong), math.floor(active))
		end
	elseif viewId == "Happiness" then
		local h = math.clamp(cleanNum(snap and snap.happiness, 55), 0, 100)
		meter01 = h / 100
		meterLabel = string.format("%d%% happy", math.floor(h + 0.5))
		local baseReason = if snap
				and typeof(snap.happinessReasons) == "table"
				and #snap.happinessReasons > 0
			then snap.happinessReasons[1]
			else "Citizen satisfaction across housing, jobs, and services."
		local activeEvent = if snap and typeof(snap.activeDisaster) == "string" then snap.activeDisaster else ""
		if activeEvent ~= "" then
			detail = string.format("Event: %s · %s", activeEvent, baseReason)
		else
			detail = baseReason
		end
	elseif viewId == "LandValue" then
		local lv = math.clamp(cleanNum(snap and snap.avgLandValue, 25), 0, 100)
		meter01 = lv / 100
		meterLabel = string.format("Avg %d / 100", math.floor(lv + 0.5))
		local workers = cleanNum(agg and agg.availableWorkers, 0)
		local empRate = if workers > 0
			then math.clamp(cleanNum(agg and agg.totalJobsFilled, 0) / workers, 0, 1)
			else 0.7
		local taxTbl = if snap and typeof(snap.taxRates) == "table" then snap.taxRates else nil
		local avgTax = if taxTbl
			then (cleanNum(taxTbl.residential, 9) + cleanNum(taxTbl.commercial, 9) + cleanNum(taxTbl.industrial, 9)) / 3
			else 9
		local livingStandard = estimateLivingStandard(lv, empRate, avgTax)
		detail = if snap
				and typeof(snap.minLandValue) == "number"
				and typeof(snap.maxLandValue) == "number"
			then string.format(
				"Min %d · Avg %d · Max %d   |   %s living standard",
				cleanNum(snap.minLandValue, 0),
				math.round(lv),
				cleanNum(snap.maxLandValue, 0),
				livingStandard
			)
			else string.format(
				"%s living standard · Boosted by parks, transit access, and services.",
				livingStandard
			)
	elseif viewId == "Occupancy" then
		local occ = cleanNum(agg and agg.residentialOccupied, 0)
		local cap = cleanNum(agg and agg.residentialCapacity, 0)
		meter01 = if cap > 0 then math.clamp(occ / cap, 0, 1) else 0
		meterLabel = string.format("%d / %d", math.floor(occ), math.floor(cap))
		detail = string.format("Vacant homes: %d", math.floor(cleanNum(agg and agg.residentialVacant, 0)))
	elseif viewId == "Fire" then
		local share = math.clamp(cleanNum(svc and svc.fireCoverageShare, 0), 0, 1)
		meter01 = share
		meterLabel = string.format("%d%% covered", math.floor(share * 100 + 0.5))
		detail = string.format("Fire stations: %d", math.floor(cleanNum(svc and svc.fireStations, 0)))
	elseif viewId == "Police" then
		local share = math.clamp(cleanNum(svc and svc.policeCoverageShare, 0), 0, 1)
		meter01 = share
		meterLabel = string.format("%d%% patrolled", math.floor(share * 100 + 0.5))
		detail = string.format("Police stations: %d", math.floor(cleanNum(svc and svc.policeStations, 0)))
	elseif viewId == "Crime" then
		local risk = math.clamp(cleanNum(svc and svc.crimeRisk, 20), 0, 100)
		meter01 = risk / 100
		meterLabel = string.format("%d%% risk", math.floor(risk + 0.5))
		detail = "Lower crime risk via Police coverage and low unemployment."
	elseif viewId == "Healthcare" then
		local share = math.clamp(cleanNum(svc and svc.healthcareCoverageShare, 0), 0, 1)
		local q = math.clamp(cleanNum(svc and svc.healthcareQuality, 50), 0, 100)
		meter01 = share
		meterLabel = string.format("%d%% · Quality %d", math.floor(share * 100 + 0.5), math.floor(q + 0.5))
		detail = "Clinics & Hospitals cover neighborhoods."
	elseif viewId == "Education" then
		local share = math.clamp(cleanNum(svc and svc.educationCoverageShare, 0), 0, 1)
		local lvl = math.clamp(cleanNum(svc and svc.educationLevel, 40), 0, 100)
		meter01 = share
		meterLabel = string.format("%d%% · Level %d", math.floor(share * 100 + 0.5), math.floor(lvl + 0.5))
		local skilledPct = estimateSkilledPct(lvl)
		detail = string.format("Skilled workforce %d%% · Schools lift business productivity.", skilledPct)
	elseif viewId == "Waste" then
		local clean = math.clamp(cleanNum(svc and svc.cleanliness, 70), 0, 100)
		meter01 = clean / 100
		meterLabel = string.format("%d%% clean", math.floor(clean + 0.5))
		detail = string.format("Backlog: %.1f units", cleanNum(svc and svc.wasteBacklog, 0))
	elseif viewId == "Zoning" then
		local zc = cleanNum(snap and snap.zoneCount, 0)
		local bc = cleanNum(agg and agg.buildingCount, 0)
		meter01 = if zc > 0 then math.clamp(bc / zc, 0, 1) else 0
		meterLabel = string.format("%d built / %d zoned", math.floor(bc), math.floor(zc))
		detail = "Green = Residential, Blue = Commercial, Amber = Industrial."
	elseif viewId == "Density" then
		local bc = cleanNum(agg and agg.buildingCount, 0)
		local hi = 0
		if agg and typeof(agg.levelCounts) == "table" then
			hi = cleanNum(agg.levelCounts[3], 0) + cleanNum(agg.levelCounts[4], 0) + cleanNum(agg.levelCounts[5], 0)
		end
		meter01 = if bc > 0 then math.clamp(hi / bc, 0, 1) else 0
		meterLabel = string.format("%d mid/high", math.floor(hi))
		detail = string.format("%d total buildings across 5 density tiers.", math.floor(bc))
	elseif viewId == "Districts" then
		local dc = if snap and typeof(snap.districts) == "table" then #snap.districts else 0
		meter01 = math.clamp(dc / 4, 0, 1)
		meterLabel = string.format("%d districts", dc)
		detail = "Paint Districts to customize local economy policies."
	elseif viewId == "RoadTypes" then
		local rc = cleanNum(snap and snap.roadCount, 0)
		meter01 = math.clamp(rc / 40, 0, 1)
		meterLabel = string.format("%d road cells", math.floor(rc))
		detail = "Shows Local, Two-Lane, Avenue, Bus Priority, Highway, and Paths."
	elseif viewId == "Pollution" then
		local bc = math.max(1, cleanNum(agg and agg.buildingCount, 1))
		local ind = cleanNum(agg and agg.industrialJobsFilled, 0)
		meter01 = math.clamp(ind / (bc * 6), 0, 1)
		meterLabel = string.format("%d%% load", math.floor(meter01 * 100 + 0.5))
		detail = "Keep Industrial smokestacks downwind from housing."
	elseif viewId == "Slope" then
		meter01 = 0.35
		meterLabel = "Terrain grade"
		detail = "Shows buildable elevation deltas across the map."
	elseif viewId == "Status" then
		local ra = math.clamp(cleanNum(agg and agg.roadAccessShare, 1), 0, 1)
		meter01 = ra
		meterLabel = string.format("%d%% connected", math.floor(ra * 100 + 0.5))
		detail = string.format("Abandoned buildings: %d", math.floor(cleanNum(agg and agg.abandonedCount, 0)))
	end

	return {
		id = def.id,
		title = def.title,
		category = def.category,
		meter01 = math.clamp(meter01, 0, 1),
		meterLabel = meterLabel,
		lowLabel = def.lowLabel,
		highLabel = def.highLabel,
		detail = detail,
	}
end

export type CityReportCard = {
	score: number,
	grade: "S" | "A" | "B" | "C" | "D",
	tone: "success" | "accent" | "warning" | "danger",
	topStrength: string,
	topPriority: string,
}

local function utilityRatioPct(net: any): number
	if typeof(net) ~= "table" then
		return 100
	end
	local demand = cleanNum(net.demand, 0)
	if demand <= 0 then
		return 100
	end
	local supplied = cleanNum(net.supplied, 0)
	return math.clamp(supplied / demand, 0, 1) * 100
end

--[[ Overall Mayor's City Report Card combining happiness, utilities, economy, flow & environment. ]]
function CityDashboardRules.cityReportCard(snap: any?): CityReportCard
	local happiness = math.clamp(cleanNum(snap and snap.happiness, 50), 0, 100)
	local util = if snap and typeof(snap.utilities) == "table"
		then (utilityRatioPct(snap.utilities.power) + utilityRatioPct(snap.utilities.water) + utilityRatioPct(
			snap.utilities.sewage
		)) / 3
		else 100

	local agg = if snap and typeof(snap.aggregates) == "table" then snap.aggregates else nil
	local workers = cleanNum(agg and agg.availableWorkers, 0)
	local empPct = if workers > 0
		then math.clamp(cleanNum(agg and agg.totalJobsFilled, 0) / workers, 0, 1) * 100
		else 75
	local budget = if snap and typeof(snap.budget) == "table" then snap.budget else nil
	local netIncome = cleanNum(budget and budget.net, 0)
	local econBonus = if netIncome > 0 then 15 elseif netIncome < 0 then -15 else 0
	local economy = math.clamp(empPct + econBonus, 0, 100)

	local traffic = if snap and typeof(snap.traffic) == "table" then snap.traffic else nil
	local flow = math.clamp(100 - cleanNum(traffic and traffic.avgCongestion, 15), 0, 100)

	local services = if snap and typeof(snap.services) == "table" then snap.services else nil
	local environment = math.clamp(cleanNum(services and services.cleanliness, 75), 0, 100)

	local weighted = happiness * 0.30 + util * 0.25 + economy * 0.20 + flow * 0.15 + environment * 0.10
	local score = math.clamp(math.floor(weighted + 0.5), 0, 100)

	local grade: "S" | "A" | "B" | "C" | "D"
	local tone: "success" | "accent" | "warning" | "danger"
	if score >= 90 then
		grade, tone = "S", "success"
	elseif score >= 78 then
		grade, tone = "A", "success"
	elseif score >= 64 then
		grade, tone = "B", "accent"
	elseif score >= 48 then
		grade, tone = "C", "warning"
	else
		grade, tone = "D", "danger"
	end

	local pillars: { { label: string, val: number, advice: string } } = {
		{ label = "Happiness", val = happiness, advice = "Boost citizen happiness" },
		{ label = "Utilities", val = util, advice = "Expand power, water & sewage" },
		{ label = "Economy", val = economy, advice = "Grow jobs & balance budget" },
		{ label = "Transit & Flow", val = flow, advice = "Ease traffic or add transit" },
		{ label = "Environment", val = environment, advice = "Improve city cleanliness" },
	}
	local best = pillars[1]
	local worst = pillars[1]
	for i = 2, #pillars do
		if pillars[i].val > best.val then
			best = pillars[i]
		end
		if pillars[i].val < worst.val then
			worst = pillars[i]
		end
	end

	return {
		score = score,
		grade = grade,
		tone = tone,
		topStrength = best.label,
		topPriority = worst.advice,
	}
end

return table.freeze(CityDashboardRules)
