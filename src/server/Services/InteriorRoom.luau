--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
	low: boolean
): (Part, PointLight)
	local variant = InteriorRules.variant(seed)
	local accent = palettes[variant]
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
		Vector3.new(26, 1, 26),
		Vector3.zero,
		if kind == "Shop" then cream else wood,
		if kind == "Shop" then Enum.Material.Marble else Enum.Material.WoodPlanks,
		true
	)
	model.PrimaryPart = floor
	add("Ceiling", Vector3.new(26, 0.5, 26), Vector3.new(0, 9, 0), cream, nil, true)
	for _, side in { -1, 1 } do
		add("Side wall", Vector3.new(1, 9, 26), Vector3.new(side * 12.5, 4.5, 0), cream, nil, true)
	end
	add("Street wall", Vector3.new(26, 9, 1), Vector3.new(0, 4.5, -12.5), cream, nil, true)
	add("Feature wall", Vector3.new(26, 9, 1), Vector3.new(0, 4.5, 12.5), accent, nil, true)
	local door = add("Street door", Vector3.new(4, 6, 0.25), Vector3.new(0, 3.5, -11.9), dark)
	local audioSocket = Instance.new("Attachment")
	audioSocket.Name = "DoorAudioSocket"
	audioSocket.Parent = door
	add("Exit mat", Vector3.new(5, 0.08, 3), Vector3.new(0, 0.55, -10.4), Color3.fromRGB(38, 84, 105))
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

	local sign = add("Directory", Vector3.new(9, 1.6, 0.12), Vector3.new(0, 6.8, 11.85), dark)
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
		add("Ceiling light", Vector3.new(5, 0.18, 2), Vector3.new(0, 8.65, 0), cream, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Range = 32
	light.Parent = lightFixture

	for _, side in { -1, 1 } do
		add(
			"Frosted window",
			Vector3.new(4, 2.4, 0.12),
			Vector3.new(side * 8, 5.5, 11.85),
			Color3.fromRGB(154, 191, 205),
			Enum.Material.Glass
		)
	end

	if kind == "Shop" then
		add("Checkout", Vector3.new(5, 2.7, 2), Vector3.new(7, 1.85, 7), wood, Enum.Material.Wood, true)
		add("Register", Vector3.new(1, 0.5, 0.8), Vector3.new(7, 3.45, 7), dark)
		for _, x in { -8, -3 } do
			add("Shelf", Vector3.new(2, 2.6, 5), Vector3.new(x, 1.8, 5), accent, nil, true)
			if not low then
				for z = 3, 7, 2 do
					add("Display pack", Vector3.new(0.7, 0.5, 0.8), Vector3.new(x, 3.35, z), cream)
				end
			end
		end
	elseif kind == "Office" then
		add("Reception", Vector3.new(7, 2.7, 2), Vector3.new(0, 1.85, 8), wood, Enum.Material.Wood, true)
		for _, x in { -8, 8 } do
			add("Workstation", Vector3.new(4, 2.5, 2), Vector3.new(x, 1.75, 4), accent, nil, true)
			add("Monitor", Vector3.new(1.4, 0.9, 0.2), Vector3.new(x, 3.4, 4.45), dark)
			if not low then
				add("Chair", Vector3.new(1.4, 1.3, 1.4), Vector3.new(x, 1.15, 2.2), dark, nil, true)
			end
		end
	elseif kind == "Healthcare" then
		add("Reception", Vector3.new(4, 2.4, 2), Vector3.new(-7, 1.7, 6), wood, nil, true)
		for _, x in { 4, 8 } do
			add("Exam bed", Vector3.new(2.4, 1.3, 4), Vector3.new(x, 1.15, 6), cream, nil, true)
		end
	elseif kind == "Education" then
		add("Teaching board", Vector3.new(8, 2.4, 0.2), Vector3.new(0, 5, 11.7), dark)
		for _, x in { -6, 0, 6 } do
			add("Classroom table", Vector3.new(3, 1.7, 2), Vector3.new(x, 1.35, 5), wood, nil, true)
		end
	elseif kind == "Fire" or kind == "Police" or kind == "Waste" or kind == "Atrium" then
		add("Information counter", Vector3.new(5, 2.4, 2), Vector3.new(0, 1.7, 8), wood, nil, true)
		for _, x in { -8, 8 } do
			add(
				if kind == "Fire" then "Gear locker" elseif kind == "Waste" then "Supply cabinet" else "Lobby bench",
				Vector3.new(3, if kind == "Fire" then 3 else 1.4, 1.6),
				Vector3.new(x, if kind == "Fire" then 2 else 1.2, 5),
				accent,
				nil,
				true
			)
		end
	else
		add("Sofa seat", Vector3.new(5.5, 1.2, 2.2), Vector3.new(-7, 1.1, 6), accent, nil, true)
		add("Sofa back", Vector3.new(5.5, 1.7, 0.55), Vector3.new(-7, 2.1, 6.8), accent, nil, true)
		add("Coffee table", Vector3.new(3.7, 1.1, 1.8), Vector3.new(-7, 1.05, 3.1), wood, Enum.Material.Wood, true)
		if kind == "Apartments" then
			add("Mailboxes", Vector3.new(5, 2, 0.55), Vector3.new(7, 3, 11.65), dark, Enum.Material.Metal)
		else
			add("Kitchen counter", Vector3.new(5, 2.6, 2), Vector3.new(7, 1.8, 8), cream, nil, true)
		end
		if not low then
			add("Rug", Vector3.new(6.5, 0.06, 5), Vector3.new(-7, 0.54, 4.5), dark, Enum.Material.Fabric)
			add("Sideboard", Vector3.new(3, 1.7, 1.6), Vector3.new(8, 1.35, 3), wood, Enum.Material.Wood, true)
		end
	end
	return floor, light
end

return InteriorRoom
