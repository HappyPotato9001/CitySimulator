--!strict
--[[
	Phase 13 — staged mega-projects (sites that become real attractions/facilities).
]]

local MegaProjectConfig = {}

export type MegaKind =
	"Stadium"
	| "Landmark"
	| "ConventionCenter"
	| "UniversityCampus"
	| "CentralPark"

export type MegaDef = {
	kind: MegaKind,
	displayName: string,
	description: string,
	cost: number, -- total construction cost (charged at start)
	footprint: number, -- cells per side (1 = single cell)
	stages: number, -- ticks to complete
	-- What to spawn when finished
	completeAs: "Attraction" | "Civic",
	attractionKind: string?,
	civicKind: string?,
	color: Color3,
}

MegaProjectConfig.PROJECTS = {
	Stadium = {
		kind = "Stadium",
		displayName = "Stadium Complex",
		description = "Major sports venue. Requires road access; staged build.",
		cost = 55000,
		footprint = 2,
		stages = 8,
		completeAs = "Attraction",
		attractionKind = "Stadium",
		color = Color3.fromRGB(90, 120, 180),
	},
	Landmark = {
		kind = "Landmark",
		displayName = "City Landmark",
		description = "Iconic tower / monument. Boosts tourism when finished.",
		cost = 25000,
		footprint = 1,
		stages = 5,
		completeAs = "Attraction",
		attractionKind = "Landmark",
		color = Color3.fromRGB(200, 180, 90),
	},
	ConventionCenter = {
		kind = "ConventionCenter",
		displayName = "Convention Center",
		description = "Large exhibition halls for visitors and events.",
		cost = 40000,
		footprint = 2,
		stages = 7,
		completeAs = "Attraction",
		attractionKind = "ConventionCenter",
		color = Color3.fromRGB(120, 140, 160),
	},
	UniversityCampus = {
		kind = "UniversityCampus",
		displayName = "University Campus",
		description = "Higher education campus (civic). Staged construction.",
		cost = 40000,
		footprint = 2,
		stages = 8,
		completeAs = "Civic",
		civicKind = "University",
		color = Color3.fromRGB(80, 140, 100),
	},
	CentralPark = {
		kind = "CentralPark",
		displayName = "Central Park",
		description = "Large landscaped park. Improves recreation & land value.",
		cost = 12000,
		footprint = 2,
		stages = 4,
		completeAs = "Attraction",
		attractionKind = "CityPark",
		color = Color3.fromRGB(60, 140, 70),
	},
} :: { [string]: MegaDef }

MegaProjectConfig.ORDER = { "CentralPark", "Landmark", "ConventionCenter", "Stadium", "UniversityCampus" }

MegaProjectConfig.MAX_ACTIVE = 12
MegaProjectConfig.FOLDER = "MegaProjects"

return MegaProjectConfig
