--!strict
--[[
	Pure Stage 6 player driving, cab lease, door interlock, and boarding rules.
	Zero Roblox APIs so Lune can test everything headlessly.
]]

local RailDriverRules = {}

RailDriverRules.MAX_PASSENGERS_PER_CAR = 4
RailDriverRules.MAX_DRIVERS_PER_TRAIN = 1
RailDriverRules.DEADMAN_TIMEOUT = 1.0 -- seconds before auto-brake
RailDriverRules.HORN_COOLDOWN = 2.0 -- seconds
RailDriverRules.CRUISE_SPEED = 24
RailDriverRules.ACCEL = 4
RailDriverRules.BRAKE = 8
RailDriverRules.EMERGENCY_BRAKE = RailDriverRules.BRAKE * 1.6
RailDriverRules.ROLLING_RESISTANCE = 0.22
RailDriverRules.AERO_DRAG = 0.0045
RailDriverRules.GRADE_GRAVITY = 2.2
RailDriverRules.YELLOW_SPEED_LIMIT = 9
RailDriverRules.MIN_NOTCH = -8
RailDriverRules.MAX_NOTCH = 4
RailDriverRules.KMH_PER_STUD = 1.55

export type PhysicsOpts = {
	speedLimit: number?,
	accel: number?,
	brake: number?,
	gradeSlope: number?,
	signalAspect: string?,
	distToRed: number?,
	doorsLocked: boolean?,
	emergencyRequested: boolean?,
	emergencyLatched: boolean?,
	reverser: number?,
	inputAge: number?,
}

local NOTCH_TABLE: { [number]: { t: number, b: number, label: string } } = {
	[-8] = { t = 0, b = 1.0, label = "EB" },
	[-7] = { t = 0, b = 1.0, label = "B7" },
	[-6] = { t = 0, b = 0.86, label = "B6" },
	[-5] = { t = 0, b = 0.71, label = "B5" },
	[-4] = { t = 0, b = 0.57, label = "B4" },
	[-3] = { t = 0, b = 0.43, label = "B3" },
	[-2] = { t = 0, b = 0.29, label = "B2" },
	[-1] = { t = 0, b = 0.14, label = "B1" },
	[0] = { t = 0, b = 0, label = "N" },
	[1] = { t = 0.25, b = 0, label = "P1" },
	[2] = { t = 0.50, b = 0, label = "P2" },
	[3] = { t = 0.75, b = 0, label = "P3" },
	[4] = { t = 1.00, b = 0, label = "P4" },
}

local function isFinite(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) < math.huge
end

function RailDriverRules.notchToControls(notch: number): (number, number, string)
	local idx = if isFinite(notch)
		then math.clamp(math.round(notch), RailDriverRules.MIN_NOTCH, RailDriverRules.MAX_NOTCH)
		else 0
	local entry = NOTCH_TABLE[idx] or NOTCH_TABLE[0]
	return entry.t, entry.b, entry.label
end

function RailDriverRules.stepMascon(notch: number, delta: number, inverted: boolean?): number
	local base = if isFinite(notch) then math.round(notch) else 0
	local step = if inverted then -delta else delta
	return math.clamp(base + step, RailDriverRules.MIN_NOTCH, RailDriverRules.MAX_NOTCH)
end

function RailDriverRules.speedToKmh(studsPerSec: number): number
	if not isFinite(studsPerSec) then
		return 0
	end
	return math.max(0, math.round(studsPerSec * RailDriverRules.KMH_PER_STUD))
end

function RailDriverRules.validateControl(
	seq: any,
	lastSeq: number,
	throttle: any,
	brake: any,
	doors: any,
	lights: any,
	horn: any,
	reverser: any,
	emergency: any
): (boolean, string?)
	if not isFinite(seq) or seq % 1 ~= 0 or seq < 0 or seq > 2_147_483_647 then
		return false, "Invalid control sequence"
	end
	if seq <= lastSeq then
		return false, "Stale control sequence"
	end
	if not isFinite(throttle) or throttle < 0 or throttle > 1 then
		return false, "Throttle out of range"
	end
	if not isFinite(brake) or brake < 0 or brake > 1 then
		return false, "Brake out of range"
	end
	if typeof(doors) ~= "boolean" or typeof(lights) ~= "boolean" or typeof(horn) ~= "boolean" then
		return false, "Control flags must be booleans"
	end
	if reverser ~= nil and reverser ~= -1 and reverser ~= 0 and reverser ~= 1 then
		return false, "Invalid reverser setting"
	end
	if emergency ~= nil and typeof(emergency) ~= "boolean" then
		return false, "Emergency flag must be a boolean"
	end
	return true, nil
