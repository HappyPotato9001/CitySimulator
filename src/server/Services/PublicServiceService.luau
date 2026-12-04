--!strict
--[[
	Phase 7 — civic buildings, coverage caches, education/healthcare/waste metrics,
	service budgets. Server-authoritative placement.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)

local PublicServiceService = {}

local civics: { [string]: Types.CivicBuildingData } = {}
local byCell: { [Types.CellKey]: string } = {}
local models: { [string]: Model } = {}
local nextId = 1

local budgets: Types.ServiceBudgets = {
	Fire = ServiceConfig.BUDGET_DEFAULT,
	Police = ServiceConfig.BUDGET_DEFAULT,
	Healthcare = ServiceConfig.BUDGET_DEFAULT,
	Education = ServiceConfig.BUDGET_DEFAULT,
	Waste = ServiceConfig.BUDGET_DEFAULT,
}

local healthcareQuality = 55
local educationLevel = 40
local cleanliness = 70
local crimeRisk = 25
local wasteBacklog = 0

-- Coverage cache: cellKey → true for each service category
local coverFire: { [Types.CellKey]: boolean } = {}
local coverPolice: { [Types.CellKey]: boolean } = {}
local coverHealth: { [Types.CellKey]: boolean } = {}
local coverEdu: { [Types.CellKey]: boolean } = {}
local coverWaste: { [Types.CellKey]: boolean } = {}
local coverageDirty = true

local lastStats: Types.PublicServiceStats? = nil
local beforeDemolish: ((string) -> ())? = nil

function PublicServiceService.setBeforeDemolish(callback: (string) -> ())
	beforeDemolish = callback
end

local function folder(): Folder
	return MapService.getFolder(ServiceConfig.FOLDER_SERVICES)
end

local function budgetFor(category: Types.ServiceBudgetKey): number
	local b = budgets[category]
	return math.clamp(b or 1, ServiceConfig.BUDGET_MIN, ServiceConfig.BUDGET_MAX)
end

local Architecture = require(script.Parent.Architecture)

local function createModel(data: Types.CivicBuildingData): Model
	local def = ServiceConfig.CIVIC[data.kind]
	assert(def, "Unknown civic kind")
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.id

	local y = Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET
	local center = GridUtil.gridToWorld(data.x, data.z, y + def.height / 2)

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = true
	body.Material = Enum.Material.SmoothPlastic
	body.Color = if data.operational then def.color else def.color:Lerp(Color3.new(0.3, 0.3, 0.3), 0.5)
	body.Size = Vector3.new(Config.GRID_SIZE * 0.85, def.height, Config.GRID_SIZE * 0.85)
	body.CFrame = CFrame.new(center)
	body:SetAttribute("CivicId", data.id)
	body:SetAttribute("CivicKind", data.kind)
	body:SetAttribute("GridX", data.x)
	body:SetAttribute("GridZ", data.z)
	body.Parent = model

	local roof = Instance.new("Part")
	roof.Name = "Roof"
	roof.Anchored = true
	roof.CanCollide = false
	roof.Material = Enum.Material.Metal
	roof.Color = def.color:Lerp(Color3.new(0, 0, 0), 0.25)
	roof.Size = Vector3.new(Config.GRID_SIZE * 0.9, 0.4, Config.GRID_SIZE * 0.9)
	roof.Position = center + Vector3.new(0, def.height / 2 + 0.2, 0)
	roof.Parent = model

	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Anchored = true
	accent.CanCollide = false
	accent.Material = Enum.Material.Neon
	accent.Color = def.color:Lerp(Color3.new(1, 1, 1), 0.35)
	accent.Size = Vector3.new(Config.GRID_SIZE * 0.3, 0.5, 0.15)
	accent.Position = center + Vector3.new(0, -def.height * 0.15, Config.GRID_SIZE * 0.45)
	accent.Parent = model

	model.PrimaryPart = body
	model:SetAttribute("CivicId", data.id)
	model:SetAttribute("CivicKind", data.kind)
	model:SetAttribute("DisplayName", def.displayName)
	Architecture.decorate(model, body, data.kind, def.displayName, data.x, data.z, 1, 1)
	Architecture.addEntrance(model, body, "civic:" .. data.id, def.displayName, def.category, data.x, data.z, function()
		return if data.operational then "Service operational" else "Service unavailable"
	end)
	model.Parent = folder()
	return model
end

local function markCoverageDirty()
	coverageDirty = true
end

local function paintCoverage(store: { [Types.CellKey]: boolean }, ox: number, oz: number, radius: number)
	for dx = -radius, radius do
		for dz = -radius, radius do
			local x, z = ox + dx, oz + dz
			if GridUtil.inBounds(x, z) then
				store[GridUtil.cellKey(x, z)] = true
			end
		end
	end
end

local function rebuildCoverage()
	coverFire = {}
	coverPolice = {}
	coverHealth = {}
	coverEdu = {}
	coverWaste = {}
	for _, c in civics do
		if not c.operational then
			continue
		end
		local def = ServiceConfig.CIVIC[c.kind]
		if not def then
			continue
		end
		local rad = math.floor(def.radius * (0.7 + 0.3 * budgetFor(def.category)))
		if def.category == "Fire" then
			paintCoverage(coverFire, c.x, c.z, rad)
		elseif def.category == "Police" then
			paintCoverage(coverPolice, c.x, c.z, rad)
		elseif def.category == "Healthcare" then
			paintCoverage(coverHealth, c.x, c.z, rad)
		elseif def.category == "Education" then
			paintCoverage(coverEdu, c.x, c.z, rad)
		elseif def.category == "Waste" then
			paintCoverage(coverWaste, c.x, c.z, rad)
		end
	end
	coverageDirty = false
end

local function ensureCoverage()
	if coverageDirty then
		rebuildCoverage()
	end
end

local initialized = false
function PublicServiceService.init()
	if initialized then
		return
	end
	initialized = true
	folder()
	print("[PublicServiceService] Ready")
end

function PublicServiceService.getBudgets(): Types.ServiceBudgets
	return {
		Fire = budgets.Fire,
		Police = budgets.Police,
		Healthcare = budgets.Healthcare,
		Education = budgets.Education,
		Waste = budgets.Waste,
	}
end

function PublicServiceService.setBudget(key: string, value: number): (boolean, string?, Types.ServiceBudgets?)
	if key ~= "Fire" and key ~= "Police" and key ~= "Healthcare" and key ~= "Education" and key ~= "Waste" then
		return false, "Invalid budget key", nil
	end
	if typeof(value) ~= "number" or value ~= value then
		return false, "Invalid budget value", nil
	end
	budgets[key :: Types.ServiceBudgetKey] = math.clamp(value, ServiceConfig.BUDGET_MIN, ServiceConfig.BUDGET_MAX)
	markCoverageDirty()
	return true, "Budget updated", PublicServiceService.getBudgets()
end

function PublicServiceService.setBudgets(raw: Types.ServiceBudgets?)
	if not raw then
		return
	end
	for _, k in ServiceConfig.BUDGET_KEYS do
		if typeof(raw[k]) == "number" then
			budgets[k] = math.clamp(raw[k], ServiceConfig.BUDGET_MIN, ServiceConfig.BUDGET_MAX)
		end
	end
	markCoverageDirty()
end

function PublicServiceService.getCivicAt(x: number, z: number): Types.CivicBuildingData?
	local id = byCell[GridUtil.cellKey(x, z)]
	return if id then civics[id] else nil
end

function PublicServiceService.getCivics(): { [string]: Types.CivicBuildingData }
	return civics
end

function PublicServiceService.isCovered(category: string, x: number, z: number): boolean
	ensureCoverage()
	local key = GridUtil.cellKey(x, z)
	if category == "Fire" then
		return coverFire[key] == true
	elseif category == "Police" then
		return coverPolice[key] == true
	elseif category == "Healthcare" then
		return coverHealth[key] == true
	elseif category == "Education" then
		return coverEdu[key] == true
	elseif category == "Waste" then
		return coverWaste[key] == true
	end
	return false
end

function PublicServiceService.findNearestStation(
	category: Types.ServiceBudgetKey,
	x: number,
	z: number
): Types.CivicBuildingData?
	local best: Types.CivicBuildingData? = nil
	local bestDist = math.huge
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def and def.category == category and c.operational then
			local d = math.max(math.abs(c.x - x), math.abs(c.z - z))
			if d < bestDist then
				bestDist = d
				best = c
			end
		end
	end
	return best
end

--- Spawn civic without charging (mega-project completion).
function PublicServiceService.spawnCompleted(kind: string, x: number, z: number): boolean
	local def = ServiceConfig.CIVIC[kind]
	if not def then
		return false
	end
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) or GridService.hasRoad(x, z) then
		return false
	end
	local key = GridUtil.cellKey(x, z)
	if byCell[key] then
		return false
	end
	local occ = GridService.get(x, z)
	if occ.buildingId and not string.find(occ.buildingId, "mega", 1, true) then
		return false
	end
	local id = string.format("svc%d", nextId)
	nextId += 1
	local data: Types.CivicBuildingData = {
		id = id,
		kind = kind :: Types.CivicKind,
		x = x,
		z = z,
		operational = true,
		staffed = true,
	}
	civics[id] = data
	byCell[key] = id
	models[id] = createModel(data)
	GridService.setBuilding(x, z, id)
	markCoverageDirty()
	return true
