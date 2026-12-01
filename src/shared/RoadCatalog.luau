--!strict
--[[
	Phase 8 — configurable road types, costs, capacity, visuals.
	Grid-based: each cell stores one RoadTypeId. Geometry stays cell-based.
]]

local RoadCatalog = {}

export type RoadTypeId =
	"Local"
	| "Standard"
	| "Avenue"
	| "Arterial"
	| "Highway"
	| "OneWay"
	| "Pedestrian"
	| "BusLane"
	| "Elevated"

export type RoadTypeDef = {
	id: RoadTypeId,
	displayName: string,
	costPerCell: number,
	upgradeFrom: { RoadTypeId }?, -- types that can upgrade into this
	upgradeCostMult: number, -- vs building new
	maintenancePerCell: number,
	lanes: number,
	widthScale: number, -- vs Config.ROAD_WIDTH
	speedLimit: number, -- studs/s
	capacity: number, -- vehicles per cell
	allowsZoning: boolean,
	allowsVehicles: boolean,
	allowsPedestrians: boolean,
	oneWay: boolean,
	elevated: boolean,
	color: Color3,
	markingColor: Color3,
	noiseFactor: number,
}

RoadCatalog.DEFAULT = "Standard" :: RoadTypeId
RoadCatalog.FIRST_CITY_ROAD = "Local" :: RoadTypeId

RoadCatalog.TYPES = {
	Local = {
		id = "Local",
		displayName = "Local Road",
		costPerCell = 60,
		upgradeFrom = nil,
		upgradeCostMult = 1,
		maintenancePerCell = 0.2,
		lanes = 1,
		widthScale = 0.75,
		speedLimit = 18,
		capacity = 1,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(70, 70, 75),
		markingColor = Color3.fromRGB(200, 200, 200),
		noiseFactor = 0.4,
	},
	Standard = {
		id = "Standard",
		displayName = "Two-Lane Road",
		costPerCell = 100,
		upgradeFrom = { "Local" },
		upgradeCostMult = 0.55,
		maintenancePerCell = 0.35,
		lanes = 2,
		widthScale = 1.0,
		speedLimit = 28,
		capacity = 2,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(55, 55, 60),
		markingColor = Color3.fromRGB(230, 220, 80),
		noiseFactor = 0.6,
	},
	Avenue = {
		id = "Avenue",
		displayName = "Wide Avenue",
		costPerCell = 180,
		upgradeFrom = { "Standard", "Local" },
		upgradeCostMult = 0.6,
		maintenancePerCell = 0.55,
		lanes = 3,
		widthScale = 1.25,
		speedLimit = 32,
		capacity = 3,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(50, 52, 58),
		markingColor = Color3.fromRGB(240, 240, 245),
		noiseFactor = 0.75,
	},
	Arterial = {
		id = "Arterial",
		displayName = "Four-Lane Arterial",
		costPerCell = 280,
		upgradeFrom = { "Avenue", "Standard" },
		upgradeCostMult = 0.55,
		maintenancePerCell = 0.8,
		lanes = 4,
		widthScale = 1.45,
		speedLimit = 38,
		capacity = 4,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(45, 48, 55),
		markingColor = Color3.fromRGB(255, 255, 255),
		noiseFactor = 0.9,
	},
	Highway = {
		id = "Highway",
		displayName = "Highway",
		costPerCell = 450,
		upgradeFrom = { "Arterial" },
		upgradeCostMult = 0.65,
		maintenancePerCell = 1.2,
		lanes = 6,
		widthScale = 1.7,
		speedLimit = 52,
		capacity = 6,
		allowsZoning = false, -- no direct zone frontage
		allowsVehicles = true,
		allowsPedestrians = false,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(40, 42, 48),
		markingColor = Color3.fromRGB(255, 210, 60),
		noiseFactor = 1.2,
	},
	OneWay = {
		id = "OneWay",
		displayName = "One-Way Road",
		costPerCell = 90,
		upgradeFrom = { "Local", "Standard" },
		upgradeCostMult = 0.4,
		maintenancePerCell = 0.3,
		lanes = 2,
		widthScale = 0.95,
		speedLimit = 30,
		capacity = 2,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = true,
		elevated = false,
		color = Color3.fromRGB(60, 55, 50),
		markingColor = Color3.fromRGB(80, 180, 255),
		noiseFactor = 0.55,
	},
	Pedestrian = {
		id = "Pedestrian",
		displayName = "Pedestrian Path",
		costPerCell = 35,
		upgradeFrom = nil,
		upgradeCostMult = 1,
		maintenancePerCell = 0.08,
		lanes = 0,
		widthScale = 0.55,
		speedLimit = 8,
		capacity = 0,
		allowsZoning = true,
		allowsVehicles = false,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(140, 130, 110),
		markingColor = Color3.fromRGB(200, 190, 160),
		noiseFactor = 0.1,
	},
	BusLane = {
		id = "BusLane",
		displayName = "Bus Priority Road",
		costPerCell = 160,
		upgradeFrom = { "Standard", "Avenue" },
		upgradeCostMult = 0.5,
		maintenancePerCell = 0.5,
		lanes = 2,
		widthScale = 1.05,
		speedLimit = 30,
		capacity = 2,
		allowsZoning = true,
		allowsVehicles = true,
		allowsPedestrians = true,
		oneWay = false,
		elevated = false,
		color = Color3.fromRGB(50, 70, 90),
		markingColor = Color3.fromRGB(80, 160, 255),
		noiseFactor = 0.5,
	},
	Elevated = {
		id = "Elevated",
		displayName = "Elevated Road",
		costPerCell = 320,
		upgradeFrom = { "Standard", "Avenue", "Arterial" },
		upgradeCostMult = 0.7,
		maintenancePerCell = 0.95,
		lanes = 2,
		widthScale = 1.05,
		speedLimit = 34,
		capacity = 2,
		allowsZoning = false,
		allowsVehicles = true,
		allowsPedestrians = false,
		oneWay = false,
		elevated = true,
		color = Color3.fromRGB(75, 75, 82),
		markingColor = Color3.fromRGB(220, 220, 230),
		noiseFactor = 0.85,
	},
} :: { [string]: RoadTypeDef }

