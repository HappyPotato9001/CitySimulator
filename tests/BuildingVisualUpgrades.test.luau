local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

rb.implementProperty("Model", "Destroying", function()
	return { Connect = function() end }
end)

local Scale = require("../src/shared/PlayerScaleRules")
local shared = {
	PlayerScaleRules = Scale,
	ReleaseConfig = { ENABLE_BUILDING_REMAKE = true, ENABLE_PUBLIC_INTERIORS = true },
}
local city = rb.Instance.new("Folder")
local apartment = false
local money = 1_000_000

local services = {
	GridService = {
		hasRoad = function(x, z)
			return x == 100 and z == 101
		end,
		hasRoadAccess = function()
			return true
		end,
		hasZone = function()
			return false
		end,
		hasBuilding = function()
			return false
		end,
		setBuilding = function() end,
		get = function()
			return {}
		end,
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
	EconomyService = {
		canAfford = function(cost)
			return money >= cost
		end,
		trySpend = function(cost)
			if money < cost then
				return false
			end
			money -= cost
			return true
		end,
		getMoney = function()
			return money
		end,
	},
	EconomicPolicyService = {
		checkConstruction = function()
			return nil
		end,
	},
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
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = env,
		injectGlobals = true,
		debugName = path,
	})()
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
		"MegaProjectConfig",
		"Log",
	}
do
	shared[name] = load("shared/" .. name, shared)
end

for _, name in
	{ "Architecture", "BuildingVisualFactory", "PublicServiceService", "TourismService", "MegaProjectService" }
do
	services[name] = load("server/Services/" .. name, services)
end

local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

local function hasPart(model, name)
	for _, d in model:GetDescendants() do
		if d.Name == name and d:IsA("BasePart") then
			return true
		end
	end
	return false
end

local function countPartsNamed(model, name)
	local n = 0
	for _, d in model:GetDescendants() do
		if d.Name == name and d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end