end

function PublicServiceService.placeCivic(player: Player, kind: string, x: number, z: number): Types.ActionResult
	local def = ServiceConfig.CIVIC[kind]
	if not def then
		return { ok = false, message = "Unknown civic building" }
	end
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	if GridService.hasRoad(x, z) or GridService.hasBuilding(x, z) then
		return { ok = false, message = "Cell occupied" }
	end
	if byCell[GridUtil.cellKey(x, z)] then
		return { ok = false, message = "Service already here" }
	end
	-- Utility facilities check
	local UtilityService = require(script.Parent.UtilityService)
	if UtilityService.getFacilityAt(x, z) or UtilityService.getConduitAt(x, z) then
		return { ok = false, message = "Utilities occupy this cell" }
	end
	if not GridService.hasRoadAccess(x, z) then
		return { ok = false, message = "Needs adjacent road access" }
	end
	if not EconomyService.canAfford(def.cost) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end
	if not EconomyService.trySpend(def.cost, def.displayName) then
		return { ok = false, message = "Payment failed", cost = def.cost }
	end

	if not PublicServiceService.spawnCompleted(kind, x, z) then
		EconomyService.refund(def.cost, "Civic place failed")
		return { ok = false, message = "Could not place civic" }
	end

	return {
		ok = true,
		message = def.displayName .. " built",
		cost = def.cost,
		money = EconomyService.getMoney(),
	}
