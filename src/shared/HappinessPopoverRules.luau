--!strict
--[[
	Pure Citizen Happiness & Wellbeing Popover rules.
	Computes mood tier, partitions positive/negative factors, and generates
	actionable advisor hints without Roblox APIs so Lune can test directly.
]]

local HappinessPopoverRules = {}

export type MoodTone = "success" | "accent" | "warning" | "danger"

export type MoodInfo = {
	label: string,
	tone: MoodTone,
	score: number,
}

export type FactorRow = {
	label: string,
	delta: number,
	formatted: string,
}

export type FactorBreakdown = {
	positives: { FactorRow },
	negatives: { FactorRow },
	netDelta: number,
}

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function HappinessPopoverRules.moodTier(happiness: number?): MoodInfo
	local score = math.clamp(math.floor(cleanNum(happiness, 55) + 0.5), 0, 100)
	if score >= 80 then
		return { label = "Ecstatic", tone = "success", score = score }
	elseif score >= 65 then
		return { label = "Happy", tone = "success", score = score }
	elseif score >= 48 then
		return { label = "Content", tone = "accent", score = score }
	elseif score >= 32 then
		return { label = "Uneasy", tone = "warning", score = score }
	end
	return { label = "Unhappy", tone = "danger", score = score }
end

function HappinessPopoverRules.partitionFactors(
	factors: { { label: string, delta: number } }?,
	maxPerSide: number?
): FactorBreakdown
	local positives: { FactorRow } = {}
	local negatives: { FactorRow } = {}
	local netDelta = 0
	local cap = math.max(1, math.floor(cleanNum(maxPerSide, 5)))

	if typeof(factors) == "table" then
		for _, entry in factors do
			if typeof(entry) == "table" and typeof(entry.label) == "string" then
				local delta = cleanNum(entry.delta, 0)
				if math.abs(delta) >= 0.25 then
					netDelta += delta
					local row: FactorRow = {
						label = entry.label,
						delta = delta,
						formatted = string.format("%+.1f", delta),
					}
					if delta > 0 then
						table.insert(positives, row)
					else
						table.insert(negatives, row)
					end
				end
			end
		end
	end

	local function byMagnitude(a: FactorRow, b: FactorRow): boolean
		local absA = math.abs(a.delta)
		local absB = math.abs(b.delta)
		if math.abs(absA - absB) > 1e-6 then
			return absA > absB
		end
		return a.label < b.label
	end

	table.sort(positives, byMagnitude)
	table.sort(negatives, byMagnitude)

	if #positives > cap then
		for i = #positives, cap + 1, -1 do
			table.remove(positives, i)
		end
	end
	if #negatives > cap then
		for i = #negatives, cap + 1, -1 do
			table.remove(negatives, i)
		end
	end

	return {
		positives = positives,
		negatives = negatives,
		netDelta = netDelta,
	}
end

local TIP_MATCHERS: { { pattern: string, tip: string } } = {
	{ pattern = "tax", tip = "Lower tax rates in Economy to boost household disposable income and mood." },
	{
		pattern = "power",
		tip = "Build more power plants or connect substations and power lines to blacked-out blocks.",
	},
	{
		pattern = "electric",
		tip = "Build more power plants or connect substations and power lines to blacked-out blocks.",
	},
	{ pattern = "water", tip = "Add water towers or pumps and extend water pipes to unserved neighborhoods." },
	{ pattern = "sewage", tip = "Add sewage treatment facilities and extend sewage pipes to relieve backups." },
	{ pattern = "traffic", tip = "Upgrade busy corridors, add avenues, or expand bus and rail transit lines." },
	{ pattern = "congest", tip = "Upgrade busy corridors, add avenues, or expand bus and rail transit lines." },
	{ pattern = "pollut", tip = "Separate industrial zones from homes and plant trees or parks to clear air." },
	{ pattern = "crime", tip = "Place police stations to expand safety coverage across high-density blocks." },
	{ pattern = "police", tip = "Place police stations to expand safety coverage across high-density blocks." },
	{ pattern = "fire", tip = "Add fire stations within range of neighborhoods and factories to protect wellbeing." },
	{ pattern = "health", tip = "Build clinics or hospitals to improve healthcare access and life satisfaction." },
	{ pattern = "clinic", tip = "Build clinics or hospitals to improve healthcare access and life satisfaction." },
	{ pattern = "hospital", tip = "Build clinics or hospitals to improve healthcare access and life satisfaction." },
	{ pattern = "educat", tip = "Construct elementary schools or high schools to raise education and future wages." },
	{ pattern = "school", tip = "Construct elementary schools or high schools to raise education and future wages." },
	{ pattern = "waste", tip = "Expand waste collection facilities to keep streets clean and sanitary." },
	{ pattern = "garbage", tip = "Expand waste collection facilities to keep streets clean and sanitary." },
	{ pattern = "unemploy", tip = "Zone commercial shops or industrial workplaces near homes to cut unemployment." },
	{ pattern = "job", tip = "Zone commercial shops or industrial workplaces near homes to balance jobs." },
	{ pattern = "park", tip = "Add parks and plazas near homes to increase recreation and land value." },
	{ pattern = "recreation", tip = "Add parks and plazas near homes to increase recreation and land value." },
	{ pattern = "clean", tip = "Expand waste depots or recycling centers to keep streets clean." },
	{ pattern = "environment", tip = "Improve waste collection and police coverage to boost neighborhood quality." },
	{ pattern = "housing", tip = "Zone more residential neighborhoods or apartments to relieve tight housing." },
	{ pattern = "funding", tip = "Raise service funding sliders in Economy to keep civic facilities staffed." },
	{ pattern = "abandon", tip = "Clear abandoned buildings or restore utilities and road links so lots recover." },
	{ pattern = "road", tip = "Connect isolated lots to streets and upgrade bottlenecks for smoother access." },
}

function HappinessPopoverRules.advisorTip(happiness: number?, negatives: { FactorRow }?, reasons: { string }?): string
	if typeof(negatives) == "table" and negatives[1] then
		local top = negatives[1]
		local lower = string.lower(top.label)
		for _, matcher in TIP_MATCHERS do
			if string.find(lower, matcher.pattern, 1, true) then
				return matcher.tip
			end
		end
		return string.format("Address '%s' to lift citizen wellbeing.", top.label)
	end

	local score = cleanNum(happiness, 55)
	if score >= 75 then
		return "Citizens are thriving — keep utilities, transit, and taxes balanced as you grow."
	end

	if typeof(reasons) == "table" then
		for _, reason in reasons do
			if typeof(reason) == "string" and #reason > 0 then
				return reason
			end
		end
	end

	return "Add parks, civic services, and reliable utilities to raise happiness."
end

return table.freeze(HappinessPopoverRules)
