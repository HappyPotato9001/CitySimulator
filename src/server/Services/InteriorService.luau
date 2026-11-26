--!strict
--[[
	Phase 11 — modular enterable interiors (teleport rooms).
	Representative set only; extensible via INTERIOR_TYPES.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local BuildingService = require(script.Parent.BuildingService)

local InteriorService = {}

type Session = {
	buildingId: string,
	returnCFrame: CFrame,
	interiorType: string,
}

local folder: Folder? = nil
local rooms: { [string]: Model } = {} -- interiorType → room model
local sessions: { [number]: Session } = {} -- userId

local function ensureFolder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(GameplayModeConfig.FOLDER_INTERIORS)
	if existing and existing:IsA("Folder") then
		folder = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = GameplayModeConfig.FOLDER_INTERIORS
	f.Parent = city
	folder = f
	return f
end

local function makeRoom(name: string, index: number, color: Color3): Model
	local model = Instance.new("Model")
	model.Name = "Interior_" .. name
	local origin = Vector3.new(index * 60, GameplayModeConfig.INTERIOR_Y, 0)

	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Anchored = true
	floor.CanCollide = true
	floor.Size = Vector3.new(28, 1, 28)
	floor.Material = Enum.Material.Wood
	floor.Color = Color3.fromRGB(120, 95, 70)
	floor.Position = origin
	floor.Parent = model

	local ceiling = Instance.new("Part")
	ceiling.Name = "Ceiling"
	ceiling.Anchored = true
	ceiling.CanCollide = true
	ceiling.Size = Vector3.new(28, 0.5, 28)
	ceiling.Material = Enum.Material.Concrete
	ceiling.Color = Color3.fromRGB(200, 200, 205)
	ceiling.Position = origin + Vector3.new(0, 10, 0)
	ceiling.Parent = model

	for _, wall in
		{
			{ Vector3.new(28, 10, 1), Vector3.new(0, 5, 14) },
			{ Vector3.new(28, 10, 1), Vector3.new(0, 5, -14) },
			{ Vector3.new(1, 10, 28), Vector3.new(14, 5, 0) },
			{ Vector3.new(1, 10, 28), Vector3.new(-14, 5, 0) },
		}
	do
		local w = Instance.new("Part")
		w.Name = "Wall"
		w.Anchored = true
		w.CanCollide = true
		w.Size = wall[1]
		w.Color = color
		w.Material = Enum.Material.SmoothPlastic
		w.Position = origin + wall[2]
		w.Parent = model
	end

	-- Door opening (gap on -Z) + exit pad
	local exitPad = Instance.new("Part")
	exitPad.Name = "ExitPad"
	exitPad.Anchored = true
	exitPad.CanCollide = true
	exitPad.Size = Vector3.new(4, 0.3, 2)
	exitPad.Color = Color3.fromRGB(80, 140, 200)
	exitPad.Material = Enum.Material.Neon
	exitPad.Position = origin + Vector3.new(0, 0.65, -12)
	exitPad.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ExitPrompt"
	prompt.ActionText = GameplayModeConfig.EXIT_PROMPT
	prompt.ObjectText = "Street"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = exitPad

	-- Simple furniture
	local tablePart = Instance.new("Part")
	tablePart.Name = "Table"
	tablePart.Anchored = true
	tablePart.CanCollide = true
	tablePart.Size = Vector3.new(6, 1.2, 3)
	tablePart.Color = Color3.fromRGB(90, 70, 50)
	tablePart.Material = Enum.Material.Wood
	tablePart.Position = origin + Vector3.new(0, 1.1, 2)
	tablePart.Parent = model

	local light = Instance.new("PointLight")
	light.Brightness = 1.5
	light.Range = 24
	light.Parent = ceiling

	local spawn = Instance.new("Part")
	spawn.Name = "Spawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Size = Vector3.new(2, 1, 2)
	spawn.Position = origin + Vector3.new(0, 3, -6)
	spawn.Parent = model

	model.PrimaryPart = floor
	model:SetAttribute("InteriorType", name)
	model.Parent = folder
	return model
end

local function resolveInteriorType(building: Types.BuildingData): string?
	if building.zoneType == "Residential" then
		if building.level >= 3 then
			return "ApartmentLobby"
		end
		return "House"
	elseif building.zoneType == "Commercial" then
		if building.level >= 4 then
			return "OfficeLobby"
		end
		return "Shop"
	end
	return nil
end

function InteriorService.buildRooms()
	ensureFolder()
	if folder then
		folder:ClearAllChildren()
	end
	rooms = {}
	local defs = {
		{ "House", Color3.fromRGB(210, 200, 185) },
		{ "Shop", Color3.fromRGB(180, 200, 220) },
		{ "OfficeLobby", Color3.fromRGB(160, 170, 185) },
		{ "PoliceLobby", Color3.fromRGB(90, 110, 150) },
		{ "HospitalLobby", Color3.fromRGB(230, 235, 240) },
		{ "ApartmentLobby", Color3.fromRGB(190, 185, 175) },
	}
	for i, def in defs do
		rooms[def[1]] = makeRoom(def[1], i, def[2])
	end
	print("[InteriorService] Rooms ready")
end

function InteriorService.canEnterBuilding(buildingId: string): (boolean, string?)
	local b = BuildingService.getBuildingById(buildingId)
	if not b then
		return false, "Building not found"
	end
	local t = resolveInteriorType(b)
	if not t or not rooms[t] then
		return false, "No interior for this building"
	end
	return true, t
end

function InteriorService.enter(player: Player, buildingId: string): Types.ActionResult
	if sessions[player.UserId] then
		return { ok = false, message = "Already inside" }
	end
	local ok, interiorType = InteriorService.canEnterBuilding(buildingId)
	if not ok or not interiorType then
		return { ok = false, message = interiorType or "Cannot enter" }
	end
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return { ok = false, message = "No character" }
	end
	local room = rooms[interiorType]
	local spawn = room:FindFirstChild("Spawn")
	if not spawn or not spawn:IsA("BasePart") then
		return { ok = false, message = "Interior missing spawn" }
	end
	sessions[player.UserId] = {
		buildingId = buildingId,
		returnCFrame = hrp.CFrame,
		interiorType = interiorType,
	}
	hrp.CFrame = spawn.CFrame + Vector3.new(0, 2, 0)
	return { ok = true, message = "Entered " .. interiorType, interiorType = interiorType } :: any
end

function InteriorService.exit(player: Player): Types.ActionResult
	local session = sessions[player.UserId]
	if not session then
		return { ok = false, message = "Not inside" }
	end
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		hrp.CFrame = session.returnCFrame
	end
	sessions[player.UserId] = nil
	return { ok = true, message = "Exited to street" }
end

function InteriorService.isInside(player: Player): boolean
	return sessions[player.UserId] ~= nil
end

function InteriorService.releasePlayer(player: Player)
	if sessions[player.UserId] then
		InteriorService.exit(player)
	end
end

--- Attach ProximityPrompt to building models that support interiors.
function InteriorService.attachEntrancePrompts()
	local city = MapService.getCityFolder()
	local buildingsFolder = city:FindFirstChild(Config.FOLDER_BUILDINGS)
	if not buildingsFolder then
		return
	end
	for _, model in buildingsFolder:GetChildren() do
		if model:IsA("Model") then
			local body = model:FindFirstChild("Body")
			if body and body:IsA("BasePart") then
				local bid = body:GetAttribute("BuildingId")
				if typeof(bid) == "string" then
					local can, _ = InteriorService.canEnterBuilding(bid)
					if can then
						local existing = body:FindFirstChild("EnterInteriorPrompt")
						if not existing then
							local prompt = Instance.new("ProximityPrompt")
							prompt.Name = "EnterInteriorPrompt"
							prompt.ActionText = GameplayModeConfig.ENTER_PROMPT
							prompt.ObjectText = "Building"
							prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
							prompt.RequiresLineOfSight = false
							prompt.Parent = body
							prompt:SetAttribute("BuildingId", bid)
						end
					end
				end
			end
		end
	end
end

function InteriorService.init()
	InteriorService.buildRooms()
	Players.PlayerRemoving:Connect(function(player)
		InteriorService.releasePlayer(player)
	end)
	-- Periodic prompt attach for new buildings
	task.spawn(function()
		while true do
			task.wait(8)
			pcall(InteriorService.attachEntrancePrompts)
		end
	end)
	print("[InteriorService] Ready")
end

return InteriorService
