--!strict
--[[
	Pure Citizen Demographics, Education Strata,
	Household Wealth, Building Rent Pressure / Efficiency, and Production Balance rules.
	Zero Roblox APIs so Lune can test directly.
]]

local CityDemographicsRules = {}

export type EducationStrata = {
	uneducated: number,
	educated: number,
	wellEducated: number,
	highlyEducated: number,
	total: number,
	skilledShare: number,
}

export type LivingStandard = "Affluent" | "Prosperous" | "Comfortable" | "Modest" | "Struggling"

export type WealthStrata = {
	modest: number,
	comfortable: number,
	wealthy: number,
	total: number,
	prosperousShare: number,
	livingStandard: LivingStandard,
}

export type RentLabel = "Low" | "Fair" | "High"

export type BuildingRentStatus = {
	rentLabel: RentLabel,
	efficiencyPct: number,
	upgradeHint: string,
}

export type BalanceStatus = "Surplus" | "Balanced" | "Deficit"

export type ProductionBalance = {
	status: BalanceStatus,
	ratio01: number,
	net: number,
}

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function CityDemographicsRules.computeEducationStrata(educationLevel: number?, population: number?): EducationStrata
	local edu = math.clamp(cleanNum(educationLevel, 40), 0, 100)
	local pop = math.max(0, math.floor(cleanNum(population, 0)))
	if pop == 0 then
		return {
			uneducated = 0,
			educated = 0,
			wellEducated = 0,
			highlyEducated = 0,
			total = 0,
			skilledShare = 0,
		}
	end

	local e = edu / 100
	local highlyShare = math.clamp((e - 0.35) * 0.52, 0, 0.34)
	local wellShare = math.clamp((e - 0.12) * 0.58, 0, 0.38)
	local educatedShare = math.clamp(0.05 + e * 0.55 - highlyShare * 0.35, 0.02, 0.55)
	local usedShare = highlyShare + wellShare + educatedShare
	if usedShare > 1 then
		highlyShare /= usedShare
		wellShare /= usedShare
		educatedShare /= usedShare
	end

	local highly = math.floor(pop * highlyShare + 0.5)
	local well = math.floor(pop * wellShare + 0.5)
	local educated = math.floor(pop * educatedShare + 0.5)
	local allocated = highly + well + educated
	if allocated > pop then
		local excess = allocated - pop
		local trimEd = math.min(educated, excess)
		educated -= trimEd
		excess -= trimEd
		if excess > 0 then
			local trimWell = math.min(well, excess)
			well -= trimWell
			excess -= trimWell
		end
		if excess > 0 then
			highly = math.max(0, highly - excess)
		end
	end
	local uneducated = math.max(0, pop - highly - well - educated)
	local skilledShare = math.clamp((well + highly) / pop, 0, 1)

	return {
		uneducated = uneducated,
		educated = educated,
		wellEducated = well,
		highlyEducated = highly,
		total = pop,
		skilledShare = skilledShare,
	}
end

