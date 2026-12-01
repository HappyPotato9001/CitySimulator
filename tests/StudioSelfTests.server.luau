--!strict
-- Manual harness only. This folder is outside default.project.json and is not
-- included in the published place. Copy into ServerScriptService in a disposable
-- Studio session, run once, then remove it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local GridUtil = require(Shared:WaitForChild("GridUtil"))
local SaveValidator = require(Shared:WaitForChild("SaveValidator"))
local Config = require(Shared:WaitForChild("Config"))
local SaveConfig = require(Shared:WaitForChild("SaveConfig"))

local passed = 0
local function check(label: string, condition: boolean)
	assert(condition, "[CitySimulator self-test] " .. label)
	passed += 1
	print("[CitySimulator self-test] PASS", label)
end

for _, cell in { { 0, 0 }, { 1, 7 }, { Config.MAP_CELLS - 1, Config.MAP_CELLS - 1 } } do
	local world = GridUtil.gridToWorld(cell[1], cell[2])
	local x, z = GridUtil.worldToGrid(world)
	check("grid center round trip " .. cell[1] .. "," .. cell[2], x == cell[1] and z == cell[2])
end

check("grid bounds include origin", GridUtil.inBounds(0, 0))
check("grid bounds exclude map edge", not GridUtil.inBounds(Config.MAP_CELLS, 0))

local path = GridUtil.straightPath(2, 3, 6, 3)
check("straight path is inclusive", #path == 5 and path[1].x == 2 and path[5].x == 6)
local projectedPath = GridUtil.straightPath(1, 1, 5, 3)
check("diagonal request projects to dominant axis", #projectedPath == 5 and projectedPath[5].z == 1)

local legacy = SaveValidator.createEmpty(12345, "Test City") :: any
legacy.schemaVersion = 1
legacy.meta.gameVersion = nil
legacy.services = nil
legacy.districts = nil
legacy.wasteBacklog = nil
legacy.terrain = nil
legacy.trafficControls = nil
legacy.economyPolicy = nil
legacy.resourceStocks = nil
legacy.tradeState = nil
legacy.attractions = nil
legacy.attractionNextId = nil
local migrated, issues = SaveValidator.validate(legacy, 12345)
check(
	"legacy city without a tower stays v4",
	migrated ~= nil and migrated.schemaVersion == SaveConfig.LEGACY_SCHEMA_VERSION
)
check("legacy migration reports no validation issues", migrated ~= nil and #issues == 0)
check("legacy save receives current game version", migrated ~= nil and migrated.meta.gameVersion ~= nil)
if migrated then
	local encoded = HttpService:JSONEncode(migrated)
	local decoded = HttpService:JSONDecode(encoded)
	local roundTrip = SaveValidator.validate(decoded, 12345)
	check("current save JSON round trip validates", roundTrip ~= nil)
end

for version = 1, 4 do
	local oldSave = SaveValidator.createEmpty(12345, "Legacy v" .. tostring(version)) :: any
	oldSave.schemaVersion = version
	local loaded, loadIssues = SaveValidator.validate(oldSave, 12345)
	check("v" .. tostring(version) .. " save loads", loaded ~= nil and #loadIssues == 0)
	check("v" .. tostring(version) .. " save remains legacy schema", loaded ~= nil and loaded.schemaVersion == 4)
end

local towerSave = SaveValidator.createEmpty(12345, "Tower City") :: any
towerSave.schemaVersion = 5
towerSave.zones = {}
for dx = 0, 1 do
	for dz = 0, 1 do
		table.insert(towerSave.zones, {
			x = 20 + dx,
			z = 20 + dz,
			zoneType = "Commercial",
			buildingId = "b1",
		})
	end
end
towerSave.buildings = {
	{
		id = "b1",
		x = 20,
		z = 20,
		zoneType = "Commercial",
		level = 5,
		capacity = 34,
		occupied = 0,
		status = "Ok",
		upgradeProgress = 0,
		abandonmentProgress = 0,
		landValue = 50,
		operational = true,
		styleSeed = 9271,
		largeBuilding = { templateId = "office_tower_2x2", rotation = 90 },
	},
}
local towerValidated, towerIssues = SaveValidator.validate(towerSave, 12345)
check("v5 tower validates", towerValidated ~= nil and #towerIssues == 0)
check(
	"v5 validator preserves anchor template and rotation",
	towerValidated ~= nil
		and towerValidated.buildings[1].x == 20
		and towerValidated.buildings[1].z == 20
		and towerValidated.buildings[1].largeBuilding ~= nil
		and towerValidated.buildings[1].largeBuilding.templateId == "office_tower_2x2"
		and towerValidated.buildings[1].largeBuilding.rotation == 90
)
check("empty city stays v4", SaveValidator.schemaVersionForBuildings({}) == 4)
check("city with tower bumps lazily to v5", SaveValidator.schemaVersionForBuildings(towerSave.buildings) == 5)
check(
	"feature OFF refuses tower load without deleting its record",
	not SaveValidator.canLoadLargeBuildings(towerSave.buildings, false)
		and SaveValidator.containsLargeBuildings(towerSave.buildings)
)
local oldLoader, oldLoaderError = SaveValidator.migrate(towerSave, 4)
check("v4 loader rejects v5 tower save", oldLoader == nil and oldLoaderError ~= nil)

local corruptTower = HttpService:JSONDecode(HttpService:JSONEncode(towerSave))
corruptTower.buildings[1].largeBuilding.templateId = "unknown_tower"
local corruptValidated = SaveValidator.validate(corruptTower, 12345)
check("corrupt v5 tower is rejected before a save can be written", corruptValidated == nil)

if towerValidated then
	local towerRoundTrip = HttpService:JSONDecode(HttpService:JSONEncode(towerValidated))
	local roundTripValid, roundTripIssues = SaveValidator.validate(towerRoundTrip, 12345)
	check("v5 tower JSON round trip", roundTripValid ~= nil and #roundTripIssues == 0)
end

print(string.format("[CitySimulator self-test] %d checks passed", passed))
