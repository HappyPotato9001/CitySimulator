--!strict
-- Dimensions and road/turn layout helpers for standard and wider R15 characters, in world studs.
local PlayerScaleRules = {}

export type RoadLayout = {
	roadWidth: number,
	sidewalkWidth: number,
	laneOffset: number,
	medianWidth: number,
	hasSidewalks: boolean,
	lanes: number,
}

PlayerScaleRules.R15_STANDARD_WIDTH = 2.4
PlayerScaleRules.R15_STANDARD_HEIGHT = 5.5
PlayerScaleRules.R15_WIDE_WIDTH = 3.6
PlayerScaleRules.R15_WIDE_HEIGHT = 6.0
PlayerScaleRules.PLAYER_CHARACTER_SCALE = 0.61
PlayerScaleRules.PLAYER_WALK_SPEED = 11.2
PlayerScaleRules.PLAYER_SPRINT_SPEED = 19.0
PlayerScaleRules.PLAYER_JUMP_POWER = 39
PlayerScaleRules.STUDS_PER_METER = (PlayerScaleRules.R15_STANDARD_HEIGHT * PlayerScaleRules.PLAYER_CHARACTER_SCALE)
	/ 1.75
PlayerScaleRules.TREE_TRUNK_HEIGHT = 5.8
PlayerScaleRules.TREE_CANOPY_CLEARANCE = 4.6

function PlayerScaleRules.metersToStuds(meters: number): number
	if typeof(meters) ~= "number" or meters ~= meters or math.abs(meters) >= math.huge then
		return 0
	end
	return meters * PlayerScaleRules.STUDS_PER_METER
end

PlayerScaleRules.DOOR_HEIGHT = 4.8
PlayerScaleRules.DOOR_WIDTH = 3.0
PlayerScaleRules.PUBLIC_DOOR_HEIGHT = 5.2
PlayerScaleRules.PUBLIC_DOOR_WIDTH = 3.6
PlayerScaleRules.THRESHOLD_RISE = 0.18
PlayerScaleRules.SIDEWALK_WIDTH = 4.0
PlayerScaleRules.CURB_RISE = 0.16
PlayerScaleRules.BENCH_HEIGHT = 1.05
PlayerScaleRules.LAMP_HEIGHT = 10.5
PlayerScaleRules.BUS_SHELTER_HEADROOM = 5.8
PlayerScaleRules.RAILING_HEIGHT = 2.0
PlayerScaleRules.STAIR_STEP_RISE = 0.45
PlayerScaleRules.STAIR_STEP_RUN = 0.9
PlayerScaleRules.INTERIOR_AISLE_MIN = 3.4
PlayerScaleRules.INTERIOR_CEILING_HOME = 5.5
PlayerScaleRules.INTERIOR_CEILING_PUBLIC = 6.4
PlayerScaleRules.INTERIOR_WALL_THICKNESS = 0.3
PlayerScaleRules.MIN_BUILDING_SPAN = 11.8
PlayerScaleRules.SEAT_HEIGHT = 0.90
PlayerScaleRules.COUNTER_HEIGHT = 1.85

export type RoomLayout = { width: number, depth: number, clearHeight: number, doorWidth: number, doorHeight: number }

function PlayerScaleRules.roomLayout(
	width: number,
	depth: number,
	groundStorey: number,
	doorWidth: number,
	doorHeight: number,
	residential: boolean
): RoomLayout
	local ceiling = if residential
		then PlayerScaleRules.INTERIOR_CEILING_HOME
		else PlayerScaleRules.INTERIOR_CEILING_PUBLIC
	return {
		width = width,
		depth = depth,
		clearHeight = math.min(ceiling, groundStorey - 0.6),
		doorWidth = doorWidth,
		doorHeight = doorHeight,
	}
end

PlayerScaleRules.CITIZEN_BODY_HEIGHT = 4.15 * PlayerScaleRules.PLAYER_CHARACTER_SCALE
PlayerScaleRules.CITIZEN_HEAD_HEIGHT = 1.15 * PlayerScaleRules.PLAYER_CHARACTER_SCALE
PlayerScaleRules.CITIZEN_WIDTH = 1.75 * PlayerScaleRules.PLAYER_CHARACTER_SCALE

function PlayerScaleRules.scaledAvatarSize(wide: boolean?): (number, number)
	local avatarW = if wide then PlayerScaleRules.R15_WIDE_WIDTH else PlayerScaleRules.R15_STANDARD_WIDTH
	local avatarH = if wide then PlayerScaleRules.R15_WIDE_HEIGHT else PlayerScaleRules.R15_STANDARD_HEIGHT
	return avatarW * PlayerScaleRules.PLAYER_CHARACTER_SCALE, avatarH * PlayerScaleRules.PLAYER_CHARACTER_SCALE
end

function PlayerScaleRules.streetWidth(gridSize: number, desiredWidth: number, hasSidewalk: boolean): number
	return if hasSidewalk then math.min(desiredWidth, gridSize - 2 * PlayerScaleRules.SIDEWALK_WIDTH) else desiredWidth
end

