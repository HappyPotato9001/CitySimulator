-- Run the production validator with Lune's Roblox value types. No game services or DataStores.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local shared = {}
for _, name in
	{
		"Types",
		"Config",
		"SaveConfig",
		"LocalEconomyRules",
		"JunctionRules",
		"ReleaseConfig",
		"UtilityConfig",
		"LargeBuildingRules",
		"EmergencyBondRules",
		"RailSaveRules",
		"SaveValidator",
	}
do
	local source = fs.readFile("src/shared/" .. name .. ".luau")
	shared[name] = luau.load(source, {
		debugName = name,
		injectGlobals = true,
		environment = {
			script = { Parent = shared },
			require = function(module)
				return assert(module)
			end,
			UDim2 = roblox.UDim2,
			Color3 = roblox.Color3,
			Vector3 = roblox.Vector3,
			Vector2 = roblox.Vector2,
			Enum = roblox.Enum,
		},
	})()
end

local validator = shared.SaveValidator
local config = shared.Config
local releaseConfig = shared.ReleaseConfig

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function makeTowerCity()
	local city = validator.createEmpty(42, "Tower city")
	city.buildings = {
		{
			id = "b1",
			x = 20,
			z = 20,
			zoneType = "Commercial",
			level = 5,
			capacity = config.BUILDING_LEVELS[5].capacity,
			occupied = 4,
			largeBuilding = { templateId = "office_tower_2x2", rotation = 90 },
		},
	}
	for dx = 0, 1 do
		for dz = 0, 1 do
			table.insert(city.zones, { x = 20 + dx, z = 20 + dz, zoneType = "Commercial", buildingId = "b1" })
		end
	end
	city.schemaVersion = validator.schemaVersionForBuildings(city.buildings)
	return city
end

check("large buildings default flag is OFF", releaseConfig.ENABLE_LARGE_BUILDINGS == false)

for version = 1, 4 do
	local blob = validator.createEmpty(42, "Ordinary city")
	blob.schemaVersion = version
	local loaded, issues = validator.validate(blob, 42)
	check(
		"v" .. version .. " ordinary save loads unchanged as v4",
		loaded ~= nil and #issues == 0 and loaded.schemaVersion == 4
	)
end

local emptyCity = validator.createEmpty(42, "Plain city")
check("lazy bump keeps ordinary cities at v4", validator.schemaVersionForBuildings(emptyCity.buildings) == 4)

local city = makeTowerCity()
check("lazy bump writes v5 only when a large building is present", city.schemaVersion == 5)
check("lazy bump returns to v4 after tower removal", validator.schemaVersionForBuildings({}) == 4)
check(
	"old v4 loader rejects v5 save (fails closed)",
	validator.migrate(serde.decode("json", serde.encode("json", city)), 4) == nil
)

