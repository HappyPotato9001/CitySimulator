--!strict
--[[
	Pure acceleration, braking, headway stopping, steering, suspension pitch/roll,
	and playable driving dynamics for city vehicles. Zero Roblox APIs.
]]

local VehicleKinematicsRules = {}

export type Profile = {
	accel: number,
	brake: number,
	cornerFactor: number,
	maxSteerRad: number,
}

VehicleKinematicsRules.PROFILES = {
	Compact = { accel = 26, brake = 46, cornerFactor = 0.68, maxSteerRad = 0.42 },
	Car = { accel = 24, brake = 44, cornerFactor = 0.65, maxSteerRad = 0.40 },
	Van = { accel = 19, brake = 38, cornerFactor = 0.60, maxSteerRad = 0.36 },
	Truck = { accel = 13, brake = 28, cornerFactor = 0.54, maxSteerRad = 0.32 },
	Bus = { accel = 14, brake = 30, cornerFactor = 0.55, maxSteerRad = 0.32 },
	FireTruck = { accel = 20, brake = 36, cornerFactor = 0.62, maxSteerRad = 0.36 },
	Police = { accel = 32, brake = 52, cornerFactor = 0.72, maxSteerRad = 0.42 },
	Ambulance = { accel = 24, brake = 42, cornerFactor = 0.66, maxSteerRad = 0.38 },
	Emergency = { accel = 28, brake = 48, cornerFactor = 0.70, maxSteerRad = 0.40 },
} :: { [string]: Profile }

function VehicleKinematicsRules.profileFor(category: string): Profile
	return VehicleKinematicsRules.PROFILES[category] or VehicleKinematicsRules.PROFILES.Car
end

function VehicleKinematicsRules.wrapAngle(rad: number): number
	local wrapped = (rad + math.pi) % (2 * math.pi) - math.pi
	if wrapped <= -math.pi then
		wrapped += 2 * math.pi
	end
	return wrapped
end

function VehicleKinematicsRules.computeStoppingTarget(
	desiredSpeed: number,
	distToStop: number,
	brakeRate: number
): number
	if distToStop <= 0.15 then
		return 0
	end
	local safeMax = math.sqrt(math.max(0, 2 * math.max(1, brakeRate) * distToStop))
	return math.min(math.max(0, desiredSpeed), safeMax)
end

function VehicleKinematicsRules.stepSpeed(
	currentSpeed: number,
	targetSpeed: number,
	dt: number,
	category: string
): (number, boolean, number)
	local safeDt = math.max(0, dt)
	local prof = VehicleKinematicsRules.profileFor(category)
	local clampedTarget = math.max(0, targetSpeed)
	local nextSpeed = currentSpeed
	if currentSpeed < clampedTarget then
		nextSpeed = math.min(clampedTarget, currentSpeed + prof.accel * safeDt)
	elseif currentSpeed > clampedTarget then
		nextSpeed = math.max(clampedTarget, currentSpeed - prof.brake * safeDt)
	end
	local accelSigned = if safeDt > 1e-5 then (nextSpeed - currentSpeed) / safeDt else 0
	local isBraking = (clampedTarget < currentSpeed - 0.5) or (nextSpeed <= 0.25 and clampedTarget <= 0.25)
	return nextSpeed, isBraking, accelSigned
end

function VehicleKinematicsRules.computeMotionDynamics(
	prevYaw: number,
	curYaw: number,
	dt: number,
	speed: number,
	accelSigned: number,
	category: string
): (number, number, number)
	local prof = VehicleKinematicsRules.profileFor(category)
	local safeDt = math.max(dt, 1 / 120)
	local dYaw = VehicleKinematicsRules.wrapAngle(curYaw - prevYaw)
	local yawRate = dYaw / safeDt
	local steerAngle = if speed < 0.2 then 0 else math.clamp(yawRate * 0.28, -prof.maxSteerRad, prof.maxSteerRad)
	local bodyRoll = if speed < 0.2 then 0 else math.clamp(-yawRate * speed * 0.0022, -0.055, 0.055)
	local bodyPitch = math.clamp(accelSigned * 0.0018, -0.035, 0.035)
	return steerAngle, bodyPitch, bodyRoll
end

