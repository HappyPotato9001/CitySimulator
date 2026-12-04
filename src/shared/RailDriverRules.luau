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
RailDriverRules.CRUISE_SPEED = 16
RailDriverRules.ACCEL = 4
RailDriverRules.BRAKE = 8
RailDriverRules.MIN_NOTCH = -4
RailDriverRules.MAX_NOTCH = 4
RailDriverRules.KMH_PER_STUD = 4

local NOTCH_TABLE: { [number]: { t: number, b: number, label: string } } = {
	[-4] = { t = 0, b = 1.0, label = "EB" },
	[-3] = { t = 0, b = 1.0, label = "B3" },
	[-2] = { t = 0, b = 0.67, label = "B2" },
	[-1] = { t = 0, b = 0.33, label = "B1" },
	[0] = { t = 0, b = 0, label = "N" },
	[1] = { t = 0.25, b = 0, label = "P1" },
	[2] = { t = 0.5, b = 0, label = "P2" },
	[3] = { t = 0.75, b = 0, label = "P3" },
	[4] = { t = 1.0, b = 0, label = "P4" },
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
	horn: any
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
	return true, nil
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
	if not isFinite(speed) or speed > 0.1 then
		return false, "Train must be stopped to board"
	end
	if currentOccupants >= RailDriverRules.MAX_PASSENGERS_PER_CAR then
		return false, "This car is full"
	end
	return true, "Boarded train"
end

function RailDriverRules.canOpenDoors(speed: number, atBerth: boolean): boolean
	return atBerth and isFinite(speed) and math.abs(speed) <= 0.1
end

return RailDriverRules
