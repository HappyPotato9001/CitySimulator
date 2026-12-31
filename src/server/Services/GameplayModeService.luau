--!strict
--[[
	Phase 11 — authoritative gameplay mode (Manager / Citizen / Drive / Fly).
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
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local Types = require(ReplicatedStorage.Shared.Types)

local RoadService = require(script.Parent.RoadService)
local TerrainService = require(script.Parent.TerrainService)
local PlayableVehicleService = require(script.Parent.PlayableVehicleService)
local InteriorService = require(script.Parent.InteriorService)
local RailSimulationService = require(script.Parent.RailSimulationService)

local GameplayModeService = {}

local modes: { [number]: string } = {} -- userId → mode
local remotes: any = nil
local R15_SCALE_VALUES = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }

local function applyCharacterScale(character: Model, force: boolean?)
	local target = PlayerScaleRules.PLAYER_CHARACTER_SCALE
	local humanoidInst = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if not humanoidInst or not humanoidInst:IsA("Humanoid") then
		return
	end
	local humanoid = humanoidInst
	if force or character:GetAttribute("CityCharacterScale") ~= target then
		local scaled = pcall(function()
			(character :: any):ScaleTo(target)
		end)
		if not scaled and humanoid.RigType == Enum.HumanoidRigType.R15 then
			for _, valueName in R15_SCALE_VALUES do
				local value = humanoid:FindFirstChild(valueName)
				if value and value:IsA("NumberValue") then
					local baseAttr = value:GetAttribute("CityBaseScale")
					local base = if typeof(baseAttr) == "number" and baseAttr > 0 then baseAttr else value.Value
					value:SetAttribute("CityBaseScale", base)
					value.Value = base * target
				end
			end
		end
		character:SetAttribute("CityCharacterScale", target)
	end
	humanoid.WalkSpeed = PlayerScaleRules.PLAYER_WALK_SPEED
	humanoid.UseJumpPower = true
	humanoid.JumpPower = PlayerScaleRules.PLAYER_JUMP_POWER
end

local function bindPlayerCharacter(player: Player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(applyCharacterScale, character, true)
	end)
	player.CharacterAppearanceLoaded:Connect(function(character)
		task.spawn(applyCharacterScale, character, true)
	end)
	if player.Character then
		task.spawn(applyCharacterScale, player.Character, true)
	end
end

local function pickCitizenSpawn(): CFrame
	local roads = RoadService.getAllRoadCells()
	-- Try a few starting points across the city before using the map origin.
	if #roads > 0 then
		local first = math.random(1, #roads)
		for offset = 0, #roads - 1 do
			local cell = roads[(first + offset - 1) % #roads + 1]
			local walk = RoadService.getPedestrianSurface(cell.x, cell.z)
			if walk then
				return CFrame.new(walk + Vector3.new(0, GameplayModeConfig.CITIZEN_SPAWN_HEIGHT, 0))
			end
		end
	end
	local center = math.floor(Config.MAP_CELLS / 2)
	local y = TerrainService.getWorldY(center, center) + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
	return CFrame.new(GridUtil.gridToWorld(center, center, y))
end

local function pickVehicleSpawn(mode: string): CFrame
	local cell = if mode == "Drive" then GameplayModeConfig.GARAGE_CELL else GameplayModeConfig.HELI_PAD_CELL
	local y = Config.MAP_HEIGHT + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
	if TerrainService.getWorldY then
		y = TerrainService.getWorldY(cell.x, cell.z) + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
	end
	return CFrame.new(GridUtil.gridToWorld(cell.x, cell.z, y))
end

function GameplayModeService.getMode(player: Player): string
	return modes[player.UserId] or "Manager"
end

function GameplayModeService.setMode(player: Player, mode: string): Types.ActionResult
	local valid = false
	for _, m in GameplayModeConfig.MODES do
		if m == mode then
			valid = true
			break
		end
	end
	if not valid then
		return { ok = false, message = "Invalid mode" }
	end

	local prev = modes[player.UserId] or "Manager"
	if prev == mode then
		return { ok = true, message = "Already in " .. mode, mode = mode } :: any
	end

	-- Leave vehicles / interiors when changing modes
	if InteriorService.isInside(player) then
		InteriorService.exit(player)
	end
	if PlayableVehicleService.getOccupancy(player) then
		PlayableVehicleService.exitVehicle(player)
	end
	RailSimulationService.exitPlayer(player, "mode")

	modes[player.UserId] = mode
	local spawnCf: CFrame? = nil

	if mode == "Citizen" or mode == "Drive" or mode == "Fly" then
		local shouldTeleport = mode == "Drive" or mode == "Fly" or (mode == "Citizen" and prev == "Manager")
		spawnCf = if shouldTeleport
			then (if mode == "Citizen" then pickCitizenSpawn() else pickVehicleSpawn(mode))
			else nil
		local character = player.Character
		if not character then
			player:LoadCharacter()
			local deadline = os.clock() + 5
			while not player.Character and player.Parent and os.clock() < deadline do
				task.wait(0.1)
			end
			character = player.Character
		end
		if not player.Parent or not character then
			return { ok = false, message = "Character is not ready" }
		end
		local hrp = character:WaitForChild("HumanoidRootPart", 5)
		if hrp and hrp:IsA("BasePart") then
			hrp.Anchored = false
			if spawnCf then
				hrp.CFrame = spawnCf
				hrp.AssemblyLinearVelocity = Vector3.zero
			end
		end
		applyCharacterScale(character, false)
	end

	if remotes and remotes.GameplayModeChanged then
		remotes.GameplayModeChanged:FireClient(player, {
			mode = mode,
			spawn = if spawnCf then { x = spawnCf.X, y = spawnCf.Y, z = spawnCf.Z } else nil,
			prev = prev,
		})
	end

	return {
		ok = true,
		message = "Mode: " .. mode,
		mode = mode,
		spawn = if spawnCf then { x = spawnCf.X, y = spawnCf.Y, z = spawnCf.Z } else nil,
	} :: any
end

function GameplayModeService.init(remoteMap: any)
	remotes = remoteMap
	Players.PlayerAdded:Connect(bindPlayerCharacter)
	for _, player in Players:GetPlayers() do
		bindPlayerCharacter(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		modes[player.UserId] = nil
	end)
	debugLog("[GameplayModeService] Ready")
end

return GameplayModeService
