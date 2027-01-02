--!strict
--[[
	Phase 9 — attractions, hotels, aggregate tourist simulation.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local Config = require(ReplicatedStorage.Shared.Config)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)

local TourismService = {}
local Architecture = require(script.Parent.Architecture)

type Attraction = {
	id: string,
	kind: string,
	x: number,
	z: number,
	operational: boolean,
	model: Model?,
}

local attractions: { [string]: Attraction } = {}
local nextId = 1
local lastArrivals = 0
local lastSpending = 0
local lastOccupancy = 0
local lastUtilization = 0
local tourismMult = 1
local weatherMult = 1
local attractivenessScore = 0
local beforeDemolish: ((string) -> ())? = nil

function TourismService.setBeforeDemolish(callback: (string) -> ())
	beforeDemolish = callback
end

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(EconomyConfig.FOLDER_ATTRACTIONS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = EconomyConfig.FOLDER_ATTRACTIONS
	f.Parent = city
	return f
end

local function createVisual(data: Attraction): Model
	local def = EconomyConfig.ATTRACTIONS[data.kind]
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.id
	local preset = if def then def.size else Vector3.new(5, 4, 5)
	local hotel = def ~= nil and def.isHotel
	local storeys = if hotel then math.floor(preset.Y / 4) + 1 else 1
	local ground = if data.kind == "Stadium" or data.kind == "ConventionCenter" then 16.0 else 12.6
	local size = if data.kind == "CityPark"
		then preset
		else Vector3.new(
			math.clamp(preset.X * 1.5, PlayerScaleRules.MIN_BUILDING_SPAN, Config.GRID_SIZE - 1.6),
			if hotel then ground + (storeys - 1) * 6.5 else math.max(preset.Y, ground),
			math.clamp(preset.Z * 1.5, PlayerScaleRules.MIN_BUILDING_SPAN, Config.GRID_SIZE - 1.6)
		)
	local color = if def then def.color else Color3.fromRGB(150, 150, 150)
	local terrain = require(script.Parent.TerrainService)
	local y = terrain.getWorldY(data.x, data.z) + size.Y / 2
	local pos = GridUtil.gridToWorld(data.x, data.z, y)

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = data.kind ~= "CityPark"
	body.Material = Enum.Material.SmoothPlastic
	body.Color = color
	body.Size = size
	body.CFrame = CFrame.new(pos)
	body.Parent = model

	local function addAttrPart(
		name: string,
		pSize: Vector3,
		cf: CFrame,
		pColor: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = mat
		p.Color = pColor
		if shape then
			p.Shape = shape
		end
		p.Size = pSize
		p.CFrame = cf
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local warmGlow = Color3.fromRGB(255, 224, 165)
	if def and def.isHotel then
		addAttrPart(
			"Roof",
			Vector3.new(size.X * 1.05, 0.7, size.Z * 1.05),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.35, 0)),
			Color3.fromRGB(72, 62, 64),
			Enum.Material.Slate
		)
		-- Stepped stone podium base & 4 vertical Art-Deco pilasters framing corners
		addAttrPart(
			"HotelPodium",
			Vector3.new(size.X * 1.04, 1.1, size.Z * 1.04),
			CFrame.new(pos + Vector3.new(0, -size.Y / 2 + 0.55, 0)),
			Color3.fromRGB(168, 164, 156),
			Enum.Material.Concrete
		)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addAttrPart(
					"HotelPilaster",
					Vector3.new(0.65, size.Y, 0.65),
					CFrame.new(pos + Vector3.new(sx * (size.X * 0.5 - 0.14), 0, sz * (size.Z * 0.5 - 0.14))),
					Color3.fromRGB(216, 212, 202),
					Enum.Material.Concrete
				)
			end
		end
		-- Entrance marquee + warm soffit light + illuminated floor window bands
		addAttrPart(
			"HotelMarquee",
			Vector3.new(size.X * 0.52, 0.42, 1.6),
			CFrame.new(pos + Vector3.new(0, -size.Y / 2 + 5.8, size.Z / 2 + 0.7)),
			Color3.fromRGB(168, 128, 68),
			Enum.Material.Metal
		)
		addAttrPart(
			"MarqueeGlow",
			Vector3.new(size.X * 0.44, 0.12, 1.2),
			CFrame.new(pos + Vector3.new(0, -size.Y / 2 + 5.55, size.Z / 2 + 0.65)),
			warmGlow,
			Enum.Material.Neon
		)
		local floorCount = math.max(1, math.floor(size.Y / 7))
		for f = 1, floorCount do
			addAttrPart(
				"WindowBand_" .. f,
				Vector3.new(size.X * 1.01, 1.4, size.Z * 1.01),
				CFrame.new(pos + Vector3.new(0, -size.Y / 2 + f * 6.4 - 1.8, 0)),
				warmGlow,
				Enum.Material.Neon
			).Transparency =
				0.2
		end
		if data.kind == "LuxuryHotel" then
			addAttrPart(
				"LuxuryPenthouse",
				Vector3.new(size.X * 0.62, 2.8, size.Z * 0.62),
				CFrame.new(pos + Vector3.new(0, size.Y / 2 + 2.0, 0)),
				Color3.fromRGB(218, 198, 146),
				Enum.Material.Concrete
			)
			addAttrPart(
				"LuxuryCrownTrim",
				Vector3.new(size.X * 0.66, 0.45, size.Z * 0.66),
				CFrame.new(pos + Vector3.new(0, size.Y / 2 + 3.55, 0)),
				Color3.fromRGB(212, 175, 86),
				Enum.Material.Metal
			)
			addAttrPart(
				"LuxurySpire",
				Vector3.new(0.45, 4.2, 0.45),
				CFrame.new(pos + Vector3.new(0, size.Y / 2 + 5.85, 0)),
				Color3.fromRGB(218, 184, 92),
				Enum.Material.Metal
			)
		end
	elseif data.kind == "CityPark" then
		-- Cruciform stone walkways, tiered park fountain, benches, bronze lamps & lush trees
		addAttrPart(
			"ParkPathX",
			Vector3.new(size.X * 0.96, 0.14, 2.2),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.07, 0)),
			Color3.fromRGB(186, 178, 160),
			Enum.Material.Concrete
		)
		addAttrPart(
			"ParkPathZ",
			Vector3.new(2.2, 0.14, size.Z * 0.96),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.07, 0)),
			Color3.fromRGB(186, 178, 160),
			Enum.Material.Concrete
		)
		addAttrPart(
			"ParkFountainRim",
			Vector3.new(3.8, 0.65, 3.8),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.35, 0)),
			Color3.fromRGB(196, 192, 182),
			Enum.Material.Concrete
		)
		addAttrPart(
			"ParkFountainWater",
			Vector3.new(3.1, 0.18, 3.1),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.68, 0)),
			Color3.fromRGB(58, 148, 166),
			Enum.Material.Glass
		)
		addAttrPart(
			"FountainSpout",
			Vector3.new(0.75, 1.45, 0.75),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 1.35, 0)),
			Color3.fromRGB(206, 202, 192),
			Enum.Material.Concrete
		)
		addAttrPart(
			"FountainPlume",
			Vector3.new(0.85, 0.95, 0.85),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 2.35, 0)),
			Color3.fromRGB(152, 224, 240),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		for _, bz in { -2.8, 2.8 } do
			addAttrPart(
				"ParkBench",
				Vector3.new(2.4, 0.55, 0.72),
				CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.38, bz)),
				Color3.fromRGB(132, 86, 52),
				Enum.Material.Wood
			)
		end
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local tx, tz = pos.X + sx * (size.X * 0.32), pos.Z + sz * (size.Z * 0.32)
				addAttrPart(
					"ParkTreeTrunk",
					Vector3.new(0.5, 2.8, 0.5),
					CFrame.new(tx, pos.Y + size.Y / 2 + 1.4, tz),
					Color3.fromRGB(108, 82, 54),
					Enum.Material.Wood
				)
				addAttrPart(
					"ParkTreeCanopy",
					Vector3.new(3.4, 3.6, 3.4),
					CFrame.new(tx, pos.Y + size.Y / 2 + 3.6, tz),
					Color3.fromRGB(78, 134, 86),
					Enum.Material.Grass,
					Enum.PartType.Ball
				)
				local lx, lz = pos.X + sx * (size.X * 0.16), pos.Z + sz * (size.Z * 0.16)
				addAttrPart(
					"ParkLamp",
					Vector3.new(0.22, 3.8, 0.22),
					CFrame.new(lx, pos.Y + size.Y / 2 + 1.9, lz),
					Color3.fromRGB(54, 62, 68),
					Enum.Material.Metal
				)
				addAttrPart(
					"ParkLampGlobe",
					Vector3.new(0.55, 0.55, 0.55),
					CFrame.new(lx, pos.Y + size.Y / 2 + 3.95, lz),
					warmGlow,
					Enum.Material.Neon,
					Enum.PartType.Ball
				)
			end
		end
	elseif data.kind == "Museum" then
		-- Grand marble colonnade, granite entry stairs, stepped pediment & copper cupola
		addAttrPart(
			"MuseumSteps",
			Vector3.new(size.X * 0.86, 0.65, 1.5),
			CFrame.new(pos + Vector3.new(0, -size.Y / 2 + 0.32, size.Z / 2 + 0.65)),
			Color3.fromRGB(196, 192, 184),
			Enum.Material.Concrete
		)
		addAttrPart(
			"MuseumCornice",
			Vector3.new(size.X * 1.06, 0.85, size.Z * 1.06),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.42, 0)),
			Color3.fromRGB(218, 214, 202),
			Enum.Material.Marble
		)
		addAttrPart(
			"MuseumPediment",
			Vector3.new(size.X * 0.82, 1.35, 1.1),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 1.35, size.Z / 2 + 0.1)),
			Color3.fromRGB(228, 224, 212),
			Enum.Material.Marble
		)
		addAttrPart(
			"MuseumDome",
			Vector3.new(size.X * 0.56, 3.6, size.Z * 0.56),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 2.4, 0)),
			Color3.fromRGB(88, 148, 138),
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		addAttrPart(
			"DomeLantern",
			Vector3.new(1.2, 1.25, 1.2),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 4.4, 0)),
			warmGlow,
			Enum.Material.Neon
		)
		for _, cx in { -size.X * 0.35, -size.X * 0.12, size.X * 0.12, size.X * 0.35 } do
			addAttrPart(
				"MuseumColumn",
				Vector3.new(0.65, size.Y * 0.88, 0.65),
				CFrame.new(pos + Vector3.new(cx, 0, size.Z / 2 + 0.45)),
				Color3.fromRGB(234, 230, 220),
				Enum.Material.Marble
			)
		end
	elseif data.kind == "Landmark" then
		-- Monumental stepped spire tower with corner buttresses, brass collars & observation deck
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				addAttrPart(
					"MonumentButtress",
					Vector3.new(1.3, size.Y * 0.85, 1.3),
					CFrame.new(pos + Vector3.new(sx * (size.X * 0.46), -size.Y * 0.08, sz * (size.Z * 0.46))),
					Color3.fromRGB(204, 188, 142),
					Enum.Material.Concrete
				)
			end
		end
		addAttrPart(
			"MonumentMidTier",
			Vector3.new(size.X * 0.72, 7.5, size.Z * 0.72),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 3.75, 0)),
			Color3.fromRGB(214, 198, 152),
			Enum.Material.Concrete
		)
		addAttrPart(
			"MonumentObsDeck",
			Vector3.new(size.X * 0.84, 1.4, size.Z * 0.84),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 7.8, 0)),
			Color3.fromRGB(110, 192, 212),
			Enum.Material.Neon
		).Transparency =
			0.18
		addAttrPart(
			"ObsDeckRail",
			Vector3.new(size.X * 0.88, 0.25, size.Z * 0.88),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 8.65, 0)),
			Color3.fromRGB(212, 178, 88),
			Enum.Material.Metal
		)
		addAttrPart(
			"MonumentUpperTier",
			Vector3.new(size.X * 0.44, 6.2, size.Z * 0.44),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 11.4, 0)),
			Color3.fromRGB(198, 174, 108),
			Enum.Material.Metal
		)
		addAttrPart(
			"MonumentSpire",
			Vector3.new(0.65, 6.8, 0.65),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 17.6, 0)),
			warmGlow,
			Enum.Material.Neon
		)
		addAttrPart(
			"MonumentBeacon",
			Vector3.new(1.05, 1.05, 1.05),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 21.3, 0)),
			Color3.fromRGB(245, 76, 62),
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
	elseif data.kind == "Stadium" then
		-- Perimeter seating bowl, green pitch turf with line markings, scoreboard & 4 floodlight towers
		addAttrPart(
			"StadiumTurf",
			Vector3.new(size.X * 0.76, 0.25, size.Z * 0.76),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.14, 0)),
			Color3.fromRGB(64, 156, 78),
			Enum.Material.Grass
		)
		addAttrPart(
			"PitchLine",
			Vector3.new(size.X * 0.68, 0.08, 0.24),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 0.28, 0)),
			Color3.fromRGB(244, 246, 248),
			Enum.Material.SmoothPlastic
		)
		for _, sx in { -1, 1 } do
			addAttrPart(
				"StadiumBowl",
				Vector3.new(0.85, 2.2, size.Z * 0.92),
				CFrame.new(pos + Vector3.new(sx * (size.X * 0.44), size.Y / 2 + 1.1, 0)),
				Color3.fromRGB(192, 196, 202),
				Enum.Material.Concrete
			)
		end
		addAttrPart(
			"StadiumScoreboard",
			Vector3.new(size.X * 0.46, 2.0, 0.45),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 2.8, -size.Z * 0.44)),
			Color3.fromRGB(48, 178, 224),
			Enum.Material.Neon
		)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local fx, fz = pos.X + sx * (size.X * 0.45), pos.Z + sz * (size.Z * 0.45)
				addAttrPart(
					"FloodlightTower",
					Vector3.new(0.55, 6.2, 0.55),
					CFrame.new(fx, pos.Y + size.Y / 2 + 3.1, fz),
					Color3.fromRGB(122, 128, 136),
					Enum.Material.Metal
				)
				addAttrPart(
					"FloodlightBank",
					Vector3.new(2.2, 1.0, 0.65),
					CFrame.new(fx, pos.Y + size.Y / 2 + 6.4, fz),
					Color3.fromRGB(248, 250, 255),
					Enum.Material.Neon
				)
			end
		end
	elseif data.kind == "ConventionCenter" then
		-- Arched glazed skylight vault, exterior ExpoTruss columns, steel ribs & glass entry canopy
		addAttrPart(
			"ConventionSkylight",
			Vector3.new(size.X * 0.68, 2.6, size.Z * 0.86),
			CFrame.new(pos + Vector3.new(0, size.Y / 2 + 1.3, 0)),
			Color3.fromRGB(112, 178, 206),
			Enum.Material.Glass
		).Transparency =
			0.25
		addAttrPart(
			"ConventionCanopy",
			Vector3.new(size.X * 0.62, 0.32, 1.6),
			CFrame.new(pos + Vector3.new(0, -size.Y / 2 + 6.0, size.Z / 2 + 0.72)),
			Color3.fromRGB(124, 184, 214),
			Enum.Material.Glass
		).Transparency =
			0.22
		for _, rz in { -size.Z * 0.3, 0, size.Z * 0.3 } do
			addAttrPart(
				"VaultRib",
				Vector3.new(size.X * 0.76, 3.0, 0.65),
				CFrame.new(pos + Vector3.new(0, size.Y / 2 + 1.45, rz)),
				Color3.fromRGB(78, 86, 98),
				Enum.Material.Metal
			)
			for _, sx in { -1, 1 } do
				addAttrPart(
					"ExpoTruss",
					Vector3.new(0.45, size.Y * 0.96, 0.45),
					CFrame.new(pos + Vector3.new(sx * (size.X * 0.5 + 0.25), 0, rz)),
					Color3.fromRGB(132, 142, 152),
					Enum.Material.Metal
				)
			end
		end
	end

	model.PrimaryPart = body
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("AttractionKind", data.kind)
	model:SetAttribute("AttractionId", data.id)
	model:SetAttribute("InteriorGroundHeight", ground)
	model:SetAttribute("Storeys", storeys)
	if data.kind ~= "CityPark" then
		Architecture.addEntrance(
			model,
			body,
			"attraction:" .. data.id,
			if def then def.displayName else data.kind,
			"Atrium",
			data.x,
			data.z,
			function()
				return if data.operational then "Open" else "Closed"
			end
		)
	end
	Architecture.decorate(
		model,
		body,
		if data.kind == "CityPark" then "Park" else data.kind,
		if def then def.displayName else data.kind,
		data.x,
		data.z,
		1,
		1
	)
	model.Parent = folder()
	return model
