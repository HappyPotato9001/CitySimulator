-- Pure unit tests for CityProgressionRules (CS2-style 10-tier city XP & ranks).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/CityProgressionRules.luau"), { debugName = "CityProgressionRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

check("defines 10 progression levels", #Rules.LEVELS == 10)

local monotonic = true
for i = 2, #Rules.LEVELS do
	if Rules.LEVELS[i].minXp <= Rules.LEVELS[i - 1].minXp then
		monotonic = false
		break
	end
end
check("level XP thresholds strictly increase across all 10 tiers", monotonic)

local s0 = Rules.resolveLevel(0)
check("0 XP resolves to Level 1 Tiny Village", s0.level == 1 and s0.title == "Tiny Village" and not s0.isMax)

local s2 = Rules.resolveLevel(120)
check("120 XP reaches Level 2 Small Village", s2.level == 2 and s2.title == "Small Village" and s2.progress01 == 0)

local sMax = Rules.resolveLevel(15000)
check(
	"15000 XP reaches max Level 10 Megalopolis cleanly",
	sMax.level == 10 and sMax.title == "Megalopolis" and sMax.isMax and sMax.progress01 == 1
)

local xpBase = Rules.computeXp({ population = 0, roadCount = 10, buildingCount = 2, happiness = 40 })
local xpRail = Rules.computeXp({
	population = 20,
	roadCount = 10,
	buildingCount = 2,
	happiness = 65,
	activeTrains = 2,
	unlockedMilestones = 1,
})
check("XP increases with population, happiness, trains, and milestones", xpBase == 88 and xpRail > xpBase)

local xpNaN = Rules.computeXp({ population = 0 / 0, roadCount = -5, buildingCount = 0, happiness = 0 / 0 })
local sNeg = Rules.resolveLevel(-500)
check("NaN and negative inputs sanitize safely to 0 / Level 1", xpNaN == 0 and sNeg.level == 1 and sNeg.xp == 0)

local p0 = Rules.nextMilestonePreview(s0)
check(
	"nextMilestonePreview returns Level 2 grant and remaining XP from Level 1",
	p0.nextLevel == 2 and p0.nextTitle == "Small Village" and p0.xpRemaining == 120 and p0.nextGrantMoney == 2000
)
local pMax = Rules.nextMilestonePreview(sMax)
check(
	"nextMilestonePreview returns nil nextLevel at max rank",
	pMax.nextLevel == nil and pMax.nextTitle == nil and pMax.xpRemaining == 0 and pMax.nextGrantMoney == 0
)

print(string.format("CityProgressionRules: %d checks passed", checks))
