--!strict
--[[
	Centralized validation / migration for city save blobs.
]]

local Config = require(script.Parent.Config)
local EmergencyBondRules = require(script.Parent.EmergencyBondRules)
local SaveConfig = require(script.Parent.SaveConfig)
local LocalEconomyRules = require(script.Parent.LocalEconomyRules)
local JunctionRules = require(script.Parent.JunctionRules)
local ReleaseConfig = require(script.Parent.ReleaseConfig)
local UtilityConfig = require(script.Parent.UtilityConfig)
local LargeBuildingRules = require(script.Parent.LargeBuildingRules)
local RailSaveRules = require(script.Parent.RailSaveRules)
local Types = require(script.Parent.Types)

local okUpg, ServiceUpgradeRules = pcall(function()
	return require(script.Parent.ServiceUpgradeRules)
end)
local okDev, CityDevelopmentRules = pcall(function()
	return require(script.Parent.CityDevelopmentRules)
end)

local SaveValidator = {}

local VALID_ZONES: { [string]: boolean } = {
	Residential = true,
	Commercial = true,
	Industrial = true,
}

local VALID_STATUS: { [string]: boolean } = {
	Ok = true,
	NoRoad = true,
	NoPower = true,
	NoWater = true,
	NoSewage = true,
	NoDemand = true,
	Vacant = true,
	Abandoned = true,
}

local function clampInt(n: any, lo: number, hi: number, fallback: number): number
	if typeof(n) ~= "number" or n ~= n then
		return fallback
	end
	return math.clamp(math.floor(n), lo, hi)
end

local function clampNum(n: any, lo: number, hi: number, fallback: number): number
	if typeof(n) ~= "number" or n ~= n then
		return fallback
	end
	return math.clamp(n, lo, hi)
end

local function truncateUtf8(value: string, maxCharacters: number): string?
	local length = utf8.len(value)
	if not length then
		return nil
	end
	if length <= maxCharacters then
		return value
	end
	local nextCharacter = utf8.offset(value, maxCharacters + 1)
	return if nextCharacter then string.sub(value, 1, nextCharacter - 1) else value
end

local function inMap(x: number, z: number): boolean
	return x >= 0 and z >= 0 and x < Config.MAP_CELLS and z < Config.MAP_CELLS
end

-- Default settings for new cities and saves missing a settings table.
-- visualQuality is left nil when unset so runtime consumers default to Medium (2)
-- while allowing a brand-new mobile city to select Low (1) once client-side without
-- overwriting any explicitly saved visualQuality (1, 2, or 3).
local function defaultSettings(): Types.PlayerSettings
	return {
		uiSounds = false,
		reducedMotion = false,
		tooltips = true,
		cameraSpeed = 1,
		maxVehicleVisuals = 80,
		tutorialSkipped = false,
		tutorialStep = 0,
		visualQuality = nil,
		dayNightEnabled = true,
		weatherEnabled = true,
		streetFurniture = true,
		ambientAudio = false,
	}
end

function SaveValidator.createEmpty(ownerUserId: number, cityName: string?): Types.SaveBlobV1
	local now = os.time()
	return {
		schemaVersion = SaveConfig.LEGACY_SCHEMA_VERSION,
		cityName = cityName or "New City",
		ownerUserId = ownerUserId,
		createdAt = now,
		savedAt = now,
		playtimeSeconds = 0,
		meta = {
			gameVersion = ReleaseConfig.VERSION,
			day = 1,
			simSpeed = 1,
			counters = { building = 1, facility = 1, busStop = 1, busRoute = 1 },
		},
		economy = {
			money = Config.STARTING_MONEY,
			taxRates = {
				residential = Config.DEFAULT_TAX_RESIDENTIAL,
				commercial = Config.DEFAULT_TAX_COMMERCIAL,
				industrial = Config.DEFAULT_TAX_INDUSTRIAL,
			},
		},
		progression = {
			unlockedMilestones = {},
			tutorialStep = 0,
			tutorialComplete = false,
			tutorialSkipped = false,
			settings = defaultSettings(),
			claimedGoals = {},
		},
		roads = {},
		zones = {},
		utilities = {
			conduits = { Power = {}, Water = {}, Sewage = {} },
			facilities = {},
		},
		buildings = {},
		transit = { stops = {}, routes = {} },
		services = {
			budgets = {
				Power = 1,
				Water = 1,
				Transit = 1,
				Fire = 1,
				Police = 1,
				Healthcare = 1,
				Education = 1,
				Waste = 1,
			},
			civic = {},
		},
		districts = {},
		wasteBacklog = 0,
		terrain = {},
		trafficControls = {},
		economyPolicy = { specialization = "Balanced" },
		resourceStocks = nil,
		tradeState = { connections = {}, autoTrade = true, nextId = 1 },
		attractions = {},
		attractionNextId = 1,
		environment = nil,
		megaProjects = {},
		megaNextId = 1,
		landscaping = {},
	}
end

local function defaultServiceBudgets()
	return {
		Power = 1,
		Water = 1,
		Transit = 1,
		Fire = 1,
		Police = 1,
		Healthcare = 1,
		Education = 1,
		Waste = 1,
	}
end

