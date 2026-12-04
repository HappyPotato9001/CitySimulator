--!strict
--[[
	Phase 9 — attractions, hotels, aggregate tourist simulation.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)

local TourismService = {}
local Architecture = require(script.Parent.Architecture)

type Attraction = {
	id: string,
	kind: string,
	x: number,
	z: number,
	operational: boolean,
	model: Model?,
}

local attractions: { [string]: Attraction } = {}
local nextId = 1
local lastArrivals = 0
local lastSpending = 0
local lastOccupancy = 0
local lastUtilization = 0
local tourismMult = 1
local weatherMult = 1
local attractivenessScore = 0
local beforeDemolish: ((string) -> ())? = nil

function TourismService.setBeforeDemolish(callback: (string) -> ())
	beforeDemolish = callback
end

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(EconomyConfig.FOLDER_ATTRACTIONS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = EconomyConfig.FOLDER_ATTRACTIONS
	f.Parent = city
	return f
end

local function createVisual(data: Attraction): Model
	local def = EconomyConfig.ATTRACTIONS[data.kind]
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.id
	local size = if def then def.size else Vector3.new(5, 4, 5)
	local color = if def then def.color else Color3.fromRGB(150, 150, 150)
	local y = Config.MAP_HEIGHT + size.Y / 2
	local pos = GridUtil.gridToWorld(data.x, data.z, y)

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color
	body.Size = size
	body.Position = pos
	body.Parent = model

	if def and def.isHotel then
		local roof = Instance.new("Part")
		roof.Name = "Roof"
		roof.Anchored = true
		roof.CanCollide = false
		roof.Material = Enum.Material.Slate
		roof.Color = Color3.fromRGB(90, 70, 60)
		roof.Size = Vector3.new(size.X * 1.05, 0.6, size.Z * 1.05)
		roof.Position = pos + Vector3.new(0, size.Y / 2 + 0.3, 0)
		roof.Parent = model
	end

	model.PrimaryPart = body
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("AttractionKind", data.kind)
	model:SetAttribute("AttractionId", data.id)
	Architecture.decorate(
		model,
		body,
		if data.kind == "CityPark" then "Park" else data.kind,
		if def then def.displayName else data.kind,
		data.x,
		data.z,
		1,
		1
	)
	if data.kind ~= "CityPark" then
		Architecture.addEntrance(
			model,
			body,
			"attraction:" .. data.id,
			if def then def.displayName else data.kind,
			"Atrium",
			data.x,
			data.z,
			function()
				return if data.operational then "Open" else "Closed"
			end
		)
	end
	model.Parent = folder()
	return model
end

function TourismService.init()
	folder()
	attractions = {}
	nextId = 1
	lastArrivals = 0
	lastSpending = 0
	lastOccupancy = 0
	lastUtilization = 0
	tourismMult = 1
	weatherMult = 1
	attractivenessScore = 0
	print("[TourismService] Ready")
end

function TourismService.setTourismMult(m: number)
	tourismMult = math.max(0.2, m)
end

--- Multiplicative weather/policy layer (combined with setTourismMult).
function TourismService.setWeatherMult(m: number)
	weatherMult = math.clamp(m, 0.2, 1.5)
end

--- Spawn attraction without charging (mega-project completion / restore helpers).
function TourismService.spawnCompleted(kind: string, x: number, z: number): boolean
	x, z = math.floor(x), math.floor(z)
	local def = EconomyConfig.ATTRACTIONS[kind]
	if not def or not GridUtil.inBounds(x, z) then
		return false
	end
	if GridService.hasRoad(x, z) then
		return false
	end
	-- Allow overwriting mega site markers
	local occ = GridService.get(x, z)
	if occ.buildingId and not string.find(occ.buildingId, "mega", 1, true) then
		return false
	end
	for _, a in attractions do
		if a.x == x and a.z == z then
			return false
		end
	end
	local id = "attr" .. tostring(nextId)
	nextId += 1
	local data: Attraction = {
		id = id,
		kind = kind,
		x = x,
		z = z,
		operational = true,
		model = nil,
	}
	data.model = createVisual(data)
	attractions[id] = data
	GridService.setBuilding(x, z, id)
	return true
end

function TourismService.place(player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	local def = EconomyConfig.ATTRACTIONS[kind]
	if not def then
		return { ok = false, message = "Unknown attraction" }
	end
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	if GridService.hasBuilding(x, z) or GridService.hasRoad(x, z) then
		return { ok = false, message = "Cell occupied" }
	end
	for _, a in attractions do
		if a.x == x and a.z == z then
			return { ok = false, message = "Already an attraction here" }
		end
	end
	if not GridService.hasRoadAccess(x, z) then
		return { ok = false, message = "Needs road access" }
	end
	if not EconomyService.canAfford(def.cost) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end
	if not EconomyService.trySpend(def.cost, def.displayName) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end

	if not TourismService.spawnCompleted(kind, x, z) then
		EconomyService.refund(def.cost, "Attraction place failed")
		return { ok = false, message = "Could not place attraction" }
	end
	return { ok = true, message = def.displayName .. " opened", cost = def.cost, money = EconomyService.getMoney() }
end

function TourismService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	for id, a in attractions do
		if a.x == x and a.z == z then
			if beforeDemolish then
				beforeDemolish(id)
			end
			local def = EconomyConfig.ATTRACTIONS[a.kind]
			if a.model then
				Architecture.destroy(a.model)
			end
			attractions[id] = nil
			GridService.setBuilding(x, z, nil)
			if doRefund and def then
				EconomyService.refund(math.floor(def.cost * 0.25), "Attraction refund")
			end
			return { ok = true, message = "Attraction removed", money = EconomyService.getMoney() }
		end
	end
	return nil
end

function TourismService.getMaintenance(): number
	local sum = 0
	for _, a in attractions do
		local def = EconomyConfig.ATTRACTIONS[a.kind]
		if def and a.operational then
			sum += def.maintenance
		end
	end
	return sum
end

function TourismService.getAttractivenessNear(x: number, z: number, radius: number): number
	local bonus = 0
	for _, a in attractions do
		if a.operational then
			local dx, dz = a.x - x, a.z - z
			if dx * dx + dz * dz <= radius * radius then
				local def = EconomyConfig.ATTRACTIONS[a.kind]
				if def then
					bonus += if def.isHotel then EconomyConfig.LAND_HOTEL_BONUS else EconomyConfig.LAND_ATTRACTION_BONUS
				end
			end
		end
	end
	return bonus
end

--- Aggregate tourist arrivals & spending. Returns tourism income (applied by EconomyService).
function TourismService.simulationTick(ctx: {
	happiness: number,
	cleanliness: number,
	crimeRisk: number,
	congestion: number,
	hasRegionalAccess: boolean,
	educationLevel: number?,
}): number
	local attrSum = 0
	local visitorCap = 0
	local rooms = 0
	for _, a in attractions do
		if a.operational then
			local def = EconomyConfig.ATTRACTIONS[a.kind]
			if def then
				attrSum += def.attractiveness
				visitorCap += def.visitorCapacity
				rooms += def.rooms
			end
		end
	end
	attractivenessScore = attrSum

	local safety = math.clamp(1 - (ctx.crimeRisk or 0), 0, 1)
	local clean = math.clamp(ctx.cleanliness or 0.7, 0, 1)
	local congPen = math.clamp((ctx.congestion or 0) / 100, 0, 1) * EconomyConfig.CONGESTION_PENALTY
	local access = if ctx.hasRegionalAccess then EconomyConfig.REGIONAL_ACCESS_BONUS else 0
	local happyFactor = math.clamp((ctx.happiness or 50) / 100, 0.3, 1.2)

	local rawArrivals = EconomyConfig.BASE_TOURIST_ARRIVALS
		+ attrSum * EconomyConfig.ATTRACTIVENESS_TO_ARRIVALS
		+ access
	rawArrivals *= tourismMult * weatherMult * happyFactor
	rawArrivals *= (1 + safety * EconomyConfig.SAFETY_WEIGHT + clean * EconomyConfig.CLEANLINESS_WEIGHT)
	rawArrivals *= (1 - congPen)

	local cap = math.max(visitorCap, rooms * 1.2, 10)
	lastArrivals = math.clamp(math.floor(rawArrivals + 0.5), 0, math.min(cap, EconomyConfig.MAX_TOURISTS_AGGREGATE))

	local overnight = if rooms > 0 then math.min(lastArrivals, rooms) else 0
	lastOccupancy = if rooms > 0 then overnight / rooms else 0
	lastUtilization = if visitorCap > 0
		then math.min(1, lastArrivals / visitorCap)
		else (if attrSum > 0 then 0.5 else 0)

	local spend = lastArrivals * EconomyConfig.SPEND_PER_TOURIST
	spend += overnight * EconomyConfig.SPEND_PER_TOURIST * (EconomyConfig.HOTEL_SPEND_MULT - 1)
	lastSpending = spend
	return spend
end

function TourismService.getStats(): Types.TourismStats
	local hotels, sights = 0, 0
	local rooms = 0
	for _, a in attractions do
		local def = EconomyConfig.ATTRACTIONS[a.kind]
		if def then
			if def.isHotel then
				hotels += 1
				rooms += def.rooms
			else
				sights += 1
			end
		end
	end
	return {
		arrivals = lastArrivals,
		spending = math.floor(lastSpending * 100) / 100,
		hotelOccupancy = math.floor(lastOccupancy * 100),
		attractionUtilization = math.floor(lastUtilization * 100),
		attractiveness = attractivenessScore,
		hotelCount = hotels,
		attractionCount = sights,
		roomCapacity = rooms,
		maintenance = TourismService.getMaintenance(),
		note = if attractivenessScore <= 0
			then "Build parks, museums, or hotels to attract visitors"
			else string.format("%d visitors · hotels %d%% full", lastArrivals, math.floor(lastOccupancy * 100)),
	}
end

function TourismService.getLastSpending(): number
	return lastSpending
end

function TourismService.getAttractiveness(): number
	return attractivenessScore
end

function TourismService.getAt(x: number, z: number): Attraction?
	for _, a in attractions do
		if a.x == x and a.z == z then
			return a
		end
	end
	return nil
end

function TourismService.exportState(): { { id: string, kind: string, x: number, z: number } }
	local list = {}
	for _, a in attractions do
		table.insert(list, { id = a.id, kind = a.kind, x = a.x, z = a.z })
	end
	return list
end

function TourismService.restoreState(list: { any }?, nextCounter: number?)
	TourismService.clearAll()
	if typeof(nextCounter) == "number" then
		nextId = math.max(1, math.floor(nextCounter))
	end
	if typeof(list) ~= "table" then
		return
	end
	for _, raw in list do
		if typeof(raw) == "table" and EconomyConfig.ATTRACTIONS[raw.kind] then
			local x, z = math.floor(raw.x), math.floor(raw.z)
			if GridUtil.inBounds(x, z) then
				local id = if typeof(raw.id) == "string" then raw.id else ("attr" .. tostring(nextId))
				nextId += 1
				local data: Attraction = {
					id = id,
					kind = raw.kind,
					x = x,
					z = z,
					operational = true,
					model = nil,
				}
				data.model = createVisual(data)
				attractions[id] = data
				GridService.setBuilding(x, z, id)
			end
		end
	end
end

function TourismService.clearAll()
	for _, a in attractions do
		if a.model then
			Architecture.destroy(a.model)
		end
		GridService.setBuilding(a.x, a.z, nil)
	end
	attractions = {}
end

function TourismService.getNextId(): number
	return nextId
end

function TourismService.setNextId(n: number)
	nextId = math.max(1, math.floor(n))
end

return TourismService
