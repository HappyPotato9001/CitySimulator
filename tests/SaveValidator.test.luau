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
		"ReleaseConfig",
		"UtilityConfig",
		"LargeBuildingRules",
		"EmergencyBondRules",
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

print(string.format("%d SaveValidator v1-v5 checks passed", checks))