--- Migrate older schemas toward current (v1 → v2 adds Phase 7 fields).
function SaveValidator.migrate(raw: any, maxSupportedVersion: number?): (Types.SaveBlobV1?, string?)
	if typeof(raw) ~= "table" then
		return nil, "Save is not a table"
	end
	local version = raw.schemaVersion
	if typeof(version) ~= "number" then
		return nil, "Missing schemaVersion"
	end
	local supportedVersion = maxSupportedVersion or SaveConfig.SCHEMA_VERSION
	if version > supportedVersion then
		return nil, string.format("Save schema %d is newer than supported %d", version, supportedVersion)
	end
	if version < 1 or version % 1 ~= 0 then
		return nil, "Unsupported schema version"
	end
	if version < 5 then
		-- v1-v4 remain their original format. The optional tower metadata is
		-- accepted only in an explicitly versioned v5 blob.
		raw.schemaVersion = 4
	end
	if version < 2 then
		if typeof(raw.services) ~= "table" then
			raw.services = {
				budgets = defaultServiceBudgets(),
				civic = {},
			}
		else
			if typeof(raw.services.budgets) ~= "table" then
				raw.services.budgets = defaultServiceBudgets()
			end
			if typeof(raw.services.civic) ~= "table" then
				raw.services.civic = {}
			end
		end
		if typeof(raw.districts) ~= "table" then
			raw.districts = {}
		end
		if typeof(raw.wasteBacklog) ~= "number" then
			raw.wasteBacklog = 0
		end
		raw.schemaVersion = 2
	end
	if version < 3 then
		if typeof(raw.terrain) ~= "table" then
			raw.terrain = {}
		end
		if typeof(raw.trafficControls) ~= "table" then
			raw.trafficControls = {}
		end
		raw.schemaVersion = 3
	end
	if version < 4 then
		if typeof(raw.economyPolicy) ~= "table" then
			raw.economyPolicy = { specialization = "Balanced" }
		end
		if typeof(raw.resourceStocks) ~= "table" then
			raw.resourceStocks = nil -- SupplyChainService will init defaults
		end
		if typeof(raw.tradeState) ~= "table" then
			raw.tradeState = { connections = {}, autoTrade = true, nextId = 1 }
		end
		if typeof(raw.attractions) ~= "table" then
			raw.attractions = {}
		end
		raw.attractionNextId = if typeof(raw.attractionNextId) == "number" then raw.attractionNextId else 1
		raw.schemaVersion = 4
	end
	return raw :: Types.SaveBlobV1, nil
end

function SaveValidator.containsLargeBuildings(buildings: { any }): boolean
	for _, building in buildings do
		if typeof(building) == "table" and building.largeBuilding ~= nil then
			return true
		end
	end
	return false
end

function SaveValidator.schemaVersionForBuildings(buildings: { any }): number
	return if SaveValidator.containsLargeBuildings(buildings) then 5 else SaveConfig.LEGACY_SCHEMA_VERSION
end

function SaveValidator.canLoadLargeBuildings(buildings: { any }, featureEnabled: boolean): boolean
	return featureEnabled or not SaveValidator.containsLargeBuildings(buildings)
end

function SaveValidator.containsRailData(rail: any): boolean
	return RailSaveRules.hasRailData(rail)
end

function SaveValidator.canLoadRail(rail: any, featureEnabled: boolean): boolean
	return RailSaveRules.canLoadRail(rail, featureEnabled)
end

function SaveValidator.schemaVersionForBlob(buildings: { any }, rail: any): number
	if RailSaveRules.hasRailData(rail) then
		return SaveConfig.SCHEMA_VERSION
	end
	return SaveValidator.schemaVersionForBuildings(buildings)
end

