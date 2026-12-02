--!strict
-- Local display circuit outside the buildable map. No gameplay or collision authority.
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local run = game:GetService("RunService")
if not run:IsStudio() or not require(shared.ReleaseConfig).ENABLE_EXPRESS_PREVIEW then
	return
end
local circuit = require(shared.ExpressCircuit)
local config = require(shared.Config)
local centerZ = -(config.MAP_CELLS * config.GRID_SIZE / 2 + circuit.radius + 12)
local scene = Instance.new("Folder")
scene.Name = "ExpressRailPreview"
scene.Parent = workspace
local steel = Color3.fromRGB(102, 115, 124)
local glass = Color3.fromRGB(27, 54, 68)
local pearl = Color3.fromRGB(224, 231, 227)
local stripe = Color3.fromRGB(17, 111, 113)

local function frame(distance: number): CFrame
	local x, z, dx, dz, bank = circuit.sample(distance)
	local pos = Vector3.new(x, 8, centerZ + z)
	return CFrame.lookAt(pos, pos + Vector3.new(dx, 0, dz)) * CFrame.Angles(0, 0, -bank)
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	wedge: boolean?
)
	local p = if wedge then Instance.new("WedgePart") else Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Parent = parent
	return p
end

local count = math.ceil(circuit.length / 6)
for i = 0, count - 1 do
	local a = frame(i * circuit.length / count)
	local b = frame((i + 1) * circuit.length / count)
	for _, lateral in { -2, 0, 2 } do
		local deck = lateral == 0
		local offset = CFrame.new(lateral, if deck then -0.6 else 0, 0)
		local start = (a * offset).Position
		local finish = (b * offset).Position
		local cf = CFrame.lookAt((start + finish) / 2, finish, a.UpVector + b.UpVector)
		part(
			scene,
			if deck then "Slab" else "Rail",
			Vector3.new(if deck then 9 else 0.18, if deck then 0.9 else 0.25, (finish - start).Magnitude + 0.04),
			cf,
			if deck then Color3.fromRGB(136, 139, 135) else steel,
			if deck then Enum.Material.Concrete else Enum.Material.Metal
		)
	end
	if i % 4 == 0 then
		part(
			scene,
			"Pier",
			Vector3.new(3, 9, 3),
			CFrame.new(a.Position - Vector3.new(0, 5, 0)),
			steel,
			Enum.Material.Concrete
		)
	end
end

local cars = {}
for i = 1, 3 do
	local car = Instance.new("Model")
	car.Name = if i == 2 then "Coach" else "DrivingCar"
	car.Parent = scene
	local body = part(car, "Shell", Vector3.new(7.6, 5, 18), CFrame.new(), pearl, Enum.Material.SmoothPlastic)
	car.PrimaryPart = body
	for _, side in { -1, 1 } do
		part(car, "Bogie", Vector3.new(5, 1.2, 3), CFrame.new(0, -2.9, side * 6), glass, Enum.Material.Metal)
		part(
			car,
			"Waist stripe",
			Vector3.new(0.12, 0.48, 18),
			CFrame.new(side * 3.81, -0.65, 0),
			stripe,
			Enum.Material.Metal
		)
		for window = -2, 2 do
			part(
				car,
				"Window",
				Vector3.new(0.12, 1.55, 2.65),
				CFrame.new(side * 3.82, 0.95, window * 3.25),
				glass,
				Enum.Material.Glass
			)
		end
	end
	if i ~= 2 then
		local direction = if i == 1 then -1 else 1
		local nose = CFrame.new(0, -0.45, direction * 11) * CFrame.Angles(0, if direction == -1 then 0 else math.pi, 0)
		part(car, "Sloped cab", Vector3.new(7.5, 4.1, 4.2), nose, pearl, Enum.Material.SmoothPlastic, true)
		part(
			car,
			"Windscreen",
			Vector3.new(5.8, 0.12, 2),
			nose * CFrame.new(0, 1.02, 1) * CFrame.Angles(-math.rad(44), 0, 0),
			glass,
			Enum.Material.Glass
		)
		part(
			car,
			"Marker lamps",
			Vector3.new(4.8, 0.22, 0.15),
			nose * CFrame.new(0, -1.94, -2.1),
			if i == 1 then pearl else Color3.fromRGB(194, 50, 44),
			Enum.Material.Neon
		)
	end
	table.insert(cars, car)
end
local function positionCars()
	local distance = (workspace:GetServerTimeNow() * circuit.speed) % circuit.length
	for i, car in cars do
		local d = distance - (i - 1) * 19.8
		local front = frame(d + 6)
		local rear = frame(d - 6)
		local cf = CFrame.lookAt((front.Position + rear.Position) / 2, front.Position, frame(d).UpVector)
		car:PivotTo(cf * CFrame.new(0, 3.58, 0))
	end
end
positionCars()
local connection = run.RenderStepped:Connect(positionCars)
script.Destroying:Once(function()
	connection:Disconnect()
	scene:Destroy()
end)
