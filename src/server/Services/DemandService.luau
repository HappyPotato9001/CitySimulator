--!strict
--[[
	City demand (R/C/I) 0–100 with smoothing and short explanations.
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

local CityDemandRules = require(ReplicatedStorage.Shared.CityDemandRules)
local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local DemandService = {}

local current: Types.DemandValues = {
	residential = Config.DEMAND_BASE,
	commercial = Config.DEMAND_BASE,
	industrial = Config.DEMAND_BASE,
}

local reasons: Types.DemandReasons = {
	residential = "Stable housing market",
	commercial = "Retail activity steady",
	industrial = "Industry demand steady",
}

local factors: Types.DemandFactorBreakdown = {
	residential = {},
	commercial = {},
	industrial = {},
}

local function pushFactor(list: { Types.DemandFactor }, label: string, delta: number)
	if math.abs(delta) < 0.75 then
		return
	end
	table.insert(list, { label = label, delta = math.floor(delta * 10 + 0.5) / 10 })
end

local function clamp01to100(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		return 0
	end
	return math.clamp(n, 0, 100)
end

local function safeDiv(a: number, b: number): number
	if b <= 0 then
		return 0
	end
	return a / b
end

local function blend(old: number, raw: number): number
	local s = Config.DEMAND_SMOOTHING
	return clamp01to100(old * (1 - s) + raw * s)
end

function DemandService.init()
	current = {
		residential = Config.DEMAND_BASE,
		commercial = Config.DEMAND_BASE,
		industrial = Config.DEMAND_BASE,
	}
	reasons = {
		residential = "Stable housing market",
		commercial = "Retail activity steady",
		industrial = "Industry demand steady",
	}
	factors = { residential = {}, commercial = {}, industrial = {} }
	debugLog("[DemandService] Ready")
end

function DemandService.get(): Types.DemandValues
	return {
		residential = math.floor(current.residential + 0.5),
		commercial = math.floor(current.commercial + 0.5),
		industrial = math.floor(current.industrial + 0.5),
	}
end

function DemandService.getReasons(): Types.DemandReasons
	return {
		residential = reasons.residential,
		commercial = reasons.commercial,
		industrial = reasons.industrial,
	}
end

function DemandService.getFactors(): Types.DemandFactorBreakdown
	return {
		residential = table.clone(factors.residential),
		commercial = table.clone(factors.commercial),
		industrial = table.clone(factors.industrial),
	}
end

function DemandService.getForZone(zoneType: Types.ZoneType): number
	if zoneType == "Residential" then
		return current.residential
	elseif zoneType == "Commercial" then
		return current.commercial
	end
	return current.industrial
end

function DemandService.compute(
	agg: Types.CityAggregates,
	happiness: number,
	taxRates: Types.TaxRates,
	extras: {
		congestion: number?,
		powerServedShare: number?,
		waterServedShare: number?,
		sewageServedShare: number?,
		educationLevel: number?,
		cleanliness: number?,
		crimeRisk: number?,
		shortageSeverity: number?,
		tourismAttractiveness: number?,
		specialization: string?,
		policyDemandRes: number?,
		policyDemandCom: number?,
		avgLandValue: number?,
		activeTransitRoutes: number?,
		railStationsCount: number?,
		railRidershipRecent: number?,
		hasFreightRail: boolean?,
	}?
): Types.DemandValues
	local congestion = if extras and extras.congestion then extras.congestion else 0
	local powerShare = if extras and extras.powerServedShare then extras.powerServedShare else 1
	local waterShare = if extras and extras.waterServedShare then extras.waterServedShare else 1
	local sewageShare = if extras and extras.sewageServedShare then extras.sewageServedShare else 1
	local eduLevel = if extras and extras.educationLevel then extras.educationLevel else 40
	local cleanliness = if extras and extras.cleanliness then extras.cleanliness else 70
	local crimeRisk = if extras and extras.crimeRisk then extras.crimeRisk else 25
	local shortage = if extras and extras.shortageSeverity then extras.shortageSeverity else 0
	local tourismAttr = if extras and extras.tourismAttractiveness then extras.tourismAttractiveness else 0
	local spec = if extras and extras.specialization then extras.specialization else "Balanced"
	local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
	local shortagePenalty = shortage * EconomyConfig.SHORTAGE_DEMAND_PENALTY
	local tourBonusCom = math.min(12, tourismAttr * 0.08)
	local specRes = if spec == "Residential" then 8 else 0
	local specCom = if spec == "Commercial" or spec == "Tourism" then 6 else 0
	local specInd = if spec == "Manufacturing" or spec == "Logistics" then 8 else 0
	local polRes = if extras and extras.policyDemandRes then extras.policyDemandRes else 0
	local polCom = if extras and extras.policyDemandCom then extras.policyDemandCom else 0
	local avgLandValue = if extras and extras.avgLandValue then extras.avgLandValue else 50
	local activeTransit = if extras and extras.activeTransitRoutes then math.max(0, extras.activeTransitRoutes) else 0
	local railStations = if extras and extras.railStationsCount then math.max(0, extras.railStationsCount) else 0
	local railRidership = if extras and extras.railRidershipRecent then math.max(0, extras.railRidershipRecent) else 0
	local hasFreight = extras ~= nil and extras.hasFreightRail == true
	local railConnectRes = math.min(10, railStations * 2.5 + railRidership * 0.04)
	local railConnectCom = math.min(12, railStations * 3.0 + railRidership * 0.05)
	local freightIndBonus = if hasFreight then 8 else 0
	local landValueDeltaRes = math.clamp((avgLandValue - 45) / 55, -0.5, 1) * 5
	local landValueDeltaCom = math.clamp((avgLandValue - 45) / 55, -0.5, 1) * 6
	local transitBonusRes = math.min(4, activeTransit * 1.0)
	local transitBonusCom = math.min(6, activeTransit * 1.5)
	local transitBonusInd = math.min(5, activeTransit * 1.2)
	local eduBonusCom = (eduLevel / 100) * SimulationConfig.DEMAND_EDU_COM_BONUS
	local eduBonusInd = (eduLevel / 100) * SimulationConfig.DEMAND_EDU_IND_BONUS
	local cleanPenalty = math.max(0, (50 - cleanliness) / 50) * 10
	local crimePenalty = math.max(0, (crimeRisk - 50) / 50) * 10
	local utilShare = math.min(powerShare, waterShare, sewageShare)
	local utilPenalty = (1 - utilShare) * SimulationConfig.DEMAND_UTILITY_PENALTY
	local roadPenalty = (1 - agg.roadAccessShare) * SimulationConfig.DEMAND_ROAD_PENALTY
	local unemploymentRatio = safeDiv(agg.unemployment, math.max(agg.availableWorkers, 1))
	local unempResPenalty = unemploymentRatio * SimulationConfig.DEMAND_UNEMPLOYMENT_RES_PENALTY
	local congPenalty = math.clamp(congestion / 100, 0, 1) * SimulationConfig.DEMAND_CONGESTION_PENALTY

	local resOccRatio = safeDiv(agg.residentialOccupied, math.max(agg.residentialCapacity, 1))
	local housingPressure = resOccRatio * Config.DEMAND_RES_HOUSING_WEIGHT
	local vacancyRatio = safeDiv(agg.residentialVacant, math.max(agg.population + agg.residentialVacant, 1))
	local vacancyPenalty = vacancyRatio * Config.DEMAND_RES_VACANCY_PENALTY
	local emptyCityBonus = if agg.buildingCount == 0 then 25 else 0
	local happinessBonus = (happiness / 100) * Config.DEMAND_RES_HAPPINESS_WEIGHT
	local resTax = CityDemandRules.taxFactor("Residential", taxRates.residential, Config.DEMAND_RES_TAX_PENALTY)

	local rawRes = Config.DEMAND_BASE
		+ housingPressure
		- vacancyPenalty
		+ happinessBonus
		+ resTax.delta
		+ emptyCityBonus
		- utilPenalty * 0.6
		- roadPenalty
		- unempResPenalty
		- cleanPenalty * 0.6
		- crimePenalty
		+ specRes
		+ polRes
		+ landValueDeltaRes
		+ transitBonusRes
		+ railConnectRes

	local resFactors: { Types.DemandFactor } = {}
	pushFactor(resFactors, "Housing pressure", housingPressure)
	pushFactor(resFactors, "Vacancy", -vacancyPenalty)
	pushFactor(resFactors, "Happiness", happinessBonus)
	pushFactor(resFactors, resTax.label, resTax.delta)
	pushFactor(resFactors, "Utilities", -utilPenalty * 0.6)
	pushFactor(resFactors, "Road access", -roadPenalty)
	pushFactor(resFactors, "Unemployment", -unempResPenalty)
	pushFactor(resFactors, "Crime", -crimePenalty)
	pushFactor(resFactors, "Land value", landValueDeltaRes)
	pushFactor(resFactors, "Public transit", transitBonusRes)
	pushFactor(resFactors, "Rail connectivity", railConnectRes)
	pushFactor(resFactors, "Specialization", specRes)
	pushFactor(resFactors, "City policies & tech", polRes)
	factors.residential = resFactors

	if vacancyPenalty > housingPressure + 5 then
		reasons.residential = "Excess vacant housing lowers demand"
	elseif resOccRatio > 0.85 then
		reasons.residential = "Housing shortage — people need homes"
	elseif unempResPenalty > 4 then
		reasons.residential = "Unemployment reducing desire to move in"
	elseif utilPenalty > 5 then
		reasons.residential = "Utility shortages cooling residential demand"
	elseif resTax.delta < -5 then
		reasons.residential = "High residential taxes cooling demand"
	elseif emptyCityBonus > 0 then
		reasons.residential = "New city — soft residential demand"
	else
		reasons.residential = "Balanced housing market"
	end

	local shopNeed = safeDiv(agg.population, math.max(agg.commercialJobCapacity, 1))
	local popPressure = math.clamp(shopNeed / 2, 0, 1) * Config.DEMAND_COM_POP_WEIGHT
	local comVacancyRatio =
		safeDiv(agg.commercialJobCapacity - agg.commercialJobsFilled, math.max(agg.commercialJobCapacity, 1))
	local comVacancyPenalty = comVacancyRatio * Config.DEMAND_COM_VACANCY_PENALTY
	local workerSupport = safeDiv(agg.totalJobsFilled, math.max(agg.availableWorkers, 1))
	local workerBonus = math.clamp(workerSupport, 0, 1) * Config.DEMAND_COM_WORKER_BONUS
	local comEmptyBonus = if agg.population > 0 and agg.commercialJobCapacity == 0 then 30 else 0
	local comTax = CityDemandRules.taxFactor("Commercial", taxRates.commercial, Config.DEMAND_COM_TAX_PENALTY)

	local rawCom = Config.DEMAND_BASE
		+ popPressure
		- comVacancyPenalty
		+ workerBonus
		+ comTax.delta
		+ comEmptyBonus
		- utilPenalty * 0.5
		- congPenalty
		+ eduBonusCom
		- crimePenalty * 0.5
		- shortagePenalty
		+ tourBonusCom
		+ specCom
		+ polCom
		+ landValueDeltaCom
		+ transitBonusCom
		+ railConnectCom

	local comFactors: { Types.DemandFactor } = {}
	pushFactor(comFactors, "Customer pressure", popPressure)
	pushFactor(comFactors, "Shop vacancy", -comVacancyPenalty)
	pushFactor(comFactors, "Workers employed", workerBonus)
	pushFactor(comFactors, comTax.label, comTax.delta)
	pushFactor(comFactors, "Congestion", -congPenalty)
	pushFactor(comFactors, "Education", eduBonusCom)
	pushFactor(comFactors, "Goods shortage", -shortagePenalty)
	pushFactor(comFactors, "Tourism", tourBonusCom)
	pushFactor(comFactors, "Land value", landValueDeltaCom)
	pushFactor(comFactors, "Public transit", transitBonusCom)
	pushFactor(comFactors, "Rail connectivity", railConnectCom)
	pushFactor(comFactors, "Specialization", specCom)
	pushFactor(comFactors, "City policies & tech", polCom)
	factors.commercial = comFactors

	if comTax.delta < -5 then
		reasons.commercial = "High commercial taxes discourage shops"
	elseif shortagePenalty > 4 then
		reasons.commercial = "Goods shortage hurting retail"
	elseif comVacancyRatio > 0.45 and agg.commercialJobCapacity > 0 then
		reasons.commercial = "Too many vacant shop jobs"
	elseif congPenalty > 4 then
		reasons.commercial = "Traffic congestion hurting shops"
	elseif comEmptyBonus > 0 then
		reasons.commercial = "Population needs more shops"
	elseif popPressure > 20 then
		reasons.commercial = "Strong customer demand"
	else
		reasons.commercial = "Retail activity steady"
	end

	local industrialVacant = agg.industrialJobCapacity - agg.industrialJobsFilled
	local indVacancyRatio = safeDiv(industrialVacant, math.max(agg.industrialJobCapacity, 1))
	local indVacancyPenalty = indVacancyRatio * Config.DEMAND_IND_VACANCY_PENALTY

	local jobNeed = 0
	if agg.availableWorkers > 0 then
		local openSlots = agg.vacantJobs
		if openSlots < agg.unemployment then
			jobNeed = safeDiv(agg.unemployment - openSlots, agg.availableWorkers)
		end
	end
	local jobNeedScore = math.clamp(jobNeed, 0, 1) * Config.DEMAND_IND_JOB_NEED_WEIGHT
	local indEmptyBonus = if agg.availableWorkers > 4 and agg.industrialJobCapacity == 0 then 28 else 0
	local indTax = CityDemandRules.taxFactor("Industrial", taxRates.industrial, Config.DEMAND_IND_TAX_PENALTY)

	local rawInd = Config.DEMAND_BASE
		+ jobNeedScore
		- indVacancyPenalty
		+ indTax.delta
		+ indEmptyBonus
		- utilPenalty * 0.7
		- roadPenalty * 0.5
		+ eduBonusInd
		- cleanPenalty * 0.4
		+ specInd
		+ transitBonusInd
		+ freightIndBonus

	local indFactors: { Types.DemandFactor } = {}
	pushFactor(indFactors, "Job need", jobNeedScore)
	pushFactor(indFactors, "Factory vacancy", -indVacancyPenalty)
	pushFactor(indFactors, indTax.label, indTax.delta)
	pushFactor(indFactors, "Utilities", -utilPenalty * 0.7)
	pushFactor(indFactors, "Road access", -roadPenalty * 0.5)
	pushFactor(indFactors, "Education", eduBonusInd)
	pushFactor(indFactors, "Public transit", transitBonusInd)
	pushFactor(indFactors, "Freight rail", freightIndBonus)
	pushFactor(indFactors, "Specialization", specInd)
	factors.industrial = indFactors

	if indTax.delta < -5 then
		reasons.industrial = "High industrial taxes discourage factories"
	elseif indVacancyRatio > 0.4 and agg.industrialJobCapacity > 0 then
		reasons.industrial = "Vacant factories — less need for more industry"
	elseif utilPenalty > 6 then
		reasons.industrial = "Industry needs reliable utilities"
	elseif jobNeedScore > 15 then
		reasons.industrial = "Workers need more job openings"
	elseif indEmptyBonus > 0 then
		reasons.industrial = "Workforce ready for industry"
	else
		reasons.industrial = "Industry demand steady"
	end

	current = {
		residential = blend(current.residential, clamp01to100(rawRes)),
		commercial = blend(current.commercial, clamp01to100(rawCom)),
		industrial = blend(current.industrial, clamp01to100(rawInd)),
	}

	return DemandService.get()
end

return DemandService
