--!strict
--[[
	Procedural Roblox BasePart builders for trains, halts, track segments, and
	level crossings. Respects RailModelRules Part ceilings and uses built-in
	materials only (zero invented Asset/SoundIds).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)

local RailModelKit = {}

local DARK_METAL = Color3.fromRGB(36, 42, 48)
local STEEL = Color3.fromRGB(118, 130, 140)
local GLASS = Color3.fromRGB(27, 54, 68)
local CONCRETE = Color3.fromRGB(136, 139, 135)
local BALLAST = Color3.fromRGB(102, 98, 92)
local SLEEPER = Color3.fromRGB(108, 110, 108)
local WARM_LAMP = Color3.fromRGB(255, 248, 225)
local TAIL_LAMP = Color3.fromRGB(215, 48, 42)
local AMBER_LED = Color3.fromRGB(245, 178, 56)

local GEO = RailModelRules.TRACK_GEOMETRY

local function toColor3(rgb: RailModelRules.Rgb): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	collidable: boolean?,
	shape: ("Wedge" | "Cylinder")?
): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		p = block
	end
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = collidable == true
	p.CanTouch = false
	p.CanQuery = collidable == true
	p.Parent = parent
	return p
end

local function resolveTier(tier: RailModelRules.QualityTier?): RailModelRules.QualityTier
	if tier == "Far" or tier == "Low" or tier == "Medium" or tier == "High" then
		return tier
	end
	return "Medium"
end

local function addStopMarker(
	add: (string, Vector3, CFrame, Color3, Enum.Material, boolean?) -> BasePart,
	x: number,
	z: number,
	stripeCol: Color3
)
	add("StopMarkerPost", Vector3.new(0.24, 3.4, 0.24), CFrame.new(x, 3.7, z), DARK_METAL, Enum.Material.Metal, false)
	local sign = add(
		"StopMarkerSign",
		Vector3.new(1.5, 1.5, 0.18),
		CFrame.new(x, 5.4, z) * CFrame.Angles(0, 0, math.rad(45)),
		WARM_LAMP,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 40
		sg.Parent = sign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = stripeCol
		lbl.BackgroundTransparency = 0.1
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = WARM_LAMP
		lbl.Text = "2C\nSTOP"
		lbl.Parent = sg
	end
end

function RailModelKit.buildPowerCar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	trainStyle: RailModelRules.TrainStyle?
): (Model, number)
	local t = resolveTier(tier)
	local style: RailModelRules.TrainStyle = if trainStyle == "Express" then "Express" else "Commuter"
	local liv = RailModelRules.liveryForStyle(style, seed)
	local bodyCol, stripeCol, roofCol, accentCol =
		toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof), toColor3(liv.accent)
	local bodyMat = if liv.name == "SilverCrimson"
			or liv.name == "SlateEmerald"
			or liv.name == "PearlTeal"
		then Enum.Material.Metal
		else Enum.Material.SmoothPlastic

	local model = Instance.new("Model")
	model.Name = "RailPowerCar"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local shell = add("Shell", Vector3.new(8.6, 8.5, 18), CFrame.new(), bodyCol, bodyMat)
	model.PrimaryPart = shell

	if t == "Far" then
		add("Roof", Vector3.new(7.4, 0.55, 17.6), CFrame.new(0, 4.52, 0), roofCol, Enum.Material.SmoothPlastic)
		add(
			"NoseFront",
			Vector3.new(8.4, 7.2, 4.0),
			CFrame.new(0, -0.65, -11.0),
			bodyCol,
			Enum.Material.SmoothPlastic,
			"Wedge"
		)
		add(
			"NoseBack",
			Vector3.new(8.4, 7.2, 4.0),
			CFrame.new(0, -0.65, 11.0) * CFrame.Angles(0, math.pi, 0),
			bodyCol,
			Enum.Material.SmoothPlastic,
			"Wedge"
		)
		add("Stripe", Vector3.new(8.7, 0.55, 18), CFrame.new(0, -0.9, 0), stripeCol, Enum.Material.Metal)
		return model, count
	end

	add("RoofCap", Vector3.new(7.4, 0.55, 17.6), CFrame.new(0, 4.52, 0), roofCol, Enum.Material.SmoothPlastic)
	add("Underframe", Vector3.new(7.4, 1.0, 10.0), CFrame.new(0, -4.55, 0), DARK_METAL, Enum.Material.Metal)

	local noseLen = if style == "Express" then 4.6 else 4.0
	local noseOffset = if style == "Express" then 11.3 else 11.0
	local nosePitch = if style == "Express" then -math.rad(60) else -math.rad(56)

	for _, endSign in { -1, 1 } do
		add("Bogie", Vector3.new(5.2, 1.2, 3.0), CFrame.new(0, -4.65, endSign * 6.0), DARK_METAL, Enum.Material.Metal)
		local yaw = if endSign == -1 then 0 else math.pi
		local noseCf = CFrame.new(0, -0.65, endSign * noseOffset) * CFrame.Angles(0, yaw, 0)
		add("CabNose", Vector3.new(8.4, 7.2, noseLen), noseCf, bodyCol, bodyMat, "Wedge")
		add(
			"FrontGlassMask",
			Vector3.new(if style == "Express" then 7.8 else 7.4, 0.14, 3.2),
			noseCf * CFrame.new(0, 1.38, 0.72) * CFrame.Angles(nosePitch, 0, 0),
			DARK_METAL,
			Enum.Material.SmoothPlastic
		)
		add(
			"Windscreen",
			Vector3.new(if style == "Express" then 6.8 else 6.4, 0.14, 2.8),
			noseCf * CFrame.new(0, 1.5, 0.85) * CFrame.Angles(nosePitch, 0, 0),
			GLASS,
			Enum.Material.Glass
		)
		local lampColor = if endSign == -1 then WARM_LAMP else TAIL_LAMP
		if t == "High" then
			for _, side in { -1, 1 } do
				add(
					"Headlamp",
					Vector3.new(0.95, 0.38, 0.18),
					noseCf * CFrame.new(side * 2.4, -2.9, -2.02),
					lampColor,
					Enum.Material.Neon
				)
				add(
					"CabSideWindow",
					Vector3.new(0.14, 2.0, 1.6),
					CFrame.new(side * 4.32, 1.25, endSign * 8.1),
					GLASS,
					Enum.Material.Glass
				)
			end
			add(
				"NoseSkirt",
				Vector3.new(8.2, 0.8, 3.6),
				noseCf * CFrame.new(0, -3.9, 0.1),
				DARK_METAL,
				Enum.Material.Metal
			)
			add("Coupler", Vector3.new(1.2, 0.5, 1.4), noseCf * CFrame.new(0, -4.4, -2.0), STEEL, Enum.Material.Metal)
		else
			add(
				"Headlamp",
				Vector3.new(5.2, 0.34, 0.18),
				noseCf * CFrame.new(0, -2.9, -2.02),
				lampColor,
				Enum.Material.Neon
			)
		end
		if t == "Medium" or t == "High" then
			add("HvacPod", Vector3.new(3.4, 0.5, 2.8), CFrame.new(0, 5.0, endSign * 4.2), roofCol, Enum.Material.Metal)
			add(
				"DestBoard",
				Vector3.new(3.4, 0.4, 0.16),
				noseCf * CFrame.new(0, 2.95, 1.55),
				AMBER_LED,
				Enum.Material.Neon
			)
			for _, axle in { -0.95, 0.95 } do
				local w = add(
					"Wheelset",
					Vector3.new(4.3, 1.1, 1.1),
					CFrame.new(0, -4.8, endSign * 6.0 + axle),
					STEEL,
					Enum.Material.Metal,
					"Cylinder"
				)
				w:SetAttribute("BaseY", -4.8)
				w:SetAttribute("BaseZ", endSign * 6.0 + axle)
			end
			if t == "Medium" then
				local csw = add(
					"CabSideWindow",
					Vector3.new(8.68, 1.9, 1.6),
					CFrame.new(0, 1.25, endSign * 8.1),
					GLASS,
					Enum.Material.Glass
				)
				CollectionService:AddTag(csw, "CityWindowGlow")
			end
		end
	end

	for _, side in { -1, 1 } do
		add(
			"WaistStripe",
			Vector3.new(0.12, 0.55, 18),
			CFrame.new(side * 4.32, -0.9, 0),
			stripeCol,
			Enum.Material.Metal
		)
		if t == "High" then
			add(
				"RoofAccentStripe",
				Vector3.new(0.12, 0.28, 18),
				CFrame.new(side * 4.32, 3.85, 0),
				stripeCol,
				Enum.Material.Metal
			)
		end
		for _, doorZ in { -6.1, 6.1 } do
			local doorPart = add(
				"Door",
				Vector3.new(0.12, 7.0, 4.0),
				CFrame.new(side * 4.32, -0.65, doorZ),
				accentCol,
				Enum.Material.SmoothPlastic
			)
			doorPart:SetAttribute("DoorSide", side)
			doorPart:SetAttribute("BaseX", side * 4.32)
			doorPart:SetAttribute("BaseY", -0.65)
			doorPart:SetAttribute("BaseZ", doorZ)
			if t == "Medium" or t == "High" then
				local dg = add(
					"DoorGlass",
					Vector3.new(0.15, 2.4, 2.4),
					CFrame.new(side * 4.33, 0.9, doorZ),
					GLASS,
					Enum.Material.Glass
				)
				dg:SetAttribute("DoorSide", side)
				dg:SetAttribute("BaseX", side * 4.33)
				dg:SetAttribute("BaseY", 0.9)
				dg:SetAttribute("BaseZ", doorZ)
				CollectionService:AddTag(dg, "CityWindowGlow")
			end
		end
		if t == "Low" then
			local ws = add(
				"WindowStrip",
				Vector3.new(0.12, 2.2, 7.6),
				CFrame.new(side * 4.33, 1.25, 0),
				GLASS,
				Enum.Material.Glass
			)
			CollectionService:AddTag(ws, "CityWindowGlow")
		elseif t == "Medium" then
			for _, wz in { -1.9, 1.9 } do
				local win = add(
					"Window",
					Vector3.new(0.12, 2.2, 3.0),
					CFrame.new(side * 4.33, 1.25, wz),
					GLASS,
					Enum.Material.Glass
				)
				CollectionService:AddTag(win, "CityWindowGlow")
			end
		else
			for _, wz in { -2.85, -0.95, 0.95, 2.85 } do
				local win = add(
					"Window",
					Vector3.new(0.12, 2.2, 1.55),
					CFrame.new(side * 4.33, 1.25, wz),
					GLASS,
					Enum.Material.Glass
				)
				CollectionService:AddTag(win, "CityWindowGlow")
			end
		end
	end

	return model, count
