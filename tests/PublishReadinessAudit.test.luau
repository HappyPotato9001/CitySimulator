local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

local passed = 0
local function check(cond, msg)
	assert(cond, msg)
	passed += 1
end

local function load(path, siblings, envExtra)
	local env = table.clone(rb)
	env.require = assert
	env.script = { Parent = siblings }
	if envExtra then
		for k, v in envExtra do
			env[k] = v
		end
	end
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		environment = env,
		injectGlobals = true,
		debugName = path,
	})()
end

-- 1. Production ReleaseConfig defaults
do
	local release = load("shared/ReleaseConfig", {})
	check(release.VERSION == "1.0.0", "ReleaseConfig.VERSION must be 1.0.0 for this RC")
	check(release.ENABLE_PUBLIC_LOBBY == true, "ReleaseConfig.ENABLE_PUBLIC_LOBBY must default to true")
	for _, flag in
		{
			"ENABLE_ANALYTICS",
			"ENABLE_MONETIZATION",
			"ENABLE_EXTERNAL_ASSET_LOADING",
			"ENABLE_LARGE_BUILDINGS",
			"ENABLE_FACADE_STYLES",
			"ENABLE_TOWER_INTERIORS",
			"ENABLE_HUD_LAYOUT",
			"ENABLE_SCALE_PROBE",
			"ENABLE_EXPRESS_PREVIEW",
			"ENABLE_PILOT_ENTRANCES",
			"ENABLE_STUDIO_LOBBY_PREVIEW",
		}
	do
		check(release[flag] == false, "ReleaseConfig." .. flag .. " must default to false")
	end
end

-- 2. Scan src/ for unverified rbxassetid strings or bare print() outside Log.luau
do
	local allowedPrint = {
		["src/shared/Log.luau"] = true,
		["src/server/Services/StudioPerfHarness.luau"] = true,
		["src/server/Services/StudioScaleProbe.luau"] = true,
	}
	local function scanDir(dir)
		for _, name in fs.readDir(dir) do
			local full = dir .. "/" .. name
			if fs.isDir(full) then
				scanDir(full)
			elseif string.sub(name, -5) == ".luau" then
				local src = fs.readFile(full)
				for _, line in string.split(src, "\n") do
					local codeOnly = string.split(line, "--")[1] or ""
					check(string.find(codeOnly, "rbxassetid://", 1, true) == nil, "Unverified rbxassetid in " .. full)
					if not allowedPrint[full] then
						check(string.match(codeOnly, "%f[%w_]print%s*%(") == nil, "Bare print() in " .. full)
					end
				end
			end
		end
	end
	scanDir("src")
end

-- 3. Remotes initServer / getClient name parity
do
	local remSrc = fs.readFile("src/shared/Remotes.luau")
	local initSection = string.match(remSrc, "function Remotes%.initServer%(%)(.-)function Remotes%.getClient")
	local clientSection = string.match(remSrc, "function Remotes%.getClient%(%)(.-)return Remotes")
	check(initSection ~= nil and clientSection ~= nil, "Remotes initServer & getClient found")
	local serverSet, clientSet = {}, {}
	local sCount, cCount = 0, 0
	for name in string.gmatch(initSection, "([%w_]+)%s*=%s*ensureRemote") do
		serverSet[name] = true
		sCount += 1
	end
	for name in string.gmatch(clientSection, "([%w_]+)%s*=%s*waitForRemote") do
		clientSet[name] = true
		cCount += 1
	end
	check(sCount > 0 and sCount == cCount, "Remotes server/client remote counts match")
	for name in serverSet do
		check(clientSet[name] == true, "Missing client remote: " .. name)
	end
end

