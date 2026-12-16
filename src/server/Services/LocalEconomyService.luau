--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local ReleaseConfig = require(Shared.ReleaseConfig)
local GridUtil = require(Shared.GridUtil)
local Rules = require(Shared.LocalEconomyRules)
local RoadCatalog = require(Shared.RoadCatalog)
local Types = require(Shared.Types)

local BuildingService = require(script.Parent.BuildingService)
local DistrictService = require(script.Parent.DistrictService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local LandscapingService = require(script.Parent.LandscapingService)
local RoadService = require(script.Parent.RoadService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local TrafficSimulationService = require(script.Parent.TrafficSimulationService)

local LocalEconomyService = {}
local MAX_TRUCKS = 4
local ROUTE_SEARCHES_PER_TICK = 6
local SHOPS_CHECKED_PER_TICK = 12
local PRODUCERS_PER_SHOP = 3
local MAX_TRIP_TICKS = 36
local PRODUCER_CAPACITY = Rules.PRODUCER_CAPACITY
local SHOP_CAPACITY = Rules.SHOP_CAPACITY
local REORDER_AT = Rules.REORDER_AT
local LOAD_SIZE = 8
local MAX_ROUTE_CELLS = 160

type Inventory = {
	stock: number,
	outbound: number,
	received: number,
	sold: number,
	wait: number,
	soldNow: number,
	note: string?,
}
type Shipment = { source: string, shop: string, units: number, movingTicks: number, vehicle: string?, held: boolean? }

local inventories: { [string]: Inventory } = {}
local pending: { [string]: Shipment } = {}
local activeCount = 0
local tick = 0
local shopCursor = 0
local revision: number? = nil
local latestDistricts: { [string]: Types.DistrictEconomy } = {}
local latestShops: { [string]: Types.ShopGoods } = {}
local beforeDistricts: { [string]: Types.GoodsReading } = {}
local beforeShops: { [string]: Types.GoodsReading } = {}
local pendingDistricts: { [string]: boolean } = {}
local pendingShops: { [string]: boolean } = {}
local ledger = { opening = 0, produced = 0, dispatched = 0, delivered = 0, sold = 0, retired = 0, returned = 0 }

local function newInventory(stock: number): Inventory
	return { stock = stock, outbound = 0, received = 0, sold = 0, wait = 0, soldNow = 0 }
end

local function staffed(building: Types.BuildingData): boolean
	return building.operational and building.occupied > 0
end

local function roadAccess(building: Types.BuildingData): { Types.CellKey }
	local accesses = {}
	for _, cell in GridUtil.neighbors4(building.x, building.z) do
		if GridUtil.inBounds(cell.x, cell.z) and RoadService.hasRoad(cell.x, cell.z) then
			local road = RoadCatalog.get(RoadService.getRoadType(cell.x, cell.z))
			if road.allowsVehicles and road.allowsZoning then
				table.insert(accesses, GridUtil.cellKey(cell.x, cell.z))
			end
		end
	end
	return accesses
end

local function daytime(): boolean
	local phase = EnvironmentService.getDayPhase()
	return phase >= Rules.DELIVERY_OPEN_HOUR / 24 and phase < Rules.DELIVERY_CLOSE_HOUR / 24
end

local function deliveryRestricted(shop: Types.BuildingData): boolean
	local district = DistrictService.getDistrictAt(shop.x, shop.z)
	return district ~= nil and district.policies.DaytimeDeliveries == true
end

local function closeShipment(shipment: Shipment, arrived: boolean)
	if pending[shipment.shop] ~= shipment then
		return
	end
	pending[shipment.shop] = nil
	activeCount -= 1
	local source = inventories[shipment.source]
	source.outbound -= shipment.units
	local shop = BuildingService.getBuildingById(shipment.shop)
	local target = inventories[shipment.shop]
	if arrived and shop and shop.zoneType == "Commercial" and target then
		target.stock += shipment.units
		target.received += shipment.units
		target.note = nil
		ledger.delivered += shipment.units
	else
		source.stock += shipment.units
		ledger.returned += shipment.units
		if target then
			target.note = "Delivery returned to the producer. Check the road connection and delivery hours."
		end
	end
end

local function dispatch(source: Types.BuildingData, shop: Types.BuildingData, path: { Types.CellKey }): boolean
	local inventory = inventories[source.id]
	local target = inventories[shop.id]
	local units = math.min(LOAD_SIZE, inventory.stock, SHOP_CAPACITY - target.stock)
	if units <= 0 then
		return false
	end
	local shipment: Shipment = { source = source.id, shop = shop.id, units = units, movingTicks = 0 }
	local destination = path[#path]
	if #path > 1 then
		local vehicle = TrafficSimulationService.spawnVehicle(path, "delivery", {
			localFreightAccess = function(current, nextKey)
				local shopDistrict = DistrictService.getDistrictAt(shop.x, shop.z)
				local nextDistrictId = DistrictService.getDistrictIdAtKey(nextKey)
				local enterDistrict = nextDistrictId ~= nil
					and nextDistrictId ~= DistrictService.getDistrictIdAtKey(current)
				local entry = if enterDistrict and nextDistrictId
					then DistrictService.getDistrict(nextDistrictId)
					else nil
				local restricted = (entry and entry.policies.DaytimeDeliveries)
					or (nextKey == destination and shopDistrict and shopDistrict.policies.DaytimeDeliveries)
				shipment.held = restricted == true and not daytime()
				return not shipment.held
			end,
		})
		if not vehicle then
			return false
		end
		shipment.vehicle = vehicle
		local watching = TrafficSimulationService.watchCitizenVehicle(vehicle, function(arrived)
			closeShipment(shipment, arrived)
		end)
		if not watching then
			TrafficSimulationService.despawnVehicle(vehicle, true)
			return false
		end
	end
	pending[shop.id] = shipment
	activeCount += 1
	inventory.stock -= units
	inventory.outbound += units
	ledger.dispatched += units
	if #path == 1 then
		closeShipment(shipment, true)
	end
	return true
end

function LocalEconomyService.markChange(districtId: string?)
	if not ReleaseConfig.ENABLE_LOCAL_ECONOMY then
		return
	end
	for id, report in latestDistricts do
		if districtId == nil or districtId == id then
			beforeDistricts[id] = report.reading
			pendingDistricts[id] = true
		end
	end
	for id, report in latestShops do
		local building = BuildingService.getBuildingById(id)
		local district = if building then DistrictService.getDistrictAt(building.x, building.z) else nil
		if districtId == nil or (district and district.id == districtId) then
			beforeShops[id] = report.reading
			pendingShops[id] = true
		end
	end
end

local function deliveryProblem(shop: Types.BuildingData, inv: Inventory): string
	local incoming = pending[shop.id]
	if incoming then
		return if incoming.held
			then "Truck held at a daylight delivery boundary. Adjust the district delivery hours or wait until 06:00."
			else "Delivery on the road. Keep the route to the shop open."
	end
	if not staffed(shop) then
		if shop.status == "NoRoad" then
			return "Shop frontage is disconnected. Add a drivable street beside the shop."
		end
		return "Shop inactive. Check jobs, utilities and road frontage."
	end
	if inv.stock > REORDER_AT then
		return "Stock is available for customers."
	end
	if deliveryRestricted(shop) and not daytime() then
		return "Daytime delivery policy is holding dispatch until 06:00. Open all hours to allow delivery now."
	end
	return inv.note or "Restock queued. Check again after the next simulation tick."
end

local function summarize(
	buildings: { [string]: Types.BuildingData },
	stops: { Types.GridCoord },
	shops: { Types.BuildingData }
)
	local districts: { [string]: Types.DistrictEconomy } = {}
	local shopReports: { [string]: Types.ShopGoods } = {}
	local covered: { [Types.CellKey]: boolean } = {}
	for _, stop in stops do
		for x = stop.x - 4, stop.x + 4 do
			for z = stop.z - 4, stop.z + 4 do
				if math.abs(stop.x - x) + math.abs(stop.z - z) <= 4 then
					covered[GridUtil.cellKey(x, z)] = true
				end
			end
		end
	end
	for _, district in DistrictService.getDistricts() do
		districts[district.id] = {
			occupiedHomes = 0,
			residents = 0,
			jobs = 0,
			servedHomes = 0,
			shops = 0,
			unitsSoldLastTick = 0,
			curbPotential = 0,
			reading = { stock = 0, lowShops = 0, waitTicks = 0 },
			problem = "No active shops. Zone commercial lots with street access.",
		}
	end
	for key in RoadService.getGraph() do
		local id = DistrictService.getDistrictIdAtKey(key)
		local report = if id then districts[id] else nil
		if report then
			local x, z = GridUtil.parseKey(key)
			report.curbPotential += LandscapingService.getBaseCurbCapacity(x, z)
		end
	end
	for _, shop in shops do
		local i = inventories[shop.id]
		local report: Types.ShopGoods = {
			reading = {
				stock = i.stock,
				lowShops = if staffed(shop) and i.stock <= REORDER_AT then 1 else 0,
				waitTicks = i.wait,
			},
			received = i.received,
			sold = i.sold,
			incoming = if pending[shop.id] then pending[shop.id].units else 0,
			problem = deliveryProblem(shop, i),
		}
		shopReports[shop.id] = report
	end
	local worst: { [string]: number } = {}
	for _, building in buildings do
		local key = GridUtil.cellKey(building.x, building.z)
		local id = DistrictService.getDistrictIdAtKey(key)
		local district = if id then districts[id] else nil
		if not district or not id then
			continue
		end
		if building.zoneType == "Residential" and building.occupied > 0 then
			district.occupiedHomes += 1
			district.residents += building.occupied
			if covered[key] then
				district.servedHomes += 1
			end
		elseif building.zoneType ~= "Residential" then
			district.jobs += building.occupied
			local report = shopReports[building.id]
			if report and staffed(building) then
				district.shops += 1
				district.unitsSoldLastTick += inventories[building.id].soldNow
				district.reading.stock += report.reading.stock
				district.reading.lowShops += report.reading.lowShops
				district.reading.waitTicks += report.reading.waitTicks
				local priority = report.reading.lowShops * 1000 + report.reading.waitTicks
				if priority > (worst[id] or -1) then
					worst[id] = priority
					district.problem = report.problem
				end
			end
		end
	end
	for id, district in districts do
		local policies = DistrictService.getDistrict(id)
		district.reading.curbSpaces = if policies and policies.policies.ClearCurbParking
			then 0
			else district.curbPotential
		if district.shops > 0 then
			district.reading.waitTicks /= district.shops
		end
	end
	latestDistricts, latestShops = districts, shopReports
	table.clear(pendingDistricts)
	table.clear(pendingShops)
end

function LocalEconomyService.step(buildings: { [string]: Types.BuildingData }, stops: { Types.GridCoord }): number
	if not ReleaseConfig.ENABLE_LOCAL_ECONOMY then
		return 0
	end
	tick += 1
	local version = RoadNetworkService.getGraphVersion()
	if revision ~= nil and revision ~= version then
		LocalEconomyService.markChange(nil)
	end
	revision = version
	for _, shipment in pending do
		if not shipment.held then
			shipment.movingTicks += 1
		end
		if not buildings[shipment.shop] or shipment.movingTicks >= MAX_TRIP_TICKS then
			if shipment.vehicle then
				TrafficSimulationService.despawnVehicle(shipment.vehicle, true)
			end
			closeShipment(shipment, false)
		end
	end
	for id, inv in inventories do
		if not buildings[id] and inv.outbound == 0 then
			ledger.retired += inv.stock
			inventories[id] = nil
			beforeShops[id] = nil
		end
	end
	local producers, shops = {}, {}
	local wanted, sold = 0, 0
	for id, building in buildings do
		if building.zoneType == "Residential" then
			continue
		end
		local inventory = inventories[id] or newInventory(0)
		inventories[id] = inventory
		if building.zoneType == "Industrial" then
			if staffed(building) then
				local units = math.min(
					PRODUCER_CAPACITY - inventory.stock - inventory.outbound,
					math.clamp(math.ceil(building.occupied / 4), 1, 4)
				)
				inventory.stock += units
				ledger.produced += units
				table.insert(producers, building)
			end
		else
			table.insert(shops, building)
			inventory.soldNow = 0
			if staffed(building) then
				local units = math.clamp(math.ceil(building.occupied / 10), 1, 2)
				local served = math.min(inventory.stock, units)
				wanted += units
				sold += served
				inventory.stock -= served
				inventory.sold += served
				inventory.soldNow = served
				inventory.wait = if inventory.stock <= REORDER_AT then inventory.wait + 1 else 0
			else
				inventory.wait = 0
			end
		end
	end
	ledger.sold += sold
	local function byId(a: Types.BuildingData, b: Types.BuildingData): boolean
		return a.id < b.id
	end
	table.sort(producers, byId)
	table.sort(shops, byId)
	local searches = 0
	for _ = 1, math.min(#shops, SHOPS_CHECKED_PER_TICK) do
		if searches >= ROUTE_SEARCHES_PER_TICK then
			break
		end
		shopCursor = (shopCursor % #shops) + 1
		local shop = shops[shopCursor]
		local target = inventories[shop.id]
		if
			pending[shop.id]
			or not staffed(shop)
			or target.stock > REORDER_AT
			or (deliveryRestricted(shop) and not daytime())
		then
			continue
		end
		local targets = roadAccess(shop)
		if #targets == 0 then
			target.note = "Shop has no freight frontage. Connect it to a drivable local road."
		elseif #producers == 0 then
			target.note = "No staffed producer. Connect and supply an industrial lot with workers."
		elseif activeCount >= MAX_TRUCKS then
			target.note = "Restock queued behind other deliveries. Check again next tick."
		else
			target.note = "No stock at the producers checked. Let staffed industry build up inventory."
			local sent = false
			for offset = 1, math.min(PRODUCERS_PER_SHOP, #producers) do
				local source = producers[(tick + offset - 2) % #producers + 1]
				if inventories[source.id].stock == 0 then
					continue
				end
				target.note = "No open route found from a stocked producer. Check road connections and junction turns."
				for _, from in roadAccess(source) do
					for _, to in targets do
						if searches >= ROUTE_SEARCHES_PER_TICK then
							break
						end
						searches += 1
						local route = RoadNetworkService.findPathKeys(from, to)
						if route and #route <= MAX_ROUTE_CELLS then
							sent = dispatch(source, shop, route)
							target.note = if sent
								then nil
								else "Road or vehicle capacity is busy. Let traffic clear for the next dispatch."
							break
						end
					end
					if sent or searches >= ROUTE_SEARCHES_PER_TICK then
						break
					end
				end
				if sent or searches >= ROUTE_SEARCHES_PER_TICK then
					break
				end
			end
		end
	end
	summarize(buildings, stops, shops)
	return if wanted > 0 then 1 - sold / wanted else 0
end

function LocalEconomyService.getDistrictEconomy(): { [string]: Types.DistrictEconomy }
	local result = {}
	for id, report in latestDistricts do
		local copy = table.clone(report)
		copy.before = beforeDistricts[id]
		copy.collecting = pendingDistricts[id]
		result[id] = copy
	end
	return result
end

function LocalEconomyService.getShopGoods(id: string): Types.ShopGoods?
	local report = latestShops[id]
	if not report then
		return nil
	end
	local copy = table.clone(report)
	copy.before = beforeShops[id]
	copy.collecting = pendingShops[id]
	return copy
end

function LocalEconomyService.getLedger(): { [string]: number }
	local totals = table.clone(ledger) :: { [string]: number }
	totals.stock, totals.inTransit, totals.trucks = 0, 0, activeCount
	for _, inv in inventories do
		totals.stock += inv.stock
		totals.inTransit += inv.outbound
	end
	return totals
end

function LocalEconomyService.exportState(): { Types.LocalStock }?
	local rows = {}
	for id, inv in inventories do
		-- Vehicles are transient. On reload the producer can dispatch this cargo again.
		local units = inv.stock + inv.outbound
		if units > 0 and BuildingService.getBuildingById(id) then
			table.insert(rows, { id = id, units = units })
		end
	end
	return if #rows > 0 then rows else nil
end

function LocalEconomyService.restoreState(rows: { Types.LocalStock }?)
	table.clear(inventories)
	table.clear(pending)
	table.clear(latestDistricts)
	table.clear(latestShops)
	table.clear(beforeDistricts)
	table.clear(beforeShops)
	table.clear(pendingDistricts)
	table.clear(pendingShops)
	tick, activeCount, shopCursor, revision = 0, 0, 0, nil
	ledger = { opening = 0, produced = 0, dispatched = 0, delivered = 0, sold = 0, retired = 0, returned = 0 }
	for _, row in rows or {} do
		if BuildingService.getBuildingById(row.id) then
			inventories[row.id] = newInventory(row.units)
			ledger.opening += row.units
		end
	end
end

return LocalEconomyService
