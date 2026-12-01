--!strict
-- Permanent seed buckets. Never index these using the length of a palette.
local FacadeStyle = {}
FacadeStyle.BUCKET_COUNT = 6

local zoneOffset: { [string]: number } = { Residential = 0, Commercial = 2, Industrial = 4 }
table.freeze(zoneOffset)

export type VariantSpec = {
	bucket: number,
	zone: string,
	level: number,
	districtTheme: string,
	lod: number,
	partBudget: number,
	includeOrnamentalDetails: boolean,
	maxWindowFaces: number,
	maxWindowRows: number,
	maxWindowCols: number,
	windowToneShift: number,
}

-- Single-cell 1x1 Part budgets by [level][lod] (1=Low, 2=Medium, 3=High).
FacadeStyle.BUDGETS = {
	[1] = { 12, 18, 18 },
	[2] = { 14, 24, 24 },
	[3] = { 20, 46, 46 },
	[4] = { 28, 78, 78 },
	[5] = { 34, 118, 118 },
}

function FacadeStyle.select(seed: number, zone: string, level: number): number
	return (math.floor(seed) + (zoneOffset[zone] or 0) + level - 1) % FacadeStyle.BUCKET_COUNT + 1
end

function FacadeStyle.partBudget(level: number, lod: number?): number
	local lvl = math.clamp(math.floor(level), 1, 5)
	local tier = math.clamp(math.floor(lod or 2), 1, 3)
	return FacadeStyle.BUDGETS[lvl][tier]
end

function FacadeStyle.describe(
	enabled: boolean,
	seed: number,
	zone: string,
	level: number,
	districtTheme: string?,
	lod: number?
): VariantSpec?
	if not enabled then
		return nil
	end
	local lvl = math.clamp(math.floor(level), 1, 5)
	local tier = math.clamp(math.floor(lod or 2), 1, 3)
	local bucket = FacadeStyle.select(seed, zone, lvl)
	local theme = districtTheme or "Traditional"
	local lowLod = tier <= 1
	return {
		bucket = bucket,
		zone = zone,
		level = lvl,
		districtTheme = theme,
		lod = tier,
		partBudget = FacadeStyle.partBudget(lvl, tier),
		includeOrnamentalDetails = not lowLod,
		maxWindowFaces = if lowLod then 1 elseif lvl <= 2 then 2 else 4,
		maxWindowRows = if lowLod then math.min(2, lvl) elseif theme == "Downtown" or theme == "Modern" then 8 else 6,
		maxWindowCols = if lowLod then 1 elseif lvl >= 3 then 4 else 1,
		windowToneShift = ((bucket - 1) % 3) * 0.06,
	}
end

return table.freeze(FacadeStyle)
