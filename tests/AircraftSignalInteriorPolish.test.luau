local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

rb.implementProperty("Model", "Destroying", function()
	return { Connect = function() end }
end)
rb.implementMethod("Seat", "Sit", function() end)
local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

local function makeMockInstance(className)
	local children = {}
	local attrs = {}
	local inst
	inst = {
		ClassName = className,
		Name = className,
		CFrame = rb.CFrame.new(0, 0, 0),
		Position = rb.Vector3.new(0, 0, 0),
		Size = rb.Vector3.new(1, 1, 1),
		Health = 100,
		Occupant = nil,
		PrimaryPart = nil,
		SeatPart = nil,
		Parent = nil,
		IsA = function(_, cls)
			if cls == className then
				return true
			end
			if cls == "BasePart" then
				return className == "Part"
					or className == "WedgePart"
					or className == "Seat"
					or className == "VehicleSeat"
			end
			return false
		end,
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
		FindFirstChild = function(_, name)
			for _, ch in children do
				if ch.Name == name then
					return ch
				end
			end
			return nil
		end,
		FindFirstChildOfClass = function(_, cls)
			for _, ch in children do
				if ch:IsA(cls) then
					return ch
				end
			end
			return nil
		end,
		GetChildren = function()
			return table.clone(children)
		end,
		GetDescendants = function()
			local out = {}
			local function walk(list)
				for _, ch in list do
					table.insert(out, ch)
					walk(ch:GetChildren())
				end
			end
			walk(children)
			return out
		end,
		ClearAllChildren = function()
			for i = #children, 1, -1 do
				children[i].Parent = nil
				children[i] = nil
			end
		end,
		Sit = function(self, hum)
			self.Occupant = hum
		end,
		PivotTo = function(self, newCf)
			local primary = self.PrimaryPart
			if not primary then
				return
			end
			local inv = primary.CFrame:Inverse()
			for _, d in self:GetDescendants() do
				if d:IsA("BasePart") then
					d.CFrame = newCf * (inv * d.CFrame)
					d.Position = d.CFrame.Position
				end
			end
		end,
		Destroy = function() end,
	}
	return setmetatable(inst, {
		__newindex = function(t, k, v)
			if k == "Parent" then
				local old = rawget(t, "_parentList")
				if old then
					local idx = table.find(old, t)
					if idx then
						table.remove(old, idx)
					end
				end
				rawset(t, "Parent", v)
				local targetChildren = if v and v._children then v._children else nil
				rawset(t, "_parentList", targetChildren)
				if targetChildren then
					table.insert(targetChildren, t)
				end
			elseif k == "CFrame" then
				rawset(t, "CFrame", v)
				rawset(t, "Position", v.Position)
			else
				rawset(t, k, v)
			end
		end,
		__index = function(t, k)
			if k == "_children" then
				return children
			end
			return rawget(t, k)
		end,
	})
end

local Scale = require("../src/shared/PlayerScaleRules")
local shared = {
	PlayerScaleRules = Scale,
	ReleaseConfig = { ENABLE_STREETS_PILOT = true, ENABLE_TRAINS = true },
}

local city = rb.Instance.new("Folder")
local clock = 1.0
local heartbeatCallbacks = {}
local playersById = {}

local function makePilotPlayer(userId, seat)
	local char = rb.Instance.new("Model")
	local hrp = rb.Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.CFrame = seat.CFrame
	hrp.Parent = char
	local hum = rb.Instance.new("Humanoid")
	hum.Health = 100
	hum.Parent = char
	local p = {
		UserId = userId,
		Character = char,
	}
	playersById[userId] = p
	return p
end

local services = {
	GridService = {
		hasRoad = function(x, z)
			return x == 10 and z == 11
		end,
		hasZone = function()
			return false
		end,
		hasBuilding = function()
			return false
		end,
		get = function(x, z)
			return { hasRoad = (x == 10 and z == 11) }
		end,
	},
	RoadService = {
		getRoadType = function()
			return "Street"
		end,
	},
	RoadNetworkService = {
		isIntersection = function()
			return true
		end,
		getDegree = function()
			return 4
		end,
	},
	MapService = {
		getCityFolder = function()
			return city
		end,
	},
	TerrainService = {
		getWorldY = function()
			return shared.Config.MAP_HEIGHT
		end,
	},
	EconomyService = {
		canAfford = function()
			return true
		end,
		trySpend = function()
			return true
		end,
		getMoney = function()
			return 100_000
		end,
	},
}