end

function RailDriverRules.resolveReverser(currentDir: number, requestedDir: number, speed: number): (number, boolean)
	if requestedDir ~= -1 and requestedDir ~= 0 and requestedDir ~= 1 then
		return currentDir, false
	end
	if requestedDir == currentDir then
		return currentDir, true
	end
	if not isFinite(speed) or math.abs(speed) > 0.05 then
		return currentDir, false
	end
	return requestedDir, true
end

function RailDriverRules.stopPositionGrade(signedOffset: number, speed: number): (string, string, boolean)
	if not isFinite(speed) or math.abs(speed) > 0.05 or not isFinite(signedOffset) then
		return "", "", false
	end
	local absOff = math.abs(signedOffset)
	if absOff <= 2 then
		return string.format("Perfect Stop (%.1fm)", absOff), "Perfect", true
	elseif absOff <= 6 then
		return "Aligned at platform — Doors ready", "Aligned", true
	elseif absOff <= 22 then
		if signedOffset > 0 then
			return string.format("Overshot +%.1fm — reverse", absOff), "Overshot", false
		end
		return string.format("Short -%.1fm — pull forward", absOff), "Short", false
	end
	return "Stopped between stations", "Away", false
end

function RailDriverRules.stationStopFeedback(
	distToBerth: number,
	signedOffset: number,
	speed: number
): (string, boolean)
	if not isFinite(speed) or math.abs(speed) > 0.05 then
		return "", false
	end
	if distToBerth <= 6 then
		return "Aligned at platform — Doors ready", true
	elseif distToBerth <= 22 then
		return (if signedOffset > 0
			then "Overshot platform — reverse to align"
			else "Short of platform — pull forward"),
			false
	end
	return "Stopped between stations", false
end

function RailDriverRules.stepTrainPhysics(
	speed: number,
	throttle: number,
	brake: number,
	dt: number,
	opts: PhysicsOpts?
): (number, boolean, boolean, boolean)
	local o: PhysicsOpts = opts or {}
	local clampedDt = math.clamp(dt, 0, 0.25)
	local curSpeed = math.max(0, if isFinite(speed) then speed else 0)
	local thr = if isFinite(throttle) then math.clamp(throttle, 0, 1) else 0
	local brk = if isFinite(brake) then math.clamp(brake, 0, 1) else 0
	local ebLatched = (o.emergencyLatched == true) or (o.emergencyRequested == true)
	local deadmanActive = (o.inputAge or 0) >= RailDriverRules.DEADMAN_TIMEOUT

	local aspect = o.signalAspect or "CLEAR"
	local limit = o.speedLimit or RailDriverRules.CRUISE_SPEED
	local accelRate = if o.accel and o.accel > 0 then o.accel else RailDriverRules.ACCEL
	local brakeRate = if o.brake and o.brake > 0 then o.brake else RailDriverRules.BRAKE
	local ebRate = brakeRate * 1.6
	if aspect == "YELLOW" or aspect == "CAUTION" then
		limit = math.min(limit, limit * 0.5)
	elseif aspect == "REDUCED" then
		limit = math.min(limit, limit * 0.75)
	end
	local gradeAccel = -(o.gradeSlope or 0) * RailDriverRules.GRADE_GRAVITY
	local effectiveBrake = math.max(1.0, brakeRate - gradeAccel)
	local stopDist = (curSpeed * curSpeed) / (2 * effectiveBrake)
	local atpStop = (aspect == "RED" or aspect == "STOP")
		or (o.distToRed ~= nil and aspect ~= "GREEN" and aspect ~= "CLEAR" and o.distToRed <= stopDist + 4)
	local atpOverLimit = curSpeed > limit + 0.1
	local atpActive = atpStop or atpOverLimit

	local nextSpeed = curSpeed
	if ebLatched then
		nextSpeed = math.max(0, curSpeed - ebRate * clampedDt)
		if nextSpeed <= 0.05 then
			nextSpeed = 0
			if o.emergencyRequested ~= true and not deadmanActive and thr == 0 and brk == 0 then
				ebLatched = false
			end
		end
	elseif atpStop or deadmanActive or o.doorsLocked == true then
		nextSpeed = math.max(0, curSpeed - brakeRate * clampedDt)
		if nextSpeed <= 0.02 then
			nextSpeed = 0
		end
	elseif brk > 0 then
		local netBrake = math.max(0.5, brakeRate * brk - gradeAccel)
		nextSpeed = math.max(0, curSpeed - netBrake * clampedDt)
	elseif atpOverLimit then
		nextSpeed = math.max(limit, curSpeed - brakeRate * 0.65 * clampedDt)
	elseif thr > 0 and (o.reverser or 1) ~= 0 then
		local taper = math.clamp(1.0 - 0.32 * (curSpeed / math.max(1, limit)), 0.55, 1.0)
		local netAccel = accelRate * thr * taper + gradeAccel
		nextSpeed = math.clamp(curSpeed + netAccel * clampedDt, 0, limit)
	else
		local drag = RailDriverRules.ROLLING_RESISTANCE + RailDriverRules.AERO_DRAG * curSpeed * curSpeed
		if curSpeed <= 0.02 and gradeAccel <= drag then
			nextSpeed = 0
		else
			nextSpeed = math.clamp(curSpeed + (gradeAccel - drag) * clampedDt, 0, limit)
		end
	end

	return nextSpeed, ebLatched, atpActive, deadmanActive