local loaded, issues = validator.validate(serde.decode("json", serde.encode("json", city)), 42)
check("v5 JSON round trip validates cleanly", loaded ~= nil and #issues == 0)
assert(loaded ~= nil)
check(
	"flag OFF refuses loading tower city so tower data is preserved",
	not validator.canLoadLargeBuildings(loaded.buildings, false)
		and validator.canLoadLargeBuildings(loaded.buildings, true)
)
local tower = loaded.buildings[1]
check(
	"v5 round trip preserves anchor, templateId, rotation, and occupancy",
	tower.occupied == 4
		and tower.x == 20
		and tower.z == 20
		and tower.largeBuilding.rotation == 90
		and tower.largeBuilding.templateId == "office_tower_2x2"
)

-- Corrupt v5 / version boundary rejections (never accepted or written)
do
	local badTemplate = makeTowerCity()
	badTemplate.buildings[1].largeBuilding.templateId = "invalid"
	check("corrupt v5 bad templateId rejected", validator.validate(badTemplate, 42) == nil)

	local badRotation = makeTowerCity()
	badRotation.buildings[1].largeBuilding.rotation = 45
	check("corrupt v5 bad rotation rejected", validator.validate(badRotation, 42) == nil)

	local nonCommercial = makeTowerCity()
	nonCommercial.buildings[1].zoneType = "Residential"
	check("corrupt v5 non-Commercial tower rejected", validator.validate(nonCommercial, 42) == nil)

	local missingZoneCell = makeTowerCity()
	table.remove(missingZoneCell.zones)
	check("corrupt v5 incomplete footprint zone rejected", validator.validate(missingZoneCell, 42) == nil)

	local overlap1x1 = makeTowerCity()
	table.insert(overlap1x1.buildings, {
		id = "b2",
		x = 21,
		z = 21,
		zoneType = "Commercial",
		level = 1,
		capacity = config.BUILDING_LEVELS[1].capacity,
		occupied = 0,
	})
	check("corrupt v5 1x1 overlap on tower footprint rejected", validator.validate(overlap1x1, 42) == nil)

	local overlapRoad = makeTowerCity()
	table.insert(overlapRoad.roads, { x = 21, z = 20, roadType = "TwoLane" })
	check("corrupt v5 road overlap rejected", validator.validate(overlapRoad, 42) == nil)

	local overlapStop = makeTowerCity()
	table.insert(overlapStop.transit.stops, { id = "S1", x = 20, z = 21, roadX = 19, roadZ = 21 })
	check("corrupt v5 bus stop overlap rejected", validator.validate(overlapStop, 42) == nil)

	local emptyV5 = validator.createEmpty(42, "Empty v5")
	emptyV5.schemaVersion = 5
	check("corrupt v5 without large building rejected", validator.validate(emptyV5, 42) == nil)

	local towerInV4 = makeTowerCity()
	towerInV4.schemaVersion = 4
	check("v4 save containing largeBuilding rejected", validator.validate(towerInV4, 42) == nil)

	local badLevel = makeTowerCity()
	badLevel.buildings[1].level = 3
	check("corrupt v5 non-level-5 tower rejected", validator.validate(badLevel, 42) == nil)

	local nonIntegral = makeTowerCity()
	nonIntegral.schemaVersion = 5.5
	check("nonintegral schema version rejected", validator.validate(nonIntegral, 42) == nil)
end

-- Visual quality default preservation (Stage 2.1: no schema bump, existing saved values preserved)
do
	local fresh = validator.createEmpty(42, "Fresh")
	check(
		"createEmpty stays v4 with unset visualQuality",
		fresh.schemaVersion == 4 and fresh.progression.settings.visualQuality == nil
	)

	local savedMed = validator.createEmpty(42, "Saved Med")
	savedMed.progression.settings.visualQuality = 2
	local outMed = validator.validate(savedMed, 42)
	check(
		"existing save with visualQuality=2 stays 2",
		outMed ~= nil and outMed.progression.settings.visualQuality == 2
	)

	local savedLow = validator.createEmpty(42, "Saved Low")
	savedLow.progression.settings.visualQuality = 1
	local outLow = validator.validate(savedLow, 42)
	check(
		"existing save with visualQuality=1 stays 1",
		outLow ~= nil and outLow.progression.settings.visualQuality == 1
	)

	local savedHigh = validator.createEmpty(42, "Saved High")
	savedHigh.progression.settings.visualQuality = 3
	local outHigh = validator.validate(savedHigh, 42)
	check(
		"existing save with visualQuality=3 stays 3",
		outHigh ~= nil and outHigh.progression.settings.visualQuality == 3
	)

	local missingField = validator.createEmpty(42, "Legacy Missing")
	missingField.schemaVersion = 3
	missingField.progression.settings.visualQuality = nil
	local outMissing = validator.validate(missingField, 42)
	check(
		"legacy v3 save missing visualQuality stays nil (runtime defaults to 2)",
		outMissing ~= nil and outMissing.schemaVersion == 4 and outMissing.progression.settings.visualQuality == nil
	)
end

do -- Emergency bond fields: additive, optional, no schema bump
	local plain = validator.validate(validator.createEmpty(42, "No Bond"), 42)
	check(
		"save without bond keeps fields absent and stays v4",
		plain ~= nil
			and plain.schemaVersion == 4
			and plain.economy.bondRemaining == nil
			and plain.economy.bondsTaken == nil
	)

	local withBond = validator.createEmpty(42, "Bond")
	withBond.economy.bondRemaining = 4200
	withBond.economy.bondsTaken = 1
	local outBond = validator.validate(withBond, 42)
	check(
		"bond fields round-trip and stay v4",
		outBond ~= nil
			and outBond.schemaVersion == 4
			and outBond.economy.bondRemaining == 4200
			and outBond.economy.bondsTaken == 1
	)

	local badBond = validator.createEmpty(42, "Bad Bond")
	badBond.economy.bondRemaining = -50
	badBond.economy.bondsTaken = "x"
	local outBad = validator.validate(badBond, 42)
	check(
		"invalid bond fields are clamped, not rejected",
		outBad ~= nil and outBad.economy.bondRemaining == 0 and outBad.economy.bondsTaken == 0
	)
end

do
	local city = validator.createEmpty(42, "Neighborhood")
	city.zones = {
		{ x = 11, z = 10, zoneType = "Residential" },
		{ x = 12, z = 10, zoneType = "Residential", density = "Apartments" },
		{ x = 13, z = 10, zoneType = "Residential", density = "Detached" },
		{ x = 14, z = 10, zoneType = "Commercial", density = "Apartments" },
		{ x = 15, z = 10, zoneType = "Residential", density = "Unexpected" },
	}
	local restored = validator.validate(serde.decode("json", serde.encode("json", city)), 42)
	check(
		"density preserves ordinary v4 and legacy lots",
		restored ~= nil
			and restored.schemaVersion == 4
			and restored.zones[1].density == nil
			and restored.zones[2].density == "Apartments"
			and restored.zones[3].density == "Detached"
			and restored.zones[4].density == nil
			and restored.zones[5].density == nil
	)
end

do -- Rail v6 lazy schema compatibility (additive, flag-off fail-closed, corrupt rejection)
	local function makeRailData()
		return {
			segments = {
				{ x = 10, z = 10, heading = 0, shape = "Straight" },
				{ x = 11, z = 10, heading = 90, shape = "CurveRight" },
			},
			stations = {
				{ anchorX = 10, anchorZ = 10, heading = 0, kind = "SmallHalt" },
				{ anchorX = 12, anchorZ = 10, heading = 0, kind = "SmallHalt" },
			},
			lines = {
				{
					id = "L1",
					stopAnchors = { { x = 10, z = 10 }, { x = 12, z = 10 } },
					trainCount = 1,
					dwellSeconds = 6,
					headwaySeconds = 60,
				},
			},
		}
	end

	check("ordinary city selects v4", validator.schemaVersionForBlob({}, nil) == 4)
	check(
		"tower-only city selects v5",
		validator.schemaVersionForBlob({ { largeBuilding = { templateId = "office_tower_2x2", rotation = 0 } } }, nil)
			== 5
	)
	check("rail-only city selects v6", validator.schemaVersionForBlob({}, makeRailData()) == 6)
	check(
		"tower+rail city selects v6",
		validator.schemaVersionForBlob(
			{ { largeBuilding = { templateId = "office_tower_2x2", rotation = 0 } } },
			makeRailData()
		) == 6
	)

	local railCity = validator.createEmpty(42, "Rail City")
	railCity.rail = makeRailData()
	railCity.schemaVersion = validator.schemaVersionForBlob(railCity.buildings, railCity.rail)
	local encodedRail = serde.encode("json", railCity)
	local roundTrip, issues = validator.validate(serde.decode("json", encodedRail), 42)
	check(
		"v6 rail JSON round-trip validates cleanly",
		roundTrip ~= nil and #issues == 0 and roundTrip.schemaVersion == 6 and #roundTrip.rail.stations == 2
	)
	check("flag OFF refuses v6 rail city", not validator.canLoadRail(roundTrip and roundTrip.rail, false))
	check("flag ON permits v6 rail city", validator.canLoadRail(roundTrip and roundTrip.rail, true))

	local mixedCity = makeTowerCity()
	mixedCity.rail = makeRailData()
	mixedCity.schemaVersion = validator.schemaVersionForBlob(mixedCity.buildings, mixedCity.rail)
	local mixedOut, mixedIssues = validator.validate(serde.decode("json", serde.encode("json", mixedCity)), 42)
	check(
		"mixed v6 tower+rail round-trip validates cleanly",
		mixedOut ~= nil
			and #mixedIssues == 0
			and mixedOut.schemaVersion == 6
			and mixedOut.buildings[1].largeBuilding ~= nil
	)

	local oldV4, errV4 = validator.migrate(serde.decode("json", encodedRail), 4)
	local oldV5, errV5 = validator.migrate(serde.decode("json", encodedRail), 5)
	check("old v4 loader rejects v6", oldV4 == nil and typeof(errV4) == "string")
	check("old v5 loader rejects v6", oldV5 == nil and typeof(errV5) == "string")

	local badShape = serde.decode("json", encodedRail)
	badShape.rail.segments[1].shape = "Spiral"
	check("rejects unknown rail shape", (validator.validate(badShape, 42)) == nil)

	local badStation = serde.decode("json", encodedRail)
	badStation.rail.stations[1].kind = "Spaceport"
	check("rejects unknown station kind", (validator.validate(badStation, 42)) == nil)

	local dupStation = serde.decode("json", encodedRail)
	dupStation.rail.stations[2].anchorX = dupStation.rail.stations[1].anchorX
	dupStation.rail.stations[2].anchorZ = dupStation.rail.stations[1].anchorZ
	check("rejects duplicate station anchor", (validator.validate(dupStation, 42)) == nil)

	local missingStop = serde.decode("json", encodedRail)
	missingStop.rail.lines[1].stopAnchors[2].x = 99
	check("rejects line referencing missing station", (validator.validate(missingStop, 42)) == nil)

	local smuggledV4 = validator.createEmpty(42, "Smuggled v4")
	smuggledV4.rail = makeRailData()
	check("rejects v4 save containing rail", (validator.validate(smuggledV4, 42)) == nil)

	local smuggledV5 = makeTowerCity()
	smuggledV5.rail = makeRailData()
	check("rejects v5 save containing rail", (validator.validate(smuggledV5, 42)) == nil)

	local emptyV6 = validator.createEmpty(42, "Empty v6")
	emptyV6.schemaVersion = 6
	check("rejects v6 save with no rail data", (validator.validate(emptyV6, 42)) == nil)
end

do
	local existing = validator.createEmpty(42, "Street pilot reload")
	existing.landscaping = { { x = 3, z = 4 }, { x = 4, z = 4, kind = "ParkingLot" } }
	local loaded, issues = validator.validate(serde.decode("json", serde.encode("json", existing)), 42)
	check(
		"parking and legacy trees coexist in schema v4",
		loaded ~= nil
			and #issues == 0
			and loaded.schemaVersion == 4
			and loaded.landscaping[1].kind == nil
			and loaded.landscaping[2].kind == "ParkingLot"
	)
end

do
	local legacy = validator.createEmpty(42, "District save")
	legacy.districts = {
		{
			id = "dist1",
			name = "Market",
			colorIndex = 2,
			cells = { { x = 4, z = 4 } },
			policies = { RecyclingPriority = true },
		},
	}
	legacy.buildings = { { id = "b1", x = 4, z = 4, zoneType = "Commercial", level = 1, capacity = 5, occupied = 2 } }
	legacy.zones = { { x = 4, z = 4, zoneType = "Commercial", buildingId = "b1" } }
	local old = validator.validate(serde.decode("json", serde.encode("json", legacy)), 42)
	check(
		"legacy district without local policies or stock reloads",
		old
			and old.schemaVersion == 4
			and old.localGoods == nil
			and old.districts[1].cells[1].x == 4
			and old.districts[1].policies.RecyclingPriority
	)
	legacy.districts[1].policies.ClearCurbParking = true
	legacy.districts[1].policies.DaytimeDeliveries = true
	legacy.localGoods = { { id = "b1", units = 7 }, { id = "b1", units = 12 }, { id = "missing", units = 30 } }
	local restored = validator.validate(serde.decode("json", serde.encode("json", legacy)), 42)
	check(
		"local policies and valid shop stock survive a v4 reload",
		restored
			and restored.schemaVersion == 4
			and restored.districts[1].policies.ClearCurbParking
			and restored.districts[1].policies.DaytimeDeliveries
			and #restored.localGoods == 1
			and restored.localGoods[1].units == 7
	)
end

do
	local existing = validator.createEmpty(42, "Junction save")
	existing.roads = { { x = 4, z = 4 } }
	existing.trafficControls = {
		{ x = 4, z = 4, kind = "StopSign" },
		{ x = 4, z = 4, kind = "NoLeftTurns" },
		{ x = 4, z = 4, kind = "NoRightTurns" },
		{ x = 5, z = 5, kind = "NoLeftTurns" },
	}
	local loaded, issues = validator.validate(serde.decode("json", serde.encode("json", existing)), 42)
	check(
		"stop sign and one turn restriction coexist in schema v4",
		loaded ~= nil
			and #issues == 0
			and loaded.schemaVersion == 4
			and #loaded.trafficControls == 2
			and loaded.trafficControls[1].kind == "StopSign"
			and loaded.trafficControls[2].kind == "NoLeftTurns"
	)
end

print(string.format("%d SaveValidator v1-v6 checks passed", checks))
