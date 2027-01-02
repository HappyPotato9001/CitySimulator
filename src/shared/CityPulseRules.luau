--!strict
--[[
	Pure live citizen social feed rules ("CityPulse") inspired by city-builder chirpers.
	100% original handles and messages; zero Roblox APIs so Lune can test directly.
]]

local CityPulseRules = {}

export type PulseMood = "positive" | "neutral" | "warning"

export type PulsePost = {
	id: string,
	handle: string,
	tag: string,
	mood: PulseMood,
	text: string,
	infoViewId: string?,
}

local TAG_TO_INFO_VIEW: { [string]: string } = {
	["#Power"] = "Power",
	["#Water"] = "Water",
	["#Utilities"] = "Sewage",
	["#Traffic"] = "Traffic",
	["#Rail"] = "Traffic",
	["#FreeTransit"] = "Traffic",
	["#Clean"] = "Waste",
	["#CleanCity"] = "Waste",
	["#Taxes"] = "LandValue",
	["#Jobs"] = "Occupancy",
	["#Safety"] = "Crime",
	["#Growth"] = "Zoning",
	["#MayorAward"] = "Happiness",
	["#Budget"] = "LandValue",
	["#RushHour"] = "Traffic",
	["#Health"] = "Healthcare",
	["#Education"] = "Education",
	["#Tourism"] = "LandValue",
}

function CityPulseRules.infoViewForTag(tag: string): string?
	return TAG_TO_INFO_VIEW[tag]
end

export type PulseSnapshot = {
	population: number?,
	happiness: number?,
	money: number?,
	netIncome: number?,
	powerServed: number?,
	waterServed: number?,
	sewageServed: number?,
	congestion: number?,
	taxRes: number?,
	taxCom: number?,
	taxInd: number?,
	activeTrains: number?,
	isNight: boolean?,
	weatherId: string?,
	unemployment: number?,
	cleanliness: number?,
	seasonId: string?,
	temperatureC: number?,
	freeTransit: boolean?,
	unlockedDevCount: number?,
	devPointsAvailable: number?,
	activeEvent: string?,
	railTicketRevenue: number?,
	railUpkeep: number?,
	maxWaitingCommuters: number?,
	rushHourActive: boolean?,
	educationLevel: number?,
	healthcareQuality: number?,
	tourismArrivals: number?,
	hasFreightRail: boolean?,
}

