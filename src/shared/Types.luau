--!strict
--[[
	Shared type aliases for City Simulator (Phases 1–7).
]]

export type ZoneType = "Residential" | "Commercial" | "Industrial"

export type CivicKind =
	"FireStation"
	| "PoliceStation"
	| "Clinic"
	| "Hospital"
	| "ElementarySchool"
	| "HighSchool"
	| "University"
	| "WasteDepot"
	| "RecyclingCenter"
	| "WastePlant"

export type ServiceBudgetKey = "Fire" | "Police" | "Healthcare" | "Education" | "Waste"

export type IncidentKind = "Fire" | "Crime" | "Medical"

export type IncidentState = "Active" | "Responding" | "Resolving" | "Resolved"

export type DistrictPolicyKey =
	"ResTaxAdj"
	| "ComTaxAdj"
	| "IndTaxAdj"
	| "EnergyConservation"
	| "RecyclingPriority"
	| "TransitPriority"
	| "HeavyTrafficBan"
	| "FreePublicTransit"
	| "HighTechHousing"
	| "ArchTheme"
	| "ClearCurbParking"
	| "DaytimeDeliveries"

export type DistrictPolicies = {
	ResTaxAdj: number,
	ComTaxAdj: number,
	IndTaxAdj: number,
	EnergyConservation: boolean,
	RecyclingPriority: boolean,
	TransitPriority: boolean,
	HeavyTrafficBan: boolean?,
	FreePublicTransit: boolean?,
	HighTechHousing: boolean?,
	ArchTheme: string?, -- Phase 10 architectural theme id
	ClearCurbParking: boolean?,
	DaytimeDeliveries: boolean?,
}

export type DistrictData = {
	id: string,
	name: string,
	colorIndex: number,
	cells: { { x: number, z: number } },
	policies: DistrictPolicies,
}

export type GoodsReading = { stock: number, lowShops: number, waitTicks: number, curbSpaces: number? }

export type ShopGoods = {
	reading: GoodsReading,
	before: GoodsReading?,
	collecting: boolean?,
	received: number,
	sold: number,
	incoming: number,
	problem: string,
}

export type DistrictEconomy = {
	occupiedHomes: number,
	residents: number,
	jobs: number,
	servedHomes: number,
	shops: number,
	unitsSoldLastTick: number,
	curbPotential: number,
	reading: GoodsReading,
	before: GoodsReading?,
	collecting: boolean?,
	problem: string,
}

export type LocalStock = { id: string, units: number }

export type CivicBuildingData = {
	id: string,
	kind: CivicKind,
	x: number,
	z: number,
	operational: boolean,
	staffed: boolean,
	upgrades: { string }?,
	disabledUpgrades: { string }?,
}

export type CityIncident = {
	id: string,
	kind: IncidentKind,
	state: IncidentState,
	x: number,
	z: number,
	buildingId: string?,
	severity: number, -- 0–1
	ticksActive: number,
	ticksToResolve: number,
	vehicleId: string?,
	stationId: string?,
}

export type ServiceBudgets = {
	Power: number,
	Water: number,
	Transit: number,
	Fire: number,
	Police: number,
	Healthcare: number,
	Education: number,
	Waste: number,
}

export type PublicServiceStats = {
	fireCoverageShare: number,
	policeCoverageShare: number,
	healthcareCoverageShare: number,
	educationCoverageShare: number,
	wasteCoverageShare: number,
	healthcareQuality: number, -- 0–100
	educationLevel: number, -- 0–100 (workforce skill proxy)
	cleanliness: number, -- 0–100
	crimeRisk: number, -- 0–100
	wasteGenerated: number,
	wasteProcessed: number,
	wasteBacklog: number,
	activeIncidents: number,
	fireStations: number,
	policeStations: number,
	clinics: number,
	hospitals: number,
	schools: number,
	wasteFacilities: number,
	serviceMaintenance: number,
	budgets: ServiceBudgets,
}

export type UtilityNetworkKind = "Power" | "Water" | "Sewage"

export type UtilityFacilityKind =
	"SmallPowerPlant"
	| "LargePowerPlant"
	| "Substation"
	| "WaterTower"
	| "WaterPump"
	| "SewageOutlet"
	| "SewagePlant"

export type VehicleCategory = "Car" | "Van" | "Truck" | "Bus"

