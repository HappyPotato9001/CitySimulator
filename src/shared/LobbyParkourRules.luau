--!strict
--[[
	Pure geometry, reachability physics, and formatting rules for Lobby parkour courses.
	Zero Roblox APIs so Lune tests validate directly alongside PlayerScaleRules.
]]

local LobbyParkourRules = {}

export type PlatformRole = "start" | "step" | "checkpoint" | "finish"

export type PlatformSpec = {
	id: string,
	stage: number,
	role: PlatformRole,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
}

export type CourseSpec = {
	id: string,
	modelName: string,
	title: string,
	boardX: number,
	boardY: number,
	boardZ: number,
	checkpointPostX: number,
	checkpointPostY: number,
	checkpointPostZ: number,
	accentR: number,
	accentG: number,
	accentB: number,
	platforms: { PlatformSpec },
}

export type BouncePadSpec = {
	id: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	boost: number,
}

export type WarmupPillarSpec = {
	id: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
}

local GRAVITY = 196.2

-- Original SE courtyard course (kept as PLATFORMS for back-compat)
local SKYLINE_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = 23.0, y = 0.4, z = 36.0, sx = 6.0, sy = 0.5, sz = 5.0 },
	{ id = "Step_1", stage = 1, role = "step", x = 29.5, y = 1.8, z = 36.0, sx = 4.2, sy = 0.6, sz = 4.2 },
	{ id = "Step_2", stage = 2, role = "step", x = 35.5, y = 3.2, z = 36.5, sx = 4.0, sy = 0.6, sz = 4.0 },
	{ id = "Step_3", stage = 3, role = "step", x = 41.2, y = 4.6, z = 38.2, sx = 3.8, sy = 0.6, sz = 3.8 },
	{ id = "Step_4", stage = 4, role = "step", x = 44.2, y = 5.9, z = 42.5, sx = 3.6, sy = 0.6, sz = 3.6 },
	{ id = "CheckpointPad", stage = 5, role = "checkpoint", x = 44.2, y = 7.2, z = 48.2, sx = 5.4, sy = 0.7, sz = 5.2 },
	{ id = "Step_6", stage = 6, role = "step", x = 39.0, y = 8.6, z = 50.2, sx = 3.4, sy = 0.6, sz = 3.4 },
	{ id = "Step_7", stage = 7, role = "step", x = 33.8, y = 10.0, z = 49.4, sx = 3.2, sy = 0.6, sz = 3.2 },
	{ id = "Step_8", stage = 8, role = "step", x = 28.8, y = 11.4, z = 50.6, sx = 3.2, sy = 0.6, sz = 3.2 },
	{ id = "Step_9", stage = 9, role = "step", x = 24.2, y = 12.7, z = 48.6, sx = 3.4, sy = 0.6, sz = 3.4 },
	{ id = "FinishPad", stage = 10, role = "finish", x = 24.2, y = 14.0, z = 42.4, sx = 6.6, sy = 0.8, sz = 6.2 },
}

-- NE harbor climb — kept east of Grand Central (terminal X ±24, Z ≈ -46.5)
local HARBOR_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = 36.0, y = 0.4, z = -34.0, sx = 5.8, sy = 0.5, sz = 5.0 },
	{ id = "Step_1", stage = 1, role = "step", x = 40.8, y = 1.7, z = -35.2, sx = 4.0, sy = 0.55, sz = 4.0 },
	{ id = "Step_2", stage = 2, role = "step", x = 44.8, y = 3.1, z = -38.0, sx = 3.8, sy = 0.55, sz = 3.8 },
	{ id = "Step_3", stage = 3, role = "step", x = 47.2, y = 4.5, z = -42.0, sx = 3.6, sy = 0.55, sz = 3.6 },
	{ id = "Step_4", stage = 4, role = "step", x = 46.4, y = 5.9, z = -46.4, sx = 3.5, sy = 0.55, sz = 3.5 },
	{ id = "CheckpointPad", stage = 5, role = "checkpoint", x = 42.0, y = 7.3, z = -49.6, sx = 5.0, sy = 0.7, sz = 4.8 },
	{ id = "Step_6", stage = 6, role = "step", x = 37.2, y = 8.7, z = -48.0, sx = 3.3, sy = 0.55, sz = 3.3 },
	{ id = "Step_7", stage = 7, role = "step", x = 33.4, y = 10.1, z = -45.0, sx = 3.2, sy = 0.55, sz = 3.2 },
	{ id = "Step_8", stage = 8, role = "step", x = 31.2, y = 11.5, z = -40.8, sx = 3.2, sy = 0.55, sz = 3.2 },
	{ id = "FinishPad", stage = 9, role = "finish", x = 32.0, y = 12.9, z = -35.6, sx = 6.2, sy = 0.75, sz = 5.8 },
}