local function finiteNum(n: number?, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function CityPulseRules.generateFeed(snap: PulseSnapshot, maxPosts: number?): { PulsePost }
	local pop = math.max(0, finiteNum(snap.population, 0))
	local happy = math.clamp(finiteNum(snap.happiness, 55), 0, 100)
	local money = finiteNum(snap.money, 10000)
	local net = finiteNum(snap.netIncome, 0)
	local pwr = math.clamp(finiteNum(snap.powerServed, 100), 0, 100)
	local wtr = math.clamp(finiteNum(snap.waterServed, 100), 0, 100)
	local swg = math.clamp(finiteNum(snap.sewageServed, 100), 0, 100)
	local cong = math.clamp(finiteNum(snap.congestion, 0), 0, 100)
	local taxR = finiteNum(snap.taxRes, 9)
	local taxC = finiteNum(snap.taxCom, 9)
	local taxI = finiteNum(snap.taxInd, 9)
	local avgTax = (taxR + taxC + taxI) / 3
	local trains = math.max(0, math.floor(finiteNum(snap.activeTrains, 0)))
	local clean = math.clamp(finiteNum(snap.cleanliness, 70), 0, 100)
	local unemp = math.max(0, finiteNum(snap.unemployment, 0))
	local isNight = snap.isNight == true
	local weather = if typeof(snap.weatherId) == "string" then snap.weatherId else "Clear"
	local seasonId = if typeof(snap.seasonId) == "string" then snap.seasonId else "Spring"
	local tempC = finiteNum(snap.temperatureC, 15)
	local freeTransit = snap.freeTransit == true
	local unlockedDevCount = math.max(0, math.floor(finiteNum(snap.unlockedDevCount, 0)))
	local devPointsAvailable = math.max(0, math.floor(finiteNum(snap.devPointsAvailable, 0)))
	local railTicketRev = math.max(0, finiteNum(snap.railTicketRevenue, 0))
	local railUpkeep = math.max(0, finiteNum(snap.railUpkeep, 0))
	local maxWaiting = math.max(0, math.floor(finiteNum(snap.maxWaitingCommuters, 0)))
	local rushHourActive = snap.rushHourActive == true
	local eduLevel = math.clamp(finiteNum(snap.educationLevel, 0), 0, 100)
	local healthQual = math.clamp(finiteNum(snap.healthcareQuality, 0), 0, 100)
	local tourArrivals = math.max(0, math.floor(finiteNum(snap.tourismArrivals, 0)))
	local hasFreight = snap.hasFreightRail == true

	local warnings: { PulsePost } = {}
	local highlights: { PulsePost } = {}
	local ambient: { PulsePost } = {}

	local function add(list: { PulsePost }, id: string, handle: string, tag: string, mood: PulseMood, text: string)
		table.insert(list, {
			id = id,
			handle = handle,
			tag = tag,
			mood = mood,
			text = text,
			infoViewId = CityPulseRules.infoViewForTag(tag),
		})
	end

	-- 1. Urgent warnings first
	if pop > 0 and pwr < 85 then
		add(
			warnings,
			"power_low",
			"@kenji_build",
			"#Power",
			"warning",
			"Lights keep flickering! Homes need more power plants or power lines."
		)
	end
	if pop > 0 and wtr < 85 then
		add(
			warnings,
			"water_low",
			"@hana_home",
			"#Water",
			"warning",
			"Tap pressure dropped across our block — check water towers and pipes!"
		)
	end
	if pop > 0 and swg < 85 then
		add(
			warnings,
			"sewage_low",
			"@civic_watch",
			"#Utilities",
			"warning",
			"Drainage lines are backing up — add a sewage outlet before growth stalls."
		)
	end
	if cong >= 60 then
		add(
			warnings,
			"traffic_jam",
			"@taxi_taro",
			"#Traffic",
			"warning",
			"Gridlock downtown! Upgrade busy roads or open an express rail bypass."
		)
	end
	if avgTax >= 12.5 then
		add(
			warnings,
			"high_taxes",
			"@shop_akari",
			"#Taxes",
			"warning",
			"Tax rates feel steep — cutting rates slightly will spark new move-ins."
		)
	end
	if (pop > 0 and (money < 2500 or net < -150)) or money < 500 then
		add(
			warnings,
			"budget_tight",
			"@city_treasury",
			"#Budget",
			"warning",
			"Treasury is running tight! Balance expenses or run express trains for fares."
		)
	end
	if pop >= 30 and unemp >= pop * 0.25 then
		add(
			warnings,
			"jobs_needed",
			"@work_sora",
			"#Jobs",
			"warning",
			"Residents are hunting for jobs — zone more Commercial or Industrial lots!"
		)
	end
	local activeEvent = if typeof(snap.activeEvent) == "string" and snap.activeEvent ~= ""
		then snap.activeEvent
		else nil
	local isPositiveEvent = activeEvent ~= nil
		and (
			string.find(activeEvent, "Festival", 1, true) ~= nil
			or string.find(activeEvent, "Fair", 1, true) ~= nil
			or string.find(activeEvent, "Boom", 1, true) ~= nil
		)
	if activeEvent and not isPositiveEvent then
		add(
			warnings,
			"live_event_warn",
			"@city_watch",
			"#CityAlert",
			"warning",
			string.format("%s is active — check utilities, transit, and civic services.", activeEvent)
		)
	end
	if maxWaiting >= 25 then
		add(
			warnings,
			"rail_crowded",
			"@platform_ops",
			"#Rail",
			"warning",
			string.format("Platforms are packed (%d waiting)! Add a train or run an express bypass.", maxWaiting)
		)
	end
	if railUpkeep > 0 and railTicketRev < railUpkeep * 0.5 then
		add(
			warnings,
			"rail_deficit",
			"@transit_audit",
			"#Budget",
			"warning",
			"Rail upkeep is outpacing fares — raise ticket prices or connect higher-demand stations."
		)
	end

	-- 2. Positive highlights
	if rushHourActive and trains > 0 then
		add(
			highlights,
			"rush_hour_boom",
			"@commuter_mio",
			"#Rail",
			"positive",
			"Rush hour is surging! Packed trains mean bonus fares across every active line."
		)
	end
	if railTicketRev >= 150 then
		add(
			highlights,
			"rail_revenue_boom",
			"@city_treasury",
			"#Rail",
			"positive",
			string.format(
				"Rail fare revenue hit $%d this cycle — transit is powering city growth!",
				math.floor(railTicketRev)
			)
		)
	end
	if activeEvent and isPositiveEvent then
		add(
			highlights,
			"live_event_pos",
			"@civic_pulse",
			"#CityEvent",
			"positive",
			string.format("%s is underway — citizens are out enjoying the city!", activeEvent)
		)
	end
	if trains >= 2 then
		add(
			highlights,
			"multi_rail",
			"@train_ren",
			"#Rail",
			"positive",
			string.format("%d active trains running smoothly across the network! Commuters love it.", trains)
		)
	elseif trains == 1 then
		add(
			highlights,
			"first_train",
			"@mei_commute",
			"#Rail",
			"positive",
			"Saw the express train pull into the station! Way faster than driving."
		)
	end
	if happy >= 70 and pop > 0 then
		add(
			highlights,
			"happy_city",
			"@yuki_park",
			"#Living",
			"positive",
			"Neighborhood vibe is amazing today — residents couldn't be happier!"
		)
	end
	if avgTax <= 7.5 then
		add(
			highlights,
			"low_taxes",
			"@founder_kaito",
			"#Growth",
			"positive",
			"Low city taxes are attracting startups and families from across the coast."
		)
	end
	if pop >= 100 then
		add(
			highlights,
			"booming_pop",
			"@skyline_cam",
			"#Skyline",
			"positive",
			string.format("Just hit %d residents! Our coastal skyline is really taking shape.", math.floor(pop))
		)
	end
	if clean >= 80 and pop > 0 then
		add(
			highlights,
			"clean_streets",
			"@green_aoi",
			"#Clean",
			"positive",
			"Streets are spotless and parks feel fresh along the waterfront."
		)
	end
	if freeTransit and pop > 0 then
		add(
			highlights,
			"free_transit",
			"@commuter_mio",
			"#FreeTransit",
			"positive",
			"Zero-fare buses and trains are a huge win for commuters today!"
		)
	end
	if unlockedDevCount >= 2 then
		add(
			highlights,
			"dev_tree",
			"@planner_ren",
			"#DevTree",
			"positive",
			string.format("Modern city upgrades (%d unlocked) are keeping infrastructure sharp!", unlockedDevCount)
		)
	end
	if eduLevel >= 75 and pop >= 50 then
		add(
			highlights,
			"edu_strong",
			"@campus_kiko",
			"#Education",
			"positive",
			string.format("Schools and universities pushed education to %d/100!", math.floor(eduLevel))
		)
	end
	if healthQual >= 75 and pop >= 50 then
		add(
			highlights,
			"health_strong",
			"@clinic_nami",
			"#Health",
			"positive",
			string.format("Top-rated healthcare (%d/100) is keeping residents thriving.", math.floor(healthQual))
		)
	end
	if tourArrivals >= 40 then
		add(
			highlights,
			"tourism_wave",
			"@harbor_tour",
			"#Tourism",
			"positive",
			string.format("%d visitors arrived to explore parks, landmarks, and local shops!", tourArrivals)
		)
	end
	if hasFreight and pop > 0 then
		add(
			highlights,
			"freight_boost",
			"@cargo_jin",
			"#Rail",
			"positive",
			"Freight trains are moving goods off local streets and boosting trade capacity."
		)
	end
	if net >= 400 and pop >= 40 then
		add(
			highlights,
			"budget_surplus",
			"@city_treasury",
			"#Budget",
			"positive",
			string.format("Strong treasury surplus (+$%d/day) ready for new avenues or express lines.", math.floor(net))
		)
	end
	if happy >= 85 and pop >= 60 then
		add(
			highlights,
			"mayor_award",
			"@civic_council",
			"#MayorAward",
			"positive",
			string.format(
				"Civic Recognition! Residents rate city life %d/100 across our growing neighborhoods.",
				math.floor(happy + 0.5)
			)
		)
	end

	-- 3. Ambient / onboarding posts
	if devPointsAvailable > 0 then
		add(
			highlights,
			"dev_points",
			"@planner_ren",
			"#DevTree",
			"positive",
			string.format(
				"You have %d unspent Development Point(s) — open City menu → Progression to unlock upgrades!",
				devPointsAvailable
			)
		)
	end
	if pop > 0 and pop < 60 and unemp == 0 and pwr >= 85 then
		add(
			ambient,
			"tip_commerce",
			"@mayor_desk",
			"#Tip",
			"neutral",
			"Tip: mix in Commercial and Industrial zones so residents have jobs and shops nearby."
		)
	end
	if pop == 0 then
		add(
			ambient,
			"welcome_city",
			"@mayor_desk",
			"#NewCity",
			"neutral",
			"Draw roads from the dock, zone Residential lots beside them, and connect power + water!"
		)
	end
	if isNight then
		add(
			ambient,
			"night_lights",
			"@night_lens",
			"#Night",
			"neutral",
			"Tower windows and train headlamps look unreal over the bay tonight."
		)
	elseif seasonId == "Winter" then
		add(
			ambient,
			"winter_chill",
			"@coat_yuna",
			"#Winter",
			"neutral",
			string.format("Crisp %.0f°C winter air — snowy rooftops look cozy over the bay!", tempC)
		)
	elseif seasonId == "Summer" then
		add(
			ambient,
			"summer_sun",
			"@coastal_walk",
			"#Summer",
			"neutral",
			string.format("Warm %.0f°C summer afternoon — tourists are packing the waterfront!", tempC)
		)
	elseif weather == "Rain" or weather == "Storm" then
		add(
			ambient,
			"rain_cab",
			"@driver_haru",
			"#Weather",
			"neutral",
			"Rain on the cab windshield! Great weather to ride the high-speed express."
		)
	elseif seasonId == "Autumn" then
		add(
			ambient,
			"autumn_leaves",
			"@maple_sato",
			"#Autumn",
			"neutral",
			string.format("Cool %.0f°C autumn breeze — golden leaves look great along the avenues.", tempC)
		)
	elseif seasonId == "Spring" and pop > 0 then
		add(
			ambient,
			"spring_bloom",
			"@bloom_nina",
			"#Spring",
			"neutral",
			string.format("Mild %.0f°C spring skies — street trees and parks are in full bloom!", tempC)
		)
	else
		add(
			ambient,
			"bay_view",
			"@coastal_walk",
			"#Explore",
			"neutral",
			"Press M anytime to walk your streets, visit buildings, or drive a train."
		)
	end

	local limit = math.max(1, math.floor(maxPosts or 4))
	local out: { PulsePost } = {}
	local function appendFrom(src: { PulsePost })
		for _, post in src do
			if #out >= limit then
				return
			end
			table.insert(out, post)
		end
	end
	appendFrom(warnings)
	appendFrom(highlights)
	appendFrom(ambient)
	return out
end

return CityPulseRules
