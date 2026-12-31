--!strict
--[[
	Pure geometry, reachability physics, and formatting rules for Lobby parkour courses.
	Zero Roblox APIs so Lune tests validate directly alongside PlayerScaleRules.
]]

local LobbyParkourRules = {}

export type PlatformRole = "start" | "step" | "checkpoint" | "finish"

export type MedalTier = "Gold" | "Silver" | "Bronze" | "None"

export type MotionSpec = {
	axis: "x" | "y" | "z",
	amp: number,
	freq: number,
	phase: number,
}

export type BlinkSpec = {
	period: number,
	duty: number,
	phase: number,
}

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
	motion: MotionSpec?,
	blink: BlinkSpec?,
}

export type CourseSpec = {
	id: string,
	modelName: string,
	title: string,
	difficulty: string,
	boardX: number,
	boardY: number,
	boardZ: number,
	checkpointPostX: number,
	checkpointPostY: number,
	checkpointPostZ: number,
	accentR: number,
	accentG: number,
	accentB: number,
	goldTime: number,
	silverTime: number,
	bronzeTime: number,
	platforms: { PlatformSpec },
}

export type SpeedPadSpec = {
	id: string,
	x: number,
	y: number,
	z: number,
	sx: number,
	sy: number,
	sz: number,
	speedMult: number,
	duration: number,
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

-- Hard SE courtyard course (kept as PLATFORMS for back-compat; 11 pads inside X[18,50], Z[32,55])
local SKYLINE_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = 23.0, y = 0.4, z = 36.0, sx = 5.6, sy = 0.5, sz = 4.6 },
	{ id = "Step_1", stage = 1, role = "step", x = 29.2, y = 2.1, z = 35.5, sx = 3.0, sy = 0.55, sz = 3.0 },
	{ id = "Step_2", stage = 2, role = "step", x = 34.6, y = 3.9, z = 36.8, sx = 2.6, sy = 0.55, sz = 2.6 },
	{ id = "Step_3", stage = 3, role = "step", x = 39.4, y = 5.7, z = 38.8, sx = 2.4, sy = 0.55, sz = 2.4 },
	{
		id = "Step_4",
		stage = 4,
		role = "step",
		x = 43.0,
		y = 7.5,
		z = 42.2,
		sx = 2.4,
		sy = 0.55,
		sz = 2.4,
		motion = { axis = "x", amp = 2.0, freq = 1.4, phase = 0 },
	},
	{ id = "CheckpointPad", stage = 5, role = "checkpoint", x = 44.0, y = 9.3, z = 47.4, sx = 4.8, sy = 0.7, sz = 4.6 },
	{
		id = "Step_6",
		stage = 6,
		role = "step",
		x = 38.8,
		y = 11.1,
		z = 50.0,
		sx = 2.4,
		sy = 0.55,
		sz = 2.4,
		blink = { period = 3.2, duty = 0.65, phase = 0 },
	},
	{
		id = "Step_7",
		stage = 7,
		role = "step",
		x = 33.8,
		y = 12.9,
		z = 49.0,
		sx = 2.2,
		sy = 0.55,
		sz = 2.2,
		motion = { axis = "z", amp = 2.1, freq = 1.6, phase = 1.2 },
	},
	{
		id = "Step_8",
		stage = 8,
		role = "step",
		x = 29.0,
		y = 14.7,
		z = 50.4,
		sx = 2.2,
		sy = 0.55,
		sz = 2.2,
		blink = { period = 3.0, duty = 0.62, phase = 1.4 },
	},
	{ id = "Step_9", stage = 9, role = "step", x = 24.6, y = 16.4, z = 48.2, sx = 1.7, sy = 0.55, sz = 3.4 },
	{ id = "FinishPad", stage = 10, role = "finish", x = 24.2, y = 18.0, z = 42.2, sx = 6.2, sy = 0.8, sz = 5.6 },
}

