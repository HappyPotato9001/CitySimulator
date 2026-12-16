--!strict
--[[
	Pure train kinematics, block reservation, deadlock breaker, timetable, and
	level-crossing state rules. Zero Roblox APIs so Lune can test directly.
]]

local RailSimulationRules = {}

RailSimulationRules.CRUISE_SPEED = 24 -- studs/s
RailSimulationRules.ACCEL = 4 -- studs/s^2
RailSimulationRules.BRAKE = 8 -- studs/s^2
RailSimulationRules.EMERGENCY_BRAKE = RailSimulationRules.BRAKE * 1.6
RailSimulationRules.WHEEL_RADIUS = 0.55
RailSimulationRules.MAX_BANK_RAD = math.rad(5)
RailSimulationRules.CURVE_SPEED_LIMIT = 11
RailSimulationRules.YELLOW_SPEED_LIMIT = 9
RailSimulationRules.STOP_MARGIN = 4 -- studs before berth marker
RailSimulationRules.CAR_SPACING = 28 -- rigid stud offset between PowerCar and TrailerCar (13 + 12 + 3 gap)
RailSimulationRules.LEAD_HALF_WHEELBASE = 6
RailSimulationRules.TRAILER_HALF_WHEELBASE = 7.5
RailSimulationRules.DEFAULT_DWELL = 6 -- seconds
RailSimulationRules.MIN_DWELL = 3 -- seconds minimum recovery dwell
RailSimulationRules.ARRIVE_SETTLE_TIME = 0.5
RailSimulationRules.DOOR_CLOSE_WARN_TIME = 2.0
RailSimulationRules.DEPART_CONFIRM_TIME = 0.5
RailSimulationRules.TURNAROUND_PAUSE = 2.0
RailSimulationRules.EXPRESS_PASS_SPEED = 8
RailSimulationRules.MAX_TRAINS_NORMAL = 6
RailSimulationRules.MAX_TRAINS_LOW = 2
RailSimulationRules.BLOCK_CELL_SIZE = 32
RailSimulationRules.SAFE_HEADWAY_GAP = 42
RailSimulationRules.MAX_CARS_PER_TRAIN = 4
RailSimulationRules.DOOR_SLIDE_DURATION = 0.6
RailSimulationRules.FREIGHT_TRADE_BONUS_PER_TRAIN = 0.25

export type WaitingTrain = {
	trainId: string,
	waitedSeconds: number,
	unenteredBlocks: { string },
}

export type CrossingState = "Clear" | "Draining" | "Closed"
export type DwellPhase = "Settling" | "Boarding" | "DoorsClosing" | "Confirming" | "Turnaround" | "Ready"
export type SignalAspect = "CLEAR" | "REDUCED" | "CAUTION" | "STOP"
export type ServicePattern = "LOCAL" | "EXPRESS"
export type TrainType = "Commuter" | "Express" | "Subway" | "Freight"
export type TrainProfile = {
	cruiseSpeed: number,
	curveSpeed: number,
	accel: number,
	brake: number,
}
export type Point3 = {
	x: number,
	y: number,
	z: number,
}

RailSimulationRules.TRAIN_PROFILES = {
	Commuter = { cruiseSpeed = 40, curveSpeed = 28, accel = 11.5, brake = 15.0 },
	Express = { cruiseSpeed = 76, curveSpeed = 52, accel = 15.5, brake = 24.0 },
	Subway = { cruiseSpeed = 34, curveSpeed = 24, accel = 13.0, brake = 16.0 },
	Freight = { cruiseSpeed = 24, curveSpeed = 18, accel = 5.5, brake = 10.0 },
} :: { [TrainType]: TrainProfile }

function RailSimulationRules.stoppingDistance(speed: number, brakeRate: number?): number
	if typeof(speed) ~= "number" or speed ~= speed or speed <= 0 then
		return 0
	end
	local b = if brakeRate and brakeRate > 0 then brakeRate else RailSimulationRules.BRAKE
	return (speed * speed) / (2 * b)
end

