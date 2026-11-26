--!strict
--[[
	Phase 9 — advanced economy, resources, trade, tourism, specialization.
	Balanced for small cities; all rates are per simulation tick unless noted.
]]

local EconomyConfig = {}

----------------------------------------------------------------------
-- Simulation cadence
----------------------------------------------------------------------
EconomyConfig.INDICATOR_SMOOTHING = 0.35
EconomyConfig.SUPPLY_TICK_INTERVAL = 1 -- every N city sim ticks (1 = every tick)
EconomyConfig.MAX_RESOURCE_STOCK = 50_000
EconomyConfig.MAX_TRADE_PER_TICK = 800
EconomyConfig.MAX_TOURISTS_AGGREGATE = 5_000

----------------------------------------------------------------------
-- Resources (aggregate city stocks — not per-building inventory)
----------------------------------------------------------------------
export type ResourceId = "Raw" | "Materials" | "Goods" | "Food" | "Consumer"

EconomyConfig.RESOURCES = {
	Raw = {
		id = "Raw",
		displayName = "Raw Materials",
		basePrice = 1.2,
		importMult = 1.35,
		exportMult = 0.75,
		color = Color3.fromRGB(140, 110, 70),
	},
	Materials = {
		id = "Materials",
		displayName = "Construction Materials",
		basePrice = 1.8,
		importMult = 1.4,
		exportMult = 0.8,
		color = Color3.fromRGB(120, 120, 130),
	},
	Goods = {
		id = "Goods",
		displayName = "Manufactured Goods",
		basePrice = 2.4,
		importMult = 1.45,
		exportMult = 0.85,
		color = Color3.fromRGB(70, 110, 160),
	},
	Food = {
		id = "Food",
		displayName = "Agricultural Products",
		basePrice = 1.0,
		importMult = 1.3,
		exportMult = 0.7,
		color = Color3.fromRGB(90, 150, 70),
	},
	Consumer = {
		id = "Consumer",
		displayName = "Consumer Products",
		basePrice = 2.0,
		importMult = 1.5,
		exportMult = 0.9,
		color = Color3.fromRGB(180, 90, 140),
	},
} :: {
	[string]: {
		id: string,
		displayName: string,
		basePrice: number,
		importMult: number,
		exportMult: number,
		color: Color3,
	},
}

EconomyConfig.RESOURCE_ORDER = { "Raw", "Materials", "Food", "Goods", "Consumer" }

-- Industrial production per filled industrial job per tick (before activity multiplier)
EconomyConfig.INDUSTRIAL_OUTPUT = {
	{ resource = "Raw", rate = 0.35 },
	{ resource = "Materials", rate = 0.22, input = "Raw", inputPer = 0.15 },
	{ resource = "Goods", rate = 0.18, input = "Materials", inputPer = 0.12 },
	{ resource = "Food", rate = 0.28 },
	{ resource = "Consumer", rate = 0.15, input = "Goods", inputPer = 0.1 },
}

-- Commercial consumption per filled commercial job
EconomyConfig.COMMERCIAL_CONSUME = {
	{ resource = "Consumer", rate = 0.22 },
	{ resource = "Food", rate = 0.18 },
	{ resource = "Goods", rate = 0.08 },
}

-- Shortage impact on commercial tax / demand (0–1 severity when stock=0)
EconomyConfig.SHORTAGE_TAX_PENALTY = 0.35
EconomyConfig.SHORTAGE_DEMAND_PENALTY = 12 -- demand points

----------------------------------------------------------------------
-- Regional trade / connections
----------------------------------------------------------------------
EconomyConfig.CONNECTION_COST = 12_000
EconomyConfig.CONNECTION_MAINTENANCE = 8
EconomyConfig.CONNECTION_CAPACITY_BASE = 400 -- resource units per tick
EconomyConfig.HIGHWAY_CAPACITY_BONUS = 150
EconomyConfig.AUTO_EDGE_CONNECTION = true -- detect highway/elevated near map edge
EconomyConfig.EDGE_SCAN_DEPTH = 3
EconomyConfig.TRADE_FEE = 0.08 -- fraction of transaction value
EconomyConfig.AUTO_IMPORT_THRESHOLD = 40 -- import when stock below this
EconomyConfig.AUTO_EXPORT_THRESHOLD = 200 -- export surplus above this
EconomyConfig.DEFAULT_AUTO_TRADE = true

----------------------------------------------------------------------
-- Tourism & attractions (ploppable)
----------------------------------------------------------------------
export type AttractionKind =
	"CityPark"
	| "Museum"
	| "Landmark"
	| "Stadium"
	| "ConventionCenter"
	| "SmallHotel"
	| "StandardHotel"
	| "LuxuryHotel"