-- NW sprint zig-zag — kept west of Grand Central
local SPRINT_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = -36.0, y = 0.4, z = -34.0, sx = 5.6, sy = 0.5, sz = 4.8 },
	{ id = "Step_1", stage = 1, role = "step", x = -40.6, y = 1.5, z = -35.4, sx = 3.8, sy = 0.5, sz = 3.8 },
	{ id = "Step_2", stage = 2, role = "step", x = -44.4, y = 2.7, z = -38.2, sx = 3.5, sy = 0.5, sz = 3.5 },
	{ id = "Step_3", stage = 3, role = "step", x = -47.0, y = 3.9, z = -42.0, sx = 3.4, sy = 0.5, sz = 3.4 },
	{ id = "Step_4", stage = 4, role = "step", x = -45.8, y = 5.1, z = -46.4, sx = 3.3, sy = 0.5, sz = 3.3 },
	{ id = "CheckpointPad", stage = 5, role = "checkpoint", x = -41.0, y = 6.4, z = -49.4, sx = 4.8, sy = 0.65, sz = 4.6 },
	{ id = "Step_6", stage = 6, role = "step", x = -36.4, y = 7.7, z = -47.6, sx = 3.2, sy = 0.5, sz = 3.2 },
	{ id = "Step_7", stage = 7, role = "step", x = -33.0, y = 9.0, z = -44.0, sx = 3.1, sy = 0.5, sz = 3.1 },
	{ id = "Step_8", stage = 8, role = "step", x = -31.4, y = 10.3, z = -39.6, sx = 3.2, sy = 0.5, sz = 3.2 },
	{ id = "FinishPad", stage = 9, role = "finish", x = -32.2, y = 11.6, z = -34.8, sx = 5.8, sy = 0.7, sz = 5.4 },
}

LobbyParkourRules.COURSES = {
	{
		id = "Skyline",
		modelName = "MiniParkour",
		title = "SKYLINE MINI PARKOUR · 10 STAGES",
		boardX = 23.0,
		boardY = 2.6,
		boardZ = 32.2,
		checkpointPostX = 18.6,
		checkpointPostY = 1.2,
		checkpointPostZ = 36.0,
		accentR = 240,
		accentG = 184,
		accentB = 72,
		platforms = SKYLINE_PLATFORMS,
	},
	{
		id = "Harbor",
		modelName = "HarborClimb",
		title = "HARBOR CLIMB · SEA OVERLOOK",
		boardX = 36.0,
		boardY = 2.6,
		boardZ = -29.8,
		checkpointPostX = 31.2,
		checkpointPostY = 1.2,
		checkpointPostZ = -34.0,
		accentR = 72,
		accentG = 196,
		accentB = 210,
		platforms = HARBOR_PLATFORMS,
	},
	{
		id = "Sprint",
		modelName = "SprintZigZag",
		title = "FOUNDRY SPRINT · ZIG-ZAG",
		boardX = -36.0,
		boardY = 2.6,
		boardZ = -29.8,
		checkpointPostX = -31.0,
		checkpointPostY = 1.2,
		checkpointPostZ = -34.0,
		accentR = 168,
		accentG = 112,
		accentB = 232,
		platforms = SPRINT_PLATFORMS,
	},
} :: { CourseSpec }