function RailSimulationRules.stepKinematics(
	pos: number,
	speed: number,
	targetStop: number,
	dt: number,
	maxSpeed: number?,
	profile: TrainProfile?
): (number, number, boolean)
	local clampedDt = math.clamp(dt, 0, 0.25)
	if clampedDt <= 0 then
		return pos, math.max(0, speed), (targetStop - pos) <= 0.05
	end
	local remaining = targetStop - pos
	if remaining <= 0.05 then
		return targetStop, 0, true
	end

	local cruise = math.max(0, maxSpeed or RailSimulationRules.CRUISE_SPEED)
	local curSpeed = math.max(0, speed)
	-- Reserve enough distance to brake after this step, including the distance
	-- travelled during the step itself (trapezoidal integration).
	local brake = if profile then profile.brake else RailSimulationRules.BRAKE
	local accel = if profile then profile.accel else RailSimulationRules.ACCEL
	local brakeStep = brake * clampedDt
	local ceiling = math.sqrt(math.max(0, (brakeStep * 0.5) ^ 2 + 2 * brake * remaining - brakeStep * curSpeed))
		- brakeStep * 0.5
	local desired = math.min(cruise, math.max(0, ceiling))
	local nextSpeed = math.clamp(desired, math.max(0, curSpeed - brakeStep), curSpeed + accel * clampedDt)
	local nextPos = math.min(targetStop, pos + (curSpeed + nextSpeed) * 0.5 * clampedDt)
	if targetStop - nextPos <= 0.05 then
		return targetStop, 0, true
	end
	return nextPos, nextSpeed, false
end

function RailSimulationRules.consistBounds(
	routeLength: number,
	carCount: number?,
	carSpacing: number?,
	leadHalfWheelbase: number?,
	trailerHalfWheelbase: number?
): (number, number, boolean)
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local maxLen = math.max(0, routeLength)
	local spacing = math.max(0, carSpacing or RailSimulationRules.CAR_SPACING)
	local leadHWB = math.max(0, leadHalfWheelbase or RailSimulationRules.LEAD_HALF_WHEELBASE)
	local rearHWB = math.max(0, trailerHalfWheelbase or RailSimulationRules.TRAILER_HALF_WHEELBASE)
	local minLead = (cars - 1) * spacing + rearHWB
	local maxLead = math.max(minLead, maxLen - leadHWB)
	local fits = (maxLen - leadHWB) >= minLead
	return minLead, maxLead, fits
end

function RailSimulationRules.consistCarDistances(
	leadDist: number,
	routeLength: number,
	carCount: number?,
	carSpacing: number?,
	leadHalfWheelbase: number?,
	trailerHalfWheelbase: number?
): { number }
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_CARS_PER_TRAIN)
	local spacing = math.max(0, carSpacing or RailSimulationRules.CAR_SPACING)
	local minLead, maxLead =
		RailSimulationRules.consistBounds(routeLength, cars, spacing, leadHalfWheelbase, trailerHalfWheelbase)
	local lead = math.clamp(leadDist, minLead, maxLead)
	local dists: { number } = table.create(cars, 0)
	for i = 1, cars do
		dists[i] = lead - (i - 1) * spacing
	end
	return dists
end

function RailSimulationRules.travelBounds(
	routeLength: number,
	carSpacing: number?,
	leadHalfWheelbase: number?,
	trailerHalfWheelbase: number?
): (number, number, boolean)
	return RailSimulationRules.consistBounds(routeLength, 2, carSpacing, leadHalfWheelbase, trailerHalfWheelbase)
end

function RailSimulationRules.coupledCarDistances(
	leadDist: number,
	routeLength: number,
	carSpacing: number?,
	leadHalfWheelbase: number?,
	trailerHalfWheelbase: number?
): (number, number)
	local spacing = math.max(0, carSpacing or RailSimulationRules.CAR_SPACING)
	local minLead, maxLead =
		RailSimulationRules.travelBounds(routeLength, spacing, leadHalfWheelbase, trailerHalfWheelbase)
	local lead = math.clamp(leadDist, minLead, maxLead)
	return lead, lead - spacing
end

function RailSimulationRules.wheelSpinAngle(distance: number, wheelRadius: number?): number
	if typeof(distance) ~= "number" or distance ~= distance or math.abs(distance) == math.huge then
		return 0
	end
	local r = math.max(0.1, wheelRadius or RailSimulationRules.WHEEL_RADIUS)
	return distance / r
end

function RailSimulationRules.tryReserveBlocks(
	locks: { [string]: string },
	trainId: string,
	blockIds: { string }
): boolean
	if #blockIds == 0 then
		return true
	end
	local sorted = table.clone(blockIds)
	table.sort(sorted)
	for _, blockId in sorted do
		local owner = locks[blockId]
		if owner ~= nil and owner ~= trainId then
			return false
		end
	end
	for _, blockId in sorted do
		locks[blockId] = trainId
	end
	return true
end

function RailSimulationRules.releaseBlocks(locks: { [string]: string }, trainId: string, blockIds: { string }?)
	if blockIds then
		for _, blockId in blockIds do
			if locks[blockId] == trainId then
				locks[blockId] = nil
			end
		end
		return
	end
	for blockId, owner in locks do
		if owner == trainId then
			locks[blockId] = nil
		end
	end
end

