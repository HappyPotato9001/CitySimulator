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
RailSimulationRules.WHEEL_RADIUS = 0.72
RailSimulationRules.MAX_BANK_RAD = math.rad(5)
RailSimulationRules.CURVE_SPEED_LIMIT = 11
RailSimulationRules.YELLOW_SPEED_LIMIT = 9
RailSimulationRules.STOP_MARGIN = 4 -- studs before berth marker
RailSimulationRules.CAR_SPACING = 28 -- aligns 1:1 with RailStationKit platform screen doors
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
RailSimulationRules.SIGNAL_BLOCK_LENGTH = 96
RailSimulationRules.SAFE_HEADWAY_GAP = 42
RailSimulationRules.MAX_CARS_PER_TRAIN = 4
RailSimulationRules.MAX_COUPLED_CARS = 8
RailSimulationRules.COUPLE_MAX_GAP_STUDS = 48
RailSimulationRules.COUPLE_MAX_SPEED = 4.0
RailSimulationRules.DOOR_SLIDE_DURATION = 0.6
RailSimulationRules.FREIGHT_TRADE_BONUS_PER_TRAIN = 0.25
RailSimulationRules.FREIGHT_TRUCK_RELIEF_MAX = 0.4
RailSimulationRules.DEFAULT_TICKET_PRICE = 4
RailSimulationRules.MIN_TICKET_PRICE = 0
RailSimulationRules.MAX_TICKET_PRICE = 20
RailSimulationRules.TICKET_PRICE_PRESETS = { 0, 4, 8, 12 }
RailSimulationRules.CROSSING_APPROACH_DIST = 78
RailSimulationRules.CROSSING_GATE_OPEN_RAD = math.rad(78)

export type WaitingTrain = {
	trainId: string,
	waitedSeconds: number,
	unenteredBlocks: { string },
}

export type CrossingState = "Clear" | "Draining" | "Closed"
export type DwellPhase = "Settling" | "Boarding" | "DoorsClosing" | "Confirming" | "Turnaround" | "Ready"
export type SignalAspect = "CLEAR" | "REDUCED" | "CAUTION" | "STOP"
export type BlockAspect = "GREEN" | "YELLOW" | "RED"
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
export type StationStop = {
	key: string,
	name: string,
	distance: number,
	kind: string,
	platformSide: number, -- -1 = left, 1 = right, 0 = both sides
}

RailSimulationRules.TRAIN_PROFILES = {
	Commuter = { cruiseSpeed = 56, curveSpeed = 40, accel = 16.5, brake = 22.0 },
	Express = { cruiseSpeed = 114, curveSpeed = 76, accel = 24.0, brake = 36.0 },
	Subway = { cruiseSpeed = 48, curveSpeed = 34, accel = 18.5, brake = 24.0 },
	Freight = { cruiseSpeed = 36, curveSpeed = 26, accel = 8.0, brake = 14.0 },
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
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_COUPLED_CARS)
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
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_COUPLED_CARS)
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

export type CorridorHold = {
	id: string,
	blocker: string?,
	wait: number,
	driven: boolean,
	-- Distance available in the opposite direction before the end of the train's route.
	retreat: number,
}

-- Only a mutual wait can trigger an automatic short turn. One cab changes ends,
-- yielding to a driver or to the train backed against its terminus.
function RailSimulationRules.yieldingTrain(
	a: CorridorHold,
	b: CorridorHold,
	holds: { [string]: CorridorHold }?
): string?
	if a.id == b.id or a.blocker ~= b.id or b.blocker ~= a.id or math.min(a.wait, b.wait) < 1.5 then
		return nil
	end
	local canA = not a.driven and a.retreat > RailSimulationRules.STOP_MARGIN
	local canB = not b.driven and b.retreat > RailSimulationRules.STOP_MARGIN
	if canA ~= canB then
		return if canA then a.id else b.id
	elseif not canA then
		-- If a queue has compressed against a buffer, make space from the
		-- rear first. Never disturb another corridor or reverse a human cab.
		local tail: CorridorHold? = nil
		if holds then
			for _, follower in holds do
				if
					follower.id ~= a.id
					and follower.id ~= b.id
					and (follower.blocker == a.id or follower.blocker == b.id)
					and not follower.driven
					and follower.wait >= 1.5
					and follower.retreat > RailSimulationRules.STOP_MARGIN
					and (
						not tail
						or follower.retreat > tail.retreat
						or (follower.retreat == tail.retreat and follower.id < tail.id)
					)
				then
					tail = follower
				end
			end
		end
		return if tail then tail.id else nil
	end
	if math.abs(a.retreat - b.retreat) > RailSimulationRules.SAFE_HEADWAY_GAP then
		return if a.retreat > b.retreat then a.id else b.id
	elseif a.wait ~= b.wait then
		return if a.wait < b.wait then a.id else b.id
	end
	return if a.id > b.id then a.id else b.id
