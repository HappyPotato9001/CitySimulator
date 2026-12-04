--!strict
--[[
	Pure train kinematics, block reservation, deadlock breaker, timetable, and
	level-crossing state rules. Zero Roblox APIs so Lune can test directly.
]]

local RailSimulationRules = {}

RailSimulationRules.CRUISE_SPEED = 16 -- studs/s
RailSimulationRules.ACCEL = 4 -- studs/s^2
RailSimulationRules.BRAKE = 8 -- studs/s^2
RailSimulationRules.EMERGENCY_BRAKE = RailSimulationRules.BRAKE * 1.6
RailSimulationRules.WHEEL_RADIUS = 0.55
RailSimulationRules.MAX_BANK_RAD = math.rad(5)
RailSimulationRules.CURVE_SPEED_LIMIT = 11
RailSimulationRules.YELLOW_SPEED_LIMIT = 9
RailSimulationRules.STOP_MARGIN = 4 -- studs before berth marker
RailSimulationRules.CAR_SPACING = 26 -- rigid stud offset between PowerCar and TrailerCar
RailSimulationRules.LEAD_HALF_WHEELBASE = 6
RailSimulationRules.TRAILER_HALF_WHEELBASE = 7.5
RailSimulationRules.DEFAULT_DWELL = 6 -- seconds
RailSimulationRules.MAX_TRAINS_NORMAL = 2
RailSimulationRules.MAX_TRAINS_LOW = 1
RailSimulationRules.MAX_CARS_PER_TRAIN = 2
RailSimulationRules.DOOR_SLIDE_DURATION = 0.6

export type WaitingTrain = {
	trainId: string,
	waitedSeconds: number,
	unenteredBlocks: { string },
}

export type CrossingState = "Clear" | "Draining" | "Closed"

function RailSimulationRules.stoppingDistance(speed: number): number
	if typeof(speed) ~= "number" or speed ~= speed or speed <= 0 then
		return 0
	end
	return (speed * speed) / (2 * RailSimulationRules.BRAKE)
end

function RailSimulationRules.stepKinematics(
	pos: number,
	speed: number,
	targetStop: number,
	dt: number,
	maxSpeed: number?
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
	local brakeCeiling = math.sqrt(2 * RailSimulationRules.BRAKE * math.max(0, remaining))

	local nextSpeed: number
	if curSpeed > brakeCeiling then
		nextSpeed = math.max(0, curSpeed - RailSimulationRules.BRAKE * clampedDt)
	else
		nextSpeed = math.min(cruise, brakeCeiling, curSpeed + RailSimulationRules.ACCEL * clampedDt)
	end
	if nextSpeed < 1.5 and remaining > 0.05 and curSpeed <= 1.5 then
		nextSpeed = math.min(1.5, remaining / clampedDt)
	end

	local nextPos = math.min(targetStop, pos + nextSpeed * clampedDt)
	if targetStop - nextPos <= 0.05 then
		return targetStop, 0, true
	end
	return nextPos, nextSpeed, false
end

function RailSimulationRules.travelBounds(
	routeLength: number,
	carSpacing: number?,
	leadHalfWheelbase: number?,
	trailerHalfWheelbase: number?
): (number, number, boolean)
	local maxLen = math.max(0, routeLength)
	local spacing = math.max(0, carSpacing or RailSimulationRules.CAR_SPACING)
	local leadHWB = math.max(0, leadHalfWheelbase or RailSimulationRules.LEAD_HALF_WHEELBASE)
	local trailerHWB = math.max(0, trailerHalfWheelbase or RailSimulationRules.TRAILER_HALF_WHEELBASE)
	local minLead = spacing + trailerHWB
	local maxLead = math.max(minLead, maxLen - leadHWB)
	local fits = (maxLen - leadHWB) >= minLead
	return minLead, maxLead, fits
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

return RailSimulationRules
