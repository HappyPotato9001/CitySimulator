local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

-- 1. ReleaseConfig safe publish defaults
do
	local release = require("../src/shared/ReleaseConfig")
	check(release.ENABLE_ANALYTICS == false, "ENABLE_ANALYTICS defaults false")
	check(release.ENABLE_MONETIZATION == false, "ENABLE_MONETIZATION defaults false")
	check(release.ENABLE_EXTERNAL_ASSET_LOADING == false, "ENABLE_EXTERNAL_ASSET_LOADING defaults false")
	check(release.ENABLE_LARGE_BUILDINGS == false, "ENABLE_LARGE_BUILDINGS defaults false")
	check(release.ENABLE_FACADE_STYLES == false, "ENABLE_FACADE_STYLES defaults false")
	check(release.ENABLE_TOWER_INTERIORS == false, "ENABLE_TOWER_INTERIORS defaults false")
	check(release.ENABLE_HUD_LAYOUT == false, "ENABLE_HUD_LAYOUT defaults false")
	check(release.ENABLE_PUBLIC_LOBBY == true, "ENABLE_PUBLIC_LOBBY defaults true")
	check(release.ENABLE_TRAINS == true, "ENABLE_TRAINS defaults true")
	check(release.ENABLE_NIGHT_LIGHT_POOL == false, "ENABLE_NIGHT_LIGHT_POOL defaults false")
	local sounds = require("../src/shared/FeedbackSounds")
	check(
		sounds.railCouple == "" and sounds.crossingBell == "" and sounds.rankUp == "",
		"New FeedbackSounds slots remain silent-safe empty strings"
	)
	check(string.match(release.VERSION, "^%d+%.%d+%.%d+$") ~= nil, "VERSION uses semantic X.Y.Z format")
end

-- 2. Zero active rbxassetid:// URLs & zero raw print() in non-pinned production runtime code
do
	local pinnedOrDebugOnly = {
		["UtilityService.luau"] = true,
		["EconomyService.luau"] = true,
		["SaveDataService.luau"] = true,
		["StudioPerfHarness.luau"] = true,
		["StudioScaleProbe.luau"] = true,
		["Log.luau"] = true,
	}

	local function walk(dir)
		for _, entry in fs.readDir(dir) do
			local full = dir .. "/" .. entry
			if fs.isDir(full) then
				walk(full)
			elseif string.sub(entry, -5) == ".luau" then
				local src = fs.readFile(full)
				for _, line in string.split(src, "\n") do
					local codeOnly = (string.gsub(line, "%-%-.*$", ""))
					check(
						string.find(codeOnly, "rbxassetid://", 1, true) == nil,
						"Unverified rbxassetid:// in active code: " .. full
					)
				end
				if not pinnedOrDebugOnly[entry] and string.find(dir, "src/", 1, true) then
					if string.find(dir, "src/client", 1, true) or string.find(dir, "src/server", 1, true) then
						check(
							string.match(src, "[^%w_.]print%(") == nil and string.match(src, "^print%(") == nil,
							"Production file must route logs through Log.debug instead of print(): " .. full
						)
					end
				end
			end
		end
	end

	walk("src")
end