end

function RailSimulationRules.nextDepartureTime(
	simTime: number,
	dwellSeconds: number,
	headwaySeconds: number,
	lastDeparture: number?
): number
	local minReady = simTime + math.max(0, dwellSeconds)
	if
		lastDeparture == nil
		or typeof(lastDeparture) ~= "number"
		or lastDeparture ~= lastDeparture
		or typeof(headwaySeconds) ~= "number"
		or headwaySeconds ~= headwaySeconds
		or headwaySeconds <= 0
	then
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

--[[ Extends station dwell smoothly when gapAhead falls below idealGap so multi-train lines auto-space. ]]
function RailSimulationRules.headwayHoldSeconds(gapAhead: number, idealGap: number, baseDwell: number): number
	local base = if typeof(baseDwell) == "number" and baseDwell == baseDwell then math.max(0, baseDwell) else 0
	if
		typeof(gapAhead) ~= "number"
		or gapAhead ~= gapAhead
		or typeof(idealGap) ~= "number"
		or idealGap ~= idealGap
		or idealGap <= 0
		or gapAhead >= idealGap
	then
		return base
	end
	local clampedGap = math.max(0, gapAhead)
	local deficitRatio = math.clamp((idealGap - clampedGap) / idealGap, 0, 1)
	local extra = math.max(2, base) * deficitRatio
	return math.round((base + extra) * 10) / 10
end

