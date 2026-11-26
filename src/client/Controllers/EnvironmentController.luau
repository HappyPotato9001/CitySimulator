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

local Config = require(ReplicatedStorage.Shared.Config)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local EnvironmentController = {}

local remotes: Remotes.RemoteMap
local lastSnap: Types.EnvironmentSnapshot? = nil
local atmosphere: Atmosphere? = nil
local rainEmitter: ParticleEmitter? = nil
local rainHost: BasePart? = nil
local dayNightEnabled = true
local weatherEnabled = true
local ambientAudioEnabled = false
local quality = VisualConfig.DEFAULT_QUALITY
local ambientSound: Sound? = nil
local updateAccum = 0

local function ensureAtmosphere(): Atmosphere
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing then
		atmosphere = existing
		return existing
	end
	local a = Instance.new("Atmosphere")
	a.Density = 0.3
	a.Offset = 0.25
	a.Color = Color3.fromRGB(200, 210, 220)
	a.Decay = Color3.fromRGB(100, 110, 130)
	a.Glare = 0.1
	a.Haze = 1.5
	a.Parent = Lighting
	atmosphere = a
	return a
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

local function clockFromPhase(phase: number): number
	-- Map 0–1 → 0–24 hours (0 = midnight)
	return phase * 24
end

local function applyLighting(snap: Types.EnvironmentSnapshot)
	if not dayNightEnabled then
		Lighting.ClockTime = 14.5
		return
	end
	Lighting.ClockTime = clockFromPhase(snap.dayPhase)
	local weatherFactor = if weatherEnabled then 1 else 0.3
	local baseBright = if dayNightEnabled and snap.isNight then 0.55 else snap.brightness
	Lighting.Brightness = baseBright * (0.7 + 0.3 * weatherFactor)
	if weatherEnabled then
		local ar, ag, ab = snap.ambient[1], snap.ambient[2], snap.ambient[3]
		local orr, og, ob = snap.outdoorAmbient[1], snap.outdoorAmbient[2], snap.outdoorAmbient[3]
		if snap.isNight then
			Lighting.Ambient = Color3.new(ar * 0.35, ag * 0.38, ab * 0.5)
			Lighting.OutdoorAmbient = Color3.new(orr * 0.25, og * 0.28, ob * 0.4)
		else
			Lighting.Ambient = Color3.new(ar, ag, ab)
			Lighting.OutdoorAmbient = Color3.new(orr, og, ob)
		end
		local atm = ensureAtmosphere()
		atm.Density = math.clamp(0.25 + (1 - snap.visibility) * 0.55, 0.2, 0.85)
		atm.Haze = math.clamp(1 + (1 - snap.visibility) * 4, 1, 6)
		Lighting.FogEnd = snap.fogEnd
		Lighting.FogStart = snap.fogEnd * 0.15
	end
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
	end
end

local function applyNightGlow(streetlightsOn: boolean)
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	-- Streetlights (server furniture heads)
	local furn = city:FindFirstChild(VisualConfig.FOLDER_FURNITURE)
	if furn then
		for _, p in furn:GetDescendants() do
			if p:IsA("BasePart") and p:GetAttribute("StreetLight") then
				p.Color = if streetlightsOn then VisualConfig.LAMP_GLOW else Color3.fromRGB(80, 80, 85)
				p.Transparency = if streetlightsOn then 0.05 else 0.55
				p.Material = Enum.Material.Neon
			end
		end
	end
	-- Building windows (sample for performance)
	local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
	if buildings and quality >= 2 then
		local count = 0
		local maxWin = if quality >= 3 then 400 else 200
		for _, p in buildings:GetDescendants() do
			if count >= maxWin then
				break
			end
			if p:IsA("BasePart") and p:GetAttribute("WindowGlow") then
				if streetlightsOn then
					p.Material = Enum.Material.Neon
					p.Color = Color3.fromRGB(255, 230, 160)
					p.Transparency = 0.25
				else
					p.Material = Enum.Material.Glass
					p.Color = Color3.fromRGB(180, 210, 230)
					p.Transparency = 0.32
				end
				count += 1
			elseif p:IsA("BasePart") and p:GetAttribute("NightSign") then
				p.Transparency = if streetlightsOn then 0.05 else 0.35
			end
		end
	end
end

function EnvironmentController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	ensureAtmosphere()
	ensureRain()
	Lighting.GlobalShadows = true
	Lighting.Technology = Enum.Technology.Voxel

	if remotes.EnvironmentUpdated then
		remotes.EnvironmentUpdated.OnClientEvent:Connect(function(snap: Types.EnvironmentSnapshot)
			lastSnap = snap
			applyLighting(snap)
			applyRain(snap)
			applyNightGlow(snap.streetlightsOn)
		end)
	end

	RunService.RenderStepped:Connect(function(dt)
		updateAccum += dt
		if updateAccum < 0.35 then
			return
		end
		updateAccum = 0
		if lastSnap then
			applyRain(lastSnap)
		end
	end)

	print("[EnvironmentController] Atmosphere + weather ready")
end

function EnvironmentController.applySettings(settings: Types.PlayerSettings)
	quality = math.clamp(settings.visualQuality or VisualConfig.DEFAULT_QUALITY, 1, 3)
	dayNightEnabled = settings.dayNightEnabled ~= false
	weatherEnabled = settings.weatherEnabled ~= false
	ambientAudioEnabled = settings.ambientAudio == true
	if lastSnap then
		applyLighting(lastSnap)
		applyRain(lastSnap)
		applyNightGlow(lastSnap.streetlightsOn)
	end
end

function EnvironmentController.getQuality(): number
	return quality
end

function EnvironmentController.getLastSnapshot(): Types.EnvironmentSnapshot?
	return lastSnap
end

return EnvironmentController
