--!strict
--[[
	Phase 10 — client Lighting, Atmosphere, rain particles, window/streetlight night pass.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local CollectionService = game:GetService("CollectionService")
local Config = require(ReplicatedStorage.Shared.Config)
local EnvironmentLightingRules = require(ReplicatedStorage.Shared.EnvironmentLightingRules)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EnvironmentController = {}

local remotes: Remotes.RemoteMap
local lastSnap: Types.EnvironmentSnapshot? = nil
local rainEmitter: ParticleEmitter? = nil
local rainHost: BasePart? = nil
local dayNightEnabled = true
local weatherEnabled = true
local ambientAudioEnabled = false
local quality = VisualConfig.DEFAULT_QUALITY
local ambientSound: Sound? = nil
local updateAccum = 0

local function clearAtmosphere()
	-- Remove Atmosphere so classic FogStart/FogEnd/FogColor stay lit at night and in fog.
	for _, child in Lighting:GetChildren() do
		if child:IsA("Atmosphere") then
			child:Destroy()
		end
	end
end

local function ensureRain()
	if rainHost and rainHost.Parent then
		return
	end
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local folder = parent:FindFirstChild(VisualConfig.FOLDER_ENVIRONMENT)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = VisualConfig.FOLDER_ENVIRONMENT
		folder.Parent = parent
	end
	local host = Instance.new("Part")
	host.Name = "RainHost"
	host.Anchored = true
	host.CanCollide = false
	host.CanQuery = false
	host.Transparency = 1
	host.Size = Vector3.new(4, 1, 4)
	host.Parent = folder
	rainHost = host

	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Rain"
	pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
	pe.Color = ColorSequence.new(Color3.fromRGB(180, 195, 220))
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 0.02),
	})
	pe.Transparency = NumberSequence.new(0.4)
	pe.Lifetime = NumberRange.new(18, 24)
	pe.Speed = NumberRange.new(40, 55)
	pe.SpreadAngle = Vector2.new(8, 8)
	pe.Acceleration = Vector3.new(0, -40, 0)
	pe.Lifetime = NumberRange.new(0.6, 0.9)
	pe.Rate = 0
	pe.Enabled = true
	pe.Parent = host
	rainEmitter = pe
end

local function toColor3(rgb: { number }): Color3
	return Color3.new(rgb[1] or 0, rgb[2] or 0, rgb[3] or 0)
end

local function applyLighting(snap: Types.EnvironmentSnapshot)
	clearAtmosphere()
	local clear = VisualConfig.WEATHER.Clear
	local result = EnvironmentLightingRules.computeLighting({
		dayPhase = snap.dayPhase,
		dayNightEnabled = dayNightEnabled,
		weatherEnabled = weatherEnabled,
		weatherId = snap.weatherId,
		baseBrightness = snap.brightness,
		baseAmbient = snap.ambient,
		baseOutdoorAmbient = snap.outdoorAmbient,
		baseFogEnd = snap.fogEnd,
		clearBrightness = clear.brightness,
		clearAmbient = { clear.ambient.R, clear.ambient.G, clear.ambient.B },
		clearOutdoorAmbient = { clear.outdoorAmbient.R, clear.outdoorAmbient.G, clear.outdoorAmbient.B },
		clearFogEnd = clear.fogEnd,
	})
	Lighting.ClockTime = result.clockTime
	Lighting.Brightness = result.brightness
	Lighting.Ambient = toColor3(result.ambient)
	Lighting.OutdoorAmbient = toColor3(result.outdoorAmbient)
	Lighting.ColorShift_Top = toColor3(result.colorShiftTop)
	Lighting.ExposureCompensation = result.exposureCompensation
	Lighting.FogColor = toColor3(result.fogColor)
	Lighting.FogStart = result.fogStart
	Lighting.FogEnd = result.fogEnd
end

local function applyRain(snap: Types.EnvironmentSnapshot)
	ensureRain()
	local cam = Workspace.CurrentCamera
	if rainHost and cam then
		local look = cam.CFrame.Position + cam.CFrame.LookVector * 40
		rainHost.Position = look + Vector3.new(0, 35, 0)
	end
	if rainEmitter then
		local rate = if weatherEnabled then snap.rainRate else 0
		if quality <= 1 then
			rate *= 0.4
		elseif quality >= 3 then
			rate *= 1.15
		end
		rainEmitter.Rate = rate
		rainEmitter.Enabled = rate > 0
	end
end

local glowDirty = true
local lastGlowPosition: Vector3? = nil
local lastGlowNight: boolean? = nil
local lit: { [BasePart]: { color: Color3, material: Enum.Material, transparency: number } } = {}
local taggedCache: { [string]: { BasePart } } = {}
local connections: { RBXScriptConnection } = {}