export type ToolId =
	"None"
	| "Road"
	| "ZoneResidential"
	| "ZoneApartments"
	| "ZoneCommercial"
	| "ZoneIndustrial"
	| "Bulldozer"
	| "PowerLine"
	| "WaterPipe"
	| "SewagePipe"
	| "SmallPowerPlant"
	| "LargePowerPlant"
	| "Substation"
	| "WaterTower"
	| "WaterPump"
	| "SewageOutlet"
	| "SewagePlant"
	| "BusStop"
	| "BusRoute"
	| "RailStraight"
	| "RailCurveLeft"
	| "RailCurveRight"
	| "RailStation"
	| "RailThroughStation"
	| "RailTerminal"
	| "RailDepot"
	| "RailCrossing"
	| "RailSpawnTrain"
	| "FireStation"
	| "PoliceStation"
	| "Clinic"
	| "Hospital"
	| "ElementarySchool"
	| "HighSchool"
	| "University"
	| "WasteDepot"
	| "RecyclingCenter"
	| "WastePlant"
	| "DistrictPaint"
	| "DistrictErase"
	-- Phase 8 infrastructure
	| "RoadUpgrade"
	| "TrafficLight"
	| "StopSign"
	| "TerrainRaise"
	| "TerrainLower"
	| "TerrainFlatten"
	| "TerrainSmooth"
	-- Phase 9
	| "CityPark"
	| "Museum"
	| "Landmark"
	| "Stadium"
	| "ConventionCenter"
	| "SmallHotel"
	| "StandardHotel"
	| "LuxuryHotel"
	| "RegionalGate"
	-- Phase 13
	| "MegaStadium"
	| "MegaLandmark"
	| "MegaConvention"
	| "MegaUniversity"
	| "MegaCentralPark"
	| "OfficeTower2x2"
	| "PlantTree"
	| "ParkingLot"

export type GridCoord = {
	x: number,
	z: number,
}

export type CellKey = string

export type ResidentialDensity = "Detached" | "Apartments"

export type ZoneCellData = {
	density: ResidentialDensity?,
	x: number,
	z: number,
	zoneType: ZoneType,
	buildingId: string?,
}

export type LotOutlook = {
	ready: number,
	needsRoad: number,
	lowDemand: number,
	blockedX: number?,
	blockedZ: number?,
}

export type BuildingStatus = "Ok" | "NoRoad" | "NoPower" | "NoWater" | "NoSewage" | "NoDemand" | "Vacant" | "Abandoned"

export type BuildingUtilityStatus = {
	powerConnected: boolean,
	powerSupplied: boolean,
	waterConnected: boolean,
	waterSupplied: boolean,
	sewageConnected: boolean,
	sewageCollected: boolean,
	powerDemand: number,
	waterDemand: number,
	sewageOutput: number,
	activityMultiplier: number, -- 0–1 effective activity from utilities
}

export type BuildingData = {
	id: string,
	x: number,
	z: number,
	zoneType: ZoneType,
	level: number,
	capacity: number,
	occupied: number,
	status: BuildingStatus,
	upgradeProgress: number,
	abandonmentProgress: number,
	landValue: number,
	operational: boolean,
	styleSeed: number?,
	largeBuilding: { templateId: string, rotation: number }?,
	utilities: BuildingUtilityStatus?,
	pollutionScore: number?, -- Phase 13: local pollution sample for overlays
}

export type TaxRates = {
	residential: number,
	commercial: number,
	industrial: number,
}

export type DemandValues = {
	residential: number,
	commercial: number,
	industrial: number,
}

export type DemandReasons = {
	residential: string,
	commercial: string,
	industrial: string,
}

-- Phase 12 — signed factor contributions for demand explanations
export type DemandFactor = {
	label: string,
	delta: number, -- approximate contribution toward 0–100 demand
}

export type DemandFactorBreakdown = {
	residential: { DemandFactor },
	commercial: { DemandFactor },
	industrial: { DemandFactor },
}

export type CongestionOverlayCell = {
	waiting: number?,
	x: number,
	z: number,
	congestion: number,
	avgSpeed: number?,
	speedLimit: number?,
}