function CityDemographicsRules.computeWealthStrata(
	avgLandValue: number?,
	employmentRate: number?,
	avgTax: number?,
	population: number?
): WealthStrata
	local lv = math.clamp(cleanNum(avgLandValue, 50), 0, 100)
	local emp = math.clamp(cleanNum(employmentRate, 0.7), 0, 1)
	local tax = math.clamp(cleanNum(avgTax, 9), 0, 20)
	local pop = math.max(0, math.floor(cleanNum(population, 0)))
	local score = math.clamp((lv / 100) * 0.45 + emp * 0.40 + math.clamp((14 - tax) / 14, 0, 1) * 0.15, 0, 1)

	local livingStandard: LivingStandard = if score >= 0.78
		then "Affluent"
		elseif score >= 0.62 then "Prosperous"
		elseif score >= 0.45 then "Comfortable"
		elseif score >= 0.28 then "Modest"
		else "Struggling"

	if
		pop > 0
		and emp < 0.25
		and (livingStandard == "Affluent" or livingStandard == "Prosperous" or livingStandard == "Comfortable")
	then
		livingStandard = "Modest"
	end

	if pop == 0 then
		return {
			modest = 0,
			comfortable = 0,
			wealthy = 0,
			total = 0,
			prosperousShare = 0,
			livingStandard = livingStandard,
		}
	end

	local wealthyShare = math.clamp((score - 0.38) * 0.65, 0, 0.42)
	local comfortableShare = math.clamp(0.22 + score * 0.48 - wealthyShare * 0.25, 0.10, 0.62)
	local usedShare = wealthyShare + comfortableShare
	if usedShare > 1 then
		wealthyShare /= usedShare
		comfortableShare /= usedShare
	end

	local wealthy = math.floor(pop * wealthyShare + 0.5)
	local comfortable = math.floor(pop * comfortableShare + 0.5)
	if wealthy + comfortable > pop then
		local excess = wealthy + comfortable - pop
		local trimComf = math.min(comfortable, excess)
		comfortable -= trimComf
		excess -= trimComf
		if excess > 0 then
			wealthy = math.max(0, wealthy - excess)
		end
	end
	local modest = math.max(0, pop - wealthy - comfortable)
	local prosperousShare = math.clamp((comfortable + wealthy) / pop, 0, 1)

	return {
		modest = modest,
		comfortable = comfortable,
		wealthy = wealthy,
		total = pop,
		prosperousShare = prosperousShare,
		livingStandard = livingStandard,
	}
end

function CityDemographicsRules.computeBuildingRentStatus(
	landValue: number?,
	level: number?,
	taxRate: number?,
	activityMult: number?,
	occupied: number?,
	capacity: number?,
	pollutionScore: number?
): BuildingRentStatus
	local lv = math.clamp(cleanNum(landValue, 50), 0, 100)
	local lvl = math.clamp(math.floor(cleanNum(level, 1)), 1, 5)
	local tax = math.clamp(cleanNum(taxRate, 9), 0, 20)
	local act = math.clamp(cleanNum(activityMult, 1), 0, 1)
	local occ = math.max(0, cleanNum(occupied, 0))
	local cap = math.max(0, cleanNum(capacity, 0))
	local occRatio = if cap > 0 then math.clamp(occ / cap, 0, 1) else 1
	local pollution = if pollutionScore ~= nil then cleanNum(pollutionScore, 0) else 0

	local rentPressure = lv * 0.6 + tax * 2.5 - (lvl - 1) * 8
	local rentLabel: RentLabel = if rentPressure >= 68 then "High" elseif rentPressure >= 36 then "Fair" else "Low"
	local efficiencyPct = math.clamp(math.floor((act * 0.75 + occRatio * 0.25) * 100 + 0.5), 0, 100)

	local upgradeHint = if lvl >= 5
		then "Max level reached"
		elseif act < 0.7 then "Connect power, water, and sewage to raise efficiency"
		elseif rentLabel == "High" then "High rent/taxes slowing level-up — lower tax or improve services"
		elseif lv < lvl * 18 then string.format("Raise land value above %d with parks or civic services", lvl * 18)
		elseif pollution >= 0.4 then "High local pollution — separate industry or add parks/trees"
		elseif occRatio < 0.35 then "Low occupancy — attract more residents or jobs before leveling up"
		else "Conditions healthy — building is progressing toward next level"

	return {
		rentLabel = rentLabel,
		efficiencyPct = efficiencyPct,
		upgradeHint = upgradeHint,
	}
end

function CityDemographicsRules.computeProductionBalance(produced: number?, consumed: number?): ProductionBalance
	local prod = math.max(0, cleanNum(produced, 0))
	local cons = math.max(0, cleanNum(consumed, 0))
	local net = prod - cons
	local denom = math.max(1, prod + cons)
	local ratio01 = math.clamp(prod / denom, 0, 1)
	local eps = math.max(0.5, denom * 0.01)
	local status: BalanceStatus = if net > eps then "Surplus" elseif net < -eps then "Deficit" else "Balanced"
	return {
		status = status,
		ratio01 = ratio01,
		net = net,
	}
end

return table.freeze(CityDemographicsRules)
