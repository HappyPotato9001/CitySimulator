-- Pure unit tests for ContractRules (rotating contracts & dynamic event modifiers).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/ContractRules.luau"), { debugName = "ContractRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local initial = Rules.pickInitialContracts()
check(
	"pickInitialContracts creates 3 contracts spanning City, Rail, and Event",
	#initial == 3 and initial[1].category == "City" and initial[2].category == "Rail" and initial[3].category == "Event"
)

-- Progress evaluation
local prog1, done1 = Rules.evaluateProgress(initial[2], 3)
check("partial progress updates without completing", prog1.progress == 3 and not done1 and not prog1.completed)
local prog2, done2 = Rules.evaluateProgress(prog1, prog1.target)
check("reaching target marks justCompleted once", prog2.completed and done2)
local _, done3 = Rules.evaluateProgress(prog2, prog2.target + 10)
check("re-evaluating completed contract does not re-trigger justCompleted", not done3)

-- Rotation avoids duplicating completed or currently active IDs
local rotated = Rules.replaceCompleted(initial, initial[2].id, 2)
local ids = {}
local noDupes = true
for _, c in rotated do
	if ids[c.id] then
		noDupes = false
	end
	ids[c.id] = true
end
check(
	"replaceCompleted rotates to a new contract in the same category with no duplicates",
	#rotated == 3 and rotated[2].id ~= initial[2].id and rotated[2].category == "Rail" and noDupes
)

-- Dynamic modifiers: rush hour, festival, hazardous weather
local clearNoon = Rules.computeDynamicModifiers(12, "Clear", nil)
check(
	"clear midday has neutral modifiers",
	not clearNoon.rushHourActive
		and clearNoon.boardingMult == 1.0
		and clearNoon.fareMult == 1.0
		and clearNoon.brakeGripMult == 1.0
		and clearNoon.weatherBonusMult == 1.0
)

local morning = Rules.computeDynamicModifiers(8, "Clear", nil)
check(
	"morning rush hour boosts boarding and fares",
	morning.rushHourActive
		and morning.rushHourLabel == "Morning Rush Hour"
		and morning.boardingMult == 1.6
		and morning.fareMult == 1.25
)

local eveningStorm = Rules.computeDynamicModifiers(17.5, "Rain", "SpringFestival")
check(
	"evening rush + festival + rain stacks multipliers and reduces brake grip",
	eveningStorm.rushHourActive
		and eveningStorm.rushHourLabel == "Evening Rush Hour"
		and eveningStorm.hazardousWeather
		and eveningStorm.brakeGripMult == 0.85
		and eveningStorm.weatherBonusMult == 1.35
		and eveningStorm.boardingMult > 2.5
)

print(string.format("ContractRules: %d checks passed", checks))