export type BusinessOpsSnapshot = {
	employmentRate: number, -- 0–100 of available workers employed
	jobFillRate: number, -- 0–100 of job slots filled
	shopPressure: number, -- population vs commercial capacity (clamped)
	industryVacancy: number, -- 0–100 vacant industrial jobs
	congestion: number,
	netIncome: number,
	treasury: number,
	transitRoutes: number,
	incidentsOpen: number,
	summary: string,
}

export type BudgetBreakdown = {
	residentialTax: number,
	commercialTax: number,
	industrialTax: number,
	ticketRevenue: number,
	railTicketRevenue: number?,
	driverBonusRevenue: number?,
	tourismRevenue: number?,
	exportRevenue: number?,
	totalIncome: number,
	roadMaintenance: number,
	buildingMaintenance: number,
	powerMaintenance: number,
	waterMaintenance: number,
	sewageMaintenance: number,
	transitMaintenance: number,
	fireMaintenance: number?,
	policeMaintenance: number?,
	healthcareMaintenance: number?,
	educationMaintenance: number?,
	wasteMaintenance: number?,
	serviceMaintenance: number?,
	tourismMaintenance: number?,
	connectionMaintenance: number?,
	importCost: number?,
	totalExpenses: number,
	netIncome: number,
	netPerMinute: number,
	tickIntervalSeconds: number,
	bondRepayment: number?, -- emergency bond paid this tick
	bondRemaining: number?, -- emergency bond still owed
	bondsTaken: number?,
}

export type ResourceStockInfo = {
	id: string,
	displayName: string,
	stock: number,
	produced: number,
	consumed: number,
}

export type SupplyChainStats = {
	resources: { ResourceStockInfo },
	shortageSeverity: number,
	shortageNote: string,
}

export type TradeConnectionInfo = {
	id: string,
	kind: string,
	x: number,
	z: number,
	capacity: number,
	usage: number,
	operational: boolean,
	autoDetected: boolean,
}

export type TradeStats = {
	connections: { TradeConnectionInfo },
	capacity: number,
	importCost: number,
	exportRevenue: number,
	importUnits: number,
	exportUnits: number,
	autoTrade: boolean,
	note: string,
}

export type TourismStats = {
	arrivals: number,
	spending: number,
	hotelOccupancy: number,
	attractionUtilization: number,
	attractiveness: number,
	hotelCount: number,
	attractionCount: number,
	roomCapacity: number,
	maintenance: number,
	note: string,
}

export type EconomyIndicators = {
	employmentRate: number, -- 0–100
	unemployment: number,
	businessProfitability: number, -- 0–100
	consumerDemand: number,
	purchasingPower: number,
	costOfLiving: number,
	cityAttractiveness: number,
	economicGrowth: number, -- -50..50 smoothed
	workforceNote: string,
}

export type EconomyPolicySnapshot = {
	specialization: string,
	specializationName: string,
	specializationDescription: string,
	activeEvents: { { id: string, kind: string, title: string, explanation: string, ticksLeft: number } },
	modifiers: {
		indProdMult: number,
		comTaxMult: number,
		tourismMult: number,
		tradeCapacityMult: number,
		importCostMult: number,
		consumeMult: number,
		serviceDemandMult: number,
		pollutionHint: number,
		truckTrafficHint: number,
	},
	cityPolicies: { [string]: boolean }?,
	unlockedNodes: { string }?,
	grantedRank: number?,
	devPointsTotal: number?,
	devPointsAvailable: number?,
}

export type RoadSegmentStats = {
	x: number,
	z: number,
	vehicleCount: number,
	capacity: number,
	utilization: number, -- 0–100
	congestion: number, -- 0–100
	avgSpeed: number,
	speedLimit: number,
	degree: number,
}

export type TrafficCityStats = {
	activeVehicles: number,
	completedTrips: number,
	failedTrips: number,
	avgSpeed: number,
	congestedSegments: number,
	overallCongestion: number, -- 0–100
	busFleet: number,
	activeRoutes: number,
	passengersServed: number,
	transitCoverage: number?,
	trafficReduction: number?,
	railStations: number?,
	railWaiting: number?,
	railLineCount: number?,
	passengersWaiting: number,
	transitOperatingCost: number,
	alerts: { string },
	hotspot: RoadSegmentStats?,
	connections: { string }?,
	railTrips: { string }?,
	streetReport: { string }?,
}

