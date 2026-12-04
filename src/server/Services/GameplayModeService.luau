--!strict
--[[
	Phase 11 — authoritative gameplay mode (Manager / Citizen / Drive / Fly).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local RoadService = require(script.Parent.RoadService)
local TerrainService = require(script.Parent.TerrainService)
local PlayableVehicleService = require(script.Parent.PlayableVehicleService)
local InteriorService = require(script.Parent.InteriorService)
local RailSimulationService = require(script.Parent.RailSimulationService)

local GameplayModeService = {}

local modes: { [number]: string } = {} -- userId → mode
local remotes: any = nil

local function pickCitizenSpawn(): CFrame
	local roads = RoadService.getAllRoadCells()
	local cell: { x: number, z: number }?
	if #roads > 0 then
		cell = roads[math.random(1, #roads)]
	else
		cell = { x = math.floor(Config.MAP_CELLS / 2), z = math.floor(Config.MAP_CELLS / 2) }
	end
	local y = Config.MAP_HEIGHT + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
	if TerrainService.getWorldY then
		y = TerrainService.getWorldY(cell.x, cell.z) + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
	end
	-- Offset toward sidewalk
	local world = GridUtil.gridToWorld(cell.x, cell.z, y) + Vector3.new(2.2, 0, 0)
	return CFrame.new(world)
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
		spawnCf = if mode == "Citizen" then pickCitizenSpawn() else pickVehicleSpawn(mode)
		local character = player.Character
		if not character then
			player:LoadCharacter()
			character = player.Character or player.CharacterAdded:Wait()
		end
		local hrp = character:WaitForChild("HumanoidRootPart", 5)
		if hrp and hrp:IsA("BasePart") then
			hrp.Anchored = false
			hrp.CFrame = spawnCf
			hrp.AssemblyLinearVelocity = Vector3.zero
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = 16
			humanoid.JumpPower = 50
		end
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
	Players.PlayerRemoving:Connect(function(player)
		modes[player.UserId] = nil
	end)
	print("[GameplayModeService] Ready")
end

return GameplayModeService
