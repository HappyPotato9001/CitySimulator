--!strict
--[[
	Pure rules for Camera Presets, Photo Mode state, FOV clamping, bookmarks, and postcard formatting.
	Zero Roblox APIs so Lune can test directly.
]]

local CameraPresetRules = {}

export type PresetId = "Overview" | "Skyline" | "Street" | "TopDown" | "Railfan" | "Harbor" | "TransitHub"

export type CameraPreset = {
	id: PresetId,
	label: string,
	description: string,
	pitchRad: number,
	distance: number,
	fov: number,
}

export type CameraBookmark = {
	label: string,
	focusX: number,
	focusZ: number,
	yaw: number,
	pitch: number,
	distance: number,
	fov: number?,
}

export type PhotoState = {
	active: boolean,
	fov: number,
	autoOrbit: boolean,
	orbitSpeedRad: number,
	letterbox: boolean,
	showPostcard: boolean,
	hideControls: boolean,
	activePreset: PresetId?,
}

export type PostcardInfo = {
	title: string,
	subtitle: string,
}

CameraPresetRules.MIN_FOV = 30
CameraPresetRules.MAX_FOV = 85
CameraPresetRules.DEFAULT_FOV = 58
CameraPresetRules.FOV_STEP = 5
CameraPresetRules.DEFAULT_ORBIT_SPEED = 0.16
CameraPresetRules.MAX_BOOKMARKS = 6
CameraPresetRules.LETTERBOX_RATIO = 0.085

local PRESETS: { CameraPreset } = {
	{
		id = "Overview",
		label = "Overview",
		description = "Balanced city overview",
		pitchRad = math.rad(45),
		distance = 420,
		fov = 58,
	},
	{
		id = "Skyline",
		label = "Skyline",
		description = "Low dramatic skyline angle",
		pitchRad = math.rad(22),
		distance = 260,
		fov = 46,
	},
	{
		id = "Street",
		label = "Street",
		description = "Close neighborhood street view",
		pitchRad = math.rad(26),
		distance = 85,
		fov = 66,
	},
	{
		id = "TopDown",
		label = "Top-Down",
		description = "Overhead grid planning view",
		pitchRad = math.rad(80),
		distance = 540,
		fov = 50,
	},
	{
		id = "Railfan",
		label = "Railfan",
		description = "Low trackside framing for passing trains",
		pitchRad = math.rad(20),
		distance = 95,
		fov = 44,
	},
	{
		id = "Harbor",
		label = "Harbor",
		description = "Wide coastal bay establishing shot",
		pitchRad = math.rad(28),
		distance = 620,
		fov = 54,
	},
	{
		id = "TransitHub",
		label = "Transit Hub",
		description = "Elevated angle over stations and avenues",
		pitchRad = math.rad(38),
		distance = 210,
		fov = 52,
	},
}

local function isFinite(n: any): boolean
	return typeof(n) == "number" and n == n and math.abs(n) ~= math.huge
end

local function formatIntegerWithCommas(n: number): string
	local rounded = math.max(0, math.floor(n + 0.5))
	local s = tostring(rounded)
	local out = ""
	while #s > 3 do
		out = "," .. string.sub(s, -3) .. out
		s = string.sub(s, 1, -4)
	end
	return s .. out
end

function CameraPresetRules.getPresets(): { CameraPreset }
	return PRESETS
end

function CameraPresetRules.getPreset(id: string): CameraPreset?
	for _, preset in PRESETS do
		if preset.id == id then
			return preset
		end
	end
	return nil
end

function CameraPresetRules.clampFov(fov: number): number
	if not isFinite(fov) then
		return CameraPresetRules.DEFAULT_FOV
	end
	return math.clamp(math.floor(fov + 0.5), CameraPresetRules.MIN_FOV, CameraPresetRules.MAX_FOV)
end

