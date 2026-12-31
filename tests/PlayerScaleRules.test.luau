local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local Scale = require("../src/shared/PlayerScaleRules")

local shared = { PlayerScaleRules = Scale }
local function loadModule(path, parent)
	local environment = table.clone(roblox)
	environment.game = {
		GetService = function(_, name)
			assert(name == "ReplicatedStorage")
			return { Shared = shared }
		end,
	}
	environment.script = { Parent = parent }
	environment.require = assert
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = environment,
		injectGlobals = true,
		debugName = path,
	})()
end

for _, name in { "Types", "Config", "GridUtil", "RoadCatalog", "TrafficConfig" } do
	shared[name] = loadModule("shared/" .. name, shared)
end

local streets = roblox.Instance.new("Folder")
local occupied = {}
local grids = shared.GridUtil
local roadSystem = loadModule("server/Services/RoadService", {
	GridService = {
		canPlaceRoad = function(x, z)
			return not occupied[grids.cellKey(x, z)]
		end,
		hasRoad = function(x, z)
			return occupied[grids.cellKey(x, z)]
		end,
		setRoad = function(x, z, enabled)
			occupied[grids.cellKey(x, z)] = enabled
		end,
		hasZone = function()
			return false
		end,
	},
	MapService = {
		getFolder = function()
			return streets
		end,
	},
	EconomyService = {},
	RoadNetworkService = { notifyGraphChanged = function() end },
	TerrainService = {
		getWorldY = function()
			return 0
		end,
	},
})

roadSystem.restoreRoads({
	{ x = 20, z = 19 },
	{ x = 20, z = 20 },
	{ x = 20, z = 21 },
	{ x = 21, z = 21 },
	{ x = 25, z = 20, roadType = "Highway" },
	{ x = 27, z = 20, roadType = "Pedestrian" },
})
local gridSize = shared.Config.GRID_SIZE
local road = streets:FindFirstChild("Road_20_20")
assert(road and road.Size.Z == gridSize, "roads reach the adjacent cell")
assert(math.abs(road.Size.X + 2 * Scale.SIDEWALK_WIDTH - gridSize) < 1e-5, "street fits between its sidewalks")
local sidewalk = roadSystem.getPedestrianSurface(20, 20)
assert(sidewalk and math.abs(sidewalk.Y - roadSystem.getRoadSurfaceY(20, 20) - Scale.CURB_RISE) < 1e-5)
assert(roadSystem.getPedestrianSurface(20, 21), "bend retains sidewalk")
assert(roadSystem.getPedestrianSurface(25, 20) == nil, "highway has no pedestrian spawn")
assert(roadSystem.getPedestrianSurface(27, 20), "footpath offers a pedestrian spawn")

local kit = loadModule("server/Services/VehicleVisualKit", {})
for _, category in { "Car", "Van", "Truck", "Bus", "Emergency" } do
	local model = roblox.Instance.new("Model")
	local body = kit.assembleAnchored(model, category, roblox.Color3.new(0.2, 0.5, 0.5))
	assert(shared.TrafficConfig.LANE_OFFSET + body.Size.X / 2 <= road.Size.X / 2, category .. " fits ordinary street")
	kit.layoutAnchored(model, roblox.CFrame.new(0, kit.groundClearance(body.Size), 0), false, false, false, 0)
	local driver = model:FindFirstChild("DriverHead")
	assert(driver and driver.Transparency == 0 and driver.CFrame.X < 0, "driver is visible on the left")
	kit.layoutAnchored(model, roblox.CFrame.new(0, kit.groundClearance(body.Size), 0), false, true)
	assert(driver.Transparency == 1, "low detail hides the driver")
	kit.layoutAnchored(model, roblox.CFrame.new(0, kit.groundClearance(body.Size), 0), false, false, false, 0)
	assert(driver.Transparency == 0, "pooled driver returns at normal quality")

	local wheelCount = 0
	for _, wheel in model:GetChildren() do
		if wheel.Name == "Wheel" then
			assert(math.abs(wheel.CFrame.Y - wheel.Size.Y / 2) < 1e-5, category .. " wheels meet the pavement")
			wheelCount += 1
		end
	end
	assert(wheelCount >= 4)
end

assert(Scale.DOOR_HEIGHT > Scale.CITIZEN_HEAD_HEIGHT + Scale.CITIZEN_BODY_HEIGHT)
assert(Scale.BUS_SHELTER_HEADROOM > Scale.DOOR_HEIGHT)
local _, stdH = Scale.scaledAvatarSize(false)
local _, wideH = Scale.scaledAvatarSize(true)
assert(math.abs(Scale.metersToStuds(1.75) - stdH) < 1e-4, "metersToStuds(1.75) matches scaled R15 height")
assert(Scale.metersToStuds(0 / 0) == 0, "metersToStuds guards NaN")
assert(Scale.TREE_CANOPY_CLEARANCE > wideH, "tree canopy clears wide R15 head")
print("PlayerScaleRules: street and corner clearance, five vehicle bodies, and avatar proportions passed")
