--!strict
--[[
	City happiness 0–100 with gradual smoothing and human-readable reasons.
	Uses only Phase 2-available factors (no fake police/power/water).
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

local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local HappinessService = {}

local happiness: number = Config.HAPPINESS_BASE
local reasons: { string } = {}
local lastFactors: { { label: string, delta: number } } = {}

local function clamp100(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		return Config.HAPPINESS_BASE
	end
	return math.clamp(n, 0, 100)
end

local function safeDiv(a: number, b: number): number
	if b <= 0 then
		return 0
	end
	return a / b
end

function HappinessService.init()
	happiness = Config.HAPPINESS_BASE
	reasons = {}
	lastFactors = {}
	debugLog("[HappinessService] Ready")
end

function HappinessService.get(): number
	return happiness
end

function HappinessService.getReasons(): { string }
	local copy = {}
	for _, r in reasons do
		table.insert(copy, r)
	end
	return copy
end

function HappinessService.compute(
	agg: Types.CityAggregates,
	taxRates: Types.TaxRates,
	utilityPenalty: number?,
	utilityReasons: { string }?,
	extras: {
		congestion: number?,
		activeTransitRoutes: number?,
		passengersServed: number?,
		servicePenalty: number?,
		serviceReasons: { string }?,
		unemployment: number?,
		tourismAttractiveness: number?,
		weatherHappinessDelta: number?,
		cleanliness: number?,
		crimeRisk: number?,
		policyHappinessDelta: number?,
		fundingHappinessDelta: number?,
		educationLevel: number?,
		activeEvent: string?,
	}?
): number
	local newReasons: { string } = {}
	local factors: { { label: string, delta: number } } = {}

	-- Employment: share of workforce that has a job
	-- Workforce = population * WORKFORCE_RATIO (rest are non-workers / dependents — aggregate model)
	local employmentRate = 1
	if agg.availableWorkers > 0 then
		employmentRate = math.clamp(safeDiv(agg.totalJobsFilled, agg.availableWorkers), 0, 1)
	elseif agg.population == 0 then
		employmentRate = 0.7 -- neutral-ish empty city
	end
	local employmentScore = employmentRate * Config.HAPPINESS_EMPLOYMENT_WEIGHT
	if employmentRate < 0.55 and agg.availableWorkers > 0 then
		table.insert(newReasons, "Poor employment opportunities")
	end

	-- Housing: vacant residential capacity relative to population pressure
	local housingScore = Config.HAPPINESS_HOUSING_WEIGHT * 0.7
	if agg.residentialCapacity > 0 then
		local occ = safeDiv(agg.residentialOccupied, agg.residentialCapacity)
		-- Ideal around 70–85% occupancy
		local comfort = 1 - math.abs(occ - 0.75) * 2
		housingScore = math.clamp(comfort, 0, 1) * Config.HAPPINESS_HOUSING_WEIGHT
		if occ > 0.92 then
			table.insert(newReasons, "Insufficient housing")
		elseif occ < 0.25 and agg.residentialCapacity > 8 then
			table.insert(newReasons, "Too many vacant homes")
		end
	elseif agg.population > 0 then
		housingScore = 0
		table.insert(newReasons, "Insufficient housing")
	end

	-- Tax burden vs ideal average
	local avgTax = (taxRates.residential + taxRates.commercial + taxRates.industrial) / 3
	local taxDelta = avgTax - Config.HAPPINESS_IDEAL_TAX
	local taxFactor = 1 - math.clamp(math.abs(taxDelta) / 12, 0, 1)
	if taxDelta > 2 then
		taxFactor = 1 - math.clamp(taxDelta / 12, 0, 1)
		table.insert(newReasons, "Excessive taxes")
	elseif taxDelta < -4 then
		-- Very low taxes: slight unrest from underfunded city feel
		taxFactor = 0.85
	end
	local taxScore = taxFactor * Config.HAPPINESS_TAX_WEIGHT

	-- Land value
	local lvScore = (agg.avgLandValue / 100) * Config.HAPPINESS_LAND_VALUE_WEIGHT

	-- Road access among buildings
	local roadScore = agg.roadAccessShare * Config.HAPPINESS_ROAD_ACCESS_WEIGHT
	if agg.buildingCount > 0 and agg.roadAccessShare < 0.7 then
		table.insert(newReasons, "Some buildings lack road access")
	end

	if agg.abandonedCount > 0 and agg.abandonedCount >= math.max(1, math.floor(agg.buildingCount * 0.15)) then
		table.insert(newReasons, "Abandoned buildings hurting morale")
	end

	local utilPen = utilityPenalty or 0
	if utilityReasons then
		for _, r in utilityReasons do
			table.insert(newReasons, r)
		end
	end

	local cong = if extras and extras.congestion then extras.congestion else 0
	local congPenalty = math.clamp(cong / 100, 0, 1) * SimulationConfig.HAPPINESS_CONGESTION_WEIGHT
	if cong >= 65 then
		table.insert(newReasons, "Traffic congestion stressing residents")
	end

	local transitBonus = 0
	local routes = if extras and extras.activeTransitRoutes then extras.activeTransitRoutes else 0
	local pax = if extras and extras.passengersServed then extras.passengersServed else 0
	if routes > 0 then
		transitBonus = math.clamp(0.4 + math.min(pax, 40) / 80, 0, 1) * SimulationConfig.HAPPINESS_TRANSIT_WEIGHT
	end

	local servicePen = if extras and extras.servicePenalty then extras.servicePenalty else 0
	if extras and extras.serviceReasons then
		for _, r in extras.serviceReasons do
			table.insert(newReasons, r)
		end
	end

	local tourAttr = if extras and extras.tourismAttractiveness then extras.tourismAttractiveness else 0
	local tourBonus = math.min(6, tourAttr * 0.05)
	if tourAttr >= 40 then
		table.insert(newReasons, "Tourism amenities lifting city pride")
	end

	local weatherDelta = if extras and extras.weatherHappinessDelta then extras.weatherHappinessDelta else 0
	if weatherDelta <= -3 then
		table.insert(newReasons, "Severe weather lowering mood")
	elseif weatherDelta < 0 then
		table.insert(newReasons, "Poor weather slightly reducing satisfaction")
	elseif weatherDelta >= 3 then
		local activeEvent = if extras and typeof(extras.activeEvent) == "string" then extras.activeEvent else ""
		if activeEvent ~= "" then
			table.insert(newReasons, activeEvent .. " boosting city morale")
		else
			table.insert(newReasons, "Pleasant weather lifting citizen spirits")
		end
	end

	local eduDelta = 0
	if extras and typeof(extras.educationLevel) == "number" then
		local edu = math.clamp(extras.educationLevel, 0, 100)
		eduDelta = math.clamp((edu - 35) / 65, -0.5, 1) * 4
		if edu >= 70 then
			table.insert(newReasons, "Strong schools lifting family optimism")
		elseif edu < 25 and agg.population > 15 then
			table.insert(newReasons, "Low education access holding families back")
		end
	end

	local cleanBonus = 0
	if extras and typeof(extras.cleanliness) == "number" then
		cleanBonus = math.clamp((extras.cleanliness - 50) / 50, -1, 1) * 4
		if extras.cleanliness < 40 then
			table.insert(newReasons, "Poor cleanliness")
		end
	end
	local crimePenalty = 0
	if extras and typeof(extras.crimeRisk) == "number" then
		crimePenalty = math.clamp(extras.crimeRisk / 100, 0, 1) * 6
		if extras.crimeRisk >= 55 then
			table.insert(newReasons, "High crime risk")
		end
	end
	local envBonus = cleanBonus - crimePenalty

	local policyBonus = if extras and extras.policyHappinessDelta then extras.policyHappinessDelta else 0
	local fundingBonus = if extras then extras.fundingHappinessDelta or 0 else 0

	table.insert(factors, { label = "Employment", delta = employmentScore })
	table.insert(factors, { label = "Housing", delta = housingScore })
	table.insert(factors, { label = "Taxes", delta = taxScore })
	table.insert(factors, { label = "Land value", delta = lvScore })
	table.insert(factors, { label = "Road access", delta = roadScore })
	table.insert(factors, { label = "Transit", delta = transitBonus })
	table.insert(factors, { label = "Tourism pride", delta = tourBonus })
	table.insert(factors, { label = "Cleanliness", delta = cleanBonus })
	table.insert(factors, { label = "Crime", delta = -crimePenalty })
	if math.abs(eduDelta) >= 0.3 then
		table.insert(factors, { label = "Education", delta = eduDelta })
	end
	table.insert(factors, { label = "Weather", delta = weatherDelta })
	table.insert(factors, { label = "Policies & development", delta = policyBonus })
	table.insert(factors, { label = "Service funding", delta = fundingBonus })
	table.insert(factors, { label = "Utilities", delta = -utilPen })
	table.insert(factors, { label = "Congestion", delta = -congPenalty })
	table.insert(factors, { label = "Services", delta = -servicePen })

	local target = Config.HAPPINESS_BASE * 0.15
		+ employmentScore
		+ housingScore
		+ taxScore
		+ lvScore
		+ roadScore
		+ transitBonus
		+ tourBonus
		+ envBonus
		+ eduDelta
		+ weatherDelta
		+ policyBonus
		+ fundingBonus
		- utilPen
		- congPenalty
		- servicePen

	-- Empty city: keep near baseline
	if agg.buildingCount == 0 then
		target = Config.HAPPINESS_BASE
		newReasons = {}
		factors = {}
	end

	target = clamp100(target)
	local blend = Config.HAPPINESS_SMOOTHING
	happiness = clamp100(happiness * (1 - blend) + target * blend)
	reasons = newReasons
	lastFactors = factors

	return happiness
end

function HappinessService.getFactors(): { { label: string, delta: number } }
	local copy = {}
	for _, f in lastFactors do
		table.insert(copy, f)
	end
	return copy
end

return HappinessService
