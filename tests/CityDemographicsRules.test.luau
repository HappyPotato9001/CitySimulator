local CityDemographicsRules = require("../src/shared/CityDemographicsRules")

local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

-- 1. Education strata across low, mid, high education levels and sanitization
do
	local empty = CityDemographicsRules.computeEducationStrata(50, 0)
	check(
		empty.total == 0
			and empty.uneducated == 0
			and empty.educated == 0
			and empty.wellEducated == 0
			and empty.highlyEducated == 0
			and empty.skilledShare == 0,
		"Zero population yields zero education strata"
	)

	local low = CityDemographicsRules.computeEducationStrata(0, 120)
	local mid = CityDemographicsRules.computeEducationStrata(50, 120)
	local high = CityDemographicsRules.computeEducationStrata(100, 120)

	for _, s in { low, mid, high } do
		local sum = s.uneducated + s.educated + s.wellEducated + s.highlyEducated
		check(sum == 120 and s.total == 120, "Education strata sum strictly to exact population")
	end
	check(
		low.skilledShare < mid.skilledShare and mid.skilledShare < high.skilledShare,
		"Skilled share increases monotonically"
	)

	local oddPop = CityDemographicsRules.computeEducationStrata(99, 1)
	check(
		oddPop.uneducated + oddPop.educated + oddPop.wellEducated + oddPop.highlyEducated == 1,
		"Single resident rounds cleanly without exceeding pop"
	)

	local sanitized = CityDemographicsRules.computeEducationStrata(0 / 0, -25)
	check(sanitized.total == 0 and sanitized.skilledShare == 0, "NaN education and negative pop sanitize cleanly")
end

-- 2. Household wealth strata and living standard ratings
do
	local poor = CityDemographicsRules.computeWealthStrata(10, 0.2, 16, 200)
	local mid = CityDemographicsRules.computeWealthStrata(55, 0.75, 9, 200)
	local rich = CityDemographicsRules.computeWealthStrata(92, 0.98, 5, 200)

	for _, w in { poor, mid, rich } do
		local sum = w.modest + w.comfortable + w.wealthy
		check(sum == 200 and w.total == 200, "Wealth strata sum strictly to exact population")
	end
	check(poor.livingStandard == "Struggling", "Low LV + low employment + high tax = Struggling")
	check(
		mid.livingStandard == "Prosperous" or mid.livingStandard == "Comfortable",
		"Balanced city resolves to Comfortable/Prosperous"
	)
	check(rich.livingStandard == "Affluent", "High LV + high employment + low tax = Affluent")
	check(
		poor.prosperousShare < mid.prosperousShare and mid.prosperousShare < rich.prosperousShare,
		"Prosperous share rises monotonically"
	)

	local zeroPop = CityDemographicsRules.computeWealthStrata(80, 0.9, 8, 0)
	check(
		zeroPop.total == 0 and zeroPop.modest == 0 and zeroPop.comfortable == 0 and zeroPop.wealthy == 0,
		"Zero pop yields zero households"
	)

	local nanWealth = CityDemographicsRules.computeWealthStrata(0 / 0, math.huge, 0 / 0, 10)
	check(nanWealth.modest + nanWealth.comfortable + nanWealth.wealthy == 10, "NaN/inf wealth inputs sanitize safely")
end

