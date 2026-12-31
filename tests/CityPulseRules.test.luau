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

check(
	"infoViewForTag maps CS2 hashtags to matching Info Views",
	Rules.infoViewForTag("#Power") == "Power"
		and Rules.infoViewForTag("#Water") == "Water"
		and Rules.infoViewForTag("#Utilities") == "Sewage"
		and Rules.infoViewForTag("#Traffic") == "Traffic"
		and Rules.infoViewForTag("#Rail") == "Traffic"
		and Rules.infoViewForTag("#Taxes") == "LandValue"
		and Rules.infoViewForTag("#Explore") == nil
)
check(
	"outageFeed attaches click-to-view InfoViewIds on #Power and #Water posts",
	outageFeed[1].infoViewId == "Power" and outageFeed[2].infoViewId == "Water"
)

check("#Clean maps to Waste Info View", Rules.infoViewForTag("#Clean") == "Waste")
local cleanFeed = Rules.generateFeed({
	population = 50,
	happiness = 60,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	cleanliness = 90,
}, 6)
local sawCleanWaste = false
for _, post in cleanFeed do
	if post.tag == "#Clean" and post.infoViewId == "Waste" then
		sawCleanWaste = true
	end
end
check("#Clean post carries Waste infoViewId", sawCleanWaste)

local urgentFeed = Rules.generateFeed({
	population = 80,
	powerServed = 20,
	waterServed = 20,
	sewageServed = 20,
	congestion = 85,
	devPointsAvailable = 2,
}, 4)
local allWarnings = #urgentFeed == 4
for _, post in urgentFeed do
	if post.mood ~= "warning" then
		allWarnings = false
	end
end
check("dev_points never crowds out 4 active urgent warnings", allWarnings)

local autumnFeed = Rules.generateFeed({
	population = 50,
	happiness = 60,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	seasonId = "Autumn",
	temperatureC = 11,
	weatherId = "Clear",
}, 6)
local sawAutumn = false
for _, post in autumnFeed do
	if post.id == "autumn_leaves" and post.tag == "#Autumn" then
		sawAutumn = true
	end
end
check("Autumn season emits dedicated #Autumn chatter", sawAutumn)

local springFeed = Rules.generateFeed({
	population = 50,
	happiness = 60,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	seasonId = "Spring",
	temperatureC = 16,
	weatherId = "Clear",
}, 6)
local sawSpring = false
for _, post in springFeed do
	if post.id == "spring_bloom" and post.tag == "#Spring" then
		sawSpring = true
	end
end
check("Spring season emits dedicated #Spring chatter", sawSpring)

local awardFeed = Rules.generateFeed({
	population = 120,
	happiness = 90,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	cleanliness = 90,
}, 8)
local sawAward = false
for _, post in awardFeed do
	if post.id == "mayor_award" and post.tag == "#MayorAward" and post.infoViewId == "Happiness" then
		sawAward = true
	end
end
check("High happiness & population emits #MayorAward mapped to Happiness Info View", sawAward)

-- Rail bottleneck, deficit, and rush-hour diagnostics
local crowdedFeed = Rules.generateFeed({
	population = 120,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	maxWaitingCommuters = 35,
	railUpkeep = 100,
	railTicketRevenue = 20,
}, 4)
check(
	"crowded platforms emit #Rail warning and deficit emits #Budget warning",
	crowdedFeed[1].id == "rail_crowded"
		and crowdedFeed[1].mood == "warning"
		and crowdedFeed[1].tag == "#Rail"
		and crowdedFeed[2].id == "rail_deficit"
		and crowdedFeed[2].mood == "warning"
		and crowdedFeed[2].tag == "#Budget"
)

local rushFeed = Rules.generateFeed({
	population = 150,
	happiness = 72,
	powerServed = 100,
	waterServed = 100,
	sewageServed = 100,
	activeTrains = 2,
	rushHourActive = true,
	railTicketRevenue = 240,
}, 6)
local sawRush = false
local sawRev = false
for _, post in rushFeed do
	if post.id == "rush_hour_boom" then
		sawRush = true
	elseif post.id == "rail_revenue_boom" then
		sawRev = true
	end
end
check("rush hour and high rail fare revenue emit positive highlights", sawRush and sawRev)

print(string.format("CityPulseRules: %d checks passed", checks))
