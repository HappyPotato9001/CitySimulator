local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Scale = require("../src/shared/PlayerScaleRules")
local shared = { PlayerScaleRules = Scale }

local function loadModule(path, parent)
	local env = table.clone(roblox)
	env.game = {
		GetService = function(_, name)
			assert(name == "ReplicatedStorage")
			return { Shared = shared }
		end,
	}
	env.script = { Parent = parent }
	env.require = assert
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = env,
		injectGlobals = true,
		debugName = path,
	})()
end

for _, name in { "Types", "Config", "GridUtil", "RoadCatalog", "TrafficConfig", "GameplayModeConfig", "CityLotRules" } do
	shared[name] = loadModule("shared/" .. name, shared)
end

-- 1. Standard and wider R15 doorway/interior/shelter clearances & character/building scale ratios
assert(
	Scale.PLAYER_CHARACTER_SCALE > 0.5 and Scale.PLAYER_CHARACTER_SCALE <= 0.62,
	"player character scaled down cleanly (~15% smaller)"
)
local stdW, stdH = Scale.scaledAvatarSize(false)
local wideW, wideH = Scale.scaledAvatarSize(true)
assert(stdW < Scale.R15_STANDARD_WIDTH and stdH < Scale.R15_STANDARD_HEIGHT, "standard avatar shrunk below 1x R15")
assert(wideW < Scale.R15_WIDE_WIDTH and wideH < Scale.R15_WIDE_HEIGHT, "wide avatar shrunk below 1x R15")
local npcTotalH = Scale.CITIZEN_BODY_HEIGHT + Scale.CITIZEN_HEAD_HEIGHT
assert(math.abs(npcTotalH - stdH) <= 0.5, "ambient NPCs match scaled player height")

local LotRules = shared.CityLotRules
local _, l1HomeH = LotRules.buildingDimensions("Residential", 1, shared.Config.GRID_SIZE, 0.65, 0, 1)
local _, l1ShopH = LotRules.buildingDimensions("Commercial", 1, shared.Config.GRID_SIZE, 0.65, 0, 1)
local _, l5ResH = LotRules.buildingDimensions("Residential", 5, shared.Config.GRID_SIZE, 0.95, 0, 1)
assert(l1HomeH >= stdH * 1.7 and l1HomeH <= stdH * 2.05, "detached home reads as one residential storey")
assert(l1ShopH > l1HomeH and l1ShopH <= stdH * 2.35, "shop has a taller storefront without looking two-storey")
assert(l5ResH >= stdH * 14, "L5 building still reads as a high rise")

assert(Scale.fitsAvatar(Scale.DOOR_WIDTH, Scale.DOOR_HEIGHT, false), "standard R15 fits exterior door")
assert(Scale.fitsAvatar(Scale.DOOR_WIDTH, Scale.DOOR_HEIGHT, true), "wider R15 fits exterior door")
assert(Scale.fitsAvatar(Scale.INTERIOR_AISLE_MIN, Scale.INTERIOR_CEILING_HOME, true), "wider R15 clears home interior")
assert(
	Scale.fitsAvatar(Scale.INTERIOR_AISLE_MIN, Scale.INTERIOR_CEILING_PUBLIC, true),
	"wider R15 clears public interior"
)
assert(Scale.BUS_SHELTER_HEADROOM > Scale.DOOR_HEIGHT, "bus shelter headroom exceeds door height")

-- 2. Distinct road layouts aligned to 16-stud grid & pedestrian/crosswalk surfaces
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
	{ x = 2, z = 1, roadType = "Local" },
	{ x = 2, z = 2, roadType = "Local" },
	{ x = 2, z = 3, roadType = "Local" },
	{ x = 1, z = 2, roadType = "Local" },
	{ x = 3, z = 2, roadType = "Local" },
	{ x = 6, z = 1, roadType = "Avenue" },
	{ x = 6, z = 2, roadType = "Avenue" },
	{ x = 6, z = 3, roadType = "Avenue" },
	{ x = 10, z = 1, roadType = "Pedestrian" },
	{ x = 10, z = 2, roadType = "Pedestrian" },
	{ x = 10, z = 3, roadType = "Pedestrian" },
	{ x = 14, z = 1, roadType = "Standard" },
	{ x = 14, z = 2, roadType = "Standard" },
	{ x = 14, z = 3, roadType = "Standard" },
	{ x = 18, z = 1, roadType = "Arterial" },
	{ x = 18, z = 2, roadType = "Arterial" },
	{ x = 18, z = 3, roadType = "Arterial" },
	{ x = 22, z = 7, roadType = "Highway" },
	{ x = 22, z = 8, roadType = "Highway" }, -- 22 + 8 = 30 -> builds HighwayGantry
	{ x = 22, z = 9, roadType = "Highway" },
})

local gridSize = shared.Config.GRID_SIZE
local localLayout = Scale.roadLayout("Local", gridSize)
local stdLayout = Scale.roadLayout("Standard", gridSize)
local aveLayout = Scale.roadLayout("Avenue", gridSize)
local artLayout = Scale.roadLayout("Arterial", gridSize)
local hwyLayout = Scale.roadLayout("Highway", gridSize)
assert(localLayout.roadWidth == stdLayout.roadWidth * 0.5, "Single-lane road must be 0.5x of 2-lane")
assert(artLayout.roadWidth == stdLayout.roadWidth * 2, "Four-lane road must be 2x of 2-lane")
assert(aveLayout.roadWidth == stdLayout.roadWidth * 1.5, "Avenue must be 1.5x of 2-lane")
assert(hwyLayout.roadWidth > artLayout.roadWidth, "Highway wider than 4-lane arterial")

