--!strict
--[[
	Phase 15 — centralized UI icon catalog.
	Uses crisp ASCII 1-2 character monograms by default so Gotham never renders missing-glyph boxes.
	Optional imageId fields are left empty; never invent rbxassetids.
]]

local IconConfig = {}

export type IconDef = {
	glyph: string,
	label: string?,
	imageId: string?, -- e.g. "rbxassetid://123" — leave nil until verified
	tint: Color3?,
}

local function icon(glyph: string, label: string?, tint: Color3?): IconDef
	return {
		glyph = glyph,
		label = label,
		imageId = nil,
		tint = tint,
	}
end

----------------------------------------------------------------------
-- Construction categories (color-coded city-builder categories)
----------------------------------------------------------------------
IconConfig.Categories = {
	Select = icon("IN", "Inspect", Color3.fromRGB(165, 182, 205)),
	Roads = icon("RD", "Roads", Color3.fromRGB(128, 168, 224)),
	Zoning = icon("ZN", "Zoning", Color3.fromRGB(72, 190, 120)),
	Buildings = icon("BL", "Landmarks", Color3.fromRGB(152, 132, 224)),
	Electricity = icon("PW", "Power", Color3.fromRGB(235, 190, 62)),
	Water = icon("WT", "Water", Color3.fromRGB(68, 178, 232)),
	Services = icon("SV", "Services", Color3.fromRGB(82, 195, 145)),
	Transit = icon("TR", "Transit", Color3.fromRGB(92, 162, 240)),
	Landscaping = icon("LS", "Parks", Color3.fromRGB(86, 175, 92)),
	Districts = icon("DS", "Districts", Color3.fromRGB(190, 142, 225)),
	Demolish = icon("DM", "Bulldoze", Color3.fromRGB(224, 82, 82)),
	Terrain = icon("TE", "Terrain", Color3.fromRGB(182, 146, 98)),
	Views = icon("VW", "Views", Color3.fromRGB(88, 185, 228)),
}

----------------------------------------------------------------------
-- Management / HUD chrome
----------------------------------------------------------------------
IconConfig.Hud = {
	Money = icon("$", "Treasury"),
	Income = icon("+", "Income"),
	Expense = icon("-", "Expense"),
	Net = icon("~", "Net"),
	Population = icon("POP", "Population"),
	Happiness = icon("HAP", "Happiness"),
	Day = icon("DAY", "Day"),
	Weather = icon("WTH", "Weather"),
	SpeedPause = icon("||", "Pause"),
	Speed1 = icon("1x", "Normal"),
	Speed2 = icon("2x", "Fast"),
	Speed3 = icon("3x", "Faster"),
	Budget = icon("B", "Budget"),
	Economy = icon("E", "Economy"),
	Stats = icon("ST", "City"),
	Charts = icon("GR", "Charts"),
	Infra = icon("IN", "Infra"),
	Traffic = icon("TR", "Traffic"),
	Goals = icon("XP", "Goals"),
	Alerts = icon("!", "Alerts"),
	Settings = icon("CF", "Settings"),
	Help = icon("?", "Help"),
	Close = icon("X", "Close"),
	Cancel = icon("<", "Cancel"),
}

----------------------------------------------------------------------
-- Tool glyphs (fallback when no image)
----------------------------------------------------------------------
IconConfig.Tools = {
	None = icon("IN", "Inspect"),
	Road = icon("RD", "Road"),
	ZoneResidential = icon("R", "Residential", Color3.fromRGB(64, 168, 96)),
	ZoneCommercial = icon("C", "Commercial", Color3.fromRGB(64, 120, 210)),
	ZoneIndustrial = icon("I", "Industrial", Color3.fromRGB(210, 168, 56)),
	Bulldozer = icon("DM", "Demolish", Color3.fromRGB(210, 72, 72)),
	PowerLine = icon("PW", "Power line"),
	WaterPipe = icon("W", "Water pipe"),
	SewagePipe = icon("S", "Sewage pipe"),
	BusStop = icon("BS", "Bus stop"),
	BusRoute = icon("BR", "Bus route"),
	FireStation = icon("F", "Fire"),
	PoliceStation = icon("P", "Police"),
	Clinic = icon("+", "Clinic"),
	Hospital = icon("H", "Hospital"),
	PlantTree = icon("LS", "Tree"),
	TerrainRaise = icon("UP", "Raise"),
	TerrainLower = icon("DN", "Lower"),
	TerrainFlatten = icon("FL", "Flatten"),
	TerrainSmooth = icon("SM", "Smooth"),
}

function IconConfig.getCategory(id: string): IconDef
	return IconConfig.Categories[id] or icon("..", id)
end

function IconConfig.getHud(id: string): IconDef
	return IconConfig.Hud[id] or icon("..", id)
end

function IconConfig.getTool(id: string): IconDef
	return IconConfig.Tools[id] or icon("..", id)
end

--- Valid Roblox image content string, or nil to use glyph fallback.
function IconConfig.resolveImage(def: IconDef): string?
	if typeof(def.imageId) == "string" and def.imageId ~= "" and string.find(def.imageId, "rbxasset") == 1 then
		return def.imageId
	end
	return nil
end

return IconConfig