function VehicleKinematicsRules.playableCarStep(
	curSpeed: number,
	throttle: number,
	steer: number,
	maxSpeed: number,
	turnSpeed: number,
	dt: number,
	handbrake: boolean?,
	prevSteerRad: number?
): (number, number, number, boolean, boolean, string)
	local safeDt = math.max(0, dt)
	local clampedThrottle = math.clamp(throttle, -1, 1)
	local clampedSteer = math.clamp(steer, -1, 1)
	local reverseMax = maxSpeed * 0.30
	local target = if clampedThrottle < 0 then clampedThrottle * reverseMax else clampedThrottle * maxSpeed
	local nextSpeed = curSpeed
	local brakingInput = handbrake == true or (math.abs(clampedThrottle) > 0.05 and clampedThrottle * curSpeed < -0.5)

	if handbrake == true then
		local hbRate = 120
		if curSpeed > 0 then
			nextSpeed = math.max(0, curSpeed - hbRate * safeDt)
		elseif curSpeed < 0 then
			nextSpeed = math.min(0, curSpeed + hbRate * safeDt)
		end
	elseif math.abs(clampedThrottle) < 0.05 then
		local coastRate = 14
		if curSpeed > 0 then
			nextSpeed = math.max(0, curSpeed - coastRate * safeDt)
		elseif curSpeed < 0 then
			nextSpeed = math.min(0, curSpeed + coastRate * safeDt)
		end
	else
		local rate = if brakingInput then 86 elseif math.abs(target) > math.abs(curSpeed) then 52 else 56
		if curSpeed < target then
			nextSpeed = math.min(target, curSpeed + rate * safeDt)
		elseif curSpeed > target then
			nextSpeed = math.max(target, curSpeed - rate * safeDt)
		end
	end

	local targetSteerAngle = -clampedSteer * 0.42
	local frontSteerAngle: number
	if typeof(prevSteerRad) == "number" then
		local maxStep = 6.4 * safeDt
		local diff = targetSteerAngle - prevSteerRad
		if math.abs(diff) <= maxStep then
			frontSteerAngle = targetSteerAngle
		else
			frontSteerAngle = prevSteerRad + math.sign(diff) * maxStep
		end
	else
		frontSteerAngle = targetSteerAngle
	end

	local absSpd = math.abs(nextSpeed)
	local angularYawRate = 0
	if absSpd >= 0.25 then
		local speedTurnFactor = math.clamp((absSpd - 0.25) / 5.5, 0, 1) * math.clamp(1.16 - absSpd / 160, 0.62, 1.0)
		local steerSign = if nextSpeed >= 0 then 1 else -1
		local rackRatio = frontSteerAngle / 0.42
		angularYawRate = rackRatio * turnSpeed * steerSign * speedTurnFactor
	end
	local isBraking = brakingInput or (absSpd <= 0.4 and math.abs(clampedThrottle) < 0.05)
	local isReversing = nextSpeed < -0.35 or (clampedThrottle < -0.05 and nextSpeed <= 0.35)
	local frac = if maxSpeed > 0 then absSpd / maxSpeed else 0
	local gearLabel = if isReversing
		then "R"
		elseif absSpd < 0.4 and math.abs(clampedThrottle) < 0.05 then "N"
		elseif frac < 0.20 then "D1"
		elseif frac < 0.42 then "D2"
		elseif frac < 0.65 then "D3"
		elseif frac < 0.85 then "D4"
		else "D5"

	return nextSpeed, angularYawRate, frontSteerAngle, isBraking, isReversing, gearLabel
end