-- NE harbor tower climb (12 stages, east of Grand Central X >= 26)
local HARBOR_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = 36.0, y = 0.4, z = -34.0, sx = 5.4, sy = 0.5, sz = 4.6 },
	{ id = "Step_1", stage = 1, role = "step", x = 41.0, y = 2.1, z = -35.2, sx = 2.8, sy = 0.55, sz = 2.8 },
	{ id = "Step_2", stage = 2, role = "step", x = 45.4, y = 3.9, z = -38.0, sx = 2.4, sy = 0.55, sz = 2.4 },
	{ id = "Step_3", stage = 3, role = "step", x = 47.8, y = 5.7, z = -42.2, sx = 2.2, sy = 0.55, sz = 2.2 },
	{
		id = "Step_4",
		stage = 4,
		role = "step",
		x = 46.6,
		y = 7.5,
		z = -46.6,
		sx = 2.4,
		sy = 0.55,
		sz = 2.4,
		motion = { axis = "y", amp = 1.3, freq = 1.35, phase = 0 },
	},
	{
		id = "CheckpointPad",
		stage = 5,
		role = "checkpoint",
		x = 41.8,
		y = 9.4,
		z = -49.6,
		sx = 4.6,
		sy = 0.7,
		sz = 4.4,
	},
	{
		id = "Step_6",
		stage = 6,
		role = "step",
		x = 36.4,
		y = 11.3,
		z = -48.0,
		sx = 2.3,
		sy = 0.55,
		sz = 2.3,
		blink = { period = 3.0, duty = 0.62, phase = 0 },
	},
	{
		id = "Step_7",
		stage = 7,
		role = "step",
		x = 32.4,
		y = 13.1,
		z = -44.6,
		sx = 2.2,
		sy = 0.55,
		sz = 2.2,
		motion = { axis = "x", amp = 2.0, freq = 1.6, phase = 0.6 },
	},
	{
		id = "Step_8",
		stage = 8,
		role = "step",
		x = 29.2,
		y = 14.9,
		z = -40.4,
		sx = 2.1,
		sy = 0.55,
		sz = 2.1,
		blink = { period = 2.8, duty = 0.60, phase = 1.1 },
	},
	{ id = "Step_9", stage = 9, role = "step", x = 28.2, y = 16.7, z = -35.8, sx = 2.0, sy = 0.55, sz = 2.0 },
	{
		id = "Step_10",
		stage = 10,
		role = "step",
		x = 31.8,
		y = 18.4,
		z = -32.4,
		sx = 2.0,
		sy = 0.55,
		sz = 2.0,
		blink = { period = 2.7, duty = 0.58, phase = 0.4 },
	},
	{ id = "Step_11", stage = 11, role = "step", x = 36.0, y = 19.6, z = -33.0, sx = 3.2, sy = 0.55, sz = 1.6 },
	{ id = "FinishPad", stage = 12, role = "finish", x = 35.8, y = 20.6, z = -38.2, sx = 5.8, sy = 0.8, sz = 5.4 },
}

-- NW Foundry Sprint (12 stages, west of Grand Central X <= -26)
local SPRINT_PLATFORMS: { PlatformSpec } = {
	{ id = "StartPad", stage = 0, role = "start", x = -36.0, y = 0.4, z = -34.0, sx = 5.4, sy = 0.5, sz = 4.6 },
	{ id = "Step_1", stage = 1, role = "step", x = -41.0, y = 2.0, z = -35.2, sx = 2.6, sy = 0.5, sz = 2.6 },
	{ id = "Step_2", stage = 2, role = "step", x = -45.4, y = 3.7, z = -38.0, sx = 2.4, sy = 0.5, sz = 2.4 },
	{
		id = "Step_3",
		stage = 3,
		role = "step",
		x = -47.6,
		y = 5.4,
		z = -42.2,
		sx = 2.2,
		sy = 0.5,
		sz = 2.2,
		motion = { axis = "x", amp = 1.8, freq = 1.7, phase = 0 },
	},
	{ id = "Step_4", stage = 4, role = "step", x = -46.2, y = 7.1, z = -46.4, sx = 2.2, sy = 0.5, sz = 2.2 },
	{
		id = "CheckpointPad",
		stage = 5,
		role = "checkpoint",
		x = -41.2,
		y = 8.9,
		z = -49.4,
		sx = 4.6,
		sy = 0.65,
		sz = 4.4,
	},
	{
		id = "Step_6",
		stage = 6,
		role = "step",
		x = -36.0,
		y = 10.7,
		z = -47.8,
		sx = 2.2,
		sy = 0.5,
		sz = 2.2,
		blink = { period = 2.8, duty = 0.60, phase = 0 },
	},
	{
		id = "Step_7",
		stage = 7,
		role = "step",
		x = -32.2,
		y = 12.4,
		z = -44.4,
		sx = 2.0,
		sy = 0.5,
		sz = 2.0,
		blink = { period = 2.8, duty = 0.60, phase = 1.4 },
	},
	{
		id = "Step_8",
		stage = 8,
		role = "step",
		x = -29.2,
		y = 14.1,
		z = -40.2,
		sx = 2.0,
		sy = 0.5,
		sz = 2.0,
		motion = { axis = "z", amp = 2.0, freq = 1.8, phase = 0.8 },
	},
	{ id = "Step_9", stage = 9, role = "step", x = -28.4, y = 15.8, z = -35.8, sx = 1.9, sy = 0.5, sz = 1.9 },
	{
		id = "Step_10",
		stage = 10,
		role = "step",
		x = -32.0,
		y = 17.4,
		z = -32.6,
		sx = 1.9,
		sy = 0.5,
		sz = 1.9,
		blink = { period = 2.6, duty = 0.56, phase = 0.5 },
	},
	{ id = "Step_11", stage = 11, role = "step", x = -36.0, y = 18.6, z = -33.2, sx = 3.2, sy = 0.5, sz = 1.6 },
	{ id = "FinishPad", stage = 12, role = "finish", x = -35.8, y = 19.6, z = -38.2, sx = 5.6, sy = 0.75, sz = 5.2 },
}