--- Single-pass deterministic breaker: cancels only unentered reservations of the
--- newest-waiting train (smallest waitedSeconds) so occupied blocks are never freed.
function RailSimulationRules.breakDeadlock(waiting: { WaitingTrain }, locks: { [string]: string }): string?
	if #waiting < 2 then
		return nil
	end
	local victim: WaitingTrain? = nil
	for _, entry in waiting do
		if
			victim == nil
			or entry.waitedSeconds < victim.waitedSeconds
			or (entry.waitedSeconds == victim.waitedSeconds and entry.trainId > victim.trainId)
		then
			victim = entry
		end
	end
	if not victim then
		return nil
	end
	RailSimulationRules.releaseBlocks(locks, victim.trainId, victim.unenteredBlocks)
	return victim.trainId
end

function RailSimulationRules.nextDepartureTime(
	simTime: number,
	dwellSeconds: number,
	headwaySeconds: number,
	lastDeparture: number?
): number
	local minReady = simTime + math.max(0, dwellSeconds)
	if lastDeparture == nil or headwaySeconds <= 0 then
		return minReady
	end
	local slot = lastDeparture + headwaySeconds
	if slot >= minReady then
		return slot
	end
	-- Late train gets the next feasible departure without trying to catch up retroactively.
	return minReady
end

function RailSimulationRules.scheduleStatus(actualTime: number, scheduledTime: number?): (string, number)
	if
		scheduledTime == nil
		or typeof(actualTime) ~= "number"
		or typeof(scheduledTime) ~= "number"
		or actualTime ~= actualTime
		or scheduledTime ~= scheduledTime
	then
		return "On Time", 0
	end
	local delay = math.max(0, actualTime - scheduledTime)
	if delay <= 1.0 then
		return "On Time", 0
	end
	local sec = math.floor(delay + 0.5)
	return string.format("+%ds Late", sec), sec
end

function RailSimulationRules.resolveDwellDuration(
	simTime: number,
	scheduledDeparture: number?,
	defaultDwell: number,
	minDwell: number?
): number
	local minD = math.max(0, minDwell or RailSimulationRules.MIN_DWELL)
	local defD = math.max(minD, defaultDwell)
	if scheduledDeparture == nil then
		return defD
	end
	local rem = scheduledDeparture - simTime
	return math.max(minD, rem)
end

function RailSimulationRules.stepDwellPhase(
	phase: DwellPhase,
	timer: number,
	dt: number,
	isTerminal: boolean,
	doorProgress: number,
	boardDuration: number?
): (DwellPhase, number, boolean, string)
	local clampedDt = math.clamp(dt, 0, 0.25)
	local t = math.max(0, timer - clampedDt)
	if phase == "Settling" then
		if t <= 0 then
			local bDur = math.max(
				1.0,
				(boardDuration or RailSimulationRules.DEFAULT_DWELL) - RailSimulationRules.DOOR_CLOSE_WARN_TIME
			)
			return "Boarding", bDur, true, "Boarding"
		end
		return "Settling", t, false, "Arriving"
	elseif phase == "Boarding" then
		if t <= 0 then
			return "DoorsClosing", RailSimulationRules.DOOR_CLOSE_WARN_TIME, true, "Doors Closing"
		end
		return "Boarding", t, true, "Boarding"
	elseif phase == "DoorsClosing" then
		local wantOpen = t > (RailSimulationRules.DOOR_CLOSE_WARN_TIME - 1.2)
		if t <= 0 and doorProgress <= 0.02 then
			return "Confirming", RailSimulationRules.DEPART_CONFIRM_TIME, false, "Doors Closed"
		end
		return "DoorsClosing", t, wantOpen, "Doors Closing"
	elseif phase == "Confirming" then
		if t <= 0 then
			if isTerminal then
				return "Turnaround", RailSimulationRules.TURNAROUND_PAUSE, false, "Cab Changeover"
			end
			return "Ready", 0, false, "Departing"
		end
		return "Confirming", t, false, "Doors Closed"
	elseif phase == "Turnaround" then
		if t <= 0 then
			return "Ready", 0, false, "Departing"
		end
		return "Turnaround", t, false, "Cab Changeover"
	end
	return "Ready", 0, false, "Running"
end

function RailSimulationRules.signalSpeedLimit(aspect: SignalAspect, cruiseSpeed: number?): number
	local cruise = math.max(0, cruiseSpeed or RailSimulationRules.CRUISE_SPEED)
	if aspect == "STOP" then
		return 0
	elseif aspect == "CAUTION" then
		return cruise * 0.5
	elseif aspect == "REDUCED" then
		return cruise * 0.75
	end
	return cruise
end

