--!strict
--[[
	Per-building land value 0–100.
	Uses local neighborhood sampling (Chebyshev radius) — O(buildings * radius²),
	not O(buildings²).
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)

local LandValueService = {}

local avgLandValue = Config.LAND_VALUE_BASE
local minimum, maximum = nil :: number?, nil :: number?

function LandValueService.getRange(): (number?, number?)
	return minimum, maximum
end

local function clamp100(n: number): number
	if n ~= n or n == math.huge or n == -math.huge then
		return Config.LAND_VALUE_BASE
	end
	return math.clamp(math.floor(n + 0.5), 0, 100)
end

function LandValueService.init()
	minimum, maximum = nil, nil
	avgLandValue = Config.LAND_VALUE_BASE
	debugLog("[LandValueService] Ready")
end

function LandValueService.getAverage(): number
	return avgLandValue
end

--- Compute land value for one cell using building registry lookup.
function LandValueService.computeForCell(
	x: number,
	z: number,
	zoneType: Types.ZoneType?,
	happiness: number,
	getBuildingAt: (number, number) -> Types.BuildingData?,
	extras: {
		hasTransitNear: boolean?,
		railStationBonus: number?,
		localCongestion: number?,
		attractionBonus: number?,
		pollutionHint: number?,
	}?
): number
	local value = Config.LAND_VALUE_BASE

	if GridService.hasRoadAccess(x, z) or GridService.hasRoad(x, z) then
		value += Config.LAND_VALUE_ROAD_BONUS
	end

	value += happiness * Config.LAND_VALUE_HAPPINESS_WEIGHT
	if extras and extras.attractionBonus then
		value += extras.attractionBonus
	end
	if extras and extras.pollutionHint and extras.pollutionHint > 0 then
		local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
		value -= extras.pollutionHint * EconomyConfig.LAND_POLLUTION_HINT_PENALTY
	end

	local radius = Config.LAND_VALUE_NEIGHBOR_RADIUS
	local neighborDev = 0
	local mixed = false
	local abandonedNear = false

	for dx = -radius, radius do
		for dz = -radius, radius do
			if dx == 0 and dz == 0 then
				continue
			end
			local nx, nz = x + dx, z + dz
			if not GridUtil.inBounds(nx, nz) then
				continue
			end
			local b = getBuildingAt(nx, nz)
			if b then
				if b.status == "Abandoned" then
					abandonedNear = true
				elseif b.operational then
					neighborDev += 1
					if zoneType and b.zoneType ~= zoneType then
						mixed = true
					end
				end
			end
		end
	end

	value += math.min(neighborDev * Config.LAND_VALUE_NEIGHBOR_DEV_BONUS, Config.LAND_VALUE_NEIGHBOR_CAP)
	if mixed then
		value += Config.LAND_VALUE_MIXED_USE_BONUS
	end
	if abandonedNear then
		value -= Config.LAND_VALUE_ABANDONED_PENALTY
	end

	if extras and extras.hasTransitNear then
		value += SimulationConfig.LAND_VALUE_TRANSIT_BONUS
	end
	if extras and extras.railStationBonus and extras.railStationBonus > 0 then
		value += extras.railStationBonus
	end
	if extras and extras.localCongestion then
		value -= math.clamp(extras.localCongestion / 100, 0, 1) * SimulationConfig.LAND_VALUE_CONGESTION_PENALTY
	end

	return clamp100(value)
end

--- Update landValue on every building; returns city average.
function LandValueService.updateAll(
	buildings: { [string]: Types.BuildingData },
	happiness: number,
	getBuildingAt: (number, number) -> Types.BuildingData?,
	overallCongestion: number?
): number
	local TransitService = require(script.Parent.TransitService)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	local TourismService = require(script.Parent.TourismService)
	local EconomicPolicyService = require(script.Parent.EconomicPolicyService)
	local DistrictService = require(script.Parent.DistrictService)
	local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
	local okL, LandscapingService = pcall(function()
		return require(script.Parent.LandscapingService)
	end)
	local railAnchors: { { x: number, z: number, radius: number, bonus: number } } = {}
	local okRail, RailService = pcall(function()
		return require(script.Parent.RailService)
	end)
	if okRail and RailService and RailService.getStations then
		for _, stn in RailService.getStations() do
			local r, bonus = 4, 8
			if stn.kind == "Terminal" or stn.kind == "RailTerminal" then
				r, bonus = 8, 16
			elseif stn.kind == "Station" or stn.kind == "ThroughStation" or stn.kind == "RailThroughStation" then
				r, bonus = 6, 12
			end
			table.insert(railAnchors, { x = stn.anchorX, z = stn.anchorZ, radius = r, bonus = bonus })
		end
	end
	local congCity = overallCongestion or 0
	local pollutionHint = EconomicPolicyService.getModifiers().pollutionHint

	local sum = 0
	local count = 0
	local low, high = 100, 0
	for _, data in buildings do
		local nearTransit = TransitService.hasStopNear(data.x, data.z, SimulationConfig.LAND_VALUE_TRANSIT_RADIUS)
		local seg = RoadNetworkService.getSegmentStats(data.x, data.z)
		-- Prefer worst-case adjacent road congestion (order-independent on corners); fall back to city-wide
		local localCong = congCity
		if not seg then
			local maxCong: number? = nil
			for _, n in GridUtil.neighbors4(data.x, data.z) do
				local ns = RoadNetworkService.getSegmentStats(n.x, n.z)
				if ns and (maxCong == nil or ns.congestion > maxCong) then
					maxCong = ns.congestion
				end
			end
			if maxCong ~= nil then
				localCong = maxCong
			end
		else
			localCong = seg.congestion
		end

		local attractionBonus =
			TourismService.getAttractivenessNear(data.x, data.z, EconomyConfig.LAND_ATTRACTION_RADIUS)
		if data.zoneType == "Residential" then
			local policyValue = EconomicPolicyService.residentialPolicy(DistrictService.getDistrictAt(data.x, data.z))
			attractionBonus += policyValue
		end
		if okL and LandscapingService and LandscapingService.getGreenBonusNear then
			attractionBonus += LandscapingService.getGreenBonusNear(data.x, data.z, 3)
		end

		-- Local industrial density raises effective pollution near this lot (dist 1 full, dist 2 half weight)
		local localPollution = pollutionHint
		if data.zoneType == "Industrial" then
			localPollution += 0.15
		end
		for dx = -2, 2 do
			for dz = -2, 2 do
				if dx == 0 and dz == 0 then
					continue
				end
				local nb = getBuildingAt(data.x + dx, data.z + dz)
				if nb and nb.zoneType == "Industrial" then
					local dist = math.max(math.abs(dx), math.abs(dz))
					localPollution += if dist == 1 then 0.08 else 0.04
				end
			end
		end

		local railBonus = 0
		for _, anchor in railAnchors do
			local dist = math.max(math.abs(data.x - anchor.x), math.abs(data.z - anchor.z))
			if dist <= anchor.radius and anchor.bonus > railBonus then
				railBonus = anchor.bonus
			end
		end

		data.landValue = LandValueService.computeForCell(data.x, data.z, data.zoneType, happiness, getBuildingAt, {
			hasTransitNear = nearTransit,
			railStationBonus = railBonus,
			localCongestion = localCong,
			attractionBonus = attractionBonus,
			pollutionHint = localPollution,
		})
		-- Store for client pollution overlay (actual computed value)
		data.pollutionScore = math.clamp(localPollution, -0.2, 1.5)
		low, high = math.min(low, data.landValue), math.max(high, data.landValue)
		sum += data.landValue
		count += 1
	end
	minimum = if count > 0 then low else nil
	maximum = if count > 0 then high else nil
	avgLandValue = if count > 0 then clamp100(sum / count) else Config.LAND_VALUE_BASE
	return avgLandValue
end

return LandValueService
