-- Pure unit tests for CityPulseRules (live reactive citizen feed).
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/CityPulseRules.luau"), { debugName = "CityPulseRules" })()

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local emptyFeed = Rules.generateFeed({ population = 0 })
check("starter city receives non-empty welcoming feed", #emptyFeed >= 1 and emptyFeed[1].id == "welcome_city")

local outageFeed = Rules.generateFeed({
	population = 80,
	happiness = 75,
	powerServed = 20,
	waterServed = 30,
	activeTrains = 2,
})
check(
	"utility outages surface warning posts before highlights",
	outageFeed[1].mood == "warning" and outageFeed[1].tag == "#Power" and outageFeed[2].tag == "#Water"
)

local railFeed = Rules.generateFeed({
	population = 120,
	happiness = 78,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	activeTrains = 3,
	taxRes = 7,
	taxCom = 7,
	taxInd = 7,
})
check(
	"healthy rail city surfaces #Rail highlight first",
	#railFeed >= 1 and railFeed[1].tag == "#Rail" and railFeed[1].mood == "positive"
)

local capped = Rules.generateFeed({
	population = 120,
	powerServed = 0,
	waterServed = 0,
	sewageServed = 0,
	congestion = 90,
	taxRes = 15,
	taxCom = 15,
	taxInd = 15,
	activeTrains = 2,
}, 3)
check("feed respects maxPosts cap and handles traffic/tax warnings", #capped == 3 and capped[1].mood == "warning")

local nanFeed = Rules.generateFeed({
	population = 0 / 0,
	happiness = 0 / 0,
	congestion = 0 / 0,
})
check("NaN snapshot fields sanitize cleanly", #nanFeed >= 1)

print(string.format("CityPulseRules: %d checks passed", checks))
