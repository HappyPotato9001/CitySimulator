--!strict
--[[
	Phase 11 — physics cars (VehicleSeat) + scripted helicopter / airplane.
	Separate from TrafficSimulationService ambient agents.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local TerrainService = require(script.Parent.TerrainService)

local PlayableVehicleService = {}

type Occupancy = {
	userId: number,
	kind: string, -- Car | Heli | Plane
	vehicleId: string,
}

local folder: Folder? = nil
local aviationFolder: Folder? = nil
local vehicles: { [string]: Model } = {}
local occupants: { [number]: Occupancy } = {} -- userId →
local vehicleDriver: { [string]: number } = {} -- vehicleId → userId
local personalCars: { [number]: { string } } = {} -- userId → vehicleIds purchased
local spawnCFrames: { [string]: CFrame } = {} -- recovery positions
local carSpeed: { [string]: number } = {}
local heliYaw: { [string]: number } = {}
local nextId = 1
local aircraftConn: RBXScriptConnection? = nil
local aircraftInput: { [number]: { throttle: number, pitch: number, yaw: number, roll: number, ascend: number } } = {}

local function ensureFolders()
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(GameplayModeConfig.FOLDER_PLAYABLE)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		local f = Instance.new("Folder")
		f.Name = GameplayModeConfig.FOLDER_PLAYABLE
		f.Parent = city
		folder = f
	end
	local av = city:FindFirstChild(GameplayModeConfig.FOLDER_AVIATION)
	if av and av:IsA("Folder") then
		aviationFolder = av
	else
		local a = Instance.new("Folder")
		a.Name = GameplayModeConfig.FOLDER_AVIATION
		a.Parent = city
		aviationFolder = a
	end
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function cellWorld(x: number, z: number, yOff: number): Vector3
	local y = Config.MAP_HEIGHT
	if TerrainService.getWorldY then
		y = TerrainService.getWorldY(x, z)
	end
	return GridUtil.gridToWorld(x, z, y + yOff)
end

local function makePad(name: string, pos: Vector3, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.Concrete
	p.Color = color
	p.Size = size
	p.Position = pos
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = aviationFolder
	return p
end

function PlayableVehicleService.createAviationPads()
	ensureFolders()
	if not aviationFolder then
		return
	end
	aviationFolder:ClearAllChildren()

	-- City garage marker (purchase / recover cars)
	local gCell = GameplayModeConfig.GARAGE_CELL
	local gPos = cellWorld(gCell.x, gCell.z, 0.5)
	local garage = makePad("Garage", gPos, Vector3.new(14, 0.7, 12), Color3.fromRGB(55, 70, 90))
	garage:SetAttribute("IsGarage", true)
	local gPrompt = Instance.new("ProximityPrompt")
	gPrompt.Name = "GaragePrompt"
	gPrompt.ActionText = "Garage"
	gPrompt.ObjectText = "City Garage"
	gPrompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	gPrompt.RequiresLineOfSight = false
	gPrompt.Parent = garage
	local sign = Instance.new("Part")
	sign.Name = "GarageSign"
	sign.Anchored = true
	sign.CanCollide = false
	sign.Size = Vector3.new(6, 1.2, 0.3)
	sign.Color = Color3.fromRGB(72, 148, 210)
	sign.Material = Enum.Material.SmoothPlastic
	sign.Position = gPos + Vector3.new(0, 3, -5)
	sign.Parent = aviationFolder

	local heli = GameplayModeConfig.HELI_PAD_CELL
	local heliPos = cellWorld(heli.x, heli.z, 0.4)
	makePad("Helipad", heliPos, Vector3.new(18, 0.6, 18), Color3.fromRGB(50, 55, 60))
	local H = Instance.new("Part")
	H.Name = "HMark"
	H.Anchored = true
	H.CanCollide = false
	H.Material = Enum.Material.Neon
	H.Color = Color3.fromRGB(240, 240, 240)
	H.Size = Vector3.new(6, 0.2, 1.2)
	H.Position = heliPos + Vector3.new(0, 0.4, 0)
	H.Parent = aviationFolder
	local H2 = H:Clone()
	H2.Size = Vector3.new(1.2, 0.2, 6)
	H2.Parent = aviationFolder

	local origin = GameplayModeConfig.RUNWAY_ORIGIN
	local len = GameplayModeConfig.RUNWAY_LENGTH_CELLS
	local midX = origin.x + math.floor(len / 2)
	local runwayPos = cellWorld(midX, origin.z, 0.35)
	makePad("Runway", runwayPos, Vector3.new(len * Config.GRID_SIZE, 0.5, 10), Color3.fromRGB(45, 48, 52))
	-- Centerline dashes
	for i = 0, len - 1, 2 do
		local dash = Instance.new("Part")
		dash.Name = "Dash"
		dash.Anchored = true
		dash.CanCollide = false
		dash.Material = Enum.Material.SmoothPlastic
		dash.Color = Color3.fromRGB(240, 230, 100)
		dash.Size = Vector3.new(Config.GRID_SIZE * 0.8, 0.15, 0.5)
		dash.Position = cellWorld(origin.x + i, origin.z, 0.7)
		dash.Parent = aviationFolder
	end
end

local function buildCar(id: string, pos: Vector3, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = "Car_" .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Car")
	model:SetAttribute("Playable", true)

	local size = GameplayModeConfig.CAR.size
	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = size
	body.Color = color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = false
	body.CanCollide = true
	body.Massless = false
	body.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0))
	body.Parent = model

	local cabin = Instance.new("Part")
	cabin.Name = "Cabin"
	cabin.Size = Vector3.new(size.X * 0.85, size.Y * 0.55, size.Z * 0.48)
	cabin.Color = Color3.fromRGB(40, 55, 75)
	cabin.Material = Enum.Material.Glass
	cabin.Transparency = 0.38
	cabin.Anchored = false
	cabin.CanCollide = false
	cabin.CFrame = body.CFrame * CFrame.new(0, size.Y * 0.45, -size.Z * 0.08)
	cabin.Parent = model
	weld(body, cabin)

	local hood = Instance.new("Part")
	hood.Name = "Hood"
	hood.Size = Vector3.new(size.X * 0.92, size.Y * 0.22, size.Z * 0.28)
	hood.Color = color:Lerp(Color3.new(0, 0, 0), 0.08)
	hood.Material = Enum.Material.SmoothPlastic
	hood.Anchored = false
	hood.CanCollide = false
	hood.CFrame = body.CFrame * CFrame.new(0, size.Y * 0.15, -size.Z * 0.32)
	hood.Parent = model
	weld(body, hood)

	for _, side in { -1, 1 } do
		for _, along in { -size.Z * 0.32, size.Z * 0.32 } do
			local wheel = Instance.new("Part")
			wheel.Name = "Wheel"
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(0.7, size.X * 0.18, size.X * 0.18)
			wheel.Color = Color3.fromRGB(28, 28, 32)
			wheel.Material = Enum.Material.SmoothPlastic
			wheel.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.05, 0, 1, 1)
			wheel.Anchored = false
			wheel.CanCollide = true
			wheel.CFrame = body.CFrame
				* CFrame.new(side * size.X * 0.52, -size.Y * 0.42, along)
				* CFrame.Angles(0, 0, math.rad(90))
			wheel.Parent = model
			weld(body, wheel)
		end
	end

	for _, spec in
		{
			{ name = "HeadL", color = Color3.fromRGB(255, 245, 200), z = -1 },
			{ name = "HeadR", color = Color3.fromRGB(255, 245, 200), z = -1 },
			{ name = "TailL", color = Color3.fromRGB(200, 40, 40), z = 1 },
			{ name = "TailR", color = Color3.fromRGB(200, 40, 40), z = 1 },
		}
	do
		local light = Instance.new("Part")
		light.Name = spec.name
		light.Size = Vector3.new(0.35, 0.2, 0.12)
		light.Color = spec.color
		light.Material = Enum.Material.Neon
		light.Transparency = 0.35
		light.Anchored = false
		light.CanCollide = false
		local xOff = if string.find(spec.name, "L") then -size.X * 0.28 else size.X * 0.28
		light.CFrame = body.CFrame * CFrame.new(xOff, 0, spec.z * size.Z * 0.48)
		light.Parent = model
		weld(body, light)
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriveSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Color = Color3.fromRGB(30, 30, 35)
	seat.Anchored = false
	seat.CanCollide = false
	seat.MaxSpeed = GameplayModeConfig.CAR.maxSpeed
	seat.Torque = GameplayModeConfig.CAR.torque
	seat.TurnSpeed = GameplayModeConfig.CAR.turnSpeed
	seat.HeadsUpDisplay = false
	seat.CFrame = body.CFrame * CFrame.new(0, 0.45, 0.35)
	seat.Parent = model
	weld(body, seat)

	local driveAttachment = Instance.new("Attachment")
	driveAttachment.Name = "DriveAttachment"
	driveAttachment.Parent = body

	local driveVelocity = Instance.new("LinearVelocity")
	driveVelocity.Name = "DriveVelocity"
	driveVelocity.Attachment0 = driveAttachment
	driveVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	driveVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	driveVelocity.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	driveVelocity.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	driveVelocity.MaxForce = 250000
	driveVelocity.PlaneVelocity = Vector2.zero
	driveVelocity.Parent = body

	local steerVelocity = Instance.new("AngularVelocity")
	steerVelocity.Name = "SteerVelocity"
	steerVelocity.Attachment0 = driveAttachment
	steerVelocity.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	steerVelocity.MaxTorque = 250000
	steerVelocity.AngularVelocity = Vector3.zero
	steerVelocity.Parent = body

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterPrompt"
	prompt.ActionText = GameplayModeConfig.DRIVE_PROMPT
	prompt.ObjectText = "Car"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

local function buildHeli(id: string, pos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Heli_" .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Heli")
	model:SetAttribute("Playable", true)

	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = GameplayModeConfig.HELI.size
	body.Color = Color3.fromRGB(70, 120, 90)
	body.Material = Enum.Material.Metal
	body.Anchored = true -- scripted flight uses CFrame / Assembly
	body.CanCollide = true
	body.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
	body.Parent = model

	local rotor = Instance.new("Part")
	rotor.Name = "Rotor"
	rotor.Size = Vector3.new(14, 0.2, 1.2)
	rotor.Color = Color3.fromRGB(40, 40, 45)
	rotor.Material = Enum.Material.Metal
	rotor.Anchored = true
	rotor.CanCollide = false
	rotor.CFrame = body.CFrame * CFrame.new(0, 2.2, 0)
	rotor.Parent = model

	local seat = Instance.new("Seat")
	seat.Name = "PilotSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CFrame = body.CFrame * CFrame.new(0, 0.4, 1)
	seat.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = GameplayModeConfig.FLY_PROMPT
	prompt.ObjectText = "Helicopter"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

local function buildPlane(id: string, pos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Plane_" .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Plane")
	model:SetAttribute("Playable", true)

	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = GameplayModeConfig.PLANE.size
	body.Color = Color3.fromRGB(220, 225, 230)
	body.Material = Enum.Material.Metal
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0)) * CFrame.Angles(0, math.rad(-90), 0)
	body.Parent = model

	local wing = Instance.new("Part")
	wing.Name = "Wing"
	wing.Size = Vector3.new(22, 0.4, 4)
	wing.Color = Color3.fromRGB(200, 205, 210)
	wing.Material = Enum.Material.Metal
	wing.Anchored = true
	wing.CanCollide = false
	wing.CFrame = body.CFrame * CFrame.new(0, 0, 0)
	wing.Parent = model

	local seat = Instance.new("Seat")
	seat.Name = "PilotSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = false
	seat.CFrame = body.CFrame * CFrame.new(0, body.Size.Y / 2 + seat.Size.Y / 2, -4)
	seat.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = GameplayModeConfig.FLY_PROMPT
	prompt.ObjectText = "Airplane"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