end

function RailModelKit.buildTrailerCar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	trainStyle: RailModelRules.TrainStyle?
): (Model, number)
	local t = resolveTier(tier)
	local style: RailModelRules.TrainStyle = if trainStyle == "Express" then "Express" else "Commuter"
	local liv = RailModelRules.liveryForStyle(style, seed)
	local bodyCol, stripeCol, roofCol, accentCol =
		toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof), toColor3(liv.accent)
	local bodyMat = if liv.name == "SilverCrimson"
			or liv.name == "SlateEmerald"
			or liv.name == "PearlTeal"
		then Enum.Material.Metal
		else Enum.Material.SmoothPlastic
	local floorCol = Color3.fromRGB(58, 62, 68)
	local seatCol = stripeCol:Lerp(Color3.fromRGB(48, 56, 68), 0.45)

	local model = Instance.new("Model")
	model.Name = "RailTrailerCar"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?,
		collidable: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collidable == true, shape)
	end

	local function addSeat(name: string, cf: CFrame, seatIndex: number): Seat
		count += 1
		local seat = Instance.new("Seat")
		seat.Name = name
		seat.Size = Vector3.new(4.0, 0.5, 1.5)
		seat.CFrame = cf
		seat.Color = seatCol
		seat.Material = Enum.Material.Fabric
		seat.Anchored = true
		seat.CanCollide = false
		seat.CanTouch = true
		seat.CanQuery = true
		seat:SetAttribute("SeatIndex", seatIndex)
		seat.Parent = model
		return seat
	end

	if t == "Far" then
		local shell = add("Shell", Vector3.new(8.6, 8.5, 24), CFrame.new(), bodyCol, bodyMat)
		model.PrimaryPart = shell
		add("Underframe", Vector3.new(7.4, 1.0, 12.0), CFrame.new(0, -4.55, 0), DARK_METAL, Enum.Material.Metal)
		add("Roof", Vector3.new(7.4, 0.55, 23.6), CFrame.new(0, 4.52, 0), roofCol, Enum.Material.SmoothPlastic)
		add("Stripe", Vector3.new(8.7, 0.55, 24), CFrame.new(0, -0.9, 0), stripeCol, Enum.Material.Metal)
		return model, count
	end

	local floor =
		add("Floor", Vector3.new(8.6, 0.4, 24), CFrame.new(0, -4.05, 0), floorCol, Enum.Material.Slate, nil, true)
	model.PrimaryPart = floor
	model:SetAttribute("PrimaryOffsetY", -4.05)

	add(
		"RoofCap",
		Vector3.new(8.4, 0.55, 23.8),
		CFrame.new(0, 4.52, 0),
		roofCol,
		Enum.Material.SmoothPlastic,
		nil,
		true
	)
	add("Underframe", Vector3.new(7.4, 1.0, 12.0), CFrame.new(0, -4.55, 0), DARK_METAL, Enum.Material.Metal)
	add("FrontBulkhead", Vector3.new(8.4, 8.1, 0.3), CFrame.new(0, 0.2, 11.85), bodyCol, bodyMat, nil, true)
	add("RearBulkhead", Vector3.new(8.4, 8.1, 0.3), CFrame.new(0, 0.2, -11.85), bodyCol, bodyMat, nil, true)

	for _, endSign in { -1, 1 } do
		add("Bogie", Vector3.new(5.2, 1.2, 3.0), CFrame.new(0, -4.65, endSign * 7.5), DARK_METAL, Enum.Material.Metal)
		if t == "Medium" or t == "High" then
			for _, axle in { -0.95, 0.95 } do
				local w = add(
					"Wheelset",
					Vector3.new(4.3, 1.1, 1.1),
					CFrame.new(0, -4.8, endSign * 7.5 + axle),
					STEEL,
					Enum.Material.Metal,
					"Cylinder"
				)
				w:SetAttribute("BaseY", -4.8)
				w:SetAttribute("BaseZ", endSign * 7.5 + axle)
			end
		end
		if t == "High" then
			add("Coupler", Vector3.new(1.2, 0.5, 1.4), CFrame.new(0, -4.5, endSign * 12.5), STEEL, Enum.Material.Metal)
		end
	end

	if t == "Medium" or t == "High" then
		add("HvacPod", Vector3.new(3.4, 0.5, 2.8), CFrame.new(0, 5.0, 4.5), roofCol, Enum.Material.Metal)
	end
	if t == "High" then
		add("HvacPodRear", Vector3.new(3.4, 0.5, 2.8), CFrame.new(0, 5.0, -4.5), roofCol, Enum.Material.Metal)
		add("Bellows", Vector3.new(6.0, 7.0, 1.2), CFrame.new(0, -0.35, 12.4), DARK_METAL, Enum.Material.Fabric)
		add("PantographBase", Vector3.new(2.2, 0.25, 2.2), CFrame.new(0, 4.9, 0), DARK_METAL, Enum.Material.Metal)
		add(
			"PantographLowerArm",
			Vector3.new(0.18, 0.18, 2.2),
			CFrame.new(0, 5.45, 0.55) * CFrame.Angles(math.rad(32), 0, 0),
			STEEL,
			Enum.Material.Metal
		)
		add(
			"PantographUpperArm",
			Vector3.new(0.16, 0.16, 2.1),
			CFrame.new(0, 6.25, 0.45) * CFrame.Angles(-math.rad(28), 0, 0),
			STEEL,
			Enum.Material.Metal
		)
		add("PantographHead", Vector3.new(3.4, 0.14, 0.35), CFrame.new(0, 6.75, -0.45), DARK_METAL, Enum.Material.Metal)
	end

	local seatIdx = 0
	for _, side in { -1, 1 } do
		local sideLabel = if side == -1 then "L" else "R"
		local doorPrefix = if side == -1 then "DoorLeft_" else "DoorRight_"
		local seatYaw = if side == -1 then -math.rad(90) else math.rad(90)

		add(
			"LowerWallCenter",
			Vector3.new(0.24, 4.1, 10.2),
			CFrame.new(side * 4.18, -1.80, 0),
			bodyCol,
			bodyMat,
			nil,
			true
		)
		add("UpperHeader", Vector3.new(0.24, 1.8, 23.4), CFrame.new(side * 4.18, 3.35, 0), bodyCol, bodyMat, nil, true)

		if t == "Medium" or t == "High" then
			for _, endSign in { -1, 1 } do
				add(
					"CornerPillar",
					Vector3.new(0.24, 6.3, 3.2),
					CFrame.new(side * 4.18, -0.70, endSign * 10.1),
					bodyCol,
					bodyMat,
					nil,
					true
				)
			end
			add(
				"SeatBackrest",
				Vector3.new(0.3, 1.9, 8.8),
				CFrame.new(side * 3.92, -1.65, 0),
				seatCol,
				Enum.Material.Fabric
			)
		end

		if t == "High" then
			add(
				"WaistStripe",
				Vector3.new(0.12, 0.55, 10.2),
				CFrame.new(side * 4.32, -0.9, 0),
				stripeCol,
				Enum.Material.Metal
			)
			add(
				"RoofAccentStripe",
				Vector3.new(0.12, 0.28, 24),
				CFrame.new(side * 4.32, 3.85, 0),
				stripeCol,
				Enum.Material.Metal
			)
		end

		for i, seatZ in { -2.4, 2.4 } do
			seatIdx += 1
			addSeat(
				"Seat_" .. sideLabel .. tostring(i),
				CFrame.new(side * 3.25, -2.85, seatZ) * CFrame.Angles(0, seatYaw, 0),
				seatIdx
			)
		end

		for doorIdx, doorZ in { -6.8, 6.8 } do
			local doorPart = add(
				doorPrefix .. tostring(doorIdx),
				Vector3.new(0.18, 6.3, 3.6),
				CFrame.new(side * 4.18, -0.70, doorZ),
				accentCol,
				Enum.Material.SmoothPlastic,
				nil,
				true
			)
			doorPart:SetAttribute("DoorSide", side)
			doorPart:SetAttribute("BaseX", side * 4.18)
			doorPart:SetAttribute("BaseY", -0.70)
			doorPart:SetAttribute("BaseZ", doorZ)

			if t == "Medium" or t == "High" then
				local dg = add(
					"DoorGlass_" .. sideLabel .. tostring(doorIdx),
					Vector3.new(0.20, 2.2, 2.0),
					CFrame.new(side * 4.19, 1.35, doorZ),
					GLASS,
					Enum.Material.Glass
				)
				dg.Transparency = 0.55
				dg:SetAttribute("DoorSide", side)
				dg:SetAttribute("BaseX", side * 4.19)
				dg:SetAttribute("BaseY", 1.35)
				dg:SetAttribute("BaseZ", doorZ)
				CollectionService:AddTag(dg, "CityWindowGlow")
			end
		end

		if t == "Low" or t == "Medium" then
			local ws = add(
				"WindowStrip",
				Vector3.new(0.12, 2.2, 10.0),
				CFrame.new(side * 4.18, 1.35, 0),
				GLASS,
				Enum.Material.Glass
			)
			ws.Transparency = 0.55
			CollectionService:AddTag(ws, "CityWindowGlow")
		else
			for _, wz in { -3.3, 0, 3.3 } do
				local win = add(
					"Window",
					Vector3.new(0.12, 2.2, 2.8),
					CFrame.new(side * 4.18, 1.35, wz),
					GLASS,
					Enum.Material.Glass
				)
				win.Transparency = 0.55
				CollectionService:AddTag(win, "CityWindowGlow")
			end
		end
	end

	return model, count