end

function PublicServiceService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local key = GridUtil.cellKey(x, z)
	local id = byCell[key]
	if not id then
		return nil
	end
	if beforeDemolish then
		beforeDemolish(id)
	end
	local data = civics[id]
	local def = if data then ServiceConfig.CIVIC[data.kind] else nil
	if models[id] then
		Architecture.destroy(models[id])
	end
	civics[id] = nil
	models[id] = nil
	byCell[key] = nil
	local occ = GridService.get(x, z)
	if occ.buildingId == id then
		GridService.setBuilding(x, z, nil)
	end
	markCoverageDirty()
	if doRefund and def then
		EconomyService.refund(math.floor(def.cost * 0.35), "Service demolition refund")
	end
	return { ok = true, message = "Service removed", money = EconomyService.getMoney() }
end

function PublicServiceService.getMaintenanceByCategory(): { [string]: number }
	local out = {
		Fire = 0,
		Police = 0,
		Healthcare = 0,
		Education = 0,
		Waste = 0,
	}
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def and c.operational then
			out[def.category] += def.maintenance * budgetFor(def.category)
		end
	end
	return out
end

function PublicServiceService.getTotalMaintenance(): number
	local sum = 0
	for _, v in PublicServiceService.getMaintenanceByCategory() do
		sum += v
	end
	return sum
end

function PublicServiceService.getEducationLevel(): number
	return educationLevel
end

function PublicServiceService.getHealthcareQuality(): number
	return healthcareQuality
end

function PublicServiceService.getCleanliness(): number
	return cleanliness
end

function PublicServiceService.getCrimeRisk(): number
	return crimeRisk
end

function PublicServiceService.getWasteBacklog(): number
	return wasteBacklog
end

function PublicServiceService.setWasteBacklog(v: number)
	wasteBacklog = math.max(0, v)
end

--- Effective response capacity factor for a category (budget + station count).
function PublicServiceService.getEffectiveness(category: Types.ServiceBudgetKey): number
	local n = 0
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def and def.category == category and c.operational then
			n += 1
		end
	end
	if n == 0 then
		return 0
	end
	return math.clamp(budgetFor(category) * math.min(1.2, 0.5 + n * 0.25), 0, 1.5)
end

local function coverageShare(store: { [Types.CellKey]: boolean }, buildings: { [string]: Types.BuildingData }): number
	local total = 0
	local covered = 0
	for _, b in buildings do
		total += 1
		if store[GridUtil.cellKey(b.x, b.z)] then
			covered += 1
		end
	end
	if total == 0 then
		return 1
	end
	return covered / total
end