export type BusRouteInfo = {
	id: string,
	name: string,
	stopIds: { string },
	busCount: number,
	valid: boolean,
	status: string,
	ridership: number,
	waiting: number,
	activeBuses: number?,
	capacity: number?,
	headwaySeconds: number?,
}

export type UtilityNetworkStats = {
	generation: number,
	demand: number,
	supplied: number,
	unsupplied: number,
	connectedBuildings: number,
	disconnectedBuildings: number,
	facilityCount: number,
	conduitCount: number,
	maintenance: number,
	utilization: number, -- 0–100
	extra: number?, -- e.g. untreated sewage
}

export type UtilityCityStats = {
	power: UtilityNetworkStats,
	water: UtilityNetworkStats,
	sewage: UtilityNetworkStats,
	alerts: { string },
}

export type CityAggregates = {
	serviceIssues: { [string]: { count: number, x: number, z: number, occupied: number, connected: boolean } }?,
	population: number,
	residentialCapacity: number,
	residentialOccupied: number,
	residentialVacant: number,
	commercialJobCapacity: number,
	commercialJobsFilled: number,
	industrialJobCapacity: number,
	industrialJobsFilled: number,
	totalJobCapacity: number,
	totalJobsFilled: number,
	availableWorkers: number,
	unemployment: number,
	vacantJobs: number,
	buildingCount: number,
	residentialBuildings: number,
	commercialBuildings: number,
	industrialBuildings: number,
	abandonedCount: number,
	operationalCount: number,
	avgLandValue: number,
	roadAccessShare: number,
	levelCounts: { [number]: number },
	zoneCount: number?,
	roadCount: number?,
	powerServedShare: number?,
	waterServedShare: number?,
	sewageServedShare: number?,
}

export type EconomySnapshot = {
	money: number,
	population: number,
	jobs: number,
	incomePerTick: number,
	expensesPerTick: number,
	happiness: number,
}

export type CityEventSeverity = "info" | "success" | "warning" | "critical"

export type CityEvent = {
	id: string,
	key: string,
	eventType: string,
	severity: CityEventSeverity,
	title: string,
	explanation: string,
	suggestedAction: string,
	tick: number,
	day: number,
	x: number?,
	z: number?,
	-- Phase 14
	category: string?,
	status: string?, -- active | resolved | being_handled
	sourceId: string?,
}

export type EventCenterEntry = {
	id: string,
	kind: string, -- CityEvent | Incident | Disaster | Weather
	severity: CityEventSeverity,
	title: string,
	explanation: string,
	suggestedAction: string,
	status: string,
	category: string,
	x: number?,
	z: number?,
	day: number?,
}

export type EventCenterPayload = {
	active: { EventCenterEntry },
	history: { EventCenterEntry },
	activeCount: number,
}

export type GoalProgress = {
	id: string,
	title: string,
	description: string,
	category: string,
	rewardMoney: number,
	claimed: boolean,
	complete: boolean,
	progress: number,
	progressLabel: string,
}

export type CityStageInfo = {
	id: string,
	title: string,
	population: number,
	happiness: number,
	roadCount: number,
	explanation: string,
}

export type SimHistorySample = {
	tick: number,
	day: number,
	population: number,
	happiness: number,
	money: number,
	unemployment: number,
	demandR: number,
	demandC: number,
	demandI: number,
	congestion: number?, -- Phase 12
}