function RailSimulationRules.resolveSignalAspect(
	distToObstacle: number,
	speed: number,
	blockHeld: boolean,
	brakeRate: number?
): SignalAspect
	if blockHeld or distToObstacle <= RailSimulationRules.STOP_MARGIN then
		return "STOP"
	end
	local stopDist = RailSimulationRules.stoppingDistance(speed, brakeRate)
	if distToObstacle <= stopDist + 18 then
		return "CAUTION"
	elseif distToObstacle <= stopDist + 42 then
		return "REDUCED"
	end
	return "CLEAR"
end

function RailSimulationRules.shouldStopAtStation(
	pattern: ServicePattern,
	stationKind: string,
	isEndpoint: boolean
): boolean
	if isEndpoint or pattern ~= "EXPRESS" then
		return true
	end
	return stationKind == "Terminal" or stationKind == "ThroughStation"
end

function RailSimulationRules.profileForType(trainType: string?): TrainProfile
	if trainType == "Express" then
		return RailSimulationRules.TRAIN_PROFILES.Express
	elseif trainType == "Subway" then
		return RailSimulationRules.TRAIN_PROFILES.Subway
	elseif trainType == "Freight" then
		return RailSimulationRules.TRAIN_PROFILES.Freight
	end
	return RailSimulationRules.TRAIN_PROFILES.Commuter
end

function RailSimulationRules.freightTradeBonus(activeFreightTrains: number): number
	if
		typeof(activeFreightTrains) ~= "number"
		or activeFreightTrains ~= activeFreightTrains
		or activeFreightTrains <= 0
	then
		return 0
	end
	return math.min(1.0, activeFreightTrains * RailSimulationRules.FREIGHT_TRADE_BONUS_PER_TRAIN)
end

function RailSimulationRules.smoothVisualDistance(
	visualDist: number,
	serverDist: number,
	speed: number,
	direction: number,
	dt: number
): number
	if typeof(serverDist) ~= "number" or serverDist ~= serverDist then
		return visualDist
	end
	if typeof(visualDist) ~= "number" or visualDist ~= visualDist or math.abs(serverDist - visualDist) > 32 then
		return serverDist
	end
	local clampedDt = math.clamp(dt, 0, 0.25)
	if clampedDt <= 0 then
		return visualDist
	end
	local predicted = visualDist + math.max(0, speed) * direction * clampedDt
	local alpha = math.clamp(clampedDt * 10, 0, 1)
	return predicted + (serverDist - predicted) * alpha
end

function RailSimulationRules.stepDoorProgress(progress: number, open: boolean, dt: number): number
	local p = if typeof(progress) == "number" and progress == progress then math.clamp(progress, 0, 1) else 0
	if typeof(dt) ~= "number" or dt ~= dt or dt <= 0 then
		return p
	end
	local rate = math.clamp(dt, 0, 0.25) / RailSimulationRules.DOOR_SLIDE_DURATION
	if open then
		return math.min(1, p + rate)
	end
	return math.max(0, p - rate)
end

function RailSimulationRules.crossingState(trainApproaching: boolean, crossingOccupiedByRoad: boolean): CrossingState
	if not trainApproaching then
		return "Clear"
	end
	if crossingOccupiedByRoad then
		return "Draining"
	end
	return "Closed"
end

function RailSimulationRules.spatialBlockId(x: number, y: number, z: number): string
	if
		typeof(x) ~= "number"
		or typeof(y) ~= "number"
		or typeof(z) ~= "number"
		or x ~= x
		or y ~= y
		or z ~= z
		or math.abs(x) == math.huge
		or math.abs(y) == math.huge
		or math.abs(z) == math.huge
	then
		return "b:0,0,0"
	end
	return string.format(
		"b:%d,%d,%d",
		math.floor(x / RailSimulationRules.BLOCK_CELL_SIZE),
		math.floor(y / 10),
		math.floor(z / RailSimulationRules.BLOCK_CELL_SIZE)
	)
end

function RailSimulationRules.computeSeparationDistance(
	leadPos: Point3,
	leadForward: Point3,
	otherPositions: { Point3 }
): number
	local mag = math.sqrt(leadForward.x * leadForward.x + leadForward.z * leadForward.z)
	if mag < 1e-4 then
		return math.huge
	end
	local fx = leadForward.x / mag
	local fz = leadForward.z / mag
	local rx = -fz
	local rz = fx
	local minGap = math.huge
	for _, p in otherPositions do
		local dy = p.y - leadPos.y
		if math.abs(dy) <= 7 then
			local dx = p.x - leadPos.x
			local dz = p.z - leadPos.z
			local ahead = dx * fx + dz * fz
			local lat = math.abs(dx * rx + dz * rz)
			if ahead >= -6 and ahead <= 200 and lat <= 9.5 then
				local gap = math.max(0, ahead - 28)
				if gap < minGap then
					minGap = gap
				end
			end
		end
	end
	return minGap
end

return RailSimulationRules