function PublicServiceService.simulationTick(
	agg: Types.CityAggregates,
	buildings: { [string]: Types.BuildingData },
	happiness: number,
	activeCrime: number,
	activeFires: number
): Types.PublicServiceStats
	ensureCoverage()

	local fireShare = coverageShare(coverFire, buildings)
	local policeShare = coverageShare(coverPolice, buildings)
	local healthShare = coverageShare(coverHealth, buildings)
	local eduShare = coverageShare(coverEdu, buildings)
	local wasteShare = coverageShare(coverWaste, buildings)

	-- Capacities
	local healthCap = 0
	local eduCap = 0
	local wasteCap = 0
	local recycleCap = 0
	local counts = {
		fire = 0,
		police = 0,
		clinic = 0,
		hospital = 0,
		school = 0,
		waste = 0,
	}
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if not def or not c.operational then
			continue
		end
		local eff = budgetFor(def.category)
		if def.category == "Fire" then
			counts.fire += 1
		elseif def.category == "Police" then
			counts.police += 1
		elseif def.category == "Healthcare" then
			healthCap += def.capacity * eff
			if c.kind == "Hospital" then
				counts.hospital += 1
			else
				counts.clinic += 1
			end
		elseif def.category == "Education" then
			eduCap += def.capacity * eff
			counts.school += 1
		elseif def.category == "Waste" then
			wasteCap += def.capacity * eff
			counts.waste += 1
			if c.kind == "RecyclingCenter" then
				recycleCap += def.capacity * ServiceConfig.RECYCLE_EFFICIENCY * eff
			end
		end
	end

	local healthNeed = agg.population * ServiceConfig.HEALTH_NEED_PER_POP
	local eduNeed = agg.population * ServiceConfig.EDU_NEED_PER_POP
	local wasteGen = agg.population * ServiceConfig.WASTE_PER_RESIDENT
		+ agg.totalJobsFilled * ServiceConfig.WASTE_PER_JOB

	local healthRatio = if healthNeed > 0 then math.clamp(healthCap / healthNeed, 0, 1.5) else 1
	local eduRatio = if eduNeed > 0 then math.clamp(eduCap / eduNeed, 0, 1.5) else 0.5

	local recycle = math.min(wasteGen, recycleCap)
	local remaining = math.max(0, wasteGen - recycle)
	local processed = math.min(remaining + wasteBacklog, wasteCap) + recycle
	wasteBacklog = math.max(0, wasteBacklog + wasteGen - processed)

	local healthTarget = math.clamp(35 + healthRatio * 50 + healthShare * 15, 0, 100)
	local eduTarget = math.clamp(20 + eduRatio * 55 + eduShare * 20, 0, 100)
	local cleanTarget = math.clamp(90 - wasteBacklog * 0.8 - (1 - wasteShare) * 25, 0, 100)

	local unempRatio = if agg.availableWorkers > 0 then agg.unemployment / agg.availableWorkers else 0
	local crimeTarget = math.clamp(
		15
			+ unempRatio * 40 * ServiceConfig.CRIME_UNEMPLOYMENT_WEIGHT * 100
			+ (1 - happiness / 100) * 30 * ServiceConfig.CRIME_HAPPINESS_WEIGHT
			+ (1 - policeShare) * 25
			+ activeCrime * 4,
		5,
		95
	)

	local hs = ServiceConfig.HEALTHCARE_SMOOTHING
	local es = ServiceConfig.EDUCATION_SMOOTHING
	local cs = ServiceConfig.CLEANLINESS_SMOOTHING
	healthcareQuality = healthcareQuality * (1 - hs) + healthTarget * hs
	educationLevel = educationLevel * (1 - es) + eduTarget * es
	cleanliness = cleanliness * (1 - cs) + cleanTarget * cs
	crimeRisk = crimeRisk * 0.7 + crimeTarget * 0.3

	-- Understaffed when budget very low
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def then
			c.staffed = budgetFor(def.category) >= 0.65
			c.operational = c.staffed and GridService.hasRoadAccess(c.x, c.z)
		end
	end
	markCoverageDirty()
	ensureCoverage()

	local maintCats = PublicServiceService.getMaintenanceByCategory()
	local totalMaint = 0
	for _, v in maintCats do
		totalMaint += v
	end

	lastStats = {
		fireCoverageShare = fireShare,
		policeCoverageShare = policeShare,
		healthcareCoverageShare = healthShare,
		educationCoverageShare = eduShare,
		wasteCoverageShare = wasteShare,
		healthcareQuality = math.floor(healthcareQuality + 0.5),
		educationLevel = math.floor(educationLevel + 0.5),
		cleanliness = math.floor(cleanliness + 0.5),
		crimeRisk = math.floor(crimeRisk + 0.5),
		wasteGenerated = math.floor(wasteGen * 10) / 10,
		wasteProcessed = math.floor(processed * 10) / 10,
		wasteBacklog = math.floor(wasteBacklog * 10) / 10,
		activeIncidents = activeFires + activeCrime,
		fireStations = counts.fire,
		policeStations = counts.police,
		clinics = counts.clinic,
		hospitals = counts.hospital,
		schools = counts.school,
		wasteFacilities = counts.waste,
		serviceMaintenance = math.floor(totalMaint * 100) / 100,
		budgets = PublicServiceService.getBudgets(),
	}
	return lastStats