-- 4. Client boot & Garage remote resilience checks
do
	local clientInit = fs.readFile("src/client/init.client.luau")
	check(
		string.find(clientInit, 'Controllers:WaitForChild("TrainHudController"', 1, true) ~= nil,
		"Client boot uses timed WaitForChild for TrainHudController"
	)

	local express = fs.readFile("src/client/ExpressPreview.client.luau")
	local studioIdx = string.find(express, "IsStudio()", 1, true)
	local waitIdx = string.find(express, 'WaitForChild("Shared"', 1, true)
	check(studioIdx ~= nil and waitIdx ~= nil and studioIdx < waitIdx, "ExpressPreview checks IsStudio before waiting")
	check(string.find(express, 'WaitForChild("Shared", 15)', 1, true) ~= nil, "ExpressPreview WaitForChild is bounded")

	local gmClient = fs.readFile("src/client/Controllers/GameplayModeController.luau")
	check(
		string.find(gmClient, "pcall(function()\n\t\t\t\treturn remotes.PurchaseVehicle:InvokeServer()", 1, true) ~= nil,
		"Garage PurchaseVehicle wrapped in pcall"
	)
	check(
		string.find(gmClient, "pcall(function()\n\t\t\t\t\treturn remotes.EnterVehicle:InvokeServer(", 1, true) ~= nil,
		"Garage EnterVehicle wrapped in pcall"
	)
	check(
		string.find(gmClient, "pcall(function()\n\t\t\t\treturn remotes.RecoverVehicle:InvokeServer(", 1, true) ~= nil,
		"Garage RecoverVehicle wrapped in pcall"
	)
end

-- 5. PublicLobbyService rate limiting, instant cancel, UseJumpPower & PlayerRemoving cleanup
do
	local LobbyQueue = load("shared/LobbyQueue", {})
	local scale = load("shared/PlayerScaleRules", {})
	local function makeAttrObj(base)
		local attrs = {}
		function base:SetAttribute(k, v)
			attrs[k] = v
		end
		function base:GetAttribute(k)
			return attrs[k]
		end
		return base
	end
	local fakeLobby = makeAttrObj({})
	local readyListeners, partyListeners, removeListeners = {}, {}, {}
	local eventIndex = 0
	local now = 10
	local players = {}

	local hum = rb.Instance.new("Humanoid")
	hum.UseJumpPower = false
	hum.JumpPower = 50
	local char = rb.Instance.new("Model")
	hum.Parent = char

	local p1 = makeAttrObj({ UserId = 501, Name = "Mayor1", DisplayName = "Mayor1", Character = char })
	local p2 = makeAttrObj({ UserId = 502, Name = "Mayor2", DisplayName = "Mayor2" })
	players[501] = p1
	players[502] = p2

	local env = table.clone(rb)
	env.require = assert
	env.workspace = rb.Instance.new("Folder")
	env.os = {
		clock = function()
			return now
		end,
	}
	env.task = {
		spawn = function() end,
		wait = function() end,
	}
	env.script = {
		Parent = {
			LobbyPlaza = luau.load(fs.readFile("src/server/Services/LobbyPlaza.luau"), {
				environment = table.clone(rb),
				injectGlobals = true,
			})(),
		},
	}
	env.Instance = {
		new = function(cls)
			if cls == "Folder" then
				return fakeLobby
			elseif cls == "RemoteEvent" then
				eventIndex += 1
				local idx = eventIndex
				return {
					Name = "",
					Parent = nil,
					OnServerEvent = {
						Connect = function(_, fn)
							if idx == 1 then
								table.insert(readyListeners, fn)
							else
								table.insert(partyListeners, fn)
							end
						end,
					},
				}
			end
			return rb.Instance.new(cls)
		end,
	}
	env.game = {
		PlaceId = 123,
		GetService = function(_, name)
			if name == "Players" then
				return {
					PlayerAdded = { Connect = function() end },
					PlayerRemoving = {
						Connect = function(_, fn)
							table.insert(removeListeners, fn)
						end,
					},
					GetPlayers = function()
						return { p1, p2 }
					end,
					GetPlayerByUserId = function(_, uid)
						return players[uid]
					end,
				}
			elseif name == "ReplicatedStorage" then
				return { Shared = { LobbyQueue = LobbyQueue, PlayerScaleRules = scale } }
			elseif name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
				}
			elseif name == "TeleportService" then
				return { TeleportInitFailed = { Connect = function() end } }
			elseif name == "Lighting" then
				return rb.Instance.new("Lighting")
			end
			return nil
		end,
	}
	local pubLobby = luau.load(fs.readFile("src/server/Services/PublicLobbyService.luau"), {
		environment = env,
		injectGlobals = true,
		debugName = "PublicLobbyService",
	})()
	pubLobby.start()

	check(hum.UseJumpPower == true, "Lobby scaling enables UseJumpPower on Humanoid")
	check(hum.JumpPower == scale.PLAYER_JUMP_POWER, "Lobby scaling sets configured JumpPower")

	-- Ready + instant cancel (<0.2s) succeeds
	readyListeners[1](p1, true)
	check(p1:GetAttribute("CityLobbyStage") == "Ready", "Ready up queues player")
	now += 0.05
	readyListeners[1](p1, false)
	check(p1:GetAttribute("CityLobbyStage") == "Idle", "Cancel queue bypasses debounce immediately")

	-- Party spam within 0.25s is throttled
	now = 20
	partyListeners[1](p1, { kind = "host", open = true })
	check(p1:GetAttribute("CityLobbyPartyOpen") == true, "First party host action applied")
	now += 0.05
	partyListeners[1](p1, { kind = "host", open = false })
	check(p1:GetAttribute("CityLobbyPartyOpen") == true, "Rapid duplicate party toggle within 0.25s throttled")
	now += 0.3
	partyListeners[1](p1, { kind = "host", open = false })
	check(p1:GetAttribute("CityLobbyPartyOpen") == false, "Party toggle allowed after 0.25s cooldown")

	-- PlayerRemoving clears state cleanly
	removeListeners[1](p2)
	check(fakeLobby:GetAttribute("Connected") == 1, "PlayerRemoving updates lobby connected count")