-- 3. Notify toast upgrade: crisp Badge glyph, clean text, dedupe, and max 4 cap
do
	local themeEnv = table.clone(roblox)
	themeEnv.TweenInfo = {
		new = function()
			return {}
		end,
	}
	local Theme = luau.load(fs.readFile("src/shared/Theme.luau"), {
		environment = themeEnv,
		injectGlobals = true,
		debugName = "Theme",
	})()

	local function makeSignal()
		local conns = {}
		return {
			Connect = function(_, fn)
				table.insert(conns, fn)
				return {
					Disconnect = function() end,
				}
			end,
			Fire = function(_, ...)
				for _, fn in conns do
					fn(...)
				end
			end,
		}
	end

	local env = table.clone(roblox)
	env.TweenService = {
		Create = function()
			return {
				Play = function() end,
				Completed = makeSignal(),
			}
		end,
	}
	local recordedDelays = {}
	env.task = {
		delay = function(sec, _fn)
			table.insert(recordedDelays, sec)
		end,
		spawn = function(fn, ...)
			fn(...)
		end,
	}
	env.workspace = {
		CurrentCamera = {
			ViewportSize = roblox.Vector2.new(1280, 720),
			GetPropertyChangedSignal = function()
				return makeSignal()
			end,
		},
		GetPropertyChangedSignal = function()
			return makeSignal()
		end,
	}
	env.game = {
		GetService = function(_, name)
			if name == "TweenService" then
				return env.TweenService
			elseif name == "ReplicatedStorage" then
				return { Shared = { Theme = Theme } }
			end
			error("Unexpected service " .. tostring(name))
		end,
	}
	env.require = function(mod)
		return mod
	end

	local Notify = luau.load(fs.readFile("src/client/UI/Notify.luau"), {
		environment = env,
		injectGlobals = true,
		debugName = "Notify",
	})()

	local root = roblox.Instance.new("ScreenGui")
	local host = Notify.mount(root)
	Notify.push("Power grid restored", "success")
	Notify.push("Power grid restored", "success") -- deduped

	local toasts = {}
	for _, ch in host:GetChildren() do
		if ch:IsA("Frame") and ch.Name == "Toast" then
			table.insert(toasts, ch)
		end
	end
	check(#toasts == 1, "Notify deduplicates identical messages within 4s")
	local badge = toasts[1]:FindFirstChild("Badge")
	local glyph = if badge then badge:FindFirstChild("Glyph") else nil
	local textLbl = toasts[1]:FindFirstChild("Text")
	check(badge ~= nil and badge:IsA("Frame"), "Toast contains Badge circle")
	check(glyph ~= nil and glyph.Text == "✓", "Success toast shows ✓ glyph")
	check(textLbl ~= nil and textLbl.Text == "Power grid restored", "Toast body excludes redundant prefix")
	check(
		toasts[1]:FindFirstChild("DismissHit") ~= nil and toasts[1]:FindFirstChild("DismissHit"):IsA("TextButton"),
		"Toast includes tap-to-dismiss button overlay"
	)

	table.clear(recordedDelays)
	Notify.push("Critical budget failure", "error")
	local errDelay = recordedDelays[#recordedDelays]
	Notify.push("Minor caution", "warning")
	local warnDelay = recordedDelays[#recordedDelays]
	Notify.push("Routine status", "info")
	local infoDelay = recordedDelays[#recordedDelays]
	check(
		errDelay == 5.0 and warnDelay == 4.0 and infoDelay == 3.2,
		"Notify scales duration by severity (error=5.0s, warning=4.0s, info=3.2s)"
	)

	for i = 2, 6 do
		Notify.push("Alert #" .. tostring(i), "warning")
	end
	local countAfterCap = 0
	for _, ch in host:GetChildren() do
		if ch:IsA("Frame") and ch.Name == "Toast" then
			countAfterCap += 1
		end
	end
	check(countAfterCap <= 4, "Notify caps visible stack at MAX_VISIBLE=4")
end

-- 4. EnvironmentController dynamic sky clouds + Low-quality toggle
do
	local function makeSignal()
		return {
			Connect = function()
				return {
					Disconnect = function() end,
				}
			end,
		}
	end

	local shared = {}
	for _, mod in { "Types", "Config", "CitySeasonRules", "EnvironmentLightingRules", "VisualConfig", "Log" } do
		local mEnv = table.clone(roblox)
		mEnv.require = function(target)
			return target
		end
		mEnv.game = {
			GetService = function(_, sName)
				if sName == "RunService" then
					return {
						IsStudio = function()
							return false
						end,
					}
				end
				return { Shared = shared }
			end,
		}
		shared[mod] = luau.load(fs.readFile("src/shared/" .. mod .. ".luau"), {
			environment = mEnv,
			injectGlobals = true,
			debugName = mod,
		})()
	end
	shared.Remotes = {}

	local cloudChildren = {}
	local mockTerrain = {
		Name = "Terrain",
		FindFirstChild = function(_, name)
			return cloudChildren[name]
		end,
	}
	local lightingChildren = {}
	local mockLighting = {
		ClockTime = 14,
		Brightness = 2,
		Ambient = roblox.Color3.new(0.5, 0.5, 0.5),
		OutdoorAmbient = roblox.Color3.new(0.5, 0.5, 0.5),
		ColorShift_Top = roblox.Color3.new(0, 0, 0),
		ExposureCompensation = 0,
		FogColor = roblox.Color3.new(0.7, 0.8, 0.9),
		FogStart = 100,
		FogEnd = 2000,
		GlobalShadows = true,
		ShadowSoftness = 0.3,
		GetChildren = function()
			return {}
		end,
		FindFirstChild = function(_, name)
			return lightingChildren[name]
		end,
	}
	local mockCity = roblox.Instance.new("Folder")
	local mockWorkspace = {
		Terrain = mockTerrain,
		CurrentCamera = { CFrame = roblox.CFrame.new(0, 20, 0) },
		FindFirstChild = function()
			return mockCity
		end,
	}

	local taggedWindows = {}
	for i = 0, 7 do
		local w = roblox.Instance.new("Part")
		w.Name = "Win_" .. tostring(i)
		w.Position = roblox.Vector3.new(i, 10, 0)
		w.Color = roblox.Color3.fromRGB(120, 180, 210)
		w.Material = roblox.Enum.Material.Glass
		w.Transparency = 0.32
		w.Parent = mockCity
		table.insert(taggedWindows, w)
	end
	local envCallbacks = {}
	local env = table.clone(roblox)
	env.Instance = {
		new = function(className)
			if
				className == "Clouds"
				or className == "BloomEffect"
				or className == "ColorCorrectionEffect"
				or className == "SunRaysEffect"
			then
				local proxy =
					{ Name = className, Enabled = true, Cover = 0, Density = 0, Color = roblox.Color3.new(1, 1, 1) }
				return setmetatable(proxy, {
					__index = {
						IsA = function(self, cls)
							return cls == className or self.Name == cls
						end,
					},
					__newindex = function(self, k, v)
						if k == "Parent" then
							rawset(self, "Parent", v)
							if v == mockTerrain then
								cloudChildren[self.Name] = self
							elseif v == mockLighting then
								lightingChildren[self.Name] = self
							end
						else
							rawset(self, k, v)
						end
					end,
				})
			end
			return roblox.Instance.new(className)
		end,
	}
	env.Workspace = mockWorkspace
	env.Lighting = mockLighting
	env.game = {
		GetService = function(_, name)
			if name == "Lighting" then
				return mockLighting
			elseif name == "Workspace" then
				return mockWorkspace
			elseif name == "ReplicatedStorage" then
				return { Shared = shared }
			elseif name == "RunService" then
				return {
					IsStudio = function()
						return true
					end,
					RenderStepped = makeSignal(),
				}
			elseif name == "CollectionService" then
				return {
					GetTagged = function(_, tag)
						if tag == "CityWindowGlow" then
							return taggedWindows
						end
						return {}
					end,
					GetInstanceAddedSignal = function()
						return makeSignal()
					end,
					GetInstanceRemovedSignal = function()
						return makeSignal()
					end,
				}
			end
			error("Unexpected service " .. tostring(name))
		end,
	}
	env.require = function(mod)
		return mod
	end

	local EnvCtrl = luau.load(fs.readFile("src/client/Controllers/EnvironmentController.luau"), {
		environment = env,
		injectGlobals = true,
		debugName = "EnvironmentController",
	})()

	EnvCtrl.init({
		EnvironmentUpdated = {
			OnClientEvent = {
				Connect = function(_, fn)
					table.insert(envCallbacks, fn)
					return { Disconnect = function() end }
				end,
			},
		},
	})
	local clouds = mockTerrain:FindFirstChild("CityClouds")
	check(clouds ~= nil, "EnvironmentController creates CityClouds on Terrain")

	envCallbacks[1]({
		dayPhase = 0.5,
		streetlightsOn = false,
		weatherId = "Storm",
		rainRate = 60,
		snowPrecip = false,
		brightness = 1.4,
		ambient = { 0.3, 0.35, 0.4 },
		outdoorAmbient = { 0.4, 0.45, 0.5 },
		fogEnd = 1200,
		seasonId = "Autumn",
	})
	check(clouds.Enabled == true and clouds.Cover >= 0.8, "Storm weather thickens CityClouds cover")

	envCallbacks[1]({
		dayPhase = 0.5,
		streetlightsOn = false,
		weatherId = "Cloudy",
		rainRate = 0,
		snowPrecip = false,
		brightness = 1.8,
		ambient = { 0.4, 0.42, 0.46 },
		outdoorAmbient = { 0.5, 0.52, 0.56 },
		fogEnd = 2000,
		seasonId = "Spring",
	})
	check(
		math.abs(clouds.Cover - 0.72) < 1e-4 and math.abs(clouds.Density - 0.74) < 1e-4,
		"Cloudy weather applies overcast CityClouds cover (0.72) and density (0.74)"
	)

	local colorFx = mockLighting:FindFirstChild("CityColorCorrection")
	local sunRaysFx = mockLighting:FindFirstChild("CitySunRays")
	envCallbacks[1]({
		dayPhase = 0.5,
		streetlightsOn = false,
		weatherId = "Clear",
		rainRate = 0,
		snowPrecip = false,
		brightness = 2.0,
		ambient = { 0.5, 0.5, 0.5 },
		outdoorAmbient = { 0.5, 0.5, 0.5 },
		fogEnd = 2600,
		seasonId = "Spring",
	})
	local middayRays = sunRaysFx.Intensity
	local middayTintB = colorFx.TintColor.B
	envCallbacks[1]({
		dayPhase = 0.745,
		streetlightsOn = false,
		weatherId = "Clear",
		rainRate = 0,
		snowPrecip = false,
		brightness = 1.7,
		ambient = { 0.5, 0.45, 0.4 },
		outdoorAmbient = { 0.5, 0.45, 0.4 },
		fogEnd = 2400,
		seasonId = "Spring",
	})
	check(
		sunRaysFx.Intensity > middayRays and colorFx.TintColor.B < middayTintB,
		"Golden hour warms CityColorCorrection tint and lifts CitySunRays intensity"
	)

	-- Night window glow uses varied colors + dimmed bucket and restores in daytime
	envCallbacks[1]({
		dayPhase = 0.02,
		streetlightsOn = true,
		weatherId = "Clear",
		rainRate = 0,
		snowPrecip = false,
		brightness = 0.4,
		ambient = { 0.1, 0.12, 0.18 },
		outdoorAmbient = { 0.15, 0.18, 0.24 },
		fogEnd = 1600,
		seasonId = "Spring",
	})
	local distinctColors: { [string]: boolean } = {}
	local neonCount, dimmedCount = 0, 0
	for _, w in taggedWindows do
		if w.Material == roblox.Enum.Material.Neon then
			neonCount += 1
			local key = string.format(
				"%d,%d,%d",
				math.round(w.Color.R * 255),
				math.round(w.Color.G * 255),
				math.round(w.Color.B * 255)
			)
			distinctColors[key] = true
		elseif w.Transparency > 0.4 then
			dimmedCount += 1
		end
	end
	local colorCount = 0
	for _ in distinctColors do
		colorCount += 1
	end
	check(
		neonCount >= 4 and colorCount >= 2 and dimmedCount >= 1,
		"Night CityWindowGlow varies window colors and dims a quarter of panes"
	)
	envCallbacks[1]({
		dayPhase = 0.5,
		streetlightsOn = false,
		weatherId = "Clear",
		rainRate = 0,
		snowPrecip = false,
		brightness = 2.0,
		ambient = { 0.5, 0.5, 0.5 },
		outdoorAmbient = { 0.5, 0.5, 0.5 },
		fogEnd = 2600,
		seasonId = "Spring",
	})
	check(
		taggedWindows[1].Material == roblox.Enum.Material.Glass
			and math.abs(taggedWindows[1].Transparency - 0.32) < 1e-4,
		"Daytime restores original CityWindowGlow material and transparency"
	)

	EnvCtrl.applySettings({ visualQuality = 1, dayNightEnabled = true, weatherEnabled = true })
	check(clouds.Enabled == false, "Low visualQuality=1 disables CityClouds for mobile performance")
end

print(string.format("PublishPolish: %d release/polish checks passed.", passed))