-- 1. Zoned Residential, Commercial, Industrial & 2x2 Office Tower
do
	-- Detached L1 house
	apartment = false
	local house = services.BuildingVisualFactory.build({
		id = "res1",
		x = 100,
		z = 100,
		zoneType = "Residential",
		level = 1,
		status = "Ok",
		styleSeed = 0,
		upgradeProgress = 0,
		occupied = 2,
		capacity = 4,
		landValue = 50,
	}, 2)
	check(hasPart(house, "CornerPilaster"), "House builds CornerPilaster")
	check(hasPart(house, "BaseTrim"), "House builds BaseTrim")
	check(hasPart(house, "PlinthSkirt") and hasPart(house, "RoofCoping"), "House builds PlinthSkirt & RoofCoping")
	check(hasPart(house, "PorchRoof") and hasPart(house, "PorchLantern"), "House builds PorchRoof & PorchLantern")
	check(hasPart(house, "GableTrim") and hasPart(house, "WindowBox"), "House builds GableTrim & WindowBox")
	check(countPartsNamed(house, "PorchLantern") == 2, "House builds balanced pair of PorchLanterns")
	check(hasPart(house, "FrontHedge") and hasPart(house, "RoofDormer"), "House builds FrontHedge & RoofDormer")
	local doorLight = house:FindFirstChild("DoorLight")
	check(
		doorLight ~= nil
			and doorLight:IsA("BasePart")
			and doorLight.Material == rb.Enum.Material.SmoothPlastic
			and doorLight:HasTag("CityStreetLight"),
		"DoorLight starts SmoothPlastic and carries CityStreetLight tag for day/night response"
	)

	-- L4 Apartment tower with multi-floor staggered balconies
	apartment = true
	local apt = services.BuildingVisualFactory.build({
		id = "res4",
		x = 100,
		z = 100,
		zoneType = "Residential",
		level = 4,
		status = "Ok",
		styleSeed = 2,
		upgradeProgress = 0,
		occupied = 12,
		capacity = 20,
		landValue = 70,
	}, 2)
	check(countPartsNamed(apt, "Balcony") >= 2, "L4 Residential builds multiple upper-floor balconies")
	check(
		hasPart(apt, "RoofPenthouse") and hasPart(apt, "LobbyTransom"),
		"L4 Residential builds RoofPenthouse & LobbyTransom"
	)
	check(
		hasPart(apt, "FacadeFin") and hasPart(apt, "BalconyGlass") and hasPart(apt, "RoofTerrace"),
		"L4 Residential builds FacadeFin, BalconyGlass & RoofTerrace"
	)
	apartment = false

	-- L1 Commercial Shop
	local shop = services.BuildingVisualFactory.build({
		id = "com1",
		x = 100,
		z = 100,
		zoneType = "Commercial",
		level = 1,
		status = "Ok",
		styleSeed = 1,
		upgradeProgress = 0,
		occupied = 2,
		capacity = 4,
		landValue = 60,
	}, 2)
	check(
		hasPart(shop, "SignBacking") and hasPart(shop, "StorefrontKickplate"),
		"Shop builds SignBacking & StorefrontKickplate"
	)
	check(
		hasPart(shop, "StorefrontTransom") and hasPart(shop, "FasciaGlow") and hasPart(shop, "AwningBracket"),
		"Shop builds StorefrontTransom, FasciaGlow & AwningBracket"
	)
	check(hasPart(shop, "EntryPlanter") and hasPart(shop, "PlanterShrub"), "Shop builds EntryPlanter & PlanterShrub")

	-- L5 Commercial Skyscraper
	local tower5 = services.BuildingVisualFactory.build({
		id = "com5",
		x = 100,
		z = 100,
		zoneType = "Commercial",
		level = 5,
		status = "Ok",
		styleSeed = 3,
		upgradeProgress = 0,
		occupied = 20,
		capacity = 30,
		landValue = 90,
	}, 3)
	check(
		hasPart(tower5, "CurtainMullion") and hasPart(tower5, "SkyscraperCrown"),
		"L5 Commercial builds CurtainMullion & SkyscraperCrown"
	)
	check(
		hasPart(tower5, "MechFloorBand") and hasPart(tower5, "AviationBeacon"),
		"L5 Commercial builds MechFloorBand & AviationBeacon"
	)
	check(
		hasPart(tower5, "LobbyPillar") and hasPart(tower5, "CrownGlow") and hasPart(tower5, "CrownCollar"),
		"L5 Commercial builds LobbyPillar, CrownGlow & CrownCollar"
	)

	-- L3 Industrial Warehouse / Plant
	local factory = services.BuildingVisualFactory.build({
		id = "ind3",
		x = 100,
		z = 100,
		zoneType = "Industrial",
		level = 3,
		status = "Ok",
		styleSeed = 5,
		upgradeProgress = 0,
		occupied = 8,
		capacity = 12,
		landValue = 40,
	}, 2)
	check(
		hasPart(factory, "DockCanopy") and hasPart(factory, "DockBollard"),
		"Industrial builds DockCanopy & DockBollard"
	)
	check(
		hasPart(factory, "IndustrialRib") and hasPart(factory, "FactorySilo"),
		"Industrial builds IndustrialRib & FactorySilo"
	)
	check(
		hasPart(factory, "DockStripe") and hasPart(factory, "RoofExhaust") and hasPart(factory, "SiloCap"),
		"Industrial builds DockStripe, RoofExhaust & SiloCap"
	)
	local detailNames = {
		"PlinthSkirt",
		"RoofCoping",
		"GableTrim",
		"WindowBox",
		"FacadeFin",
		"BalconyGlass",
		"RoofTerrace",
		"StorefrontTransom",
		"FasciaGlow",
		"AwningBracket",
		"LobbyPillar",
		"CrownGlow",
		"CrownCollar",
		"DockStripe",
		"RoofExhaust",
		"SiloCap",
	}
	local allNonColliding = true
	for _, mdl in { house, apt, shop, tower5, factory } do
		for _, dn in detailNames do
			local inst = mdl:FindFirstChild(dn, true)
			if inst and inst:IsA("BasePart") and inst.CanCollide then
				allNonColliding = false
			end
		end
	end
	check(allNonColliding, "All new architectural detail parts are non-colliding")

	-- 2x2 Office Tower within strict part budget
	local bigTower = services.BuildingVisualFactory.build({
		id = "office2x2",
		x = 100,
		z = 100,
		zoneType = "Commercial",
		level = 5,
		status = "Ok",
		styleSeed = 11,
		upgradeProgress = 0,
		occupied = 10,
		capacity = 30,
		landValue = 80,
		largeBuilding = { rotation = 0 },
	}, 3)
	check(hasPart(bigTower, "CrownSpire"), "2x2 OfficeTower includes CrownSpire")
	check(
		bigTower:GetAttribute("PartCount") <= shared.LargeBuildingRules.EXTERIOR_PART_BUDGET,
		"2x2 OfficeTower fits budget"
	)
	local shaft = bigTower:FindFirstChild("Body")
	local towerWin = bigTower:FindFirstChild("Window")
	check(
		shaft ~= nil
			and towerWin ~= nil
			and math.abs(math.max(towerWin.Size.X, towerWin.Size.Z) - shaft.Size.X * 0.72) < 1e-3,
		"2x2 OfficeTower uses wide curtain-wall window ribbons (0.72x width)"
	)
