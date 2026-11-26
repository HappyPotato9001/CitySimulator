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
check("legacy schema migrates to current", migrated ~= nil and migrated.schemaVersion == SaveConfig.SCHEMA_VERSION)
check("legacy migration reports no validation issues", migrated ~= nil and #issues == 0)
check("legacy save receives current game version", migrated ~= nil and migrated.meta.gameVersion ~= nil)
if migrated then
	local encoded = HttpService:JSONEncode(migrated)
	local decoded = HttpService:JSONDecode(encoded)
	local roundTrip = SaveValidator.validate(decoded, 12345)
	check("current save JSON round trip validates", roundTrip ~= nil)
end

print(string.format("[CitySimulator self-test] %d checks passed", passed))
