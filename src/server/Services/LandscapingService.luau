--!strict
--[[
	Phase 13 — decorative landscaping (trees / greenery) on empty cells.
	Avoids roads, buildings, and utility facilities. Persists with saves.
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

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local StreetPlanningRules = require(ReplicatedStorage.Shared.StreetPlanningRules)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local TerrainService = require(script.Parent.TerrainService)

local LandscapingService = {}

local TREE_COST = 75
local FOLDER = "Landscaping"
local MAX_TREES = 2500

type Tree = { x: number, z: number, model: Model?, kind: string? }

local reservations: { [string]: { key: string, expiry: number } } = {}
local trees: { [Types.CellKey]: Tree } = {}

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = FOLDER
	f.Parent = city
	return f
end

local function createTree(x: number, z: number): Model
	local model = Instance.new("Model")
	model.Name = "Tree_" .. GridUtil.cellKey(x, z)
	local yBase = TerrainService.getWorldY(x, z)
	local variety = math.abs(x * 73856093 + z * 19349663) % 3

	local function treePart(
		name: string,
		pSize: Vector3,
		pPos: Vector3,
		col: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = mat
		p.Color = col
		if shape then
			p.Shape = shape
		end
		p.Size = pSize
		p.CFrame = CFrame.new(pPos)
		p.Parent = model
		return p
	end

	local trunkH = if variety == 1 then 5.4 elseif variety == 2 then 3.4 else 3.8
	local trunkCol = if variety == 1
		then Color3.fromRGB(78, 52, 36)
		elseif variety == 2 then Color3.fromRGB(206, 202, 194)
		else Color3.fromRGB(96, 66, 42)
	local trunk = treePart(
		"Trunk",
		Vector3.new(0.68, trunkH, 0.68),
		GridUtil.gridToWorld(x, z, yBase + trunkH * 0.5),
		trunkCol,
		Enum.Material.Wood
	)
	treePart(
		"RootCollar",
		Vector3.new(1.1, 0.45, 1.1),
		GridUtil.gridToWorld(x, z, yBase + 0.22),
		trunkCol,
		Enum.Material.Wood
	)

	if variety == 1 then
		-- Conifer evergreen spire with 3 stacked tiers
		local pineCol = Color3.fromRGB(40, 96, 52)
		treePart(
			"Canopy",
			Vector3.new(3.8, 2.4, 3.8),
			GridUtil.gridToWorld(x, z, yBase + 3.6),
			pineCol,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"PineMid",
			Vector3.new(2.8, 2.2, 2.8),
			GridUtil.gridToWorld(x, z, yBase + 5.2),
			Color3.fromRGB(48, 108, 60),
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"PineTop",
			Vector3.new(1.7, 1.9, 1.7),
			GridUtil.gridToWorld(x, z, yBase + 6.7),
			Color3.fromRGB(58, 120, 68),
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	elseif variety == 2 then
		-- Ornamental sakura/birch multi-sphere blossom canopy
		local blossom = Color3.fromRGB(224, 152, 174)
		local blossomLight = Color3.fromRGB(238, 176, 194)
		treePart(
			"Canopy",
			Vector3.new(3.6, 3.0, 3.6),
			GridUtil.gridToWorld(x, z, yBase + 4.4),
			blossom,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"CanopyUpper",
			Vector3.new(2.5, 2.2, 2.5),
			GridUtil.gridToWorld(x, z, yBase + 5.5) + Vector3.new(0.8, 0, -0.5),
			blossomLight,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"CanopySide",
			Vector3.new(2.2, 2.0, 2.2),
			GridUtil.gridToWorld(x, z, yBase + 4.0) + Vector3.new(-0.9, 0, 0.7),
			blossom,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	else
		-- Full broad deciduous oak/maple layered crown
		local leafA = Color3.fromRGB(56, 128, 62)
		local leafB = Color3.fromRGB(72, 144, 72)
		treePart(
			"Canopy",
			Vector3.new(4.0, 3.4, 4.0),
			GridUtil.gridToWorld(x, z, yBase + 4.8),
			leafA,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"CanopyUpper",
			Vector3.new(2.9, 2.5, 2.9),
			GridUtil.gridToWorld(x, z, yBase + 6.0) + Vector3.new(-0.6, 0, -0.4),
			leafB,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		treePart(
			"CanopySide",
			Vector3.new(2.6, 2.3, 2.6),
			GridUtil.gridToWorld(x, z, yBase + 4.4) + Vector3.new(0.95, 0, 0.65),
			leafA,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
	end

	model.PrimaryPart = trunk
	model:SetAttribute("GridX", x)
	model:SetAttribute("GridZ", z)
	model:SetAttribute("Landscaping", "Tree")
	model.Parent = folder()
	return model
end

local function createParkingLot(x: number, z: number): Model
	local model = Instance.new("Model")
	model.Name = "ParkingLot_" .. GridUtil.cellKey(x, z)
	model:SetAttribute("GridX", x)
	model:SetAttribute("GridZ", z)
	model:SetAttribute("ParkingLot", true)
	local center = GridUtil.gridToWorld(x, z, TerrainService.getWorldY(x, z) + 0.12)
	local roadFacing = Vector3.zAxis
	for _, neighbor in GridUtil.neighbors4(x, z) do
		if GridService.hasRoad(neighbor.x, neighbor.z) then
			roadFacing = Vector3.new(neighbor.x - x, 0, neighbor.z - z)
			break
		end
	end
	local frame = CFrame.lookAlong(center, roadFacing)
	local function add(name: string, offset: Vector3, size: Vector3, color: Color3, mat: Enum.Material?): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Anchored = true
		part.Size = size
		part.CFrame = frame * CFrame.new(offset)
		part.Color = color
		part.Material = mat or (if name == "Asphalt" then Enum.Material.Asphalt else Enum.Material.SmoothPlastic)
		part.CanCollide = name == "Asphalt"
		part.CanQuery = name == "Asphalt"
		part.Parent = model
		return part
	end
	model.PrimaryPart = add("Asphalt", Vector3.zero, Vector3.new(15.8, 0.22, 15.8), Color3.fromRGB(55, 58, 65))
	for _, edge in { -5.6, 0, 5.6 } do
		add("Bay line", Vector3.new(edge, 0.13, 0.8), Vector3.new(0.14, 0.025, 11.4), Color3.fromRGB(228, 228, 215))
	end
	for _, bayX in { -2.8, 2.8 } do
		add("Wheel stop", Vector3.new(bayX, 0.22, 5.4), Vector3.new(3.8, 0.18, 0.35), Color3.fromRGB(175, 178, 182))
	end
	-- Raised perimeter concrete curbs, corner planter shrub, blue P signage & lot lamp
	local curbCol = Color3.fromRGB(162, 166, 170)
	add("LotCurb", Vector3.new(0, 0.22, 7.6), Vector3.new(15.8, 0.3, 0.55), curbCol, Enum.Material.Concrete)
	add("LotCurb", Vector3.new(-7.6, 0.22, 0), Vector3.new(0.55, 0.3, 15.8), curbCol, Enum.Material.Concrete)
	add("LotCurb", Vector3.new(7.6, 0.22, 0), Vector3.new(0.55, 0.3, 15.8), curbCol, Enum.Material.Concrete)
	add("LotPlanter", Vector3.new(-6.6, 0.4, -6.6), Vector3.new(2.0, 0.6, 2.0), curbCol, Enum.Material.Concrete)
	add(
		"LotShrub",
		Vector3.new(-6.6, 0.95, -6.6),
		Vector3.new(1.5, 0.8, 1.5),
		Color3.fromRGB(64, 128, 68),
		Enum.Material.Grass
	)
	add(
		"ParkingSignPost",
		Vector3.new(6.8, 2.1, -6.8),
		Vector3.new(0.16, 4.2, 0.16),
		Color3.fromRGB(82, 90, 100),
		Enum.Material.Metal
	)
	local pSign = add(
		"ParkingSign",
		Vector3.new(6.8, 3.8, -6.92),
		Vector3.new(1.2, 1.4, 0.14),
		Color3.fromRGB(44, 118, 204),
		Enum.Material.Metal
	)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.Parent = pSign
	local pLbl = Instance.new("TextLabel")
	pLbl.Size = UDim2.fromScale(1, 1)
	pLbl.BackgroundTransparency = 1
	pLbl.TextColor3 = Color3.new(1, 1, 1)
	pLbl.TextScaled = true
	pLbl.Font = Enum.Font.GothamBold
	pLbl.Text = "P"
	pLbl.Parent = sg

	add(
		"LotLamp",
		Vector3.new(0, 4.4, 7.3),
		Vector3.new(0.24, 8.8, 0.24),
		Color3.fromRGB(58, 66, 76),
		Enum.Material.Metal
	)
	local lampHead = add(
		"LotLampHead",
		Vector3.new(0, 8.85, 6.7),
		Vector3.new(0.85, 0.24, 1.2),
		Color3.fromRGB(255, 232, 175),
		Enum.Material.Neon
	)
	lampHead:AddTag("CityStreetLight")
	model.Parent = folder()
	return model
end

local function supportsParking(x: number, z: number): boolean
	if not GridUtil.inBounds(x, z) or not GridService.hasRoad(x, z) then
		return false
	end
	local roads = require(script.Parent.RoadService)
	local def = RoadCatalog.get(roads.getRoadType(x, z))
	return def.allowsZoning and def.allowsVehicles and not def.elevated
end

function LandscapingService.getParkingAccess(x: number, z: number): Types.CellKey?
	for _, neighbor in GridUtil.neighbors4(x, z) do
		if supportsParking(neighbor.x, neighbor.z) then
			return GridUtil.cellKey(neighbor.x, neighbor.z)
		end
	end
	return nil
end

function LandscapingService.getParkingBayWorldPoint(key: string, slotHint: number?): Vector3?
	local lot = trees[key]
	local x, z = GridUtil.parseKey(key)
	if lot and lot.kind == "ParkingLot" then
		local center = GridUtil.gridToWorld(x, z, TerrainService.getWorldY(x, z) + 0.24)
		local baySide = if (slotHint or 0) % 2 == 0 then -2.8 else 2.8
		return center + Vector3.new(baySide, 0, 0)
	end
	if supportsParking(x, z) then
		local roads = require(script.Parent.RoadService)
		return roads.getPedestrianSurface(x, z)
	end
	return nil
end

function LandscapingService.getBaseCurbCapacity(x: number, z: number): number
	return if supportsParking(x, z) then StreetPlanningRules.CURB_SPACES else 0
end

local function parkingCapacity(key: string): number
	local lot = trees[key]
	local x, z = GridUtil.parseKey(key)
	if lot and lot.kind == "ParkingLot" and LandscapingService.getParkingAccess(x, z) then
		return StreetPlanningRules.LOT_SPACES
	end
	if ReleaseConfig.ENABLE_LOCAL_ECONOMY then
		local district = require(script.Parent.DistrictService).getDistrictAt(x, z)
		if district and district.policies.ClearCurbParking then
			return 0
		end
	end
	return LandscapingService.getBaseCurbCapacity(x, z)
end

local function parkingUse(key: string): number
	local count = 0
	for owner, reservation in reservations do
		if reservation.expiry <= os.clock() then
			reservations[owner] = nil
		elseif reservation.key == key then
			count += 1
		end
	end
	return count
end

function LandscapingService.availableParking(key: string): boolean
	return parkingUse(key) < parkingCapacity(key)
end

function LandscapingService.reserveParking(key: string, owner: string): boolean
	if not LandscapingService.availableParking(key) then
		return false
	end
	reservations[owner] = { key = key, expiry = os.clock() + 450 }
	return true
end

function LandscapingService.canArriveAtParking(key: string, owner: string, access: string): boolean
	local entry = reservations[owner]
	if not entry or entry.key ~= key or entry.expiry <= os.clock() or parkingCapacity(key) == 0 then
		return false
	end
	local x, z = GridUtil.parseKey(key)
	return key == access or LandscapingService.getParkingAccess(x, z) == access
end

function LandscapingService.releaseParking(owner: string, parked: boolean?)
	local entry = reservations[owner]
	if parked and entry then
		entry.expiry = os.clock() + 25
	else
		reservations[owner] = nil
	end
end

function LandscapingService.getParkingStats(): (number, number)
	local used, capacity = 0, 0
	local roadService = require(script.Parent.RoadService)
	for key in roadService.getGraph() do
		capacity += parkingCapacity(key)
	end
	for key, lot in trees do
		if lot.kind == "ParkingLot" then
			capacity += parkingCapacity(key)
		end
	end
	for owner, entry in reservations do
		if entry.expiry > os.clock() and parkingCapacity(entry.key) > 0 then
			used += 1
		else
			reservations[owner] = nil
		end
	end
	return used, capacity
end

function LandscapingService.init()
	folder()
	trees = {}
	debugLog("[LandscapingService] Decorative trees ready")
end

function LandscapingService.getTreeCost(): number
	return TREE_COST
end

function LandscapingService.hasTree(x: number, z: number): boolean
	return trees[GridUtil.cellKey(x, z)] ~= nil
end

function LandscapingService.placeTree(_player: Player, x: number, z: number, kind: string?): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	local parking = kind == "ParkingLot"
	if kind ~= nil and (not parking or not ReleaseConfig.ENABLE_STREETS_PILOT) then
		return { ok = false, message = "Unknown landscape item" }
	end
	local cost = if parking then StreetPlanningRules.LOT_PRICE else TREE_COST
	local key = GridUtil.cellKey(x, z)
	local railOverlaps = parking
		and ReleaseConfig.ENABLE_TRAINS
		and require(script.Parent.RailService).isCellReserved(x, z)
	if parking and (railOverlaps or not LandscapingService.getParkingAccess(x, z) or GridService.hasZone(x, z)) then
		return { ok = false, message = "Build beside a local street on an unzoned tile" }
	end
	if trees[key] then
		return { ok = false, message = "Tree already here" }
	end
	local count = 0
	for _ in trees do
		count += 1
	end
	if count >= MAX_TREES then
		return { ok = false, message = "Tree limit reached" }
	end
	local occ = GridService.get(x, z)
	if occ.hasRoad or occ.buildingId or occ.utilityFacilityId or occ.busStopId or (parking and occ.utilityConduit) then
		return { ok = false, message = "Cannot plant on occupied cell" }
	end
	if not EconomyService.trySpend(cost, if parking then "Parking lot" else "Tree") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	trees[key] = { x = x, z = z, model = if parking then createParkingLot(x, z) else createTree(x, z), kind = kind }
	if parking then
		GridService.setParking(x, z, true)
	end
	return {
		ok = true,
		message = if parking then "Parking lot built" else "Tree planted",
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

function LandscapingService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local key = GridUtil.cellKey(x, z)
	local t = trees[key]
	if not t then
		return nil
	end
	if t.model then
		t.model:Destroy()
	end
	trees[key] = nil
	if t.kind == "ParkingLot" then
		GridService.setParking(x, z, false)
		for owner, entry in reservations do
			if entry.key == key then
				reservations[owner] = nil
			end
		end
	end
	if doRefund then
		EconomyService.refund(
			math.floor((if t.kind == "ParkingLot" then StreetPlanningRules.LOT_PRICE else TREE_COST) * 0.25),
			"Landscape removal"
		)
	end
	return {
		ok = true,
		message = if t.kind == "ParkingLot" then "Parking lot removed" else "Tree removed",
		money = EconomyService.getMoney(),
	}
end

function LandscapingService.getGreenBonusNear(x: number, z: number, radius: number): number
	local bonus = 0
	local r2 = radius * radius
	for _, t in trees do
		local dx, dz = t.x - x, t.z - z
		if t.kind ~= "ParkingLot" and dx * dx + dz * dz <= r2 then
			bonus += 0.35
		end
	end
	return math.min(bonus, 8)
end

function LandscapingService.exportState(): { { x: number, z: number, kind: string? } }
	local list = {}
	for _, t in trees do
		table.insert(list, { x = t.x, z = t.z, kind = t.kind })
	end
	return list
end

function LandscapingService.restoreState(list: { any }?)
	LandscapingService.clearAll()
	if typeof(list) ~= "table" then
		return
	end
	for _, e in list do
		if typeof(e) == "table" and typeof(e.x) == "number" and typeof(e.z) == "number" then
			local x, z = math.floor(e.x), math.floor(e.z)
			if GridUtil.inBounds(x, z) and not GridService.hasRoad(x, z) and not GridService.hasBuilding(x, z) then
				local key = GridUtil.cellKey(x, z)
				if not trees[key] then
					local parking = e.kind == "ParkingLot"
					if parking and (GridService.hasZone(x, z) or not GridService.canPlaceZone(x, z)) then
						continue
					end
					trees[key] = {
						x = x,
						z = z,
						kind = if parking then "ParkingLot" else nil,
						model = if parking then createParkingLot(x, z) else createTree(x, z),
					}
					if parking then
						GridService.setParking(x, z, true)
					end
				end
			end
		end
	end
end

function LandscapingService.clearAll()
	for _, t in trees do
		if t.kind == "ParkingLot" then
			GridService.setParking(t.x, t.z, false)
		end
		if t.model then
			t.model:Destroy()
		end
	end
	trees = {}
	table.clear(reservations)
end

function LandscapingService.getCount(): number
	local n = 0
	for _ in trees do
		n += 1
	end
	return n
end

return LandscapingService
