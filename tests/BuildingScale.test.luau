local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
rb.implementProperty("Model", "Destroying", function()
	return { Connect = function() end }
end)

local Scale = require("../src/shared/PlayerScaleRules")
local Room = require("../src/shared/InteriorRules")
local shared = { PlayerScaleRules = Scale, InteriorRules = Room }
local release = { ENABLE_BUILDING_REMAKE = true, ENABLE_PUBLIC_INTERIORS = true }
shared.ReleaseConfig = release
local city = rb.Instance.new("Folder")
local frontage = rb.Vector3.zAxis
local apartment = false
local services = {
	GridService = {
		hasRoad = function(x, z)
			return x == 100 + frontage.X and z == 100 + frontage.Z
		end,
		setBuilding = function() end,
	},
	MapService = {
		getCityFolder = function()
			return city
		end,
		getFolder = function(name)
			local folder = city:FindFirstChild(name)
			if not folder then
				folder = rb.Instance.new("Folder")
				folder.Name = name
				folder.Parent = city
			end
			return folder
		end,
	},
	ZoningService = {
		getZone = function()
			return if apartment then { density = "Apartments" } else nil
		end,
	},
	TerrainService = {
		getWorldY = function()
			return 12
		end,
	},
	EconomyService = {},
}
services.GridService.hasEligibleZoningRoad = services.GridService.hasRoad

local function load(path, siblings)
	local env = table.clone(rb)
	env.require = assert
	env.workspace = city
	env.script = { Parent = siblings }
	env.game = {
		GetService = function(_, name)
			if name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
				}
			end
			return { Shared = shared }
		end,
	}
	return luau.load(
		fs.readFile("src/" .. path .. ".luau"),
		{ environment = env, injectGlobals = true, debugName = path }
	)()
end

for _, name in
	{
		"Types",
		"Config",
		"GridUtil",
		"CityLotRules",
		"FacadeStyle",
		"BuildingDefs",
		"VisualConfig",
		"GameplayModeConfig",
		"LargeBuildingRules",
		"ServiceConfig",
		"ServiceUpgradeRules",
		"EconomyConfig",
	}
do
	shared[name] = load("shared/" .. name, shared)
end
for _, name in { "Architecture", "BuildingVisualFactory", "InteriorRoom", "PublicServiceService", "TourismService" } do
	services[name] = load("server/Services/" .. name, services)
end

local tower = services.BuildingVisualFactory.build({
	id = "tower",
	x = 100,
	z = 100,
	zoneType = "Commercial",
	level = 5,
	status = "Ok",
	styleSeed = 29,
	upgradeProgress = 0,
	occupied = 9,
	capacity = 30,
	landValue = 70,
	largeBuilding = { rotation = 90 },
}, 3)
assert(Scale.fitsAvatar(tower.Entrance.Size.X, tower.Entrance.Size.Y, true))
assert(
	tower:GetAttribute("PartCount") <= shared.LargeBuildingRules.EXTERIOR_PART_BUDGET
		and tower:GetAttribute("Rotation") == 90
)

local function inspectPublicEntrance(model)
	local entrance = model:FindFirstChild("Entrance")
	assert(Scale.fitsAvatar(entrance.Size.X, entrance.Size.Y, true))
	assert(model.PrimaryPart.Size.X >= Scale.MIN_BUILDING_SPAN - 1e-3)
	local ground = model:GetAttribute("InteriorGroundHeight")
	assert(ground >= Scale.INTERIOR_CEILING_PUBLIC + 0.6)
	assert(model.PrimaryPart.Size.Y >= ground)
end

local publicCount = 0
for kind in shared.ServiceConfig.CIVIC do
	local id = "civic" .. tostring(publicCount + 1)
	local upgrade = shared.ServiceUpgradeRules.getForKind(kind)[1]
	assert(
		services.PublicServiceService.restoreCivic({ id = id, kind = kind, x = 100, z = 100, upgrades = { upgrade.id } })
	)
	local model = city:FindFirstChild(shared.ServiceConfig.FOLDER_SERVICES):FindFirstChild(kind .. "_" .. id)
	inspectPublicEntrance(model)
	assert(model:FindFirstChild("UpgradeWing_" .. upgrade.id))
	publicCount += 1
end

local attractions = {}
for kind in shared.EconomyConfig.ATTRACTIONS do
	if kind ~= "CityPark" then
		table.insert(attractions, { id = kind, kind = kind, x = 100, z = 100 })
	end
end
services.TourismService.restoreState(attractions)
for _, attraction in attractions do
	local model = city:FindFirstChild(shared.EconomyConfig.FOLDER_ATTRACTIONS)
		:FindFirstChild(attraction.kind .. "_" .. attraction.id)
	inspectPublicEntrance(model)
	publicCount += 1
end

local function close(a, b)
	return math.abs(a - b) < 1e-3
end