end

function RailDriverRules.resolveEffectiveSpeed(
	curSpeed: number,
	throttle: number,
	brake: number,
	dt: number,
	signalRed: boolean,
	doorsOpen: boolean,
	inputAge: number
): number
	local clampedDt = math.clamp(dt, 0, 0.25)
	local speed = math.max(0, curSpeed)
	if signalRed or doorsOpen or inputAge >= RailDriverRules.DEADMAN_TIMEOUT then
		return math.max(0, speed - RailDriverRules.BRAKE * clampedDt)
	end
	-- Brake always dominates throttle.
	if brake > 0 then
		return math.max(0, speed - RailDriverRules.BRAKE * brake * clampedDt)
	end
	if throttle > 0 then
		return math.min(RailDriverRules.CRUISE_SPEED, speed + RailDriverRules.ACCEL * throttle * clampedDt)
	end
	return speed
end

function RailDriverRules.canBoard(doorsOpen: boolean, speed: number, currentOccupants: number): (boolean, string)
	if not doorsOpen then
		return false, "Wait until the train doors open at a station"
	end
	if not isFinite(speed) or math.abs(speed) > 0.1 then
		return false, "Train must be stopped to board"
	end
	if currentOccupants >= RailDriverRules.MAX_PASSENGERS_PER_CAR then
		return false, "This car is full"
	end
	return true, "Boarded train"
end

function RailDriverRules.canOpenDoors(speed: number, atBerth: boolean): boolean
	return atBerth and isFinite(speed) and math.abs(speed) <= 0.05
end

export type ApproachBarState = {
	progress: number,
	zone: "CRUISE" | "BRAKE" | "FINAL" | "STOP",
	label: string,
}

--[[ Automatic Train Operation cruise/approach notch controller (-7..4, never EB -8). ]]
function RailDriverRules.computeAtoNotch(
	speed: number,
	speedLimit: number,
	distToNextStop: number?,
	brakeRate: number?
): number
	if not isFinite(speed) or not isFinite(speedLimit) then
		return 0
	end
	local curSpeed = math.max(0, speed)
	local target = math.max(0, speedLimit)
	if isFinite(distToNextStop) and (distToNextStop :: number) > 0 and (distToNextStop :: number) < 160 then
		local effBrake = if isFinite(brakeRate) and (brakeRate :: number) > 0
			then (brakeRate :: number) * 0.65
			else RailDriverRules.BRAKE * 0.65
		local envSpeed = math.sqrt(math.max(0, 2 * effBrake * math.max(0, (distToNextStop :: number) - 2)))
		target = math.min(target, envSpeed)
	end
	if curSpeed > target + 6 then
		return -5
	elseif curSpeed > target + 3 then
		return -3
	elseif curSpeed > target + 0.8 then
		return -1
	elseif curSpeed < target - 8 then
		return 4
	elseif curSpeed < target - 4 then
		return 3
	elseif curSpeed < target - 1.5 then
		return 2
	elseif curSpeed < target - 0.3 then
		return 1
	end
	return 0
end