end

-- 2. Civic Service Buildings (all 5 categories)
do
	services.PublicServiceService.init()
	local checks = {
		{
			kind = "FireStation",
			parts = { "CivicPilaster", "CivicCornice", "StationFascia", "TowerRoof", "BayIndicator" },
		},
		{ kind = "PoliceStation", parts = { "PorticoRoof", "PrecinctCrest", "RadarDome", "CivicBollard" } },
		{ kind = "Hospital", parts = { "EmergencyStrip", "SunshadeFin", "HelipadMark" } },
		{ kind = "ElementarySchool", parts = { "SchoolRoofCap", "SchoolFlagpole", "SchoolPennant" } },
		{ kind = "WasteDepot", parts = { "TippingCanopy", "RecyclingHopper" } },
	}
	for i, spec in checks do
		local id = "cv_" .. i
		assert(services.PublicServiceService.restoreCivic({
			id = id,
			kind = spec.kind,
			x = 100,
			z = 100,
			operational = true,
		}))
		local model = city:FindFirstChild(shared.ServiceConfig.FOLDER_SERVICES):FindFirstChild(spec.kind .. "_" .. id)
		for _, pName in spec.parts do
			check(hasPart(model, pName), spec.kind .. " builds " .. pName)
		end
	end
end

-- 3. Tourism Attractions, Parks, Hotels & Landmarks
do
	services.TourismService.init()
	local attrs = {
		{ id = "h1", kind = "LuxuryHotel", x = 100, z = 100 },
		{ id = "p1", kind = "CityPark", x = 100, z = 100 },
		{ id = "m1", kind = "Museum", x = 100, z = 100 },
		{ id = "s1", kind = "Stadium", x = 100, z = 100 },
		{ id = "c1", kind = "ConventionCenter", x = 100, z = 100 },
		{ id = "l1", kind = "Landmark", x = 100, z = 100 },
	}
	services.TourismService.restoreState(attrs)
	local folder = city:FindFirstChild(shared.EconomyConfig.FOLDER_ATTRACTIONS)
	check(
		hasPart(folder:FindFirstChild("LuxuryHotel_h1"), "HotelPilaster")
			and hasPart(folder:FindFirstChild("LuxuryHotel_h1"), "LuxurySpire"),
		"LuxuryHotel builds pilasters & spire"
	)
	check(
		hasPart(folder:FindFirstChild("CityPark_p1"), "ParkBench")
			and hasPart(folder:FindFirstChild("CityPark_p1"), "ParkLamp")
			and hasPart(folder:FindFirstChild("CityPark_p1"), "FountainSpout"),
		"CityPark builds bench, lamp & fountain spout"
	)
	check(
		hasPart(folder:FindFirstChild("Museum_m1"), "MuseumSteps")
			and hasPart(folder:FindFirstChild("Museum_m1"), "MuseumPediment"),
		"Museum builds stairs & pediment"
	)
	check(
		hasPart(folder:FindFirstChild("Stadium_s1"), "StadiumBowl")
			and hasPart(folder:FindFirstChild("Stadium_s1"), "StadiumScoreboard"),
		"Stadium builds seating bowl & scoreboard"
	)
	check(
		hasPart(folder:FindFirstChild("ConventionCenter_c1"), "ConventionCanopy")
			and hasPart(folder:FindFirstChild("ConventionCenter_c1"), "ExpoTruss"),
		"ConventionCenter builds canopy & truss"
	)
	check(
		hasPart(folder:FindFirstChild("Landmark_l1"), "MonumentButtress")
			and hasPart(folder:FindFirstChild("Landmark_l1"), "MonumentBeacon"),
		"Landmark builds buttresses & beacon"
	)
end

-- 4. Mega-Project Construction Site with Tower Crane
do
	services.MegaProjectService.init()
	local res = services.MegaProjectService.place(nil, "UniversityCampus", 12, 12)
	check(res.ok == true, "MegaProject places UniversityCampus site")
	local megaFolder = city:FindFirstChild(shared.MegaProjectConfig.FOLDER)
	local site = megaFolder and megaFolder:GetChildren()[1]
	check(site ~= nil, "MegaProject visual model mounted")
	check(hasPart(site, "TowerCraneMast") and hasPart(site, "TowerCraneJib"), "MegaProject site includes TowerCrane")
	check(
		hasPart(site, "ScaffoldTower") and hasPart(site, "SiteBarrier"),
		"MegaProject site includes ScaffoldTower & SiteBarrier"
	)
end

print(string.format("BuildingVisualUpgrades: %d architectural building checks passed.", passed))
