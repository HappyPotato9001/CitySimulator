-- Pure unit tests for RailModelRules: deterministic liveries, Part ceilings,
-- monotonic tier scaling, and 2-car train ceilings.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/RailModelRules.luau"), { debugName = "RailModelRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Deterministic livery tests
local a1 = Rules.liveryForSeed(101)
local a2 = Rules.liveryForSeed(101)
local b1 = Rules.liveryForSeed(102)
check("same seed yields identical livery", a1.name == a2.name and a1.stripe[1] == a2.stripe[1])
check("different seeds vary livery", a1.name ~= b1.name)
check("NaN/negative seeds stay valid", Rules.liveryForSeed(0 / 0).name ~= nil and Rules.liveryForSeed(-7).name ~= nil)
local expLiv0 = Rules.liveryForStyle("Express", 0)
local expLiv1 = Rules.liveryForStyle("Express", 1)
local frtLiv = Rules.liveryForStyle("Freight", 0)
check(
	"Express liveries select IvoryCobalt or SilverCrimson deterministically",
	expLiv0.name == "IvoryCobalt" and expLiv1.name == "SilverCrimson"
)
check("Freight livery selects MistAmber", frtLiv.name == "MistAmber")

-- Ceiling and monotonic scaling tests across all archetypes and 4 tiers
local kinds = {
	"powerCar",
	"trailer",
	"freightLoco",
	"flatcar",
	"smallHalt",
	"throughStation",
	"terminal",
	"depot",
	"trackSegment",
	"crossingKit",
}
for _, kind in kinds do
	local prev = 0
	for _, tier in Rules.TIERS do
		local count = Rules.partCounts(tier)[kind]
		local ceiling = Rules.CEILINGS[kind][tier]
		check(kind .. " " .. tier .. " within ceiling", count > 0 and count <= ceiling)
		check(kind .. " " .. tier .. " monotonic", count >= prev)
		prev = count
	end
end

-- Combined 2-car train ceilings (powerCar + trailer)
for _, tier in Rules.TIERS do
	local counts = Rules.partCounts(tier)
	local twoCar = counts.powerCar + counts.trailer
	check("2-car train within ceiling at " .. tier, twoCar <= Rules.TWO_CAR_TRAIN_CEILINGS[tier])
end
check("trailer seat count matches 4 longitudinal benches", Rules.TRAILER_SEAT_COUNT == 4)

-- Standardized 4-stud gauge, flush Y stacking, and catenary clearance
local g = Rules.TRACK_GEOMETRY
check("standardized 4-stud gauge (+/-2)", g.GAUGE == 4 and g.GAUGE_HALF == 2)
local ballastTop = g.BALLAST_Y + g.BALLAST_HEIGHT * 0.5
local sleeperBot = g.SLEEPER_Y - g.SLEEPER_HEIGHT * 0.5
local sleeperTop = g.SLEEPER_Y + g.SLEEPER_HEIGHT * 0.5
local railBot = g.RAIL_Y - g.RAIL_HEIGHT * 0.5
check(
	"flush non-clipping Y stacking (ballast -> sleeper -> rail)",
	math.abs(ballastTop - sleeperBot) < 1e-6 and math.abs(sleeperTop - railBot) < 1e-6
)
check(
	"catenary mast sits cleanly outside train clearance envelope",
	math.abs(g.CATENARY_MAST_X) > g.TRAIN_HALF_WIDTH and g.CATENARY_ARM_Y > g.TRAIN_TOP_Y
)

print(string.format("RailModelRules: %d checks passed", checks))