function PlayerScaleRules.sidewalkCenter(gridSize: number): number
	return (gridSize - PlayerScaleRules.SIDEWALK_WIDTH) / 2
end

function PlayerScaleRules.fitsAvatar(clearWidth: number, clearHeight: number, wide: boolean?): boolean
	local avatarW, avatarH = PlayerScaleRules.scaledAvatarSize(wide)
	return clearWidth >= avatarW + 0.6 and clearHeight >= avatarH + 1.0
end

function PlayerScaleRules.roadLayout(roadType: string, gridSize: number): RoadLayout
	local function mk(
		roadWidth: number,
		sidewalkWidth: number,
		laneOffset: number,
		medianWidth: number,
		hasSidewalks: boolean,
		lanes: number,
		allowOversize: boolean?
	): RoadLayout
		local rw = if allowOversize then roadWidth else math.min(gridSize, roadWidth)
		local sw = if hasSidewalks then math.min(sidewalkWidth, math.max(0, (gridSize - rw) / 2)) else 0
		return {
			roadWidth = rw,
			sidewalkWidth = sw,
			laneOffset = laneOffset,
			medianWidth = medianWidth,
			hasSidewalks = hasSidewalks and sw > 0.01,
			lanes = lanes,
		}
	end

	if roadType == "Local" then
		-- Single-lane local street: exact 0.5x of Two-Lane (4.0 studs vs 8.0)
		return mk(4.0, 3.2, 0, 0, true, 1)
	elseif roadType == "Avenue" then
		return mk(12.0, 2.0, 3.3, 1.2, true, 3)
	elseif roadType == "Arterial" then
		-- Four-lane arterial: exact 2.0x of Two-Lane (16.0 studs vs 8.0)
		return mk(16.0, 0, 4.2, 0.8, false, 4)
	elseif roadType == "OneWay" then
		return mk(8.0, PlayerScaleRules.SIDEWALK_WIDTH, 2.0, 0, true, 2)
	elseif roadType == "BusLane" then
		return mk(8.0, PlayerScaleRules.SIDEWALK_WIDTH, 2.0, 0, true, 2)
	elseif roadType == "Pedestrian" then
		return mk(6.0, 0, 0, 0, false, 0)
	elseif roadType == "Highway" then
		-- Six-lane divided expressway: 20.0 studs wide (allowsZoning = false)
		return mk(20.0, 0, 5.4, 1.6, false, 6, true)
	elseif roadType == "Elevated" then
		return mk(8.8, 0, 2.0, 0, false, 2)
	end
	-- Standard two-lane road: 8.0-stud carriageway + 4.0-stud sidewalks = 16.0 gridSize
	return mk(8.0, PlayerScaleRules.SIDEWALK_WIDTH, 2.0, 0, true, 2)
end

function PlayerScaleRules.sampleTurnArc(
	inDx: number,
	inDz: number,
	outDx: number,
	outDz: number,
	u: number,
	laneOffset: number,
	gridSize: number
): (number, number, number)
	local t = math.clamp(u, 0, 1)
	local half = gridSize * 0.5
	local inRightX, inRightZ = -inDz, inDx
	local outRightX, outRightZ = -outDz, outDx

	local p0x = -inDx * half + inRightX * laneOffset
	local p0z = -inDz * half + inRightZ * laneOffset
	local p2x = outDx * half + outRightX * laneOffset
	local p2z = outDz * half + outRightZ * laneOffset

	local p1x, p1z
	if inDx == outDx and inDz == outDz then
		p1x = (p0x + p2x) * 0.5
		p1z = (p0z + p2z) * 0.5
	else
		p1x = (inRightX + outRightX) * laneOffset
		p1z = (inRightZ + outRightZ) * laneOffset
	end

	local omt = 1 - t
	local x = omt * omt * p0x + 2 * omt * t * p1x + t * t * p2x
	local z = omt * omt * p0z + 2 * omt * t * p1z + t * t * p2z
	local tx = 2 * omt * (p1x - p0x) + 2 * t * (p2x - p1x)
	local tz = 2 * omt * (p1z - p0z) + 2 * t * (p2z - p1z)
	if tx * tx + tz * tz < 1e-8 then
		tx = outDx
		tz = outDz
	end
	local yaw = math.atan2(-tx, -tz)
	return x, z, yaw
end

function PlayerScaleRules.vehicleFitsLane(vehicleWidth: number, layout: RoadLayout): (boolean, number, number)
	if layout.lanes <= 0 then
		return false, 0, 0
	end
	local halfW = vehicleWidth * 0.5
	local roadHalf = layout.roadWidth * 0.5
	if layout.lanes == 1 or layout.laneOffset <= 0 then
		local clear = roadHalf - halfW
		return clear >= 0, clear, clear
	end
	local medianHalf = layout.medianWidth * 0.5
	local innerClearance = (layout.laneOffset - halfW) - medianHalf
	local curbClearance = roadHalf - (layout.laneOffset + halfW)
	local fits = innerClearance >= 0 and curbClearance >= 0
	return fits, innerClearance, curbClearance
end

return table.freeze(PlayerScaleRules)
