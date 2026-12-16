--!strict
-- Local display circuit outside the buildable map. No gameplay or collision authority.
local run = game:GetService("RunService")
if not run:IsStudio() then
	return
end
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared", 15)
if not shared or not require(shared.ReleaseConfig).ENABLE_EXPRESS_PREVIEW then
	return
end
local circuit = require(shared.ExpressCircuit)
local config = require(shared.Config)
local centerZ = -(config.MAP_CELLS * config.GRID_SIZE / 2 + circuit.radius + 12)
local scene = Instance.new("Folder")
scene.Name = "ExpressRailPreview"
scene.Parent = workspace

local steel = Color3.fromRGB(102, 115, 124)
local darkMetal = Color3.fromRGB(36, 42, 48)
local glass = Color3.fromRGB(27, 54, 68)
local pearl = Color3.fromRGB(224, 231, 227)
local doorShade = Color3.fromRGB(196, 206, 204)
local roofGray = Color3.fromRGB(174, 182, 184)
local stripe = Color3.fromRGB(17, 111, 113)
local concrete = Color3.fromRGB(136, 139, 135)
local sleeperConcrete = Color3.fromRGB(108, 110, 108)
local warmLamp = Color3.fromRGB(255, 248, 225)
local tailLamp = Color3.fromRGB(215, 48, 42)
local amberLed = Color3.fromRGB(245, 178, 56)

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
			if deck then concrete else steel,
			if deck then Enum.Material.Concrete else Enum.Material.Metal
		)
	end
	for _, lateral in { -4.35, 4.35 } do
		local offset = CFrame.new(lateral, 0.05, 0)
		local start = (a * offset).Position
		local finish = (b * offset).Position
		local cf = CFrame.lookAt((start + finish) / 2, finish, a.UpVector + b.UpVector)
		part(
			scene,
			"Parapet",
			Vector3.new(0.35, 0.75, (finish - start).Magnitude + 0.04),
			cf,
			concrete,
			Enum.Material.Concrete
		)
	end
	if i % 2 == 0 then
		part(
			scene,
			"Sleeper",
			Vector3.new(5.2, 0.16, 0.55),
			a * CFrame.new(0, -0.14, 0),
			sleeperConcrete,
			Enum.Material.Concrete
		)
	end
	if i % 4 == 0 then
		local pierPos = a.Position - Vector3.new(0, 5, 0)
		part(scene, "Pier", Vector3.new(3, 9, 3), CFrame.new(pierPos), steel, Enum.Material.Concrete)
		local capPos = a.Position - Vector3.new(0, 1.45, 0)
		local flatLook = Vector3.new(a.LookVector.X, 0, a.LookVector.Z)
		local capCf = if flatLook.Magnitude > 0.01 then CFrame.lookAt(capPos, capPos + flatLook) else CFrame.new(capPos)
		part(scene, "PierCap", Vector3.new(8.2, 0.9, 3.2), capCf, concrete, Enum.Material.Concrete)
	end
end