-- Back-compat alias used by older tests / callers
LobbyParkourRules.PLATFORMS = SKYLINE_PLATFORMS

-- Central plaza bounce pads (fun lobby toys, not timed courses)
LobbyParkourRules.BOUNCE_PADS = {
	{ id = "Bounce_East", x = 12.5, y = 0.35, z = 6.0, sx = 4.2, sy = 0.4, sz = 4.2, boost = 72 },
	{ id = "Bounce_West", x = -12.5, y = 0.35, z = 6.0, sx = 4.2, sy = 0.4, sz = 4.2, boost = 72 },
	{ id = "Bounce_North", x = 0.0, y = 0.35, z = -18.5, sx = 5.0, sy = 0.4, sz = 4.0, boost = 78 },
} :: { BouncePadSpec }

-- Free-roam warmup pillars near Welcome Arch (no timer)
LobbyParkourRules.WARMUP_PILLARS = {
	{ id = "Warmup_1", x = 8.5, y = 1.1, z = 38.5, sx = 3.6, sy = 1.8, sz = 3.6 },
	{ id = "Warmup_2", x = 14.0, y = 2.4, z = 40.2, sx = 3.2, sy = 1.6, sz = 3.2 },
	{ id = "Warmup_3", x = 18.2, y = 3.6, z = 42.5, sx = 3.0, sy = 1.5, sz = 3.0 },
	{ id = "Warmup_4", x = -8.5, y = 1.1, z = 38.5, sx = 3.6, sy = 1.8, sz = 3.6 },
	{ id = "Warmup_5", x = -14.0, y = 2.4, z = 40.2, sx = 3.2, sy = 1.6, sz = 3.2 },
	{ id = "Warmup_6", x = -18.2, y = 3.6, z = 42.5, sx = 3.0, sy = 1.5, sz = 3.0 },
} :: { WarmupPillarSpec }

local function cleanNum(n: any, fallback: number): number
	if typeof(n) ~= "number" or n ~= n or math.abs(n) == math.huge then
		return fallback
	end
	return n
end

function LobbyParkourRules.maxJumpHeight(jumpPower: number): number
	local jp = math.max(0, cleanNum(jumpPower, 39))
	return (jp * jp) / (2 * GRAVITY)
end

function LobbyParkourRules.edgeGapXZ(a: PlatformSpec, b: PlatformSpec): number
	local dx = math.max(0, math.abs(b.x - a.x) - (a.sx + b.sx) / 2)
	local dz = math.max(0, math.abs(b.z - a.z) - (a.sz + b.sz) / 2)
	return math.sqrt(dx * dx + dz * dz)
end

function LobbyParkourRules.verticalRise(a: PlatformSpec, b: PlatformSpec): number
	return (b.y + b.sy / 2) - (a.y + a.sy / 2)
end

function LobbyParkourRules.isStepReachable(
	a: PlatformSpec,
	b: PlatformSpec,
	walkSpeed: number,
	jumpPower: number
): boolean
	local ws = math.max(0, cleanNum(walkSpeed, 11.2))
	local jp = math.max(0, cleanNum(jumpPower, 39))
	local maxRise = LobbyParkourRules.maxJumpHeight(jp) * 0.72
	local maxHoriz = ws * (2 * jp / GRAVITY) * 0.72
	local rise = LobbyParkourRules.verticalRise(a, b)
	local gap = LobbyParkourRules.edgeGapXZ(a, b)
	return rise <= maxRise and gap <= maxHoriz
end

function LobbyParkourRules.formatTime(seconds: number): string
	local t = math.max(0, cleanNum(seconds, 0))
	return string.format("%.2fs", t)
end

function LobbyParkourRules.getCourse(id: string): CourseSpec?
	for _, course in LobbyParkourRules.COURSES do
		if course.id == id then
			return course
		end
	end
	return nil
end

return table.freeze(LobbyParkourRules)
