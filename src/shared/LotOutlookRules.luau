--!strict
-- Count vacant lots after construction, including lots skipped by the per-tick growth cap.
local LotOutlookRules = {}

type ZoneType = "Residential" | "Commercial" | "Industrial"
type Lot = { x: number, z: number, zoneType: ZoneType, buildingId: string? }

local function emptyGroup()
	return { ready = 0, needsRoad = 0, lowDemand = 0, blockedX = nil :: number?, blockedZ = nil :: number? }
end

function LotOutlookRules.summarize(
	zones: { [string]: Lot },
	demand: { residential: number, commercial: number, industrial: number },
	minimumDemand: number,
	hasFrontage: (string, number, number) -> boolean
)
	local outlook: { [ZoneType]: typeof(emptyGroup()) } = {
		Residential = emptyGroup(),
		Commercial = emptyGroup(),
		Industrial = emptyGroup(),
	}
	local scores: { [ZoneType]: number } = {
		Residential = demand.residential,
		Commercial = demand.commercial,
		Industrial = demand.industrial,
	}
	local total, residential = 0, 0
	for key, lot in zones do
		total += 1
		if lot.zoneType == "Residential" then
			residential += 1
		end
		if lot.buildingId then
			continue
		end

		local group = outlook[lot.zoneType]
		-- Match BuildingService's growth checks. A low-demand lot can also lack a street.
		if not hasFrontage(key, lot.x, lot.z) then
			group.needsRoad += 1
			-- Keep the camera target stable across unordered registry traversals.
			local x, z = group.blockedX, group.blockedZ
			if x == nil or z == nil or lot.x < x or (lot.x == x and lot.z < z) then
				group.blockedX, group.blockedZ = lot.x, lot.z
			end
		elseif scores[lot.zoneType] < minimumDemand then
			group.lowDemand += 1
		else
			group.ready += 1
		end
	end
	return total, residential, outlook
end

-- Prioritize hard level-up requirements, then service penalties.
function LotOutlookRules.growthFactors(
	building: any,
	state: any,
	coverage: any,
	thresholds: any,
	levelLimit: number?
): ({ string }, { string })
	local positive, negative = {}, {}
	local function add(good: boolean, label: string)
		local list = if good then positive else negative
		if #list < 2 then
			table.insert(list, label)
		end
	end
	if not building.operational then
		add(false, building.status)
	end
	local maxLevel = if thresholds and typeof(thresholds.BUILDING_MAX_LEVEL) == "number"
		then thresholds.BUILDING_MAX_LEVEL
		else 5
	if
		typeof(levelLimit) == "number"
		and levelLimit < maxLevel
		and typeof(building.level) == "number"
		and building.level >= levelLimit
	then
		add(false, string.format("Capped at Lv %d by lot density", levelLimit))
	end
	local function compare(label: string, score: number?, threshold: number)
		if score then
			add(score >= threshold, string.format("%s %d / %d", label, math.floor(score), threshold))
		end
	end
	local demand = state and state.demand
	compare("Demand", demand and demand[string.lower(building.zoneType)], thresholds.UPGRADE_MIN_DEMAND)
	compare("Happiness", state and state.happiness, thresholds.UPGRADE_MIN_HAPPINESS)
	compare("Land value", building.landValue, thresholds.UPGRADE_MIN_LAND_VALUE)
	if coverage and building.zoneType == "Residential" then
		add(coverage.healthcare == true, if coverage.healthcare then "Healthcare nearby" else "Needs healthcare")
		local safety = coverage.fire or coverage.police
		add(safety == true, if safety then "Safety coverage" else "Needs fire or police")
		add(coverage.education == true, if coverage.education then "School nearby" else "Needs a school")
	elseif state and state.services then
		compare("Education", state.services.educationLevel, if building.zoneType == "Commercial" then 35 else 30)
		if coverage and building.zoneType == "Commercial" and not coverage.police then
			add(false, "Needs police")
		end
	end
	if state and state.services then
		compare("Cleanliness", state.services.cleanliness, 40)
	end
	return positive, negative
end

return LotOutlookRules