function PlayableVehicleService.spawnFleet()
	ensureFolders()
	PlayableVehicleService.createAviationPads()
	if folder then
		folder:ClearAllChildren()
	end
	vehicles = {}
	vehicleDriver = {}
	occupants = {}
	personalCars = {}
	spawnCFrames = {}
	carSpeed = {}
	heliYaw = {}

	local colors = GameplayModeConfig.CAR.colors
	for i, cell in GameplayModeConfig.CAR_SPAWN_CELLS do
		local id = "car" .. tostring(nextId)
		nextId += 1
		local pos = cellWorld(cell.x, cell.z, 1)
		local model = buildCar(id, pos, colors[((i - 1) % #colors) + 1])
		model:SetAttribute("CityFleet", true)
		vehicles[id] = model
	end

	local heliId = "heli1"
	local heliCell = GameplayModeConfig.HELI_PAD_CELL
	vehicles[heliId] = buildHeli(heliId, cellWorld(heliCell.x, heliCell.z, 1))

	local planeId = "plane1"
	local run = GameplayModeConfig.RUNWAY_ORIGIN
	vehicles[planeId] = buildPlane(planeId, cellWorld(run.x + 2, run.z, 1))

	print("[PlayableVehicleService] Fleet ready cars+heli+plane")
end

function PlayableVehicleService.countPersonalCars(userId: number): number
	local list = personalCars[userId]
	return if list then #list else 0
end

function PlayableVehicleService.purchasePersonalCar(player: Player): Types.ActionResult
	local owned = PlayableVehicleService.countPersonalCars(player.UserId)
	if owned >= GameplayModeConfig.MAX_PERSONAL_CARS then
		return {
			ok = false,
			message = "Personal car limit reached (" .. tostring(GameplayModeConfig.MAX_PERSONAL_CARS) .. ")",
		}
	end
	local cost = GameplayModeConfig.CAR_PURCHASE_COST
	local EconomyService = require(script.Parent.EconomyService)
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = string.format("Need $%d in city treasury", cost) }
	end
	if not EconomyService.trySpend(cost, "vehicle_purchase") then
		return { ok = false, message = "Purchase failed" }
	end

	local g = GameplayModeConfig.GARAGE_CELL
	local id = "pcar_" .. tostring(player.UserId) .. "_" .. tostring(nextId)
	nextId += 1
	local colors = GameplayModeConfig.CAR.colors
	local color = colors[(owned % #colors) + 1]
	local pos = cellWorld(g.x + owned, g.z - 1, 1)
	local model = buildCar(id, pos, color)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("CityFleet", false)
	vehicles[id] = model
	if not personalCars[player.UserId] then
		personalCars[player.UserId] = {}
	end
	table.insert(personalCars[player.UserId], id)
	return {
		ok = true,
		message = string.format("Purchased car for $%d", cost),
		vehicleId = id,
		cost = cost,
	} :: any
end

function PlayableVehicleService.recoverVehicle(player: Player, vehicleId: string?): Types.ActionResult
	local id = vehicleId
	if not id then
		-- Prefer personal, else nearest city car spawn
		local list = personalCars[player.UserId]
		if list and #list > 0 then
			id = list[1]
		else
			for vid, model in vehicles do
				if model:GetAttribute("VehicleKind") == "Car" and model:GetAttribute("CityFleet") == true then
					id = vid
					break
				end
			end
		end
	end
	if not id or not vehicles[id] then
		return { ok = false, message = "No vehicle to recover" }
	end
	if vehicleDriver[id] then
		return { ok = false, message = "Vehicle is in use" }
	end
	local cost = GameplayModeConfig.CAR_RECOVER_COST
	local EconomyService = require(script.Parent.EconomyService)
	if cost > 0 then
		if not EconomyService.canAfford(cost) then
			return { ok = false, message = string.format("Recovery costs $%d", cost) }
		end
		if not EconomyService.trySpend(cost, "vehicle_recover") then
			return { ok = false, message = "Recovery payment failed" }
		end
	end
	local model = vehicles[id]
	local cf = spawnCFrames[id]
	if model.PrimaryPart and cf then
		model:PivotTo(cf + Vector3.new(0, 2, 0))
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
	return { ok = true, message = string.format("Vehicle recovered ($%d)", cost), vehicleId = id, cost = cost } :: any
end

function PlayableVehicleService.getGarageInfo(player: Player): {
	personalCars: number,
	maxPersonal: number,
	purchaseCost: number,
	recoverCost: number,
	money: number,
}
	local EconomyService = require(script.Parent.EconomyService)
	return {
		personalCars = PlayableVehicleService.countPersonalCars(player.UserId),
		maxPersonal = GameplayModeConfig.MAX_PERSONAL_CARS,
		purchaseCost = GameplayModeConfig.CAR_PURCHASE_COST,
		recoverCost = GameplayModeConfig.CAR_RECOVER_COST,
		money = EconomyService.getMoney(),
	}
end

local function getSeat(model: Model): (VehicleSeat | Seat)?
	local vs = model:FindFirstChild("DriveSeat")
	if vs and vs:IsA("VehicleSeat") then
		return vs
	end
	local ps = model:FindFirstChild("PilotSeat")
	if ps and ps:IsA("Seat") then
		return ps
	end
	return nil
end

function PlayableVehicleService.enterVehicle(player: Player, vehicleId: string): Types.ActionResult
	local model = vehicles[vehicleId]
	if not model or not model.Parent then
		return { ok = false, message = "Vehicle not found" }
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") or not model.PrimaryPart then
		return { ok = false, message = "Move closer to the vehicle first" }
	end
	if (root.Position - model.PrimaryPart.Position).Magnitude > GameplayModeConfig.INTERACTION_DISTANCE + 6 then
		return { ok = false, message = "Move closer to the vehicle first" }
	end
	if vehicleDriver[vehicleId] and vehicleDriver[vehicleId] ~= player.UserId then
		return { ok = false, message = "Vehicle occupied" }
	end
	if occupants[player.UserId] then
		return { ok = false, message = "Already in a vehicle" }
	end
	if not character then
		return { ok = false, message = "No character" }
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp or not hrp:IsA("BasePart") then
		return { ok = false, message = "Invalid character" }
	end
	local seat = getSeat(model)
	if not seat then
		return { ok = false, message = "No seat" }
	end
	if
		humanoid.Health <= 0
		or (humanoid.SeatPart and humanoid.SeatPart ~= seat)
		or (seat.Occupant and seat.Occupant ~= humanoid)
	then
		return { ok = false, message = "The seat is unavailable" }
	end

	local kind = model:GetAttribute("VehicleKind") :: string
	vehicleDriver[vehicleId] = player.UserId
	occupants[player.UserId] = { userId = player.UserId, kind = kind, vehicleId = vehicleId }

	-- Unanchor car for physics
	if kind == "Car" then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
			end
		end
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
	end

	if seat.Occupant ~= humanoid then
		seat:Sit(humanoid)
	end

	return { ok = true, message = "Entered " .. kind, vehicleId = vehicleId, kind = kind } :: any
end

function PlayableVehicleService.exitVehicle(player: Player): Types.ActionResult
	local occ = occupants[player.UserId]
	if not occ then
		return { ok = false, message = "Not in a vehicle" }
	end
	local model = vehicles[occ.vehicleId]
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.Sit = false
	end
	if character then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and model and model.PrimaryPart then
			local right = model.PrimaryPart.CFrame.RightVector
			local candidate = model.PrimaryPart.Position + right * GameplayModeConfig.SAFE_EXIT_OFFSET
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { model, character }
			local origin = Vector3.new(candidate.X, math.max(candidate.Y + 60, Config.MAP_HEIGHT + 120), candidate.Z)
			local hit = Workspace:Raycast(origin, Vector3.new(0, -320, 0), params)
			local groundY = if hit then hit.Position.Y else Config.MAP_HEIGHT
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(candidate.X, groundY + 3.5, candidate.Z)
		end
	end

	if model and occ.kind == "Car" and model.PrimaryPart then
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
	end

	vehicleDriver[occ.vehicleId] = nil
	occupants[player.UserId] = nil
	aircraftInput[player.UserId] = nil
	return { ok = true, message = "Exited vehicle" }
end

function PlayableVehicleService.setAircraftInput(
	player: Player,
	throttle: number,
	pitch: number,
	yaw: number,
	roll: number,
	ascend: number
)
	local occ = occupants[player.UserId]
	if not occ or (occ.kind ~= "Heli" and occ.kind ~= "Plane") then
		return
	end
	aircraftInput[player.UserId] = {
		throttle = math.clamp(throttle, -1, 1),
		pitch = math.clamp(pitch, -1, 1),
		yaw = math.clamp(yaw, -1, 1),
		roll = math.clamp(roll, -1, 1),
		ascend = math.clamp(ascend, -1, 1),
	}
end

function PlayableVehicleService.getOccupancy(player: Player): Occupancy?
	return occupants[player.UserId]
end

function PlayableVehicleService.findNearestVehicle(worldPos: Vector3, maxDist: number): string?
	local bestId: string? = nil
	local bestD = maxDist
	for id, model in vehicles do
		if model.PrimaryPart and not vehicleDriver[id] then
			local d = (model.PrimaryPart.Position - worldPos).Magnitude
			if d < bestD then
				bestD = d
				bestId = id
			end
		end
	end
	return bestId
end

function PlayableVehicleService.getNearestVehicleInfo(player: Player, target: any): Types.ActionResult
	if target ~= nil and target ~= "Any" and target ~= "Drive" and target ~= "Fly" then
		return { ok = false, message = "Choose a vehicle mode first" }
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end
	local bestId: string? = nil
	local bestKind: string? = nil
	local bestDistance = GameplayModeConfig.INTERACTION_DISTANCE + 6
	for id, model in vehicles do
		local kind = model:GetAttribute("VehicleKind")
		local kindMatches = target == nil
			or target == "Any"
			or target == "Drive" and kind == "Car"
			or target == "Fly" and (kind == "Heli" or kind == "Plane")
		local seat = if kindMatches then getSeat(model) else nil
		if seat and not seat.Occupant and model.Parent and model.PrimaryPart and not vehicleDriver[id] then
			local distance = (model.PrimaryPart.Position - root.Position).Magnitude
			if distance <= bestDistance then
				bestDistance = distance
				bestId = id
				bestKind = kind
			end
		end
	end
	if not bestId then
		return { ok = false, message = "No available vehicle nearby" }
	end
	return { ok = true, vehicleId = bestId, kind = bestKind } :: any
end

function PlayableVehicleService.releasePlayer(player: Player)
	if occupants[player.UserId] then
		PlayableVehicleService.exitVehicle(player)
	end
end

function PlayableVehicleService.init()
	ensureFolders()
	PlayableVehicleService.spawnFleet()

	if aircraftConn then
		aircraftConn:Disconnect()
	end
	aircraftConn = RunService.Heartbeat:Connect(function(dt)
		-- Physics propulsion and steering for playable cars
		for id, model in vehicles do
			if model:GetAttribute("VehicleKind") ~= "Car" then
				continue
			end
			local body = model.PrimaryPart
			if not body or not model.Parent then
				continue
			end
			local seat = model:FindFirstChild("DriveSeat")
			local driveVel = body:FindFirstChild("DriveVelocity")
			local steerVel = body:FindFirstChild("SteerVelocity")
			if
				not (seat and seat:IsA("VehicleSeat"))
				or not (driveVel and driveVel:IsA("LinearVelocity"))
				or not (steerVel and steerVel:IsA("AngularVelocity"))
			then
				continue
			end

			if seat.Occupant then
				local target = seat.ThrottleFloat * GameplayModeConfig.CAR.maxSpeed
				local cur = carSpeed[id] or 0
				local rate = if math.abs(target) > math.abs(cur) then 80 else 110
				if cur < target then
					cur = math.min(target, cur + rate * dt)
				elseif cur > target then
					cur = math.max(target, cur - rate * dt)
				end
				carSpeed[id] = cur

				local look = body.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				local flatForward = if flat.Magnitude >= 1e-4 then flat.Unit else Vector3.new(0, 0, -1)
				driveVel.PlaneVelocity = Vector2.new(flatForward.X * cur, flatForward.Z * cur)

				local steerSign = if cur >= -0.5 then 1 else -1
				local turnScale = math.clamp(math.abs(cur) / 10, 0.35, 1)
				steerVel.AngularVelocity =
					Vector3.new(0, -seat.SteerFloat * GameplayModeConfig.CAR.turnSpeed * steerSign * turnScale, 0)
			else
				local driverId = vehicleDriver[id]
				if driverId then
					occupants[driverId] = nil
					vehicleDriver[id] = nil
				end
				carSpeed[id] = 0
				driveVel.PlaneVelocity = Vector2.zero
				steerVel.AngularVelocity = Vector3.zero
			end
		end

		for userId, occ in occupants do
			if occ.kind ~= "Heli" and occ.kind ~= "Plane" then
				continue
			end
			local model = vehicles[occ.vehicleId]
			if not model or not model.PrimaryPart then
				continue
			end
			local player = Players:GetPlayerByUserId(userId)
			local character = if player then player.Character else nil
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local seat = getSeat(model)
			if not humanoid or humanoid.Health <= 0 or not seat or seat.Occupant ~= humanoid then
				vehicleDriver[occ.vehicleId] = nil
				occupants[userId] = nil
				aircraftInput[userId] = nil
				continue
			end
			local inp = aircraftInput[userId]
			if not inp then
				continue
			end
			local body = model.PrimaryPart
			local cf = body.CFrame
			if occ.kind == "Heli" then
				local cfg = GameplayModeConfig.HELI
				local newYaw = (heliYaw[occ.vehicleId] or 0) - inp.yaw * cfg.yawSpeed * dt
				heliYaw[occ.vehicleId] = newYaw
				local yawCf = CFrame.Angles(0, newYaw, 0)
				local moveVec = yawCf.LookVector * inp.throttle * cfg.maxSpeed * dt
					+ Vector3.new(0, inp.ascend * cfg.ascendSpeed * dt, 0)
				local newPos = body.Position + moveVec
				newPos = Vector3.new(newPos.X, math.clamp(newPos.Y, cfg.minAltitude, cfg.maxAltitude), newPos.Z)
				local newCf = CFrame.new(newPos) * yawCf * CFrame.Angles(-inp.throttle * 0.16, 0, -inp.yaw * 0.14)
				model:PivotTo(newCf)
				local rotor = model:FindFirstChild("Rotor")
				if rotor and rotor:IsA("BasePart") then
					rotor.CFrame = body.CFrame * CFrame.new(0, 2.2, 0) * CFrame.Angles(0, os.clock() * 20, 0)
				end
			else
				local cfg = GameplayModeConfig.PLANE
				local speed = math.max(0, inp.throttle) * cfg.maxSpeed
				local pitchA = -inp.pitch * cfg.pitchSpeed * dt
				local yawA = -inp.yaw * cfg.yawSpeed * dt
				local rollA = inp.roll * cfg.rollSpeed * dt
				local orient = (cf - cf.Position) * CFrame.Angles(pitchA, yawA, rollA)
				local newPos = body.Position + orient.LookVector * speed * dt
				newPos = Vector3.new(newPos.X, math.clamp(newPos.Y, cfg.minAltitude, cfg.maxAltitude), newPos.Z)
				model:PivotTo(CFrame.new(newPos) * orient)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		PlayableVehicleService.releasePlayer(player)
	end)

	print("[PlayableVehicleService] Ready")
end

return PlayableVehicleService