end

function TourismService.init()
	folder()
	attractions = {}
	nextId = 1
	lastArrivals = 0
	lastSpending = 0
	lastOccupancy = 0
	lastUtilization = 0
	tourismMult = 1
	weatherMult = 1
	attractivenessScore = 0
	debugLog("[TourismService] Ready")
end

function TourismService.setTourismMult(m: number)
	tourismMult = math.max(0.2, m)
end

--- Multiplicative weather/policy layer (combined with setTourismMult).
function TourismService.setWeatherMult(m: number)
	weatherMult = math.clamp(m, 0.2, 1.5)
end

--- Spawn attraction without charging (mega-project completion / restore helpers).
function TourismService.spawnCompleted(kind: string, x: number, z: number): boolean
	x, z = math.floor(x), math.floor(z)
	local def = EconomyConfig.ATTRACTIONS[kind]
	if not def or not GridUtil.inBounds(x, z) then
		return false
	end
	if GridService.hasRoad(x, z) then
		return false
	end
	-- Allow overwriting mega site markers
	local occ = GridService.get(x, z)
	if occ.buildingId and not string.find(occ.buildingId, "mega", 1, true) then
		return false
	end
	for _, a in attractions do
		if a.x == x and a.z == z then
			return false
		end
	end
	local id = "attr" .. tostring(nextId)
	nextId += 1
	local data: Attraction = {
		id = id,
		kind = kind,
		x = x,
		z = z,
		operational = true,
		model = nil,
	}
	data.model = createVisual(data)
	attractions[id] = data
	GridService.setBuilding(x, z, id)
	return true