local cars: { Model } = {}
for i = 1, 3 do
	local car = Instance.new("Model")
	car.Name = if i == 2 then "Coach" else "DrivingCar"
	car.Parent = scene
	local body = part(car, "Shell", Vector3.new(8.6, 8.5, 18), CFrame.new(), pearl, Enum.Material.SmoothPlastic)
	car.PrimaryPart = body
	part(car, "RoofCap", Vector3.new(7.4, 0.55, 17.6), CFrame.new(0, 4.52, 0), roofGray, Enum.Material.SmoothPlastic)
	part(car, "UnderbodySkirt", Vector3.new(7.4, 1.0, 8.6), CFrame.new(0, -4.55, 0), darkMetal, Enum.Material.Metal)
	for _, endSign in { -1, 1 } do
		part(
			car,
			"HvacPod",
			Vector3.new(3.4, 0.5, 2.8),
			CFrame.new(0, 5.0, endSign * 4.2),
			roofGray,
			Enum.Material.Metal
		)
		part(car, "Bogie", Vector3.new(5.2, 1.2, 3), CFrame.new(0, -4.65, endSign * 6), darkMetal, Enum.Material.Metal)
		for _, axle in { -0.95, 0.95 } do
			part(
				car,
				"Wheelset",
				Vector3.new(4.3, 1.1, 1.1),
				CFrame.new(0, -4.8, endSign * 6 + axle),
				steel,
				Enum.Material.Metal,
				"Cylinder"
			)
		end
	end
	for _, side in { -1, 1 } do
		part(
			car,
			"WaistStripe",
			Vector3.new(0.12, 0.55, 18),
			CFrame.new(side * 4.32, -0.9, 0),
			stripe,
			Enum.Material.Metal
		)
		part(
			car,
			"RoofAccentStripe",
			Vector3.new(0.12, 0.28, 18),
			CFrame.new(side * 4.32, 3.85, 0),
			stripe,
			Enum.Material.Metal
		)
		for _, doorZ in { -6.1, 6.1 } do
			part(
				car,
				"Door",
				Vector3.new(0.12, 7.0, 3.8),
				CFrame.new(side * 4.32, -0.65, doorZ),
				doorShade,
				Enum.Material.SmoothPlastic
			)
			part(
				car,
				"DoorGlass",
				Vector3.new(0.15, 2.4, 2.2),
				CFrame.new(side * 4.33, 0.9, doorZ),
				glass,
				Enum.Material.Glass
			)
		end
		for _, wz in { -2.85, -0.95, 0.95, 2.85 } do
			part(
				car,
				"Window",
				Vector3.new(0.12, 2.2, 1.55),
				CFrame.new(side * 4.33, 1.25, wz),
				glass,
				Enum.Material.Glass
			)
		end
	end
	if i ~= 2 then
		local direction = if i == 1 then -1 else 1
		local yaw = if direction == -1 then 0 else math.pi
		local nose = CFrame.new(0, -0.65, direction * 11.3) * CFrame.Angles(0, yaw, 0)
		part(car, "Sloped cab", Vector3.new(8.4, 7.2, 4.6), nose, pearl, Enum.Material.SmoothPlastic, "Wedge")
		part(
			car,
			"NoseSkirt",
			Vector3.new(8.2, 0.8, 4.2),
			nose * CFrame.new(0, -3.9, 0.1),
			darkMetal,
			Enum.Material.Metal
		)
		part(
			car,
			"Windscreen",
			Vector3.new(6.4, 0.14, 2.8),
			nose * CFrame.new(0, 1.5, 0.85) * CFrame.Angles(-math.rad(54), 0, 0),
			glass,
			Enum.Material.Glass
		)
		part(
			car,
			"DestBoard",
			Vector3.new(3.4, 0.4, 0.16),
			nose * CFrame.new(0, 2.95, 1.8),
			amberLed,
			Enum.Material.Neon
		)
		local lampColor = if i == 1 then warmLamp else tailLamp
		for _, side in { -1, 1 } do
			part(
				car,
				"Headlamp",
				Vector3.new(0.95, 0.38, 0.18),
				nose * CFrame.new(side * 2.4, -2.9, -2.32),
				lampColor,
				Enum.Material.Neon
			)
			part(
				car,
				"CabSideWindow",
				Vector3.new(0.14, 2.0, 1.6),
				CFrame.new(side * 4.32, 1.25, direction * 8.15),
				glass,
				Enum.Material.Glass
			)
		end
	else
		part(car, "PantographBase", Vector3.new(2.2, 0.25, 2.2), CFrame.new(0, 4.9, 0), darkMetal, Enum.Material.Metal)
		part(
			car,
			"PantographLowerArm",
			Vector3.new(0.18, 0.18, 2.2),
			CFrame.new(0, 5.45, 0.55) * CFrame.Angles(math.rad(32), 0, 0),
			steel,
			Enum.Material.Metal
		)
		part(
			car,
			"PantographUpperArm",
			Vector3.new(0.16, 0.16, 2.1),
			CFrame.new(0, 6.25, 0.45) * CFrame.Angles(-math.rad(28), 0, 0),
			steel,
			Enum.Material.Metal
		)
		part(
			car,
			"PantographHead",
			Vector3.new(3.4, 0.14, 0.35),
			CFrame.new(0, 6.75, -0.45),
			darkMetal,
			Enum.Material.Metal
		)
	end
	table.insert(cars, car)
end

local gangways: { Model } = {}
for _ = 1, 2 do
	local gw = Instance.new("Model")
	gw.Name = "Gangway"
	gw.Parent = scene
	local bellows = part(gw, "Bellows", Vector3.new(6.2, 7.0, 1.9), CFrame.new(), darkMetal, Enum.Material.Fabric)
	gw.PrimaryPart = bellows
	part(gw, "Coupler", Vector3.new(1.2, 0.5, 2.2), CFrame.new(0, -4.0, 0), steel, Enum.Material.Metal)
	table.insert(gangways, gw)
end

local function positionCars()
	local distance = (workspace:GetServerTimeNow() * circuit.speed) % circuit.length
	for i, car in cars do
		local d = distance - (i - 1) * circuit.carSpacing
		local front = frame(d + 6)
		local rear = frame(d - 6)
		local cf = CFrame.lookAt((front.Position + rear.Position) / 2, front.Position, frame(d).UpVector)
		car:PivotTo(cf * CFrame.new(0, 5.35, 0))
	end
	for g, gw in gangways do
		local midD = distance - (g - 0.5) * circuit.carSpacing
		gw:PivotTo(frame(midD) * CFrame.new(0, 5.35, 0))
	end
end
positionCars()
local connection = run.RenderStepped:Connect(positionCars)
script.Destroying:Once(function()
	connection:Disconnect()
	scene:Destroy()
end)
