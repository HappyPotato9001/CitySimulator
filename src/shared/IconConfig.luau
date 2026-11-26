--!strict
--[[
	Phase 15 — centralized UI icon catalog.
	Uses short glyphs / letter marks by default.
	Optional imageId fields are left empty; never invent rbxassetids.
	When imageId is set to a verified Roblox asset, Components will prefer it.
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
-- Construction categories
----------------------------------------------------------------------
IconConfig.Categories = {
	Select = icon("◇", "Select"),
	Roads = icon("═", "Roads"),
	Zoning = icon("▦", "Zoning"),
	Buildings = icon("⌂", "Buildings"),
	Electricity = icon("⚡", "Power"),
	Water = icon("💧", "Water"),
	Services = icon("+", "Services"),
	Transit = icon("⇄", "Transit"),
	Landscaping = icon("♣", "Landscape"),
	Districts = icon("▣", "Districts"),
	Demolish = icon("✕", "Demolish", Color3.fromRGB(210, 72, 72)),
	Terrain = icon("⛰", "Terrain"),
	Views = icon("◎", "Views"),
}

----------------------------------------------------------------------
-- Management / HUD chrome
----------------------------------------------------------------------
IconConfig.Hud = {
	Money = icon("$", "Treasury"),
	Income = icon("↑", "Income"),
	Expense = icon("↓", "Expense"),
	Net = icon("±", "Net"),
	Population = icon("☺", "Population"),
	Happiness = icon("♥", "Happiness"),
	Day = icon("☀", "Day"),
	Weather = icon("☁", "Weather"),
	SpeedPause = icon("❚❚", "Pause"),
	Speed1 = icon("▶", "Normal"),
	Speed2 = icon("▶▶", "Fast"),
	Speed3 = icon("▶▶▶", "Faster"),
	Budget = icon("B", "Budget"),
	Economy = icon("E", "Economy"),
	Stats = icon("Σ", "City"),
	Charts = icon("📈", "Charts"),
	Infra = icon("I", "Infra"),
	Traffic = icon("T", "Traffic"),
	Goals = icon("★", "Goals"),
	Alerts = icon("!", "Alerts"),
	Settings = icon("⚙", "Settings"),
	Help = icon("?", "Help"),
	Close = icon("✕", "Close"),
	Cancel = icon("↩", "Cancel"),
}

----------------------------------------------------------------------
-- Tool glyphs (fallback when no image)
----------------------------------------------------------------------
IconConfig.Tools = {
	None = icon("◇", "Inspect"),
	Road = icon("═", "Road"),
	ZoneResidential = icon("R", "Residential", Color3.fromRGB(64, 168, 96)),
	ZoneCommercial = icon("C", "Commercial", Color3.fromRGB(64, 120, 210)),
	ZoneIndustrial = icon("I", "Industrial", Color3.fromRGB(210, 168, 56)),
	Bulldozer = icon("✕", "Demolish", Color3.fromRGB(210, 72, 72)),
	PowerLine = icon("⚡", "Power line"),
	WaterPipe = icon("W", "Water pipe"),
	SewagePipe = icon("S", "Sewage pipe"),
	BusStop = icon("🚏", "Bus stop"),
	BusRoute = icon("⇄", "Bus route"),
	FireStation = icon("F", "Fire"),
	PoliceStation = icon("P", "Police"),
	Clinic = icon("+", "Clinic"),
	Hospital = icon("H", "Hospital"),
	PlantTree = icon("♣", "Tree"),
	TerrainRaise = icon("▲", "Raise"),
	TerrainLower = icon("▼", "Lower"),
	TerrainFlatten = icon("▬", "Flatten"),
	TerrainSmooth = icon("~", "Smooth"),
}

function IconConfig.getCategory(id: string): IconDef
	return IconConfig.Categories[id] or icon("·", id)
end

function IconConfig.getHud(id: string): IconDef
	return IconConfig.Hud[id] or icon("·", id)
end

function IconConfig.getTool(id: string): IconDef
	return IconConfig.Tools[id] or icon("·", id)
end

--- Valid Roblox image content string, or nil to use glyph fallback.
function IconConfig.resolveImage(def: IconDef): string?
	if typeof(def.imageId) == "string" and def.imageId ~= "" and string.find(def.imageId, "rbxasset") == 1 then
		return def.imageId
	end
	return nil
end

return IconConfig
