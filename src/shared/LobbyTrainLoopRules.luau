--!strict
--[[
	Pure geometry, speed profile, and station-dwell rules for the 360-degree
	elevated Lobby Express loop train around Foundry Arrival Plaza.
	Zero Roblox APIs so Lune tests validate directly.
]]

local LobbyTrainLoopRules = {}

LobbyTrainLoopRules.NORTH_Z = -84
LobbyTrainLoopRules.SOUTH_Z = 74
LobbyTrainLoopRules.EAST_X = 90
LobbyTrainLoopRules.WEST_X = -90
LobbyTrainLoopRules.CORNER_RADIUS = 18
LobbyTrainLoopRules.VIADUCT_Y = 14.0
LobbyTrainLoopRules.TRAIN_PIVOT_Y = 16.95
LobbyTrainLoopRules.CAR_SPACING = 16.5
LobbyTrainLoopRules.CRUISE_SPEED = 32
LobbyTrainLoopRules.ACCEL = 14
LobbyTrainLoopRules.STATION_DWELL = 4.5

local R = LobbyTrainLoopRules.CORNER_RADIUS
local NORTH_LEN = (LobbyTrainLoopRules.EAST_X - R) - (LobbyTrainLoopRules.WEST_X + R) -- 144
local SIDE_LEN = (LobbyTrainLoopRules.SOUTH_Z - R) - (LobbyTrainLoopRules.NORTH_Z + R) -- 122
local ARC_LEN = 0.5 * math.pi * R

LobbyTrainLoopRules.STATION_DISTANCE = NORTH_LEN * 0.5 -- (0, -84) on North straight heading +X
LobbyTrainLoopRules.LOOP_LENGTH = NORTH_LEN * 2 + SIDE_LEN * 2 + ARC_LEN * 4

export type Pose = {
	x: number,
	z: number,
	headingX: number,
	headingZ: number,
	yaw: number,
}

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function LobbyTrainLoopRules.loopLength(): number
	return LobbyTrainLoopRules.LOOP_LENGTH
end

function LobbyTrainLoopRules.samplePose(distance: number): Pose
	local L = LobbyTrainLoopRules.LOOP_LENGTH
	local d = cleanNum(distance, 0) % L
	if d < 0 then
		d += L
	end

	local cxEast = LobbyTrainLoopRules.EAST_X - R
	local cxWest = LobbyTrainLoopRules.WEST_X + R
	local czNorth = LobbyTrainLoopRules.NORTH_Z + R
	local czSouth = LobbyTrainLoopRules.SOUTH_Z - R

	local x: number
	local z: number
	local hx: number
	local hz: number

	if d < NORTH_LEN then
		x = cxWest + d
		z = LobbyTrainLoopRules.NORTH_Z
		hx, hz = 1, 0
	elseif d < NORTH_LEN + ARC_LEN then
		local theta = -math.pi * 0.5 + (d - NORTH_LEN) / R
		x = cxEast + math.cos(theta) * R
		z = czNorth + math.sin(theta) * R
		hx, hz = -math.sin(theta), math.cos(theta)
	elseif d < NORTH_LEN + ARC_LEN + SIDE_LEN then
		local t = d - NORTH_LEN - ARC_LEN
		x = LobbyTrainLoopRules.EAST_X
		z = czNorth + t
		hx, hz = 0, 1
	elseif d < NORTH_LEN + ARC_LEN * 2 + SIDE_LEN then
		local theta = (d - NORTH_LEN - ARC_LEN - SIDE_LEN) / R
		x = cxEast + math.cos(theta) * R
		z = czSouth + math.sin(theta) * R
		hx, hz = -math.sin(theta), math.cos(theta)
	elseif d < NORTH_LEN * 2 + ARC_LEN * 2 + SIDE_LEN then
		local t = d - NORTH_LEN - ARC_LEN * 2 - SIDE_LEN
		x = cxEast - t
		z = LobbyTrainLoopRules.SOUTH_Z
		hx, hz = -1, 0
	elseif d < NORTH_LEN * 2 + ARC_LEN * 3 + SIDE_LEN then
		local theta = math.pi * 0.5 + (d - NORTH_LEN * 2 - ARC_LEN * 2 - SIDE_LEN) / R
		x = cxWest + math.cos(theta) * R
		z = czSouth + math.sin(theta) * R
		hx, hz = -math.sin(theta), math.cos(theta)
	elseif d < NORTH_LEN * 2 + ARC_LEN * 3 + SIDE_LEN * 2 then
		local t = d - NORTH_LEN * 2 - ARC_LEN * 3 - SIDE_LEN
		x = LobbyTrainLoopRules.WEST_X
		z = czSouth - t
		hx, hz = 0, -1
	else
		local theta = math.pi + (d - NORTH_LEN * 2 - ARC_LEN * 3 - SIDE_LEN * 2) / R
		x = cxWest + math.cos(theta) * R
		z = czNorth + math.sin(theta) * R
		hx, hz = -math.sin(theta), math.cos(theta)
	end

	-- Local car forward is +X; yaw rotates local +X to world (hx, 0, hz)
	local yaw = math.atan2(-hz, hx)
	return {
		x = x,
		z = z,
		headingX = hx,
		headingZ = hz,
		yaw = yaw,
	}
end

function LobbyTrainLoopRules.stepLoop(
	distance: number,
	speed: number,
	dwellLeft: number,
	dt: number
): (number, number, number, boolean)
	local L = LobbyTrainLoopRules.LOOP_LENGTH
	local safeDt = math.max(0, cleanNum(dt, 0))
	local curDist = cleanNum(distance, LobbyTrainLoopRules.STATION_DISTANCE) % L
	if curDist < 0 then
		curDist += L
	end
	local curSpeed = math.max(0, cleanNum(speed, 0))
	local curDwell = math.max(0, cleanNum(dwellLeft, 0))

	if curDwell > 0 then
		local nextDwell = math.max(0, curDwell - safeDt)
		return curDist, 0, nextDwell, true
	end

	local aheadToStation = (LobbyTrainLoopRules.STATION_DISTANCE - curDist) % L
	local stopping = aheadToStation > 0.05 and aheadToStation <= 28 and curDist ~= LobbyTrainLoopRules.STATION_DISTANCE
	local targetSpeed = if stopping
		then math.max(5, LobbyTrainLoopRules.CRUISE_SPEED * (aheadToStation / 28))
		else LobbyTrainLoopRules.CRUISE_SPEED

	local nextSpeed = if curSpeed < targetSpeed
		then math.min(targetSpeed, curSpeed + LobbyTrainLoopRules.ACCEL * safeDt)
		else math.max(targetSpeed, curSpeed - LobbyTrainLoopRules.ACCEL * 1.4 * safeDt)

	local step = nextSpeed * safeDt
	local nextDist = (curDist + step) % L
	if aheadToStation > 0.01 and aheadToStation <= 28 and step >= aheadToStation then
		-- Arrived at North Overlook Station: pause for boarding
		return LobbyTrainLoopRules.STATION_DISTANCE, 0, LobbyTrainLoopRules.STATION_DWELL, true
	end

	return nextDist, nextSpeed, 0, false
end

return table.freeze(LobbyTrainLoopRules)