--[[ Computes station approach progress meter state and distance zone readout. ]]
function RailDriverRules.approachBarState(distToStop: number, speed: number, brakeRate: number?): ApproachBarState
	local d = if isFinite(distToStop) then math.max(0, distToStop) else 200
	local s = if isFinite(speed) then math.max(0, speed) else 0
	local effBrake = if isFinite(brakeRate) and (brakeRate :: number) > 0
		then (brakeRate :: number) * 0.75
		else RailDriverRules.BRAKE * 0.75
	local stopDist = (s * s) / (2 * effBrake)
	local progress = math.clamp(1 - (d / 200), 0, 1)
	local zone: "CRUISE" | "BRAKE" | "FINAL" | "STOP" = if d <= 6
		then "STOP"
		elseif d <= 35 then "FINAL"
		elseif d <= math.max(60, stopDist * 1.4) then "BRAKE"
		else "CRUISE"
	local label = if d <= 2
		then "STOP"
		elseif d < 25 then string.format("%.1fm", d)
		else string.format("%dm", math.round(d))
	return {
		progress = progress,
		zone = zone,
		label = label,
	}
end

--[[ Awards +25%..+50% fare bonus on consecutive Perfect station stops. ]]
function RailDriverRules.precisionStopBonus(baseFare: number, stopGrade: string, streak: number): (number, number)
	if not isFinite(baseFare) or baseFare <= 0 then
		return 0, 0
	end
	if stopGrade ~= "Perfect" then
		return 0, 0
	end
	local safeStreak = if isFinite(streak) then math.max(0, math.floor(streak)) else 0
	local nextStreak = math.clamp(safeStreak + 1, 1, 10)
	local bonusRate = 0.25 + math.min(0.25, (nextStreak - 1) * 0.05)
	return math.floor(baseFare * bonusRate + 0.5), nextStreak
end

export type ArrivalGradeInput = {
	berthErrorStuds: number,
	berthGrade: string,
	hardBrakeUsed: boolean,
	emergencyUsed: boolean,
	onTime: boolean,
	hazardousWeather: boolean,
	weatherBonusMult: number?,
	baseFare: number,
	streak: number,
}

export type ArrivalScorecard = {
	berthErrorStuds: number,
	berthGrade: string,
	smoothBraking: boolean,
	onTime: boolean,
	weatherBonus: boolean,
	cashBonus: number,
	cityShareBonus: number,
	driverXp: number,
	nextStreak: number,
}

function RailDriverRules.driverRankForXp(xp: number): string
	local clean = if isFinite(xp) then math.max(0, xp) else 0
	if clean >= 1200 then
		return "Master Shinkansen Driver"
	elseif clean >= 500 then
		return "Express Engineer"
	elseif clean >= 150 then
		return "Conductor"
	end
	return "Trainee"
end

function RailDriverRules.gradeStationArrival(input: ArrivalGradeInput): ArrivalScorecard
	local smooth = not input.hardBrakeUsed and not input.emergencyUsed
	local baseBonus, nextStreak = RailDriverRules.precisionStopBonus(input.baseFare, input.berthGrade, input.streak)
	local bonus = baseBonus
	local driverXp = 10
	if input.berthGrade == "Perfect" then
		driverXp += 25
	elseif input.berthGrade == "Good" then
		driverXp += 12
		bonus += math.floor(math.max(0, input.baseFare) * 0.1 + 0.5)
	end
	if smooth then
		driverXp += 10
		bonus += 15
	end
	if input.onTime then
		driverXp += 15
		bonus += 20
	end
	local wMult = if input.hazardousWeather and isFinite(input.weatherBonusMult)
		then math.max(1, input.weatherBonusMult :: number)
		else 1
	local weatherBonus = input.hazardousWeather and smooth and input.onTime
	if weatherBonus then
		bonus = math.floor(bonus * wMult + 0.5)
		driverXp = math.floor(driverXp * wMult + 0.5)
	end
	local cityShareBonus = math.floor(bonus * 0.8 + 0.5)
	return {
		berthErrorStuds = if isFinite(input.berthErrorStuds) then math.abs(input.berthErrorStuds) else 0,
		berthGrade = input.berthGrade,
		smoothBraking = smooth,
		onTime = input.onTime,
		weatherBonus = weatherBonus,
		cashBonus = bonus,
		cityShareBonus = cityShareBonus,
		driverXp = driverXp,
		nextStreak = nextStreak,
	}
end

return RailDriverRules