end

function TourismService.place(_player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	local def = EconomyConfig.ATTRACTIONS[kind]
	if not def then
		return { ok = false, message = "Unknown attraction" }
	end
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	if GridService.hasBuilding(x, z) or GridService.hasRoad(x, z) or GridService.get(x, z).parking then
		return { ok = false, message = "Cell occupied" }
	end
	for _, a in attractions do
		if a.x == x and a.z == z then
			return { ok = false, message = "Already an attraction here" }
		end
	end
	if not GridService.hasRoadAccess(x, z) then
		return { ok = false, message = "Needs road access" }
	end
	if not EconomyService.canAfford(def.cost) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end
	if not EconomyService.trySpend(def.cost, def.displayName) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end

	if not TourismService.spawnCompleted(kind, x, z) then
		EconomyService.refund(def.cost, "Attraction place failed")
		return { ok = false, message = "Could not place attraction" }
	end
	return { ok = true, message = def.displayName .. " opened", cost = def.cost, money = EconomyService.getMoney() }
end

function TourismService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	for id, a in attractions do
		if a.x == x and a.z == z then
			if beforeDemolish then
				beforeDemolish(id)
			end
			local def = EconomyConfig.ATTRACTIONS[a.kind]
			if a.model then
				Architecture.destroy(a.model)
			end
			attractions[id] = nil
			GridService.setBuilding(x, z, nil)
			local refundAmt = if doRefund and def then math.floor(def.cost * 0.25) else 0
			if refundAmt > 0 then
				EconomyService.refund(refundAmt, "Attraction refund")
			end
			local msg = if refundAmt > 0 and def
				then string.format("%s removed (+$%d refund)", def.displayName, refundAmt)
				else "Attraction removed"
			return { ok = true, message = msg, money = EconomyService.getMoney() }
		end
	end
	return nil
end

function TourismService.getMaintenance(): number
	local sum = 0
	for _, a in attractions do
		local def = EconomyConfig.ATTRACTIONS[a.kind]
		if def and a.operational then
			sum += def.maintenance
		end
	end
	return sum
end

function TourismService.getAttractivenessNear(x: number, z: number, radius: number): number
	local bonus = 0
	for _, a in attractions do
		if a.operational then
			local dx, dz = a.x - x, a.z - z
			if dx * dx + dz * dz <= radius * radius then
				local def = EconomyConfig.ATTRACTIONS[a.kind]
				if def then
					bonus += if def.isHotel then EconomyConfig.LAND_HOTEL_BONUS else EconomyConfig.LAND_ATTRACTION_BONUS
				end
			end
		end
	end
	return bonus
end

--- Aggregate tourist arrivals & spending. Returns tourism income (applied by EconomyService).
function TourismService.simulationTick(ctx: {
	happiness: number,
	cleanliness: number,
	crimeRisk: number,
	congestion: number,
	hasRegionalAccess: boolean,
	educationLevel: number?,
}): number
	local attrSum = 0
	local visitorCap = 0
	local rooms = 0
	for _, a in attractions do
		if a.operational then
			local def = EconomyConfig.ATTRACTIONS[a.kind]
			if def then
				attrSum += def.attractiveness
				visitorCap += def.visitorCapacity
				rooms += def.rooms
			end
		end
	end
	attractivenessScore = attrSum

	local safety = math.clamp(1 - (ctx.crimeRisk or 0), 0, 1)
	local clean = math.clamp(ctx.cleanliness or 0.7, 0, 1)
	local congPen = math.clamp((ctx.congestion or 0) / 100, 0, 1) * EconomyConfig.CONGESTION_PENALTY
	local access = if ctx.hasRegionalAccess then EconomyConfig.REGIONAL_ACCESS_BONUS else 0
	local happyFactor = math.clamp((ctx.happiness or 50) / 100, 0.3, 1.2)

	local rawArrivals = EconomyConfig.BASE_TOURIST_ARRIVALS
		+ attrSum * EconomyConfig.ATTRACTIVENESS_TO_ARRIVALS
		+ access
	rawArrivals *= tourismMult * weatherMult * happyFactor
	rawArrivals *= (1 + safety * EconomyConfig.SAFETY_WEIGHT + clean * EconomyConfig.CLEANLINESS_WEIGHT)
	rawArrivals *= (1 - congPen)

	local cap = math.max(visitorCap, rooms * 1.2, 10)
	lastArrivals = math.clamp(math.floor(rawArrivals + 0.5), 0, math.min(cap, EconomyConfig.MAX_TOURISTS_AGGREGATE))

	local overnight = if rooms > 0 then math.min(lastArrivals, rooms) else 0
	lastOccupancy = if rooms > 0 then overnight / rooms else 0
	lastUtilization = if visitorCap > 0
		then math.min(1, lastArrivals / visitorCap)
		else (if attrSum > 0 then 0.5 else 0)

	local spend = lastArrivals * EconomyConfig.SPEND_PER_TOURIST
	spend += overnight * EconomyConfig.SPEND_PER_TOURIST * (EconomyConfig.HOTEL_SPEND_MULT - 1)
	lastSpending = spend
	return spend
end

function TourismService.getStats(): Types.TourismStats
	local hotels, sights = 0, 0
	local rooms = 0
	for _, a in attractions do
		local def = EconomyConfig.ATTRACTIONS[a.kind]
		if def then
			if def.isHotel then
				hotels += 1
				rooms += def.rooms
			else
				sights += 1
			end
		end
	end
	return {
		arrivals = lastArrivals,
		spending = math.floor(lastSpending * 100) / 100,
		hotelOccupancy = math.floor(lastOccupancy * 100),
		attractionUtilization = math.floor(lastUtilization * 100),
		attractiveness = attractivenessScore,
		hotelCount = hotels,
		attractionCount = sights,
		roomCapacity = rooms,
		maintenance = TourismService.getMaintenance(),
		note = if attractivenessScore <= 0
			then "Build parks, museums, or hotels to attract visitors"
			elseif sights > 0 and hotels == 0 then string.format(
				"%d visitors · add a hotel for overnight revenue",
				lastArrivals
			)
			else string.format("%d visitors · hotels %d%% full", lastArrivals, math.floor(lastOccupancy * 100)),
	}
end

function TourismService.getLastSpending(): number
	return lastSpending
end

function TourismService.getAttractiveness(): number
	return attractivenessScore
end

function TourismService.getAt(x: number, z: number): Attraction?
	for _, a in attractions do
		if a.x == x and a.z == z then
			return a
		end
	end
	return nil
end

function TourismService.getRecreationStops(): { { x: number, z: number, label: string } }
	local stops = {}
	for _, attraction in attractions do
		local def = EconomyConfig.ATTRACTIONS[attraction.kind]
		if attraction.operational and def and not def.isHotel then
			table.insert(stops, { x = attraction.x, z = attraction.z, label = def.displayName })
		end
	end
	return stops
end

function TourismService.exportState(): { { id: string, kind: string, x: number, z: number } }
	local list = {}
	for _, a in attractions do
		table.insert(list, { id = a.id, kind = a.kind, x = a.x, z = a.z })
	end
	return list
end

function TourismService.restoreState(list: { any }?, nextCounter: number?)
	TourismService.clearAll()
	if typeof(nextCounter) == "number" and nextCounter == nextCounter and math.abs(nextCounter) < math.huge then
		nextId = math.max(1, math.floor(nextCounter))
	end
	if typeof(list) ~= "table" then
		return
	end
	for _, raw in list do
		if
			typeof(raw) == "table"
			and EconomyConfig.ATTRACTIONS[raw.kind]
			and typeof(raw.x) == "number"
			and typeof(raw.z) == "number"
			and raw.x == raw.x
			and raw.z == raw.z
			and math.abs(raw.x) < math.huge
			and math.abs(raw.z) < math.huge
		then
			local x, z = math.floor(raw.x), math.floor(raw.z)
			if GridUtil.inBounds(x, z) then
				local id = if typeof(raw.id) == "string" then raw.id else ("attr" .. tostring(nextId))
				nextId += 1
				local data: Attraction = {
					id = id,
					kind = raw.kind,
					x = x,
					z = z,
					operational = true,
					model = nil,
				}
				data.model = createVisual(data)
				attractions[id] = data
				GridService.setBuilding(x, z, id)
			end
		end
	end
end

function TourismService.clearAll()
	for _, a in attractions do
		if a.model then
			Architecture.destroy(a.model)
		end
		GridService.setBuilding(a.x, a.z, nil)
	end
	attractions = {}
end

function TourismService.getNextId(): number
	return nextId
end

function TourismService.setNextId(n: number)
	nextId = math.max(1, math.floor(n))
end

return TourismService
