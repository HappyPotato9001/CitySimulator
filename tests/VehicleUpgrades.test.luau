-- Unit tests for VehicleKinematicsRules and upgraded VehicleVisualKit
-- (including FireTruck, Police, Ambulance, Truck, Bus, Van, Car, Compact).

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Kin = luau.load(fs.readFile("src/shared/VehicleKinematicsRules.luau"), {
	debugName = "VehicleKinematicsRules",
})()
local Scale = require("../src/shared/PlayerScaleRules")
local shared = {
	PlayerScaleRules = Scale,
}

local function loadModule(path: string, parent: any)
	local env = table.clone(roblox)
	env.game = {
		GetService = function(_, name)
			assert(name == "ReplicatedStorage", "Expected ReplicatedStorage service")
			return { Shared = shared }
		end,
	}
	env.script = { Parent = parent }
	env.require = assert
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = env,
		injectGlobals = true,
		debugName = path,
	})()
end

shared.TrafficConfig = loadModule("shared/TrafficConfig", shared)
local kit = loadModule("server/Services/VehicleVisualKit", {})

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- 1. Smooth acceleration, braking, stopping distance, and playable car handling
local spd0, brake0, acc0 = Kin.stepSpeed(0, 28, 0.25, "FireTruck")
local profFire = Kin.profileFor("FireTruck")
check(
	"FireTruck accelerates gradually via profile rate",
	math.abs(spd0 - profFire.accel * 0.25) < 1e-4 and not brake0 and acc0 > 0
)

local spdSlow, brakeSlow, accSlow = Kin.stepSpeed(28, 0, 0.25, "FireTruck")
check(
	"FireTruck decelerates smoothly and asserts braking light state",
	spdSlow < 28 and spdSlow > 0 and brakeSlow and accSlow < 0
)

local targetClose = Kin.computeStoppingTarget(28, 2.0, profFire.brake)
local targetAtLine = Kin.computeStoppingTarget(28, 0.05, profFire.brake)
check(
	"computeStoppingTarget tapers speed smoothly toward zero near stop line",
	targetClose < 28 and targetClose > 0 and targetAtLine == 0
)

local steerTurn, pitchAccel, rollTurn = Kin.computeMotionDynamics(0, 0.25, 0.1, 20, 18, "Car")
local steerStr, pitchBrake, rollStr = Kin.computeMotionDynamics(0, 0, 0.1, 20, -24, "Car")
check(
	"computeMotionDynamics produces front-wheel steering & body roll on turns and zero on straights",
	math.abs(steerTurn) > 0.1 and math.abs(rollTurn) > 0 and steerStr == 0 and rollStr == 0
)
check("computeMotionDynamics tilts pitch opposite between acceleration and braking", pitchAccel > 0 and pitchBrake < 0)

local _, yawStopped, _, brakeStopped = Kin.playableCarStep(0, 0, 1, 65, 2.4, 0.1)
local spdCoast, yawMove, frontSteerMove, _ = Kin.playableCarStep(25, 0, 1, 65, 2.4, 0.5)
local spdOppose, _, _, brakeReverse = Kin.playableCarStep(25, -1, 0, 65, 2.4, 0.1)
check(
	"playableCarStep prevents zero-speed tank spin and coasts smoothly when off throttle",
	yawStopped == 0 and brakeStopped and spdCoast < 25 and spdCoast > 10 and yawMove ~= 0 and frontSteerMove < 0
)
check("playableCarStep brakes strongly when opposing motion direction", spdOppose < 25 and brakeReverse)

