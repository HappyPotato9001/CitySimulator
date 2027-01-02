--!strict
--[[
	Phase 10 — client Lighting, Atmosphere, rain particles, window/streetlight night pass.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollectionService = game:GetService("CollectionService")
local Config = require(ReplicatedStorage.Shared.Config)
local CitySeasonRules = require(ReplicatedStorage.Shared.CitySeasonRules)
local EnvironmentLightingRules = require(ReplicatedStorage.Shared.EnvironmentLightingRules)
local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local okLog, Log = pcall(function()
	return require(ReplicatedStorage.Shared.Log)
end)
local okRelease, ReleaseConfig = pcall(function()
	return require(ReplicatedStorage.Shared.ReleaseConfig)
end)
local nightLightPool: { PointLight } = {}

local EnvironmentController = {}

local remotes: Remotes.RemoteMap
local lastSnap: Types.EnvironmentSnapshot? = nil
local rainEmitter: ParticleEmitter? = nil
local rainHost: BasePart? = nil
local dayNightEnabled = true
local weatherEnabled = true
local quality = VisualConfig.DEFAULT_QUALITY
local updateAccum = 0
local bloomFx: BloomEffect? = nil
local colorFx: ColorCorrectionEffect? = nil
local sunRaysFx: SunRaysEffect? = nil
local cloudsFx: Instance? = nil

local function ensurePostProcessing()
	if not bloomFx or not bloomFx.Parent then
		local existing = Lighting:FindFirstChild("CityBloom")
		if existing and existing:IsA("BloomEffect") then
			bloomFx = existing
		else
			local b = Instance.new("BloomEffect")
			b.Name = "CityBloom"
			b.Size = 18
			b.Threshold = 1.15
			b.Intensity = 0.24
			b.Parent = Lighting
			bloomFx = b
		end
	end
	if not colorFx or not colorFx.Parent then
		local existing = Lighting:FindFirstChild("CityColorCorrection")
		if existing and existing:IsA("ColorCorrectionEffect") then
			colorFx = existing
		else
			local c = Instance.new("ColorCorrectionEffect")
			c.Name = "CityColorCorrection"
			c.Parent = Lighting
			colorFx = c
		end
	end
	if not sunRaysFx or not sunRaysFx.Parent then
		local existing = Lighting:FindFirstChild("CitySunRays")
		if existing and existing:IsA("SunRaysEffect") then
			sunRaysFx = existing
		else
			local s = Instance.new("SunRaysEffect")
			s.Name = "CitySunRays"
			s.Intensity = 0.08
			s.Spread = 0.65
			s.Parent = Lighting
			sunRaysFx = s
		end
	end
end

local function ensureClouds()
	if cloudsFx and cloudsFx.Parent then
		return
	end
	pcall(function()
		local terrain = Workspace.Terrain
		if not terrain then
			return
		end
		local existing = terrain:FindFirstChild("CityClouds")
		if existing then
			cloudsFx = existing
		else
			local c = Instance.new("Clouds")
			c.Name = "CityClouds"
			c.Cover = 0.42
			c.Density = 0.55
			c.Color = Color3.fromRGB(246, 248, 252)
			c.Parent = terrain
			cloudsFx = c
		end
	end)
end

local function applyClouds(snap: Types.EnvironmentSnapshot)
	ensureClouds()
	local clouds = cloudsFx
	if not clouds or not clouds.Parent then
		return
	end
	local isNight = dayNightEnabled and snap.streetlightsOn
	local isSnow = snap.snowPrecip == true
	local weatherId = snap.weatherId
	local isStorm = weatherEnabled and (weatherId == "Storm" or weatherId == "Rain" or snap.rainRate > 0)
	local isOvercast = weatherEnabled
		and (weatherId == "Cloudy" or weatherId == "Overcast" or weatherId == "Fog" or isSnow)

	pcall(function()
		local anyClouds = clouds :: any
		anyClouds.Enabled = quality >= 2
		if not anyClouds.Enabled then
			return
		end
		if isStorm or isSnow then
			anyClouds.Cover = 0.86
			anyClouds.Density = 0.88
			anyClouds.Color = if isSnow
				then (if isNight then Color3.fromRGB(162, 174, 196) else Color3.fromRGB(238, 244, 252))
				elseif isNight then Color3.fromRGB(78, 88, 108)
				else Color3.fromRGB(150, 160, 176)
		elseif isOvercast then
			anyClouds.Cover = 0.72
			anyClouds.Density = 0.74
			anyClouds.Color = if isNight then Color3.fromRGB(96, 108, 132) else Color3.fromRGB(204, 212, 224)
		else
			anyClouds.Cover = 0.42
			anyClouds.Density = 0.55
			anyClouds.Color = if isNight then Color3.fromRGB(110, 124, 152) else Color3.fromRGB(246, 248, 252)
		end
	end)
end

local function applyPostProcessing(snap: Types.EnvironmentSnapshot)
	ensurePostProcessing()
	applyClouds(snap)
	local isNight = dayNightEnabled and snap.streetlightsOn
	local isRainy = weatherEnabled and snap.rainRate > 0
	local goldenFactor = 0
	if dayNightEnabled and not isNight and not isRainy and typeof(snap.dayPhase) == "number" then
		local dawnDist = math.abs(snap.dayPhase - 0.255)
		local duskDist = math.abs(snap.dayPhase - 0.745)
		local nearest = math.min(dawnDist, duskDist)
		if nearest < 0.04 then
			goldenFactor = math.clamp(1 - nearest / 0.04, 0, 1)
		end
	end
	if bloomFx then
		bloomFx.Enabled = quality >= 2
		bloomFx.Size = 18
		bloomFx.Threshold = 1.15
		bloomFx.Intensity = if isNight then (if isRainy then 0.40 else 0.34) elseif isRainy then 0.28 else 0.22
	end
	if colorFx then
		colorFx.Enabled = true
		local seasonTint = Color3.new(1, 1, 1)
		if snap.seasonId then
			local info = CitySeasonRules.resolveSeason(
				1
					+ (
						if snap.seasonId == "Summer"
							then 15
							elseif snap.seasonId == "Autumn" then 30
							elseif snap.seasonId == "Winter" then 45
							else 0
					)
			)
			seasonTint = Color3.new(info.tint[1] or 1, info.tint[2] or 1, info.tint[3] or 1)
		end
		local baseTint = Color3.new(1, 1, 1):Lerp(seasonTint, 0.55)
		colorFx.TintColor = if goldenFactor > 0
			then baseTint:Lerp(Color3.fromRGB(255, 232, 206), goldenFactor * 0.22)
			else baseTint
		if isNight or isRainy then
			colorFx.Saturation = 0.03
			colorFx.Contrast = 0.08
			colorFx.Brightness = 0
		else
			colorFx.Saturation = 0.10
			colorFx.Contrast = 0.06
			colorFx.Brightness = 0.02
		end
	end
	if sunRaysFx then
		sunRaysFx.Enabled = quality >= 2 and not isNight and not isRainy
		sunRaysFx.Intensity = 0.08 + goldenFactor * 0.06
	end
end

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
	applyPostProcessing(snap)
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
		local isSnow = snap.snowPrecip == true
		if isSnow and rate == 0 and weatherEnabled then
			-- Gentle winter flurries during Winter even on overcast/clear cycles
			rate = 14
		end
		if quality <= 1 then
			rate *= 0.4
		elseif quality >= 3 then
			rate *= 1.15
		end
		if isSnow then
			rainEmitter.Color = ColorSequence.new(Color3.fromRGB(240, 246, 255))
			rainEmitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.22),
				NumberSequenceKeypoint.new(1, 0.14),
			})
			rainEmitter.Speed = NumberRange.new(8, 14)
			rainEmitter.Acceleration = Vector3.new(1.5, -4, 0)
			rainEmitter.SpreadAngle = Vector2.new(28, 28)
			rainEmitter.Lifetime = NumberRange.new(2.2, 3.2)
		else
			rainEmitter.Color = ColorSequence.new(Color3.fromRGB(180, 195, 220))
			rainEmitter.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.05),
				NumberSequenceKeypoint.new(1, 0.02),
			})
			rainEmitter.Speed = NumberRange.new(40, 55)
			rainEmitter.Acceleration = Vector3.new(0, -40, 0)
			rainEmitter.SpreadAngle = Vector2.new(8, 8)
			rainEmitter.Lifetime = NumberRange.new(0.6, 0.9)
		end
		rainEmitter.Rate = rate
		rainEmitter.Enabled = rate > 0
	end