RoadCatalog.ORDER = {
	"Local",
	"Standard",
	"Avenue",
	"Arterial",
	"Highway",
	"OneWay",
	"BusLane",
	"Elevated",
	"Pedestrian",
} :: { RoadTypeId }

function RoadCatalog.get(id: string?): RoadTypeDef
	if id and RoadCatalog.TYPES[id] then
		return RoadCatalog.TYPES[id]
	end
	return RoadCatalog.TYPES[RoadCatalog.DEFAULT]
end

function RoadCatalog.canUpgrade(fromId: string, toId: string): boolean
	if fromId == toId then
		return false
	end
	local to = RoadCatalog.TYPES[toId]
	if not to or not to.upgradeFrom then
		return false
	end
	for _, f in to.upgradeFrom do
		if f == fromId then
			return true
		end
	end
	return false
end

function RoadCatalog.upgradeCost(fromId: string, toId: string): number?
	if not RoadCatalog.canUpgrade(fromId, toId) then
		return nil
	end
	local to = RoadCatalog.get(toId)
	local from = RoadCatalog.get(fromId)
	return math.max(0, math.floor((to.costPerCell - from.costPerCell * 0.3) * to.upgradeCostMult))
end

----------------------------------------------------------------------
-- Terrain / elevation
----------------------------------------------------------------------
RoadCatalog.ELEVATION_STEP = 3.5 -- studs per elevation level
RoadCatalog.MAX_ELEVATION = 2
RoadCatalog.MAX_SLOPE_DELTA = 1 -- max elevation change between adjacent cells
RoadCatalog.TERRAIN_MAX_HEIGHT = 4 -- cell height levels
RoadCatalog.TERRAIN_MIN_HEIGHT = 0
RoadCatalog.TERRAIN_RAISE_COST = 25
RoadCatalog.TERRAIN_LOWER_COST = 20
RoadCatalog.TERRAIN_FLATTEN_COST = 15
RoadCatalog.TERRAIN_MAX_BRUSH = 5
RoadCatalog.TERRAIN_DEFAULT_BRUSH = 2

----------------------------------------------------------------------
-- Traffic controls
----------------------------------------------------------------------
RoadCatalog.TRAFFIC_LIGHT_COST = 800
RoadCatalog.TRAFFIC_LIGHT_MAINTENANCE = 1.5
RoadCatalog.STOP_SIGN_COST = 120
RoadCatalog.STOP_SIGN_MAINTENANCE = 0.1
RoadCatalog.LIGHT_CYCLE_SECONDS = 8
RoadCatalog.LIGHT_YELLOW_SECONDS = 1.5
RoadCatalog.STOP_DWELL_SECONDS = 1.2

return RoadCatalog