local function rebuildTagCache(tag: string)
	local parts: { BasePart } = {}
	for _, inst in CollectionService:GetTagged(tag) do
		if inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
	end
	taggedCache[tag] = parts
end

local function restoreGlow(part: BasePart)
	local original = lit[part]
	if original then
		if part.Parent then
			part.Color = original.color
			part.Material = original.material
			part.Transparency = original.transparency
		end
		lit[part] = nil
	end
end

local function applyNightGlow(night: boolean)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local position = camera.CFrame.Position
	local movedEnough = if lastGlowPosition
		then (lastGlowPosition.X - position.X) ^ 2 + (lastGlowPosition.Y - position.Y) ^ 2 + (lastGlowPosition.Z - position.Z) ^ 2
			>= 24 * 24
		else true
	if not glowDirty and night == lastGlowNight and (not night or not movedEnough) then
		return
	end
	glowDirty = false
	lastGlowPosition = position
	lastGlowNight = night
	local wanted: { [BasePart]: boolean } = {}
	if night then
		local radius = ({ 180, 300, 480 })[quality]
		local radiusSq = radius * radius
		for _, tag in { "CityStreetLight", "CityNightSign", "CityWindowGlow" } do
			local left = if tag == "CityWindowGlow" then ({ 0, 200, 400 })[quality] else ({ 40, 80, 160 })[quality]
			if left <= 0 then
				continue
			end
			local list = taggedCache[tag]
			if not list then
				rebuildTagCache(tag)
				list = taggedCache[tag]
			end
			for _, part in list do
				if left == 0 then
					break
				end
				if part.Parent then
					local p = part.Position
					local dx = p.X - position.X
					local dy = p.Y - position.Y
					local dz = p.Z - position.Z
					if dx * dx + dy * dy + dz * dz <= radiusSq then
						left -= 1
						wanted[part] = true
						if not lit[part] then
							lit[part] =
								{ color = part.Color, material = part.Material, transparency = part.Transparency }
							if tag ~= "CityNightSign" then
								part.Material = Enum.Material.Neon
								part.Color = if tag == "CityStreetLight"
									then VisualConfig.LAMP_GLOW
									else Color3.fromRGB(255, 230, 160)
							end
							part.Transparency = if tag == "CityWindowGlow" then 0.25 else 0.05
						end
					end
				end
			end
		end
	end
	for part in lit do
		if not wanted[part] or not part.Parent then
			restoreGlow(part)
		end
	end
end

function EnvironmentController.init(remoteMap: Remotes.RemoteMap)
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	remotes = remoteMap
	clearAtmosphere()
	ensureRain()
	for _, tag in { "CityWindowGlow", "CityStreetLight", "CityNightSign" } do
		rebuildTagCache(tag)
		table.insert(
			connections,
			CollectionService:GetInstanceAddedSignal(tag):Connect(function()
				rebuildTagCache(tag)
				glowDirty = true
			end)
		)
		table.insert(
			connections,
			CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance)
				if instance:IsA("BasePart") then
					restoreGlow(instance)
				end
				rebuildTagCache(tag)
				glowDirty = true
			end)
		)
	end
	Lighting.GlobalShadows = true
	Lighting.ExposureCompensation = 0

	if remotes.EnvironmentUpdated then
		table.insert(
			connections,
			remotes.EnvironmentUpdated.OnClientEvent:Connect(function(snap: Types.EnvironmentSnapshot)
				lastSnap = snap
				applyLighting(snap)
				applyRain(snap)
				applyNightGlow(dayNightEnabled and snap.streetlightsOn)
			end)
		)
	end

	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt)
			updateAccum += dt
			if updateAccum < 0.35 then
				return
			end
			updateAccum = 0
			if lastSnap then
				applyRain(lastSnap)
				applyNightGlow(dayNightEnabled and lastSnap.streetlightsOn)
			end
		end)
	)

	print("[EnvironmentController] Lighting + weather ready")
end

function EnvironmentController.applySettings(settings: Types.PlayerSettings)
	glowDirty = true
	quality = math.clamp(settings.visualQuality or VisualConfig.DEFAULT_QUALITY, 1, 3)
	dayNightEnabled = settings.dayNightEnabled ~= false
	weatherEnabled = settings.weatherEnabled ~= false
	ambientAudioEnabled = settings.ambientAudio == true
	if lastSnap then
		applyLighting(lastSnap)
		applyRain(lastSnap)
		applyNightGlow(dayNightEnabled and lastSnap.streetlightsOn)
	end
end

function EnvironmentController.getQuality(): number
	return quality
end

function EnvironmentController.getLastSnapshot(): Types.EnvironmentSnapshot?
	return lastSnap
end

return EnvironmentController
