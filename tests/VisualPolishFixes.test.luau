-- Regression tests for TopBar segment sizing, outer sidewalk street-tree placement
-- (never overlapping roads), upgraded streetlights/trees, and suppressed [D] badges.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Scale = require("../src/shared/PlayerScaleRules")
local shared = { PlayerScaleRules = Scale }

local function loadModule(path: string, parent: any)
	local env = table.clone(roblox)
	env.TweenInfo = {
		new = function()
			return {}
		end,
	}
	env.workspace = {
		GetPropertyChangedSignal = function()
			return {
				Connect = function()
					return { Disconnect = function() end }
				end,
			}
		end,
	}
	env.game = {
		GetService = function(_, name)
			if name == "UserInputService" then
				return {}
			elseif name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
				}
			elseif name == "GuiService" or name == "TextService" or name == "TweenService" then
				return {}
			end
			assert(name == "ReplicatedStorage", "Expected ReplicatedStorage service")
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

for _, name in
	{ "Types", "Config", "GridUtil", "RoadCatalog", "VisualConfig", "Theme", "IconConfig", "Log", "TrafficConfig" }
do
	shared[name] = loadModule("shared/" .. name, shared)
end

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- 1. Components.segment honors explicit pixel height so TopBar metrics don't collapse to 0px inside ScrollingFrame
local components = loadModule("client/UI/Components", { Feedback = { select = function() end } })
local holder = roblox.Instance.new("ScrollingFrame")
local seg = components.segment(holder, "City", 48)
check("Components.segment honors explicit height inside ScrollingFrame", seg.Size.Y.Offset == 48)

-- 2. StreetFurnitureService places trees strictly on outer sidewalk (never on road asphalt or narrow avenues)
local furnitureFolder = roblox.Instance.new("Folder")
local roadCells = {}
local roadTypes = {}
local grids = shared.GridUtil
for z = 1, 20 do
	table.insert(roadCells, { x = 5, z = z })
	roadTypes[grids.cellKey(5, z)] = "Standard"
	table.insert(roadCells, { x = 15, z = z })
	roadTypes[grids.cellKey(15, z)] = "Avenue"
end

local sf = loadModule("server/Services/StreetFurnitureService", {
	MapService = {
		getCityFolder = function()
			local city = roblox.Instance.new("Folder")
			furnitureFolder.Name = shared.VisualConfig.FOLDER_FURNITURE
			furnitureFolder.Parent = city
			return city
		end,
	},
	RoadService = {
		getAllRoadCells = function()
			return roadCells
		end,
		getRoadType = function(x, z)
			return roadTypes[grids.cellKey(x, z)] or "Standard"
		end,
		getPedestrianSurface = function(x, z)
			local rType = roadTypes[grids.cellKey(x, z)] or "Standard"
			local layout = Scale.roadLayout(rType, shared.Config.GRID_SIZE)
			if layout.sidewalkWidth <= 0 then
				return nil
			end
			local offset = layout.roadWidth * 0.5 + layout.sidewalkWidth * 0.5
			return grids.gridToWorld(x, z, 0) + roblox.Vector3.new(offset, 0.25, 0)
		end,
	},
})

sf.rebuild()
local treeCount, grateCount, lampArmCount, lampLightCount, seatCount, binCount = 0, 0, 0, 0, 0, 0
local sampleLampLight = nil
for _, child in furnitureFolder:GetChildren() do
	if child.Name == "Trunk" then
		treeCount += 1
		local roadCenterX = grids.gridToWorld(5, 1, 0).X
		check(
			"street tree trunk placed strictly outside Standard asphalt",
			math.abs(child.Position.X - roadCenterX) >= 5.5
		)
	elseif child.Name == "Foliage" or child.Name == "FoliageCrown" or child.Name == "FoliageSide" then
		check("upgraded street tree foliage uses rounded Ball shape", child.Shape == roblox.Enum.PartType.Ball)
		local roadCenterX = grids.gridToWorld(5, 1, 0).X
		check(
			"street tree foliage sphere stays off asphalt",
			math.abs(child.Position.X - roadCenterX) - child.Size.X * 0.5 > 4.0
		)
	elseif child.Name == "TreeGrate" then
		grateCount += 1
	elseif child.Name == "LampArm" then
		lampArmCount += 1
	elseif child.Name == "LampHead" then
		local pl = child:FindFirstChild("LampLight")
		if pl and pl:IsA("PointLight") then
			lampLightCount += 1
			sampleLampLight = pl
		end
	elseif child.Name == "SidewalkSeat" and child:IsA("Seat") then
		seatCount += 1
	elseif child.Name == "StreetBin" then
		binCount += 1
	end
end
check(
	"streetscape builds rounded trees with grates & cantilevered streetlights",
	treeCount >= 1 and grateCount == treeCount and lampArmCount >= 1
)
check("streetlights include toggleable PointLight fixtures", lampLightCount >= 1 and sampleLampLight ~= nil)
check("sidewalk benches include usable Seat and StreetBin", seatCount >= 1 and binCount == seatCount)
sf.setLightsEnabled(true)
check("setLightsEnabled(true) enables streetlight PointLights", sampleLampLight.Enabled == true)
sf.setLightsEnabled(false)
check("setLightsEnabled(false) disables streetlight PointLights", sampleLampLight.Enabled == false)

-- 3. BuildingVisualFactory suppresses cluttering [D] ("NoDemand") billboards while showing critical outages
local bvSharedNames =
	{ "ReleaseConfig", "LargeBuildingRules", "BuildingDefs", "CityLotRules", "GameplayModeConfig", "FacadeStyle" }
for _, name in bvSharedNames do
	shared[name] = loadModule("shared/" .. name, shared)
end
local bvf = loadModule("server/Services/BuildingVisualFactory", {
	Architecture = {},
	MapService = {
		getFolder = function()
			return roblox.Instance.new("Folder")
		end,
	},
})
local testHouse = roblox.Instance.new("Model")
local houseBody = roblox.Instance.new("Part")
houseBody.Name = "Body"
houseBody.Size = roblox.Vector3.new(6, 6, 6)
houseBody.Parent = testHouse
testHouse.PrimaryPart = houseBody

bvf.attachStatusIndicator(testHouse, "NoDemand")
check("NoDemand does not attach cluttering [D] StatusBillboard", testHouse:FindFirstChild("StatusBillboard") == nil)

bvf.attachStatusIndicator(testHouse, "NoPower")
local pwrBb = testHouse:FindFirstChild("StatusBillboard")
check(
	"NoPower attaches compact StatusBillboard badge",
	pwrBb ~= nil and pwrBb.Size.X.Offset == shared.Config.STATUS_INDICATOR_SIZE.X.Offset
)
local pwrIcon = pwrBb and pwrBb:FindFirstChild("Icon")
check(
	"NoPower badge uses ASCII glyph (Gotham-safe)",
	pwrIcon ~= nil and pwrIcon:IsA("TextLabel") and pwrIcon.Text == "P"
)

print(string.format("VisualPolishFixes: %d checks passed", checks))
