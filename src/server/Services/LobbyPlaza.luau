--!strict
local LobbyPlaza = {}

function LobbyPlaza.build(parent: Instance, parkourRules: any?): Model
	local plaza = Instance.new("Model")
	plaza.Name = "Foundry Arrival Plaza"

	local resolvedParkour = parkourRules
	if not resolvedParkour then
		local okParkour, mod = pcall(function()
			return require(game:GetService("ReplicatedStorage").Shared.LobbyParkourRules)
		end)
		if okParkour and mod then
			resolvedParkour = mod
		end
	end

	local stone = Color3.fromRGB(187, 177, 158)
	local lightStone = Color3.fromRGB(214, 206, 190)
	local grout = Color3.fromRGB(76, 88, 91)
	local slate = Color3.fromRGB(43, 62, 68)
	local darkSteel = Color3.fromRGB(34, 42, 48)
	local copper = Color3.fromRGB(76, 134, 121)
	local brass = Color3.fromRGB(178, 137, 78)
	local terracotta = Color3.fromRGB(154, 86, 66)
	local glassTeal = Color3.fromRGB(110, 168, 180)
	local water = Color3.fromRGB(46, 126, 140)
	local warm = Color3.fromRGB(255, 224, 168)
	local gateTeal = Color3.fromRGB(62, 205, 190)

	local function makePart(
		container: Instance,
		name: string,
		size: Vector3,
		position: Vector3,
		color: Color3,
		material: Enum.Material,
		solid: boolean?
	): Part
		local item = Instance.new("Part")
		item.Name = name
		item.Size = size
		item.Position = position
		item.Color = color
		item.Material = material
		item.Anchored = true
		item.CanCollide = solid == true
		item.CanTouch = false
		item.TopSurface = Enum.SurfaceType.Smooth
		item.BottomSurface = Enum.SurfaceType.Smooth
		item.Parent = container
		return item
	end

	-- Surrounding park lawn, coastal harbor water, and distant city skyline silhouette
	makePart(
		plaza,
		"Harbor water",
		Vector3.new(520, 1.5, 440),
		Vector3.new(0, -3.2, -30),
		water,
		Enum.Material.Glass,
		false
	).Reflectance =
		0.22
	makePart(
		plaza,
		"Park grounds",
		Vector3.new(250, 2, 210),
		Vector3.new(0, -2.15, 0),
		Color3.fromRGB(88, 114, 82),
		Enum.Material.Grass,
		true
	)
	makePart(
		plaza,
		"Harbor quay",
		Vector3.new(254, 1.4, 8),
		Vector3.new(0, -1.35, -104),
		stone,
		Enum.Material.Concrete,
		true
	)

	local skylineSpecs = {
		{ x = -135, z = -158, w = 22, h = 68, d = 22, c = Color3.fromRGB(98, 114, 126) },
		{ x = -96, z = -172, w = 26, h = 92, d = 24, c = Color3.fromRGB(84, 102, 118) },
		{ x = -48, z = -168, w = 20, h = 58, d = 20, c = Color3.fromRGB(116, 124, 130) },
		{ x = 44, z = -170, w = 24, h = 76, d = 22, c = Color3.fromRGB(94, 114, 126) },
		{ x = 94, z = -165, w = 28, h = 104, d = 24, c = Color3.fromRGB(78, 98, 114) },
		{ x = 138, z = -152, w = 20, h = 62, d = 20, c = Color3.fromRGB(110, 120, 128) },
		{ x = -138, z = 45, w = 20, h = 48, d = 24, c = Color3.fromRGB(108, 116, 122) },
		{ x = 138, z = 48, w = 20, h = 52, d = 24, c = Color3.fromRGB(96, 110, 120) },
	}
	for _, s in skylineSpecs do
		local tower = makePart(
			plaza,
			"Skyline tower",
			Vector3.new(s.w, s.h, s.d),
			Vector3.new(s.x, s.h / 2 - 2.5, s.z),
			s.c,
			Enum.Material.SmoothPlastic,
			false
		)
		local beacon = makePart(
			plaza,
			"Skyline crown",
			Vector3.new(s.w * 0.78, 1.2, s.d * 0.78),
			Vector3.new(s.x, s.h - 2.0, s.z),
			warm,
			Enum.Material.Neon,
			false
		)
		beacon.Transparency = 0.2
		tower.CastShadow = false
	end

	-- Main plaza stonework, walks, and safe perimeter walls
	makePart(
		plaza,
		"Plaza foundation",
		Vector3.new(152, 2, 116),
		Vector3.new(0, -1, 0),
		grout,
		Enum.Material.Slate,
		true
	)
	makePart(
		plaza,
		"Main concourse",
		Vector3.new(104, 0.14, 88),
		Vector3.new(0, 0.07, 0),
		stone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		plaza,
		"Arrival walk",
		Vector3.new(20, 0.2, 108),
		Vector3.new(0, 0.1, 0),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		plaza,
		"Crosswalk terrace",
		Vector3.new(112, 0.18, 14),
		Vector3.new(0, 0.09, 0),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	for z = -38, 42, 6 do
		makePart(
			plaza,
			"Paver joint",
			Vector3.new(18, 0.02, 0.08),
			Vector3.new(0, 0.21, z),
			grout,
			Enum.Material.Concrete
		)
	end

	for _, side in { -1, 1 } do
		makePart(
			plaza,
			"Perimeter wall",
			Vector3.new(0.75, 2.8, 116),
			Vector3.new(side * 75.6, 1.4, 0),
			slate,
			Enum.Material.Concrete,
			true
		)
		makePart(
			plaza,
			"Perimeter wall",
			Vector3.new(152, 2.8, 0.75),
			Vector3.new(0, 1.4, side * 57.6),
			slate,
			Enum.Material.Concrete,
			true
		)
		local sideBoundary = makePart(
			plaza,
			"Plaza boundary",
			Vector3.new(0.5, 14, 116),
			Vector3.new(side * 75.6, 7, 0),
			slate,
			Enum.Material.Concrete,
			true
		)
		local endBoundary = makePart(
			plaza,
			"Plaza boundary",
			Vector3.new(152, 14, 0.5),
			Vector3.new(0, 7, side * 57.6),
			slate,
			Enum.Material.Concrete,
			true
		)
		sideBoundary.Transparency = 1
		endBoundary.Transparency = 1

		-- Twin reflecting pools flanking the south walk
		makePart(
			plaza,
			"Basin coping",
			Vector3.new(15, 0.5, 22),
			Vector3.new(side * 24, 0.25, 19),
			stone,
			Enum.Material.Concrete,
			true
		)
		local pool = makePart(
			plaza,
			"Reflecting water",
			Vector3.new(14.1, 0.06, 21.1),
			Vector3.new(side * 24, 0.52, 19),
			water,
			Enum.Material.Glass
		)
		pool.Reflectance = 0.2
		for _, rz in { 13, 19, 25 } do
			local ripple = makePart(
				plaza,
				"Water ripple",
				Vector3.new(2.4, 0.02, 0.14),
				Vector3.new(side * 24 + (rz - 19) * 0.2, 0.56, rz),
				Color3.fromRGB(132, 198, 196),
				Enum.Material.SmoothPlastic
			)
			ripple.Transparency = 0.3
		end

		-- Courtyard tree planters + lamps + benches
		for _, z in { -22, -9, 10, 29 } do
			local x = side * 38
			makePart(
				plaza,
				"Terraced planter",
				Vector3.new(6.2, 0.6, 6.2),
				Vector3.new(x, 0.3, z),
				stone,
				Enum.Material.Concrete,
				true
			)
			makePart(
				plaza,
				"Planting bed",
				Vector3.new(5.5, 0.1, 5.5),
				Vector3.new(x, 0.62, z),
				Color3.fromRGB(78, 102, 66),
				Enum.Material.Grass
			)
			makePart(
				plaza,
				"Tree trunk",
				Vector3.new(0.58, 5.2, 0.58),
				Vector3.new(x, 3.2, z),
				Color3.fromRGB(108, 82, 54),
				Enum.Material.Wood,
				true
			)
			local crown = makePart(
				plaza,
				"Tree crown",
				Vector3.new(5.8, 6.2, 5.8),
				Vector3.new(x, 6.5, z),
				Color3.fromRGB(82, 132, 92),
				Enum.Material.Grass
			)
			crown.Shape = Enum.PartType.Ball
			local top = makePart(
				plaza,
				"New leaves",
				Vector3.new(3.8, 4.5, 4.0),
				Vector3.new(x + side * 0.9, 8.1, z - 0.8),
				Color3.fromRGB(115, 156, 102),
				Enum.Material.Grass
			)
			top.Shape = Enum.PartType.Ball
		end
		for idx, z in { -24, -10, 12, 32 } do
			local x = side * 12.5
			makePart(
				plaza,
				"Path lamp",
				Vector3.new(0.28, 7.2, 0.28),
				Vector3.new(x, 3.6, z),
				darkSteel,
				Enum.Material.Metal
			)
			local lantern = makePart(
				plaza,
				"Amber lantern",
				Vector3.new(0.84, 0.64, 0.84),
				Vector3.new(x, 7.3, z),
				warm,
				Enum.Material.Neon
			)
			if idx <= 3 then
				local light = Instance.new("PointLight")
				light.Color = warm
				light.Range = 16
				light.Brightness = 0.6
				light.Parent = lantern
			end
		end
		for _, bz in { -14, 32.8 } do
			makePart(
				plaza,
				"Bench legs",
				Vector3.new(5.2, 0.72, 1.3),
				Vector3.new(side * 24, 0.36, bz),
				darkSteel,
				Enum.Material.Metal
			)
			makePart(
				plaza,
				"Bench seat",
				Vector3.new(6.4, 0.22, 1.8),
				Vector3.new(side * 24, 0.85, bz),
				Color3.fromRGB(148, 110, 74),
				Enum.Material.Wood,
				true
			)
			makePart(
				plaza,
				"Bench back",
				Vector3.new(6.4, 0.85, 0.18),
				Vector3.new(side * 24, 1.38, bz + (if bz < 0 then -0.8 else 0.8)),
				Color3.fromRGB(148, 110, 74),
				Enum.Material.Wood,
				true
			)
			local benchSeat = Instance.new("Seat")
			benchSeat.Name = "PlazaSeat"
			benchSeat.Size = Vector3.new(5.4, 0.4, 1.4)
			benchSeat.Position = Vector3.new(side * 24, 1.02, bz)
			benchSeat.Anchored = true
			benchSeat.CanCollide = false
			benchSeat.Transparency = 1
			benchSeat.Parent = plaza
		end
	end

	-- Central Grand Fountain at (0, 0)
	local fountain = Instance.new("Model")
	fountain.Name = "Grand Fountain"
	makePart(
		fountain,
		"CompassBorder",
		Vector3.new(19.6, 0.08, 19.6),
		Vector3.new(0, 0.19, 0),
		brass,
		Enum.Material.Metal
	)
	for _, cx in { -9.5, 9.5 } do
		for _, cz in { -9.5, 9.5 } do
			makePart(
				fountain,
				"CompassCorner",
				Vector3.new(1.2, 0.12, 1.2),
				Vector3.new(cx, 0.24, cz),
				gateTeal,
				Enum.Material.Neon
			)
		end
	end
	makePart(
		fountain,
		"Fountain base",
		Vector3.new(18, 0.45, 18),
		Vector3.new(0, 0.225, 0),
		stone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		fountain,
		"Lower basin rim",
		Vector3.new(14.8, 1.0, 14.8),
		Vector3.new(0, 0.85, 0),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	local lowerWater = makePart(
		fountain,
		"Lower water",
		Vector3.new(13.4, 0.25, 13.4),
		Vector3.new(0, 1.25, 0),
		water,
		Enum.Material.Glass
	)
	lowerWater.Reflectance = 0.25
	local basinGlow = Instance.new("PointLight")
	basinGlow.Name = "BasinGlow"
	basinGlow.Color = warm
	basinGlow.Range = 22
	basinGlow.Brightness = 0.7
	basinGlow.Parent = lowerWater
	makePart(
		fountain,
		"Upper pedestal",
		Vector3.new(4.4, 2.2, 4.4),
		Vector3.new(0, 2.1, 0),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		fountain,
		"Upper bowl",
		Vector3.new(7.4, 0.65, 7.4),
		Vector3.new(0, 3.4, 0),
		stone,
		Enum.Material.Concrete,
		true
	)
	local upperWater = makePart(
		fountain,
		"Upper water",
		Vector3.new(6.4, 0.16, 6.4),
		Vector3.new(0, 3.74, 0),
		Color3.fromRGB(96, 186, 198),
		Enum.Material.Glass
	)
	upperWater.Transparency = 0.12
	makePart(fountain, "Finial", Vector3.new(1.5, 2.4, 1.5), Vector3.new(0, 4.9, 0), brass, Enum.Material.Metal, true)
	local plume = makePart(
		fountain,
		"Water plume",
		Vector3.new(1.0, 3.6, 1.0),
		Vector3.new(0, 6.9, 0),
		Color3.fromRGB(180, 232, 240),
		Enum.Material.Neon
	)
	plume.Transparency = 0.35
	local spray = Instance.new("ParticleEmitter")
	spray.Name = "FountainSpray"
	spray.Color = ColorSequence.new(Color3.fromRGB(224, 248, 255))
	spray.Size = NumberSequence.new(0.28, 0.08)
	spray.Transparency = NumberSequence.new(0.25, 0.9)
	spray.Speed = NumberRange.new(8, 13)
	spray.Acceleration = Vector3.new(0, -24, 0)
	spray.Lifetime = NumberRange.new(0.8, 1.3)
	spray.Rate = 28
	spray.SpreadAngle = Vector2.new(26, 26)
	spray.Parent = plume
	fountain.Parent = plaza

	-- Grand Central Departure Terminal (North side, Z = -46)
	local terminal = Instance.new("Model")
	terminal.Name = "Grand Central Terminal"
	makePart(
		terminal,
		"Terminal plinth",
		Vector3.new(54, 1.0, 20),
		Vector3.new(0, 0.5, -45),
		stone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		terminal,
		"Grand steps",
		Vector3.new(38, 0.45, 4.4),
		Vector3.new(0, 0.225, -34.2),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		terminal,
		"Terminal body",
		Vector3.new(48, 13.5, 16),
		Vector3.new(0, 7.75, -46.5),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		terminal,
		"Terminal frieze",
		Vector3.new(50.5, 1.5, 17.2),
		Vector3.new(0, 15.1, -46.5),
		slate,
		Enum.Material.Concrete,
		true
	)
	makePart(
		terminal,
		"Clerestory roof",
		Vector3.new(42, 3.6, 12.5),
		Vector3.new(0, 17.6, -46.5),
		copper,
		Enum.Material.Metal,
		true
	)
	makePart(
		terminal,
		"Roof ridge",
		Vector3.new(43, 0.55, 1.8),
		Vector3.new(0, 19.6, -46.5),
		brass,
		Enum.Material.Metal
	)
	for _, cx in { -18, -11, -4, 4, 11, 18 } do
		makePart(
			terminal,
			"Portico column",
			Vector3.new(1.4, 12.5, 1.4),
			Vector3.new(cx, 7.25, -37.2),
			lightStone,
			Enum.Material.Marble,
			true
		)
	end
	for _, bx in { -14.5, 0, 14.5 } do
		local glass = makePart(
			terminal,
			"Terminal glazing",
			Vector3.new(9.2, 8.6, 0.35),
			Vector3.new(bx, 5.8, -38.4),
			warm,
			Enum.Material.Neon
		)
		glass.Transparency = 0.16
		makePart(
			terminal,
			"Arch surround",
			Vector3.new(10.0, 0.55, 0.6),
			Vector3.new(bx, 10.2, -38.3),
			brass,
			Enum.Material.Metal
		)
	end

	-- Clock tower centerpiece on Grand Central Terminal
	makePart(
		terminal,
		"Clock tower",
		Vector3.new(9.5, 14, 9.5),
		Vector3.new(0, 26.2, -46.5),
		lightStone,
		Enum.Material.Concrete,
		true
	)
	makePart(
		terminal,
		"Clock cornice",
		Vector3.new(10.8, 0.8, 10.8),
		Vector3.new(0, 33.4, -46.5),
		slate,
		Enum.Material.Concrete
	)
	makePart(terminal, "Clock dial", Vector3.new(4.8, 4.8, 0.3), Vector3.new(0, 28.4, -41.6), warm, Enum.Material.Neon)
	makePart(
		terminal,
		"ClockCenterPin",
		Vector3.new(0.42, 0.42, 0.22),
		Vector3.new(0, 28.4, -41.4),
		darkSteel,
		Enum.Material.Metal
	)
	local hHand = makePart(
		terminal,
		"ClockHourHand",
		Vector3.new(0.22, 1.35, 0.14),
		Vector3.new(0.38, 28.85, -41.38),
		darkSteel,
		Enum.Material.Metal
	)
	hHand.CFrame = CFrame.new(0.38, 28.85, -41.38) * CFrame.Angles(0, 0, math.rad(-35))
	local mHand = makePart(
		terminal,
		"ClockMinHand",
		Vector3.new(0.16, 1.85, 0.14),
		Vector3.new(-0.35, 29.05, -41.35),
		darkSteel,
		Enum.Material.Metal
	)
	mHand.CFrame = CFrame.new(-0.35, 29.05, -41.35) * CFrame.Angles(0, 0, math.rad(25))
	makePart(
		terminal,
		"Clock cupola",
		Vector3.new(5.8, 4.6, 5.8),
		Vector3.new(0, 36.1, -46.5),
		copper,
		Enum.Material.Metal
	)
	makePart(
		terminal,
		"Tower spire",
		Vector3.new(0.65, 6.2, 0.65),
		Vector3.new(0, 41.2, -46.5),
		brass,
		Enum.Material.Metal
	)
	makePart(
		terminal,
		"Spire beacon",
		Vector3.new(0.95, 0.95, 0.95),
		Vector3.new(0, 44.6, -46.5),
		warm,
		Enum.Material.Neon
	)

	-- Live 3D Departure Board mounted above main portico
	local board = makePart(
		terminal,
		"DepartureBoard",
		Vector3.new(22, 4.2, 0.45),
		Vector3.new(0, 13.0, -37.0),
		darkSteel,
		Enum.Material.Metal
	)
	local boardGui = Instance.new("SurfaceGui")
	boardGui.Name = "BoardDisplay"
	boardGui.Face = Enum.NormalId.Front
	boardGui.CanvasSize = Vector2.new(880, 180)
	local boardTitle = Instance.new("TextLabel")
	boardTitle.Name = "TitleLine"
	boardTitle.Size = UDim2.new(1, -24, 0, 44)
	boardTitle.Position = UDim2.fromOffset(12, 8)
	boardTitle.BackgroundTransparency = 1
	boardTitle.Font = Enum.Font.GothamBold
	boardTitle.TextScaled = true
	boardTitle.TextColor3 = warm
	boardTitle.Text = "GRAND TERMINAL · PRIVATE CITY DEPARTURES"
	boardTitle.Parent = boardGui
	local boardStatus = Instance.new("TextLabel")
	boardStatus.Name = "StatusLine"
	boardStatus.Size = UDim2.new(1, -24, 0, 52)
	boardStatus.Position = UDim2.fromOffset(12, 58)
	boardStatus.BackgroundTransparency = 1
	boardStatus.Font = Enum.Font.GothamBold
	boardStatus.TextScaled = true
	boardStatus.TextColor3 = gateTeal
	boardStatus.Text = "0 in Plaza · 0 Ready · 0 Launching"
	boardStatus.Parent = boardGui
	local boardQueue = Instance.new("TextLabel")
	boardQueue.Name = "QueueLine"
	boardQueue.Size = UDim2.new(1, -24, 0, 50)
	boardQueue.Position = UDim2.fromOffset(12, 118)
	boardQueue.BackgroundTransparency = 1
	boardQueue.Font = Enum.Font.GothamMedium
	boardQueue.TextScaled = true
	boardQueue.TextColor3 = Color3.fromRGB(224, 234, 240)
	boardQueue.Text = "Step into a Departure Gate or click Ready up to launch"
	boardQueue.Parent = boardGui
	boardGui.Parent = board
	terminal.Parent = plaza

	-- 4 Interactive Walk-In Departure Gates in front of the Terminal
	local gatesFolder = Instance.new("Folder")
	gatesFolder.Name = "DepartureGates"
	for i, gx in { -15, -5, 5, 15 } do
		local gate = Instance.new("Model")
		gate.Name = "Gate_" .. i
		makePart(
			gate,
			"Left pillar",
			Vector3.new(0.8, 6.2, 0.8),
			Vector3.new(gx - 2.3, 3.1, -30),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		makePart(
			gate,
			"Right pillar",
			Vector3.new(0.8, 6.2, 0.8),
			Vector3.new(gx + 2.3, 3.1, -30),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		makePart(
			gate,
			"Gate arch",
			Vector3.new(5.6, 0.9, 1.1),
			Vector3.new(gx, 6.45, -30),
			slate,
			Enum.Material.Metal,
			true
		)
		local pad =
			makePart(gate, "Pad", Vector3.new(3.8, 0.2, 3.8), Vector3.new(gx, 0.22, -30), gateTeal, Enum.Material.Neon)
		pad.Transparency = 0.15
		pad.CanTouch = true
		local sign = makePart(
			gate,
			"Gate sign",
			Vector3.new(4.2, 0.72, 0.25),
			Vector3.new(gx, 6.45, -29.35),
			darkSteel,
			Enum.Material.SmoothPlastic
		)
		local signGui = Instance.new("SurfaceGui")
		signGui.Name = "Label"
		signGui.Face = Enum.NormalId.Front
		signGui.CanvasSize = Vector2.new(260, 54)
		local signText = Instance.new("TextLabel")
		signText.Size = UDim2.fromScale(1, 1)
		signText.BackgroundTransparency = 1
		signText.Font = Enum.Font.GothamBold
		signText.TextScaled = true
		signText.TextColor3 = warm
		signText.Text = "GATE " .. i
		signText.Parent = signGui
		signGui.Parent = sign
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "QueuePrompt"
		prompt.ActionText = "Queue / Cancel"
		prompt.ObjectText = "Departure Gate " .. i
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.Parent = pad
		gate.Parent = gatesFolder
	end
	gatesFolder.Parent = plaza

	-- Six multi-storey architectural buildings framing West (X = -61) & East (X = +61)
	local function addBandWindows(
		building: Model,
		cx: number,
		cz: number,
		bw: number,
		bd: number,
		faceX: number,
		ys: { number },
		color: Color3
	)
		for _, y in ys do
			local band = makePart(
				building,
				"Window band",
				Vector3.new(0.28, 1.9, bd * 0.82),
				Vector3.new(cx + faceX * (bw * 0.5 + 0.08), y, cz),
				color,
				Enum.Material.Neon
			)
			band.Transparency = 0.14
			local frontBand = makePart(
				building,
				"Side window band",
				Vector3.new(bw * 0.78, 1.8, 0.28),
				Vector3.new(cx, y, cz + bd * 0.5 + 0.08),
				color,
				Enum.Material.Neon
			)
			frontBand.Transparency = 0.22
		end
	end

	-- 1) Foundry Heritage Tower (West North)
	do
		local b = Instance.new("Model")
		b.Name = "Foundry Heritage Tower"
		local x, z = -61, -24
		makePart(b, "Podium", Vector3.new(22, 7.5, 22), Vector3.new(x, 3.75, z), stone, Enum.Material.Concrete, true)
		makePart(
			b,
			"Tower shaft",
			Vector3.new(17.5, 24, 17.5),
			Vector3.new(x, 19.5, z),
			Color3.fromRGB(162, 114, 88),
			Enum.Material.Brick,
			true
		)
		makePart(
			b,
			"Penthouse",
			Vector3.new(12, 6, 12),
			Vector3.new(x, 34.5, z),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		makePart(b, "Crown", Vector3.new(13.2, 0.9, 13.2), Vector3.new(x, 37.8, z), copper, Enum.Material.Metal)
		makePart(b, "Spire", Vector3.new(0.6, 5.5, 0.6), Vector3.new(x, 40.8, z), brass, Enum.Material.Metal)
		makePart(
			b,
			"Awning",
			Vector3.new(2.2, 0.45, 16),
			Vector3.new(x + 11.4, 5.2, z),
			terracotta,
			Enum.Material.Fabric
		)
		makePart(
			b,
			"Shopfront glass",
			Vector3.new(0.3, 4.0, 15),
			Vector3.new(x + 11.05, 2.4, z),
			warm,
			Enum.Material.Neon
		)
		addBandWindows(b, x, z, 17.5, 17.5, 1, { 11, 16, 21, 26 }, warm)
		b.Parent = plaza
	end

	-- 2) Civic Exchange (West Center)
	do
		local b = Instance.new("Model")
		b.Name = "Civic Exchange"
		local x, z = -61, 4
		makePart(
			b,
			"Steps",
			Vector3.new(25, 1.0, 22),
			Vector3.new(x + 1, 0.5, z),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			b,
			"Hall body",
			Vector3.new(20, 15.5, 20),
			Vector3.new(x, 8.75, z),
			lightStone,
			Enum.Material.Marble,
			true
		)
		makePart(
			b,
			"Roof pediment",
			Vector3.new(22, 2.6, 21),
			Vector3.new(x + 0.5, 17.8, z),
			slate,
			Enum.Material.Concrete,
			true
		)
		makePart(
			b,
			"Cupola drum",
			Vector3.new(8.5, 4.5, 8.5),
			Vector3.new(x, 21.3, z),
			stone,
			Enum.Material.Concrete,
			true
		)
		makePart(b, "Copper dome", Vector3.new(9.2, 3.8, 9.2), Vector3.new(x, 25.0, z), copper, Enum.Material.Metal)
		for _, cz in { z - 6.5, z - 2.2, z + 2.2, z + 6.5 } do
			makePart(
				b,
				"Column",
				Vector3.new(1.1, 13.5, 1.1),
				Vector3.new(x + 11.4, 7.75, cz),
				lightStone,
				Enum.Material.Marble,
				true
			)
		end
		addBandWindows(b, x, z, 20, 20, 1, { 5.5, 11.5 }, warm)
		b.Parent = plaza
	end

	-- 3) Waterfront Cafe Row (West South)
	do
		local b = Instance.new("Model")
		b.Name = "Waterfront Cafe Row"
		local x, z = -61, 32
		makePart(
			b,
			"North townhouse",
			Vector3.new(18, 14, 11),
			Vector3.new(x, 7.0, z - 6.2),
			terracotta,
			Enum.Material.Brick,
			true
		)
		makePart(
			b,
			"South townhouse",
			Vector3.new(18, 12.5, 11),
			Vector3.new(x, 6.25, z + 6.2),
			stone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			b,
			"Slate roof N",
			Vector3.new(19, 1.8, 11.6),
			Vector3.new(x, 14.9, z - 6.2),
			slate,
			Enum.Material.Slate,
			true
		)
		makePart(
			b,
			"Slate roof S",
			Vector3.new(19, 1.8, 11.6),
			Vector3.new(x, 13.4, z + 6.2),
			copper,
			Enum.Material.Metal,
			true
		)
		makePart(
			b,
			"Cafe awning",
			Vector3.new(3.2, 0.4, 21),
			Vector3.new(x + 10.4, 4.6, z),
			Color3.fromRGB(48, 108, 98),
			Enum.Material.Fabric
		)
		makePart(b, "Cafe glass", Vector3.new(0.28, 3.6, 19), Vector3.new(x + 9.08, 2.2, z), warm, Enum.Material.Neon)
		for _, uz in { z - 6, z, z + 6 } do
			makePart(
				b,
				"Patio canopy",
				Vector3.new(3.2, 0.35, 3.2),
				Vector3.new(x + 13.8, 4.2, uz),
				warm,
				Enum.Material.Fabric
			)
			makePart(
				b,
				"Patio table",
				Vector3.new(1.6, 1.2, 1.6),
				Vector3.new(x + 13.8, 0.6, uz),
				brass,
				Enum.Material.Wood,
				true
			)
		end
		addBandWindows(b, x, z - 6.2, 18, 11, 1, { 8.5, 12.0 }, warm)
		addBandWindows(b, x, z + 6.2, 18, 11, 1, { 8.2 }, warm)
		b.Parent = plaza
	end

	-- 4) Harborview Glass Spire (East North)
	do
		local b = Instance.new("Model")
		b.Name = "Harborview Glass Spire"
		local x, z = 61, -24
		makePart(
			b,
			"Lobby podium",
			Vector3.new(21, 7.0, 21),
			Vector3.new(x, 3.5, z),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		local glassCore = makePart(
			b,
			"Glass core",
			Vector3.new(16.8, 32, 16.8),
			Vector3.new(x, 23.0, z),
			glassTeal,
			Enum.Material.Glass,
			true
		)
		glassCore.Transparency = 0.2
		glassCore.Reflectance = 0.32
		makePart(b, "Canopy", Vector3.new(3.6, 0.4, 10), Vector3.new(x - 11.8, 4.8, z), glassTeal, Enum.Material.Glass)
		makePart(b, "Entrance glow", Vector3.new(0.3, 4.0, 12), Vector3.new(x - 10.6, 2.4, z), warm, Enum.Material.Neon)
		for _, mz in { z - 6.5, z + 6.5 } do
			makePart(
				b,
				"Steel mullion",
				Vector3.new(0.7, 33.5, 0.7),
				Vector3.new(x - 8.5, 23.5, mz),
				darkSteel,
				Enum.Material.Metal
			)
		end
		addBandWindows(b, x, z, 16.8, 16.8, -1, { 11, 17, 23, 29, 35 }, Color3.fromRGB(190, 238, 245))
		makePart(b, "Crown beacon", Vector3.new(13, 1.4, 13), Vector3.new(x, 39.7, z), gateTeal, Enum.Material.Neon)
		makePart(
			b,
			"Antenna spire",
			Vector3.new(0.5, 7.0, 0.5),
			Vector3.new(x, 43.8, z),
			darkSteel,
			Enum.Material.Metal
		)
		b.Parent = plaza
	end

	-- 5) Grand Conservatory (East Center)
	do
		local b = Instance.new("Model")
		b.Name = "Grand Conservatory"
		local x, z = 61, 4
		makePart(
			b,
			"Stone plinth",
			Vector3.new(22, 2.4, 24),
			Vector3.new(x, 1.2, z),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		local vault = makePart(
			b,
			"Glass vault",
			Vector3.new(19, 12.5, 21),
			Vector3.new(x, 8.65, z),
			glassTeal,
			Enum.Material.Glass,
			true
		)
		vault.Transparency = 0.32
		vault.Reflectance = 0.25
		makePart(b, "Vault dome", Vector3.new(13, 4.8, 15), Vector3.new(x, 17.1, z), glassTeal, Enum.Material.Glass)
		for _, rz in { z - 8, z, z + 8 } do
			makePart(
				b,
				"Iron rib",
				Vector3.new(19.6, 13.0, 0.65),
				Vector3.new(x, 8.8, rz),
				darkSteel,
				Enum.Material.Metal
			)
		end
		makePart(b, "Entry arch", Vector3.new(0.8, 6.2, 7.5), Vector3.new(x - 9.8, 4.2, z), brass, Enum.Material.Metal)
		makePart(
			b,
			"Botanical bed",
			Vector3.new(14, 0.8, 16),
			Vector3.new(x, 2.8, z),
			Color3.fromRGB(76, 126, 82),
			Enum.Material.Grass
		)
		makePart(b, "Warm glow", Vector3.new(8, 3.0, 10), Vector3.new(x, 5.0, z), warm, Enum.Material.Neon).Transparency =
			0.45
		b.Parent = plaza
	end

	-- 6) Foundry Arcade Hall (East South)
	do
		local b = Instance.new("Model")
		b.Name = "Foundry Arcade Hall"
		local x, z = 61, 32
		makePart(b, "Arcade base", Vector3.new(19, 13, 23), Vector3.new(x, 6.5, z), stone, Enum.Material.Concrete, true)
		makePart(
			b,
			"Market roof",
			Vector3.new(20.4, 2.8, 24.2),
			Vector3.new(x, 14.4, z),
			slate,
			Enum.Material.Slate,
			true
		)
		makePart(b, "Skylight monitor", Vector3.new(6.5, 1.8, 16), Vector3.new(x, 16.7, z), warm, Enum.Material.Neon).Transparency =
			0.22
		makePart(
			b,
			"Arcade awning",
			Vector3.new(3.0, 0.4, 19),
			Vector3.new(x - 10.6, 4.8, z),
			brass,
			Enum.Material.Fabric
		)
		makePart(b, "Arcade glass", Vector3.new(0.3, 3.6, 18), Vector3.new(x - 9.55, 2.3, z), warm, Enum.Material.Neon)
		addBandWindows(b, x, z, 19, 23, -1, { 8.4, 11.4 }, warm)
		b.Parent = plaza
	end

	-- Open pavilion over the miniature city diorama (South side, Z = 43)
	makePart(
		plaza,
		"Pavilion floor",
		Vector3.new(32, 0.32, 15),
		Vector3.new(0, 0.16, 43),
		stone,
		Enum.Material.Concrete,
		true
	)
	for _, x in { -14, 14 } do
		for _, z in { 37, 49 } do
			makePart(
				plaza,
				"Pavilion column",
				Vector3.new(0.95, 10, 0.95),
				Vector3.new(x, 5, z),
				slate,
				Enum.Material.Metal,
				true
			)
		end
	end
	makePart(plaza, "Pavilion roof", Vector3.new(32, 0.5, 15), Vector3.new(0, 10, 43), slate, Enum.Material.Metal, true)
	makePart(plaza, "Roof fascia", Vector3.new(32, 0.4, 0.22), Vector3.new(0, 9.7, 35.4), brass, Enum.Material.Metal)
	makePart(
		plaza,
		"City model plinth",
		Vector3.new(12.2, 1.6, 6.8),
		Vector3.new(0, 1.1, 43),
		slate,
		Enum.Material.Slate,
		true
	)
	makePart(
		plaza,
		"Miniature park",
		Vector3.new(11.4, 0.08, 6.0),
		Vector3.new(0, 1.94, 43),
		Color3.fromRGB(92, 129, 99),
		Enum.Material.Grass
	)
	makePart(
		plaza,
		"Miniature avenue",
		Vector3.new(11.2, 0.09, 0.8),
		Vector3.new(0, 1.99, 43),
		grout,
		Enum.Material.SmoothPlastic
	)
	for index, height in { 1.25, 2.35, 1.7, 3.4, 1.45, 2.6 } do
		local mx = (index - 3.5) * 1.76
		local mz = if index % 2 == 0 then 41.6 else 44.4
		local color = if index % 2 == 0 then Color3.fromRGB(137, 177, 181) else stone
		makePart(
			plaza,
			"Model building",
			Vector3.new(1.15, height, 1.2),
			Vector3.new(mx, 1.99 + height / 2, mz),
			color,
			Enum.Material.SmoothPlastic
		)
		makePart(
			plaza,
			"Model window band",
			Vector3.new(0.85, 0.12, 0.04),
			Vector3.new(mx, 2.18 + height / 2, mz - 0.61),
			warm,
			Enum.Material.Neon
		)
	end

	-- Welcome guide kiosk near South Arrival Walk
	do
		local kiosk = Instance.new("Model")
		kiosk.Name = "WelcomeKiosk"
		local kx, kz = -10.5, 14
		makePart(
			kiosk,
			"KioskBase",
			Vector3.new(3.8, 0.55, 1.4),
			Vector3.new(kx, 0.275, kz),
			stone,
			Enum.Material.Concrete,
			true
		)
		local boardPart = makePart(
			kiosk,
			"KioskBoard",
			Vector3.new(3.4, 2.8, 0.36),
			Vector3.new(kx, 2.35, kz),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		makePart(kiosk, "KioskTop", Vector3.new(3.7, 0.28, 0.65), Vector3.new(kx, 3.88, kz), brass, Enum.Material.Metal)
		makePart(
			kiosk,
			"KioskBeacon",
			Vector3.new(2.8, 0.14, 0.2),
			Vector3.new(kx, 4.08, kz),
			gateTeal,
			Enum.Material.Neon
		)
		local kGui = Instance.new("SurfaceGui")
		kGui.Name = "KioskDisplay"
		kGui.Face = Enum.NormalId.Back
		kGui.CanvasSize = Vector2.new(380, 300)
		local kTitle = Instance.new("TextLabel")
		kTitle.Size = UDim2.new(1, -16, 0, 56)
		kTitle.Position = UDim2.fromOffset(8, 12)
		kTitle.BackgroundTransparency = 1
		kTitle.Font = Enum.Font.GothamBold
		kTitle.TextScaled = true
		kTitle.TextColor3 = gateTeal
		kTitle.Text = "CITY FOUNDRY · MAYOR'S GUIDE"
		kTitle.Parent = kGui
		local kBody = Instance.new("TextLabel")
		kBody.Size = UDim2.new(1, -20, 1, -78)
		kBody.Position = UDim2.fromOffset(10, 68)
		kBody.BackgroundTransparency = 1
		kBody.Font = Enum.Font.GothamMedium
		kBody.TextScaled = true
		kBody.TextWrapped = true
		kBody.TextColor3 = Color3.fromRGB(232, 240, 245)
		kBody.Text =
			"1. Step into Gate 1–4 or click Ready Up\n2. Open Co-Op to launch up to 4 Mayors together\n3. Inside City: M = Citizen · F = Drive / Fly / Trains"
		kBody.Parent = kGui
		kGui.Parent = boardPart
		kiosk.Parent = plaza

		-- Lobby Express 360 Loop Train Boarding Kiosk (East of Arrival Walk: 10.5, 16.5)
		local txKiosk = Instance.new("Model")
		txKiosk.Name = "LobbyExpressKiosk"
		local exX, exZ = 10.5, 16.5
		makePart(
			txKiosk,
			"KioskBase",
			Vector3.new(3.8, 0.55, 1.4),
			Vector3.new(exX, 0.275, exZ),
			stone,
			Enum.Material.Concrete,
			true
		)
		local exBoard = makePart(
			txKiosk,
			"KioskBoard",
			Vector3.new(3.4, 2.8, 0.36),
			Vector3.new(exX, 2.35, exZ),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		makePart(
			txKiosk,
			"KioskTop",
			Vector3.new(3.7, 0.28, 0.65),
			Vector3.new(exX, 3.88, exZ),
			brass,
			Enum.Material.Metal
		)
		makePart(
			txKiosk,
			"KioskBeacon",
			Vector3.new(2.8, 0.14, 0.2),
			Vector3.new(exX, 4.08, exZ),
			Color3.fromRGB(240, 184, 72),
			Enum.Material.Neon
		)
		local exGui = Instance.new("SurfaceGui")
		exGui.Name = "ExpressDisplay"
		exGui.Face = Enum.NormalId.Back
		exGui.CanvasSize = Vector2.new(380, 300)
		local exTitle = Instance.new("TextLabel")
		exTitle.Size = UDim2.new(1, -16, 0, 56)
		exTitle.Position = UDim2.fromOffset(8, 12)
		exTitle.BackgroundTransparency = 1
		exTitle.Font = Enum.Font.GothamBold
		exTitle.TextScaled = true
		exTitle.TextColor3 = Color3.fromRGB(240, 184, 72)
		exTitle.Text = "LOBBY EXPRESS · 360° LOOP"
		exTitle.Parent = exGui
		local exBody = Instance.new("TextLabel")
		exBody.Size = UDim2.new(1, -20, 1, -78)
		exBody.Position = UDim2.fromOffset(10, 68)
		exBody.BackgroundTransparency = 1
		exBody.Font = Enum.Font.GothamMedium
		exBody.TextScaled = true
		exBody.TextWrapped = true
		exBody.TextColor3 = Color3.fromRGB(232, 240, 245)
		exBody.Text =
			"Elevated scenic perimeter railway!\nPress E here anytime to board.\nPress Space to return to the plaza."
		exBody.Parent = exGui
		exGui.Parent = exBoard

		local boardPrompt = Instance.new("ProximityPrompt")
		boardPrompt.Name = "BoardLoopTrainPrompt"
		boardPrompt.ActionText = "Ride Loop Train"
		boardPrompt.ObjectText = "Lobby Express"
		boardPrompt.HoldDuration = 0
		boardPrompt.MaxActivationDistance = 12
		boardPrompt.RequiresLineOfSight = false
		boardPrompt.Parent = exBoard
		txKiosk.Parent = plaza
	end

	-- Elevated 360° perimeter rail viaduct & rideable 3-car articulated Showcase Express Train
	do
		local viaduct = Instance.new("Model")
		viaduct.Name = "HarborViaduct"
		local function addViaductSpan(name: string, length: number, cf: CFrame, includeRails: boolean?)
			local deck =
				makePart(viaduct, name, Vector3.new(length, 1.6, 7.5), cf.Position, stone, Enum.Material.Concrete, true)
			deck.CFrame = cf
			if includeRails ~= false then
				for _, rOff in { -1.5, 1.5 } do
					local rail = makePart(
						viaduct,
						"ViaductRail",
						Vector3.new(length, 0.25, 0.22),
						cf.Position,
						darkSteel,
						Enum.Material.Metal
					)
					rail.CFrame = cf * CFrame.new(0, 0.92, rOff)
				end
				for _, pOff in { -3.55, 3.55 } do
					local par = makePart(
						viaduct,
						"ViaductParapet",
						Vector3.new(length, 0.9, 0.35),
						cf.Position,
						lightStone,
						Enum.Material.Concrete
					)
					par.CFrame = cf * CFrame.new(0, 1.25, pOff)
				end
			end
		end

		-- Straight spans (North Z=-84, South Z=+74, East X=+90, West X=-90)
		addViaductSpan("ViaductDeckNorth", 148, CFrame.new(0, 14.0, -84))
		addViaductSpan("ViaductDeckSouth", 148, CFrame.new(0, 14.0, 74))
		addViaductSpan("ViaductDeckEast", 126, CFrame.new(90, 14.0, -5) * CFrame.Angles(0, math.pi * 0.5, 0))
		addViaductSpan("ViaductDeckWest", 126, CFrame.new(-90, 14.0, -5) * CFrame.Angles(0, math.pi * 0.5, 0))

		-- 4 smooth 6-segment rounded corners (R = 18)
		local cornerCenters = {
			{ cx = 72, cz = -66, a0 = -math.pi * 0.5, a1 = 0 },
			{ cx = 72, cz = 56, a0 = 0, a1 = math.pi * 0.5 },
			{ cx = -72, cz = 56, a0 = math.pi * 0.5, a1 = math.pi },
			{ cx = -72, cz = -66, a0 = math.pi, a1 = math.pi * 1.5 },
		}
		local segs = 4
		local segLen = (0.5 * math.pi * 18) / segs + 1.1
		for _, cc in cornerCenters do
			for s = 0, segs - 1 do
				local a = cc.a0 + ((s + 0.5) / segs) * (cc.a1 - cc.a0)
				local px = cc.cx + math.cos(a) * 18
				local pz = cc.cz + math.sin(a) * 18
				local hx, hz = -math.sin(a), math.cos(a)
				local yaw = math.atan2(-hz, hx)
				addViaductSpan("ViaductCorner", segLen, CFrame.new(px, 14.0, pz) * CFrame.Angles(0, yaw, 0), false)
			end
		end

		-- North Overlook Station canopy at (0, 14.0, -84)
		makePart(
			viaduct,
			"NorthOverlookPlatform",
			Vector3.new(36, 0.5, 4.6),
			Vector3.new(0, 15.05, -78.2),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			viaduct,
			"NorthOverlookCanopy",
			Vector3.new(36, 0.3, 5.2),
			Vector3.new(0, 20.1, -78.2),
			slate,
			Enum.Material.Metal
		)
		for _, px in { -14, 0, 14 } do
			makePart(
				viaduct,
				"StationPillar",
				Vector3.new(0.55, 4.9, 0.55),
				Vector3.new(px, 17.5, -76.3),
				darkSteel,
				Enum.Material.Metal,
				true
			)
		end

		-- Support piers around all 4 sides
		for _, px in { -68, -34, 0, 34, 68 } do
			for _, pz in { -84, 74 } do
				makePart(
					viaduct,
					"ViaductPier",
					Vector3.new(2.8, 15.4, 4.2),
					Vector3.new(px, 5.5, pz),
					slate,
					Enum.Material.Concrete,
					true
				)
			end
		end
		for _, pz in { -54, -20, 14, 48 } do
			for _, px in { -90, 90 } do
				makePart(
					viaduct,
					"ViaductPier",
					Vector3.new(4.2, 15.4, 2.8),
					Vector3.new(px, 5.5, pz),
					slate,
					Enum.Material.Concrete,
					true
				)
			end
		end
		viaduct.Parent = plaza

		local train = Instance.new("Model")
		train.Name = "ShowcaseTrain"
		local carSpecs = {
			{ carName = "Car_1", bodyName = "LeadBody", x = 16.5, noseDir = 1 },
			{ carName = "Car_2", bodyName = "MidBody", x = 0, noseDir = 0 },
			{ carName = "Car_3", bodyName = "RearBody", x = -16.5, noseDir = -1 },
		}
		local leadBody: Part? = nil
		for _, spec in carSpecs do
			local car = Instance.new("Model")
			car.Name = spec.carName
			local cBody = makePart(
				car,
				spec.bodyName,
				Vector3.new(14.2, 0.55, 3.8),
				Vector3.new(spec.x, 15.95, -84),
				slate,
				Enum.Material.Metal,
				true
			)
			if not leadBody then
				leadBody = cBody
			end
			makePart(
				car,
				"CarBodyLower",
				Vector3.new(14.2, 0.9, 3.7),
				Vector3.new(spec.x, 16.45, -84),
				Color3.fromRGB(238, 242, 246),
				Enum.Material.SmoothPlastic,
				true
			)
			makePart(
				car,
				"TrainStripe",
				Vector3.new(14.24, 0.34, 3.76),
				Vector3.new(spec.x, 16.35, -84),
				gateTeal,
				Enum.Material.SmoothPlastic
			)
			for _, sideZ in { -1.78, 1.78 } do
				local win = makePart(
					car,
					"TrainWindows",
					Vector3.new(12.8, 1.25, 0.14),
					Vector3.new(spec.x, 17.52, -84 + sideZ),
					glassTeal,
					Enum.Material.Glass
				)
				win.Transparency = 0.45
			end
			for _, endX in { -6.95, 6.95 } do
				makePart(
					car,
					"EndBulkhead",
					Vector3.new(0.28, 2.2, 3.6),
					Vector3.new(spec.x + endX, 17.35, -84),
					slate,
					Enum.Material.Metal
				)
			end
			makePart(
				car,
				"TrainRoof",
				Vector3.new(14.2, 0.35, 3.7),
				Vector3.new(spec.x, 18.32, -84),
				slate,
				Enum.Material.Metal,
				true
			)
			makePart(
				car,
				"InteriorLightStrip",
				Vector3.new(11.6, 0.10, 0.6),
				Vector3.new(spec.x, 18.10, -84),
				warm,
				Enum.Material.Neon
			)
			-- 2 real passenger seats inside the cabin facing +X
			for idx, sxOff in { -2.8, 2.8 } do
				makePart(
					car,
					"SeatBench_" .. tostring(idx),
					Vector3.new(1.2, 0.45, 2.2),
					Vector3.new(spec.x + sxOff, 16.45, -84),
					Color3.fromRGB(48, 86, 128),
					Enum.Material.Fabric
				)
				local seat = Instance.new("Seat")
				seat.Name = "TrainSeat_" .. tostring(idx)
				seat.Size = Vector3.new(1.1, 0.4, 1.8)
				seat.CFrame = CFrame.new(spec.x + sxOff, 16.75, -84) * CFrame.Angles(0, -math.pi * 0.5, 0)
				seat.Anchored = true
				seat.CanCollide = false
				seat.Transparency = 1
				seat.Parent = car
			end
			-- Sloped bullet noses on Car_1 front (+X) & Car_3 rear (-X)
			if spec.noseDir ~= 0 then
				local nose = Instance.new("WedgePart")
				nose.Name = if spec.noseDir > 0 then "BulletNoseF" else "BulletNoseR"
				nose.Size = Vector3.new(3.6, 2.2, 2.6)
				nose.Color = Color3.fromRGB(238, 242, 246)
				nose.Material = Enum.Material.SmoothPlastic
				nose.Anchored = true
				nose.CanCollide = false
				nose.CFrame = CFrame.new(spec.x + spec.noseDir * 8.4, 17.05, -84)
					* CFrame.Angles(0, if spec.noseDir > 0 then -math.pi * 0.5 else math.pi * 0.5, 0)
				nose.Parent = car

				local lamp = makePart(
					car,
					if spec.noseDir > 0 then "Headlamp" else "Taillamp",
					Vector3.new(0.24, 0.42, 2.0),
					Vector3.new(spec.x + spec.noseDir * 9.72, 16.35, -84),
					if spec.noseDir > 0 then warm else Color3.fromRGB(220, 48, 48),
					Enum.Material.Neon
				)
				lamp.Transparency = 0.05
			end
			-- Bogies & spinning wheelsets flush on viaduct rails
			for _, endSign in { -1, 1 } do
				makePart(
					car,
					"TrainBogie",
					Vector3.new(2.8, 0.42, 2.2),
					Vector3.new(spec.x + endSign * 4.2, 15.58, -84),
					darkSteel,
					Enum.Material.Metal
				)
				for _, axleSign in { -1, 1 } do
					local wheel = makePart(
						car,
						"TrainWheelset",
						Vector3.new(3.55, 0.96, 0.96),
						Vector3.new(spec.x + endSign * 4.2 + axleSign * 0.95, 15.52, -84),
						Color3.fromRGB(168, 176, 184),
						Enum.Material.Metal
					)
					wheel.Shape = Enum.PartType.Cylinder
					wheel.CFrame = CFrame.new(spec.x + endSign * 4.2 + axleSign * 0.95, 15.52, -84)
						* CFrame.Angles(0, math.pi / 2, 0)
				end
			end
			car.PrimaryPart = cBody
			car.Parent = train
		end
		train.PrimaryPart = leadBody
		train.Parent = plaza
	end

	-- Coastal harbor ferry gliding across Harbor water (Z = -124)
	do
		local ferry = Instance.new("Model")
		ferry.Name = "HarborFerry"
		local hull = makePart(
			ferry,
			"FerryHull",
			Vector3.new(22, 2.2, 7.2),
			Vector3.new(40, -1.6, -124),
			Color3.fromRGB(238, 242, 245),
			Enum.Material.SmoothPlastic
		)
		makePart(
			ferry,
			"FerryTrim",
			Vector3.new(22.2, 0.42, 7.3),
			Vector3.new(40, -1.2, -124),
			gateTeal,
			Enum.Material.SmoothPlastic
		)
		local fCabin = makePart(
			ferry,
			"FerryCabin",
			Vector3.new(13, 2.6, 5.4),
			Vector3.new(40, 0.8, -124),
			glassTeal,
			Enum.Material.Glass
		)
		fCabin.Transparency = 0.25
		makePart(
			ferry,
			"FerryDeck",
			Vector3.new(14, 0.35, 5.8),
			Vector3.new(40, 2.25, -124),
			lightStone,
			Enum.Material.SmoothPlastic
		)
		makePart(ferry, "FerryGlow", Vector3.new(9.5, 1.4, 3.2), Vector3.new(40, 0.75, -124), warm, Enum.Material.Neon).Transparency =
			0.35
		makePart(
			ferry,
			"FerryMast",
			Vector3.new(0.35, 3.2, 0.35),
			Vector3.new(43, 3.8, -124),
			darkSteel,
			Enum.Material.Metal
		)
		makePart(
			ferry,
			"FerryBeacon",
			Vector3.new(0.55, 0.45, 0.55),
			Vector3.new(43, 5.5, -124),
			warm,
			Enum.Material.Neon
		)
		ferry.PrimaryPart = hull
		ferry.Parent = plaza
	end

	-- South Arrival Welcome Archway (Z = 33.5)
	do
		local arch = Instance.new("Model")
		arch.Name = "WelcomeArch"
		for _, ax in { -10.5, 10.5 } do
			makePart(
				arch,
				"ArchPlinth",
				Vector3.new(2.2, 0.9, 2.2),
				Vector3.new(ax, 0.45, 33.5),
				stone,
				Enum.Material.Concrete,
				true
			)
			makePart(
				arch,
				"ArchPillar",
				Vector3.new(1.5, 8.2, 1.5),
				Vector3.new(ax, 4.9, 33.5),
				lightStone,
				Enum.Material.Concrete,
				true
			)
		end
		local lintel = makePart(
			arch,
			"ArchLintel",
			Vector3.new(23.2, 1.5, 2.2),
			Vector3.new(0, 9.2, 33.5),
			slate,
			Enum.Material.Metal,
			true
		)
		makePart(
			arch,
			"ArchNeon",
			Vector3.new(21.4, 0.18, 2.3),
			Vector3.new(0, 8.38, 33.5),
			gateTeal,
			Enum.Material.Neon
		)
		makePart(
			arch,
			"ArchCrown",
			Vector3.new(23.6, 0.35, 2.5),
			Vector3.new(0, 10.1, 33.5),
			brass,
			Enum.Material.Metal
		)
		local archGui = Instance.new("SurfaceGui")
		archGui.Name = "ArchSign"
		archGui.Face = Enum.NormalId.Front
		archGui.CanvasSize = Vector2.new(720, 120)
		local archLbl = Instance.new("TextLabel")
		archLbl.Size = UDim2.fromScale(1, 1)
		archLbl.BackgroundTransparency = 1
		archLbl.Font = Enum.Font.GothamBold
		archLbl.TextScaled = true
		archLbl.TextColor3 = warm
		archLbl.Text = "CITY FOUNDRY · GRAND ARRIVAL PLAZA"
		archLbl.Parent = archGui
		archGui.Parent = lintel
		arch.Parent = plaza
	end

	-- South-West Garden Pergola Lounge (X = -33, Z = 43.5)
	do
		local pergola = Instance.new("Model")
		pergola.Name = "GardenPergola"
		local px, pz = -33, 43.5
		makePart(
			pergola,
			"PergolaDeck",
			Vector3.new(16, 0.32, 12),
			Vector3.new(px, 0.16, pz),
			stone,
			Enum.Material.Concrete,
			true
		)
		for _, dx in { -7.2, 7.2 } do
			for _, dz in { -5.2, 5.2 } do
				makePart(
					pergola,
					"PergolaPost",
					Vector3.new(0.6, 6.2, 0.6),
					Vector3.new(px + dx, 3.3, pz + dz),
					darkSteel,
					Enum.Material.Metal,
					true
				)
			end
		end
		for _, rz in { -4.4, -1.5, 1.5, 4.4 } do
			makePart(
				pergola,
				"PergolaRafter",
				Vector3.new(16.4, 0.34, 0.52),
				Vector3.new(px, 6.55, pz + rz),
				Color3.fromRGB(136, 98, 66),
				Enum.Material.Wood
			)
		end
		makePart(
			pergola,
			"PergolaStrip",
			Vector3.new(13.6, 0.16, 0.24),
			Vector3.new(px, 6.32, pz),
			warm,
			Enum.Material.Neon
		)
		makePart(
			pergola,
			"PlanterFrame",
			Vector3.new(5.6, 0.55, 3.0),
			Vector3.new(px, 0.55, pz),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			pergola,
			"PlanterShrub",
			Vector3.new(4.9, 0.3, 2.3),
			Vector3.new(px, 0.9, pz),
			Color3.fromRGB(78, 124, 82),
			Enum.Material.Grass
		)
		for _, sx in { -4.6, 4.6 } do
			makePart(
				pergola,
				"LoungeBench",
				Vector3.new(1.8, 0.24, 5.4),
				Vector3.new(px + sx, 0.86, pz),
				Color3.fromRGB(148, 110, 74),
				Enum.Material.Wood,
				true
			)
			local loungeSeat = Instance.new("Seat")
			loungeSeat.Name = "PlazaSeat"
			loungeSeat.Size = Vector3.new(1.5, 0.4, 4.6)
			loungeSeat.Position = Vector3.new(px + sx, 1.05, pz)
			loungeSeat.Anchored = true
			loungeSeat.CanCollide = false
			loungeSeat.Transparency = 1
			loungeSeat.Parent = pergola
		end
		pergola.Parent = plaza
	end

	-- Timed parkour courses + bounce pads + warmup pillars
	if resolvedParkour then
		local courseList = if typeof(resolvedParkour.COURSES) == "table"
			then resolvedParkour.COURSES
			elseif typeof(resolvedParkour.PLATFORMS) == "table" then {
				{
					id = "Skyline",
					modelName = "MiniParkour",
					title = "SKYLINE MINI PARKOUR · 10 STAGES",
					boardX = 23.0,
					boardY = 2.6,
					boardZ = 32.2,
					checkpointPostX = 18.6,
					checkpointPostY = 1.2,
					checkpointPostZ = 36.0,
					accentR = 240,
					accentG = 184,
					accentB = 72,
					platforms = resolvedParkour.PLATFORMS,
				},
			}
			else nil

		if courseList then
			for _, course in courseList do
				local parkour = Instance.new("Model")
				parkour.Name = course.modelName
				parkour:SetAttribute("CourseId", course.id)
				local accent = Color3.fromRGB(course.accentR or 240, course.accentG or 184, course.accentB or 72)

				local boardPost = makePart(
					parkour,
					"ParkourBoard",
					Vector3.new(4.8, 3.2, 0.45),
					Vector3.new(course.boardX, course.boardY, course.boardZ),
					darkSteel,
					Enum.Material.Metal,
					true
				)
				makePart(
					parkour,
					"BoardStand",
					Vector3.new(0.7, 1.2, 0.7),
					Vector3.new(course.boardX, 0.6, course.boardZ),
					slate,
					Enum.Material.Metal,
					true
				)
				makePart(
					parkour,
					"BoardCrown",
					Vector3.new(5.1, 0.24, 0.62),
					Vector3.new(course.boardX, course.boardY + 1.7, course.boardZ),
					brass,
					Enum.Material.Metal
				)
				local pGui = Instance.new("SurfaceGui")
				pGui.Name = "ParkourBoardDisplay"
				pGui.Face = Enum.NormalId.Front
				pGui.CanvasSize = Vector2.new(480, 300)
				local pTitle = Instance.new("TextLabel")
				pTitle.Name = "TitleLine"
				pTitle.Size = UDim2.new(1, -24, 0, 74)
				pTitle.Position = UDim2.fromOffset(12, 16)
				pTitle.BackgroundTransparency = 1
				pTitle.Font = Enum.Font.GothamBold
				pTitle.TextScaled = true
				pTitle.TextColor3 = gateTeal
				pTitle.Text = course.title or "LOBBY PARKOUR"
				pTitle.Parent = pGui
				local pRec = Instance.new("TextLabel")
				pRec.Name = "RecordLine"
				pRec.Size = UDim2.new(1, -24, 1, -104)
				pRec.Position = UDim2.fromOffset(12, 92)
				pRec.BackgroundTransparency = 1
				pRec.Font = Enum.Font.GothamMedium
				pRec.TextScaled = true
				pRec.TextWrapped = true
				pRec.TextColor3 = Color3.fromRGB(235, 242, 246)
				pRec.Text = "Record: Step on the Start Pad to race!\nHit checkpoint, then summit finish."
				pRec.Parent = pGui
				pGui.Parent = boardPost

				local cpPost = makePart(
					parkour,
					"CheckpointPost",
					Vector3.new(0.85, 2.4, 0.85),
					Vector3.new(course.checkpointPostX, course.checkpointPostY, course.checkpointPostZ),
					accent,
					Enum.Material.Metal,
					true
				)
				makePart(
					parkour,
					"CheckpointOrb",
					Vector3.new(0.65, 0.65, 0.65),
					Vector3.new(course.checkpointPostX, course.checkpointPostY + 1.45, course.checkpointPostZ),
					accent,
					Enum.Material.Neon
				)
				local cpPrompt = Instance.new("ProximityPrompt")
				cpPrompt.Name = "CheckpointReturnPrompt"
				cpPrompt.ActionText = "Warp to Checkpoint"
				cpPrompt.ObjectText = (course.id or "Parkour") .. " Checkpoint"
				cpPrompt.HoldDuration = 0
				cpPrompt.MaxActivationDistance = 10
				cpPrompt.Parent = cpPost

				for _, spec in course.platforms do
					local deckColor = stone
					local deckMat = Enum.Material.Concrete
					local trimColor = gateTeal
					if spec.role == "start" then
						deckColor = lightStone
						trimColor = gateTeal
					elseif spec.role == "checkpoint" then
						deckColor = lightStone
						trimColor = accent
					elseif spec.role == "finish" then
						deckColor = slate
						deckMat = Enum.Material.Slate
						trimColor = Color3.fromRGB(244, 198, 76)
					end

					local pad = makePart(
						parkour,
						spec.id,
						Vector3.new(spec.sx, spec.sy, spec.sz),
						Vector3.new(spec.x, spec.y, spec.z),
						deckColor,
						deckMat,
						true
					)
					pad.CanTouch = true
					pad:SetAttribute("CourseId", course.id)
					pad:SetAttribute("StageIndex", spec.stage)
					pad:SetAttribute("BaseX", spec.x)
					pad:SetAttribute("BaseY", spec.y)
					pad:SetAttribute("BaseZ", spec.z)
					if spec.motion then
						pad:SetAttribute("MotionAxis", spec.motion.axis)
						pad:SetAttribute("MotionAmp", spec.motion.amp)
						pad:SetAttribute("MotionFreq", spec.motion.freq)
						pad:SetAttribute("MotionPhase", spec.motion.phase)
						trimColor = Color3.fromRGB(78, 210, 245)
					end
					if spec.blink then
						pad:SetAttribute("BlinkPeriod", spec.blink.period)
						pad:SetAttribute("BlinkDuty", spec.blink.duty)
						pad:SetAttribute("BlinkPhase", spec.blink.phase)
						trimColor = Color3.fromRGB(246, 128, 72)
					end

					if spec.role ~= "start" then
						local stageGui = Instance.new("SurfaceGui")
						stageGui.Name = "StageSign"
						stageGui.Face = Enum.NormalId.Top
						stageGui.CanvasSize = Vector2.new(128, 128)
						local stageLbl = Instance.new("TextLabel")
						stageLbl.Name = "Label"
						stageLbl.Size = UDim2.fromScale(1, 1)
						stageLbl.BackgroundTransparency = 1
						stageLbl.Font = Enum.Font.GothamBold
						stageLbl.TextScaled = true
						stageLbl.TextColor3 = if spec.role == "finish"
							then Color3.fromRGB(244, 198, 76)
							elseif spec.role == "checkpoint" then accent
							else slate
						stageLbl.Text = if spec.role == "finish"
							then "FINISH"
							elseif spec.role == "checkpoint" then "CP"
							else tostring(spec.stage)
						stageLbl.Parent = stageGui
						stageGui.Parent = pad
					else
						local halfW = spec.sx * 0.45
						makePart(
							parkour,
							"StartArchLeft",
							Vector3.new(0.45, 4.4, 0.45),
							Vector3.new(spec.x - halfW, spec.y + 2.2, spec.z),
							darkSteel,
							Enum.Material.Metal,
							true
						)
						makePart(
							parkour,
							"StartArchRight",
							Vector3.new(0.45, 4.4, 0.45),
							Vector3.new(spec.x + halfW, spec.y + 2.2, spec.z),
							darkSteel,
							Enum.Material.Metal,
							true
						)
						local archTop = makePart(
							parkour,
							"StartArchBanner",
							Vector3.new(spec.sx, 0.85, 0.55),
							Vector3.new(spec.x, spec.y + 4.55, spec.z),
							accent,
							Enum.Material.Neon
						)
						local archSign = Instance.new("SurfaceGui")
						archSign.Name = "StartArchGui"
						archSign.Face = Enum.NormalId.Front
						archSign.CanvasSize = Vector2.new(320, 80)
						local archTxt = Instance.new("TextLabel")
						archTxt.Name = "Label"
						archTxt.Size = UDim2.fromScale(1, 1)
						archTxt.BackgroundTransparency = 1
						archTxt.Font = Enum.Font.GothamBold
						archTxt.TextScaled = true
						archTxt.TextColor3 = Color3.fromRGB(20, 26, 32)
						archTxt.Text = "START · " .. string.upper(course.id or "RUN")
						archTxt.Parent = archSign
						archSign.Parent = archTop
					end

					local trimPart = makePart(
						parkour,
						spec.id .. "_Trim",
						Vector3.new(spec.sx + 0.16, 0.14, spec.sz + 0.16),
						Vector3.new(spec.x, spec.y - spec.sy * 0.5 + 0.09, spec.z),
						trimColor,
						Enum.Material.Neon
					)
					trimPart:SetAttribute("BaseX", spec.x)
					trimPart:SetAttribute("BaseY", spec.y - spec.sy * 0.5 + 0.09)
					trimPart:SetAttribute("BaseZ", spec.z)

					if spec.stage == 3 or spec.stage == 5 or spec.stage == 8 or spec.role == "finish" then
						local colH = math.max(0.5, spec.y - spec.sy * 0.5)
						makePart(
							parkour,
							spec.id .. "_Column",
							Vector3.new(0.55, colH, 0.55),
							Vector3.new(spec.x, colH * 0.5, spec.z),
							darkSteel,
							Enum.Material.Metal,
							true
						)
					end

					if spec.role == "checkpoint" then
						makePart(
							parkour,
							"CheckpointMast",
							Vector3.new(0.24, 3.6, 0.24),
							Vector3.new(spec.x + spec.sx * 0.36, spec.y + 2.1, spec.z + spec.sz * 0.36),
							darkSteel,
							Enum.Material.Metal
						)
						local cpBeacon = makePart(
							parkour,
							"CheckpointBeacon",
							Vector3.new(1.2, 0.85, 0.2),
							Vector3.new(spec.x + spec.sx * 0.36 - 0.55, spec.y + 3.4, spec.z + spec.sz * 0.36),
							accent,
							Enum.Material.Neon
						)
						local cpSparkles = Instance.new("ParticleEmitter")
						cpSparkles.Name = "CheckpointSparkles"
						cpSparkles.Enabled = false
						cpSparkles.Color = ColorSequence.new(accent)
						cpSparkles.Size = NumberSequence.new(0.28, 0.05)
						cpSparkles.Speed = NumberRange.new(4, 9)
						cpSparkles.Acceleration = Vector3.new(0, -10, 0)
						cpSparkles.Lifetime = NumberRange.new(0.6, 1.1)
						cpSparkles.Rate = 20
						cpSparkles.SpreadAngle = Vector2.new(180, 180)
						cpSparkles.Parent = cpBeacon
					elseif spec.role == "finish" then
						makePart(
							parkour,
							"FinishRail",
							Vector3.new(spec.sx, 1.4, 0.22),
							Vector3.new(spec.x, spec.y + spec.sy * 0.5 + 0.7, spec.z - spec.sz * 0.46),
							brass,
							Enum.Material.Metal,
							true
						)
						local trophyBase = makePart(
							parkour,
							"FinishTrophy",
							Vector3.new(1.2, 1.4, 1.2),
							Vector3.new(spec.x, spec.y + spec.sy * 0.5 + 0.7, spec.z - spec.sz * 0.25),
							brass,
							Enum.Material.Metal,
							true
						)
						local crown = makePart(
							parkour,
							"FinishCrown",
							Vector3.new(0.95, 0.95, 0.95),
							Vector3.new(spec.x, spec.y + spec.sy * 0.5 + 1.95, spec.z - spec.sz * 0.25),
							Color3.fromRGB(255, 212, 82),
							Enum.Material.Neon
						)
						crown.Shape = Enum.PartType.Ball
						local sparkles = Instance.new("ParticleEmitter")
						sparkles.Name = "FinishSparkles"
						sparkles.Enabled = false
						sparkles.Color = ColorSequence.new(accent)
						sparkles.Size = NumberSequence.new(0.32, 0.05)
						sparkles.Speed = NumberRange.new(6, 12)
						sparkles.Acceleration = Vector3.new(0, -14, 0)
						sparkles.Lifetime = NumberRange.new(0.8, 1.4)
						sparkles.Rate = 24
						sparkles.SpreadAngle = Vector2.new(180, 180)
						sparkles.Parent = crown

						local retPrompt = Instance.new("ProximityPrompt")
						retPrompt.Name = "ReturnPlazaPrompt"
						retPrompt.ActionText = "Return to Start"
						retPrompt.ObjectText = (course.id or "Course") .. " Summit"
						retPrompt.HoldDuration = 0
						retPrompt.MaxActivationDistance = 10
						retPrompt.Parent = trophyBase
					end
				end

				parkour.Parent = plaza
			end
		end

		-- Bounce pads around the fountain plaza
		if typeof(resolvedParkour.BOUNCE_PADS) == "table" then
			local bounceFolder = Instance.new("Folder")
			bounceFolder.Name = "LobbyBouncePads"
			for _, spec in resolvedParkour.BOUNCE_PADS do
				local pad = makePart(
					bounceFolder,
					spec.id,
					Vector3.new(spec.sx, spec.sy, spec.sz),
					Vector3.new(spec.x, spec.y, spec.z),
					Color3.fromRGB(86, 220, 164),
					Enum.Material.Neon,
					true
				)
				pad.CanTouch = true
				pad:SetAttribute("BounceBoost", spec.boost or 72)
				makePart(
					bounceFolder,
					spec.id .. "_Ring",
					Vector3.new(spec.sx + 0.35, 0.12, spec.sz + 0.35),
					Vector3.new(spec.x, spec.y - spec.sy * 0.35, spec.z),
					Color3.fromRGB(210, 255, 230),
					Enum.Material.SmoothPlastic
				)
			end
			bounceFolder.Parent = plaza
		end

		-- Promenade speed boost strips
		if typeof(resolvedParkour.SPEED_PADS) == "table" then
			local speedFolder = Instance.new("Folder")
			speedFolder.Name = "LobbySpeedPads"
			for _, spec in resolvedParkour.SPEED_PADS do
				local pad = makePart(
					speedFolder,
					spec.id,
					Vector3.new(spec.sx, spec.sy, spec.sz),
					Vector3.new(spec.x, spec.y, spec.z),
					Color3.fromRGB(48, 188, 224),
					Enum.Material.Neon,
					true
				)
				pad.CanTouch = true
				pad:SetAttribute("SpeedMult", spec.speedMult or 1.45)
				pad:SetAttribute("SpeedDuration", spec.duration or 3.0)
				makePart(
					speedFolder,
					spec.id .. "_Frame",
					Vector3.new(spec.sx + 0.4, 0.14, spec.sz + 0.4),
					Vector3.new(spec.x, spec.y - 0.05, spec.z),
					darkSteel,
					Enum.Material.Metal,
					true
				)
				for _, offset in { -1.2, 1.2 } do
					makePart(
						speedFolder,
						spec.id .. "_Chevron",
						Vector3.new(0.55, 0.08, spec.sz * 0.72),
						Vector3.new(spec.x + offset, spec.y + spec.sy * 0.5 + 0.03, spec.z),
						Color3.fromRGB(245, 205, 86),
						Enum.Material.Neon
					)
				end
			end
			speedFolder.Parent = plaza
		end

		-- Warmup hop pillars near the Welcome Arch
		if typeof(resolvedParkour.WARMUP_PILLARS) == "table" then
			local warmup = Instance.new("Model")
			warmup.Name = "WarmupParkour"
			for _, spec in resolvedParkour.WARMUP_PILLARS do
				makePart(
					warmup,
					spec.id,
					Vector3.new(spec.sx, spec.sy, spec.sz),
					Vector3.new(spec.x, spec.y, spec.z),
					lightStone,
					Enum.Material.Concrete,
					true
				)
				makePart(
					warmup,
					spec.id .. "_Trim",
					Vector3.new(spec.sx + 0.12, 0.12, spec.sz + 0.12),
					Vector3.new(spec.x, spec.y + spec.sy * 0.5 - 0.02, spec.z),
					gateTeal,
					Enum.Material.Neon
				)
			end
			warmup.Parent = plaza
		end
	end

	-- CS2 Metropolis Master Plan Mini-City Showcase Diorama (East Crosswalk Promenade: 30, 0, 0)
	do
		local showcase = Instance.new("Model")
		showcase.Name = "CityModelShowcase"
		local sx, sz = 30, 0
		makePart(
			showcase,
			"PlinthBase",
			Vector3.new(7.4, 0.55, 7.4),
			Vector3.new(sx, 0.275, sz),
			stone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			showcase,
			"PedestalBody",
			Vector3.new(6.2, 1.85, 6.2),
			Vector3.new(sx, 1.45, sz),
			slate,
			Enum.Material.SmoothPlastic,
			true
		)
		makePart(
			showcase,
			"BrassTrim",
			Vector3.new(6.5, 0.18, 6.5),
			Vector3.new(sx, 2.42, sz),
			brass,
			Enum.Material.Metal
		)
		makePart(
			showcase,
			"DioramaDeck",
			Vector3.new(5.8, 0.16, 5.8),
			Vector3.new(sx, 2.55, sz),
			Color3.fromRGB(58, 92, 72),
			Enum.Material.SmoothPlastic
		)
		-- Miniature avenues & rail line
		makePart(
			showcase,
			"MiniAvenueX",
			Vector3.new(5.6, 0.06, 0.42),
			Vector3.new(sx, 2.66, sz),
			darkSteel,
			Enum.Material.SmoothPlastic
		)
		makePart(
			showcase,
			"MiniAvenueZ",
			Vector3.new(0.42, 0.06, 5.6),
			Vector3.new(sx, 2.66, sz),
			darkSteel,
			Enum.Material.SmoothPlastic
		)
		local miniTowers = {
			{ dx = -1.6, dz = -1.6, h = 1.9, c = glassTeal },
			{ dx = -1.6, dz = 1.5, h = 1.2, c = Color3.fromRGB(116, 198, 134) },
			{ dx = 1.5, dz = -1.5, h = 2.4, c = Color3.fromRGB(108, 174, 224) },
			{ dx = 1.7, dz = 1.6, h = 1.45, c = Color3.fromRGB(236, 176, 84) },
			{ dx = 0.0, dz = -1.8, h = 2.9, c = gateTeal },
		}
		for idx, mt in miniTowers do
			makePart(
				showcase,
				"MiniTower_" .. tostring(idx),
				Vector3.new(0.85, mt.h, 0.85),
				Vector3.new(sx + mt.dx, 2.65 + mt.h * 0.5, sz + mt.dz),
				mt.c,
				Enum.Material.SmoothPlastic
			)
		end
		local hood = makePart(
			showcase,
			"DisplayHood",
			Vector3.new(5.9, 3.2, 5.9),
			Vector3.new(sx, 4.18, sz),
			glassTeal,
			Enum.Material.Glass
		)
		hood.Transparency = 0.72
		local plaquePart = makePart(
			showcase,
			"ShowcasePlaque",
			Vector3.new(4.2, 0.72, 0.22),
			Vector3.new(sx, 1.5, sz + 3.18),
			darkSteel,
			Enum.Material.Metal
		)
		local plaqueGui = Instance.new("SurfaceGui")
		plaqueGui.Name = "PlaqueDisplay"
		plaqueGui.Face = Enum.NormalId.Front
		plaqueGui.CanvasSize = Vector2.new(320, 64)
		local plaqueLbl = Instance.new("TextLabel")
		plaqueLbl.Size = UDim2.fromScale(1, 1)
		plaqueLbl.BackgroundTransparency = 1
		plaqueLbl.Font = Enum.Font.GothamBold
		plaqueLbl.TextScaled = true
		plaqueLbl.TextColor3 = brass
		plaqueLbl.Text = "METROPOLIS MASTER PLAN"
		plaqueLbl.Parent = plaqueGui
		plaqueGui.Parent = plaquePart
		showcase.Parent = plaza
	end

	-- Civic Clock Tower (West Crosswalk Promenade: -36, 0, 0)
	do
		local tower = Instance.new("Model")
		tower.Name = "PlazaClockTower"
		local tx, tz = -36, 0
		makePart(
			tower,
			"TowerPlinth",
			Vector3.new(6.8, 1.2, 6.8),
			Vector3.new(tx, 0.6, tz),
			stone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			tower,
			"TowerShaft",
			Vector3.new(4.8, 18.0, 4.8),
			Vector3.new(tx, 10.2, tz),
			lightStone,
			Enum.Material.Concrete,
			true
		)
		local clockCore = makePart(
			tower,
			"ClockBelfry",
			Vector3.new(5.2, 5.0, 5.2),
			Vector3.new(tx, 21.7, tz),
			slate,
			Enum.Material.Slate,
			true
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			local cGui = Instance.new("SurfaceGui")
			cGui.Name = "ClockFace_" .. face.Name
			cGui.Face = face
			cGui.CanvasSize = Vector2.new(200, 200)
			local cLbl = Instance.new("TextLabel")
			cLbl.Size = UDim2.fromScale(1, 1)
			cLbl.BackgroundColor3 = Color3.fromRGB(26, 34, 42)
			cLbl.Font = Enum.Font.GothamBold
			cLbl.TextScaled = true
			cLbl.TextColor3 = warm
			cLbl.Text = "12 · 3 · 6 · 9"
			cLbl.Parent = cGui
			cGui.Parent = clockCore
		end
		makePart(
			tower,
			"TowerCopperRoof",
			Vector3.new(4.4, 2.2, 4.4),
			Vector3.new(tx, 25.3, tz),
			copper,
			Enum.Material.Metal
		)
		local spireLantern = makePart(
			tower,
			"TowerLantern",
			Vector3.new(1.0, 2.2, 1.0),
			Vector3.new(tx, 27.5, tz),
			warm,
			Enum.Material.Neon
		)
		local towerGlow = Instance.new("PointLight")
		towerGlow.Color = warm
		towerGlow.Range = 28
		towerGlow.Brightness = 0.75
		towerGlow.Parent = spireLantern
		tower.Parent = plaza
	end

	-- Parkour Hall of Fame Podium (South-West Open Courtyard: -39, 0, 19.5)
	do
		local podium = Instance.new("Model")
		podium.Name = "ParkourPodium"
		local px, pz = -39, 19.5
		makePart(
			podium,
			"PodiumDeck",
			Vector3.new(9.8, 0.35, 5.4),
			Vector3.new(px, 0.175, pz),
			stone,
			Enum.Material.Concrete,
			true
		)
		local stepSpecs = {
			{ name = "GoldStep", dx = 0, h = 1.65, c = Color3.fromRGB(244, 198, 76), rank = "1" },
			{ name = "SilverStep", dx = -2.6, h = 1.15, c = Color3.fromRGB(206, 214, 224), rank = "2" },
			{ name = "BronzeStep", dx = 2.6, h = 0.85, c = Color3.fromRGB(198, 134, 82), rank = "3" },
		}
		for _, st in stepSpecs do
			local block = makePart(
				podium,
				st.name,
				Vector3.new(2.3, st.h, 2.2),
				Vector3.new(px + st.dx, 0.35 + st.h * 0.5, pz + 0.6),
				slate,
				Enum.Material.Slate,
				true
			)
			makePart(
				podium,
				st.name .. "_Cap",
				Vector3.new(2.42, 0.16, 2.32),
				Vector3.new(px + st.dx, 0.35 + st.h + 0.08, pz + 0.6),
				st.c,
				Enum.Material.Metal,
				true
			)
			local rGui = Instance.new("SurfaceGui")
			rGui.Name = "RankSign"
			rGui.Face = Enum.NormalId.Front
			rGui.CanvasSize = Vector2.new(96, 96)
			local rLbl = Instance.new("TextLabel")
			rLbl.Size = UDim2.fromScale(1, 1)
			rLbl.BackgroundTransparency = 1
			rLbl.Font = Enum.Font.GothamBold
			rLbl.TextScaled = true
			rLbl.TextColor3 = st.c
			rLbl.Text = st.rank
			rLbl.Parent = rGui
			rGui.Parent = block
		end
		local podiumBoard = makePart(
			podium,
			"PodiumBoard",
			Vector3.new(8.2, 3.8, 0.45),
			Vector3.new(px, 3.1, pz - 1.7),
			darkSteel,
			Enum.Material.Metal,
			true
		)
		makePart(
			podium,
			"PodiumBoardFrame",
			Vector3.new(8.5, 0.25, 0.6),
			Vector3.new(px, 5.1, pz - 1.7),
			brass,
			Enum.Material.Metal
		)
		local pGui = Instance.new("SurfaceGui")
		pGui.Name = "PodiumDisplay"
		pGui.Face = Enum.NormalId.Front
		pGui.CanvasSize = Vector2.new(600, 320)
		local pTitle = Instance.new("TextLabel")
		pTitle.Name = "TitleLine"
		pTitle.Size = UDim2.new(1, -24, 0, 68)
		pTitle.Position = UDim2.fromOffset(12, 14)
		pTitle.BackgroundTransparency = 1
		pTitle.Font = Enum.Font.GothamBold
		pTitle.TextScaled = true
		pTitle.TextColor3 = Color3.fromRGB(244, 198, 76)
		pTitle.Text = "PARKOUR HALL OF FAME"
		pTitle.Parent = pGui
		local pLeader = Instance.new("TextLabel")
		pLeader.Name = "LeaderLine"
		pLeader.Size = UDim2.new(1, -24, 1, -96)
		pLeader.Position = UDim2.fromOffset(12, 84)
		pLeader.BackgroundTransparency = 1
		pLeader.Font = Enum.Font.GothamMedium
		pLeader.TextScaled = true
		pLeader.TextWrapped = true
		pLeader.TextColor3 = Color3.fromRGB(235, 242, 246)
		pLeader.Text = "Skyline: --\nHarbor: --\nSprint: --"
		pLeader.Parent = pGui
		pGui.Parent = podiumBoard
		podium.Parent = plaza
	end

	-- North-East Harbor Lighthouse Beacon (108, -0.65, -104)
	do
		local lh = Instance.new("Model")
		lh.Name = "HarborLighthouse"
		local lx, lz = 108, -104
		makePart(
			lh,
			"LighthouseBase",
			Vector3.new(7.4, 2.4, 7.4),
			Vector3.new(lx, 0.55, lz),
			stone,
			Enum.Material.Concrete,
			true
		)
		makePart(
			lh,
			"LighthouseShaft",
			Vector3.new(4.6, 16.0, 4.6),
			Vector3.new(lx, 9.75, lz),
			Color3.fromRGB(236, 238, 240),
			Enum.Material.Concrete,
			true
		)
		makePart(
			lh,
			"LighthouseStripe",
			Vector3.new(4.78, 4.2, 4.78),
			Vector3.new(lx, 10.5, lz),
			terracotta,
			Enum.Material.Concrete
		)
		makePart(
			lh,
			"LighthouseGallery",
			Vector3.new(6.2, 0.65, 6.2),
			Vector3.new(lx, 18.05, lz),
			darkSteel,
			Enum.Material.Metal
		)
		local lantern = makePart(
			lh,
			"LighthouseBeacon",
			Vector3.new(3.2, 3.0, 3.2),
			Vector3.new(lx, 19.85, lz),
			warm,
			Enum.Material.Neon
		)
		local beaconLight = Instance.new("PointLight")
		beaconLight.Color = warm
		beaconLight.Range = 42
		beaconLight.Brightness = 0.9
		beaconLight.Parent = lantern
		makePart(
			lh,
			"LighthouseCap",
			Vector3.new(4.0, 1.4, 4.0),
			Vector3.new(lx, 22.0, lz),
			terracotta,
			Enum.Material.Metal
		)
		lh.Parent = plaza
	end

	-- Four spaced SpawnLocations for large multiplayer server arrivals
	for _, pos in
		{
			Vector3.new(0, 0.28, 22),
			Vector3.new(-6, 0.28, 28),
			Vector3.new(6, 0.28, 28),
			Vector3.new(0, 0.28, -14),
		}
	do
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Lobby spawn"
		spawn.Size = Vector3.new(8, 0.25, 8)
		spawn.Position = pos
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Transparency = 1
		spawn.CanCollide = false
		spawn.Parent = plaza
	end

	plaza.Parent = parent
	return plaza
end

return LobbyPlaza