function CameraPresetRules.stepFov(current: number, delta: number): number
	local base = CameraPresetRules.clampFov(current)
	local step = if isFinite(delta) then delta else 0
	return CameraPresetRules.clampFov(base + step)
end

function CameraPresetRules.defaultPhotoState(): PhotoState
	return {
		active = false,
		fov = CameraPresetRules.DEFAULT_FOV,
		autoOrbit = false,
		orbitSpeedRad = CameraPresetRules.DEFAULT_ORBIT_SPEED,
		letterbox = true,
		showPostcard = true,
		hideControls = false,
		activePreset = nil,
	}
end

function CameraPresetRules.stepAutoOrbit(
	yaw: number,
	dt: number,
	active: boolean,
	autoOrbit: boolean,
	reducedMotion: boolean,
	speedRad: number?
): number
	if not isFinite(yaw) then
		return 0
	end
	if not active or not autoOrbit or reducedMotion then
		return yaw
	end
	if not isFinite(dt) or dt <= 0 then
		return yaw
	end
	local speed = if speedRad ~= nil and isFinite(speedRad) then speedRad else CameraPresetRules.DEFAULT_ORBIT_SPEED
	return yaw + dt * speed
end

function CameraPresetRules.makeBookmark(
	slot: number,
	focusX: number,
	focusZ: number,
	yaw: number,
	pitch: number,
	distance: number,
	fov: number?
): CameraBookmark?
	if not isFinite(slot) or slot ~= math.floor(slot) then
		return nil
	end
	if slot < 1 or slot > CameraPresetRules.MAX_BOOKMARKS then
		return nil
	end
	if
		not isFinite(focusX)
		or not isFinite(focusZ)
		or not isFinite(yaw)
		or not isFinite(pitch)
		or not isFinite(distance)
	then
		return nil
	end
	local clampedFov: number? = if fov ~= nil and isFinite(fov) then CameraPresetRules.clampFov(fov) else nil
	return {
		label = "View " .. tostring(slot),
		focusX = focusX,
		focusZ = focusZ,
		yaw = yaw,
		pitch = pitch,
		distance = distance,
		fov = clampedFov,
	}
end

function CameraPresetRules.formatPostcard(
	cityName: string?,
	population: number?,
	levelName: string?,
	seasonName: string?,
	day: number?
): PostcardInfo
	local trimmedName = if typeof(cityName) == "string" then string.match(cityName, "^%s*(.-)%s*$") or "" else ""
	local title = if trimmedName ~= "" then trimmedName else "New City"

	local popValue = if isFinite(population) then population :: number else 0
	local popText = formatIntegerWithCommas(popValue) .. " residents"

	local parts: { string } = { popText }
	if typeof(levelName) == "string" then
		local trimmedLevel = string.match(levelName, "^%s*(.-)%s*$") or ""
		if trimmedLevel ~= "" then
			table.insert(parts, trimmedLevel)
		end
	end
	if typeof(seasonName) == "string" then
		local trimmedSeason = string.match(seasonName, "^%s*(.-)%s*$") or ""
		if trimmedSeason ~= "" then
			table.insert(parts, trimmedSeason)
		end
	end
	local dayNumber = if isFinite(day) then math.max(1, math.floor(day :: number)) else 1
	table.insert(parts, "Day " .. tostring(dayNumber))

	return {
		title = title,
		subtitle = table.concat(parts, " · "),
	}
end

function CameraPresetRules.isCinematicFov(fov: number): boolean
	return isFinite(fov) and fov <= 48
end

function CameraPresetRules.formatBookmarkSummary(bookmark: CameraBookmark): string
	local lbl = if typeof(bookmark.label) == "string" and bookmark.label ~= "" then bookmark.label else "Saved View"
	local dist = if isFinite(bookmark.distance) then math.floor(bookmark.distance + 0.5) else 0
	return string.format("%s (%d st)", lbl, dist)
end

return CameraPresetRules