-- 2. All 9 vehicle categories fit all 5 drivable road classes & turn envelopes cleanly
local driveRoadTypes = { "Local", "Standard", "Avenue", "Arterial", "Highway" }
local categories = { "Compact", "Car", "Van", "Truck", "Bus", "Emergency", "FireTruck", "Police", "Ambulance" }
for _, cat in categories do
	local m = roblox.Instance.new("Model")
	m:SetAttribute("BodyStyle", cat)
	local body = kit.assembleAnchored(m, cat, roblox.Color3.fromRGB(60, 120, 200))
	kit.layoutAnchored(m, roblox.CFrame.new(0, kit.groundClearance(body.Size), 0), false, false, false, 0, 0, 0)

	check(cat .. " fits Standard lane offset <= 10.0", shared.TrafficConfig.LANE_OFFSET + body.Size.X / 2 <= 10.0)
	for _, rType in driveRoadTypes do
		local layout = Scale.roadLayout(rType, 32)
		local fits, innerClear, curbClear = Scale.vehicleFitsLane(body.Size.X, layout)
		assert(fits and innerClear > 0 and curbClear >= 0, cat .. " must fit " .. rType)
	end

	local wheels = 0
	for _, c in m:GetChildren() do
		if c.Name == "Wheel" then
			assert(math.abs(c.CFrame.Y - c.Size.Y / 2) < 1e-5, cat .. " wheel rests on pavement")
			wheels += 1
		end
	end
	if cat == "FireTruck" or cat == "Truck" or cat == "Bus" then
		check(cat .. " has 6 tandem wheels", wheels == 6)
	else
		check(cat .. " has 4 wheels", wheels == 4)
	end
	assert(m:FindFirstChild("WheelArch") ~= nil, cat .. " missing WheelArch fender trim")
	local firstRim = m:FindFirstChild("WheelRim")
	assert(
		firstRim ~= nil and firstRim:FindFirstChild("RimSpokes") ~= nil,
		cat .. " WheelRim missing RimSpokes SurfaceGui"
	)
	for _, c in m:GetChildren() do
		if c.Name == "WheelRim" then
			local spokeGuis = {}
			for _, g in c:GetChildren() do
				if g.Name == "RimSpokes" and g:IsA("SurfaceGui") then
					table.insert(spokeGuis, g)
				end
			end
			assert(#spokeGuis == 1, cat .. " WheelRim should have exactly 1 outward RimSpokes SurfaceGui")
			local expectedFace = if c:GetAttribute("WheelSide") < 0
				then roblox.Enum.NormalId.Left
				else roblox.Enum.NormalId.Right
			assert(spokeGuis[1].Face == expectedFace, cat .. " WheelRim RimSpokes must face outward")
		end
	end
	if cat == "Car" or cat == "Compact" or cat == "Police" or cat == "Emergency" then
		local ws = m:FindFirstChild("WindshieldSlope")
		local rg = m:FindFirstChild("RearGlassSlope")
		assert(ws ~= nil and ws:IsA("WedgePart"), cat .. " missing sloped WindshieldSlope WedgePart")
		assert(rg ~= nil and rg:IsA("WedgePart"), cat .. " missing sloped RearGlassSlope WedgePart")
	end
end

-- 3. Detailed FireTruck, Police, Ambulance, Bus, Truck visual parts + steering & flashing tests
local fire = roblox.Instance.new("Model")
fire:SetAttribute("BodyStyle", "FireTruck")
local fireBody = kit.assembleAnchored(fire, "FireTruck", roblox.Color3.fromRGB(40, 180, 90))
kit.applyPaint(fire, "V99", roblox.Color3.fromRGB(40, 180, 90))
check("FireTruck preserves crimson livery across pool paint refresh", fireBody.Color.R > 0.7 and fireBody.Color.G < 0.2)
check(
	"FireTruck builds aerial ladder rails, rungs, turntable, equipment lockers & gold stripe",
	fire:FindFirstChild("LadderRailL") ~= nil
		and fire:FindFirstChild("LadderRailR") ~= nil
		and fire:FindFirstChild("LadderRung") ~= nil
		and fire:FindFirstChild("LadderTurntable") ~= nil
		and fire:FindFirstChild("LockerDoorL") ~= nil
		and fire:FindFirstChild("FireStripeL") ~= nil
)

-- Verify front-wheel steering angle visually turns front wheels cleanly
local cfBase = roblox.CFrame.new(0, kit.groundClearance(fireBody.Size), 0)
kit.layoutAnchored(fire, cfBase, true, false, false, 0, 0.35, 0.0)
local frontWheel = nil
local tailLight = nil
for _, c in fire:GetChildren() do
	if c.Name == "Wheel" and c:GetAttribute("WheelFront") == true then
		frontWheel = c
	elseif c.Name == "Taillight" then
		tailLight = c
	end
end
assert(frontWheel ~= nil and tailLight ~= nil, "FireTruck front wheel and taillight present")
check(
	"front wheel visibly turns with steerAngle and brake light brightens when waiting",
	math.abs(frontWheel.CFrame.LookVector.X) > 0.25
		and tailLight.Material == roblox.Enum.Material.Neon
		and tailLight.Transparency < 0.1
)

-- Verify emergency beacons alternate FlashA vs FlashB across flash phases
local fA = fire:FindFirstChild("FlashA")
local fB = fire:FindFirstChild("FlashB")
assert(fA ~= nil and fB ~= nil, "FireTruck flash beacons present")
local t0A = fA.Transparency
kit.layoutAnchored(fire, cfBase, false, false, false, 0, 0, 0.22)
local t1A = fA.Transparency
check("emergency lightbar alternates bright/dim phases cleanly", t0A ~= t1A and fA.Transparency ~= fB.Transparency)

local pol = roblox.Instance.new("Model")
pol:SetAttribute("BodyStyle", "Police")
kit.assembleAnchored(pol, "Police", roblox.Color3.new(0, 0, 0))
check(
	"Police includes PushBar & patrol doors",
	pol:FindFirstChild("PushBar") ~= nil and pol:FindFirstChild("PatrolDoorL") ~= nil
)

local amb = roblox.Instance.new("Model")
amb:SetAttribute("BodyStyle", "Ambulance")
kit.assembleAnchored(amb, "Ambulance", roblox.Color3.new(1, 1, 1))
check(
	"Ambulance includes MedBox & medical cross",
	amb:FindFirstChild("MedBox") ~= nil and amb:FindFirstChild("CrossH") ~= nil
)

local bus = roblox.Instance.new("Model")
bus:SetAttribute("BodyStyle", "Bus")
kit.assembleAnchored(bus, "Bus", roblox.Color3.fromRGB(40, 90, 180))
check(
	"Bus includes destination LED sign & rooftop AC",
	bus:FindFirstChild("BusDestSign") ~= nil and bus:FindFirstChild("RoofAC") ~= nil
)

local trk = roblox.Instance.new("Model")
trk:SetAttribute("BodyStyle", "Truck")
kit.assembleAnchored(trk, "Truck", roblox.Color3.fromRGB(180, 140, 60))
check(
	"Truck includes CargoBox & chrome exhausts",
	trk:FindFirstChild("CargoBox") ~= nil and trk:FindFirstChild("ExhaustL") ~= nil
)

-- 4. Realistic car reverse cap, handbrake, steering smoothing, gears, heli momentum & plane takeoff/stall
do
	local revSpd, _, _, revBrake, isRev, revGear = Kin.playableCarStep(-19, -1, 0, 65, 2.4, 0.25, false, 0)
	check(
		"playableCarStep caps reverse speed at 30% of maxSpeed",
		math.abs(revSpd) <= 65 * 0.30 + 1e-4 and isRev and revGear == "R" and not revBrake
	)

	local hbSpd, _, _, hbBrake = Kin.playableCarStep(40, 1, 0, 65, 2.4, 0.25, true, 0)
	check("playableCarStep handbrake brakes strongly despite throttle", hbSpd < 40 - 20 and hbBrake)

	local _, _, smoothSteer = Kin.playableCarStep(30, 1, 1, 65, 2.4, 0.05, false, 0)
	check(
		"playableCarStep interpolates front wheel steering smoothly",
		smoothSteer < 0 and math.abs(smoothSteer) < 0.35
	)

	local _, _, _, _, _, idleGear = Kin.playableCarStep(0, 0, 0, 65, 2.4, 0.1, false, 0)
	local _, _, _, _, _, highGear = Kin.playableCarStep(60, 1, 0, 65, 2.4, 0.1, false, 0)
	check("playableCarStep reports Neutral and D5 gear labels accurately", idleGear == "N" and highGear == "D5")

	local vx, vy, vz, hYaw, hPitch, hRoll, airSpd = Kin.heliStep(0, 0, 0, 0, 1, 0.5, 1, 0.4, 90, 40, 1.8, 0.25)
	check(
		"heliStep builds momentum, yaw, vertical climb, and cyclic tilt",
		airSpd > 10 and hPitch < 0 and hRoll < 0 and vy > 0 and hYaw ~= 0
	)
	local glideX, _, glideZ = Kin.heliStep(vx, vy, vz, hYaw, 0, 0, 0, 0, 90, 40, 1.8, 0.1)
	check(
		"heliStep glides smoothly when throttle released instead of stopping dead",
		math.sqrt(glideX * glideX + glideZ * glideZ) > 5
	)

	local gSpd, gThr, gPitch, _, _, gStall =
		Kin.planeStep(10, 0.5, 0, 0, 0, 1, 1, 0, 0, 2, 2, 140, 35, 0.9, 0.7, 1.1, 0.25)
	check(
		"planeStep prevents nose-up pitch on runway below takeoff speed",
		gPitch == 0 and gSpd > 10 and gThr > 0.5 and not gStall
	)

	local aSpd, _, aPitch, aYaw, aRoll, aStall =
		Kin.planeStep(60, 0.7, 0.1, 0, 0, 0, 1, 0, 1, 40, 2, 140, 35, 0.9, 0.7, 1.1, 0.3)
	check(
		"planeStep pitches up, banks right, and induces coordinated turn when airborne",
		aPitch > 0.1 and aRoll < 0 and aYaw < 0 and not aStall and aSpd > 50
	)

	local _, _, _, _, _, stalling = Kin.planeStep(15, 0.1, 0.2, 0, 0, 0, 0, 0, 0, 50, 2, 140, 35, 0.9, 0.7, 1.1, 0.2)
	check("planeStep triggers stall warning below minTakeoffSpeed in flight", stalling)

	local liftSpd, _, liftPitch, _, _, liftStall =
		Kin.planeStep(22, 0.8, 0, 0, 0, 1, 0, 0, 0, 2, 2, 155, 24, 1.15, 0.9, 1.25, 0.2, 1)
	check(
		"planeStep rotates nose UP on Space climb near/above takeoff speed",
		liftSpd >= 24 and liftPitch > 0 and not liftStall
	)

	local _, _, levelPitch = Kin.planeStep(80, 0.8, 0.3, 0, 0, 0, 0, 0, 0, 80, 2, 155, 24, 1.15, 0.9, 1.25, 0.2, 0)
	check(
		"planeStep gently self-levels pitch when airborne without pitch/climb input",
		levelPitch < 0.3 and levelPitch > 0
	)

	local _, descVy = Kin.heliStep(0, 0, 0, 0, 0, 0, -1, 0, 98, 48, 2.1, 0.2)
	check("heliStep descends crisply on negative ascend input", descVy < -20)
end

-- 4. layoutAnchored freezes wheel spin while waiting == true
do
	local car = roblox.Instance.new("Model")
	car:SetAttribute("BodyStyle", "Sedan")
	kit.assembleAnchored(car, "Car", roblox.Color3.fromRGB(60, 120, 200))
	local cf = roblox.CFrame.new(0, 2, 0)
	kit.layoutAnchored(car, cf, true, false, false, nil, 0, 0)
	local wheel = car:FindFirstChild("Wheel")
	assert(wheel ~= nil)
	local rot1 = wheel.CFrame.Rotation
	-- Compare against a second stopped frame (spin must stay frozen at 0 when waiting == true)
	kit.layoutAnchored(car, cf, true, false, false, nil, 0, 0)
	local rot2 = wheel.CFrame.Rotation
	check(
		"layoutAnchored freezes wheel spin at zero when waiting == true",
		rot1 == rot2 and rot1 == roblox.CFrame.new()
	)
end

-- 5. Turn signals, cornering speed limits, engine RPM, plane gravity exchange, and exterior lamp details
do
	check(
		"computeTurnSignal distinguishes left (-1), right (1), and straight (0)",
		Kin.computeTurnSignal(1, 0, 0, 1) == 1
			and Kin.computeTurnSignal(1, 0, 0, -1) == -1
			and Kin.computeTurnSignal(1, 0, 1, 0) == 0
	)
	local bOffL, bOffR = Kin.blinkerPhase(0.0, 0)
	local bOnL, bOnR = Kin.blinkerPhase(0.0, -1)
	local bDimL, bDimR = Kin.blinkerPhase(0.35, -1)
	check(
		"blinkerPhase flashes requested side at ~1.6 Hz and stays dark when inactive",
		not bOffL and not bOffR and bOnL and not bOnR and not bDimL and not bDimR
	)
	check(
		"turnSpeedLimit slows heavy trucks more than police cruisers on turns",
		Kin.turnSpeedLimit(30, "Truck", true) < Kin.turnSpeedLimit(30, "Police", true)
			and Kin.turnSpeedLimit(30, "Truck", false) == 30
	)
	local rpmIdle = Kin.computeEngineRpm(0, 80, "N")
	local rpmLow = Kin.computeEngineRpm(8, 80, "D1")
	local rpmHigh = Kin.computeEngineRpm(78, 80, "D5")
	check(
		"computeEngineRpm sweeps from 750 idle across gears and guards NaN",
		rpmIdle == 750 and rpmLow > 1100 and rpmHigh > 5500 and Kin.computeEngineRpm(0 / 0, 80, "D3") == 750
	)
	local climbSpd = Kin.planeStep(80, 0.6, 0.4, 0, 0, 0, 0, 0, 0, 80, 2, 155, 24, 1.15, 0.9, 1.25, 0.25, 0)
	local diveSpd = Kin.planeStep(80, 0.6, -0.4, 0, 0, 0, 0, 0, 0, 80, 2, 155, 24, 1.15, 0.9, 1.25, 0.25, 0)
	check("planeStep gains airspeed in dives relative to climbs", diveSpd > climbSpd)

	local car = roblox.Instance.new("Model")
	car:SetAttribute("BodyStyle", "Sedan")
	kit.assembleAnchored(car, "Car", roblox.Color3.fromRGB(60, 120, 200))
	local cf = roblox.CFrame.new(0, 2, 0)
	kit.layoutAnchored(car, cf, true, false, false, nil, 0, 0.0, -1)
	local sigL = car:FindFirstChild("TurnSignalL")
	local sigR = car:FindFirstChild("TurnSignalR")
	local chmsl = car:FindFirstChild("CHMSL")
	check(
		"VehicleVisualKit builds TurnSignalL/R, CHMSL, plates, and exhaust",
		sigL ~= nil
			and sigR ~= nil
			and chmsl ~= nil
			and car:FindFirstChild("LicensePlateF") ~= nil
			and car:FindFirstChild("LicensePlateR") ~= nil
			and car:FindFirstChild("ExhaustPipe") ~= nil
	)
	check(
		"layoutAnchored lights active left turn signal and CHMSL brake lamp",
		sigL.Material == roblox.Enum.Material.Neon
			and sigR.Material == roblox.Enum.Material.SmoothPlastic
			and chmsl.Material == roblox.Enum.Material.Neon
	)
end

print(string.format("VehicleUpgrades: %d checks passed", checks))