end

function RailModelKit.buildSmallHalt(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailSmallHalt"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local trackBed = add(
		"TrackBed",
		Vector3.new(6.8, GEO.BALLAST_HEIGHT, 56),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		BALLAST,
		Enum.Material.Pebble,
		true
	)
	model.PrimaryPart = trackBed
	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add("Platform", Vector3.new(10, 2, 56), CFrame.new(-8.5, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	add(
		"Canopy",
		Vector3.new(8.5, 0.4, 32),
		CFrame.new(-8.5, 12.2, 0),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("SignBoard", Vector3.new(0.3, 1.4, 7), CFrame.new(-13.1, 5.2, 0), stripeCol, Enum.Material.SmoothPlastic, false)

	if t == "Far" then
		return model, count
	end

	add(
		"EdgeStripe",
		Vector3.new(0.6, 0.08, 56),
		CFrame.new(-3.8, 2.02, 0),
		AMBER_LED,
		Enum.Material.SmoothPlastic,
		false
	)
	add(
		"Ramp",
		Vector3.new(6, 0.5, 6),
		CFrame.new(-16.0, 0.9, 0) * CFrame.Angles(0, 0, math.rad(16)),
		CONCRETE,
		Enum.Material.Concrete,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-10.0, 2.45, -8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add("TicketKiosk", Vector3.new(2.2, 4.2, 3.6), CFrame.new(-12.0, 4.1, 10), DARK_METAL, Enum.Material.Metal, true)

	local postOffsets = if t == "Low" then { -12, 12 } else { -12, 0, 12 }
	for _, pz in postOffsets do
		add("CanopyPost", Vector3.new(0.45, 10.2, 0.45), CFrame.new(-12.1, 7.1, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.45, 10.2, 0.45), CFrame.new(-5.7, 7.1, pz), STEEL, Enum.Material.Metal, true)
	end
	addStopMarker(add, -4.0, -22, stripeCol)
	if t == "Low" then
		return model, count
	end

	add("FasciaStripe", Vector3.new(0.2, 0.5, 32), CFrame.new(-4.25, 12.2, 0), stripeCol, Enum.Material.Metal, false)
	add("TicketRoof", Vector3.new(3.2, 0.3, 4.4), CFrame.new(-12.0, 6.35, 10), stripeCol, Enum.Material.Metal, false)
	for _, bz in { 0, 8 } do
		add(
			"Bench",
			Vector3.new(1.6, 0.9, 5),
			CFrame.new(-10.0, 2.45, bz),
			Color3.fromRGB(122, 86, 58),
			Enum.Material.Wood,
			true
		)
	end
	for _, sz in { -16, 16 } do
		add(
			"Sleeper",
			Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
			CFrame.new(0, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	for _, lz in { -22, 22 } do
		add("LampPost", Vector3.new(0.35, 6.2, 0.35), CFrame.new(-5.7, 5.1, lz), DARK_METAL, Enum.Material.Metal, true)
	end

	if t == "High" then
		for _, sz in { -24, -8, 8, 24 } do
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.new(0, GEO.SLEEPER_Y, sz),
				SLEEPER,
				Enum.Material.Concrete,
				false
			)
		end
		for _, lz in { -22, 22 } do
			add(
				"LampHead",
				Vector3.new(0.7, 0.25, 0.7),
				CFrame.new(-5.7, 8.3, lz),
				WARM_LAMP,
				Enum.Material.Neon,
				false
			)
			add(
				"SignPost",
				Vector3.new(0.3, 2.4, 0.3),
				CFrame.new(-13.1, 3.2, lz * 0.1),
				STEEL,
				Enum.Material.Metal,
				false
			)
			add(
				"SafetyBollard",
				Vector3.new(0.45, 1.4, 0.45),
				CFrame.new(-13.0, 2.7, lz * 0.8),
				AMBER_LED,
				Enum.Material.Metal,
				true
			)
			add(
				"TrashBin",
				Vector3.new(1.0, 1.6, 1.0),
				CFrame.new(-12.0, 2.8, lz * 0.5),
				DARK_METAL,
				Enum.Material.Metal,
				true
			)
		end
	end

	return model, count
end

function RailModelKit.buildThroughStation(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailThroughStation"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local mainPlat =
		add("Platform", Vector3.new(9, 2, 56), CFrame.new(-10, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = mainPlat
	add("PlatformEast", Vector3.new(9, 2, 56), CFrame.new(10, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	for _, tx in { -3.5, 3.5 } do
		add(
			"TrackBed",
			Vector3.new(6.4, GEO.BALLAST_HEIGHT, 56),
			CFrame.new(tx, GEO.BALLAST_Y, 0),
			BALLAST,
			Enum.Material.Pebble,
			true
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(tx - GEO.GAUGE_HALF, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(tx + GEO.GAUGE_HALF, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add(
		"Canopy",
		Vector3.new(28, 0.5, 34),
		CFrame.new(0, 12.6, 0),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("Overpass", Vector3.new(26, 1.2, 6), CFrame.new(0, 11.2, 0), CONCRETE, Enum.Material.Concrete, true)
	add("SignBoard", Vector3.new(0.4, 1.8, 9), CFrame.new(-14.6, 5.4, 0), stripeCol, Enum.Material.SmoothPlastic, false)
	if t == "Far" then
		return model, count
	end

	for _, ex in { -5.7, 5.7 } do
		add(
			"EdgeStripe",
			Vector3.new(0.5, 0.08, 56),
			CFrame.new(ex, 2.02, 0),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for _, pz in { -14, 14 } do
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(-12, 7.3, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(12, 7.3, pz), STEEL, Enum.Material.Metal, true)
	end
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-11, 2.45, -8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(11, 2.45, 8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add("TicketHall", Vector3.new(4, 5.2, 8), CFrame.new(-12.5, 4.6, 0), DARK_METAL, Enum.Material.Metal, true)
	addStopMarker(add, -5.8, -22, stripeCol)
	if t == "Low" then
		return model, count
	end

	for _, pz in { -6, 6 } do
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(-12, 7.3, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(12, 7.3, pz), STEEL, Enum.Material.Metal, true)
	end
	for _, side in { -1, 1 } do
		add(
			"FasciaStripe",
			Vector3.new(0.25, 0.5, 34),
			CFrame.new(side * 14.1, 12.6, 0),
			stripeCol,
			Enum.Material.Metal,
			false
		)
		add(
			"Bench",
			Vector3.new(1.6, 0.9, 5),
			CFrame.new(side * 11, 2.45, -side * 8),
			Color3.fromRGB(122, 86, 58),
			Enum.Material.Wood,
			true
		)
		add(
			"LampPost",
			Vector3.new(0.35, 6.2, 0.35),
			CFrame.new(side * 9, 5.1, 22),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -16, 16 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	if t == "Medium" then
		return model, count
	end

	for _, side in { -1, 1 } do
		add(
			"LampHead",
			Vector3.new(0.7, 0.25, 0.7),
			CFrame.new(side * 9, 8.3, 22),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		add("DestBoard", Vector3.new(0.3, 1.0, 4.5), CFrame.new(side * 8, 7.5, 0), AMBER_LED, Enum.Material.Neon, false)
		add(
			"SafetyBollard",
			Vector3.new(0.45, 1.4, 0.45),
			CFrame.new(-14.2, 2.7, side * 18),
			AMBER_LED,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -24, 24 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	return model, count
end

function RailModelKit.buildTerminal(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailTerminal"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local concourse =
		add("Concourse", Vector3.new(28, 8, 12), CFrame.new(0, 4, -22), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = concourse
	add("Platform", Vector3.new(7, 2, 44), CFrame.new(-10.5, 1, 6), CONCRETE, Enum.Material.Concrete, true)
	add("PlatformEast", Vector3.new(7, 2, 44), CFrame.new(10.5, 1, 6), CONCRETE, Enum.Material.Concrete, true)
	for _, tx in { -3.5, 3.5 } do
		add(
			"TrackBed",
			Vector3.new(6.4, GEO.BALLAST_HEIGHT, 44),
			CFrame.new(tx, GEO.BALLAST_Y, 6),
			BALLAST,
			Enum.Material.Pebble,
			true
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 44),
			CFrame.new(tx - GEO.GAUGE_HALF, GEO.RAIL_Y, 6),
			STEEL,
			Enum.Material.Metal,
			false
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 44),
			CFrame.new(tx + GEO.GAUGE_HALF, GEO.RAIL_Y, 6),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add(
		"Canopy",
		Vector3.new(28, 0.6, 44),
		CFrame.new(0, 12.8, 6),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("BufferStop", Vector3.new(4.2, 2.2, 1.4), CFrame.new(-3.5, 1.5, -14.5), TAIL_LAMP, Enum.Material.Metal, true)
	add(
		"SignBoard",
		Vector3.new(12, 2.0, 0.4),
		CFrame.new(0, 9.6, -28.2),
		stripeCol,
		Enum.Material.SmoothPlastic,
		false
	)
	if t == "Far" then
		return model, count
	end

	add("ConcourseRoof", Vector3.new(30, 0.8, 14), CFrame.new(0, 8.4, -22), stripeCol, Enum.Material.Metal, false)
	add("BufferStop", Vector3.new(4.2, 2.2, 1.4), CFrame.new(3.5, 1.5, -14.5), TAIL_LAMP, Enum.Material.Metal, true)
	for _, ex in { -6.7, 6.7 } do
		add(
			"EdgeStripe",
			Vector3.new(0.5, 0.08, 44),
			CFrame.new(ex, 2.02, 6),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for _, pz in { -8, 22 } do
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(-12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
	end
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-10.5, 2.45, 4),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(10.5, 2.45, 4),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	addStopMarker(add, -6.8, -12, stripeCol)
	if t == "Low" then
		return model, count
	end

	for _, pz in { 2, 12 } do
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(-12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
	end
	add("FasciaStripe", Vector3.new(28.2, 0.5, 0.3), CFrame.new(0, 12.8, 28.1), stripeCol, Enum.Material.Metal, false)
	for _, side in { -1, 1 } do
		add(
			"DestBoard",
			Vector3.new(4.2, 1.2, 0.3),
			CFrame.new(side * 5.5, 6.8, -15.8),
			AMBER_LED,
			Enum.Material.Neon,
			false
		)
		add(
			"TicketKiosk",
			Vector3.new(3, 4.2, 2.4),
			CFrame.new(side * 10, 4.1, -14),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
		add(
			"LampPost",
			Vector3.new(0.35, 6.2, 0.35),
			CFrame.new(side * 9.5, 5.1, 24),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -4, 14 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	if t == "Medium" then
		return model, count
	end

	for _, side in { -1, 1 } do
		add(
			"LampHead",
			Vector3.new(0.7, 0.25, 0.7),
			CFrame.new(side * 9.5, 8.3, 24),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		add(
			"BufferBeam",
			Vector3.new(4.4, 0.4, 0.6),
			CFrame.new(side * 3.5, 2.5, -14.2),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
		add(
			"SafetyBollard",
			Vector3.new(0.45, 1.4, 0.45),
			CFrame.new(side * 12, 2.7, -28),
			AMBER_LED,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { 4, 22 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	add("ClockTower", Vector3.new(2.8, 5.4, 2.8), CFrame.new(0, 11.2, -24), DARK_METAL, Enum.Material.Metal, false)
	return model, count
end

function RailModelKit.buildFreightLocomotive(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local bodyCol, stripeCol, roofCol = toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof)

	local model = Instance.new("Model")
	model.Name = "RailPowerCar"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local chassis = add("Shell", Vector3.new(8.2, 1.4, 24), CFrame.new(0, -3.5, 0), DARK_METAL, Enum.Material.Metal)
	model.PrimaryPart = chassis
	model:SetAttribute("PrimaryOffsetY", -3.5)

	if t == "Far" then
		add("CabHouse", Vector3.new(7.8, 6.2, 6.5), CFrame.new(0, 0.2, -5.5), bodyCol, Enum.Material.Metal)
		add("LongHood", Vector3.new(6.2, 5.4, 14.0), CFrame.new(0, -0.2, 4.5), bodyCol, Enum.Material.Metal)
		add("NoseHood", Vector3.new(6.2, 3.6, 3.4), CFrame.new(0, -1.0, -10.5), bodyCol, Enum.Material.Metal)
		add("Stripe", Vector3.new(8.3, 0.55, 24), CFrame.new(0, -2.5, 0), stripeCol, Enum.Material.SmoothPlastic)
		return model, count
	end

	add("CabHouse", Vector3.new(8.0, 6.4, 6.6), CFrame.new(0, 0.3, -5.4), bodyCol, Enum.Material.Metal)
	add("CabRoof", Vector3.new(8.2, 0.4, 7.0), CFrame.new(0, 3.65, -5.4), roofCol, Enum.Material.Metal)
	add("LongHood", Vector3.new(5.8, 5.4, 13.8), CFrame.new(0, -0.1, 4.6), bodyCol, Enum.Material.Metal)
	add("ShortNose", Vector3.new(5.8, 3.4, 3.2), CFrame.new(0, -1.1, -10.3), bodyCol, Enum.Material.Metal)
	add("Windscreen", Vector3.new(6.8, 1.8, 0.14), CFrame.new(0, 1.8, -8.72), GLASS, Enum.Material.Glass)
	add("ExhaustStack", Vector3.new(1.4, 1.2, 2.2), CFrame.new(0, 3.1, 2.4), DARK_METAL, Enum.Material.Metal)
	add("DynamicBrakeFan", Vector3.new(2.2, 0.6, 2.6), CFrame.new(0, 2.8, -0.8), STEEL, Enum.Material.Metal)

	for _, endSign in { -1, 1 } do
		add("Bogie", Vector3.new(5.4, 1.2, 3.4), CFrame.new(0, -4.65, endSign * 6.0), DARK_METAL, Enum.Material.Metal)
		add("Coupler", Vector3.new(1.4, 0.6, 1.8), CFrame.new(0, -4.2, endSign * 12.6), STEEL, Enum.Material.Metal)
		local lampColor = if endSign == -1 then WARM_LAMP else TAIL_LAMP
		add("Headlamp", Vector3.new(2.0, 0.5, 0.2), CFrame.new(0, -0.6, endSign * 12.0), lampColor, Enum.Material.Neon)
	end
	for _, side in { -1, 1 } do
		add(
			"WaistStripe",
			Vector3.new(0.15, 0.55, 24),
			CFrame.new(side * 4.12, -2.5, 0),
			stripeCol,
			Enum.Material.Metal
		)
		add(
			"CabDoor",
			Vector3.new(0.14, 4.4, 1.8),
			CFrame.new(side * 4.02, -0.2, -5.4),
			DARK_METAL,
			Enum.Material.Metal
		)
		if t == "Medium" or t == "High" then
			add(
				"WalkwayDeck",
				Vector3.new(1.2, 0.25, 23.6),
				CFrame.new(side * 3.5, -2.75, 0),
				STEEL,
				Enum.Material.DiamondPlate
			)
			add(
				"FuelTank",
				Vector3.new(0.4, 1.6, 7.6),
				CFrame.new(side * 2.6, -4.4, 0),
				DARK_METAL,
				Enum.Material.Metal
			)
			add(
				"RadiatorGrille",
				Vector3.new(0.16, 1.8, 4.4),
				CFrame.new(side * 2.92, 1.3, 8.2),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
		if t == "High" then
			add(
				"Handrail",
				Vector3.new(0.1, 1.6, 23.4),
				CFrame.new(side * 4.05, -1.9, 0),
				AMBER_LED,
				Enum.Material.Metal
			)
			add(
				"DitchLight",
				Vector3.new(0.55, 0.55, 0.25),
				CFrame.new(side * 2.2, -2.6, -12.05),
				WARM_LAMP,
				Enum.Material.Neon
			)
			for _, endSign in { -1, 1 } do
				add(
					"Stairwell",
					Vector3.new(1.0, 1.4, 1.0),
					CFrame.new(side * 3.5, -3.5, endSign * 11.4),
					DARK_METAL,
					Enum.Material.Metal
				)
			end
		end
	end
	if t == "Medium" or t == "High" then
		for _, endSign in { -1, 1 } do
			for _, axle in { -1.0, 1.0 } do
				local w = add(
					"Wheelset",
					Vector3.new(4.3, 1.1, 1.1),
					CFrame.new(0, -4.8, endSign * 6.0 + axle),
					STEEL,
					Enum.Material.Metal,
					"Cylinder"
				)
				w:SetAttribute("BaseY", -4.8)
				w:SetAttribute("BaseZ", endSign * 6.0 + axle)
			end
		end
	end
	if t == "High" then
		add("HornCluster", Vector3.new(0.9, 0.35, 1.2), CFrame.new(0, 4.0, -4.5), STEEL, Enum.Material.Metal)
		add("NumberBoard", Vector3.new(2.8, 0.5, 0.2), CFrame.new(0, 3.05, -8.8), WARM_LAMP, Enum.Material.Neon)
	end

	return model, count
end

function RailModelKit.buildContainerFlatcar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	loaded: boolean?
): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local sillCol = toColor3(liv.stripe)
	local isLoaded = loaded ~= false
	local cargoKeys = { "Raw", "Materials", "Goods", "Food", "Consumer" }
	local norm = if typeof(seed) == "number"
			and seed == seed
			and math.abs(seed) < math.huge
		then math.abs(math.floor(seed))
		else 0
	local c1 = EconomyConfig.RESOURCES[cargoKeys[(norm % #cargoKeys) + 1]].color
	local c2 = EconomyConfig.RESOURCES[cargoKeys[((norm + 2) % #cargoKeys) + 1]].color

	local model = Instance.new("Model")
	model.Name = "RailTrailerCar"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local deck = add("Deck", Vector3.new(8.2, 0.55, 24), CFrame.new(0, -3.9, 0), DARK_METAL, Enum.Material.Metal)
	model.PrimaryPart = deck
	model:SetAttribute("PrimaryOffsetY", -3.9)
	add("Underframe", Vector3.new(6.8, 0.85, 14.0), CFrame.new(0, -4.5, 0), DARK_METAL, Enum.Material.Metal)

	local cont1 = add("CargoContainer", Vector3.new(7.4, 5.2, 10.6), CFrame.new(0, -1.0, -5.6), c1, Enum.Material.Metal)
	cont1.Transparency = if isLoaded then 0 else 1
	local cont2 = add("CargoContainer", Vector3.new(7.4, 5.2, 10.6), CFrame.new(0, -1.0, 5.6), c2, Enum.Material.Metal)
	cont2.Transparency = if isLoaded then 0 else 1

	if t == "Far" then
		return model, count
	end

	add("SideSillStripe", Vector3.new(8.3, 0.25, 24), CFrame.new(0, -3.7, 0), sillCol, Enum.Material.Metal)
	for _, endSign in { -1, 1 } do
		add(
			"BulkheadEnd",
			Vector3.new(8.0, 2.2, 0.4),
			CFrame.new(0, -2.6, endSign * 11.8),
			DARK_METAL,
			Enum.Material.Metal
		)
		add("Bogie", Vector3.new(5.2, 1.2, 3.0), CFrame.new(0, -4.65, endSign * 7.5), DARK_METAL, Enum.Material.Metal)
		add("Coupler", Vector3.new(1.2, 0.5, 1.6), CFrame.new(0, -4.4, endSign * 12.6), STEEL, Enum.Material.Metal)
		if t == "Medium" or t == "High" then
			for _, axle in { -0.95, 0.95 } do
				local w = add(
					"Wheelset",
					Vector3.new(4.3, 1.1, 1.1),
					CFrame.new(0, -4.8, endSign * 7.5 + axle),
					STEEL,
					Enum.Material.Metal,
					"Cylinder"
				)
				w:SetAttribute("BaseY", -4.8)
				w:SetAttribute("BaseZ", endSign * 7.5 + axle)
			end
			for _, side in { -1, 1 } do
				add(
					"TwistLockCorner",
					Vector3.new(0.45, 0.45, 0.45),
					CFrame.new(side * 3.7, -3.4, endSign * 10.8),
					AMBER_LED,
					Enum.Material.Metal
				)
			end
		end
	end

	if t == "High" then
		for _, side in { -1, 1 } do
			for _, cz in { -8.0, 8.0 } do
				add(
					"SideStake",
					Vector3.new(0.28, 2.2, 0.28),
					CFrame.new(side * 4.05, -2.6, cz),
					STEEL,
					Enum.Material.Metal
				)
			end
			add(
				"BrakeWheelPost",
				Vector3.new(0.24, 1.6, 0.24),
				CFrame.new(side * 3.6, -2.9, 11.9),
				AMBER_LED,
				Enum.Material.Metal
			)
		end
		for _, cz in { -5.6, 5.6 } do
			local rib = add(
				"CargoContainer",
				Vector3.new(7.55, 0.6, 0.5),
				CFrame.new(0, 1.35, cz),
				DARK_METAL,
				Enum.Material.Metal
			)
			rib.Transparency = if isLoaded then 0 else 1
		end
	end

	return model, count
end

function RailModelKit.buildDepot(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailDepot"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collidable: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collidable == true)
	end

	local basePad =
		add("BasePad", Vector3.new(28, 0.5, 56), CFrame.new(0, 0.25, 0), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = basePad
	add(
		"TrackBed",
		Vector3.new(6.8, GEO.BALLAST_HEIGHT, 56.25),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		BALLAST,
		Enum.Material.Pebble,
		false
	)

	if t == "Far" then
		add("ShedBody", Vector3.new(14, 10, 44), CFrame.new(0, 5.2, 0), DARK_METAL, Enum.Material.Metal, true)
		add("Roof", Vector3.new(15, 0.8, 46), CFrame.new(0, 10.6, 0), STEEL, Enum.Material.Metal, false)
		add("Stripe", Vector3.new(14.4, 0.5, 44), CFrame.new(0, 9.2, 0), stripeCol, Enum.Material.Metal, false)
		add("OfficeWing", Vector3.new(8, 6, 14), CFrame.new(-10, 3.2, 0), CONCRETE, Enum.Material.Concrete, true)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56.25),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	for _, side in { -1, 1 } do
		add("SideWall", Vector3.new(0.8, 10.5, 44), CFrame.new(side * 6.8, 5.5, 0), STEEL, Enum.Material.Metal, true)
		add(
			"WalkwayApron",
			Vector3.new(5.5, 0.6, 54),
			CFrame.new(side * 9.8, 0.8, 0),
			CONCRETE,
			Enum.Material.Concrete,
			true
		)
		add(
			"FloodlightPost",
			Vector3.new(0.4, 8.5, 0.4),
			CFrame.new(side * 12, 4.5, -24),
			DARK_METAL,
			Enum.Material.Metal,
			false
		)
	end
	add("RoofShed", Vector3.new(14.8, 0.8, 45), CFrame.new(0, 11.1, 0), DARK_METAL, Enum.Material.Metal, false)
	add("HeaderFront", Vector3.new(14.0, 2.6, 0.6), CFrame.new(0, 9.6, -22), DARK_METAL, Enum.Material.Metal, false)
	add("HeaderBack", Vector3.new(14.0, 2.6, 0.6), CFrame.new(0, 9.6, 22), DARK_METAL, Enum.Material.Metal, false)
	add("OfficeBlock", Vector3.new(6.0, 6.4, 14.0), CFrame.new(-10.5, 3.7, 4), CONCRETE, Enum.Material.Concrete, true)
	add("DestBoard", Vector3.new(5.2, 1.2, 0.3), CFrame.new(0, 9.5, -22.4), AMBER_LED, Enum.Material.Neon, false)
	add("FasciaStripe", Vector3.new(14.9, 0.5, 45.2), CFrame.new(0, 10.7, 0), stripeCol, Enum.Material.Metal, false)

	if t == "Medium" or t == "High" then
		for _, sz in { -18, -6, 6, 18 } do
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.55),
				CFrame.new(0, GEO.SLEEPER_Y, sz),
				SLEEPER,
				Enum.Material.Concrete,
				false
			)
		end
		for _, endSign in { -1, 1 } do
			add(
				"BayDoorFrame",
				Vector3.new(1.0, 9.0, 0.8),
				CFrame.new(endSign * 5.6, 4.8, -22),
				AMBER_LED,
				Enum.Material.Metal,
				false
			)
			add(
				"ToolCabinet",
				Vector3.new(1.6, 3.2, 3.6),
				CFrame.new(-5.2, 2.2, endSign * 12),
				DARK_METAL,
				Enum.Material.Metal,
				false
			)
			add(
				"Skylight",
				Vector3.new(4.2, 0.3, 14.0),
				CFrame.new(endSign * 3.2, 11.55, 0),
				GLASS,
				Enum.Material.Glass,
				false
			)
		end
	end

	if t == "High" then
		for _, sz in { -16, -6, 6, 16 } do
			add("RoofTruss", Vector3.new(13.0, 0.5, 0.5), CFrame.new(0, 10.2, sz), STEEL, Enum.Material.Metal, false)
		end
		for _, side in { -1, 1 } do
			add(
				"CraneGantry",
				Vector3.new(0.8, 0.8, 38),
				CFrame.new(side * 4.5, 9.2, 0),
				AMBER_LED,
				Enum.Material.Metal,
				false
			)
			add(
				"CatenaryMast",
				Vector3.new(0.32, GEO.CATENARY_MAST_HEIGHT, 0.32),
				CFrame.new(side * 5.6, GEO.CATENARY_MAST_HEIGHT * 0.5, 25),
				STEEL,
				Enum.Material.Metal,
				false
			)
			add(
				"FloodLampHead",
				Vector3.new(0.9, 0.35, 0.9),
				CFrame.new(side * 12, 8.9, -24),
				WARM_LAMP,
				Enum.Material.Neon,
				false
			)
		end
	end

	return model, count
end

function RailModelKit.buildTrackSegment(
	shape: string,
	tier: RailModelRules.QualityTier?,
	elevation: number?,
	rampSlope: number?
): (Model, number)
	local t = resolveTier(tier)
	local elev = math.clamp(elevation or 0, 0, 2)
	local elevH = elev * 12
	local cellLen = Config.GRID_SIZE
	local half = cellLen * 0.5
	local slope = if shape == "Straight" and elev >= 1 and (rampSlope == 1 or rampSlope == -1) then rampSlope else 0
	local pitch = slope * math.atan2(12, cellLen)

	local model = Instance.new("Model")
	model.Name = "RailTrack_" .. shape
	local count = 0
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false)
	end

	local deckMat = if elev >= 1 then Enum.Material.Concrete else Enum.Material.Pebble
	local deckColor = if elev >= 1 then CONCRETE else BALLAST

	if shape == "CurveLeft" or shape == "CurveRight" then
		local sign = if shape == "CurveRight" then 1 else -1
		local deckW = if elev >= 1 then 7.6 else 6.8
		local anchor = add(
			"Ballast",
			Vector3.new(deckW, GEO.BALLAST_HEIGHT, cellLen + 0.25),
			CFrame.new(0, GEO.BALLAST_Y, 0),
			deckColor,
			deckMat
		)
		model.PrimaryPart = anchor

		if t == "Far" then
			add(
				"RailStrip",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(sign * half * 0.45, GEO.RAIL_Y, -half * 0.45) * CFrame.Angles(0, -sign * math.rad(45), 0),
				STEEL,
				Enum.Material.Metal
			)
			return model, count
		end

		local arcCenter = Vector3.new(sign * half, 0, -half)
		local pStart = Vector3.new(0, 0, -half)
		local pEnd = Vector3.new(sign * half, 0, -cellLen)
		local arcChordCf = CFrame.lookAt((pStart + pEnd) * 0.5, pEnd)

		if t == "Low" then
			if elev >= 1 then
				add(
					"Pier",
					Vector3.new(2.8, elevH, 2.8),
					CFrame.new(0, -elevH * 0.5, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
			else
				add(
					"BallastArc",
					Vector3.new(7.4, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
					arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
					deckColor,
					deckMat
				)
			end
			add(
				"RailStrip",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(0, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
			add(
				"RailStripArc",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, (pEnd - pStart).Magnitude + 0.6),
				arcChordCf * CFrame.new(0, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
			return model, count
		end

		-- Medium (8 parts) and High (12 parts): twin lead rails + concentric inner/outer curved chords
		for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
			add(
				"Rail",
				Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(rx, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
		end

		if elev >= 1 then
			add("Pier", Vector3.new(2.8, elevH, 2.8), CFrame.new(0, -elevH * 0.5, 0), CONCRETE, Enum.Material.Concrete)
			if t == "High" then
				add(
					"BallastArc",
					Vector3.new(deckW + 0.8, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
					arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
					deckColor,
					deckMat
				)
				add(
					"Parapet",
					Vector3.new(0.45, 1.25, cellLen + 0.25),
					CFrame.new(-sign * 3.6, 0.625, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
			end
		else
			add(
				"BallastArc",
				Vector3.new(7.4, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
				arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
				deckColor,
				deckMat
			)
		end

		local arcSteps = if t == "High" then 3 else 2
		for stepIdx = 1, arcSteps do
			local a0 = ((stepIdx - 1) / arcSteps) * (math.pi * 0.5)
			local a1 = (stepIdx / arcSteps) * (math.pi * 0.5)
			for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
				local rRad = half - sign * rx
				local rp0 = arcCenter + Vector3.new(-sign * rRad * math.cos(a0), 0, -rRad * math.sin(a0))
				local rp1 = arcCenter + Vector3.new(-sign * rRad * math.cos(a1), 0, -rRad * math.sin(a1))
				local rMid = (rp0 + rp1) * 0.5
				add(
					"Rail",
					Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, (rp1 - rp0).Magnitude + 0.35),
					CFrame.lookAt(rMid, rp1) * CFrame.new(0, GEO.RAIL_Y, 0),
					STEEL,
					Enum.Material.Metal
				)
			end
		end

		if t == "High" and elev == 0 then
			local am = math.pi * 0.25
			local tanDir = arcCenter + Vector3.new(-sign * half * math.cos(am + 0.05), 0, -half * math.sin(am + 0.05))
			local sPos = arcCenter + Vector3.new(-sign * half * math.cos(am), 0, -half * math.sin(am))
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.new(0, GEO.SLEEPER_Y, 0),
				SLEEPER,
				Enum.Material.Concrete
			)
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.lookAt(sPos, tanDir) * CFrame.new(0, GEO.SLEEPER_Y, 0),
				SLEEPER,
				Enum.Material.Concrete
			)
		end
		return model, count
	end

	local len = (if slope ~= 0 then math.sqrt(cellLen * cellLen + 144) else cellLen) + 0.25
	local deckSize = Vector3.new(if elev >= 1 then 7.6 else 6.8, GEO.BALLAST_HEIGHT, len)
	local ballast = add("Ballast", deckSize, CFrame.new(0, GEO.BALLAST_Y, 0), deckColor, deckMat)
	model.PrimaryPart = ballast

	if t == "Far" then
		add(
			"RailStrip",
			Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, len),
			CFrame.new(0, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, len),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	if elev >= 1 then
		local pierH = if slope ~= 0 then math.max(1, elevH - 6) else elevH
		local pierRot = if slope ~= 0 then CFrame.Angles(-pitch, 0, 0) else CFrame.identity
		if t == "Low" then
			add(
				"Pier",
				Vector3.new(2.8, pierH, 2.8),
				pierRot * CFrame.new(0, -pierH * 0.5, 0),
				CONCRETE,
				Enum.Material.Concrete
			)
		else
			for _, px in { -4.6, 4.6 } do
				add(
					"BridgePier",
					Vector3.new(1.6, pierH, 1.8),
					pierRot * CFrame.new(px, -pierH * 0.5, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
				add(
					"BridgeGirder",
					Vector3.new(0.55, 1.85, len),
					CFrame.new(px * 0.78, -0.35, 0),
					STEEL,
					Enum.Material.Metal
				)
			end
		end
	end

	local sleepers = if elev >= 1
		then (if t == "Low" then 0 elseif t == "Medium" then 1 else 3)
		elseif t == "Low" then 1
		elseif t == "Medium" then 5
		else 7
	for s = 1, sleepers do
		local zOff = -len * 0.4 + (s - 1) * (len * 0.8 / math.max(1, sleepers - 1))
		if sleepers == 1 then
			zOff = 0
		end
		add(
			"Sleeper",
			Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
			CFrame.new(0, GEO.SLEEPER_Y, zOff),
			SLEEPER,
			Enum.Material.Concrete
		)
	end

	if t == "High" then
		add(
			"CatenaryMast",
			Vector3.new(0.32, GEO.CATENARY_MAST_HEIGHT, 0.32),
			CFrame.new(GEO.CATENARY_MAST_X, GEO.CATENARY_MAST_HEIGHT * 0.5, 0),
			STEEL,
			Enum.Material.Metal
		)
		add(
			"CatenaryArm",
			Vector3.new(6.0, 0.22, 0.22),
			CFrame.new(-2.6, GEO.CATENARY_ARM_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	return model, count
end

function RailModelKit.buildLevelCrossing(tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local model = Instance.new("Model")
	model.Name = "RailLevelCrossing"
	local count = 0
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false)
	end

	local len = Config.GRID_SIZE + 0.25
	local apron = add(
		"Apron",
		Vector3.new(12.4, GEO.BALLAST_HEIGHT, len),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		CONCRETE,
		Enum.Material.Concrete
	)
	model.PrimaryPart = apron

	if t == "Far" then
		add("Beacon", Vector3.new(1, 3, 1), CFrame.new(-5.5, 1.6, -4.5), TAIL_LAMP, Enum.Material.Neon)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, len),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	for _, side in { -1, 1 } do
		add("Post", Vector3.new(0.4, 5.2, 0.4), CFrame.new(side * 5.2, 2.6, side * 4.5), STEEL, Enum.Material.Metal)
		if t == "Medium" or t == "High" then
			add(
				"StopLamp",
				Vector3.new(0.5, 0.5, 0.3),
				CFrame.new(side * 5.2, 4.4, side * 4.2),
				TAIL_LAMP,
				Enum.Material.Neon
			)
			add(
				"GateArm",
				Vector3.new(5.4, 0.2, 0.2),
				CFrame.new(side * 2.5, 2.2, side * 4.5),
				Color3.fromRGB(235, 235, 235),
				Enum.Material.SmoothPlastic
			)
			add(
				"GateTip",
				Vector3.new(1.4, 0.22, 0.22),
				CFrame.new(side * 0.4, 2.2, side * 4.5),
				TAIL_LAMP,
				Enum.Material.SmoothPlastic
			)
		end
		if t == "High" then
			add(
				"Crossbuck",
				Vector3.new(2.0, 0.35, 0.12),
				CFrame.new(side * 5.2, 4.9, side * 4.3) * CFrame.Angles(0, 0, math.rad(35)),
				WARM_LAMP,
				Enum.Material.SmoothPlastic
			)
			add(
				"PedGate",
				Vector3.new(1.8, 0.16, 0.16),
				CFrame.new(side * 4.2, 1.8, side * 4.5),
				AMBER_LED,
				Enum.Material.SmoothPlastic
			)
			add(
				"ControlBox",
				Vector3.new(1.2, 2.0, 1.0),
				CFrame.new(side * 6.4, 1.0, side * 4.5),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	end
	if t == "Low" then
		add(
			"SignPlate",
			Vector3.new(1.8, 0.6, 0.15),
			CFrame.new(-5.2, 3.6, -4.3),
			AMBER_LED,
			Enum.Material.SmoothPlastic
		)
	end

	return model, count
end

return RailModelKit