export type CityStateSnapshot = {
	cityXp: number?,
	money: number,
	population: number,
	populationDelta: number,
	jobs: number,
	jobsFilled: number,
	jobCapacity: number,
	unemployment: number,
	vacantJobs: number,
	availableWorkers: number,
	simSpeed: number,
	day: number,
	tickId: number?,
	happiness: number,
	happinessReasons: { string },
	demand: DemandValues,
	demandReasons: DemandReasons,
	taxRates: TaxRates,
	budget: BudgetBreakdown,
	aggregates: CityAggregates,
	avgLandValue: number,
	tickIntervalSeconds: number,
	roadCount: number,
	zoneCount: number,
	residentialZoneCount: number,
	lotOutlook: { [ZoneType]: LotOutlook }?,
	utilities: UtilityCityStats?,
	traffic: TrafficCityStats?,
	busRoutes: { BusRouteInfo }?,
	cityEvents: { CityEvent }?,
	history: { SimHistorySample }?,
	pedestrianVisuals: number?,
	workforceNote: string?,
	services: PublicServiceStats?,
	incidents: { CityIncident }?,
	districts: { DistrictData }?,
	districtEconomy: { [string]: DistrictEconomy }?,
	localGoodsLedger: { [string]: number }?,
	activeDisaster: string?,
	-- Phase 9
	supplyChain: SupplyChainStats?,
	trade: TradeStats?,
	tourism: TourismStats?,
	economyIndicators: EconomyIndicators?,
	economyPolicy: EconomyPolicySnapshot?,
	environment: EnvironmentSnapshot?,
	-- Phase 12
	demandFactors: DemandFactorBreakdown?,
	minLandValue: number?,
	maxLandValue: number?,
	congestionOverlay: { CongestionOverlayCell }?,
	businessOps: BusinessOpsSnapshot?,
	-- Phase 14
	eventCenter: EventCenterPayload?,
	goals: { GoalProgress }?,
	cityStage: CityStageInfo?,
	happinessFactors: { { label: string, delta: number } }?,
	-- Gameplay Loop & Progression upgrade
	milestoneTier: number?,
	sandboxMode: boolean?,
	activeContracts: { any }?,
	rushHourActive: boolean?,
}

export type SelectionInfo = {
	kind: string,
	x: number,
	z: number,
	zoneType: ZoneType?,
	building: BuildingData?,
	landValue: number?,
	message: string?,
	roadAccess: boolean?,
	occupancyPercent: number?,
	estimatedTaxPerTick: number?,
	maintenancePerTick: number?,
	displayName: string?,
	utilityKind: UtilityNetworkKind?,
	facilityKind: UtilityFacilityKind?,
	facilityId: string?,
	upgrades: { string }?,
	disabledUpgrades: { string }?,
	utilities: BuildingUtilityStatus?,
	roadStats: RoadSegmentStats?,
	junctionTurnRule: string?,
	busStopId: string?,
	busRouteId: string?,
	civicKind: CivicKind?,
	civicId: string?,
	civicUpgrades: { string }?,
	civicRadius: number?,
	civicCapacity: number?,
	wealthTier: string?,
	districtId: string?,
	districtName: string?,
	shopGoods: ShopGoods?,
	incident: CityIncident?,
	serviceCoverage: {
		fire: boolean?,
		police: boolean?,
		healthcare: boolean?,
		education: boolean?,
		waste: boolean?,
	}?,
}

export type ActionResult = {
	ok: boolean,
	blockedX: number?,
	blockedZ: number?,
	spawnX: number?,
	spawnZ: number?,
	message: string?,
	cost: number?,
	money: number?,
	cellsPlaced: number?,
	turnRuleChanged: boolean?,
	policies: DistrictPolicies?,
}

export type MilestoneProgress = {
	id: string,
	title: string,
	description: string,
	unlocked: boolean,
	rewardMoney: number,
	progress: number, -- 0–1
	progressLabel: string?,
}

export type PlayerSettings = {
	uiSounds: boolean,
	reducedMotion: boolean,
	tooltips: boolean,
	cameraSpeed: number, -- multiplier 0.5–2
	maxVehicleVisuals: number, -- client hint; server may still simulate up to TrafficConfig cap
	tutorialSkipped: boolean,
	tutorialStep: number,
	-- Phase 10
	visualQuality: number?,
	dayNightEnabled: boolean?,
	weatherEnabled: boolean?,
	streetFurniture: boolean?,
	ambientAudio: boolean?,
}

export type EnvironmentSnapshot = {
	dayPhase: number,
	isNight: boolean,
	streetlightsOn: boolean,
	weatherId: string,
	weatherName: string,
	roadSpeedMult: number,
	rainRate: number,
	fogEnd: number,
	brightness: number,
	wind: number,
	visibility: number,
	ambient: { number },
	outdoorAmbient: { number },
	ticksLeft: number,
	manualOverride: boolean,
	seasonId: string?,
	seasonName: string?,
	temperatureC: number?,
	snowPrecip: boolean?,
}

export type SaveStatusSnapshot = {
	ready: boolean,
	loading: boolean,
	saving: boolean,
	dirty: boolean,
	lastSaveOk: boolean?,
	lastSaveAt: number?,
	message: string?,
	cityName: string?,
	ownerUserId: number?,
	isOwner: boolean,
	guestBuildAllowed: boolean?,
	schemaVersion: number,
	tutorialStep: number?,
	tutorialComplete: boolean?,
	settings: PlayerSettings?,
}

