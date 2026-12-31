-- Pure unit tests for CityDemandRules (CS2 5-bar RCI density breakdown & factor attribution).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/CityDemandRules.luau"), { debugName = "CityDemandRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- 1. Brand new village favors Low-Density (RL) over Medium (RM) and High-Density Towers (RH)
local early = Rules.computeDensityBreakdown({
	population = 0,
	happiness = 55,
	landValue = 40,
	demand = { residential = 70, commercial = 42, industrial = 58 },
	aggregates = { residentialCapacity = 0, residentialOccupied = 0, residentialVacant = 0, vacantJobs = 0 },
	services = { education = 20 },
	taxRates = { residential = 8 },
})
check("returns all 5 CS2 RCI bars", #early.bars == 5)
check(
	"early village ranks RL > RM > RH while preserving C and I",
	early.byId.RL.value > early.byId.RM.value
		and early.byId.RM.value > early.byId.RH.value
		and early.byId.C.value == 42
		and early.byId.I.value == 58
)
check(
	"each bar maps to valid zone tool and populated factors",
	early.byId.RL.toolId == "ZoneResidential"
		and early.byId.RM.toolId == "ZoneApartments"
		and early.byId.C.toolId == "ZoneCommercial"
		and early.byId.I.toolId == "ZoneIndustrial"
		and #early.byId.RL.factors >= 1
		and #early.byId.RH.factors >= 1
)

-- 2. Mature high-land-value, well-educated city shifts demand toward RM and RH towers
local mature = Rules.computeDensityBreakdown({
	population = 140,
	happiness = 78,
	landValue = 82,
	demand = { residential = 64, commercial = 71, industrial = 55 },
	demandFactors = {
		residential = { { label = "Strong job market", delta = 9 }, { label = "Clean streets", delta = 4 } },
		commercial = { { label = "Busy shoppers", delta = 7 } },
		industrial = { { label = "Freight exports", delta = 5 } },
	},
	aggregates = {
		residentialCapacity = 150,
		residentialOccupied = 140,
		residentialVacant = 10,
		vacantJobs = 12,
		totalJobCapacity = 90,
	},
	services = { education = 68 },
	taxRates = { residential = 9 },
})
check(
	"mature high-land-value city boosts RH/RM above RL",
	mature.byId.RH.value > mature.byId.RL.value and mature.byId.RM.value > mature.byId.RL.value
)
check(
	"topDriver selects strongest demand driver across all bars",
	mature.topDriver ~= nil and math.abs(mature.topDriver.delta) >= 9
)

-- 3. Factors sorted descending by absolute magnitude and capped at 4
local rhSorted = true
for i = 2, #mature.byId.RH.factors do
	if math.abs(mature.byId.RH.factors[i].delta) > math.abs(mature.byId.RH.factors[i - 1].delta) then
		rhSorted = false
		break
	end
end
check("bar factors are sorted descending by impact and capped <= 4", rhSorted and #mature.byId.RH.factors <= 4)

-- 4. Empty / NaN state sanitizes cleanly without crashing
local fallback = Rules.computeDensityBreakdown({
	population = 0 / 0,
	landValue = 0 / 0,
	demand = { residential = 0 / 0, commercial = -50, industrial = 999 },
})
check(
	"NaN and out-of-range inputs clamp cleanly inside [0, 100]",
	fallback.byId.RL.value >= 0
		and fallback.byId.RL.value <= 100
		and fallback.byId.C.value == 0
		and fallback.byId.I.value == 100
)

local function forecast(rate)
	return Rules.computeDensityBreakdown({ taxRates = { residential = rate, commercial = rate, industrial = rate } })
end
local low, high = forecast(0), forecast(20)
for id, bar in low.byId do
	check(id .. " responds to tax policy", bar.value > high.byId[id].value)
end
local tax = Rules.taxFactor("Industrial", 20)
local live = Rules.computeDensityBreakdown({
	demand = { industrial = 32 },
	taxRates = { industrial = 20 },
	demandFactors = { industrial = { tax } },
})
check("live demand includes tax exactly once", live.byId.I.value == 32 and tax.delta == -12)
check("tax cut encourages growth", Rules.taxFactor("Commercial", 5).delta == 3)

-- 5. Dynamic RH bottleneck reason when high-density demand is below 50
local rhPopGate = Rules.computeDensityBreakdown({
	population = 40,
	landValue = 40,
	demand = { residential = 45, commercial = 50, industrial = 50 },
	services = { education = 20 },
})
check(
	"RH reason names population > 80 gate when pop in [30..79]",
	string.find(rhPopGate.byId.RH.reason, "80", 1, true) ~= nil
)
local rhLvGate = Rules.computeDensityBreakdown({
	population = 90,
	landValue = 40,
	demand = { residential = 35, commercial = 50, industrial = 50 },
	services = { education = 20 },
})
check(
	"RH reason names land value > 60 gate once pop >= 80",
	string.find(string.lower(rhLvGate.byId.RH.reason), "land value", 1, true) ~= nil
)
local rhEduGate = Rules.computeDensityBreakdown({
	population = 90,
	landValue = 70,
	demand = { residential = 25, commercial = 50, industrial = 50 },
	services = { education = 20 },
})
check(
	"RH reason names education gate once pop >= 80 and landValue >= 60",
	string.find(string.lower(rhEduGate.byId.RH.reason), "education", 1, true) ~= nil
)
print(string.format("CityDemandRules: %d checks passed", checks))
