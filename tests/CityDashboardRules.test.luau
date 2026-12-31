local Rules = require("../src/shared/CityDashboardRules")

do
	local adjusted = Rules.validateFunding({ Safety = 1.25, Transit = 0.5, Water = 1.5 })
	assert(adjusted.Fire == 1.25 and adjusted.Police == 1.25)
	assert(Rules.fundingFor({ Fire = 0.5, Police = 1.5 }, "Safety") == 1)
	assert(Rules.fundingHappiness(adjusted, { Safety = true, Water = true }) > 0)
	assert(Rules.fundingHappiness(adjusted, { Transit = true }) < 0)
	assert(Rules.fundingHappiness(adjusted, {}) == 0)
	for _, invalid in
		{
			{},
			{ Power = 0 / 0 },
			{ Power = 1, Transit = 0.49 },
			{ Safety = 1, Fire = 0.5 },
			{ Unknown = 1 },
			{ Water = 1.51 },
			{ Education = "1" },
		}
	do
		assert(Rules.validateFunding(invalid) == nil)
	end
end

do
	local rows = Rules.cashflow(
		{ totalIncome = 120, totalExpenses = 60, bondRepayment = 12, ticketRevenue = 30, transitMaintenance = 45 },
		1
	)
	assert(rows[4].net == -15)
	assert(rows[#rows - 1].net == 48 and rows[#rows].net == 2)
end

do
	local city = {
		tickId = 5,
		day = 2,
		population = 30,
		unemployment = 0,
		vacantJobs = 6,
		aggregates = { residentialVacant = 0 },
		traffic = { overallCongestion = 40 },
		utilities = { water = { demand = 40, generation = 60, supplied = 20, disconnectedBuildings = 2 } },
	}
	city.aggregates.serviceIssues = { Water = { count = 2 } }
	local before = Rules.growthReading(city)
	assert(before.advice:find("50%%") and before.advice:find("water pipes"))
	assert(Rules.growthComparison(before, before):find("Waiting"))
	city.utilities.water.disconnectedBuildings = 0
	city.utilities.water.generation = 20
	assert(Rules.growthReading(city).advice:find("Expand water supply"))
	city.utilities.water.generation = 60
	city.utilities.water.supplied = 40
	assert(Rules.growthReading(city).advice:find("apartments"))
	city.tickId = 6
	city.aggregates.serviceIssues = {}
	city.population = 37
	city.vacantJobs = 2
	city.traffic.overallCongestion = 35
	local change = Rules.growthComparison(Rules.growthReading(city), before)
	assert(change:find("+7 residents", 1, true) and change:find("-4 open jobs", 1, true))
	assert(change:find("-5 congestion points", 1, true))
	assert(change:find("Water 2 → 0", 1, true))
end

-- 1. Tax sentiment bands
assert(Rules.taxSentiment(0).label == "Stimulus" and Rules.taxSentiment(5).tone == "success")
assert(Rules.taxSentiment(8).label == "Low" and Rules.taxSentiment(8).tone == "info")
assert(Rules.taxSentiment(9).label == "Balanced" and Rules.taxSentiment(11).tone == "neutral")
assert(Rules.taxSentiment(12).label == "High" and Rules.taxSentiment(14).tone == "warning")
assert(Rules.taxSentiment(18).label == "Punitive" and Rules.taxSentiment(20).tone == "danger")

-- 2. Tax and service budget steppers
assert(Rules.stepTaxRate(9, 1) == 10 and Rules.stepTaxRate(0, -1) == 0 and Rules.stepTaxRate(20, 5) == 20)
assert(math.abs(Rules.stepServiceBudget(1.0, 0.1) - 1.1) < 1e-6)
assert(math.abs(Rules.stepServiceBudget(0.5, -0.2) - 0.5) < 1e-6)
assert(math.abs(Rules.stepServiceBudget(1.5, 0.2) - 1.5) < 1e-6)

-- 3. Income vs expense shares (including zero and NaN safety)
local eq = Rules.incomeExpenseShares(1000, 500)
assert(math.abs(eq.incomeShare - 1) < 1e-6 and math.abs(eq.expenseShare - 0.5) < 1e-6 and eq.net == 500)
local zero = Rules.incomeExpenseShares(0, 0)
assert(zero.incomeShare == 0 and zero.expenseShare == 0 and zero.net == 0)
local bad = Rules.incomeExpenseShares(0 / 0, -50)
assert(bad.incomeShare == 0 and bad.expenseShare == 0 and bad.net == 0)

-- 4. Factor filtering and descending magnitude sorting
local sorted = Rules.topFactors({
	{ label = "Small", delta = 0.1 },
	{ label = "NaN", delta = 0 / 0 },
	{ label = "Taxes", delta = -4.2 },
	{ label = "Employment", delta = 8.5 },
	{ label = "Transit", delta = 2.5 },
}, 2)
assert(#sorted == 2 and sorted[1].label == "Employment" and sorted[2].label == "Taxes")

-- 5. All 20 Info Views resolve cleanly for both populated and nil snapshots
assert(#Rules.INFO_VIEWS == 20, "all 20 CS2 info views present")
local sampleSnap = {
	happiness = 78,
	avgLandValue = 64,
	zoneCount = 30,
	roadCount = 45,
	districts = { { id = "d1" } },
	happinessReasons = { "Great transit coverage" },
	utilities = {
		power = { generation = 100, supplied = 90, demand = 100 },
		water = { generation = 80, supplied = 80, demand = 80 },
		sewage = { generation = 60, supplied = 60, demand = 60 },
	},
	businessOps = { congestion = 25 },
	traffic = { activeVehicles = 14, activeRoutes = 3 },
	activeDisaster = "Spring Blossom Festival",
	taxRates = { residential = 7, commercial = 8, industrial = 8 },
	aggregates = {
		population = 120,
		buildingCount = 24,
		residentialOccupied = 40,
		residentialCapacity = 50,
		residentialVacant = 10,
		availableWorkers = 60,
		totalJobsFilled = 57,
		roadAccessShare = 1,
		abandonedCount = 0,
		industrialJobsFilled = 12,
		levelCounts = { 10, 6, 4, 3, 1 },
	},
	services = {
		fireCoverageShare = 0.9,
		fireStations = 1,
		policeCoverageShare = 0.85,
		policeStations = 1,
		healthcareCoverageShare = 0.8,
		healthcareQuality = 75,
		educationCoverageShare = 0.7,
		educationLevel = 65,
		cleanliness = 88,
		wasteBacklog = 0,
		crimeRisk = 15,
	},
}

for _, def in Rules.INFO_VIEWS do
	local live = Rules.infoViewSummary(def.id, sampleSnap)
	assert(live.title ~= "" and live.meterLabel ~= "" and live.detail ~= "")
	assert(live.meter01 >= 0 and live.meter01 <= 1)

	local empty = Rules.infoViewSummary(def.id, nil)
	assert(empty.title == live.title and empty.meter01 >= 0 and empty.meter01 <= 1)
end

-- 6. Enriched CS2 telemetry inside infoViewSummary
do
	local edu = Rules.infoViewSummary("Education", sampleSnap)
	assert(string.find(edu.detail, "Skilled workforce", 1, true) ~= nil, "Education summary surfaces skilled workforce")
	local lv = Rules.infoViewSummary("LandValue", sampleSnap)
	assert(string.find(lv.detail, "living standard", 1, true) ~= nil, "LandValue summary surfaces living standard")
	local happy = Rules.infoViewSummary("Happiness", sampleSnap)
	assert(
		string.find(happy.detail, "Spring Blossom Festival", 1, true) ~= nil,
		"Happiness summary surfaces active city event"
	)
	local traf = Rules.infoViewSummary("Traffic", sampleSnap)
	assert(string.find(traf.detail, "3 transit routes", 1, true) ~= nil, "Traffic summary surfaces transit routes")
end

do
	local compact, identity, weather, speeds = Rules.hudLayout(320)
	assert(compact and not identity and not weather and not speeds)
	compact, identity, weather, speeds = Rules.hudLayout(667)
	assert(compact and not identity and not weather and not speeds)
	compact, identity, weather, speeds = Rules.hudLayout(820)
	assert(not compact and identity and not weather and not speeds)
	compact, identity, weather, speeds = Rules.hudLayout(1024)
	assert(not compact and identity and weather and not speeds)
	compact, identity, weather, speeds = Rules.hudLayout(1280)
	assert(not compact and identity and weather and speeds)
end

-- Mayor's City Report Card
do
	local emptyCard = Rules.cityReportCard(nil)
	assert(emptyCard.score >= 0 and emptyCard.score <= 100 and emptyCard.grade ~= "", "nil fallback report card")
	local sCard = Rules.cityReportCard({
		happiness = 95,
		utilities = {
			power = { demand = 100, supplied = 100 },
			water = { demand = 100, supplied = 100 },
			sewage = { demand = 100, supplied = 100 },
		},
		aggregates = { availableWorkers = 100, totalJobsFilled = 98 },
		budget = { net = 500 },
		traffic = { avgCongestion = 5 },
		services = { cleanliness = 96 },
	})
	assert(sCard.grade == "S" and sCard.tone == "success" and sCard.score >= 90, "thriving city earns Grade S")
	local dCard = Rules.cityReportCard({
		happiness = 15,
		utilities = {
			power = { demand = 100, supplied = 10 },
			water = { demand = 100, supplied = 10 },
			sewage = { demand = 100, supplied = 10 },
		},
		aggregates = { availableWorkers = 100, totalJobsFilled = 20 },
		budget = { net = -400 },
		traffic = { avgCongestion = 85 },
		services = { cleanliness = 25 },
	})
	assert(dCard.grade == "D" and dCard.tone == "danger" and dCard.score < 48, "struggling city earns Grade D")
	assert(dCard.topPriority ~= "" and sCard.topStrength ~= "", "report card provides strength and priority")
end

print(
	"CityDashboardRules: responsive HUD, tax sentiment, steppers, cashflow shares, factors, 20 info views, and report card passed."
)