function SaveValidator.validate(raw: any, expectedOwner: number?): (Types.SaveBlobV1?, { string })
	local issues: { string } = {}
	local originalVersion = if typeof(raw) == "table" then raw.schemaVersion else nil
	local migrated, migErr = SaveValidator.migrate(raw)
	if not migrated then
		return nil, { migErr or "Migration failed" }
	end

	local blob = migrated
	if expectedOwner and blob.ownerUserId ~= expectedOwner then
		table.insert(issues, "Owner mismatch")
		return nil, issues
	end

	local sourceVersion = migrated.schemaVersion
	blob.schemaVersion = sourceVersion
	local safeCityName = if typeof(blob.cityName) == "string" then truncateUtf8(blob.cityName, 40) else nil
	blob.cityName = if safeCityName and safeCityName ~= "" then safeCityName else "City"
	blob.ownerUserId = clampInt(blob.ownerUserId, 1, 2 ^ 53, expectedOwner or 1)
	blob.createdAt = clampInt(blob.createdAt, 0, 4_000_000_000, os.time())
	blob.savedAt = clampInt(blob.savedAt, 0, 4_000_000_000, os.time())
	blob.playtimeSeconds = clampInt(blob.playtimeSeconds, 0, 1_000_000_000, 0)

	if typeof(blob.meta) ~= "table" then
		blob.meta = {
			gameVersion = ReleaseConfig.VERSION,
			day = 1,
			simSpeed = 1,
			counters = { building = 1, facility = 1, busStop = 1, busRoute = 1 },
		}
	end
	if typeof(blob.meta.gameVersion) ~= "string" or #blob.meta.gameVersion > 32 then
		blob.meta.gameVersion = ReleaseConfig.VERSION
	end
	blob.meta.day = clampInt(blob.meta.day, 1, 1_000_000, 1)
	blob.meta.simSpeed = clampInt(blob.meta.simSpeed, 0, 3, 1)
	if typeof(blob.meta.counters) ~= "table" then
		blob.meta.counters = { building = 1, facility = 1, busStop = 1, busRoute = 1 }
	end
	blob.meta.counters.building = clampInt(blob.meta.counters.building, 1, 1_000_000, 1)
	blob.meta.counters.facility = clampInt(blob.meta.counters.facility, 1, 1_000_000, 1)
	blob.meta.counters.busStop = clampInt(blob.meta.counters.busStop, 1, 1_000_000, 1)
	blob.meta.counters.busRoute = clampInt(blob.meta.counters.busRoute, 1, 1_000_000, 1)

	if typeof(blob.economy) ~= "table" then
		table.insert(issues, "Missing economy — rejected")
		return nil, issues
	end
	blob.economy.money = clampInt(blob.economy.money, SaveConfig.MIN_MONEY, SaveConfig.MAX_MONEY, Config.STARTING_MONEY)
	if typeof(blob.economy.taxRates) ~= "table" then
		blob.economy.taxRates = {
			residential = Config.DEFAULT_TAX_RESIDENTIAL,
			commercial = Config.DEFAULT_TAX_COMMERCIAL,
			industrial = Config.DEFAULT_TAX_INDUSTRIAL,
		}
	else
		blob.economy.taxRates.residential = clampInt(
			blob.economy.taxRates.residential,
			Config.TAX_RATE_MIN,
			Config.TAX_RATE_MAX,
			Config.DEFAULT_TAX_RESIDENTIAL
		)
		blob.economy.taxRates.commercial = clampInt(
			blob.economy.taxRates.commercial,
			Config.TAX_RATE_MIN,
			Config.TAX_RATE_MAX,
			Config.DEFAULT_TAX_COMMERCIAL
		)
		blob.economy.taxRates.industrial = clampInt(
			blob.economy.taxRates.industrial,
			Config.TAX_RATE_MIN,
			Config.TAX_RATE_MAX,
			Config.DEFAULT_TAX_INDUSTRIAL
		)
	end
	-- Emergency bond fields are additive and optional (no schema bump).
	-- Keep them absent unless a bond was ever taken so ordinary blobs are unchanged.
	if blob.economy.bondRemaining ~= nil or blob.economy.bondsTaken ~= nil then
		local bond = EmergencyBondRules.normalize(blob.economy.bondRemaining, blob.economy.bondsTaken)
		blob.economy.bondRemaining = bond.remaining
		blob.economy.bondsTaken = bond.taken
	end

	if typeof(blob.progression) ~= "table" then
		blob.progression = {
			unlockedMilestones = {},
			tutorialStep = 0,
			tutorialComplete = false,
			tutorialSkipped = false,
			settings = defaultSettings(),
			claimedGoals = {},
		}
	end
	local unlocked = {}
	if typeof(blob.progression.unlockedMilestones) == "table" then
		for _, id in blob.progression.unlockedMilestones do
			if typeof(id) == "string" then
				table.insert(unlocked, id)
			end
		end
	end
	blob.progression.unlockedMilestones = unlocked
	local claimed = {}
	if typeof(blob.progression.claimedGoals) == "table" then
		for _, id in blob.progression.claimedGoals do
			if typeof(id) == "string" and #claimed < 64 then
				table.insert(claimed, id)
			end
		end
	end
	blob.progression.claimedGoals = claimed
	if blob.progression.highestTier ~= nil then
		blob.progression.highestTier = clampInt(blob.progression.highestTier, 1, 5, 1)
	end
	if blob.progression.totalRidership ~= nil then
		blob.progression.totalRidership = clampInt(blob.progression.totalRidership, 0, 100_000_000, 0)
	end
	if blob.progression.sandboxMode ~= nil then
		blob.progression.sandboxMode = blob.progression.sandboxMode == true
	end
	blob.progression.tutorialStep = clampInt(blob.progression.tutorialStep, 0, 64, 0)
	blob.progression.tutorialComplete = blob.progression.tutorialComplete == true
	blob.progression.tutorialSkipped = blob.progression.tutorialSkipped == true
	if typeof(blob.progression.settings) ~= "table" then
		blob.progression.settings = defaultSettings()
	else
		local s = blob.progression.settings
		blob.progression.settings = {
			uiSounds = s.uiSounds == true,
			reducedMotion = s.reducedMotion == true,
			tooltips = s.tooltips ~= false,
			cameraSpeed = clampNum(s.cameraSpeed, 0.5, 2, 1),
			maxVehicleVisuals = clampInt(s.maxVehicleVisuals, 10, 200, 80),
			tutorialSkipped = s.tutorialSkipped == true,
			tutorialStep = clampInt(s.tutorialStep, 0, 64, 0),
			visualQuality = if s.visualQuality ~= nil then clampInt(s.visualQuality, 1, 3, 2) else nil,
			dayNightEnabled = s.dayNightEnabled ~= false,
			weatherEnabled = s.weatherEnabled ~= false,
			streetFurniture = s.streetFurniture ~= false,
			ambientAudio = s.ambientAudio == true,
		}
	end

	-- Roads (preserve Phase 8 type/elevation metadata when present)
	local roads = {}
	local roadSeen: { [string]: boolean } = {}
	if typeof(blob.roads) == "table" then
		for _, cell in blob.roads do
			if #roads >= SaveConfig.MAX_ROADS then
				table.insert(issues, "Road count truncated")
				break
			end
			if typeof(cell) == "table" then
				local x = clampInt(cell.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(cell.z, 0, Config.MAP_CELLS - 1, -1)
				if x >= 0 and z >= 0 and inMap(x, z) then
					local key = x .. "," .. z
					if not roadSeen[key] then
						roadSeen[key] = true
						local entry: any = { x = x, z = z }
						if typeof(cell.roadType) == "string" then
							entry.roadType = cell.roadType
						end
						if typeof(cell.elevation) == "number" then
							entry.elevation = clampInt(cell.elevation, 0, 2, 0)
						end
						if typeof(cell.oneWayDx) == "number" then
							entry.oneWayDx = clampInt(cell.oneWayDx, -1, 1, 0)
						end
						if typeof(cell.oneWayDz) == "number" then
							entry.oneWayDz = clampInt(cell.oneWayDz, -1, 1, 0)
						end
						table.insert(roads, entry)
					end
				end
			end
		end
	end
	blob.roads = roads

	-- Zones
	local zones = {}
	local zoneSeen: { [string]: boolean } = {}
	if typeof(blob.zones) == "table" then
		for _, z in blob.zones do
			if #zones >= SaveConfig.MAX_ZONES then
				table.insert(issues, "Zone count truncated")
				break
			end
			if typeof(z) == "table" and VALID_ZONES[z.zoneType] then
				local x = clampInt(z.x, 0, Config.MAP_CELLS - 1, -1)
				local zz = clampInt(z.z, 0, Config.MAP_CELLS - 1, -1)
				if x >= 0 and zz >= 0 then
					local key = x .. "," .. zz
					if not zoneSeen[key] and not roadSeen[key] then
						zoneSeen[key] = true
						table.insert(zones, {
							x = x,
							z = zz,
							zoneType = z.zoneType,
							density = if z.zoneType == "Residential"
									and (z.density == "Detached" or z.density == "Apartments")
								then z.density
								else nil,
							buildingId = if typeof(z.buildingId) == "string" then z.buildingId else nil,
						})
					end
				end
			end
		end
	end
	blob.zones = zones

	-- Utilities
	if typeof(blob.utilities) ~= "table" then
		blob.utilities = { conduits = { Power = {}, Water = {}, Sewage = {} }, facilities = {} }
	end
	local function cleanConduits(list: any, label: string): { { x: number, z: number } }
		local out = {}
		local seen: { [string]: boolean } = {}
		if typeof(list) ~= "table" then
			return out
		end
		for _, cell in list do
			if #out >= SaveConfig.MAX_CONDUITS then
				table.insert(issues, label .. " truncated")
				break
			end
			if typeof(cell) == "table" then
				local x = clampInt(cell.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(cell.z, 0, Config.MAP_CELLS - 1, -1)
				if x >= 0 and z >= 0 then
					local key = x .. "," .. z
					if not seen[key] and not roadSeen[key] then
						seen[key] = true
						table.insert(out, { x = x, z = z })
					end
				end
			end
		end
		return out
	end
	local c = blob.utilities.conduits
	if typeof(c) ~= "table" then
		c = {}
	end
	blob.utilities.conduits = {
		Power = cleanConduits(c.Power, "Power conduits"),
		Water = cleanConduits(c.Water, "Water conduits"),
		Sewage = cleanConduits(c.Sewage, "Sewage conduits"),
	}

	local facs = {}
	local facIds: { [string]: boolean } = {}
	if typeof(blob.utilities.facilities) == "table" then
		for _, f in blob.utilities.facilities do
			if #facs >= SaveConfig.MAX_FACILITIES then
				table.insert(issues, "Facilities truncated")
				break
			end
			if typeof(f) == "table" and UtilityConfig.FACILITIES[f.kind] then
				local ox = clampInt(f.originX, 0, Config.MAP_CELLS - 1, -1)
				local oz = clampInt(f.originZ, 0, Config.MAP_CELLS - 1, -1)
				local id = if typeof(f.id) == "string" then f.id else ("u" .. tostring(#facs + 1))
				if ox >= 0 and oz >= 0 and not facIds[id] then
					facIds[id] = true
					local entry = { id = id, kind = f.kind, originX = ox, originZ = oz }
					if okUpg then
						entry.upgrades, entry.disabledUpgrades =
							ServiceUpgradeRules.normalize(f.kind, f.upgrades, f.disabledUpgrades)
					end
					table.insert(facs, entry)
				end
			end
		end
	end
	blob.utilities.facilities = facs

	-- Buildings
	local buildings = {}
	local bIds: { [string]: boolean } = {}
	local bCells: { [string]: boolean } = {}
	local zoneTypesByCell: { [string]: string } = {}
	for _, zone in blob.zones do
		zoneTypesByCell[zone.x .. "," .. zone.z] = zone.zoneType
	end
	local hasLargeBuilding = false
	local largeFootprintCells: { [string]: boolean } = {}
	if sourceVersion == 5 and typeof(blob.buildings) == "table" then
		for _, building in blob.buildings do
			if
				typeof(building) == "table"
				and building.largeBuilding ~= nil
				and (not VALID_ZONES[building.zoneType] or building.zoneType ~= "Commercial")
			then
				return nil, { "Office tower record is invalid" }
			end
		end
	end
	if typeof(blob.buildings) == "table" then
		for _, b in blob.buildings do
			if #buildings >= SaveConfig.MAX_BUILDINGS then
				if sourceVersion == 5 then
					return nil, { "Version 5 building list is too large to verify safely" }
				end
				table.insert(issues, "Buildings truncated")
				break
			end
			if typeof(b) == "table" and VALID_ZONES[b.zoneType] then
				local x = clampInt(b.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(b.z, 0, Config.MAP_CELLS - 1, -1)
				local id = if typeof(b.id) == "string" then b.id else ("b" .. tostring(#buildings + 1))
				local cellKey = x .. "," .. z
				local largeBuilding = b.largeBuilding
				if sourceVersion >= 5 and largeFootprintCells[cellKey] and largeBuilding == nil then
					return nil, { "Office tower footprint overlaps another building record" }
				end
				if originalVersion == 4 and largeBuilding ~= nil then
					return nil, { "Large buildings require save schema v5" }
				end
				if largeBuilding ~= nil then
					if
						sourceVersion < 5
						or typeof(largeBuilding) ~= "table"
						or largeBuilding.templateId ~= LargeBuildingRules.TEMPLATE_ID
						or not LargeBuildingRules.isRotation(largeBuilding.rotation)
					then
						return nil, { "Large building data is invalid" }
					end
					if
						x < 0
						or z < 0
						or b.zoneType ~= "Commercial"
						or bIds[id]
						or bCells[cellKey]
						or roadSeen[cellKey]
					then
						return nil, { "Office tower anchor is invalid or occupied" }
					end
					if
						clampInt(b.level, 1, Config.BUILDING_MAX_LEVEL, 1) ~= Config.BUILDING_MAX_LEVEL
						or clampInt(b.capacity, 1, 500, Config.BUILDING_LEVELS[Config.BUILDING_MAX_LEVEL].capacity)
							~= Config.BUILDING_LEVELS[Config.BUILDING_MAX_LEVEL].capacity
					then
						return nil, { "Office tower jobs must use the existing level 5 capacity" }
					end
					hasLargeBuilding = true
				end
				if x >= 0 and z >= 0 and not bIds[id] and not bCells[cellKey] and not roadSeen[cellKey] then
					bIds[id] = true
					bCells[cellKey] = true
					local level = clampInt(b.level, 1, Config.BUILDING_MAX_LEVEL, 1)
					local cap = clampInt(b.capacity, 1, 500, Config.BUILDING_LEVELS[level].capacity)
					local safeBuilding = {
						id = id,
						x = x,
						z = z,
						zoneType = b.zoneType,
						level = level,
						capacity = cap,
						occupied = clampInt(b.occupied, 0, cap, 0),
						status = if VALID_STATUS[b.status] then b.status else "Ok",
						upgradeProgress = clampNum(b.upgradeProgress, 0, 1, 0),
						abandonmentProgress = clampNum(b.abandonmentProgress, 0, 1, 0),
						landValue = clampInt(b.landValue, 0, 100, Config.LAND_VALUE_BASE),
						operational = b.operational ~= false,
						styleSeed = if typeof(b.styleSeed) == "number"
								and b.styleSeed == b.styleSeed
								and math.abs(b.styleSeed) < math.huge
							then math.floor(b.styleSeed)
							else nil,
					}
					if largeBuilding ~= nil then
						if b.zoneType ~= "Commercial" then
							return nil, { "Office tower must be on Commercial zoning" }
						end
						for _, cell in LargeBuildingRules.cells(x, z) do
							local footprintKey = cell.x .. "," .. cell.z
							if
								cell.x >= Config.MAP_CELLS
								or cell.z >= Config.MAP_CELLS
								or roadSeen[footprintKey]
								or (footprintKey ~= cellKey and bCells[footprintKey])
								or zoneTypesByCell[footprintKey] ~= "Commercial"
								or largeFootprintCells[footprintKey]
							then
								return nil, { "Office tower footprint is incomplete or overlaps another item" }
							end
							bCells[footprintKey] = true
							largeFootprintCells[footprintKey] = true
						end
						safeBuilding.largeBuilding = {
							templateId = LargeBuildingRules.TEMPLATE_ID,
							rotation = largeBuilding.rotation,
						}
					end
					table.insert(buildings, safeBuilding)
				end
			end
		end
	end
	blob.buildings = buildings
	if typeof(blob.localGoods) == "table" then
		local capacities: { [string]: number } = {}
		for _, building in buildings do
			if building.zoneType ~= "Residential" then
				capacities[building.id] = if building.zoneType == "Commercial"
					then LocalEconomyRules.SHOP_CAPACITY
					else LocalEconomyRules.PRODUCER_CAPACITY
			end
		end
		local stocks = {}
		for _, row in blob.localGoods do
			if typeof(row) == "table" and typeof(row.id) == "string" then
				local capacity = capacities[row.id]
				if capacity then
					capacities[row.id] = nil
					local units = clampInt(row.units, 0, capacity, 0)
					if units > 0 then
						table.insert(stocks, { id = row.id, units = units })
					end
				end
			end
			if #stocks >= SaveConfig.MAX_BUILDINGS then
				break
			end
		end
		blob.localGoods = if #stocks > 0 then stocks else nil
	else
		blob.localGoods = nil
	end
	if hasLargeBuilding then
		for _, conduits in blob.utilities.conduits do
			for _, cell in conduits do
				if largeFootprintCells[cell.x .. "," .. cell.z] then
					return nil, { "Office tower overlaps a utility conduit" }
				end
			end
		end
		for _, facility in blob.utilities.facilities do
			local def = UtilityConfig.FACILITIES[facility.kind]
			if def then
				for dx = 0, def.size - 1 do
					for dz = 0, def.size - 1 do
						if largeFootprintCells[(facility.originX + dx) .. "," .. (facility.originZ + dz)] then
							return nil, { "Office tower overlaps a utility facility" }
						end
					end
				end
			end
		end
	end
	if sourceVersion == 5 and not hasLargeBuilding then
		return nil, { "Save schema v5 requires at least one large building" }
	elseif sourceVersion < 5 and hasLargeBuilding then
		return nil, { "Large buildings require save schema v5" }
	end

	-- Transit
	if typeof(blob.transit) ~= "table" then
		blob.transit = { stops = {}, routes = {} }
	end
	local stops = {}
	local stopIds: { [string]: boolean } = {}
	local stopCells: { [string]: boolean } = {}
	if typeof(blob.transit.stops) == "table" then
		for _, s in blob.transit.stops do
			if #stops >= SaveConfig.MAX_BUS_STOPS then
				break
			end
			if typeof(s) == "table" then
				local x = clampInt(s.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(s.z, 0, Config.MAP_CELLS - 1, -1)
				local id = if typeof(s.id) == "string" then s.id else ("S" .. tostring(#stops + 1))
				if sourceVersion >= 5 and largeFootprintCells[x .. "," .. z] then
					return nil, { "Office tower footprint overlaps a bus stop" }
				end
				if x >= 0 and z >= 0 and not stopIds[id] and not roadSeen[x .. "," .. z] then
					local cellKey = x .. "," .. z
					if stopCells[cellKey] then
						table.insert(issues, "Duplicate bus stop cell skipped")
						continue
					end
					stopIds[id] = true
					stopCells[cellKey] = true
					table.insert(stops, {
						id = id,
						x = x,
						z = z,
						roadX = clampInt(s.roadX, 0, Config.MAP_CELLS - 1, x),
						roadZ = clampInt(s.roadZ, 0, Config.MAP_CELLS - 1, z),
					})
				end
			end
		end
	end
	blob.transit.stops = stops

	local routes = {}
	if typeof(blob.transit.routes) == "table" then
		for _, r in blob.transit.routes do
			if #routes >= SaveConfig.MAX_BUS_ROUTES then
				break
			end
			if typeof(r) == "table" and typeof(r.stopIds) == "table" then
				local ids = {}
				for _, sid in r.stopIds do
					if typeof(sid) == "string" and stopIds[sid] then
						table.insert(ids, sid)
					end
				end
				if #ids >= 2 then
					table.insert(routes, {
						id = if typeof(r.id) == "string" then r.id else ("R" .. tostring(#routes + 1)),
						name = if typeof(r.name) == "string" then (truncateUtf8(r.name, 32) or "Route") else "Route",
						stopIds = ids,
						busCount = clampInt(r.busCount, 1, 4, 2),
					})
				else
					table.insert(issues, "Dropped invalid bus route (missing stops)")
				end
			end
		end
	end
	blob.transit.routes = routes

	-- Phase 7 services / districts
	if typeof(blob.services) ~= "table" then
		blob.services = { budgets = defaultServiceBudgets(), civic = {} }
	end
	local budgets = defaultServiceBudgets()
	if typeof(blob.services.budgets) == "table" then
		for k in budgets do
			budgets[k] = clampNum(blob.services.budgets[k], 0.5, 1.5, 1)
		end
	end
	blob.services.budgets = budgets
	local civicList = {}
	local VALID_CIVIC = {
		FireStation = true,
		PoliceStation = true,
		Clinic = true,
		Hospital = true,
		ElementarySchool = true,
		HighSchool = true,
		University = true,
		WasteDepot = true,
		RecyclingCenter = true,
		WastePlant = true,
	}
	if typeof(blob.services.civic) == "table" then
		local civicIds: { [string]: boolean } = {}
		local civicCells: { [string]: boolean } = {}
		for _, civic in blob.services.civic do
			if #civicList >= SaveConfig.MAX_CIVIC then
				break
			end
			if typeof(civic) == "table" and VALID_CIVIC[civic.kind] then
				local x = clampInt(civic.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(civic.z, 0, Config.MAP_CELLS - 1, -1)
				local id = if typeof(civic.id) == "string" then civic.id else ("svc" .. tostring(#civicList + 1))
				if civicIds[id] then
					table.insert(issues, "Duplicate civic id skipped")
					continue
				end
				if x >= 0 and z >= 0 then
					local cellKey = x .. "," .. z
					if civicCells[cellKey] then
						table.insert(issues, "Duplicate civic cell skipped")
						continue
					end
					civicIds[id] = true
					civicCells[cellKey] = true
					local entry: {
						id: string,
						kind: any,
						x: number,
						z: number,
						upgrades: { string }?,
						disabledUpgrades: { string }?,
					} =
						{
							id = id,
							kind = civic.kind,
							x = x,
							z = z,
						}
					if okUpg then
						entry.upgrades, entry.disabledUpgrades =
							ServiceUpgradeRules.normalize(civic.kind, civic.upgrades, civic.disabledUpgrades)
					end
					table.insert(civicList, entry)
				end
			end
		end
	end
	blob.services.civic = civicList

	local districtList = {}
	if typeof(blob.districts) == "table" then
		for _, d in blob.districts do
			if #districtList >= SaveConfig.MAX_DISTRICTS then
				break
			end
			if typeof(d) == "table" and typeof(d.id) == "string" then
				local cells = {}
				local cellSeen: { [string]: boolean } = {}
				if typeof(d.cells) == "table" then
					for _, cell in d.cells do
						if #cells >= SaveConfig.MAX_ZONES then
							break
						end
						if typeof(cell) == "table" then
							local x = clampInt(cell.x, 0, Config.MAP_CELLS - 1, -1)
							local z = clampInt(cell.z, 0, Config.MAP_CELLS - 1, -1)
							if x >= 0 and z >= 0 then
								local key = x .. "," .. z
								if not cellSeen[key] then
									cellSeen[key] = true
									table.insert(cells, { x = x, z = z })
								end
							end
						end
					end
				end
				local policies = if typeof(d.policies) == "table"
					then table.clone(d.policies)
					else {
						ResTaxAdj = 0,
						ComTaxAdj = 0,
						IndTaxAdj = 0,
						EnergyConservation = false,
						RecyclingPriority = false,
						TransitPriority = false,
					}
				policies.ClearCurbParking = if policies.ClearCurbParking == true then true else nil
				policies.DaytimeDeliveries = if policies.DaytimeDeliveries == true then true else nil
				policies.HeavyTrafficBan = if policies.HeavyTrafficBan == true then true else nil
				policies.FreePublicTransit = if policies.FreePublicTransit == true then true else nil
				policies.HighTechHousing = if policies.HighTechHousing == true then true else nil
				table.insert(districtList, {
					id = d.id,
					name = if typeof(d.name) == "string" then (truncateUtf8(d.name, 32) or d.id) else d.id,
					colorIndex = clampInt(d.colorIndex, 1, 12, 1),
					cells = cells,
					policies = policies,
				})
			end
		end
	end
	blob.districts = districtList
	blob.wasteBacklog = clampNum(blob.wasteBacklog, 0, 100_000, 0)

	-- Phase 8 terrain + traffic controls
	local terrainList = {}
	if typeof(blob.terrain) == "table" then
		for _, e in blob.terrain do
			if #terrainList >= SaveConfig.MAX_TERRAIN_CELLS then
				table.insert(issues, "Terrain truncated")
				break
			end
			if typeof(e) == "table" then
				local x = clampInt(e.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(e.z, 0, Config.MAP_CELLS - 1, -1)
				local h = clampInt(e.h, 0, 4, 0)
				if x >= 0 and z >= 0 and h > 0 then
					table.insert(terrainList, { x = x, z = z, h = h })
				end
			end
		end
	end
	blob.terrain = terrainList

	local controlList = {}
	local restrictionCount = 0
	local controlsCount = 0
	local restrictionSeen: { [string]: boolean } = {}
	local controlsTruncated = false
	if typeof(blob.trafficControls) == "table" then
		for _, ctrl in blob.trafficControls do
			if typeof(ctrl) == "table" then
				local x = clampInt(ctrl.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(ctrl.z, 0, Config.MAP_CELLS - 1, -1)
				local key = x .. "," .. z
				if x < 0 or z < 0 or not roadSeen[key] then
					continue
				end
				if
					JunctionRules.isRestriction(ctrl.kind)
					and not restrictionSeen[key]
					and restrictionCount < JunctionRules.LIMIT
				then
					restrictionSeen[key] = true
					restrictionCount += 1
					table.insert(controlList, { x = x, z = z, kind = ctrl.kind })
				elseif ctrl.kind == "TrafficLight" or ctrl.kind == "StopSign" then
					if controlsCount < SaveConfig.MAX_TRAFFIC_CONTROLS then
						controlsCount += 1
						table.insert(controlList, { x = x, z = z, kind = ctrl.kind })
					else
						controlsTruncated = true
					end
				end
			end
		end
	end
	if controlsTruncated then
		table.insert(issues, "Traffic controls truncated")
	end
	blob.trafficControls = controlList

	-- Phase 9 + additive citywide policies / development tree
	if typeof(blob.economyPolicy) ~= "table" then
		blob.economyPolicy = { specialization = "Balanced" }
	else
		if typeof(blob.economyPolicy.specialization) ~= "string" then
			blob.economyPolicy.specialization = "Balanced"
		end
		if typeof(blob.economyPolicy.cityPolicies) == "table" then
			local cleanedPol: { [string]: boolean } = {}
			local hasPol = false
			for polId, enabled in blob.economyPolicy.cityPolicies do
				if
					typeof(polId) == "string"
					and enabled == true
					and (not okDev or CityDevelopmentRules.getPolicy(polId) ~= nil)
				then
					cleanedPol[polId] = true
					hasPol = true
				end
			end
			blob.economyPolicy.cityPolicies = if hasPol then cleanedPol else nil
		else
			blob.economyPolicy.cityPolicies = nil
		end
		if typeof(blob.economyPolicy.unlockedNodes) == "table" then
			local cleanedNodes = {}
			local seenNode: { [string]: boolean } = {}
			for _, nodeId in blob.economyPolicy.unlockedNodes do
				if
					typeof(nodeId) == "string"
					and not seenNode[nodeId]
					and #cleanedNodes < 32
					and (not okDev or CityDevelopmentRules.getNode(nodeId) ~= nil)
				then
					seenNode[nodeId] = true
					table.insert(cleanedNodes, nodeId)
				end
			end
			blob.economyPolicy.unlockedNodes = if #cleanedNodes > 0 then cleanedNodes else nil
		else
			blob.economyPolicy.unlockedNodes = nil
		end
		if typeof(blob.economyPolicy.grantedRank) == "number" then
			blob.economyPolicy.grantedRank = clampInt(blob.economyPolicy.grantedRank, 1, 10, 1)
		else
			blob.economyPolicy.grantedRank = nil
		end
	end
	local stocks = {}
	if typeof(blob.resourceStocks) == "table" then
		for k, v in blob.resourceStocks do
			if typeof(k) == "string" and typeof(v) == "number" then
				stocks[k] = clampNum(v, 0, 50_000, 0)
			end
		end
	end
	blob.resourceStocks = stocks
	if typeof(blob.tradeState) ~= "table" then
		blob.tradeState = { connections = {}, autoTrade = true, nextId = 1 }
	else
		blob.tradeState.autoTrade = blob.tradeState.autoTrade ~= false
		blob.tradeState.nextId = clampInt(blob.tradeState.nextId, 1, 1_000_000, 1)
		local gates = {}
		if typeof(blob.tradeState.connections) == "table" then
			for _, g in blob.tradeState.connections do
				if #gates >= SaveConfig.MAX_TRADE_GATES then
					break
				end
				if typeof(g) == "table" then
					local x = clampInt(g.x, 0, Config.MAP_CELLS - 1, -1)
					local z = clampInt(g.z, 0, Config.MAP_CELLS - 1, -1)
					if x >= 0 and z >= 0 then
						table.insert(gates, {
							id = if typeof(g.id) == "string" then g.id else ("gate" .. tostring(#gates + 1)),
							kind = if typeof(g.kind) == "string" then g.kind else "RegionalRoad",
							x = x,
							z = z,
							capacity = clampInt(g.capacity, 50, 2000, 400),
						})
					end
				end
			end
		end
		blob.tradeState.connections = gates
	end
	local attrList = {}
	local VALID_ATTR = {
		CityPark = true,
		Museum = true,
		Landmark = true,
		Stadium = true,
		ConventionCenter = true,
		SmallHotel = true,
		StandardHotel = true,
		LuxuryHotel = true,
	}
	if typeof(blob.attractions) == "table" then
		local attrIds: { [string]: boolean } = {}
		for _, a in blob.attractions do
			if #attrList >= SaveConfig.MAX_ATTRACTIONS then
				break
			end
			if typeof(a) == "table" and VALID_ATTR[a.kind] then
				local x = clampInt(a.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(a.z, 0, Config.MAP_CELLS - 1, -1)
				if x >= 0 and z >= 0 then
					local id = if typeof(a.id) == "string" then a.id else ("attr" .. tostring(#attrList + 1))
					if attrIds[id] then
						table.insert(issues, "Duplicate attraction id skipped")
						continue
					end
					attrIds[id] = true
					table.insert(attrList, {
						id = id,
						kind = a.kind,
						x = x,
						z = z,
					})
				end
			end
		end
	end
	blob.attractions = attrList
	blob.attractionNextId = clampInt(blob.attractionNextId, 1, 1_000_000, 1)

	-- Phase 10 optional environment prefs (manual weather / day phase)
	if typeof(blob.environment) == "table" then
		local env = blob.environment
		local weatherId = if typeof(env.weatherId) == "string" then env.weatherId else nil
		local dayPhase = if typeof(env.dayPhase) == "number" then math.clamp(env.dayPhase, 0, 0.999) else nil
		local cycleSpeed = if typeof(env.cycleSpeed) == "number" then math.clamp(env.cycleSpeed, 0.25, 4) else nil
		blob.environment = {
			weatherId = weatherId,
			dayPhase = dayPhase,
			cycleSpeed = cycleSpeed,
		}
	else
		blob.environment = nil
	end

	-- Phase 13 optional mega-projects + landscaping (additive; older saves omit)
	local VALID_MEGA = {
		Stadium = true,
		Landmark = true,
		ConventionCenter = true,
		UniversityCampus = true,
		CentralPark = true,
	}
	local megaList = {}
	if typeof(blob.megaProjects) == "table" then
		local megaIds: { [string]: boolean } = {}
		for _, m in blob.megaProjects do
			if #megaList >= 24 then
				break
			end
			if typeof(m) == "table" and VALID_MEGA[m.kind] then
				local ox = clampInt(m.originX or m.x, 0, Config.MAP_CELLS - 1, -1)
				local oz = clampInt(m.originZ or m.z, 0, Config.MAP_CELLS - 1, -1)
				if ox >= 0 and oz >= 0 then
					local id = if typeof(m.id) == "string" then m.id else ("mega" .. tostring(#megaList + 1))
					if megaIds[id] then
						table.insert(issues, "Duplicate mega-project id skipped")
						continue
					end
					megaIds[id] = true
					table.insert(megaList, {
						id = id,
						kind = m.kind,
						originX = ox,
						originZ = oz,
						stage = clampInt(m.stage, 0, 64, 0),
						stages = clampInt(m.stages, 1, 64, 4),
						costPaid = clampInt(m.costPaid, 0, SaveConfig.MAX_MONEY, 0),
					})
				end
			end
		end
	end
	blob.megaProjects = megaList
	blob.megaNextId = clampInt(blob.megaNextId, 1, 1_000_000, 1)

	local landscapeList = {}
	if typeof(blob.landscaping) == "table" then
		local landscapeSeen: { [string]: boolean } = {}
		for _, t in blob.landscaping do
			if #landscapeList >= 2500 then
				break
			end
			if typeof(t) == "table" then
				local x = clampInt(t.x, 0, Config.MAP_CELLS - 1, -1)
				local z = clampInt(t.z, 0, Config.MAP_CELLS - 1, -1)
				if x >= 0 and z >= 0 then
					local cellKey = x .. "," .. z
					if landscapeSeen[cellKey] then
						table.insert(issues, "Duplicate landscaping cell skipped")
						continue
					end
					landscapeSeen[cellKey] = true
					table.insert(
						landscapeList,
						{ x = x, z = z, kind = if t.kind == "ParkingLot" then "ParkingLot" else nil }
					)
				end
			end
		end
	end
	blob.landscaping = landscapeList

	-- Optional rail network (schema v6; active trains remain transient)
	if blob.rail ~= nil then
		if typeof(originalVersion) ~= "number" or originalVersion < 6 then
			return nil, { "Rail data requires save schema v6" }
		end
		local safeRail, railErr = RailSaveRules.validate(
			blob.rail,
			Config.MAP_CELLS,
			SaveConfig.MAX_RAIL_SEGMENTS,
			SaveConfig.MAX_RAIL_STATIONS,
			SaveConfig.MAX_RAIL_LINES
		)
		if railErr then
			return nil, { railErr }
		end
		blob.rail = safeRail
	end
	if sourceVersion == 6 and not RailSaveRules.hasRailData(blob.rail) then
		return nil, { "Save schema v6 requires rail data" }
	end

	return blob, issues
end

return SaveValidator
