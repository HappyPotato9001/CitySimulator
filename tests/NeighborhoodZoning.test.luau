-- Placement, money, and reload exercise with the production zoning module.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local rules = require("../src/shared/CityLotRules")
local config = {
	MAP_CELLS = 20,
	MAP_HEIGHT = 0,
	GRID_SIZE = 16,
	ZONE_COST_PER_CELL = 50,
	ZONE_TRANSPARENCY = 0.55,
	ZONE_Y_OFFSET = 0.08,
	ZONE_HEIGHT = 0.15,
	MAX_ZONE_AREA_CELLS = 100,
	FOLDER_ZONES = "Zones",
	ZONE_COLORS = { Residential = rb.Color3.fromRGB(70, 180, 90) },
}
config.ZONE_COLORS_EMPTY = config.ZONE_COLORS
local grid = {
	inBounds = function(x, z)
		return x >= 0 and z >= 0 and x < 20 and z < 20
	end,
	cellKey = function(x, z)
		return x .. "," .. z
	end,
	parseKey = function(key)
		local x, z = string.match(key, "^(%d+),(%d+)$")
		return tonumber(x), tonumber(z)
	end,
	gridToWorld = function(x, z, y)
		return rb.Vector3.new(x * 16, y, z * 16)
	end,
	rectCells = function(x, z, nx, nz)
		local cells = {}
		for i = x, nx do
			for j = z, nz do
				table.insert(cells, { x = i, z = j })
			end
		end
		return cells
	end,
}
local cash = 500
local folder = rb.Instance.new("Folder")
local historyDensity
local historyCells
local historyCost
local env = table.clone(rb)
local release = { ENABLE_NEIGHBORHOOD_PILOT = true }
env.game = {
	GetService = function()
		return {
			Shared = { Config = config, GridUtil = grid, CityLotRules = rules, ReleaseConfig = release, Types = {} },
		}
	end,
}
env.script = {
	Parent = {
		MapService = {
			getFolder = function()
				return folder
			end,
		},
		GridService = {
			hasRoad = function(x)
				return x == 5
			end,
			hasBuilding = function()
				return false
			end,
			hasRoadAccess = function(x)
				return x == 4 or x == 6
			end,
			canPlaceZone = function(x)
				return x ~= 5, "Road occupies lot"
			end,
			setZone = function() end,
		},
		EconomyService = {
			canAfford = function(cost)
				return cash >= cost
			end,
			trySpend = function(cost)
				cash -= cost
				return true
			end,
			getMoney = function()
				return cash
			end,
		},
		BuildingService = { refreshNearbyStatuses = function() end },
		ConstructionHistoryService = {
			recordZonePlace = function(cells, _, cost, density)
				historyDensity = density
				historyCells = cells
				historyCost = cost
			end,
		},
	},
}
env.require = assert
local zoning = luau.load(fs.readFile("src/server/Services/ZoningService.luau"), {
	debugName = "Neighborhood zoning",
	environment = env,
	injectGlobals = true,
})()
local result = zoning.placeZones({}, 4, 1, 6, 1, "Residential", "Apartments")
assert(result.ok and result.cellsPlaced == 2 and cash == 400 and historyDensity == "Apartments")
assert(not zoning.placeZones({}, 4, 1, 4, 1, "Residential", "Detached").ok and cash == 400)
assert(not zoning.placeZones({}, 7, 1, 7, 1, "Residential", "Unknown").ok)
assert(zoning.placeZones({}, 8, 1, 8, 1, "Residential", "Detached").ok)
release.ENABLE_NEIGHBORHOOD_PILOT = false
assert(not zoning.placeZones({}, 9, 1, 9, 1, "Residential", "Apartments").ok)
assert(zoning.placeZones({}, 9, 1, 9, 1, "Residential").ok)
local data = zoning.exportZones()
zoning.clearAll()
zoning.restoreZones(data)
assert(zoning.getZone(4, 1).density == "Apartments")
assert(zoning.getZone(8, 1).density == "Detached")
assert(zoning.getZone(9, 1).density == nil)
assert(folder:FindFirstChild("Zone_Residential_4_1"):GetAttribute("ZoneDensity") == "Apartments")
print("Neighborhood zoning: charges, protected lots, flag gating, and density reload passed.")

-- Only x=4 and x=6 front the road at x=5. Painting all eight empty lots would exceed the budget.
release.ENABLE_NEIGHBORHOOD_PILOT = true
assert(cash == 300)
local roadside = zoning.placeZones({}, 1, 2, 9, 2, "Residential", "Apartments", true)
assert(roadside.ok and roadside.cellsPlaced == 2 and roadside.cost == 100 and cash == 200)
assert(roadside.message:find("6 skipped", 1, true))
assert(historyCost == 100 and historyDensity == "Apartments" and #historyCells == 2)
assert(historyCells[1].x == 4 and historyCells[2].x == 6)
assert(zoning.getZone(3, 2) == nil and zoning.getZone(5, 2) == nil and zoning.getZone(7, 2) == nil)

local previousHistory = historyCells
local noFrontage = zoning.placeZones({}, 1, 2, 3, 2, "Residential", "Detached", true)
assert(not noFrontage.ok and noFrontage.message:find("3 skipped", 1, true))
assert(noFrontage.blockedX == 1 and noFrontage.blockedZ == 2)
assert(not zoning.placeZones({}, 4, 2, 6, 2, "Residential", "Apartments", true).ok)
assert(not zoning.placeZones({}, 4, 2, 6, 2, "Residential", "Detached", true).ok)
local tooLarge = zoning.placeZones({}, 0, 3, 19, 8, "Residential", "Apartments", true)
assert(not tooLarge.ok and tooLarge.message:find("too large", 1, true))
assert(historyCells == previousHistory and cash == 200)

local allLots = zoning.placeZones({}, 3, 2, 7, 2, "Residential", "Apartments", false)
assert(allLots.ok and allLots.cellsPlaced == 2 and allLots.cost == 100 and cash == 100)
assert(allLots.message:find("2 need a road", 1, true))
assert(zoning.getZone(3, 2) and zoning.getZone(7, 2))
print("Roadside zoning: filtered charges, history, rejected drags and full-area mode passed.")