EconomyConfig.ATTRACTIONS = {
	CityPark = {
		kind = "CityPark",
		displayName = "City Park",
		cost = 4_500,
		maintenance = 6,
		attractiveness = 18,
		visitorCapacity = 80,
		isHotel = false,
		rooms = 0,
		color = Color3.fromRGB(70, 150, 80),
		size = Vector3.new(6, 1.2, 6),
	},
	Museum = {
		kind = "Museum",
		displayName = "Museum",
		cost = 18_000,
		maintenance = 22,
		attractiveness = 35,
		visitorCapacity = 120,
		isHotel = false,
		rooms = 0,
		color = Color3.fromRGB(180, 170, 140),
		size = Vector3.new(7, 5, 7),
	},
	Landmark = {
		kind = "Landmark",
		displayName = "Landmark",
		cost = 25_000,
		maintenance = 18,
		attractiveness = 45,
		visitorCapacity = 150,
		isHotel = false,
		rooms = 0,
		color = Color3.fromRGB(200, 180, 90),
		size = Vector3.new(5, 12, 5),
	},
	Stadium = {
		kind = "Stadium",
		displayName = "Stadium",
		cost = 55_000,
		maintenance = 45,
		attractiveness = 55,
		visitorCapacity = 400,
		isHotel = false,
		rooms = 0,
		color = Color3.fromRGB(90, 100, 140),
		size = Vector3.new(10, 4, 10),
	},
	ConventionCenter = {
		kind = "ConventionCenter",
		displayName = "Convention Center",
		cost = 40_000,
		maintenance = 35,
		attractiveness = 40,
		visitorCapacity = 250,
		isHotel = false,
		rooms = 0,
		color = Color3.fromRGB(130, 140, 160),
		size = Vector3.new(9, 4, 9),
	},
	SmallHotel = {
		kind = "SmallHotel",
		displayName = "Small Hotel",
		cost = 8_000,
		maintenance = 12,
		attractiveness = 8,
		visitorCapacity = 0,
		isHotel = true,
		rooms = 40,
		color = Color3.fromRGB(160, 120, 100),
		size = Vector3.new(5, 6, 5),
	},
	StandardHotel = {
		kind = "StandardHotel",
		displayName = "Standard Hotel",
		cost = 18_000,
		maintenance = 22,
		attractiveness = 14,
		visitorCapacity = 0,
		isHotel = true,
		rooms = 100,
		color = Color3.fromRGB(150, 110, 95),
		size = Vector3.new(6, 9, 6),
	},
	LuxuryHotel = {
		kind = "LuxuryHotel",
		displayName = "Luxury Hotel",
		cost = 45_000,
		maintenance = 40,
		attractiveness = 28,
		visitorCapacity = 0,
		isHotel = true,
		rooms = 160,
		color = Color3.fromRGB(190, 160, 120),
		size = Vector3.new(7, 14, 7),
	},
} :: {
	[string]: {
		kind: string,
		displayName: string,
		cost: number,
		maintenance: number,
		attractiveness: number,
		visitorCapacity: number,
		isHotel: boolean,
		rooms: number,
		color: Color3,
		size: Vector3,
	},
}

EconomyConfig.ATTRACTION_ORDER = {
	"CityPark",
	"Museum",
	"Landmark",
	"Stadium",
	"ConventionCenter",
	"SmallHotel",
	"StandardHotel",
	"LuxuryHotel",
}

EconomyConfig.SPEND_PER_TOURIST = 0.55 -- city income per arriving tourist per tick
EconomyConfig.HOTEL_SPEND_MULT = 1.4 -- when staying overnight
EconomyConfig.TOURISM_SERVICE_LOAD = 0.002 -- extra service demand factor
EconomyConfig.TOURISM_CONGESTION_FACTOR = 0.015 -- added to congestion perception
EconomyConfig.BASE_TOURIST_ARRIVALS = 5
EconomyConfig.ATTRACTIVENESS_TO_ARRIVALS = 0.45
EconomyConfig.REGIONAL_ACCESS_BONUS = 25 -- arrivals when connection active
EconomyConfig.SAFETY_WEIGHT = 0.3
EconomyConfig.CLEANLINESS_WEIGHT = 0.25
EconomyConfig.CONGESTION_PENALTY = 0.4

----------------------------------------------------------------------
-- City specialization (city-wide strategy)
----------------------------------------------------------------------
export type SpecializationId = "Balanced" | "Manufacturing" | "Commercial" | "Tourism" | "Logistics" | "Residential"