LobbyParkourRules.COURSES = {
	{
		id = "Skyline",
		modelName = "MiniParkour",
		title = "SKYLINE GAUNTLET · HARD (10 STAGES)",
		difficulty = "HARD",
		boardX = 23.0,
		boardY = 2.6,
		boardZ = 32.2,
		checkpointPostX = 18.6,
		checkpointPostY = 1.2,
		checkpointPostZ = 36.0,
		accentR = 240,
		accentG = 184,
		accentB = 72,
		goldTime = 16,
		silverTime = 24,
		bronzeTime = 36,
		platforms = SKYLINE_PLATFORMS,
	},
	{
		id = "Harbor",
		modelName = "HarborClimb",
		title = "HARBOR ASCENT · VERY HARD (12 STAGES)",
		difficulty = "VERY HARD",
		boardX = 36.0,
		boardY = 2.6,
		boardZ = -29.8,
		checkpointPostX = 31.2,
		checkpointPostY = 1.2,
		checkpointPostZ = -34.0,
		accentR = 72,
		accentG = 196,
		accentB = 210,
		goldTime = 18,
		silverTime = 26,
		bronzeTime = 38,
		platforms = HARBOR_PLATFORMS,
	},
	{
		id = "Sprint",
		modelName = "SprintZigZag",
		title = "FOUNDRY EXPERT · 12 STAGES",
		difficulty = "EXPERT",
		boardX = -36.0,
		boardY = 2.6,
		boardZ = -29.8,
		checkpointPostX = -31.0,
		checkpointPostY = 1.2,
		checkpointPostZ = -34.0,
		accentR = 168,
		accentG = 112,
		accentB = 232,
		goldTime = 16,
		silverTime = 24,
		bronzeTime = 36,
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

-- Promenade speed boost strips
LobbyParkourRules.SPEED_PADS = {
	{ id = "Speed_East", x = 22.0, y = 0.24, z = 0.0, sx = 5.5, sy = 0.22, sz = 3.2, speedMult = 1.45, duration = 3.0 },
	{
		id = "Speed_West",
		x = -22.0,
		y = 0.24,
		z = 0.0,
		sx = 5.5,
		sy = 0.22,
		sz = 3.2,
		speedMult = 1.45,
		duration = 3.0,
	},
} :: { SpeedPadSpec }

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

function LobbyParkourRules.medalForTime(courseId: string, seconds: number): MedalTier
	if typeof(seconds) ~= "number" or seconds ~= seconds or math.abs(seconds) == math.huge or seconds <= 0 then
		return "None"
	end
	local course = LobbyParkourRules.getCourse(courseId)
	if not course then
		return "None"
	end
	if seconds <= course.goldTime then
		return "Gold"
	elseif seconds <= course.silverTime then
		return "Silver"
	elseif seconds <= course.bronzeTime then
		return "Bronze"
	end
	return "None"
end

function LobbyParkourRules.courseStageCount(courseId: string): number
	local course = LobbyParkourRules.getCourse(courseId)
	if not course then
		return 0
	end
	local maxStage = 0
	for _, plat in course.platforms do
		if plat.stage > maxStage then
			maxStage = plat.stage
		end
	end
	return maxStage
end

function LobbyParkourRules.sampleMotionOffset(spec: PlatformSpec, t: number): (number, number, number)
	local m = spec.motion
	if not m then
		return 0, 0, 0
	end
	local timeSec = cleanNum(t, 0)
	local delta = math.sin(timeSec * m.freq + m.phase) * m.amp
	if m.axis == "x" then
		return delta, 0, 0
	elseif m.axis == "y" then
		return 0, delta, 0
	end
	return 0, 0, delta
end

function LobbyParkourRules.blinkState(spec: PlatformSpec, t: number): "solid" | "warning" | "gone"
	local b = spec.blink
	if not b or b.period <= 0 then
		return "solid"
	end
	local u = ((cleanNum(t, 0) + b.phase) % b.period) / b.period
	if u < 0 then
		u += 1
	end
	if u >= b.duty then
		return "gone"
	elseif u >= math.max(0, b.duty - 0.18) then
		return "warning"
	end
	return "solid"
end

return table.freeze(LobbyParkourRules)
