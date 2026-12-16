--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local InteriorRules = require(ReplicatedStorage.Shared.InteriorRules)

local InteriorRoom = {}
local palettes = {
	Color3.fromRGB(94, 137, 128),
	Color3.fromRGB(143, 108, 132),
	Color3.fromRGB(95, 125, 162),
	Color3.fromRGB(163, 127, 89),
	Color3.fromRGB(125, 141, 102),
}
local wood = Color3.fromRGB(121, 90, 66)
local dark = Color3.fromRGB(48, 55, 65)
local cream = Color3.fromRGB(224, 218, 205)
local function part(
	model: Model,
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
	collide: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Position = position
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.Parent = model
	return p
end

function InteriorRoom.build(
	model: Model,
	origin: Vector3,
	kind: string,
	title: string,
	seed: number,
	low: boolean,
	layout: PlayerScaleRules.RoomLayout,
	exteriorColor: Color3?
): (Part, PointLight)
	local variant = InteriorRules.variant(seed)
	local accent = palettes[variant]
	if exteriorColor then
		accent = accent:Lerp(exteriorColor, 0.38)
	end
	local floorY = InteriorRules.FLOOR_TOP
	local ceilingY = floorY + layout.clearHeight
	local width, depth = layout.width, layout.depth
	local halfW, halfD = width / 2, depth / 2
	local wall = PlayerScaleRules.INTERIOR_WALL_THICKNESS
	local mirror = if variant % 2 == 0 then -1 else 1
	local function add(
		name: string,
		size: Vector3,
		offset: Vector3,
		color: Color3,
		material: Enum.Material?,
		collide: boolean?
	): Part
		local position = origin + Vector3.new(offset.X * mirror, offset.Y, offset.Z)
		return part(model, name, size, position, color, material or Enum.Material.SmoothPlastic, collide == true)
	end
	local floor = add(
		"Floor",
		Vector3.new(width, floorY * 2, depth),
		Vector3.zero,
		if kind == "Shop" then cream else wood,
		if kind == "Shop" then Enum.Material.Marble else Enum.Material.WoodPlanks,
		true
	)
	model.PrimaryPart = floor
	add("Ceiling", Vector3.new(width, wall, depth), Vector3.new(0, ceilingY + wall / 2, 0), cream, nil, true)
	local wallY = floorY + layout.clearHeight / 2
	for _, side in { -1, 1 } do
		add(
			"Side wall",
			Vector3.new(wall, layout.clearHeight, depth),
			Vector3.new(side * (halfW - wall / 2), wallY, 0),
			cream,
			nil,
			true
		)
	end
	local streetWallZ = -halfD + wall / 2
	local sidePanel = (width - layout.doorWidth) / 2
	for _, side in { -1, 1 } do
		add(
			"Street wall",
			Vector3.new(sidePanel, layout.clearHeight, wall),
			Vector3.new(side * (layout.doorWidth / 2 + sidePanel / 2), wallY, streetWallZ),
			cream,
			nil,
			true
		)
	end
	local lintel = layout.clearHeight - layout.doorHeight
	add(
		"Door lintel",
		Vector3.new(layout.doorWidth, lintel, wall),
		Vector3.new(0, floorY + layout.doorHeight + lintel / 2, streetWallZ),
		cream,
		nil,
		true
	)
	add(
		"Feature wall",
		Vector3.new(width, layout.clearHeight, wall),
		Vector3.new(0, wallY, halfD - wall / 2),
		accent,
		nil,
		true
	)
	local door = add(
		"Street door",
		Vector3.new(layout.doorWidth, layout.doorHeight, wall - 0.06),
		Vector3.new(0, floorY + layout.doorHeight / 2, streetWallZ),
		dark,
		nil,
		true
	)
	local audioSocket = Instance.new("Attachment")
	audioSocket.Name = "DoorAudioSocket"
	audioSocket.Parent = door
	add(
		"Exit mat",
		Vector3.new(InteriorRules.EXIT_MAT_WIDTH, 0.06, InteriorRules.EXIT_MAT_DEPTH),
		Vector3.new(0, floorY + 0.04, InteriorRules.exitMatCenter(depth)),
		Color3.fromRGB(38, 84, 105)
	)
	local exitSign = Instance.new("SurfaceGui")
	exitSign.Name = "StreetExitSign"
	exitSign.Face = Enum.NormalId.Back
	exitSign.Parent = door
	local exitLabel = Instance.new("TextLabel")
	exitLabel.Size = UDim2.fromScale(0.85, 0.16)
	exitLabel.Position = UDim2.fromScale(0.075, 0.18)
	exitLabel.BackgroundColor3 = Color3.fromRGB(38, 84, 105)
	exitLabel.TextColor3 = cream
	exitLabel.TextScaled = true
	exitLabel.Font = Enum.Font.GothamBold
	exitLabel.Text = "STREET EXIT"
	exitLabel.Parent = exitSign
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ExitPrompt"
	prompt.ActionText = "Exit"
	prompt.ObjectText = "Street"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = 9
	prompt.Parent = door

	local backWall = halfD - wall - 0.08
	local sign = add("Directory", Vector3.new(4.8, 0.8, 0.12), Vector3.new(0, floorY + 4.6, backWall), dark)
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Front
	surface.Parent = sign
	local caption = Instance.new("TextLabel")
	caption.Size = UDim2.fromScale(1, 1)
	caption.BackgroundTransparency = 1
	caption.TextScaled = true
	caption.Font = Enum.Font.GothamBold
	caption.TextColor3 = cream
	caption.Text = title
	caption.Parent = surface

	local lightFixture =
		add("Ceiling light", Vector3.new(5, 0.18, 2), Vector3.new(0, ceilingY - 0.35, 0), cream, Enum.Material.Neon)
	add(
		"LightFixture",
		Vector3.new(5.2, 0.14, 2.2),
		Vector3.new(0, ceilingY - 0.19, 0),
		Color3.fromRGB(80, 86, 96),
		Enum.Material.Metal
	)
	local light = Instance.new("PointLight")
	light.Range = math.max(width, depth) * 1.12
	light.Parent = lightFixture

	add(
		"BaseboardBack",
		Vector3.new(width - wall * 2, 0.34, 0.08),
		Vector3.new(0, floorY + 0.17, halfD - wall - 0.04),
		wood
	)
	add(
		"BaseboardLeft",
		Vector3.new(0.08, 0.34, depth - wall * 2),
		Vector3.new(-halfW + wall + 0.04, floorY + 0.17, 0),
		wood
	)
	add(
		"BaseboardRight",
		Vector3.new(0.08, 0.34, depth - wall * 2),
		Vector3.new(halfW - wall - 0.04, floorY + 0.17, 0),
		wood
	)
	add(
		"CeilingTrimBack",
		Vector3.new(width - wall * 2, 0.24, 0.1),
		Vector3.new(0, ceilingY - 0.12, halfD - wall - 0.05),
		cream
	)
	add(
		"CeilingTrimLeft",
		Vector3.new(0.1, 0.24, depth - wall * 2),
		Vector3.new(-halfW + wall + 0.05, ceilingY - 0.12, 0),
		cream
	)
	add(
		"CeilingTrimRight",
		Vector3.new(0.1, 0.24, depth - wall * 2),
		Vector3.new(halfW - wall - 0.05, ceilingY - 0.12, 0),
		cream
	)

	add(
		"WallArtFrame",
		Vector3.new(0.1, 1.5, 2.3),
		Vector3.new(-halfW + wall + 0.06, floorY + 3.5, 0),
		wood,
		Enum.Material.WoodPlanks
	)
	add(
		"WallArtCanvas",
		Vector3.new(0.12, 1.24, 2.04),
		Vector3.new(-halfW + wall + 0.08, floorY + 3.5, 0),
		accent:Lerp(cream, 0.35),
		Enum.Material.SmoothPlastic
	)
	add(
		"PlantPot",
		Vector3.new(0.7, 0.72, 0.7),
		Vector3.new(-halfW + wall + 0.65, floorY + 0.36, -halfD + wall + 0.7),
		Color3.fromRGB(166, 98, 66),
		Enum.Material.SmoothPlastic
	)
	local foliage = add(
		"PlantFoliage",
		Vector3.new(1.05, 1.05, 1.05),
		Vector3.new(-halfW + wall + 0.65, floorY + 1.08, -halfD + wall + 0.7),
		Color3.fromRGB(64, 134, 72),
		Enum.Material.Grass
	)
	foliage.Shape = Enum.PartType.Ball

	for _, side in { -1, 1 } do
		add(
			"Frosted window",
			Vector3.new(2.45, 1.4, 0.12),
			Vector3.new(side * halfW * 0.67, floorY + 3.6, backWall),
			Color3.fromRGB(154, 191, 205),
			Enum.Material.Glass
		)
		add(
			"WindowSill",
			Vector3.new(2.65, 0.12, 0.26),
			Vector3.new(side * halfW * 0.67, floorY + 2.86, backWall - 0.06),
			wood
		)
		add(
			"WindowMullion",
			Vector3.new(0.1, 1.4, 0.16),
			Vector3.new(side * halfW * 0.67, floorY + 3.6, backWall - 0.02),
			cream
		)
	end

	-- Furniture hugs the back wall so every entry slot and the central aisle stay open.
	local aisle = PlayerScaleRules.INTERIOR_AISLE_MIN
	local sideSpan = halfW - wall - aisle / 2
	local sideX = aisle / 2 + sideSpan / 2
	local function furnishing(name: string, side: number, w: number, h: number, d: number, color: Color3): Part
		return add(
			name,
			Vector3.new(math.min(w, sideSpan - 0.18), h, d),
			Vector3.new(side * sideX, floorY + h / 2, backWall - d / 2 - 0.06),
			color,
			nil,
			true
		)
	end
	local counter = PlayerScaleRules.COUNTER_HEIGHT
	local seat = PlayerScaleRules.SEAT_HEIGHT
	if kind == "Shop" then
		local till = furnishing("Checkout", 1, 3.6, counter, 1.45, wood)
		local shelf = furnishing("Display shelf", -1, 3.8, 3.1, 1.0, accent)
		local tillZ = till.Position.Z - origin.Z
		add("CashRegister", Vector3.new(0.85, 0.44, 0.72), Vector3.new(sideX, floorY + till.Size.Y + 0.22, tillZ), dark)
		add(
			"ShopRunner",
			Vector3.new(aisle - 0.4, 0.04, 2.8),
			Vector3.new(0, floorY + 0.025, 0.4),
			Color3.fromRGB(168, 72, 68),
			Enum.Material.Fabric
		)
		if not low then
			local shelfZ = shelf.Position.Z - origin.Z - 0.25
			for idx = 1, 3 do
				add(
					"ShelfItem",
					Vector3.new(0.55, 0.45, 0.45),
					Vector3.new(-sideX + (idx - 2) * 0.9, floorY + 2.45, shelfZ),
					palettes[((idx - 1) % #palettes) + 1]
				)
			end
		end
	elseif kind == "Office" then
		local rec = furnishing("Reception", -1, 3.7, counter, 1.45, wood)
		local ws = furnishing("Workstation", 1, 3.5, counter - 0.25, 1.55, accent)
		add(
			"ReceptionMonitor",
			Vector3.new(1.05, 0.62, 0.12),
			Vector3.new(-sideX, floorY + rec.Size.Y + 0.36, rec.Position.Z - origin.Z),
			dark
		)
		add(
			"DeskMonitor",
			Vector3.new(1.15, 0.68, 0.14),
			Vector3.new(sideX, floorY + ws.Size.Y + 0.4, ws.Position.Z - origin.Z + 0.2),
			dark
		)
		add(
			"Keyboard",
			Vector3.new(0.85, 0.06, 0.32),
			Vector3.new(sideX, floorY + ws.Size.Y + 0.03, ws.Position.Z - origin.Z - 0.2),
			cream
		)
		add(
			"OfficeRunner",
			Vector3.new(aisle - 0.35, 0.04, 2.5),
			Vector3.new(0, floorY + 0.025, 0.5),
			accent,
			Enum.Material.Fabric
		)
	elseif kind == "Healthcare" then
		local hRec = furnishing("Reception", -1, 3.6, counter, 1.45, wood)
		local bed = furnishing("Exam bed", 1, 3.65, 1.4, 1.55, cream)
		add(
			"VitalMonitor",
			Vector3.new(0.9, 0.58, 0.14),
			Vector3.new(-sideX, floorY + hRec.Size.Y + 0.34, hRec.Position.Z - origin.Z),
			dark
		)
		add(
			"ExamPillow",
			Vector3.new(0.95, 0.24, 0.65),
			Vector3.new(sideX + 0.85, floorY + bed.Size.Y + 0.12, bed.Position.Z - origin.Z),
			cream,
			Enum.Material.Fabric
		)
		add(
			"ClinicCross",
			Vector3.new(0.32, 1.0, 0.08),
			Vector3.new(0, floorY + 2.7, backWall),
			Color3.fromRGB(204, 48, 48)
		)
		add(
			"ClinicCross",
			Vector3.new(1.0, 0.32, 0.08),
			Vector3.new(0, floorY + 2.7, backWall),
			Color3.fromRGB(204, 48, 48)
		)
	elseif kind == "Education" then
		local desk = furnishing("Classroom table", -1, 3.2, counter - 0.3, 1.45, wood)
		local bookcase = furnishing("Bookcase", 1, 3.4, 3.3, 1.0, accent)
		add(
			"Chalkboard",
			Vector3.new(3.8, 1.55, 0.08),
			Vector3.new(0, floorY + 2.7, backWall),
			Color3.fromRGB(44, 92, 62)
		)
		add("ChalkTray", Vector3.new(3.9, 0.12, 0.22), Vector3.new(0, floorY + 1.9, backWall - 0.08), wood)
		add(
			"Notebook",
			Vector3.new(0.75, 0.06, 0.55),
			Vector3.new(-sideX, floorY + desk.Size.Y + 0.03, desk.Position.Z - origin.Z),
			cream
		)
		add(
			"BookRow",
			Vector3.new(1.8, 0.45, 0.45),
			Vector3.new(sideX, floorY + 2.2, bookcase.Position.Z - origin.Z - 0.2),
			Color3.fromRGB(186, 118, 62)
		)
	elseif kind == "Fire" or kind == "Police" or kind == "Waste" or kind == "Atrium" then
		local info = furnishing("Information counter", -1, 3.6, counter, 1.45, wood)
		local storage = kind == "Fire" or kind == "Waste"
		furnishing(
			if storage then "Equipment locker" else "Lobby bench",
			1,
			3.6,
			if storage then 3.6 else seat,
			1.3,
			accent
		)
		add(
			"DispatchMonitor",
			Vector3.new(1.0, 0.6, 0.14),
			Vector3.new(-sideX, floorY + info.Size.Y + 0.34, info.Position.Z - origin.Z),
			dark
		)
		add(
			"CivicPlaque",
			Vector3.new(2.2, 0.95, 0.08),
			Vector3.new(0, floorY + 2.8, backWall),
			Color3.fromRGB(196, 172, 96),
			Enum.Material.Metal
		)
		add(
			"LobbyRunner",
			Vector3.new(aisle - 0.35, 0.04, 2.6),
			Vector3.new(0, floorY + 0.025, 0.4),
			accent,
			Enum.Material.Fabric
		)
	else
		local sofa = furnishing("Sofa seat", -1, 3.8, seat, 1.7, accent)
		local sofaZ = sofa.Position.Z - origin.Z
		add(
			"Sofa back",
			Vector3.new(sofa.Size.X, 0.9, 0.32),
			Vector3.new(-sideX, floorY + seat + 0.45, backWall - 0.23),
			accent,
			nil,
			true
		)
		add(
			"ThrowPillowL",
			Vector3.new(0.55, 0.42, 0.34),
			Vector3.new(-sideX - 0.95, floorY + seat + 0.22, sofaZ),
			cream,
			Enum.Material.Fabric
		)
		add(
			"ThrowPillowR",
			Vector3.new(0.55, 0.42, 0.34),
			Vector3.new(-sideX + 0.95, floorY + seat + 0.22, sofaZ),
			wood,
			Enum.Material.Fabric
		)
		if kind == "Apartments" then
			furnishing("Mailboxes", 1, 3.4, 2.7, 0.6, dark)
			add("NoticeBoard", Vector3.new(2.4, 1.15, 0.1), Vector3.new(sideX, floorY + 3.65, backWall - 0.06), wood)
		else
			local kitchen = furnishing("Kitchen counter", 1, 3.5, counter, 1.45, cream)
			add(
				"SinkBasin",
				Vector3.new(1.15, 0.08, 0.72),
				Vector3.new(sideX, floorY + kitchen.Size.Y + 0.04, kitchen.Position.Z - origin.Z),
				Color3.fromRGB(186, 194, 204),
				Enum.Material.Metal
			)
			add("UpperCabinet", Vector3.new(2.6, 1.05, 0.65), Vector3.new(sideX, floorY + 4.3, backWall - 0.38), wood)
		end
		if not low then
			add(
				"Rug",
				Vector3.new(aisle - 0.35, 0.04, 2.25),
				Vector3.new(0, floorY + 0.025, halfD * 0.48),
				dark,
				Enum.Material.Fabric
			)
		end
	end
	return floor, light
end

return InteriorRoom