end

-- 6. GameplayModeService UseJumpPower & bounded disconnected player LoadCharacter guard
do
	local shared = {}
	local sharedEnv = {
		game = {
			GetService = function()
				return {
					IsStudio = function()
						return false
					end,
				}
			end,
		},
	}
	for _, mod in { "Types", "Config", "GridUtil", "GameplayModeConfig", "PlayerScaleRules", "Log" } do
		shared[mod] = load("shared/" .. mod, shared, sharedEnv)
	end
	local hum = rb.Instance.new("Humanoid")
	hum.UseJumpPower = false
	hum.JumpPower = 50
	local char = rb.Instance.new("Model")
	local hrp = rb.Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Parent = char
	hum.Parent = char

	local noopEvent = { Connect = function() end }
	local connectedPlayer = {
		UserId = 1,
		Character = char,
		Parent = rb.Instance.new("Folder"),
		CharacterAdded = noopEvent,
		CharacterAppearanceLoaded = noopEvent,
	}
	function connectedPlayer:LoadCharacter() end
	local disconnectedPlayer = {
		UserId = 2,
		Character = nil,
		Parent = nil,
		CharacterAdded = noopEvent,
		CharacterAppearanceLoaded = noopEvent,
	}
	function disconnectedPlayer:LoadCharacter() end

	local env = table.clone(rb)
	env.require = assert
	env.task = {
		spawn = function(fn, ...)
			fn(...)
		end,
		wait = function() end,
	}
	env.script = {
		Parent = {
			RoadService = {
				getAllRoadCells = function()
					return {}
				end,
			},
			TerrainService = {
				getWorldY = function()
					return 0
				end,
			},
			PlayableVehicleService = {
				getOccupancy = function()
					return nil
				end,
			},
			InteriorService = {
				isInside = function()
					return false
				end,
			},
			RailSimulationService = { exitPlayer = function() end },
		},
	}
	env.game = {
		GetService = function(_, name)
			if name == "Players" then
				return {
					PlayerAdded = { Connect = function() end },
					PlayerRemoving = { Connect = function() end },
					GetPlayers = function()
						return { connectedPlayer }
					end,
				}
			elseif name == "RunService" then
				return {
					IsStudio = function()
						return false
					end,
				}
			end
			return { Shared = shared }
		end,
	}
	local gm = luau.load(fs.readFile("src/server/Services/GameplayModeService.luau"), {
		environment = env,
		injectGlobals = true,
		debugName = "GameplayModeService",
	})()
	gm.init({
		GameplayModeChanged = { FireClient = function() end },
	})
	check(hum.UseJumpPower == true, "GameplayModeService enables UseJumpPower")
	check(
		math.abs(hum.JumpPower - shared.PlayerScaleRules.PLAYER_JUMP_POWER) < 1e-4
			and math.abs(hum.WalkSpeed - shared.PlayerScaleRules.PLAYER_WALK_SPEED) < 1e-4,
		"GameplayModeService applies scaled WalkSpeed and JumpPower"
	)

	local res = gm.setMode(disconnectedPlayer, "Citizen")
	check(
		res.ok == false and res.message == "Character is not ready",
		"Disconnected player setMode aborts without hang"
	)
end

print(string.format("PublishReadinessAudit: %d checks passed.", passed))