function RailSimulationRules.stepDwellPhase(
	phase: DwellPhase,
	timer: number,
	dt: number,
	isTerminal: boolean,
	doorProgress: number,
	boardDuration: number?,
	turnaroundPause: number?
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
				local pause = if typeof(turnaroundPause) == "number" and turnaroundPause == turnaroundPause
					then math.max(0.5, turnaroundPause)
					else RailSimulationRules.TURNAROUND_PAUSE
				return "Turnaround", pause, false, "Cab Changeover"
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
	if
		blockHeld
		or typeof(distToObstacle) ~= "number"
		or distToObstacle ~= distToObstacle
		or distToObstacle <= RailSimulationRules.STOP_MARGIN
	then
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

--[[ Caps speed when an Express consist passes a skipped local halt platform. ]]
function RailSimulationRules.stationPassSpeedLimit(
	pattern: ServicePattern,
	stationKind: string,
	isEndpoint: boolean,
	cruiseSpeed: number
): number
	local cruise = math.max(0, cruiseSpeed)
	if pattern == "EXPRESS" and not RailSimulationRules.shouldStopAtStation(pattern, stationKind, isEndpoint) then
		return math.min(cruise, math.max(RailSimulationRules.EXPRESS_PASS_SPEED, cruise * 0.6))
	end
	return cruise
end

--[[ Returns a mathematically stoppable approach speed within a single signal block. ]]
function RailSimulationRules.safeApproachSpeed(cruise: number, blockLen: number, brakeRate: number?): number
	local c = math.max(0, cruise)
	local b = if brakeRate and brakeRate > 0 then brakeRate else RailSimulationRules.BRAKE
	local len = math.max(0, blockLen)
	return math.min(c, math.sqrt(2 * b * len))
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

--[[ Returns [0, 0.4] road freight truck demand relief factor from active freight trains. ]]
function RailSimulationRules.freightTruckRelief(activeFreightTrains: number): number
	if
		typeof(activeFreightTrains) ~= "number"
		or activeFreightTrains ~= activeFreightTrains
		or activeFreightTrains <= 0
	then
		return 0
	end
	return math.clamp(activeFreightTrains * 0.1, 0, RailSimulationRules.FREIGHT_TRUCK_RELIEF_MAX)
end

function RailSimulationRules.nextTicketPreset(current: number?): number
	if typeof(current) ~= "number" or current ~= current or current <= 0 then
		return 4
	elseif current <= 4 then
		return 8
	elseif current <= 8 then
		return 12
	end
	return 0
end

function RailSimulationRules.computeStationBoarding(
	population: number,
	carCount: number,
	ticketPrice: number?,
	freeTransitPolicy: boolean?,
	isExpress: boolean?,
	budget: number?,
	priority: boolean?,
	delaySeconds: number?
): (number, number)
	local cars = math.clamp(math.floor(carCount or 2), 2, RailSimulationRules.MAX_COUPLED_CARS)
	local service = math.clamp(budget or 1, 0.5, 1.5)
	local capacity = math.floor(cars * 40 * math.min(service, 1))
	local pop = if typeof(population) == "number" and population == population then math.max(0, population) else 0
	local rawFare = if typeof(ticketPrice) == "number" and ticketPrice == ticketPrice
		then math.clamp(
			math.floor(ticketPrice + 0.5),
			RailSimulationRules.MIN_TICKET_PRICE,
			RailSimulationRules.MAX_TICKET_PRICE
		)
		else RailSimulationRules.DEFAULT_TICKET_PRICE
	local effectiveFare = if freeTransitPolicy == true then 0 else rawFare
	local elasticity = if effectiveFare == 0
		then 1.35
		elseif effectiveFare <= 4 then 1.0
		elseif effectiveFare <= 8 then 0.78
		elseif effectiveFare <= 12 then 0.58
		else 0.38
	local delay = if typeof(delaySeconds) == "number" and delaySeconds == delaySeconds
		then math.max(0, delaySeconds)
		else 0
	local punctuality = if delay <= 1 then 1.0 else math.clamp(1.0 - ((delay - 1) / 29) * 0.2, 0.8, 1.0)
	local appeal = (if isExpress == true then 1.2 else 1.0)
		* (if priority then 1.18 else 1)
		* math.sqrt(service)
		* punctuality
	local base = math.max(4, math.floor(6 + pop * 0.14))
	local riders = math.clamp(math.floor(base * elasticity * appeal + 0.5), 1, capacity)
	local revenue = math.min(1800, riders * effectiveFare)
	return riders, revenue
end

-- Train arrivals are sparse compared with city ticks. Count boardings once in the
-- ledger, and use passengers still travelling for relief between arrivals.
function RailSimulationRules.transitImpact(
	population: number,
	coveredResidents: number,
	busBoardings: number,
	railBoardings: number,
	onboard: number,
	reductionPerRider: number
): (number, number)
	if population <= 0 then
		return 0, 0
	end
	local coverage = math.clamp(coveredResidents / population, 0, 1)
	local travellers = busBoardings + math.max(railBoardings, onboard)
	local reduction = coverage * 0.12 + travellers * reductionPerRider / population
	return math.round(100 * coverage), math.clamp(reduction, 0, 0.5)
end

function RailSimulationRules.servedStationKeys(stops: { StationStop }, pattern: ServicePattern): { [string]: boolean }
	local served: { [string]: boolean } = {}
	if #stops >= 2 then
		for index, stop in stops do
			if RailSimulationRules.shouldStopAtStation(pattern, stop.kind, index == 1 or index == #stops) then
				served[stop.key] = true
			end
		end
	end
	return served
end

export type StationCall = { eta: number, atBerth: boolean, destination: string }
export type BoardArrival = { id: string, route: string, eta: number, delayed: boolean, text: string }

-- Project only calls still ahead on the current trip. Arc length, remaining
-- dwell and intervening stops matter even when another platform is closer in 3D.
function RailSimulationRules.stationCalls(
	stops: { StationStop },
	pattern: ServicePattern,
	distance: number,
	direction: number,
	stopped: boolean,
	cruiseSpeed: number,
	dwellSeconds: number,
	waitToDepart: number,
	averageSpeedFactor: number?
): { [string]: StationCall }
	local calls: { [string]: StationCall } = {}
	if #stops < 2 or typeof(distance) ~= "number" or distance ~= distance then
		return calls
	end
	local speedFactor = if typeof(averageSpeedFactor) == "number" and averageSpeedFactor == averageSpeedFactor
		then math.clamp(averageSpeedFactor, 0.3, 1.0)
		else 0.7
	local dir = if direction < 0 then -1 else 1
	local first = if dir > 0 then 1 else #stops
	local last = if dir > 0 then #stops else 1
	local delay = math.max(0, waitToDepart)
	for i = first, last, dir do
		local stop = stops[i]
		local ahead = (stop.distance - distance) * dir
		local atBerth = stopped and math.abs(ahead) <= 2
		if not atBerth and ahead <= 0.05 then
			continue
		end
		if not RailSimulationRules.shouldStopAtStation(pattern, stop.kind, i == first or i == last) then
			continue
		end
		calls[stop.key] = {
			eta = if atBerth then 0 else math.ceil(delay + ahead / math.max(1, cruiseSpeed * speedFactor)),
			atBerth = atBerth,
			destination = if atBerth and i == last then stops[first].name else stops[last].name,
		}
		if not atBerth then
			delay += dwellSeconds + RailSimulationRules.ARRIVE_SETTLE_TIME + RailSimulationRules.DEPART_CONFIRM_TIME
		end
	end
	return calls
end

-- Keep first and second within one line/direction. Rotate through active
-- destinations on shared platforms, giving the berthed service priority.
function RailSimulationRules.platformRows(
	arrivals: { BoardArrival },
	time: number,
	doors: string
): (string, string, string)
	local routes: { string } = {}
	local groups: { [string]: { BoardArrival } } = {}
	local boarding: string? = nil
	for _, entry in arrivals do
		if not groups[entry.route] then
			groups[entry.route] = {}
			table.insert(routes, entry.route)
		end
		table.insert(groups[entry.route], entry)
		if entry.eta == 0 and (boarding == nil or entry.route < boarding) then
			boarding = entry.route
		end
	end
	if #routes == 0 then
		return "Platform · Doors " .. doors, "1st  No approaching service", "2nd  —"
	end
	table.sort(routes)
	local route = boarding or routes[1 + math.floor(time / 5) % #routes]
	local group = groups[route]
	table.sort(group, function(a: BoardArrival, b: BoardArrival)
		if (a.eta == 0) ~= (b.eta == 0) then
			return a.eta == 0
		elseif a.delayed ~= b.delayed then
			return not a.delayed
		elseif a.eta ~= b.eta then
			return a.eta < b.eta
		end
		return a.id < b.id
	end)
	return route .. " · Doors " .. doors,
		"1st  " .. group[1].text,
		"2nd  " .. (if group[2] then group[2].text else "—")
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
	if typeof(visualDist) ~= "number" or visualDist ~= visualDist or math.abs(serverDist - visualDist) > 48 then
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

function RailSimulationRules.doorSlideCurve(progress: number): number
	if typeof(progress) ~= "number" or progress ~= progress or math.abs(progress) == math.huge then
		return 0
	end
	local t = math.clamp(progress, 0, 1)
	return t * t * (3 - 2 * t)
end

function RailSimulationRules.doorLeafOffsets(
	doorProgress: number,
	doorSide: number,
	slideDelta: number,
	doorMode: string?,
	isTrailer: boolean?
): (number, number)
	local eased = RailSimulationRules.doorSlideCurve(doorProgress)
	local zSlide = eased * slideDelta
	local xShift: number
	if doorMode == "Plug" then
		xShift = doorSide * math.min(eased * 3, 1) * 0.12
	elseif isTrailer then
		xShift = doorSide * eased * 0.12
	else
		xShift = doorSide * eased * 0.04
	end
	return xShift, zSlide
end

function RailSimulationRules.nextStationStop(
	currentDist: number,
	direction: number,
	stops: { StationStop },
	servicePattern: ServicePattern,
	minLead: number,
	maxLead: number,
	stopAtAllStations: boolean?
): (StationStop?, boolean)
	if #stops == 0 then
		return nil, true
	end
	local dirSign = if direction < 0 then -1 else 1
	local extremeS = if dirSign >= 0 then -math.huge else math.huge
	local clampedByIndex: { number } = table.create(#stops, 0)
	for i, stop in stops do
		local s = math.clamp(stop.distance, minLead, maxLead)
		clampedByIndex[i] = s
		if dirSign >= 0 then
			if s > extremeS then
				extremeS = s
			end
		else
			if s < extremeS then
				extremeS = s
			end
		end
	end

	local routeEnd = if dirSign >= 0 then maxLead else minLead
	local eligible: { { stop: StationStop, s: number } } = {}
	for i, stop in stops do
		local s = clampedByIndex[i]
		local isAhead = if dirSign >= 0 then s > currentDist + 0.05 else s < currentDist - 0.05
		if isAhead then
			local isEndpoint = math.abs(s - extremeS) <= 6 or math.abs(s - routeEnd) <= 6
			if
				stopAtAllStations == true
				or RailSimulationRules.shouldStopAtStation(servicePattern, stop.kind, isEndpoint)
			then
				table.insert(eligible, { stop = stop, s = s })
			end
		end
	end

	if #eligible == 0 then
		return nil, true
	end

	local best = eligible[1]
	for i = 2, #eligible do
		local cand = eligible[i]
		if dirSign >= 0 then
			if cand.s < best.s then
				best = cand
			end
		else
			if cand.s > best.s then
				best = cand
			end
		end
	end

	local hasFurther = false
	for _, cand in eligible do
		if cand ~= best then
			if (dirSign >= 0 and cand.s > best.s + 2.0) or (dirSign < 0 and cand.s < best.s - 2.0) then
				hasFurther = true
				break
			end
		end
	end

	local isTerminal = (not hasFurther) or math.abs(best.s - routeEnd) <= 6.0
	return best.stop, isTerminal
end

function RailSimulationRules.nearestStationStop(
	currentDist: number,
	stops: { StationStop },
	minLead: number,
	maxLead: number
): (StationStop?, number, number)
	if #stops == 0 then
		return nil, math.huge, 0
	end
	local bestStop: StationStop? = nil
	local bestAbs = math.huge
	local bestSigned = 0
	for _, stop in stops do
		local s = math.clamp(stop.distance, minLead, maxLead)
		local signed = currentDist - s
		local absDist = math.abs(signed)
		if absDist < bestAbs then
			bestAbs = absDist
			bestSigned = signed
			bestStop = stop
		end
	end
	return bestStop, bestAbs, bestSigned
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

local SOLID_TRAIN_PARTS: { [string]: boolean } = {
	Floor = true,
	RoofCap = true,
	Roof = true,
	FrontBulkhead = true,
	RearBulkhead = true,
	LowerWallCenter = true,
	UpperHeader = true,
	CornerPillar = true,
	WindowStrip = true,
	Shell = true,
	RearBody = true,
	CabNose = true,
	CabApron = true,
	CabBrow = true,
	CabLower = true,
	CabCowl = true,
	NoseFront = true,
	NoseBase = true,
	NeedleCap = true,
	NoseCone = true,
	NoseWing = true,
	TailNose = true,
	TailBrow = true,
	Chassis = true,
	CabHouse = true,
	LongHood = true,
	ShortNose = true,
	Deck = true,
	CargoContainer = true,
}

function RailSimulationRules.isSolidTrainPart(partName: string): boolean
	return SOLID_TRAIN_PARTS[partName] == true
end

function RailSimulationRules.isDoorCollidable(openAmount: number): boolean
	return openAmount < 0.25
end

--[[ Maps a route distance onto a 1-based signal block index in [1, blockCount]. ]]
function RailSimulationRules.blockIndexForDistance(polyLength: number, blockLen: number, dist: number): number
	if
		typeof(polyLength) ~= "number"
		or typeof(blockLen) ~= "number"
		or typeof(dist) ~= "number"
		or polyLength ~= polyLength
		or blockLen ~= blockLen
		or dist ~= dist
		or polyLength <= 0
		or blockLen <= 0
	then
		return 1
	end
	local blockCount = math.max(1, math.ceil(polyLength / blockLen))
	local clamped = math.clamp(dist, 0, polyLength)
	return math.clamp(math.floor(clamped / blockLen) + 1, 1, blockCount)
end

--[[ Computes RED (occupied), YELLOW (block behind occupied), or GREEN per block. ]]
function RailSimulationRules.computeAspects(
	occupiedBlocks: { [number]: boolean },
	blockCount: number,
	loop: boolean
): { BlockAspect }
	local count = math.max(1, math.floor(blockCount))
	local out: { BlockAspect } = table.create(count, "GREEN" :: BlockAspect)
	for b = 1, count do
		if occupiedBlocks[b] then
			out[b] = "RED"
		else
			local ahead = if b < count then (b + 1) elseif loop then 1 else nil
			if ahead ~= nil and occupiedBlocks[ahead] then
				out[b] = "YELLOW"
			else
				out[b] = "GREEN"
			end
		end
	end
	return out
end

--[[ Returns target speed cap (studs/s) for a block signal aspect. ]]
function RailSimulationRules.targetSpeedForAspect(aspect: BlockAspect, cruise: number): number
	local c = math.max(0, cruise)
	if aspect == "RED" then
		return 0
	elseif aspect == "YELLOW" then
		return c * 0.5
	end
	return c
end

--[[ Translates 3-aspect block signal into existing 4-aspect cab/ATP SignalAspect. ]]
function RailSimulationRules.blockAspectToSignalAspect(aspect: BlockAspect): SignalAspect
	if aspect == "RED" then
		return "STOP"
	elseif aspect == "YELLOW" then
		return "CAUTION"
	end
	return "CLEAR"
end

--[[ Computes dynamic curve banking (superelevation) roll angle in radians. ]]
function RailSimulationRules.computeCurveBankAngle(signedCurvature: number, speed: number, maxSpeed: number): number
	if
		typeof(signedCurvature) ~= "number"
		or signedCurvature ~= signedCurvature
		or math.abs(signedCurvature) >= math.huge
		or typeof(speed) ~= "number"
		or speed ~= speed
		or speed <= 0
		or typeof(maxSpeed) ~= "number"
		or maxSpeed ~= maxSpeed
		or maxSpeed <= 0
	then
		return 0
	end
	local speedFactor = math.clamp(speed / maxSpeed, 0, 1) ^ 2
	return math.clamp(
		signedCurvature * speedFactor * RailSimulationRules.MAX_BANK_RAD,
		-RailSimulationRules.MAX_BANK_RAD,
		RailSimulationRules.MAX_BANK_RAD
	)
end

--[[ Smoothstep crossing barrier angle (0 = raised/open, 1 = lowered/closed). ]]
function RailSimulationRules.crossingGateAngle(progress: number): number
	if typeof(progress) ~= "number" or progress ~= progress then
		return RailSimulationRules.CROSSING_GATE_OPEN_RAD
	end
	local p = math.clamp(progress, 0, 1)
	local eased = p * p * (3 - 2 * p)
	return (1 - eased) * RailSimulationRules.CROSSING_GATE_OPEN_RAD
end

--[[ Alternating 2 Hz red warning lamps for active level crossings. ]]
function RailSimulationRules.crossingLampPhase(clockSec: number, active: boolean): (boolean, boolean)
	if not active or typeof(clockSec) ~= "number" or clockSec ~= clockSec or math.abs(clockSec) >= math.huge then
		return false, false
	end
	local even = math.floor(clockSec * 2) % 2 == 0
	return even, not even
end

local function isFiniteNum(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) < math.huge
end

--[[ Validates nose-to-nose multi-unit coupling (JR-style linked formation up to 8 cars). ]]
function RailSimulationRules.canCoupleTrains(
	aType: TrainType,
	aCars: number,
	aSpeed: number,
	bType: TrainType,
	bCars: number,
	bSpeed: number,
	gapStuds: number,
	routeLength: number
): (boolean, string)
	if
		not isFiniteNum(aCars)
		or not isFiniteNum(aSpeed)
		or not isFiniteNum(bCars)
		or not isFiniteNum(bSpeed)
		or not isFiniteNum(gapStuds)
		or not isFiniteNum(routeLength)
	then
		return false, "Invalid coupling parameters"
	end
	if
		math.abs(aSpeed) > RailSimulationRules.COUPLE_MAX_SPEED
		or math.abs(bSpeed) > RailSimulationRules.COUPLE_MAX_SPEED
	then
		return false, "Slow down below 10 km/h to couple"
	end
	if gapStuds < 0 or gapStuds > RailSimulationRules.COUPLE_MAX_GAP_STUDS then
		return false, "Move closer to the other train to couple"
	end
	if (aType == "Freight") ~= (bType == "Freight") then
		return false, "Passenger and freight trains cannot couple"
	end
	local totalCars = math.floor(aCars) + math.floor(bCars)
	if totalCars > RailSimulationRules.MAX_COUPLED_CARS then
		return false, "Coupled formation cannot exceed 8 cars"
	end
	local _, _, fits = RailSimulationRules.consistBounds(routeLength, totalCars)
	if not fits then
		return false, "Track is too short for coupled formation"
	end
	return true, "Ready to couple"
end

--[[ Conservative performance profile for a coupled multi-unit formation. ]]
function RailSimulationRules.coupledProfile(a: TrainProfile, b: TrainProfile): TrainProfile
	return {
		cruiseSpeed = math.min(a.cruiseSpeed, b.cruiseSpeed),
		curveSpeed = math.min(a.curveSpeed, b.curveSpeed),
		accel = math.min(a.accel, b.accel),
		brake = math.min(a.brake, b.brake),
	}
end

--[[ Validates splitting a coupled formation back into independent units. ]]
function RailSimulationRules.canUncoupleConsist(unitCount: number, speed: number): (boolean, string)
	if not isFiniteNum(unitCount) or not isFiniteNum(speed) then
		return false, "Invalid uncoupling parameters"
	end
	if math.floor(unitCount) < 2 then
		return false, "Train is not coupled"
	end
	if math.abs(speed) > 0.1 then
		return false, "Stop completely to uncouple"
	end
	return true, "Ready to uncouple"
end

function RailSimulationRules.estimateLineHeadway(routeLength: number, cruiseSpeed: number, trainCount: number): number
	if not isFiniteNum(routeLength) or not isFiniteNum(cruiseSpeed) or not isFiniteNum(trainCount) then
		return 0
	end
	local count = math.max(1, math.floor(trainCount))
	local speed = math.max(4, cruiseSpeed)
	local loopTime = (math.max(0, routeLength) * 2) / speed + RailSimulationRules.DEFAULT_DWELL * 2
	return math.round((loopTime / count) * 10) / 10
end

function RailSimulationRules.fareElasticityMultiplier(ticketPrice: number): number
	if not isFiniteNum(ticketPrice) then
		return 1
	end
	local p = math.clamp(ticketPrice, RailSimulationRules.MIN_TICKET_PRICE, RailSimulationRules.MAX_TICKET_PRICE)
	if p == 0 then
		return 1.35
	elseif p <= 4 then
		return 1.1
	elseif p <= 8 then
		return 1.0
	elseif p <= 12 then
		return 0.85
	end
	return math.max(0.45, 0.85 - (p - 12) * 0.045)
end

function RailSimulationRules.recommendedCarsForWaiting(waitingCount: number): number
	if not isFiniteNum(waitingCount) then
		return 2
	end
	local w = math.max(0, math.floor(waitingCount))
	if w >= 60 then
		return 4
	elseif w >= 30 then
		return 3
	end
	return 2
end

function RailSimulationRules.signalAspectSpeedCap(aspect: SignalAspect, lineMaxSpeed: number): number
	local base = if isFiniteNum(lineMaxSpeed) then math.max(0, lineMaxSpeed) else RailSimulationRules.CRUISE_SPEED
	if aspect == "STOP" then
		return 0
	elseif aspect == "CAUTION" then
		return math.min(base, RailSimulationRules.YELLOW_SPEED_LIMIT)
	elseif aspect == "REDUCED" then
		return base * 0.65
	end
	return base
end

function RailSimulationRules.minimumSafeHeadwaySeconds(cruiseSpeed: number, brakeRate: number?): number
	if not isFiniteNum(cruiseSpeed) or cruiseSpeed <= 0 then
		return 10
	end
	local stopDist = RailSimulationRules.stoppingDistance(cruiseSpeed, brakeRate)
	return math.max(8, math.round(((stopDist + RailSimulationRules.SAFE_HEADWAY_GAP) / cruiseSpeed) * 10) / 10)
end

function RailSimulationRules.dwellTimeForBoarding(waitingCount: number, carCount: number, isExpress: boolean?): number
	local w = if isFiniteNum(waitingCount) then math.max(0, math.floor(waitingCount)) else 0
	local cars = if isFiniteNum(carCount) then math.max(1, math.floor(carCount)) else 2
	local base = if isExpress then 4.5 else RailSimulationRules.DEFAULT_DWELL
	return math.clamp(math.round((base + (w / (cars * 8))) * 10) / 10, RailSimulationRules.MIN_DWELL, 18)
end

function RailSimulationRules.platformOccupancyLevel(waitingCount: number, carCount: number): string
	local w = if isFiniteNum(waitingCount) then math.max(0, math.floor(waitingCount)) else 0
	local cap = math.max(1, (if isFiniteNum(carCount) then math.floor(carCount) else 2) * 20)
	local ratio = w / cap
	if ratio >= 1.0 then
		return "Crowded"
	elseif ratio >= 0.6 then
		return "Busy"
	elseif ratio >= 0.25 then
		return "Moderate"
	end
	return "Quiet"
end

function RailSimulationRules.couplerAlignmentValid(
	gapStuds: number,
	speedA: number,
	speedB: number,
	headingDiffDeg: number
): boolean
	if
		not isFiniteNum(gapStuds)
		or not isFiniteNum(speedA)
		or not isFiniteNum(speedB)
		or not isFiniteNum(headingDiffDeg)
	then
		return false
	end
	return gapStuds >= 0
		and gapStuds <= RailSimulationRules.COUPLE_MAX_GAP_STUDS
		and math.abs(speedA) <= RailSimulationRules.COUPLE_MAX_SPEED
		and math.abs(speedB) <= RailSimulationRules.COUPLE_MAX_SPEED
		and math.abs(headingDiffDeg) <= 18
end

function RailSimulationRules.expressTimeSavingsSeconds(
	_routeLength: number,
	skippedStops: number,
	dwellSec: number?
): number
	local skips = if isFiniteNum(skippedStops) then math.max(0, math.floor(skippedStops)) else 0
	local dwell = if isFiniteNum(dwellSec) then math.max(0, dwellSec :: number) else RailSimulationRules.DEFAULT_DWELL
	return math.round(skips * (dwell + 3.5))
end

function RailSimulationRules.freightRevenueForCars(carCount: number, distanceStuds: number): number
	local cars = if isFiniteNum(carCount) then math.max(1, math.floor(carCount)) else 2
	local dist = if isFiniteNum(distanceStuds) then math.max(0, distanceStuds) else 0
	return math.min(900, math.round(cars * 85 + dist * 0.25))
end

function RailSimulationRules.deadlockPriorityScore(
	waitedSeconds: number,
	isExpress: boolean,
	hasDriver: boolean
): number
	local w = if isFiniteNum(waitedSeconds) then math.max(0, waitedSeconds) else 0
	return w + (if isExpress then 15 else 0) + (if hasDriver then 40 else 0)
end

function RailSimulationRules.turnaroundTimeForConsist(carCount: number): number
	local cars = if isFiniteNum(carCount) then math.max(1, math.floor(carCount)) else 2
	return RailSimulationRules.TURNAROUND_PAUSE + (cars - 1) * 0.35
end

function RailSimulationRules.energyCostPerTick(carCount: number, trainType: string, active: boolean): number
	if not active then
		return 0
	end
	local cars = if isFiniteNum(carCount) then math.max(1, math.floor(carCount)) else 2
	local rate = if trainType == "Express"
		then 3.2
		elseif trainType == "Freight" then 2.8
		elseif trainType == "Subway" then 1.9
		else 2.1
	return math.round(cars * rate * 10) / 10
end

return RailSimulationRules
