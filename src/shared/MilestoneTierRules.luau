--!strict
--[[
	Pure 5-tier City Milestone & Unlock Gating rules.
	Zero Roblox APIs so Lune can test directly.
]]

local MilestoneTierRules = {}

export type TierDef = {
	tier: number,
	id: string,
	title: string,
	minPopulation: number,
	minHappiness: number,
	minRidership: number,
	allowActiveTransitBypass: boolean?,
	grantMoney: number,
	devPoints: number,
	unlocksSummary: string,
}

export type TierInput = {
	population: number?,
	happiness: number?,
	totalRidership: number?,
	hasActiveTransit: boolean?,
}

MilestoneTierRules.TIERS = {
	{
		tier = 1,
		id = "starter_settlement",
		title = "Starter Settlement",
		minPopulation = 0,
		minHappiness = 0,
		minRidership = 0,
		grantMoney = 0,
		devPoints = 0,
		unlocksSummary = "Local, Standard, One-Way & Pedestrian roads; Small Halt; E235 & Subway",
	},
	{
		tier = 2,
		id = "small_town",
		title = "Small Town",
		minPopulation = 60,
		minHappiness = 50,
		minRidership = 25,
		allowActiveTransitBypass = true,
		grantMoney = 6_000,
		devPoints = 2,
		unlocksSummary = "Avenue & Bus Lanes; Through Station; E233/E231 & Freight Loco; Park & High School",
	},
	{
		tier = 3,
		id = "commuter_hub",
		title = "Commuter Hub",
		minPopulation = 180,
		minHappiness = 55,
		minRidership = 150,
		grantMoney = 15_000,
		devPoints = 3,
		unlocksSummary = "Arterial & Elevated Roads; Rail Depot & Elevated Track; E259 Express; Hospital & Museum",
	},
	{
		tier = 4,
		id = "major_city",
		title = "Major City",
		minPopulation = 400,
		minHappiness = 60,
		minRidership = 500,
		grantMoney = 35_000,
		devPoints = 4,
		unlocksSummary = "Highway; Rail Terminal; Shinkansen N700S; University & Luxury Hotel",
	},
	{
		tier = 5,
		id = "metropolis",
		title = "Metropolis",
		minPopulation = 800,
		minHappiness = 65,
		minRidership = 1_500,
		grantMoney = 75_000,
		devPoints = 6,
		unlocksSummary = "8-Car Shinkansen Consists (+25% Express fares); Mega Projects, Stadium & Landmark",
	},
} :: { TierDef }

local ROAD_TIERS: { [string]: number } = {
	Local = 1,
	Standard = 1,
	OneWay = 1,
	Pedestrian = 1,
	Avenue = 2,
	BusLane = 2,
	Arterial = 3,
	Elevated = 3,
	Highway = 4,
}

local STATION_TIERS: { [string]: number } = {
	SmallHalt = 1,
	RailStation = 1,
	Station = 2,
	ThroughStation = 2,
	RailThroughStation = 2,
	Depot = 3,
	RailDepot = 3,
	ElevatedTrack = 3,
	Terminal = 4,
	RailTerminal = 4,
}

local SERVICE_TIERS: { [string]: number } = {
	Clinic = 1,
	FireStation = 1,
	PoliceStation = 1,
	ElementarySchool = 1,
	WasteDepot = 1,
	SmallPowerPlant = 1,
	WaterTower = 1,
	WaterPump = 1,
	SewageOutlet = 1,
	Substation = 1,
	RecyclingCenter = 2,
	HighSchool = 2,
	Hospital = 3,
	RegionalGate = 3,
	University = 4,
	LargePowerPlant = 4,
	SewagePlant = 4,
	WastePlant = 4,
}

local ATTRACTION_TIERS: { [string]: number } = {
	CityPark = 2,
	SmallHotel = 2,
	Museum = 3,
	StandardHotel = 3,
	ConventionCenter = 4,
	LuxuryHotel = 4,
	Stadium = 5,
	Landmark = 5,
}

local function cleanNum(n: number?): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return 0
	end
	return math.max(0, n)
end