export type SaveBlobV1 = {
	schemaVersion: number,
	migration: { sourceKey: string, sourceSchemaVersion: number, copyId: string }?,
	cityName: string,
	ownerUserId: number,
	createdAt: number,
	savedAt: number,
	playtimeSeconds: number,
	meta: {
		gameVersion: string,
		day: number,
		simSpeed: number,
		counters: {
			building: number,
			facility: number,
			busStop: number,
			busRoute: number,
		},
	},
	economy: {
		money: number,
		taxRates: TaxRates,
		bondRemaining: number?, -- additive optional; missing = no bond
		bondsTaken: number?, -- additive optional; missing = 0
	},
	progression: {
		unlockedMilestones: { string },
		tutorialStep: number,
		tutorialComplete: boolean,
		tutorialSkipped: boolean,
		settings: PlayerSettings?,
		claimedGoals: { string }?, -- Phase 14
		highestTier: number?, -- Additive optional
		totalRidership: number?, -- Additive optional
		sandboxMode: boolean?, -- Additive optional
		activeContracts: { any }?, -- Additive optional
	},
	roads: {
		{
			x: number,
			z: number,
			roadType: string?,
			elevation: number?,
			oneWayDx: number?,
			oneWayDz: number?,
		}
	},
	zones: { { x: number, z: number, zoneType: ZoneType, buildingId: string?, density: ResidentialDensity? } },
	utilities: {
		conduits: {
			Power: { { x: number, z: number } },
			Water: { { x: number, z: number } },
			Sewage: { { x: number, z: number } },
		},
		facilities: {
			{
				id: string,
				kind: UtilityFacilityKind,
				originX: number,
				originZ: number,
				upgrades: { string }?,
				disabledUpgrades: { string }?,
			}
		},
	},
	buildings: {
		{
			id: string,
			x: number,
			z: number,
			zoneType: ZoneType,
			level: number,
			capacity: number,
			occupied: number,
			status: BuildingStatus,
			upgradeProgress: number,
			abandonmentProgress: number,
			landValue: number,
			operational: boolean,
			styleSeed: number?,
			largeBuilding: { templateId: string, rotation: number }?, -- v5; x/z above are the anchor cell
		}
	},
	transit: {
		stops: { { id: string, x: number, z: number, roadX: number, roadZ: number } },
		routes: { { id: string, name: string, stopIds: { string }, busCount: number } },
	},
	-- Phase 7 (schema ≥ 2). Optional on v1 loads — defaults applied in migration.
	services: {
		budgets: ServiceBudgets?,
		civic: {
			{
				id: string,
				kind: CivicKind,
				x: number,
				z: number,
				upgrades: { string }?,
				disabledUpgrades: { string }?,
			}
		}?,
	}?,
	districts: { DistrictData }?,
	localGoods: { LocalStock }?,
	wasteBacklog: number?,
	-- Phase 8 (schema ≥ 3)
	terrain: { { x: number, z: number, h: number } }?,
	trafficControls: { { x: number, z: number, kind: string } }?,
	-- Phase 9 (schema ≥ 4)
	economyPolicy: {
		specialization: string,
		cityPolicies: { [string]: boolean }?,
		unlockedNodes: { string }?,
		grantedRank: number?,
	}?,
	resourceStocks: { [string]: number }?,
	tradeState: { connections: { any }, autoTrade: boolean, nextId: number }?,
	attractions: { { id: string, kind: string, x: number, z: number } }?,
	attractionNextId: number?,
	-- Phase 10 (optional; schema stays 4 — cosmetic prefs only)
	environment: {
		weatherId: string?,
		dayPhase: number?,
		cycleSpeed: number?,
	}?,
	-- Phase 13 (optional; schema stays 4 — additive fields)
	megaProjects: {
		{
			id: string,
			kind: string,
			originX: number,
			originZ: number,
			stage: number,
			stages: number,
			costPaid: number,
		}
	}?,
	megaNextId: number?,
	landscaping: { { x: number, z: number, kind: string? } }?,
	-- Optional rail network (schema v6; active trains remain transient)
	rail: any?,
}

-- Alias kept for migration code that still names the blob V1
export type SaveBlob = SaveBlobV1

return {}