function VehicleKinematicsRules.heliStep(
	velX: number,
	velY: number,
	velZ: number,
	yaw: number,
	throttle: number,
	yawIn: number,
	ascend: number,
	rollIn: number,
	maxSpeed: number,
	ascendSpeed: number,
	yawSpeed: number,
	dt: number
): (number, number, number, number, number, number, number)
	local safeDt = math.max(0, dt)
	local nextYaw = VehicleKinematicsRules.wrapAngle(yaw - math.clamp(yawIn, -1, 1) * yawSpeed * safeDt)
	local fwdX, fwdZ = -math.sin(nextYaw), -math.cos(nextYaw)
	local rightX, rightZ = math.cos(nextYaw), -math.sin(nextYaw)

	local tIn = math.clamp(throttle, -1, 1)
	local rIn = math.clamp(rollIn, -1, 1)
	local aIn = math.clamp(ascend, -1, 1)

	local accelHoriz = maxSpeed * 1.90
	local drag = 1.75
	local nextVelX = velX + (fwdX * tIn + rightX * rIn) * accelHoriz * safeDt - velX * drag * safeDt
	local nextVelZ = velZ + (fwdZ * tIn + rightZ * rIn) * accelHoriz * safeDt - velZ * drag * safeDt
	local horizSpd = math.sqrt(nextVelX * nextVelX + nextVelZ * nextVelZ)
	if horizSpd > maxSpeed and horizSpd > 1e-4 then
		local scale = maxSpeed / horizSpd
		nextVelX *= scale
		nextVelZ *= scale
		horizSpd = maxSpeed
	end

	local nextVelY = velY + aIn * ascendSpeed * 3.2 * safeDt - velY * 3.2 * safeDt
	nextVelY = math.clamp(nextVelY, -ascendSpeed, ascendSpeed)

	local fwdSpd = nextVelX * fwdX + nextVelZ * fwdZ
	local latSpd = nextVelX * rightX + nextVelZ * rightZ
	local safeMax = math.max(1, maxSpeed)
	local pitchTilt = math.clamp(-(fwdSpd / safeMax) * 0.24, -0.26, 0.26)
	local rollTilt = math.clamp(-(latSpd / safeMax) * 0.22 - yawIn * 0.08, -0.26, 0.26)
	local airspeed = math.sqrt(nextVelX * nextVelX + nextVelY * nextVelY + nextVelZ * nextVelZ)

	return nextVelX, nextVelY, nextVelZ, nextYaw, pitchTilt, rollTilt, airspeed
end

function VehicleKinematicsRules.planeStep(
	speed: number,
	throttleSetting: number,
	pitch: number,
	yaw: number,
	roll: number,
	throttleIn: number,
	pitchIn: number,
	yawIn: number,
	rollIn: number,
	altitude: number,
	minAltitude: number,
	maxSpeed: number,
	minTakeoffSpeed: number,
	pitchSpeed: number,
	yawSpeed: number,
	rollSpeed: number,
	dt: number,
	ascendIn: number?
): (number, number, number, number, number, boolean)
	local safeDt = math.max(0, dt)
	local nextThrottle = math.clamp(throttleSetting + math.clamp(throttleIn, -1, 1) * 0.95 * safeDt, 0, 1)
	local targetSpeed = nextThrottle * maxSpeed
	local nextSpeed = if speed < targetSpeed
		then math.min(targetSpeed, speed + 60 * safeDt)
		else math.max(targetSpeed, speed - 22 * safeDt)

	local onGround = altitude <= minAltitude + 0.6
	local nextPitch = pitch
	local nextRoll = roll
	local nextYaw = yaw
	local isStalling = false
	local pIn = math.clamp(pitchIn + (ascendIn or 0), -1, 1)
	local yIn = math.clamp(yawIn, -1, 1)

	if onGround and (nextSpeed < minTakeoffSpeed * 0.8 or pIn <= 0) and nextSpeed < minTakeoffSpeed then
		nextPitch = 0
		nextRoll = 0
		local groundTurn = if nextSpeed > 2 then -yIn * yawSpeed * 0.85 * safeDt else 0
		nextYaw = VehicleKinematicsRules.wrapAngle(yaw + groundTurn)
	else
		local rIn = math.clamp(rollIn, -1, 1)
		nextRoll = math.clamp(roll - rIn * rollSpeed * safeDt, -0.95, 0.95)
		if math.abs(rIn) < 0.05 then
			local levelRate = 0.85 * safeDt
			if math.abs(nextRoll) <= levelRate then
				nextRoll = 0
			else
				nextRoll -= math.sign(nextRoll) * levelRate
			end
		end
		nextPitch = math.clamp(pitch + pIn * pitchSpeed * safeDt, -0.62, 0.62)
		isStalling = not onGround and nextSpeed < minTakeoffSpeed * 0.72
		if isStalling then
			nextPitch = math.max(-0.58, nextPitch - 0.45 * safeDt)
		elseif math.abs(pIn) < 0.05 and not onGround then
			local pitchLevel = 0.42 * safeDt
			if math.abs(nextPitch) <= pitchLevel then
				nextPitch = 0
			else
				nextPitch -= math.sign(nextPitch) * pitchLevel
			end
		end
		local bankedTurn = math.sin(nextRoll) * 0.85 * safeDt
		nextYaw = VehicleKinematicsRules.wrapAngle(yaw - yIn * yawSpeed * safeDt + bankedTurn)

		if onGround and nextPitch < 0 then
			nextPitch = 0
		end
	end

	return nextSpeed, nextThrottle, nextPitch, nextYaw, nextRoll, isStalling
end

return VehicleKinematicsRules