function MilestoneTierRules.getTier(tier: number): TierDef
	local idx = math.clamp(math.floor(cleanNum(tier)), 1, #MilestoneTierRules.TIERS)
	return MilestoneTierRules.TIERS[idx] or MilestoneTierRules.TIERS[1]
end

function MilestoneTierRules.requiredTierForRoad(roadType: string?): number
	if typeof(roadType) ~= "string" then
		return 1
	end
	return ROAD_TIERS[roadType] or 1
end

function MilestoneTierRules.requiredTierForStation(kind: string?): number
	if typeof(kind) ~= "string" then
		return 1
	end
	return STATION_TIERS[kind] or 1
end

function MilestoneTierRules.requiredTierForService(kind: string?): number
	if typeof(kind) ~= "string" then
		return 1
	end
	return SERVICE_TIERS[kind] or 1
end

function MilestoneTierRules.requiredTierForAttraction(kind: string?): number
	if typeof(kind) ~= "string" then
		return 1
	end
	return ATTRACTION_TIERS[kind] or 1
end

function MilestoneTierRules.requiredTierForTrain(modelId: string?, trainType: string?): number
	local id = if typeof(modelId) == "string" then modelId else ""
	local tt = if typeof(trainType) == "string" then trainType else ""
	if string.find(id, "N700", 1, true) ~= nil or string.find(id, "Shinkansen", 1, true) ~= nil or tt == "Express" then
		if id == "E259_Narita" or string.find(id, "E259", 1, true) ~= nil then
			return 3
		end
		return 4
	end
	if string.find(id, "E259", 1, true) ~= nil or string.find(id, "Limited", 1, true) ~= nil then
		return 3
	end
	if
		tt == "Freight"
		or id == "Freight"
		or string.find(id, "E233", 1, true) ~= nil
		or string.find(id, "E231", 1, true) ~= nil
	then
		return 2
	end
	return 1
end

function MilestoneTierRules.maxCoupledCarsForTier(
	currentTier: number,
	gatingEnabled: boolean,
	sandboxMode: boolean
): number
	if not gatingEnabled or sandboxMode or currentTier >= 5 then
		return 8
	end
	return 4
end

function MilestoneTierRules.meetsTier(def: TierDef, input: TierInput): boolean
	local pop = cleanNum(input.population)
	local happy = cleanNum(input.happiness)
	local riders = cleanNum(input.totalRidership)
	if pop < def.minPopulation then
		return false
	end
	if happy < def.minHappiness then
		return false
	end
	if riders < def.minRidership then
		if def.allowActiveTransitBypass and input.hasActiveTransit == true then
			return true
		end
		return false
	end
	return true
end

function MilestoneTierRules.evaluateHighestTier(input: TierInput): number
	local best = 1
	for _, def in MilestoneTierRules.TIERS do
		if MilestoneTierRules.meetsTier(def, input) then
			best = def.tier
		else
			break
		end
	end
	return best
end

function MilestoneTierRules.syncRetroactiveTier(savedTier: number?, input: TierInput): number
	local stored = math.clamp(math.floor(cleanNum(savedTier)), 1, #MilestoneTierRules.TIERS)
	local earned = MilestoneTierRules.evaluateHighestTier(input)
	return math.max(stored, earned)
end

function MilestoneTierRules.isUnlocked(
	requiredTier: number,
	currentTier: number,
	gatingEnabled: boolean,
	sandboxMode: boolean
): (boolean, string?)
	if not gatingEnabled or sandboxMode then
		return true, nil
	end
	local req = math.clamp(math.floor(cleanNum(requiredTier)), 1, #MilestoneTierRules.TIERS)
	local cur = math.clamp(math.floor(cleanNum(currentTier)), 1, #MilestoneTierRules.TIERS)
	if cur >= req then
		return true, nil
	end
	local def = MilestoneTierRules.getTier(req)
	return false, string.format("Unlocks at Tier %d (%s) — or enable Sandbox Mode", def.tier, def.title)
end

function MilestoneTierRules.nextTierDef(currentTier: number): TierDef?
	local cur = math.clamp(math.floor(cleanNum(currentTier)), 1, #MilestoneTierRules.TIERS)
	return MilestoneTierRules.TIERS[cur + 1]
end

export type TierProgress = {
	nextTier: TierDef?,
	pop01: number,
	happy01: number,
	riders01: number,
	overall01: number,
}

function MilestoneTierRules.progressToNextTier(currentTier: number, input: TierInput): TierProgress
	local nextDef = MilestoneTierRules.nextTierDef(currentTier)
	if not nextDef then
		return {
			nextTier = nil,
			pop01 = 1,
			happy01 = 1,
			riders01 = 1,
			overall01 = 1,
		}
	end
	local pop = cleanNum(input.population)
	local happy = cleanNum(input.happiness)
	local riders = cleanNum(input.totalRidership)
	local pop01 = if nextDef.minPopulation <= 0 then 1 else math.clamp(pop / nextDef.minPopulation, 0, 1)
	local happy01 = if nextDef.minHappiness <= 0 then 1 else math.clamp(happy / nextDef.minHappiness, 0, 1)
	local riders01 = if nextDef.minRidership <= 0
		then 1
		elseif nextDef.allowActiveTransitBypass and input.hasActiveTransit == true then 1
		else math.clamp(riders / nextDef.minRidership, 0, 1)
	return {
		nextTier = nextDef,
		pop01 = pop01,
		happy01 = happy01,
		riders01 = riders01,
		overall01 = (pop01 + happy01 + riders01) / 3,
	}
end

return table.freeze(MilestoneTierRules)
