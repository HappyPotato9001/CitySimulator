--!strict
--[[
	5-bar RCI density demand calculation & factor attribution.
	Pure Luau (zero Roblox APIs so Lune can test directly).
]]

local CityDemandRules = {}

export type DemandDensityId = "RL" | "RM" | "RH" | "C" | "I"

export type DemandFactorItem = {
	label: string,
	delta: number,
}

export type DemandBarState = {
	id: DemandDensityId,
	shortLabel: string,
	label: string,
	value: number,
	trend: "up" | "down" | "flat",
	toolId: string,
	reason: string,
	factors: { DemandFactorItem },
}

export type DemandBreakdown = {
	bars: { DemandBarState },
	byId: { [string]: DemandBarState },
	topDriver: DemandFactorItem?,
}

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

-- The neutral point is eight percent. The same signed adjustment drives
-- simulation demand and the preview on a city with no simulation tick yet.
function CityDemandRules.taxFactor(zone: string, rate: number, weight: number?): DemandFactorItem
	local pct = math.clamp(cleanNum(rate, 8), 0, 20)
	return {
		label = string.format("%s tax · %d%%", zone, pct),
		delta = (8 - pct) * (weight or (if zone == "Residential" then 1.2 else 1)),
	}
end

local function cloneAndAppend(baseList: any, extraFactors: { DemandFactorItem }): { DemandFactorItem }
	local out: { DemandFactorItem } = {}
	if typeof(baseList) == "table" then
		for _, item in baseList do
			if typeof(item) == "table" and typeof(item.label) == "string" then
				local d = cleanNum(item.delta, 0)
				if math.abs(d) >= 0.5 then
					table.insert(out, {
						label = item.label,
						delta = math.floor(d * 10 + 0.5) / 10,
					})
				end
			end
		end
	end
	for _, item in extraFactors do
		if math.abs(item.delta) >= 0.5 then
			table.insert(out, {
				label = item.label,
				delta = math.floor(item.delta * 10 + 0.5) / 10,
			})
		end
	end
	table.sort(out, function(a: DemandFactorItem, b: DemandFactorItem)
		local absA = math.abs(a.delta)
		local absB = math.abs(b.delta)
		if absA ~= absB then
			return absA > absB
		end
		return a.label < b.label
	end)
	-- Keep the tax rate visible even on lots with many stronger drivers.
	while #out > 4 do
		table.remove(out, if string.find(out[#out].label, " tax · ", 1, true) then #out - 1 else #out)
	end
	return out
end

local function computeTrend(factors: { DemandFactorItem }): "up" | "down" | "flat"
	local net = 0
	for _, f in factors do
		net += f.delta
	end
	if net > 1.5 then
		return "up"
	elseif net < -1.5 then
		return "down"
	end
	return "flat"
end

function CityDemandRules.computeDensityBreakdown(state: any): DemandBreakdown
	local s = if typeof(state) == "table" then state else {}
	local demand = if typeof(s.demand) == "table" then s.demand else {}
	local reasons = if typeof(s.demandReasons) == "table" then s.demandReasons else {}
	local rawFactors = if typeof(s.demandFactors) == "table" then s.demandFactors else {}
	local agg = if typeof(s.aggregates) == "table" then s.aggregates else {}
	local services = if typeof(s.services) == "table" then s.services else {}
	local taxRates = if typeof(s.taxRates) == "table" then s.taxRates else {}
	local utilities = if typeof(s.utilities) == "table" then s.utilities else {}

	local function zoneBase(key: string, name: string): (number, { DemandFactorItem })
		local value = cleanNum(demand[key], 50)
		local list = rawFactors[key]
		if typeof(list) == "table" and #list > 0 then
			-- A live demand snapshot already includes tax in its smoothed score.
			return math.clamp(value, 0, 100), list
		end
		local factor = CityDemandRules.taxFactor(name, taxRates[key])
		return math.clamp(value + factor.delta, 0, 100), { factor }
	end
	local baseRes, resFactors = zoneBase("residential", "Residential")
	local baseCom, comFactors = zoneBase("commercial", "Commercial")
	local baseInd, indFactors = zoneBase("industrial", "Industrial")

	local pop = math.max(0, cleanNum(s.population, cleanNum(agg.population, 0)))
	local resCap = math.max(0, cleanNum(agg.residentialCapacity, 0))
	local resOcc = math.max(0, cleanNum(agg.residentialOccupied, pop))
	local resVac = math.max(0, cleanNum(agg.residentialVacant, math.max(0, resCap - resOcc)))
	local occShare = if resCap > 0 then math.clamp(resOcc / resCap, 0, 1) else 0
	local vacantJobs = math.max(0, cleanNum(agg.vacantJobs, cleanNum(s.vacantJobs, 0)))
	local totalJobs = math.max(0, cleanNum(agg.totalJobCapacity, 0))

	local landValue = math.clamp(cleanNum(s.avgLandValue, cleanNum(s.landValue, 45)), 0, 100)
	local education = math.clamp(cleanNum(services.educationLevel, cleanNum(services.education, 35)), 0, 100)
	local happiness = math.clamp(cleanNum(s.happiness, 55), 0, 100)

	local pwr = utilities.power
	local powerOk = not (
		typeof(pwr) == "table"
		and cleanNum(pwr.demand, 0) > 0
		and cleanNum(pwr.supplied, 0) < cleanNum(pwr.demand, 0) * 0.85
	)

	-- Low-density residential (detached homes): strong early-game & moderate land value
	local rlDelta = 0
	local rlExtras: { DemandFactorItem } = {}
	if landValue < 55 then
		rlDelta += 8
		table.insert(rlExtras, { label = "Spacious low-density appeal", delta = 8 })
	elseif landValue > 75 then
		rlDelta -= 10
		table.insert(rlExtras, { label = "High land cost slows single homes", delta = -10 })
	end
	if resVac >= 8 then
		rlDelta -= 8
		table.insert(rlExtras, { label = "Vacant homes available", delta = -8 })
	end
	local rlValue = math.floor(math.clamp(baseRes + rlDelta, 0, 100) + 0.5)
	local rlFactors = cloneAndAppend(resFactors, rlExtras)

	-- Medium-density residential (apartments): rises with population, occupancy & jobs
	local rmDelta = 0
	local rmExtras: { DemandFactorItem } = {}
	if pop < 10 then
		rmDelta -= 14
		table.insert(rmExtras, { label = "Early village scale", delta = -14 })
	elseif pop >= 20 then
		rmDelta += 6
		table.insert(rmExtras, { label = "Growing urban households", delta = 6 })
	end
	if occShare >= 0.65 and resCap > 0 then
		rmDelta += 8
		table.insert(rmExtras, { label = "High housing occupancy", delta = 8 })
	end
	if vacantJobs >= 6 or totalJobs >= 18 then
		rmDelta += 5
		table.insert(rmExtras, { label = "Nearby workplaces need workers", delta = 5 })
	end
	if landValue >= 40 then
		rmDelta += 4
		table.insert(rmExtras, { label = "Balanced land values", delta = 4 })
	end
	if not powerOk then
		rmDelta -= 6
		table.insert(rmExtras, { label = "Power shortfall slows density", delta = -6 })
	end
	local rmValue = math.floor(math.clamp(baseRes + rmDelta, 0, 100) + 0.5)
	local rmFactors = cloneAndAppend(resFactors, rmExtras)

	-- High-density residential (towers): needs larger city, higher land value, education & jobs
	local rhDelta = 0
	local rhExtras: { DemandFactorItem } = {}
	if pop < 30 then
		rhDelta -= 26
		table.insert(rhExtras, { label = "City too small for towers", delta = -26 })
	elseif pop < 80 then
		rhDelta -= 12
		table.insert(rhExtras, { label = "Emerging downtown population", delta = -12 })
	else
		rhDelta += 8
		table.insert(rhExtras, { label = "Strong metropolitan population", delta = 8 })
	end
	if landValue >= 60 then
		rhDelta += 10
		table.insert(rhExtras, { label = "High land value favors towers", delta = 10 })
	end
	if education >= 50 then
		rhDelta += 7
		table.insert(rhExtras, { label = "Educated workforce demand", delta = 7 })
	end
	if happiness >= 70 and vacantJobs >= 8 then
		rhDelta += 6
		table.insert(rhExtras, { label = "High-density job access", delta = 6 })
	end
	local rhValue = math.floor(math.clamp(baseRes + rhDelta, 0, 100) + 0.5)
	local rhFactors = cloneAndAppend(resFactors, rhExtras)

	local cValue = math.floor(baseCom + 0.5)
	local cFactors = cloneAndAppend(comFactors, {})
	if #cFactors == 0 then
		if pop >= 12 then
			cFactors = { { label = "Local shoppers & retail customers", delta = 5 } }
		else
			cFactors = { { label = "Waiting for more local shoppers", delta = -4 } }
		end
	end

	local iValue = math.floor(baseInd + 0.5)
	local iFactors = cloneAndAppend(indFactors, {})
	if #iFactors == 0 then
		if vacantJobs <= 4 then
			iFactors = { { label = "Available workforce & freight demand", delta = 6 } }
		else
			iFactors = { { label = "Open factory jobs waiting to fill", delta = -5 } }
		end
	end

	local bars: { DemandBarState } = {
		{
			id = "RL",
			shortLabel = "RL",
			label = "Low-Density Homes",
			value = rlValue,
			trend = computeTrend(rlFactors),
			toolId = "ZoneResidential",
			reason = if typeof(reasons.residential) == "string" and reasons.residential ~= ""
				then reasons.residential
				else "Single-family neighborhood demand",
			factors = rlFactors,
		},
		{
			id = "RM",
			shortLabel = "RM",
			label = "Medium / Apartments",
			value = rmValue,
			trend = computeTrend(rmFactors),
			toolId = "ZoneApartments",
			reason = if typeof(reasons.residential) == "string" and reasons.residential ~= ""
				then reasons.residential
				else "Mid-rise apartment housing demand",
			factors = rmFactors,
		},
		{
			id = "RH",
			shortLabel = "RH",
			label = "High-Density Towers",
			value = rhValue,
			trend = computeTrend(rhFactors),
			toolId = "ZoneApartments",
			reason = if pop < 30
				then "Grow city population & land values to unlock tower demand"
				elseif rhValue < 50 then (if pop < 80
					then "Grow population past 80 to spark downtown tower demand"
					elseif landValue < 60 then "Raise land value above 60 with parks & services for towers"
					elseif education < 50 then "Expand schools to lift education (50+) for tower demand"
					else "Urban tower & high-capacity living demand")
				else "Urban tower & high-capacity living demand",
			factors = rhFactors,
		},
		{
			id = "C",
			shortLabel = "C",
			label = "Commercial",
			value = cValue,
			trend = computeTrend(cFactors),
			toolId = "ZoneCommercial",
			reason = if typeof(reasons.commercial) == "string" and reasons.commercial ~= ""
				then reasons.commercial
				else "Local retail & services demand",
			factors = cFactors,
		},
		{
			id = "I",
			shortLabel = "I",
			label = "Industrial & Offices",
			value = iValue,
			trend = computeTrend(iFactors),
			toolId = "ZoneIndustrial",
			reason = if typeof(reasons.industrial) == "string" and reasons.industrial ~= ""
				then reasons.industrial
				else "Production, cargo & jobs demand",
			factors = iFactors,
		},
	}

	local byId: { [string]: DemandBarState } = {}
	local topDriver: DemandFactorItem? = nil
	for _, bar in bars do
		byId[bar.id] = bar
		for _, factor in bar.factors do
			if not topDriver or math.abs(factor.delta) > math.abs(topDriver.delta) then
				topDriver = factor
			end
		end
	end

	return {
		bars = bars,
		byId = byId,
		topDriver = topDriver,
	}
end

return CityDemandRules