local function load(path, siblings)
	local env = table.clone(rb)
	env.require = assert
	env.workspace = city
	env.script = { Parent = siblings }
	env.os = {
		clock = function()
			return clock
		end,
	}
	env.game = {
		GetService = function(_, name)
			if name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
					Heartbeat = {
						Connect = function(_, fn)
							table.insert(heartbeatCallbacks, fn)
							return { Disconnect = function() end }
						end,
					},
				}
			elseif name == "Players" then
				return {
					GetPlayerByUserId = function(_, uid)
						return playersById[uid]
					end,
					PlayerRemoving = {
						Connect = function()
							return {}
						end,
					},
				}
			elseif name == "Workspace" then
				return city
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

for _, mod in
	{
		"Types",
		"Config",
		"GridUtil",
		"RoadCatalog",
		"StreetPlanningRules",
		"GameplayModeConfig",
		"VehicleKinematicsRules",
		"InteriorRules",
		"Log",
	}
do
	shared[mod] = load("shared/" .. mod, shared)
end

local PlayableVehicleService = load("server/Services/PlayableVehicleService", services)
local TrafficControlService = load("server/Services/TrafficControlService", services)
local InteriorRoom = load("server/Services/InteriorRoom", services)

-- 1. Playable Helicopter & Airplane upgrades + flight loop animation
do
	PlayableVehicleService.init()
	local playable = city:FindFirstChild(shared.GameplayModeConfig.FOLDER_PLAYABLE)
	local heli = playable and playable:FindFirstChild("Heli_heli1")
	local plane = playable and playable:FindFirstChild("Plane_plane1")
	check(heli ~= nil and heli:IsA("Model"), "Heli_heli1 spawned")
	check(plane ~= nil and plane:IsA("Model"), "Plane_plane1 spawned")
	check(#heli:GetChildren() >= 18, "Helicopter upgraded with detailed multi-part geometry")
	check(#plane:GetChildren() >= 20, "Airplane upgraded with detailed multi-part geometry")
	check(
		heli.PrimaryPart ~= nil
			and heli.PrimaryPart.Name == "Chassis"
			and heli:FindFirstChild("PilotSeat") ~= nil
			and heli:FindFirstChild("CanopyWindshield") ~= nil
			and heli:FindFirstChild("TailBoom") ~= nil
			and heli:FindFirstChild("TailRotor") ~= nil
			and heli:FindFirstChild("LandingSkidL") ~= nil
			and heli:FindFirstChild("LandingSkidR") ~= nil
			and heli:FindFirstChild("Rotor") ~= nil
			and heli:FindFirstChild("RotorCross") ~= nil,
		"Helicopter builds cockpit, tail boom, tail rotor, landing skids, and twin rotors"
	)
	check(
		plane.PrimaryPart ~= nil
			and plane.PrimaryPart.Name == "Chassis"
			and plane:FindFirstChild("PilotSeat") ~= nil
			and plane:FindFirstChild("NoseCone") ~= nil
			and plane:FindFirstChild("CockpitWindshield") ~= nil
			and plane:FindFirstChild("Wing") ~= nil
			and plane:FindFirstChild("TailFinSweep") ~= nil
			and plane:FindFirstChild("Tailplane") ~= nil
			and plane:FindFirstChild("Propeller") ~= nil
			and plane:FindFirstChild("EnginePodL") ~= nil
			and plane:FindFirstChild("EnginePodR") ~= nil
			and plane:FindFirstChild("MainWheelL") ~= nil
			and plane:FindFirstChild("MainWheelR") ~= nil,
		"Airplane builds nose cowl, propeller, cockpit, wing, engines, tail, and wheels"
	)

	local car1 = playable and playable:FindFirstChild("Car_car1")
	check(
		car1 ~= nil
			and car1:FindFirstChild("SteeringWheel") ~= nil
			and car1:FindFirstChild("Dashboard") ~= nil
			and car1:FindFirstChild("ReverseL") ~= nil
			and car1:FindFirstChild("TurnL") ~= nil
			and car1:FindFirstChild("WheelCollider") ~= nil,
		"Playable cars build steering wheel, dashboard, reverse/turn lights, and wheel colliders"
	)

	-- Verify enterVehicle succeeds cleanly against real @lune/roblox instances
	local heliPilot = makePilotPlayer(101, heli:FindFirstChild("PilotSeat"))
	local planePilot = makePilotPlayer(102, plane:FindFirstChild("PilotSeat"))
	check(PlayableVehicleService.enterVehicle(heliPilot, "heli1").ok == true, "Heli pilot entered cleanly")
	check(PlayableVehicleService.enterVehicle(planePilot, "plane1").ok == true, "Plane pilot entered cleanly")
end

-- 1b. Flight Heartbeat simulation with full writable Seat.Occupant & PivotTo DOM
do
	local mockCity = makeMockInstance("Folder")
	local mockPlayers = {}
	local mockHeartbeats = {}
	local mockServices = table.clone(services)
	mockServices.MapService = {
		getCityFolder = function()
			return mockCity
		end,
	}
	local env = table.clone(rb)
	env.require = assert
	env.workspace = mockCity
	env.script = { Parent = mockServices }
	env.os = {
		clock = function()
			return clock
		end,
	}
	env.Instance = { new = makeMockInstance }
	env.game = {
		GetService = function(_, name)
			if name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
					Heartbeat = {
						Connect = function(_, fn)
							table.insert(mockHeartbeats, fn)
							return { Disconnect = function() end }
						end,
					},
				}
			elseif name == "Players" then
				return {
					GetPlayerByUserId = function(_, uid)
						return mockPlayers[uid]
					end,
					PlayerRemoving = {
						Connect = function()
							return {}
						end,
					},
				}
			elseif name == "Workspace" then
				return mockCity
			end
			return { Shared = shared }
		end,
	}
	local mockVehicleService = luau.load(fs.readFile("src/server/Services/PlayableVehicleService.luau"), {
		environment = env,
		injectGlobals = true,
		debugName = "PlayableVehicleServiceMock",
	})()
	mockVehicleService.init()
	local playable = mockCity:FindFirstChild(shared.GameplayModeConfig.FOLDER_PLAYABLE)
	local heli = playable:FindFirstChild("Heli_heli1")
	local plane = playable:FindFirstChild("Plane_plane1")

	local function makeMockPilot(uid, seat)
		local char = makeMockInstance("Model")
		local hrp = makeMockInstance("Part")
		hrp.Name = "HumanoidRootPart"
		hrp.CFrame = seat.CFrame
		hrp.Parent = char
		local hum = makeMockInstance("Humanoid")
		hum.Health = 100
		hum.Parent = char
		local p = { UserId = uid, Character = char }
		mockPlayers[uid] = p
		return p
	end

	local heliPilot = makeMockPilot(201, heli:FindFirstChild("PilotSeat"))
	local planePilot = makeMockPilot(202, plane:FindFirstChild("PilotSeat"))
	check(mockVehicleService.enterVehicle(heliPilot, "heli1").ok == true, "Mock heli pilot entered")
	check(mockVehicleService.enterVehicle(planePilot, "plane1").ok == true, "Mock plane pilot entered")

	local car1 = playable:FindFirstChild("Car_car1")
	local driveSeat = car1 and car1:FindFirstChild("DriveSeat")
	local carChar = makeMockInstance("Model")
	local carHrp = makeMockInstance("Part")
	carHrp.Name = "HumanoidRootPart"
	carHrp.CFrame = driveSeat.CFrame
	carHrp.Parent = carChar
	local carHum = makeMockInstance("Humanoid")
	carHum.Health = 100
	carHum.Jump = false
	carHum.Parent = carChar
	local carPilot = { UserId = 203, Character = carChar }
	mockPlayers[203] = carPilot
	check(mockVehicleService.enterVehicle(carPilot, "car1").ok == true, "Mock car driver entered")
	driveSeat.ThrottleFloat = 1
	driveSeat.SteerFloat = 1

	local initialHeliPos = heli.PrimaryPart.CFrame.Position
	local initialPlanePos = plane.PrimaryPart.CFrame.Position
	local initialRotorCf = heli:FindFirstChild("Rotor").CFrame
	local initialTailRotorCf = heli:FindFirstChild("TailRotor").CFrame
	local initialPropCf = plane:FindFirstChild("Propeller").CFrame
	local steerWeld = car1:FindFirstChild("SteeringWheel"):FindFirstChild("SteerWeld")
	local initialSteerC0 = steerWeld.C0

	mockVehicleService.setAircraftInput(heliPilot, 1, 0, 0.2, 0, 1)
	mockVehicleService.setAircraftInput(planePilot, 1, 0.2, 0, 0, 0)
	for _ = 1, 4 do
		clock += 0.25
		for _, cb in mockHeartbeats do
			cb(0.25)
		end
	end

	check(
		(heli.PrimaryPart.CFrame.Position - initialHeliPos).Magnitude > 1.0,
		"Helicopter moves smoothly on flight input"
	)
	check(
		(plane.PrimaryPart.CFrame.Position - initialPlanePos).Magnitude > 1.0,
		"Airplane moves smoothly on flight input"
	)
	check(heli:FindFirstChild("Rotor").CFrame ~= initialRotorCf, "Helicopter main rotor spins in flight")
	check(heli:FindFirstChild("TailRotor").CFrame ~= initialTailRotorCf, "Helicopter tail rotor spins in flight")
	check(plane:FindFirstChild("Propeller").CFrame ~= initialPropCf, "Airplane propeller spins in flight")
	check(steerWeld.C0 ~= initialSteerC0, "Car interior steering wheel rotates with input")
	check(
		(car1:GetAttribute("SpeedKmh") or 0) > 0 and type(car1:GetAttribute("Gear")) == "string",
		"Car updates live SpeedKmh and Gear attributes"
	)
	check(
		(heli:GetAttribute("SpeedKmh") or 0) > 0 and type(heli:GetAttribute("AircraftReadout")) == "string",
		"Heli updates SpeedKmh and AircraftReadout attributes"
	)
	check(
		(plane:GetAttribute("SpeedKmh") or 0) > 0 and type(plane:GetAttribute("AircraftReadout")) == "string",
		"Plane updates SpeedKmh and AircraftReadout attributes"
	)
	check(
		(heli:FindFirstChild("TailBoom").CFrame.Position - heli.PrimaryPart.CFrame.Position).Magnitude < 12,
		"Helicopter parts stay attached via PivotTo in flight"
	)
	check(
		(plane:FindFirstChild("TailFinSweep").CFrame.Position - plane.PrimaryPart.CFrame.Position).Magnitude < 14,
		"Airplane parts stay attached via PivotTo in flight"
	)
end

-- 2. Grounded TrafficLight & StopSign models + phase cycle
do
	TrafficControlService.init()
	local controlsFolder = city:FindFirstChild("TrafficControls")
	local stopRes = TrafficControlService.place(nil, "StopSign", 10, 11)
	check(stopRes.ok == true, "StopSign places cleanly")
	local stopModel = controlsFolder:FindFirstChild("StopSign_10_11")
	check(stopModel ~= nil, "StopSign model created")
	local stopPlinth = stopModel:FindFirstChild("SignalPlinth")
	local stopPole = stopModel:FindFirstChild("Pole")
	local stopHead = stopModel:FindFirstChild("Signal")
	check(
		stopPlinth ~= nil
			and math.abs((stopPlinth.CFrame.Position.Y - stopPlinth.Size.Y * 0.5) - shared.Config.MAP_HEIGHT)
				<= 0.05,
		"StopSign plinth sits flush on MAP_HEIGHT"
	)
	check(
		stopPole ~= nil
			and math.abs((stopPole.CFrame.Position.Y - stopPole.Size.Y * 0.5) - shared.Config.MAP_HEIGHT) <= 0.05,
		"StopSign pole is grounded on MAP_HEIGHT"
	)
	local frontGui = stopHead and stopHead:FindFirstChild("StopFrontGui")
	local stopLabel = frontGui and frontGui:FindFirstChild("StopLabel")
	check(stopLabel ~= nil and stopLabel.Text == "STOP", "StopSign renders STOP SurfaceGui label")

	local lightRes = TrafficControlService.place(nil, "TrafficLight", 10, 11)
	check(lightRes.ok == true, "TrafficLight upgrades StopSign cleanly")
	local lightModel = controlsFolder:FindFirstChild("TrafficLight_10_11")
	check(lightModel ~= nil, "TrafficLight model created")
	local plinth = lightModel:FindFirstChild("SignalPlinth")
	local pole = lightModel:FindFirstChild("Pole")
	local ns = lightModel:FindFirstChild("NorthSouth")
	local ew = lightModel:FindFirstChild("EastWest")
	check(
		plinth ~= nil and math.abs((plinth.CFrame.Position.Y - plinth.Size.Y * 0.5) - shared.Config.MAP_HEIGHT) <= 0.05,
		"TrafficLight plinth grounded on MAP_HEIGHT"
	)
	check(
		pole ~= nil and math.abs((pole.CFrame.Position.Y - pole.Size.Y * 0.5) - shared.Config.MAP_HEIGHT) <= 0.05,
		"TrafficLight pole grounded on MAP_HEIGHT"
	)
	check(
		lightModel:FindFirstChild("MastArm") ~= nil
			and lightModel:FindFirstChild("MastArmEW") ~= nil
			and lightModel:FindFirstChild("SignalHousingNS") ~= nil
			and ns ~= nil
			and ew ~= nil,
		"TrafficLight builds cantilevered mast arms, hoods, and NS/EW signals"
	)
	local startNsColor = ns.Color
	for _, cb in heartbeatCallbacks do
		cb(shared.RoadCatalog.LIGHT_CYCLE_SECONDS + 0.1)
	end
	check(ns.Color ~= startNsColor, "TrafficLight signal head changes color with cycle")

	shared.ReleaseConfig.ENABLE_STREETS_PILOT = false
	TrafficControlService.restore({ { x = 10, z = 11, kind = "TrafficLight" } })
	local legacyModel = controlsFolder:FindFirstChild("TrafficLight_10_11")
	check(legacyModel ~= nil, "Legacy TrafficLight visual created when streets pilot is off")
	local legacyPlinth = legacyModel and legacyModel:FindFirstChild("SignalPlinth")
	local legacyPole = legacyModel and legacyModel:FindFirstChild("Pole")
	local legacySig = legacyModel and legacyModel:FindFirstChild("Signal")
	check(
		legacyPlinth ~= nil
			and math.abs((legacyPlinth.CFrame.Position.Y - legacyPlinth.Size.Y * 0.5) - shared.Config.MAP_HEIGHT) <= 0.05
			and legacyPole ~= nil
			and math.abs((legacyPole.CFrame.Position.Y - legacyPole.Size.Y * 0.5) - shared.Config.MAP_HEIGHT) <= 0.05
			and legacyModel:FindFirstChild("MastArm") ~= nil
			and legacySig ~= nil,
		"Legacy TrafficLight grounds plinth/pole with MastArm and Signal head"
	)
	shared.ReleaseConfig.ENABLE_STREETS_PILOT = true
end

-- 3. Upgraded InteriorRoom trim & room-specific props across all 10 room kinds
do
	local span = Scale.MIN_BUILDING_SPAN
	local expectedProps = {
		Shop = "CashRegister",
		Office = "DeskMonitor",
		Healthcare = "ExamPillow",
		Education = "Chalkboard",
		Fire = "DispatchMonitor",
		Police = "DispatchMonitor",
		Waste = "DispatchMonitor",
		Atrium = "DispatchMonitor",
		Home = "SinkBasin",
		Apartments = "NoticeBoard",
	}
	for kind, propName in expectedProps do
		local model = rb.Instance.new("Model")
		local isHome = kind == "Home"
		local layout = Scale.roomLayout(
			span,
			span,
			8.5,
			if isHome then Scale.DOOR_WIDTH else Scale.PUBLIC_DOOR_WIDTH,
			if isHome then Scale.DOOR_HEIGHT else Scale.PUBLIC_DOOR_HEIGHT,
			isHome or kind == "Apartments"
		)
		InteriorRoom.build(model, rb.Vector3.zero, kind, kind, 2, false, layout)
		for _, baseName in { "BaseboardBack", "LightFixture", "WallArtFrame", "PlantPot", propName } do
			local p = model:FindFirstChild(baseName)
			check(p ~= nil and p:IsA("BasePart"), kind .. " room builds " .. baseName)
			check(p.CanCollide == false, kind .. " room " .. baseName .. " keeps CanCollide false for clear spawns")
		end
		if isHome or kind == "Apartments" then
			local pillow = model:FindFirstChild("ThrowPillowL")
			check(pillow ~= nil and pillow.CanCollide == false, kind .. " builds non-colliding ThrowPillowL")
		end
		model:Destroy()
	end
end

print(string.format("AircraftSignalInteriorPolish: %d aircraft/signal/interior checks passed.", passed))