EconomyConfig.SPECIALIZATIONS = {
	Balanced = {
		id = "Balanced",
		displayName = "Balanced City",
		description = "No strong bias — flexible growth.",
		indProdMult = 1,
		comTaxMult = 1,
		tourismMult = 1,
		tradeCapacityMult = 1,
		pollutionHint = 0,
		truckTrafficHint = 0,
		serviceDemandMult = 1,
	},
	Manufacturing = {
		id = "Manufacturing",
		displayName = "Manufacturing Hub",
		description = "More industrial output; more pollution pressure.",
		indProdMult = 1.35,
		comTaxMult = 0.95,
		tourismMult = 0.85,
		tradeCapacityMult = 1.1,
		pollutionHint = 0.2,
		truckTrafficHint = 0.15,
		serviceDemandMult = 1.05,
	},
	Commercial = {
		id = "Commercial",
		displayName = "Commercial Center",
		description = "Stronger retail taxes; higher goods demand.",
		indProdMult = 0.9,
		comTaxMult = 1.2,
		tourismMult = 1.05,
		tradeCapacityMult = 1.05,
		pollutionHint = 0,
		truckTrafficHint = 0.05,
		serviceDemandMult = 1.08,
	},
	Tourism = {
		id = "Tourism",
		displayName = "Tourism Destination",
		description = "More visitors; higher service load.",
		indProdMult = 0.85,
		comTaxMult = 1.05,
		tourismMult = 1.4,
		tradeCapacityMult = 0.95,
		pollutionHint = 0,
		truckTrafficHint = 0.1,
		serviceDemandMult = 1.2,
	},
	Logistics = {
		id = "Logistics",
		displayName = "Logistics Hub",
		description = "Better trade capacity; more freight traffic.",
		indProdMult = 1.1,
		comTaxMult = 1,
		tourismMult = 0.9,
		tradeCapacityMult = 1.45,
		pollutionHint = 0.1,
		truckTrafficHint = 0.25,
		serviceDemandMult = 1.05,
	},
	Residential = {
		id = "Residential",
		displayName = "Commuter City",
		description = "Housing demand up; less industry focus.",
		indProdMult = 0.75,
		comTaxMult = 1,
		tourismMult = 1,
		tradeCapacityMult = 0.9,
		pollutionHint = -0.05,
		truckTrafficHint = 0.05,
		serviceDemandMult = 1.1,
	},
} :: {
	[string]: {
		id: string,
		displayName: string,
		description: string,
		indProdMult: number,
		comTaxMult: number,
		tourismMult: number,
		tradeCapacityMult: number,
		pollutionHint: number,
		truckTrafficHint: number,
		serviceDemandMult: number,
	},
}

----------------------------------------------------------------------
-- Economic events (mild cycles)
----------------------------------------------------------------------
EconomyConfig.EVENT_CHANCE_PER_TICK = 0.08
EconomyConfig.EVENT_MAX_DURATION = 12 -- ticks
EconomyConfig.EVENTS = {
	TourismBoom = {
		weight = 2,
		duration = 6,
		tourismMult = 1.5,
		title = "Tourism Boom",
		explanation = "Regional visitors are flooding in.",
	},
	ManufacturingSurge = {
		weight = 2,
		duration = 5,
		indProdMult = 1.3,
		title = "Manufacturing Demand",
		explanation = "Factories are running overtime.",
	},
	TradeDisruption = {
		weight = 1,
		duration = 4,
		tradeCapacityMult = 0.55,
		title = "Trade Disruption",
		explanation = "Regional freight is delayed.",
	},
	TransportCostSpike = {
		weight = 1,
		duration = 5,
		importCostMult = 1.4,
		title = "Transport Costs Up",
		explanation = "Import prices temporarily rose.",
	},
	VisitorSeason = {
		weight = 2,
		duration = 8,
		tourismMult = 1.25,
		title = "Visitor Season",
		explanation = "Seasonal tourism is peaking.",
	},
	SupplyShortage = {
		weight = 1,
		duration = 4,
		consumeMult = 1.35,
		title = "Supply Crunch",
		explanation = "Commercial goods are scarce.",
	},
}

----------------------------------------------------------------------
-- Land value / indicators extras
----------------------------------------------------------------------
EconomyConfig.LAND_ATTRACTION_BONUS = 8
EconomyConfig.LAND_ATTRACTION_RADIUS = 4
EconomyConfig.LAND_HOTEL_BONUS = 4
EconomyConfig.LAND_POLLUTION_HINT_PENALTY = 6

EconomyConfig.FOLDER_ATTRACTIONS = "Attractions"
EconomyConfig.FOLDER_CONNECTIONS = "RegionalConnections"

return EconomyConfig