end

local glowDirty = true
local lastGlowPosition: Vector3? = nil
local lastGlowNight: boolean? = nil
local lit: { [BasePart]: { color: Color3, material: Enum.Material, transparency: number } } = {}
local wetRoads: { [BasePart]: { color: Color3, reflectance: number } } = {}
local lastWetMode: string? = nil
local lastWetPosition: Vector3? = nil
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
							if tag == "CityWindowGlow" then
								local bucket = (math.floor(p.X) * 7 + math.floor(p.Y) * 13 + math.floor(p.Z) * 17) % 4
								if bucket == 0 then
									part.Material = Enum.Material.Neon
									part.Color = Color3.fromRGB(255, 224, 154)
									part.Transparency = 0.22
								elseif bucket == 1 then
									part.Material = Enum.Material.Neon
									part.Color = Color3.fromRGB(240, 238, 220)
									part.Transparency = 0.26
								elseif bucket == 2 then
									part.Material = Enum.Material.Neon
									part.Color = Color3.fromRGB(198, 226, 248)
									part.Transparency = 0.28
								else
									-- Leave 1 in 4 windows dimmed for realistic night skyline contrast
									part.Transparency = math.min(0.65, part.Transparency + 0.25)
								end
							else
								if tag ~= "CityNightSign" then
									part.Material = Enum.Material.Neon
									part.Color = VisualConfig.LAMP_GLOW
								end
								part.Transparency = 0.05
							end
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

	-- Budgeted night PointLight pool for street/station fixtures (flag-gated, off by default)
	local poolFlagOn = okRelease and typeof(ReleaseConfig) == "table" and ReleaseConfig.ENABLE_NIGHT_LIGHT_POOL == true
	local poolCap = if poolFlagOn
			and night
			and quality >= 2
		then (if quality >= 3
			then (VisualConfig.NIGHT_LIGHT_POOL_HIGH or 14)
			else (VisualConfig.NIGHT_LIGHT_POOL_MED or 8))
		else 0
	if poolCap <= 0 then
		for _, pl in nightLightPool do
			pl.Enabled = false
			pl.Parent = nil
		end
	else
		local poolRadius = VisualConfig.NIGHT_LIGHT_RADIUS or 90
		local poolRadiusSq = poolRadius * poolRadius
		local candidates: { { part: BasePart, distSq: number } } = {}
		local streetList = taggedCache["CityStreetLight"]
		if streetList then
			for _, part in streetList do
				if part.Parent then
					local p = part.Position
					local dx, dy, dz = p.X - position.X, p.Y - position.Y, p.Z - position.Z
					local dSq = dx * dx + dy * dy + dz * dz
					if dSq <= poolRadiusSq then
						table.insert(candidates, { part = part, distSq = dSq })
					end
				end
			end
		end
		table.sort(candidates, function(a, b)
			return a.distSq < b.distSq
		end)
		local range = VisualConfig.NIGHT_LIGHT_RANGE or 26
		local brightness = VisualConfig.NIGHT_LIGHT_BRIGHTNESS or 1.35
		for i = 1, math.max(poolCap, #nightLightPool) do
			if i <= poolCap and i <= #candidates then
				local pl = nightLightPool[i]
				if not pl then
					pl = Instance.new("PointLight")
					pl.Name = "CityNightPoolLight"
					pl.Shadows = false
					nightLightPool[i] = pl
				end
				pl.Color = VisualConfig.LAMP_GLOW
				pl.Range = range
				pl.Brightness = brightness
				pl.Enabled = true
				pl.Parent = candidates[i].part
			elseif nightLightPool[i] then
				nightLightPool[i].Enabled = false
				nightLightPool[i].Parent = nil
			end
		end
	end
end

local function restoreWetRoad(part: BasePart)
	local original = wetRoads[part]
	if original then
		if part.Parent then
			part.Color = original.color
			part.Reflectance = original.reflectance
		end
		wetRoads[part] = nil
	end
end

local function clearWetRoads()
	for part in wetRoads do
		restoreWetRoad(part)
	end
end

local function applySurfaceWeather(snap: Types.EnvironmentSnapshot)
	if quality <= 1 or not weatherEnabled then
		if lastWetMode ~= nil then
			clearWetRoads()
			lastWetMode = nil
		end
		return
	end
	local mode = "clear"
	if snap.snowPrecip == true then
		mode = "snow"
	elseif snap.rainRate > 0 then
		mode = "rain"
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local position = camera.CFrame.Position
	local movedEnough = if lastWetPosition
		then (lastWetPosition.X - position.X) ^ 2 + (lastWetPosition.Z - position.Z) ^ 2 >= 36 * 36
		else true
	if mode == lastWetMode and mode == "clear" then
		return
	end
	if mode == lastWetMode and not movedEnough then
		return
	end
	lastWetMode = mode
	lastWetPosition = position

	if mode == "clear" then
		clearWetRoads()
		return
	end

	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local roads = if city then city:FindFirstChild(Config.FOLDER_ROADS) else nil
	if not roads then
		return
	end

	local radius = if quality >= 3 then 420 else 280
	local radiusSq = radius * radius
	local budget = if quality >= 3 then 220 else 120
	local wanted: { [BasePart]: boolean } = {}

	for _, child in roads:GetChildren() do
		if budget <= 0 then
			break
		end
		local asphalt: BasePart? = nil
		if child:IsA("BasePart") and child.Material == Enum.Material.Asphalt then
			asphalt = child
		elseif child:IsA("Model") then
			local surface = child:FindFirstChild("Asphalt") or child:FindFirstChild("Road") or child.PrimaryPart
			if
				surface
				and surface:IsA("BasePart")
				and (surface.Material == Enum.Material.Asphalt or child:GetAttribute("RoadType") ~= nil)
			then
				asphalt = surface
			end
		end
		if asphalt and asphalt.Parent then
			local p = asphalt.Position
			local dx = p.X - position.X
			local dz = p.Z - position.Z
			if dx * dx + dz * dz <= radiusSq then
				budget -= 1
				wanted[asphalt] = true
				if not wetRoads[asphalt] then
					wetRoads[asphalt] = { color = asphalt.Color, reflectance = asphalt.Reflectance }
				end
				local base = wetRoads[asphalt]
				if base then
					if mode == "rain" then
						asphalt.Color = base.color:Lerp(Color3.fromRGB(28, 30, 34), 0.35)
						asphalt.Reflectance = math.clamp(base.reflectance + 0.22, 0, 0.45)
					else
						asphalt.Color = base.color:Lerp(Color3.fromRGB(230, 236, 245), 0.42)
						asphalt.Reflectance = math.clamp(base.reflectance + 0.08, 0, 0.25)
					end
				end
			end
		end
	end

	for part in wetRoads do
		if not wanted[part] or not part.Parent then
			restoreWetRoad(part)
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
	Lighting.ShadowSoftness = 0.35
	Lighting.ExposureCompensation = 0
	ensurePostProcessing()
	ensureClouds()

	if remotes.EnvironmentUpdated then
		table.insert(
			connections,
			remotes.EnvironmentUpdated.OnClientEvent:Connect(function(snap: Types.EnvironmentSnapshot)
				lastSnap = snap
				applyLighting(snap)
				applyRain(snap)
				applySurfaceWeather(snap)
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
				applySurfaceWeather(lastSnap)
				applyNightGlow(dayNightEnabled and lastSnap.streetlightsOn)
			end
		end)
	)

	if okLog and Log and Log.debug then
		Log.debug("[EnvironmentController] Lighting + weather ready")
	end
end

function EnvironmentController.applySettings(settings: Types.PlayerSettings)
	glowDirty = true
	lastWetMode = nil
	quality = math.clamp(settings.visualQuality or VisualConfig.DEFAULT_QUALITY, 1, 3)
	dayNightEnabled = settings.dayNightEnabled ~= false
	weatherEnabled = settings.weatherEnabled ~= false
	if lastSnap then
		applyLighting(lastSnap)
		applyRain(lastSnap)
		applySurfaceWeather(lastSnap)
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