local cases = 0
for _, direction in { rb.Vector3.zAxis, -rb.Vector3.zAxis, rb.Vector3.xAxis, -rb.Vector3.xAxis } do
	frontage = direction
	for _, zone in { "Residential", "Commercial", "Industrial" } do
		for level = 1, 5 do
			for seed = 0, 9 do
				apartment = zone == "Residential" and level == 2 and seed > 4
				local data = {
					id = "b1",
					x = 100,
					z = 100,
					zoneType = zone,
					level = level,
					status = "Ok",
					styleSeed = seed,
					upgradeProgress = 0,
					occupied = 1,
					capacity = 6,
					landValue = 40,
				}
				local model = services.BuildingVisualFactory.build(data, if seed % 2 == 0 then 1 else 3)
				local body, entrance = model.PrimaryPart, model:FindFirstChild("Entrance")
				local _, h, floors, ground = shared.CityLotRules.buildingDimensions(
					zone,
					level,
					32,
					shared.Config.BUILDING_LEVELS[level].sizeScale,
					seed,
					shared.VisualConfig.ARCH_THEMES.Traditional.heightScale
				)
				local public = zone == "Commercial" or (zone == "Residential" and (level >= 3 or apartment))
				local doorWidth = math.max(entrance.Size.X, entrance.Size.Z)
				assert(Scale.fitsAvatar(doorWidth, entrance.Size.Y, true))
				assert(close(doorWidth, if public then Scale.PUBLIC_DOOR_WIDTH else Scale.DOOR_WIDTH))
				assert(close(entrance.Size.Y, if public then Scale.PUBLIC_DOOR_HEIGHT else Scale.DOOR_HEIGHT))
				local groundY = 12 + shared.Config.BUILDING_Y_OFFSET + Scale.THRESHOLD_RISE
				assert(close(entrance.CFrame.Position.Y - entrance.Size.Y / 2, groundY))
				assert((entrance.CFrame.Position - body.CFrame.Position):Dot(frontage) > body.Size.X / 2)
				local stoop = model:FindFirstChild("Stoop")
				assert(close(stoop.CFrame.Position.Y + stoop.Size.Y / 2, groundY))
				assert((stoop.CFrame.Position - body.CFrame.Position):Dot(frontage) + stoop.Size.Z / 2 <= 16.001)
				assert(
					model:GetAttribute("Storeys") == floors
						and close(model:GetAttribute("InteriorGroundHeight"), ground)
				)
				local upper = model:FindFirstChild("TowerTop")
				assert(close(body.Size.Y + (if upper then upper.Size.Y else 0), h))
				assert(body.Size.X >= Scale.MIN_BUILDING_SPAN - 1e-3 and body.Size.X * 1.1 <= 32)
				model:Destroy()
				cases += 1
			end
		end
	end
end

for _, kind in
	{ "Home", "Apartments", "Shop", "Office", "Healthcare", "Education", "Fire", "Police", "Waste", "Atrium" }
do
	for seed = 1, 2 do
		local model = rb.Instance.new("Model")
		local span = Scale.MIN_BUILDING_SPAN
		local isHome = kind == "Home"
		local layout = Scale.roomLayout(
			span,
			span,
			12.6,
			if isHome then Scale.DOOR_WIDTH else Scale.PUBLIC_DOOR_WIDTH,
			if isHome then Scale.DOOR_HEIGHT else Scale.PUBLIC_DOOR_HEIGHT,
			isHome or kind == "Apartments"
		)
		services.InteriorRoom.build(model, rb.Vector3.zero, kind, kind, seed, seed == 1, layout)
		local ceiling = model:FindFirstChild("Ceiling")
		assert(close(model.PrimaryPart.Size.X, span) and close(model.PrimaryPart.Size.Z, span))
		assert(close(ceiling.Position.Y - ceiling.Size.Y / 2, Room.FLOOR_TOP + layout.clearHeight))
		assert(Scale.fitsAvatar(Scale.INTERIOR_AISLE_MIN, layout.clearHeight, true))
		local exit = model:FindFirstChild("Exit mat")
		assert(close(exit.Position.Z, Room.exitMatCenter(span)))
		local wide, tall = Scale.scaledAvatarSize(true)
		for slot = 1, 8 do
			local x, z = Room.spawnOffset(slot, span)
			assert(not Room.onExitMat(x, 3, z, span))
			for _, part in model:GetChildren() do
				if part:IsA("BasePart") and part.CanCollide and part ~= model.PrimaryPart then
					local gapX, gapZ = math.abs(part.Position.X - x), math.abs(part.Position.Z - z)
					local gapY = math.abs(part.Position.Y - (Room.FLOOR_TOP + tall / 2))
					assert(
						gapX >= (part.Size.X + wide) / 2
							or gapZ >= (part.Size.Z + wide) / 2
							or gapY >= (part.Size.Y + tall) / 2,
						kind .. " spawn clips " .. part.Name
					)
				end
			end
		end
	end
end

assert(shared.ServiceConfig.CIVIC.Hospital.height >= 32, "Hospital should read as multi-storey at 1:1 scale")
assert(shared.ServiceConfig.CIVIC.University.height >= 36, "University should read as campus landmark at 1:1 scale")
assert(
	shared.ServiceConfig.CIVIC.Clinic.height <= 16,
	"Clinic should stay single-storey neighborhood scale at 1:1 scale"
)
assert(shared.ServiceConfig.CIVIC.FireStation.height >= 16, "FireStation clears fire apparatus bay at 1:1 scale")

print(
	string.format(
		"Building scale: %d facade cases, %d civic and attraction buildings, office tower, and 20 room layouts passed.",
		cases,
		publicCount
	)
)
