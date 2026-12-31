--!strict
--[[
	Central simulation ticker (Phases 2–6).
	One loop only — guarded against double init.
	Order per tick:
	  1) occupancy / abandonment
	  2) employment allocation + aggregates
	  3) utilities + transit + traffic trip generation
	  4) demand
	  5) happiness
	  6) land value
	  7) budget (exactly once)
	  8) growth / upgrades
	  9) events + pedestrian presentation + history
	 10) batched CityStateUpdated broadcast
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CityDemographicsRules = require(ReplicatedStorage.Shared.CityDemographicsRules)
local CityLotRules = require(ReplicatedStorage.Shared.CityLotRules)
local CityProgressionRules = require(ReplicatedStorage.Shared.CityProgressionRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Log = require(ReplicatedStorage.Shared.Log)
local LotOutlookRules = require(ReplicatedStorage.Shared.LotOutlookRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local BuildingService = require(script.Parent.BuildingService)
local EconomyService = require(script.Parent.EconomyService)
local DemandService = require(script.Parent.DemandService)
local HappinessService = require(script.Parent.HappinessService)
local LandValueService = require(script.Parent.LandValueService)
local RoadService = require(script.Parent.RoadService)
local UtilityService = require(script.Parent.UtilityService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
local TransitService = require(script.Parent.TransitService)
local CityEventService = require(script.Parent.CityEventService)
local CitizenPresentationService = require(script.Parent.CitizenPresentationService)
local PublicServiceService = require(script.Parent.PublicServiceService)
local IncidentService = require(script.Parent.IncidentService)
local DistrictService = require(script.Parent.DistrictService)
local DisasterService = require(script.Parent.DisasterService)
local SupplyChainService = require(script.Parent.SupplyChainService)
local LocalEconomyService = require(script.Parent.LocalEconomyService)
local TradeService = require(script.Parent.TradeService)
local TourismService = require(script.Parent.TourismService)
local EconomicPolicyService = require(script.Parent.EconomicPolicyService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local StreetFurnitureService = require(script.Parent.StreetFurnitureService)

local SimulationService = {}

local simSpeed: number = Config.DEFAULT_SIM_SPEED
local day: number = 1
local tickId: number = 0
local remotes: any = nil
local running = false
local initialized = false
local tickInProgress = false
local worldReady = false -- Phase 5: false until save load/restore finishes
local lastSnapshot: Types.CityStateSnapshot? = nil
local previousPopulation = 0
local lastPopulationDelta = 0
local history: { Types.SimHistorySample } = {}

type StreetReading = {
	queue: number,
	trips: number,
	seconds: number,
	wait: number,
	used: number,
	spaces: number,
	modes: string,
}
local beforeStreetChange: StreetReading? = nil
local lastStreetReading: StreetReading? = nil
local streetChangeTick = 0

function SimulationService.markStreetChange()
	if not ReleaseConfig.ENABLE_STREETS_PILOT then
		return
	end
	beforeStreetChange = lastStreetReading
	streetChangeTick = tickId
	CitizenPresentationService.resetStreetTripSamples()
	TrafficSimulationService.resetStreetWaitSamples()
end

local WORKFORCE_NOTE =
	"Workforce ≈ population × WORKFORCE_RATIO; remaining residents are non-workers (aggregate model)."

local function countActiveTrains(): number
	if not ReleaseConfig.ENABLE_TRAINS then
		return 0
	end
	local okSim, RailSimulationService = pcall(function()
		return require(script.Parent.RailSimulationService)
	end)
	if okSim and RailSimulationService and RailSimulationService.getActiveCount then
		return RailSimulationService.getActiveCount()
	end
	return 0
end

local function computeCityLevel(population: number, roadCount: number, buildingCount: number, happiness: number)
	local railProgress = { totalRidership = 0, totalDriverStops = 0, maxWaitingCommuters = 0, hasFreight = false }
	local okRail, RailSimulationService = pcall(function()
		return require(script.Parent.RailSimulationService)
	end)
	if okRail and RailSimulationService and RailSimulationService.getProgressionStats then
		railProgress = RailSimulationService.getProgressionStats()
	end
	local xp = CityProgressionRules.computeXp({
		population = population,
		roadCount = roadCount,
		buildingCount = buildingCount,
		happiness = happiness,
		activeTrains = countActiveTrains(),
		totalRidership = railProgress.totalRidership,
		driverStops = railProgress.totalDriverStops,
	})
	return CityProgressionRules.resolveLevel(xp)
end

-- Street placement, removal and road-type upgrades all advance the graph version.
local frontageVersion = -1
local lotFrontage: { [Types.CellKey]: boolean } = {}
local function hasFrontage(key: Types.CellKey, x: number, z: number): boolean
	local access = lotFrontage[key]
	if access == nil then
		access = GridService.hasRoadAccess(x, z)
		lotFrontage[key] = access
	end
	return access
end

local function buildSnapshot(): Types.CityStateSnapshot
	local demand = DemandService.get()
	local budget = EconomyService.getLastBudget()
	local agg = BuildingService.computeAggregates()
	agg.availableWorkers = math.floor(agg.population * Config.WORKFORCE_RATIO)
	agg.unemployment = math.max(0, agg.availableWorkers - agg.totalJobsFilled)
	agg.vacantJobs = math.max(0, agg.totalJobCapacity - agg.totalJobsFilled)

	local ZoningService = require(script.Parent.ZoningService)
	local roadCount = RoadService.getRoadCount()
	local graphVersion = RoadNetworkService.getGraphVersion()
	if frontageVersion ~= graphVersion then
		table.clear(lotFrontage)
		frontageVersion = graphVersion
	end
	local zoneCount, residentialZoneCount, lotOutlook =
		LotOutlookRules.summarize(ZoningService.getAllZones(), demand, Config.GROW_MIN_DEMAND, hasFrontage)
	agg.roadCount = roadCount
	agg.zoneCount = zoneCount
	local currentLvl = computeCityLevel(agg.population, roadCount, agg.buildingCount, HappinessService.get())
	EconomicPolicyService.setCurrentCityLevel(currentLvl.level)

	local snapshot: Types.CityStateSnapshot = {
		cityXp = currentLvl.xp,
		money = EconomyService.getMoney(),
		population = agg.population,
		populationDelta = lastPopulationDelta,
		jobs = agg.totalJobsFilled,
		jobsFilled = agg.totalJobsFilled,
		jobCapacity = agg.totalJobCapacity,
		unemployment = agg.unemployment,
		vacantJobs = agg.vacantJobs,
		availableWorkers = agg.availableWorkers,
		simSpeed = simSpeed,
		day = day,
		tickId = tickId,
		happiness = HappinessService.get(),
		happinessReasons = HappinessService.getReasons(),
		demand = demand,
		demandReasons = DemandService.getReasons(),
		demandFactors = DemandService.getFactors(),
		taxRates = EconomyService.getTaxRates(),
		budget = budget,
		aggregates = agg,
		avgLandValue = LandValueService.getAverage(),
		tickIntervalSeconds = Config.SIM_TICK_INTERVAL,
		roadCount = roadCount,
		zoneCount = zoneCount,
		residentialZoneCount = residentialZoneCount,
		lotOutlook = lotOutlook,
		utilities = UtilityService.getStats(),
		traffic = nil,
		busRoutes = nil,
		cityEvents = CityEventService.getActive(),
		history = history,
		pedestrianVisuals = CitizenPresentationService.getActiveCount(),
		workforceNote = WORKFORCE_NOTE,
		services = PublicServiceService.getStats(),
		incidents = IncidentService.getIncidents(),
		districts = DistrictService.getDistricts(),
		districtEconomy = if ReleaseConfig.ENABLE_LOCAL_ECONOMY then LocalEconomyService.getDistrictEconomy() else nil,
		localGoodsLedger = if ReleaseConfig.ENABLE_LOCAL_ECONOMY then LocalEconomyService.getLedger() else nil,
		activeDisaster = DisasterService.getActive(),
		supplyChain = SupplyChainService.getLastStats(),
		trade = TradeService.getStats(),
		tourism = TourismService.getStats(),
		economyIndicators = EconomyService.getIndicators(),
		economyPolicy = EconomicPolicyService.getSnapshot(),
		congestionOverlay = RoadNetworkService.getOverlayData(TrafficSimulationService.junctionQueues()),
		happinessFactors = HappinessService.getFactors(),
	}
	local okG, GoalService = pcall(function()
		return require(script.Parent.GoalService)
	end)
	if okG and GoalService then
		snapshot.goals = GoalService.getSnapshot()
		snapshot.cityStage = GoalService.getCityStage()
	end
	snapshot.sandboxMode = EconomyService.isSandboxMode()
	local okProg, ProgressionServiceS = pcall(function()
		return require(script.Parent.ProgressionService)
	end)
	if okProg and ProgressionServiceS and ProgressionServiceS.getHighestTier then
		snapshot.milestoneTier = ProgressionServiceS.getHighestTier()
	end
	local okContracts, ContractServiceS = pcall(function()
		return require(script.Parent.ContractService)
	end)
	if okContracts and ContractServiceS and ContractServiceS.getActiveContracts then
		snapshot.activeContracts = ContractServiceS.getActiveContracts()
	end
	local okRailMod, ContractRules = pcall(function()
		return require(ReplicatedStorage.Shared.ContractRules)
	end)
	local okEnvS, EnvironmentServiceS = pcall(function()
		return require(script.Parent.EnvironmentService)
	end)
	if okEnvS and EnvironmentServiceS then
		snapshot.environment = EnvironmentServiceS.getSnapshot()
		if okRailMod and ContractRules and snapshot.environment then
			local mods = ContractRules.computeDynamicModifiers(
				(snapshot.environment.dayPhase or 0.5) * 24,
				snapshot.environment.weatherId,
				snapshot.activeDisaster
			)
			snapshot.rushHourActive = mods.rushHourActive
		end
	end
	snapshot.eventCenter = CityEventService.buildEventCenter(snapshot)

	snapshot.minLandValue, snapshot.maxLandValue = LandValueService.getRange()
	local traffic = TrafficSimulationService.getStats()
	local activeRoutes, waiting, transitCost, _paxTick, transit = TransitService.getStatsExtras()
	traffic.passengersServed += transit.railPassengersServed
	traffic.transitCoverage = transit.transitCoverage
	traffic.trafficReduction = transit.trafficReduction
	traffic.railStations = transit.railStations
	traffic.railWaiting = transit.railWaiting
	traffic.railLineCount = transit.railLineCount
	traffic.activeRoutes = activeRoutes
	traffic.passengersWaiting = waiting
	traffic.transitOperatingCost = transitCost
	local alerts = {}
	if traffic.overallCongestion >= 70 then
		table.insert(alerts, "Heavy traffic congestion")
	end
	local tradeStats = snapshot.trade
	if tradeStats and tradeStats.capacity <= 0 then
		table.insert(alerts, "No regional trade connection")
	end
	traffic.alerts = alerts
	if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then
		local top
		for _, segment in RoadNetworkService.getOverlayData() do
			if segment.congestion > 0 and (not top or segment.congestion > top.congestion) then
				top = segment
			end
		end
		if top then
			traffic.hotspot = RoadNetworkService.getSegmentStats(top.x, top.z)
		end
		traffic.railTrips = CitizenPresentationService.getRailDiagnostics()
		local stations = CitizenPresentationService.getRailConnections()
		for _, stop in TransitService.getServedStops() do
			table.insert(stations, stop)
		end
		local missing: { [string]: { road: number, transit: number } } = {}
		for _, building in BuildingService.getBuildings() do
			if building.zoneType ~= "Residential" or building.occupied <= 0 then
				continue
			end
			local district = DistrictService.getDistrictAt(building.x, building.z)
			local name = if district then district.name else "Outside districts"
			local counter = missing[name] or { road = 0, transit = 0 }
			missing[name] = counter
			if not GridService.hasRoadAccess(building.x, building.z) then
				counter.road += 1
			end
			local hasTransit = false
			do
				for _, station in stations do
					if math.abs(station.x - building.x) + math.abs(station.z - building.z) <= 6 then
						hasTransit = true
						break
					end
				end
			end
			if not hasTransit then
				counter.transit += 1
			end
		end
		local lines = {}
		for name, counter in missing do
			if counter.road > 0 or counter.transit > 0 then
				table.insert(
					lines,
					string.format(
						"%s · %d buildings need road access · %d lack a nearby served stop",
						name,
						counter.road,
						counter.transit
					)
				)
			end
		end
		table.sort(lines)
		traffic.connections = { table.unpack(lines, 1, math.min(8, #lines)) }
	end

	if ReleaseConfig.ENABLE_STREETS_PILOT then
		local sampleCount, tripSeconds, modes = CitizenPresentationService.getStreetTripStats()
		local queues, count, wait = TrafficSimulationService.getStreetQueues()
		local parkingUsed, spaces = require(script.Parent.LandscapingService).getParkingStats()
		local reading: StreetReading = {
			queue = count,
			trips = sampleCount,
			seconds = tripSeconds,
			wait = wait,
			used = parkingUsed,
			spaces = spaces,
			modes = table.concat(modes, ", "),
		}
		lastStreetReading = reading
		local report = {
			string.format("Parking: %d/%d reserved or occupied", parkingUsed, spaces),
			if sampleCount > 0
				then string.format("Avg sample trip: %.0fs · %d trips · %s", tripSeconds, sampleCount, reading.modes)
				else "Trip time: waiting for completed sample trips",
			if wait > 0
				then string.format("Avg junction delay for delayed vehicles: %.1fs", wait)
				else "Junction delay: no completed delays sampled",
		}
		for _, label in queues do
			table.insert(report, label)
		end
		if ReleaseConfig.ENABLE_JUNCTION_RULES then
			local detours, failures = TrafficSimulationService.getTurnOutcomes()
			if detours > 0 or failures > 0 then
				table.insert(
					report,
					string.format(
						"Turn rules since last street change · %d rerouted · %d without a legal route",
						detours,
						failures
					)
				)
			end
		end
		local before = beforeStreetChange
		if before then
			table.insert(
				report,
				string.format(
					"Before → now · queued %d → %d · parking %d/%d → %d/%d",
					before.queue,
					reading.queue,
					before.used,
					before.spaces,
					reading.used,
					reading.spaces
				)
			)
			if before.trips > 0 and reading.trips > 0 then
				table.insert(
					report,
					string.format(
						"Mean trip %.0fs → %.0fs · samples %d → %d",
						before.seconds,
						reading.seconds,
						before.trips,
						reading.trips
					)
				)
				table.insert(report, string.format("Modes: %s → %s", before.modes, reading.modes))
			end
			if before.wait > 0 and reading.wait > 0 then
				table.insert(report, string.format("Avg junction delay %.1fs → %.1fs", before.wait, reading.wait))
			end
			if tickId <= streetChangeTick then
				table.insert(report, "Waiting for the next simulation update.")
			end
		end
		traffic.streetReport = report
	end

	snapshot.traffic = traffic
	snapshot.busRoutes = TransitService.getRouteInfos()

	-- Phase 12 business/ops summary from live sim values
	local workers = math.max(agg.availableWorkers, 1)
	local jobsCap = math.max(agg.totalJobCapacity, 1)
	local empRate = math.clamp(100 * agg.totalJobsFilled / workers, 0, 100)
	local fillRate = math.clamp(100 * agg.totalJobsFilled / jobsCap, 0, 100)
	local shopPressure = math.clamp(100 * agg.population / math.max(agg.commercialJobCapacity, 1) / 2, 0, 100)
	local indVac = math.clamp(
		100 * math.max(0, agg.industrialJobCapacity - agg.industrialJobsFilled) / math.max(agg.industrialJobCapacity, 1),
		0,
		100
	)
	local incOpen = if snapshot.incidents then #snapshot.incidents else 0
	local summaryParts = {}
	if empRate < 70 then
		table.insert(summaryParts, "Unemployment pressure")
	elseif fillRate < 60 and agg.totalJobCapacity > 0 then
		table.insert(summaryParts, "Unfilled jobs")
	end
	if traffic.overallCongestion >= 60 then
		table.insert(summaryParts, "Congestion")
	end
	if budget.netIncome < 0 then
		table.insert(summaryParts, "Budget deficit")
	end
	if #summaryParts == 0 then
		table.insert(summaryParts, "City operations stable")
	end
	snapshot.businessOps = {
		employmentRate = math.floor(empRate + 0.5),
		jobFillRate = math.floor(fillRate + 0.5),
		shopPressure = math.floor(shopPressure + 0.5),
		industryVacancy = math.floor(indVac + 0.5),
		congestion = traffic.overallCongestion,
		netIncome = budget.netIncome,
		treasury = EconomyService.getMoney(),
		transitRoutes = activeRoutes,
		incidentsOpen = incOpen,
		summary = table.concat(summaryParts, " · "),
	}

	lastSnapshot = snapshot
	return snapshot
end

local function pushHistorySample(snapshot: Types.CityStateSnapshot)
	if SimulationConfig.HISTORY_SAMPLE_EVERY_TICKS > 1 then
		if tickId % SimulationConfig.HISTORY_SAMPLE_EVERY_TICKS ~= 0 then
			return
		end
	end
	table.insert(history, {
		tick = tickId,
		day = snapshot.day,
		population = snapshot.population,
		happiness = math.floor(snapshot.happiness + 0.5),
		money = math.floor(snapshot.money),
		unemployment = snapshot.unemployment,
		demandR = snapshot.demand.residential,
		demandC = snapshot.demand.commercial,
		demandI = snapshot.demand.industrial,
		congestion = if snapshot.traffic then snapshot.traffic.overallCongestion else 0,
	})
	while #history > SimulationConfig.HISTORY_MAX_SAMPLES do
		table.remove(history, 1)
	end
end

local function broadcastState()
	if not remotes then
		return
	end
	local snapshot = buildSnapshot()
	remotes.CityStateUpdated:FireAllClients(snapshot)
end

function SimulationService.runTick()
	if tickInProgress then
		warn("[SimulationService] Skipped overlapping tick")
		return
	end
	tickInProgress = true

	local ok, err = pcall(function()
		tickId += 1
		local demand = DemandService.get()
		local happiness = HappinessService.get()
		BuildingService.setContext(demand, happiness)

		-- 1. Occupancy & abandonment
		BuildingService.updateOccupancyAndAbandonment()

		-- 2. Aggregates + employment
		local agg = BuildingService.computeAggregates()
		BuildingService.allocateEmployment(agg.availableWorkers)
		agg = BuildingService.computeAggregates()
		EconomyService.setPopulation(agg.population)
		EconomyService.setJobs(agg.totalJobsFilled)

		-- 2b. Apply active Citywide Policies + Development Tree modifiers to tick
		local devEffects = EconomicPolicyService.getDevEffects()
		local districtCost, districtHappiness = 0, 0
		for _, home in BuildingService.getBuildings() do
			if home.zoneType == "Residential" then
				local _, cost, mood =
					EconomicPolicyService.residentialPolicy(DistrictService.getDistrictAt(home.x, home.z))
				districtCost += cost
				districtHappiness += mood * home.occupied
			end
		end
		devEffects.happinessDelta += districtHappiness / math.max(1, agg.population)
		devEffects.upkeepFlat += districtCost
		PublicServiceService.setPolicyModifiers(
			devEffects.serviceRadiusBonus,
			devEffects.wasteGenMult,
			devEffects.educationBonus
		)

		-- 3. Utilities (power / water / sewage) — once per tick
		local powerMaint, waterMaint, sewageMaint = UtilityService.simulationTick(BuildingService.getBuildings())
		powerMaint *= devEffects.utilityMaintMult
		waterMaint *= devEffects.utilityMaintMult
		sewageMaint *= devEffects.utilityMaintMult
		BuildingService.syncUtilityVisuals()
		agg = BuildingService.computeAggregates() -- refresh jobs after activity multipliers

		-- 3b. Transit ridership / costs, then private trip generation
		local transitMaint, ticketRev, paxServed = TransitService.simulationTick()
		transitMaint *= devEffects.transitMaintMult
		ticketRev *= devEffects.ticketRevMult
		TrafficSimulationService.generateTrips(agg, paxServed, TransitService.getTrafficReduction())
		TrafficSimulationService.setPaused(simSpeed <= 0)
		CitizenPresentationService.setPaused(simSpeed <= 0)

		-- 3c. Incidents + disasters (before services metrics need crime/fire counts)
		IncidentService.simulationTick()
		if day > ServiceConfig.EARLY_DISASTER_GRACE_DAYS then
			DisasterService.simulationTick(day)
		end

		-- 3d. Public services (coverage, waste, education, healthcare)
		local svcStats = PublicServiceService.simulationTick(
			agg,
			BuildingService.getBuildings(),
			happiness,
			IncidentService.getActiveCrimeCount(),
			IncidentService.getActiveFireCount()
		)
		-- Recycling priority districts boost processing
		local recycleBonus = DistrictService.getRecyclingPriorityBonus()
		if recycleBonus > 0 and svcStats.wasteBacklog > 0 then
			PublicServiceService.setWasteBacklog(math.max(0, svcStats.wasteBacklog * (1 - recycleBonus * 0.5)))
		end

		local utilStats = UtilityService.getStats()
		local trafficStats = TrafficSimulationService.getStats()
		local activeRoutes, _waiting, _transitCost, _paxTick = TransitService.getStatsExtras()

		local powerShare = if utilStats.power.connectedBuildings > 0
			then utilStats.power.supplied / math.max(utilStats.power.connectedBuildings, 1)
			else 1
		if utilStats.power.demand > 0 then
			powerShare = math.clamp(utilStats.power.supplied / utilStats.power.demand, 0, 1)
		end
		local waterShare = if utilStats.water.demand > 0
			then math.clamp(utilStats.water.supplied / utilStats.water.demand, 0, 1)
			else 1
		local sewageShare = if utilStats.sewage.demand > 0
			then math.clamp(utilStats.sewage.supplied / utilStats.sewage.demand, 0, 1)
			else 1

		agg.powerServedShare = powerShare
		agg.waterServedShare = waterShare
		agg.sewageServedShare = sewageShare

		-- 3e. Phase 9 economic modifiers, supply chain, trade, tourism
		EconomicPolicyService.tickEvents(day)
		local ecoMods = EconomicPolicyService.getModifiers()
		TradeService.setModifiers(ecoMods.tradeCapacityMult, ecoMods.importCostMult)
		TourismService.setTourismMult(ecoMods.tourismMult)
		if EnvironmentService and EnvironmentService.getTourismMult then
			TourismService.setWeatherMult(EnvironmentService.getTourismMult())
		end

		local activityAvg = BuildingService.getResidentialActivityFactor()
		-- Approximate industrial activity from utility-served share
		local indActivity = math.clamp((powerShare + waterShare) / 2, 0.2, 1)
		local shortage = SupplyChainService.simulationTick(
			agg.industrialJobsFilled,
			agg.commercialJobsFilled,
			indActivity,
			ecoMods.indProdMult,
			ecoMods.consumeMult
		)
		if ReleaseConfig.ENABLE_LOCAL_ECONOMY then
			local servedStops = TransitService.getServedStops()
			for _, stop in CitizenPresentationService.getRailConnections() do
				table.insert(servedStops, stop)
			end
			local localShortage = LocalEconomyService.step(BuildingService.getBuildings(), servedStops)
			shortage += (1 - shortage) * localShortage * 0.2
		end
		local exportRev, importCost = TradeService.simulationTick()
		local tradeStatsEarly = TradeService.getStats()
		local tourismRev = TourismService.simulationTick({
			happiness = HappinessService.get(),
			cleanliness = PublicServiceService.getCleanliness(),
			crimeRisk = PublicServiceService.getCrimeRisk(),
			congestion = trafficStats.overallCongestion,
			hasRegionalAccess = tradeStatsEarly.capacity > 0,
			educationLevel = PublicServiceService.getEducationLevel(),
		})

		-- 4. Demand from current city state
		local railStationsCount = 0
		local railFareTick, railBonusTick = 0, 0
		local railStats = { totalRidership = 0, totalDriverStops = 0, maxWaitingCommuters = 0, hasFreight = false }
		if ReleaseConfig.ENABLE_TRAINS then
			local okR, RailServiceR = pcall(function()
				return require(script.Parent.RailService)
			end)
			if okR and RailServiceR and RailServiceR.getStations then
				railStationsCount = #RailServiceR.getStations()
			end
			local okRS, RailSimR = pcall(function()
				return require(script.Parent.RailSimulationService)
			end)
			if okRS and RailSimR then
				if RailSimR.drainTickRevenue then
					railFareTick, railBonusTick = RailSimR.drainTickRevenue()
				end
				if RailSimR.getProgressionStats then
					railStats = RailSimR.getProgressionStats()
				end
			end
		end
		local taxRates = EconomyService.getTaxRates()
		demand = DemandService.compute(agg, happiness, taxRates, {
			congestion = trafficStats.overallCongestion,
			powerServedShare = powerShare,
			waterServedShare = waterShare,
			sewageServedShare = sewageShare,
			educationLevel = PublicServiceService.getEducationLevel(),
			cleanliness = PublicServiceService.getCleanliness(),
			crimeRisk = PublicServiceService.getCrimeRisk(),
			shortageSeverity = shortage,
			tourismAttractiveness = TourismService.getAttractiveness(),
			specialization = EconomicPolicyService.getSpecialization(),
			policyDemandRes = devEffects.demandResBonus,
			policyDemandCom = devEffects.demandComBonus,
			avgLandValue = LandValueService.getAverage(),
			activeTransitRoutes = activeRoutes,
			railStationsCount = railStationsCount,
			railRidershipRecent = railStats.totalRidership,
			hasFreightRail = railStats.hasFreight,
		})

		-- 5. Happiness (includes utility / traffic / transit / services)
		local utilPen, utilReasons = UtilityService.getHappinessPenalties()
		local svcPen, svcReasons = PublicServiceService.getHappinessPenalties()
		local wxHappy = 0
		if EnvironmentService and EnvironmentService.getHappinessDelta then
			wxHappy += EnvironmentService.getHappinessDelta()
		end
		if DisasterService and DisasterService.getActiveHappinessDelta then
			wxHappy += DisasterService.getActiveHappinessDelta()
		end
		happiness = HappinessService.compute(agg, taxRates, utilPen, utilReasons, {
			congestion = trafficStats.overallCongestion,
			activeTransitRoutes = activeRoutes,
			passengersServed = paxServed,
			servicePenalty = svcPen,
			serviceReasons = svcReasons,
			unemployment = agg.unemployment,
			tourismAttractiveness = TourismService.getAttractiveness(),
			weatherHappinessDelta = wxHappy,
			cleanliness = PublicServiceService.getCleanliness(),
			crimeRisk = PublicServiceService.getCrimeRisk(),
			policyHappinessDelta = devEffects.happinessDelta,
			fundingHappinessDelta = require(ReplicatedStorage.Shared.CityDashboardRules).fundingHappiness(
				svcStats.budgets,
				{
					Power = utilStats.power.facilityCount > 0,
					Water = utilStats.water.facilityCount + utilStats.sewage.facilityCount > 0,
					Transit = activeRoutes > 0,
					Safety = svcStats.fireStations + svcStats.policeStations > 0,
					Healthcare = svcStats.clinics + svcStats.hospitals > 0,
					Education = svcStats.schools > 0,
					Waste = svcStats.wasteFacilities > 0,
				}
			),
			educationLevel = PublicServiceService.getEducationLevel(),
			activeEvent = if DisasterService and DisasterService.getActive then DisasterService.getActive() else nil,
		})
		BuildingService.setContext(demand, happiness)

		-- 6. Land value (+ pollution scores for overlays)
		LandValueService.updateAll(
			BuildingService.getBuildings(),
			happiness,
			BuildingService.getBuildingAt,
			trafficStats.overallCongestion
		)
		agg.avgLandValue = LandValueService.getAverage()
		BuildingService.syncUtilityVisuals()

		-- 7. Budget exactly once (includes utility + transit + public services + Phase 9 + policies)
		local roadCount = RoadService.getRoadCount()
		local policyUpkeep = devEffects.upkeepFlat + devEffects.upkeepPerRes * agg.residentialBuildings
		local maint = BuildingService.getMaintenanceTotal() + policyUpkeep
		local resFactor = activityAvg
		EconomyService.applySimulationTick(
			agg,
			roadCount,
			maint,
			{
				power = powerMaint,
				water = waterMaint,
				sewage = sewageMaint,
			},
			resFactor,
			transitMaint,
			ticketRev,
			PublicServiceService.getMaintenanceByCategory(),
			{
				tourismRevenue = tourismRev,
				exportRevenue = exportRev,
				importCost = importCost,
				tourismMaintenance = TourismService.getMaintenance(),
				connectionMaintenance = TradeService.getMaintenance(),
				comTaxMult = ecoMods.comTaxMult,
				shortageSeverity = shortage,
				attractiveness = TourismService.getAttractiveness(),
				railTicketRevenue = railFareTick,
				driverBonusRevenue = railBonusTick,
			}
		)

		-- 8. Growth / upgrades (uses updated demand + services)
		BuildingService.growthTick()

		-- Population delta for UI
		local finalAgg = BuildingService.computeAggregates()
		lastPopulationDelta = finalAgg.population - previousPopulation
		previousPopulation = finalAgg.population
		EconomyService.setPopulation(finalAgg.population)
		EconomyService.setJobs(finalAgg.totalJobsFilled)

		-- 9. Progression milestones + City Rank cash awards (after world ready)
		local ProgressionService = require(script.Parent.ProgressionService)
		ProgressionService.checkMilestones()
		local rankState = computeCityLevel(finalAgg.population, roadCount, finalAgg.buildingCount, happiness)
		EconomicPolicyService.setCurrentCityLevel(rankState.level)
		if worldReady then
			EconomicPolicyService.checkRankUpGrant(
				rankState.level,
				function(rank: number, amount: number, title: string)
					EconomyService.addMoney(amount, string.format("Rank %d (%s) Grant", rank, title))
					if remotes and remotes.Notify then
						remotes.Notify:FireAllClients(
							string.format("Rank %d · %s: +$%d city grant", rank, title, amount),
							"success"
						)
					end
				end
			)
		end

		-- 9b. Pedestrian visuals (non-authoritative)
		CitizenPresentationService.syncFromAggregates(finalAgg)

		-- 9c. Phase 13 mega-project staging
		local okMega, MegaProjectService = pcall(function()
			return require(script.Parent.MegaProjectService)
		end)
		if okMega and MegaProjectService and MegaProjectService.simulationTick then
			MegaProjectService.simulationTick()
		end

		-- 9d. Phase 14 goals / city stage
		local okGoals, GoalService = pcall(function()
			return require(script.Parent.GoalService)
		end)
		if okGoals and GoalService and GoalService.simulationTick then
			GoalService.simulationTick()
		end

		-- 9e. Active rotating contracts
		local okContracts, ContractService = pcall(function()
			return require(script.Parent.ContractService)
		end)
		if okContracts and ContractService and ContractService.simulationTick then
			ContractService.simulationTick({
				population = finalAgg.population,
				happiness = happiness,
				stationsBuilt = railStationsCount,
				districtsConnectedByRail = math.min(
					railStationsCount,
					if countActiveTrains() > 0 then railStationsCount else 0
				),
				passengersCarried = railStats.totalRidership,
			})
		end

		-- 10. Day + environment weather + snapshot + events + history
		day += Config.DAYS_PER_TICK * math.max(simSpeed, 1)
		EnvironmentService.simulationTick(simSpeed, day)
		EnvironmentService.setPaused(simSpeed <= 0)
		StreetFurnitureService.ensureBuilt()
		local envSnap = EnvironmentService.getSnapshot()
		StreetFurnitureService.setLightsEnabled(envSnap.streetlightsOn)

		local snapshot = buildSnapshot()
		snapshot.environment = envSnap
		snapshot.happinessFactors = HappinessService.getFactors()
		if okGoals and GoalService then
			snapshot.goals = GoalService.getSnapshot()
			snapshot.cityStage = GoalService.getCityStage()
		end
		CityEventService.evaluate(snapshot)
		snapshot.cityEvents = CityEventService.getActive()
		snapshot.eventCenter = CityEventService.buildEventCenter(snapshot)
		pushHistorySample(snapshot)
		snapshot.history = history
		lastSnapshot = snapshot
		if remotes then
			remotes.CityStateUpdated:FireAllClients(snapshot)
		end
		if snapshot.aggregates and snapshot.aggregates.buildingCount >= 1 then
			local okRel, ReleaseAnalytics = pcall(function()
				return require(script.Parent.ReleaseAnalytics)
			end)
			if okRel and ReleaseAnalytics and ReleaseAnalytics.record then
				local owner = game:GetService("Players"):GetPlayers()[1]
				ReleaseAnalytics.record(owner, "FirstBuilding", true)
				if snapshot.aggregates.population >= 100 then
					ReleaseAnalytics.record(owner, "Pop100", true)
				end
			end
		end
	end)

	tickInProgress = false
	if not ok then
		warn("[SimulationService] Tick error:", err)
		local okRel, ReleaseAnalytics = pcall(function()
			return require(script.Parent.ReleaseAnalytics)
		end)
		if okRel and ReleaseAnalytics and ReleaseAnalytics.recordServerError then
			ReleaseAnalytics.recordServerError("SimulationTick")
		end
	end
end

function SimulationService.init(remoteMap: any)
	if initialized then
		warn("[SimulationService] init called twice — ignoring duplicate loop")
		return
	end
	initialized = true
	remotes = remoteMap
	simSpeed = Config.DEFAULT_SIM_SPEED
	day = 1
	running = true
	tickInProgress = false

	-- Services are initialized once, in dependency order, by init.server.
	-- Keeping the simulation bootstrap focused avoids duplicate listeners and
	-- duplicate background loops when each service already has its own init.
	tickId = 0
	beforeStreetChange = nil
	lastStreetReading = nil
	history = {}
	-- Utility / RoadNetwork / Traffic / Transit init from server bootstrap.

	task.spawn(function()
		while running do
			-- Wait scaled by speed: speed 2 → tick twice as often
			-- Does not accelerate physics, saves, or UI tweens — only sim tick cadence.
			local interval = Config.SIM_TICK_INTERVAL
			if simSpeed > 1 then
				interval = Config.SIM_TICK_INTERVAL / simSpeed
			end
			task.wait(math.max(0.5, interval))

			if not worldReady or simSpeed <= 0 then
				CitizenPresentationService.setPaused(true)
				TrafficSimulationService.setPaused(true)
				continue
			end

			SimulationService.runTick()
		end
	end)

	Log.debug(
		string.format(
			"[SimulationService] Phase 6 ticker armed (interval=%ds) — waiting for worldReady",
			Config.SIM_TICK_INTERVAL
		)
	)
end

function SimulationService.setWorldReady(ready: boolean)
	worldReady = ready
	if ready then
		Log.debug("[SimulationService] World ready — simulation active")
		broadcastState()
	else
		Log.debug("[SimulationService] World not ready — simulation paused")
	end
end

function SimulationService.isWorldReady(): boolean
	return worldReady
end

function SimulationService.setDay(value: number)
	if typeof(value) ~= "number" or value ~= value then
		return
	end
	day = math.max(1, math.floor(value))
end

function SimulationService.setSpeed(speed: number)
	speed = math.clamp(math.floor(speed), 0, 3)
	simSpeed = speed
	TrafficSimulationService.setPaused(speed <= 0)
	CitizenPresentationService.setPaused(speed <= 0)
	EnvironmentService.setPaused(speed <= 0)
	Log.debug("[SimulationService] Speed set to", simSpeed)
	if worldReady then
		broadcastState()
	end
end

function SimulationService.resetPhase6Transient()
	tickId = 0
	frontageVersion = -1 -- a new world can reuse an earlier graph version
	history = {}
	CityEventService.reset()
	CitizenPresentationService.clearAll()
	BuildingService.clearUtilityStress()
	IncidentService.clearAll()
	DisasterService.clearAll()
end

function SimulationService.getTickId(): number
	return tickId
end

function SimulationService.getSpeed(): number
	return simSpeed
end

function SimulationService.getDay(): number
	return day
end

function SimulationService.getCurrentCityLevel(): number
	local agg = BuildingService.computeAggregates()
	local roadCount = RoadService.getRoadCount()
	local lvl = computeCityLevel(agg.population, roadCount, agg.buildingCount, HappinessService.get())
	return lvl.level
end

function SimulationService.forceBroadcast()
	broadcastState()
end

function SimulationService.getState(): Types.CityStateSnapshot
	if lastSnapshot then
		-- Refresh money/speed which may change outside ticks
		lastSnapshot.money = EconomyService.getMoney()
		lastSnapshot.simSpeed = simSpeed
		lastSnapshot.day = day
		lastSnapshot.taxRates = EconomyService.getTaxRates()
		return lastSnapshot
	end
	return buildSnapshot()
end

function SimulationService.querySelection(x: number, z: number): Types.SelectionInfo
	x = math.floor(x)
	z = math.floor(z)
	local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
	if not GridUtil.inBounds(x, z) then
		return { kind = "empty", x = x, z = z, message = "Out of bounds" }
	end

	local ZoningService = require(script.Parent.ZoningService)
	local taxRates = EconomyService.getTaxRates()
	local localDistrict = if ReleaseConfig.ENABLE_LOCAL_ECONOMY then DistrictService.getDistrictAt(x, z) else nil

	local TransitServiceLocal = TransitService
	local busStop = TransitServiceLocal.getStopAt(x, z)
	if busStop then
		return {
			kind = "bus_stop",
			x = x,
			z = z,
			busStopId = busStop.id,
			displayName = "Bus Stop",
			maintenancePerTick = require(ReplicatedStorage.Shared.TrafficConfig).BUS_STOP_MAINTENANCE,
			message = string.format(
				"Stop %s — waiting ~%d — road (%d,%d)",
				busStop.id,
				math.floor(busStop.waiting + 0.5),
				busStop.roadX,
				busStop.roadZ
			),
		}
	end

	local civic = PublicServiceService.getCivicAt(x, z)
	if civic then
		local def = ServiceConfig.CIVIC[civic.kind]
		local effRadius = PublicServiceService.getEffectiveRadius(civic)
		local effCapacity = PublicServiceService.getEffectiveCapacity(civic)
		local effMaint = PublicServiceService.getEffectiveMaintenance(civic)
		return {
			kind = "civic",
			x = x,
			z = z,
			civicKind = civic.kind,
			civicId = civic.id,
			civicUpgrades = if civic.upgrades then table.clone(civic.upgrades) else nil,
			upgrades = civic.upgrades,
			disabledUpgrades = civic.disabledUpgrades,
			civicRadius = effRadius,
			civicCapacity = effCapacity,
			displayName = if def then def.displayName else civic.kind,
			maintenancePerTick = effMaint,
			message = string.format(
				"%s — %s — radius %d · cap %d · %s",
				if def then def.displayName else civic.kind,
				def and def.category or "?",
				effRadius,
				effCapacity,
				if civic.operational then "Operational" else "Offline"
			),
			serviceCoverage = {
				fire = PublicServiceService.isCovered("Fire", x, z),
				police = PublicServiceService.isCovered("Police", x, z),
				healthcare = PublicServiceService.isCovered("Healthcare", x, z),
				education = PublicServiceService.isCovered("Education", x, z),
				waste = PublicServiceService.isCovered("Waste", x, z),
			},
		}
	end

	local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
	local fac = UtilityService.getFacilityAt(x, z)
	if fac then
		local def = UtilityConfig.FACILITIES[fac.kind]
		return {
			kind = "utility_facility",
			x = x,
			z = z,
			facilityKind = fac.kind,
			facilityId = fac.id,
			upgrades = fac.upgrades,
			disabledUpgrades = fac.disabledUpgrades,
			utilityKind = fac.network,
			displayName = if def then def.displayName else fac.kind,
			maintenancePerTick = fac.maintenance,
			message = string.format(
				"%s — %s — prod/cap %.0f — %s",
				fac.network,
				fac.kind,
				fac.production,
				if fac.operational then "Operational" else "Offline"
			),
		}
	end

	local conduit = UtilityService.getConduitAt(x, z)
	if conduit then
		return {
			kind = "utility_conduit",
			x = x,
			z = z,
			utilityKind = conduit,
			displayName = conduit .. " conduit",
			maintenancePerTick = UtilityConfig.CONDUIT_MAINTENANCE,
			message = conduit .. " network segment",
		}
	end

	local bld = BuildingService.getBuildingAt(x, z)
	if bld then
		local roadAccess = BuildingService.hasRoadAccess(bld)
		local occPct = if bld.capacity > 0 then math.floor(100 * bld.occupied / bld.capacity + 0.5) else 0
		local maint = Config.BUILDING_MAINTENANCE[bld.level] or 0
		local estTax = 0
		if bld.zoneType == "Residential" and bld.operational then
			estTax = bld.occupied * Config.TAX_PER_RESIDENT * (taxRates.residential / 10)
		elseif bld.zoneType == "Commercial" and bld.operational then
			estTax = bld.occupied * Config.TAX_PER_COMMERCIAL_JOB * (taxRates.commercial / 10)
		elseif bld.zoneType == "Industrial" and bld.operational then
			estTax = bld.occupied * Config.TAX_PER_INDUSTRIAL_JOB * (taxRates.industrial / 10)
		end
		local BuildingDefs = require(ReplicatedStorage.Shared.BuildingDefs)
		local seed = bld.styleSeed or (bld.x * 73856093 + bld.z * 19349663)
		local lot = ZoningService.getZone(bld.x, bld.z)
		local niceName = if bld.largeBuilding
			then "Office Tower"
			elseif lot and lot.density == "Apartments" then "Neighborhood Apartments"
			else BuildingDefs.displayName(bld.zoneType, seed, bld.level)
		local stage = BuildingDefs.stageLabel(bld.level, bld.status, bld.upgradeProgress)
		local statusHelp = BuildingDefs.statusExplanation(bld.status)
		local utilMsg = ""
		if bld.utilities then
			local u = bld.utilities
			utilMsg = string.format(
				"\nPower: %s/%s (%.1f)  Water: %s/%s (%.1f)  Sewage: %s/%s (%.1f)\nActivity %.0f%%",
				if u.powerConnected then "conn" else "—",
				if u.powerSupplied then "ok" else "out",
				u.powerDemand,
				if u.waterConnected then "conn" else "—",
				if u.waterSupplied then "ok" else "out",
				u.waterDemand,
				if u.sewageConnected then "conn" else "—",
				if u.sewageCollected then "ok" else "out",
				u.sewageOutput,
				u.activityMultiplier * 100
			)
		end
		local dist = DistrictService.getDistrictAt(x, z)
		local districtMessage = ""
		if dist then
			districtMessage = string.format(
				"\nDistrict: %s · Theme: %s",
				dist.name,
				tostring(dist.policies.ArchTheme or "Traditional")
			)
		end
		local wealthTier = if bld.landValue >= 70 and bld.level >= 4
			then "Wealthy"
			elseif bld.landValue >= 45 or bld.level >= 2 then "Comfortable"
			else "Modest"
		local zoneTax = if bld.zoneType == "Residential"
			then taxRates.residential
			elseif bld.zoneType == "Commercial" then taxRates.commercial
			else taxRates.industrial
		local act = if bld.utilities then bld.utilities.activityMultiplier else 1
		local rentInfo = CityDemographicsRules.computeBuildingRentStatus(
			bld.landValue,
			bld.level,
			zoneTax,
			act,
			bld.occupied,
			bld.capacity,
			bld.pollutionScore
		)
		local levelLimit: number? = nil
		if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT and bld.zoneType == "Residential" then
			levelLimit = CityLotRules.levelLimit(if lot then lot.density else nil, true)
		end
		return {
			kind = "building",
			x = x,
			z = z,
			zoneType = bld.zoneType,
			building = bld,
			levelLimit = levelLimit,
			wealthTier = wealthTier,
			rentLabel = rentInfo.rentLabel,
			efficiencyPct = rentInfo.efficiencyPct,
			upgradeHint = rentInfo.upgradeHint,
			shopGoods = if ReleaseConfig.ENABLE_LOCAL_ECONOMY and bld.zoneType == "Commercial"
				then LocalEconomyService.getShopGoods(bld.id)
				else nil,
			landValue = bld.landValue,
			roadAccess = roadAccess,
			occupancyPercent = occPct,
			estimatedTaxPerTick = math.floor(estTax * 100) / 100,
			maintenancePerTick = maint,
			displayName = niceName,
			message = string.format(
				"%s — %s\nStage: %s\n%s%s\nWealth: %s · Rent: %s · Efficiency: %d%%\nNext Level: %s\nServices F:%s P:%s H:%s E:%s W:%s%s",
				niceName,
				bld.status,
				stage,
				statusHelp,
				utilMsg,
				wealthTier,
				rentInfo.rentLabel,
				rentInfo.efficiencyPct,
				rentInfo.upgradeHint,
				if PublicServiceService.isCovered("Fire", x, z) then "Y" else "N",
				if PublicServiceService.isCovered("Police", x, z) then "Y" else "N",
				if PublicServiceService.isCovered("Healthcare", x, z) then "Y" else "N",
				if PublicServiceService.isCovered("Education", x, z) then "Y" else "N",
				if PublicServiceService.isCovered("Waste", x, z) then "Y" else "N",
				districtMessage
			),
			utilities = bld.utilities,
			districtId = if dist then dist.id else nil,
			districtName = if dist then dist.name else nil,
			serviceCoverage = {
				fire = PublicServiceService.isCovered("Fire", x, z),
				police = PublicServiceService.isCovered("Police", x, z),
				healthcare = PublicServiceService.isCovered("Healthcare", x, z),
				education = PublicServiceService.isCovered("Education", x, z),
				waste = PublicServiceService.isCovered("Waste", x, z),
			},
		}
	end

	local TourismServiceLocal = require(script.Parent.TourismService)
	local attr = TourismServiceLocal.getAt(x, z)
	if attr then
		local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
		local def = EconomyConfig.ATTRACTIONS[attr.kind]
		return {
			kind = "attraction",
			x = x,
			z = z,
			displayName = if def then def.displayName else attr.kind,
			maintenancePerTick = if def then def.maintenance else 0,
			message = if def
				then string.format(
					"%s — attract %d · %s",
					def.displayName,
					def.attractiveness,
					if def.isHotel then def.rooms .. " rooms" else "sight"
				)
				else attr.kind,
		}
	end

	local TradeServiceLocal = require(script.Parent.TradeService)
	local gate = TradeServiceLocal.getAt(x, z)
	if gate then
		return {
			kind = "regional_gate",
			x = x,
			z = z,
			displayName = gate.kind .. " connection",
			message = string.format(
				"%s · cap %d · usage %.0f · %s",
				gate.kind,
				gate.capacity,
				gate.usage,
				if gate.operational then "Open" else "Closed"
			),
			maintenancePerTick = if gate.autoDetected
				then 0
				else require(ReplicatedStorage.Shared.EconomyConfig).CONNECTION_MAINTENANCE,
		}
	end

	if ReleaseConfig.ENABLE_STREETS_PILOT then
		if GridService.get(x, z).parking then
			local landscaping = require(script.Parent.LandscapingService)
			local access = landscaping.getParkingAccess(x, z)
			return {
				kind = "parking",
				x = x,
				z = z,
				displayName = "Parking lot",
				message = if not access
					then "No street access. Add a connecting local road."
					elseif landscaping.availableParking(GridUtil.cellKey(x, z)) then "Parking spaces available."
					else "Parking full. Add spaces or connect a bus stop.",
			}
		end
		if ReleaseConfig.ENABLE_TRAINS then
			local station, model = require(script.Parent.RailService).getStationAt(x, z)
			if station then
				local lines = if model then CitizenPresentationService.getRailDiagnostics(model) else {}
				return {
					kind = "rail_station",
					x = x,
					z = z,
					displayName = station,
					message = lines[1] or "No sampled passenger service. Connect this platform to another station.",
				}
			end
		end
	end

	if GridService.hasRoad(x, z) then
		local stats = RoadNetworkService.getSegmentStats(x, z)
		local RoadServiceLocal = require(script.Parent.RoadService)
		local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
		local rType = RoadServiceLocal.getRoadType(x, z)
		local def = RoadCatalog.get(rType)
		local TrafficControlService = require(script.Parent.TrafficControlService)
		local ctrl = TrafficControlService.getAt(x, z)
		local turnRule: string? = nil
		if ReleaseConfig.ENABLE_JUNCTION_RULES then
			turnRule = TrafficControlService.getTurnRule(x, z)
			if not turnRule and RoadNetworkService.canPostTurnRule(GridUtil.cellKey(x, z)) then
				turnRule = "AllTurns"
			end
		end
		local msg = string.format("%s — does not carry utilities", def.displayName)
		if stats then
			msg = string.format(
				"%s · Vehicles %d/%d · Congestion %d%% · Speed %.1f/%d · Deg %d",
				def.displayName,
				stats.vehicleCount,
				stats.capacity,
				stats.congestion,
				stats.avgSpeed,
				stats.speedLimit,
				stats.degree
			)
		end
		if ctrl then
			msg ..= " · " .. ctrl.kind
		end
		if ReleaseConfig.ENABLE_STREETS_PILOT then
			local queues = TrafficSimulationService.getStreetQueues(x, z)
			if #queues > 0 then
				msg ..= "\n" .. table.concat(queues, "\n") .. "\n" .. (if string.find(
						table.concat(queues, " "),
						"Downstream full",
						1,
						true
					)
					then "Check the next segment for a bottleneck."
					else "Compare stop signs and traffic lights at this junction.")
			end
		end

		return {
			kind = "road",
			districtId = if localDistrict then localDistrict.id else nil,
			districtName = if localDistrict then localDistrict.name else nil,
			x = x,
			z = z,
			roadAccess = true,
			displayName = def.displayName,
			message = msg,
			maintenancePerTick = def.maintenancePerCell,
			roadStats = stats,
			junctionTurnRule = turnRule,
		}
	end

	local zone = ZoningService.getZone(x, z)
	if zone then
		local lv =
			LandValueService.computeForCell(x, z, zone.zoneType, HappinessService.get(), BuildingService.getBuildingAt)
		local roadAccess = GridService.hasRoadAccess(x, z)
		return {
			kind = "zone",
			districtId = if localDistrict then localDistrict.id else nil,
			districtName = if localDistrict then localDistrict.name else nil,
			x = x,
			z = z,
			zoneType = zone.zoneType,
			landValue = lv,
			roadAccess = roadAccess,
			displayName = if zone.density == "Apartments"
				then "Apartment lot"
				elseif zone.density == "Detached" then "Detached home lot"
				else string.format("%s Zone", zone.zoneType),
			message = BuildingService.describeEmptyLot(x, z, zone.zoneType),
		}
	end

	if localDistrict then
		return { kind = "district", x = x, z = z, displayName = localDistrict.name, districtId = localDistrict.id }
	end
	return { kind = "empty", x = x, z = z, displayName = "Empty lot", message = "Empty lot" }
end

function SimulationService.stop()
	running = false
end

function SimulationService.isInitialized(): boolean
	return initialized
end

return SimulationService