end

function PublicServiceService.getStats(): Types.PublicServiceStats
	if lastStats then
		return lastStats
	end
	return {
		fireCoverageShare = 0,
		policeCoverageShare = 0,
		healthcareCoverageShare = 0,
		educationCoverageShare = 0,
		wasteCoverageShare = 0,
		healthcareQuality = math.floor(healthcareQuality + 0.5),
		educationLevel = math.floor(educationLevel + 0.5),
		cleanliness = math.floor(cleanliness + 0.5),
		crimeRisk = math.floor(crimeRisk + 0.5),
		wasteGenerated = 0,
		wasteProcessed = 0,
		wasteBacklog = wasteBacklog,
		activeIncidents = 0,
		fireStations = 0,
		policeStations = 0,
		clinics = 0,
		hospitals = 0,
		schools = 0,
		wasteFacilities = 0,
		serviceMaintenance = 0,
		budgets = PublicServiceService.getBudgets(),
	}
end

function PublicServiceService.getHappinessPenalties(): (number, { string })
	local pen = 0
	local reasons = {}
	local s = PublicServiceService.getStats()
	if s.healthcareQuality < 40 and s.healthcareQuality < 55 then
		local p = (40 - s.healthcareQuality) / 40 * ServiceConfig.HAPPINESS_HEALTH_WEIGHT
		pen += p
		table.insert(reasons, "Inadequate healthcare")
	end
	if s.educationLevel < 35 then
		pen += (35 - s.educationLevel) / 35 * ServiceConfig.HAPPINESS_EDU_WEIGHT
		table.insert(reasons, "Education shortages")
	end
	if s.cleanliness < 45 then
		pen += (45 - s.cleanliness) / 45 * ServiceConfig.HAPPINESS_WASTE_WEIGHT
		table.insert(reasons, "Poor waste management")
	end
	if s.crimeRisk > 55 then
		pen += (s.crimeRisk - 55) / 45 * ServiceConfig.HAPPINESS_CRIME_WEIGHT
		table.insert(reasons, "Elevated crime risk")
	end
	return pen, reasons
end

function PublicServiceService.exportState(): {
	budgets: Types.ServiceBudgets,
	civic: { { id: string, kind: Types.CivicKind, x: number, z: number } },
	wasteBacklog: number,
}
	local list = {}
	for _, c in civics do
		table.insert(list, { id = c.id, kind = c.kind, x = c.x, z = c.z })
	end
	return {
		budgets = PublicServiceService.getBudgets(),
		civic = list,
		wasteBacklog = wasteBacklog,
	}
end

function PublicServiceService.restoreCivic(raw: { id: string, kind: string, x: number, z: number }): boolean
	if not ServiceConfig.CIVIC[raw.kind] then
		return false
	end
	local x, z = math.floor(raw.x), math.floor(raw.z)
	if not GridUtil.inBounds(x, z) then
		return false
	end
	local id = raw.id
	local data: Types.CivicBuildingData = {
		id = id,
		kind = raw.kind :: Types.CivicKind,
		x = x,
		z = z,
		operational = true,
		staffed = true,
	}
	civics[id] = data
	byCell[GridUtil.cellKey(x, z)] = id
	models[id] = createModel(data)
	local num = tonumber(string.match(id, "%d+"))
	if num and num >= nextId then
		nextId = num + 1
	end
	markCoverageDirty()
	return true
end

function PublicServiceService.clearAll()
	for _, m in models do
		Architecture.destroy(m)
	end
	civics = {}
	byCell = {}
	models = {}
	nextId = 1
	wasteBacklog = 0
	healthcareQuality = 55
	educationLevel = 40
	cleanliness = 70
	crimeRisk = 25
	budgets = {
		Fire = ServiceConfig.BUDGET_DEFAULT,
		Police = ServiceConfig.BUDGET_DEFAULT,
		Healthcare = ServiceConfig.BUDGET_DEFAULT,
		Education = ServiceConfig.BUDGET_DEFAULT,
		Waste = ServiceConfig.BUDGET_DEFAULT,
	}
	markCoverageDirty()
	lastStats = nil
end

return PublicServiceService
