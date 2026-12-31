--!strict
--[[
	Smooth orbit / pan / zoom city camera (CS2-like).
	RMB orbit · MMB pan · zoom-to-cursor · FOV + soft auto-tilt by distance.
	Ignores input while typing in TextBoxes.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Keybinds = require(script.Parent.Keybinds)
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local CameraPresetRules = require(ReplicatedStorage.Shared.CameraPresetRules)

local CameraController = {}

local player = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local focus = Vector3.new(0, Config.MAP_HEIGHT, 0)
local targetFocus = focus
local yaw = 0
local targetYaw = 0
local pitch = Config.CAMERA_DEFAULT_PITCH
local targetPitch = pitch
local distance = Config.CAMERA_DEFAULT_DISTANCE
local targetDistance = distance

local rotating = false
local panning = false
local lastMousePos: Vector2? = nil
local keysDown: { [Enum.KeyCode]: boolean } = {}
local enabled = true

local halfMap = GridUtil.mapHalfStuds()
local bound = halfMap + Config.CAMERA_BOUNDS_PADDING
local speedMult = 1
local reducedMotion = false
local userInteracted = false
local touchPanEnabled = true
local cityReady = false
local edgePanArmed = false
local pitchUserLockedUntil = 0
local fovOverride: number? = nil
local photoModeActive = false
local autoOrbit = false

function CameraController.setCityReady(value: boolean)
	if value == cityReady then
		return
	end
	cityReady = value
	edgePanArmed = false
	if value and enabled then
		focus = Vector3.new(0, Config.MAP_HEIGHT, 0)
		targetFocus = focus
	end
end

function CameraController.setTouchPanEnabled(value: boolean)
	touchPanEnabled = value
end

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function clampFocusVec(v: Vector3): Vector3
	return Vector3.new(math.clamp(v.X, -bound, bound), Config.MAP_HEIGHT, math.clamp(v.Z, -bound, bound))
end

local function zoomAlpha(dist: number): number
	local minD = Config.CAMERA_MIN_DISTANCE
	local maxD = Config.CAMERA_MAX_DISTANCE
	return math.clamp((dist - minD) / math.max(maxD - minD, 1), 0, 1)
end

local function applyCamera()
	if not enabled then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local offset = CFrame.fromEulerAnglesYXZ(-pitch, yaw, 0) * Vector3.new(0, 0, distance)
	local camPos = focus + offset
	camera.CFrame = CFrame.lookAt(camPos, focus)
	local a = zoomAlpha(distance)
	local fovNear = Config.CAMERA_FOV_NEAR or 68
	local fovFar = Config.CAMERA_FOV_FAR or 52
	camera.FieldOfView = if fovOverride ~= nil then fovOverride else (fovNear + (fovFar - fovNear) * a)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function panByMouseDelta(dx: number, dy: number)
	local forward = Vector3.new(-math.sin(targetYaw), 0, -math.cos(targetYaw))
	local right = Vector3.new(math.cos(targetYaw), 0, -math.sin(targetYaw))
	local scale = targetDistance / math.max(camera.ViewportSize.Y, 1)
	targetFocus = clampFocusVec(targetFocus - (right * dx - forward * dy) * scale)
end

function CameraController.init()
	camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	applyCamera()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or isTyping() or Keybinds.isCapturing() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rotating = true
			lastMousePos = UserInputService:GetMouseLocation()
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			panning = true
			lastMousePos = UserInputService:GetMouseLocation()
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			keysDown[input.KeyCode] = true
			if
				Keybinds.matches("forward", input.KeyCode)
				or Keybinds.matches("back", input.KeyCode)
				or Keybinds.matches("left", input.KeyCode)
				or Keybinds.matches("right", input.KeyCode)
			then
				userInteracted = true
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			rotating = false
			if not panning then
				lastMousePos = nil
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			panning = false
			if not rotating then
				lastMousePos = nil
			end
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			keysDown[input.KeyCode] = nil
		end
	end)

	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(keysDown)
		edgePanArmed = false
		rotating = false
		panning = false
		lastMousePos = nil
	end)
	UserInputService.InputChanged:Connect(function(input, processed)
		if isTyping() then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseWheel and not processed then
			userInteracted = true
			local step = math.max(Config.CAMERA_ZOOM_SPEED, targetDistance * 0.14)
			local delta = -input.Position.Z * step
			local prevDistance = targetDistance
			targetDistance = math.clamp(targetDistance + delta, Config.CAMERA_MIN_DISTANCE, Config.CAMERA_MAX_DISTANCE)
			-- Zoom toward ground under cursor (CS2-style), mostly when zooming in
			local zoomedIn = targetDistance < prevDistance
			if zoomedIn and math.abs(targetDistance - prevDistance) > 0.5 then
				local mouse = UserInputService:GetMouseLocation()
				local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
				local params = RaycastParams.new()
				params.FilterType = Enum.RaycastFilterType.Exclude
				params.FilterDescendantsInstances = {}
				local hit = Workspace:Raycast(ray.Origin, ray.Direction * 8000, params)
				local world = if hit then hit.Position else (ray.Origin + ray.Direction * math.min(prevDistance, 1200))
				local pull = math.clamp((prevDistance - targetDistance) / math.max(prevDistance, 1), 0.08, 0.45)
				targetFocus = clampFocusVec(targetFocus:Lerp(Vector3.new(world.X, Config.MAP_HEIGHT, world.Z), pull))
			end
		elseif rotating and input.UserInputType == Enum.UserInputType.MouseMovement then
			local pos = UserInputService:GetMouseLocation()
			if lastMousePos then
				local dx = pos.X - lastMousePos.X
				local dy = pos.Y - lastMousePos.Y
				if math.abs(dx) + math.abs(dy) > 2 then
					userInteracted = true
					pitchUserLockedUntil = os.clock() + 1.6
				end
				targetYaw -= dx * Config.CAMERA_ROTATE_SPEED
				targetPitch = math.clamp(
					targetPitch + dy * Config.CAMERA_ROTATE_SPEED,
					Config.CAMERA_MIN_PITCH,
					Config.CAMERA_MAX_PITCH
				)
			end
			lastMousePos = pos
		elseif panning and input.UserInputType == Enum.UserInputType.MouseMovement then
			local pos = UserInputService:GetMouseLocation()
			if lastMousePos then
				local dx = pos.X - lastMousePos.X
				local dy = pos.Y - lastMousePos.Y
				if math.abs(dx) + math.abs(dy) > 1 then
					userInteracted = true
					panByMouseDelta(dx, dy)
				end
			end
			lastMousePos = pos
		end
	end)

	local pinchStartDistance: number? = nil
	UserInputService.TouchPinch:Connect(function(_positions, scale, _velocity, state, processed)
		if not enabled or processed or isTyping() or Keybinds.isCapturing() then
			pinchStartDistance = nil
			return
		end
		if state == Enum.UserInputState.Begin then
			pinchStartDistance = targetDistance
		elseif state == Enum.UserInputState.Change and pinchStartDistance then
			userInteracted = true
			targetDistance = math.clamp(
				pinchStartDistance / math.max(scale, 0.01),
				Config.CAMERA_MIN_DISTANCE,
				Config.CAMERA_MAX_DISTANCE
			)
		else
			pinchStartDistance = nil
		end
	end)

	local lastPan = Vector2.zero
	UserInputService.TouchPan:Connect(function(positions, translation, _velocity, state, processed)
		if state == Enum.UserInputState.Begin then
			lastPan = Vector2.zero
		end
		local delta = translation - lastPan
		lastPan = translation
		if
			not enabled
			or processed
			or isTyping()
			or (#positions ~= 1 and #positions ~= 2)
			or (#positions == 1 and not touchPanEnabled)
			or state ~= Enum.UserInputState.Change
		then
			return
		end
		local forward = Vector3.new(-math.sin(targetYaw), 0, -math.cos(targetYaw))
		local right = Vector3.new(math.cos(targetYaw), 0, -math.sin(targetYaw))
		local scale = targetDistance / math.max(camera.ViewportSize.Y, 1)
		targetFocus = clampFocusVec(targetFocus - (right * delta.X - forward * delta.Y) * scale)
		userInteracted = true
	end)

	RunService.RenderStepped:Connect(function(dt)
		if not enabled then
			return
		end

		if not cityReady and not reducedMotion then
			targetYaw += dt * 0.075
		elseif photoModeActive and autoOrbit and not rotating then
			targetYaw = CameraPresetRules.stepAutoOrbit(targetYaw, dt, photoModeActive, autoOrbit, reducedMotion)
		end

		-- Soft auto-tilt toward street view when close, bird's-eye when far (unless user just orbited)
		if not rotating and not photoModeActive and os.clock() > pitchUserLockedUntil and not reducedMotion then
			local a = zoomAlpha(targetDistance)
			local street = Config.CAMERA_STREET_PITCH or math.rad(32)
			local desired = street + (Config.CAMERA_MAX_PITCH - street) * a
			local strength = (Config.CAMERA_AUTO_TILT_STRENGTH or 0.35) * dt * 4
			targetPitch = math.clamp(
				lerp(targetPitch, desired, math.clamp(strength, 0, 1)),
				Config.CAMERA_MIN_PITCH,
				Config.CAMERA_MAX_PITCH
			)
		end

		if not isTyping() then
			local move = Vector3.zero
			local forward = Vector3.new(-math.sin(targetYaw), 0, -math.cos(targetYaw))
			local right = Vector3.new(math.cos(targetYaw), 0, -math.sin(targetYaw))

			if Keybinds.held("forward", keysDown) then
				move += forward
			end
			if Keybinds.held("back", keysDown) then
				move -= forward
			end
			if Keybinds.held("left", keysDown) then
				move -= right
			end
			if Keybinds.held("right", keysDown) then
				move += right
			end

			if cityReady and UserInputService.MouseEnabled then
				local mousePos = UserInputService:GetMouseLocation()
				local viewport = camera.ViewportSize
				local m = Config.CAMERA_EDGE_PAN_MARGIN
				local inside = mousePos.X >= 0
					and mousePos.X < viewport.X
					and mousePos.Y >= 0
					and mousePos.Y < viewport.Y
				if not inside then
					edgePanArmed = false
				elseif
					mousePos.X > m
					and mousePos.X < viewport.X - m
					and mousePos.Y > m
					and mousePos.Y < viewport.Y - m
				then
					edgePanArmed = true
				elseif edgePanArmed and mousePos.X <= m then
					move -= right
				elseif edgePanArmed and mousePos.X >= viewport.X - m then
					move += right
				end
				if edgePanArmed and mousePos.Y <= m then
					move += forward
				elseif edgePanArmed and mousePos.Y >= viewport.Y - m then
					move -= forward
				end
			end

			if move.Magnitude > 0 then
				local edgeBoost = if Config.CAMERA_EDGE_PAN_SPEED then (Config.CAMERA_EDGE_PAN_SPEED / 240) else 1
				local speed = Config.CAMERA_PAN_SPEED * targetDistance * dt * speedMult * edgeBoost
				targetFocus = clampFocusVec(targetFocus + move.Unit * speed)
			end
		end

		if reducedMotion then
			focus = targetFocus
			yaw = targetYaw
			pitch = targetPitch
			distance = targetDistance
		else
			local smooth = 1 - math.exp(-Config.CAMERA_SMOOTHING * dt)
			local zoomSmooth = 1 - math.exp(-Config.CAMERA_ZOOM_SMOOTHING * dt)
			focus = focus:Lerp(targetFocus, smooth)
			yaw = lerp(yaw, targetYaw, smooth)
			pitch = lerp(pitch, targetPitch, smooth)
			distance = lerp(distance, targetDistance, zoomSmooth)
		end

		applyCamera()
	end)

	player.CharacterAdded:Connect(function(_character)
		task.defer(function()
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CameraSubject = nil
		end)
	end)

	debugLog("[CameraController] Smooth camera ready")
end

function CameraController.applySettings(cameraSpeed: number?, reduceMotion: boolean?)
	speedMult = math.clamp(cameraSpeed or 1, 0.5, 2)
	reducedMotion = reduceMotion == true
end

function CameraController.setEnabled(value: boolean)
	enabled = value
end

function CameraController.getFocus(): Vector3
	return focus
end

function CameraController.hasUserInteracted(): boolean
	return userInteracted
end

function CameraController.focusOn(worldPos: Vector3)
	targetFocus = clampFocusVec(Vector3.new(worldPos.X, Config.MAP_HEIGHT, worldPos.Z))
end

function CameraController.applyPreset(presetId: string): boolean
	local preset = CameraPresetRules.getPreset(presetId)
	if not preset then
		return false
	end
	targetPitch = math.clamp(preset.pitchRad, Config.CAMERA_MIN_PITCH, Config.CAMERA_MAX_PITCH)
	targetDistance = math.clamp(preset.distance, Config.CAMERA_MIN_DISTANCE, Config.CAMERA_MAX_DISTANCE)
	pitchUserLockedUntil = os.clock() + 12
	if photoModeActive then
		fovOverride = CameraPresetRules.clampFov(preset.fov)
	end
	return true
end

function CameraController.setPhotoMode(active: boolean, fov: number?, autoOrbitEnabled: boolean?)
	photoModeActive = active
	if active then
		fovOverride = CameraPresetRules.clampFov(fov or CameraPresetRules.DEFAULT_FOV)
		autoOrbit = autoOrbitEnabled == true
	else
		fovOverride = nil
		autoOrbit = false
	end
end

function CameraController.setFovOverride(fov: number?)
	if fov == nil then
		fovOverride = nil
	else
		fovOverride = CameraPresetRules.clampFov(fov)
	end
end

function CameraController.setAutoOrbit(value: boolean)
	autoOrbit = value == true
end

function CameraController.getPose(): {
	focusX: number,
	focusZ: number,
	yaw: number,
	pitch: number,
	distance: number,
	fov: number,
}
	local a = zoomAlpha(targetDistance)
	local fovNear = Config.CAMERA_FOV_NEAR or 68
	local fovFar = Config.CAMERA_FOV_FAR or 52
	local activeFov = if fovOverride ~= nil then fovOverride else math.floor(fovNear + (fovFar - fovNear) * a + 0.5)
	return {
		focusX = targetFocus.X,
		focusZ = targetFocus.Z,
		yaw = targetYaw,
		pitch = targetPitch,
		distance = targetDistance,
		fov = activeFov,
	}
end

function CameraController.applyPose(pose: {
	focusX: number,
	focusZ: number,
	yaw: number,
	pitch: number,
	distance: number,
	fov: number?,
})
	targetFocus = clampFocusVec(Vector3.new(pose.focusX, Config.MAP_HEIGHT, pose.focusZ))
	targetYaw = pose.yaw
	targetPitch = math.clamp(pose.pitch, Config.CAMERA_MIN_PITCH, Config.CAMERA_MAX_PITCH)
	targetDistance = math.clamp(pose.distance, Config.CAMERA_MIN_DISTANCE, Config.CAMERA_MAX_DISTANCE)
	pitchUserLockedUntil = os.clock() + 12
	if photoModeActive and pose.fov ~= nil then
		fovOverride = CameraPresetRules.clampFov(pose.fov)
	end
end

return CameraController