local localStraight = streets:FindFirstChild("Road_2_1")
local avenueStraight = streets:FindFirstChild("Road_6_2")
local pedPath = streets:FindFirstChild("Road_10_2")
local standardStraight = streets:FindFirstChild("Road_14_2")
local arterialStraight = streets:FindFirstChild("Road_18_2")
local highwayStraight = streets:FindFirstChild("Road_22_8")
assert(
	localStraight and avenueStraight and pedPath and standardStraight and arterialStraight and highwayStraight,
	"all road segments built"
)
assert(localStraight.Size.X == 4.0 and standardStraight.Size.X == 8.0, "1-lane 4.0 and 2-lane 8.0 widths")
assert(avenueStraight.Size.X == 12.0 and arterialStraight.Size.X == 16.0, "Avenue 12.0 and 4-lane 16.0 widths")
assert(highwayStraight.Size.X == 20.0 and pedPath.Size.X == 6.0, "Highway 20.0 and Pedestrian 6.0 widths")
assert(localLayout.sidewalkWidth > 2.5, "Local retains spacious sidewalk")

local sawMedian, sawCrosswalk, sawWalkBorder = false, false, false
local sawArterialLane, sawHwyBarrier, sawHwyGuard, sawHwyLane, sawHwyGantry = false, false, false, false, false
for _, child in streets:GetChildren() do
	if child.Name == "Median" then
		sawMedian = true
	elseif child.Name == "Crosswalk" then
		sawCrosswalk = true
	elseif child.Name == "WalkBorder" then
		sawWalkBorder = true
	elseif child.Name == "ArterialLaneLine" then
		sawArterialLane = true
	elseif child.Name == "HighwayBarrier" then
		sawHwyBarrier = true
	elseif child.Name == "HighwayGuardrail" then
		sawHwyGuard = true
	elseif child.Name == "HighwayLaneLine" then
		sawHwyLane = true
	elseif child.Name == "HighwayGantry" then
		sawHwyGantry = true
	end
end
assert(sawMedian, "Avenue/Arterial builds raised center median")
assert(sawCrosswalk, "Intersection builds approach crosswalk stripes")
assert(sawWalkBorder, "Pedestrian path builds stone border")
assert(sawArterialLane, "Four-lane arterial builds lane dividers")
assert(
	sawHwyBarrier and sawHwyGuard and sawHwyLane and sawHwyGantry,
	"Highway builds Jersey barrier, guardrails, 6-lane striping, and gantry"
)

-- 3. All 6 vehicle kits + playable car lane fit and 90-degree turn swept clearance
local kit = loadModule("server/Services/VehicleVisualKit", {})
local driveRoadTypes = { "Local", "Standard", "Avenue", "Arterial", "Highway" }
local widthsToTest = {}
for _, cat in { "Compact", "Car", "Van", "Truck", "Bus", "Emergency" } do
	local m = roblox.Instance.new("Model")
	local body = kit.assembleAnchored(m, cat, roblox.Color3.new(0.2, 0.4, 0.7))
	kit.layoutAnchored(m, roblox.CFrame.new(0, kit.groundClearance(body.Size), 0), false, false, false, 0)
	assert(m:FindFirstChild("SeatDriver") and m:FindFirstChild("DriverHead"), cat .. " shows seat and driver")
	assert(body.Size.X < 4.7 and body.Size.Z <= 16.0, cat .. " proportioned for 16-stud grid")
	table.insert(widthsToTest, { name = cat, width = body.Size.X, length = body.Size.Z })
end
table.insert(widthsToTest, {
	name = "PlayableCar",
	width = shared.GameplayModeConfig.CAR.size.X,
	length = shared.GameplayModeConfig.CAR.size.Z,
})

for _, v in widthsToTest do
	for _, rType in driveRoadTypes do
		local layout = Scale.roadLayout(rType, gridSize)
		local fits, innerClear, curbClear = Scale.vehicleFitsLane(v.width, layout)
		assert(fits and innerClear > 0 and curbClear >= 0, v.name .. " must fit " .. rType .. " lane")
	end

	-- Verify 90-degree left & right turns keep all 4 corners outside adjacent 14.4-stud building envelopes.
	local laneOffset = Scale.roadLayout("Standard", gridSize).laneOffset
	local halfW, halfL = v.width * 0.5, v.length * 0.5
	local bldgEdge = gridSize - (gridSize - 1.6) * 0.5 -- 8.8 studs from junction cell center
	for _, turn in { { 0, 1, 1, 0 }, { 0, 1, -1, 0 } } do
		for step = 0, 20 do
			local u = step / 20
			local cx, cz, yaw = Scale.sampleTurnArc(turn[1], turn[2], turn[3], turn[4], u, laneOffset, gridSize)
			local fx, fz = -math.sin(yaw), -math.cos(yaw)
			local rx, rz = math.cos(yaw), -math.sin(yaw)
			for _, sx in { -halfW, halfW } do
				for _, sz in { -halfL, halfL } do
					local px = cx + rx * sx + fx * sz
					local pz = cz + rz * sx + fz * sz
					assert(
						not (math.abs(px) >= bldgEdge and math.abs(pz) >= bldgEdge),
						v.name .. " turn clipped adjacent building corner"
					)
				end
			end
		end
	end
end

print("StreetVehicleScale: R15 wide clearances, road layouts, 6 vehicle kits, and turn envelopes passed.")