-- 3. Building rent pressure, efficiency, and actionable upgrade hints
do
	local maxLvl = CityDemographicsRules.computeBuildingRentStatus(60, 5, 9, 1, 10, 10)
	check(
		maxLvl.upgradeHint == "Max level reached" and maxLvl.efficiencyPct == 100,
		"Level 5 building at full activity & occupancy"
	)

	local outage = CityDemographicsRules.computeBuildingRentStatus(60, 2, 9, 0.35, 8, 10)
	check(
		string.find(outage.upgradeHint, "power, water, and sewage", 1, true) ~= nil and outage.efficiencyPct < 60,
		"Low utility activity surfaces utility hint and drops efficiency"
	)

	local highRent = CityDemographicsRules.computeBuildingRentStatus(85, 1, 15, 1, 10, 10)
	check(
		highRent.rentLabel == "High" and string.find(highRent.upgradeHint, "High rent", 1, true) ~= nil,
		"High rent flagged when LV + tax exceed level tolerance"
	)

	local lowLv = CityDemographicsRules.computeBuildingRentStatus(25, 3, 6, 1, 10, 10)
	check(
		lowLv.rentLabel == "Low" and string.find(lowLv.upgradeHint, "Raise land value above 54", 1, true) ~= nil,
		"Low LV gives exact target threshold"
	)

	local healthy = CityDemographicsRules.computeBuildingRentStatus(65, 2, 6, 1, 10, 10)
	check(
		healthy.rentLabel == "Fair"
			and string.find(healthy.upgradeHint, "progressing toward next level", 1, true) ~= nil,
		"Healthy lot reports progressing"
	)

	local polluted = CityDemographicsRules.computeBuildingRentStatus(65, 2, 6, 1, 10, 10, 0.55)
	check(
		string.find(string.lower(polluted.upgradeHint), "pollution", 1, true) ~= nil,
		"High local pollution surfaces actionable pollution hint"
	)

	local lowOcc = CityDemographicsRules.computeBuildingRentStatus(65, 2, 6, 1, 2, 10)
	check(
		string.find(string.lower(lowOcc.upgradeHint), "occupancy", 1, true) ~= nil,
		"Low occupancy (< 35%) surfaces actionable occupancy hint"
	)
end

-- 4. Production balance meter classification
do
	local surplus = CityDemographicsRules.computeProductionBalance(120, 80)
	check(
		surplus.status == "Surplus" and surplus.net == 40 and surplus.ratio01 == 0.6,
		"Production surplus computed accurately"
	)

	local balanced = CityDemographicsRules.computeProductionBalance(50, 50)
	check(
		balanced.status == "Balanced" and balanced.net == 0 and balanced.ratio01 == 0.5,
		"Balanced production = 0.5 ratio"
	)

	local deficit = CityDemographicsRules.computeProductionBalance(30, 90)
	check(
		deficit.status == "Deficit" and deficit.net == -60 and deficit.ratio01 == 0.25,
		"Deficit reflects negative net"
	)

	local empty = CityDemographicsRules.computeProductionBalance(0, 0)
	check(empty.status == "Balanced" and empty.net == 0 and empty.ratio01 == 0, "Zero goods produces balanced 0 ratio")

	local nearEqual = CityDemographicsRules.computeProductionBalance(100.2, 100)
	check(nearEqual.status == "Balanced", "Tiny floating delta inside 1% deadband reads Balanced")
end

-- 5. Zero-education baseline, mass-unemployment living standard cap, and seasonal utilityDemandMult
do
	local noSchools = CityDemographicsRules.computeEducationStrata(0, 120)
	check(noSchools.educated <= 7 and noSchools.uneducated >= 113, "No-school city starts mostly uneducated")

	local unemployedRich = CityDemographicsRules.computeWealthStrata(95, 0.1, 5, 100)
	check(
		unemployedRich.livingStandard == "Modest",
		"Mass-unemployment city cannot be rated Comfortable/Prosperous/Affluent"
	)

	local SeasonRules = require("../src/shared/CitySeasonRules")
	local spring = SeasonRules.resolveSeason(1)
	local summer = SeasonRules.resolveSeason(16)
	local winter = SeasonRules.resolveSeason(46)
	check(
		spring.utilityDemandMult == 1.0 and summer.utilityDemandMult == 1.10 and winter.utilityDemandMult == 1.12,
		"resolveSeason includes utilityDemandMult for heating/cooling demand"
	)
end

print(string.format("CityDemographicsRules: %d checks passed.", passed))
