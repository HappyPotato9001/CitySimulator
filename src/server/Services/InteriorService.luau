--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SimulationConfig = require(ReplicatedStorage.Shared.SimulationConfig)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local InteriorRules = require(ReplicatedStorage.Shared.InteriorRules)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Types = require(ReplicatedStorage.Shared.Types)

local BuildingService = require(script.Parent.BuildingService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local InteriorRoom = require(script.Parent.InteriorRoom)
local MapService = require(script.Parent.MapService)
local TerrainService = require(script.Parent.TerrainService)
local CitizenPresentationService = require(script.Parent.CitizenPresentationService)

local Architecture = require(script.Parent.Architecture)
local InteriorService = {}
type Room = {
	model: Model,
	origin: Vector3,
	slot: number,
	light: PointLight,
	layout: PlayerScaleRules.RoomLayout,
	occupants: number,
	upper: Model?,
	upstairs: number,
}
type Session = {
	id: string,
	room: Room,
	spawnSlot: number,
	floor: number,
	lastLift: number,
	character: Model,
	returnCFrame: CFrame,
	died: RBXScriptConnection?,
}

local rooms: { [string]: Room } = {}
local sessions: { [Player]: Session } = {}
local pendingReturns: { [Player]: { cf: CFrame, previousCharacter: Model? } } = {}
local folder: Folder
local closed = false
local lowQuality = false
local readLowQuality: (() -> boolean)? = nil

local function doorwayFor(id: string): Attachment?
	local model = BuildingService.getBuildingModel(id)
	local entrance = model and model.Parent and model:FindFirstChild("Entrance")
	local attachment = entrance and entrance:FindFirstChild("InteriorDoor")
	return if attachment and attachment:IsA("Attachment") then attachment else nil
end

local function rootFor(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function move(root: BasePart, cf: CFrame)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = cf
end

local function roomSpawn(origin: Vector3, depth: number, slot: number, root: BasePart, humanoid: Humanoid): CFrame
	local x, z = InteriorRules.spawnOffset(slot, depth)
	local y = InteriorRules.FLOOR_TOP + humanoid.HipHeight + root.Size.Y / 2 + 0.08
	return CFrame.new(origin + Vector3.new(x, y, z)) * CFrame.Angles(0, math.pi, 0)
end

local function retryReturn(player: Player, character: Model?)
	local pending = pendingReturns[player]
	if not pending or character == pending.previousCharacter then
		return
	end
	local root = rootFor(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 and pcall(move, root, pending.cf) then
		pendingReturns[player] = nil
	end
end

local function returnAt(door: Attachment, root: BasePart, character: Model): CFrame
	local facing = door.WorldCFrame.LookVector
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character }
	overlap.RespectCanCollide = true
	for _, distance in { 3.2, 4.6, 6.2, 7.8 } do
		local point = door.WorldPosition + facing * distance
		local x, z = GridUtil.worldToGrid(point)
		if GridUtil.inBounds(x, z) then
			local y = TerrainService.getWorldY(x, z) + GameplayModeConfig.CITIZEN_SPAWN_HEIGHT
			local cf = CFrame.lookAlong(Vector3.new(point.X, y, point.Z), facing)
			local wideW, wideH = PlayerScaleRules.scaledAvatarSize(true)
			if #workspace:GetPartBoundsInBox(cf, Vector3.new(wideW, wideH, wideW), overlap) == 0 then
				return cf
			end
		end
	end
	return root.CFrame + Vector3.new(0, 0.5, 0)
end

local function updateStats()
	if not RunService:IsStudio() then
		return
	end
	local count, occupants, parts = 0, 0, 0
	for _, room in rooms do
		count += if room.upper then 2 else 1
		occupants += room.occupants
		for _, instance in room.model:GetDescendants() do
			if instance:IsA("BasePart") then
				parts += 1
			end
		end
	end
	folder:SetAttribute("ActiveInteriors", count)
	folder:SetAttribute("InteriorOccupants", occupants)
	folder:SetAttribute("InteriorParts", parts)
end

local function finish(player: Player, respawn: boolean)
	local session = sessions[player]
	if not session then
		return
	end
	local root = rootFor(player.Character)
	local returned = root ~= nil
		and player.Character == session.character
		and not respawn
		and pcall(move, root, session.returnCFrame)
	if not returned and player.Parent == Players then
		pendingReturns[player] = {
			cf = session.returnCFrame,
			previousCharacter = if respawn then session.character else nil,
		}
	end
	sessions[player] = nil
	if session.died then
		session.died:Disconnect()
	end
	player:SetAttribute("InteriorName", nil)
	player:SetAttribute("InteriorDetails", nil)
	player:SetAttribute("InteriorFloor", nil)
	player:SetAttribute("InteriorNotice", nil)
	local room = session.room
	if session.floor == 2 then
		room.upstairs = math.max(0, room.upstairs - 1)
	end
	if room.upstairs <= 0 and room.upper then
		room.upper:Destroy()
		room.upper = nil
	end
	room.occupants = math.max(0, room.occupants - 1)
	if room.occupants == 0 then
		rooms[session.id] = nil
		room.model:Destroy()
	end
	updateStats()
end

function InteriorService.evacuateAll()
	local active: { Player } = {}
	for player in sessions do
		table.insert(active, player)
	end
	for _, player in active do
		finish(player, false)
	end
end

local function refreshQuality()
	local reader = readLowQuality
	if reader then
		local low = reader()
		if low and not lowQuality then
			InteriorService.evacuateAll()
		end
		lowQuality = low
	end
end

local function evacuateBuilding(id: string)
	local active: { Player } = {}
	for player, session in sessions do
		if session.id == id then
			table.insert(active, player)
		end
	end
	for _, player in active do
		finish(player, false)
	end
end

local function describe(building: Types.BuildingData): string
	if building.zoneType == "Residential" then
		return string.format("Residents %d / %d", building.occupied, building.capacity)
	end
	local jobs = string.format("Jobs filled %d / %d", building.occupied, building.capacity)
	return (if building.operational then "Open · " else "Closed · ") .. jobs
end

local function installLift(room: Room, model: Model, origin: Vector3, floor: number, seed: number)
	local button = Instance.new("Part")
	button.Name = "Lift panel"
	button.Anchored = true
	button.CanCollide = false
	button.Size = Vector3.new(0.25, 2, 2)
	button.Position = origin
		+ Vector3.new(
			room.layout.width / 2 - PlayerScaleRules.INTERIOR_WALL_THICKNESS - 0.15,
			InteriorRules.FLOOR_TOP + 2.6,
			0
		)
	button.Color = Color3.fromRGB(86, 120, 133)
	button.Parent = model
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "LiftPrompt"
	prompt.KeyboardKeyCode = Enum.KeyCode.L
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.ObjectText = "Lift"
	prompt.ActionText = if floor == 1 then "Office floor" else "Lobby"
	prompt.MaxActivationDistance = 10
	prompt.HoldDuration = 0.3
	prompt.Parent = button
	prompt.Triggered:Connect(function(player)
		local session = sessions[player]
		local root = rootFor(player.Character)
		if
			not session
			or session.room ~= room
			or session.floor ~= floor
			or not root
			or player.Character ~= session.character
			or not ((root.Position - button.Position).Magnitude <= 10)
		then
			return
		end
		if os.clock() - session.lastLift < 1 then
			return
		end
		session.lastLift = os.clock()
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		player:SetAttribute("InteriorNotice", nil)
		local nextFloor = if floor == 1 then 2 else 1
		local target = room.origin + Vector3.new(0, (nextFloor - 1) * 32, 0)
		if nextFloor == 2 and not room.upper then
			local count = 0
			for _, active in rooms do
				count += if active.upper then 2 else 1
			end
			local limit = InteriorRules.limits(lowQuality)
			if count >= limit then
				player:SetAttribute("InteriorNotice", "The office floor is too busy. You can still exit to the street.")
				return
			end
			local upper = Instance.new("Model")
			upper.Name = "Office floor"
			local ok = pcall(function()
				InteriorRoom.build(upper, target, "Office", "Office floor", seed, lowQuality, room.layout)
				installLift(room, upper, target, 2, seed)
				upper.Parent = room.model
			end)
			if not ok then
				upper:Destroy()
				player:SetAttribute("InteriorNotice", "The lift is unavailable. You can still exit to the street.")
				return
			end
			room.upper = upper
		end
		session.floor = nextFloor
		room.upstairs = math.max(0, room.upstairs + if nextFloor == 2 then 1 else -1)
		if not pcall(move, root, roomSpawn(target, room.layout.depth, session.spawnSlot, root, humanoid)) then
			finish(player, false)
			return
		end
		player:SetAttribute("InteriorFloor", nextFloor)
		if room.upstairs <= 0 and room.upper then
			room.upper:Destroy()
			room.upper = nil
		end
		updateStats()
	end)
end

function InteriorService.enter(player: Player, buildingId: any): Types.ActionResult
	if not InteriorRules.validId(buildingId) then
		return { ok = false, message = "Invalid building" }
	end
	if closed or not folder or not folder.Parent then
		return { ok = false, message = "Building entry is unavailable right now" }
	end
	if pendingReturns[player] then
		return { ok = false, message = "Returning to the street. Try again shortly." }
	end
	if sessions[player] then
		return { ok = false, message = "You are already inside" }
	end
	local building = BuildingService.getBuildingById(buildingId)
	local public = Architecture.getEntrance(buildingId)
	local door = if public then public.door else doorwayFor(buildingId)
	if
		not door
		or (
			not public
			and (
				not building
				or (building.zoneType ~= "Residential" and building.zoneType ~= "Commercial" and not (ReleaseConfig.ENABLE_BUILDING_REMAKE and building.zoneType == "Industrial" and building.status ~= "Abandoned"))
				or (building.largeBuilding and not ReleaseConfig.ENABLE_TOWER_INTERIORS)
			)
		)
	then
		return { ok = false, message = "This entrance is no longer available" }
	end
	local character = player.Character
	local root = rootFor(character)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or root.Anchored or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return { ok = false, message = "Walk up to the door on foot" }
	end
	local offset = root.Position - door.WorldPosition
	if
		not InteriorRules.canReach(
			offset.Magnitude,
			offset:Dot(door.WorldCFrame.LookVector),
			GameplayModeConfig.INTERACTION_DISTANCE
		)
	then
		return { ok = false, message = "Move closer to the front door" }
	end

	refreshQuality()
	local room = rooms[buildingId]
	local taken: { [number]: boolean } = {}
	local count = 0
	for _, active in rooms do
		taken[active.slot] = true
		count += if active.upper then 2 else 1
	end
	if not InteriorRules.canAdmit(lowQuality, count, if room then room.occupants else 0, room ~= nil) then
		return { ok = false, message = "This interior is too busy. Try again shortly." }
	end
	local roomLimit, occupantLimit = InteriorRules.limits(lowQuality)
	local occupiedSpawns: { [number]: boolean } = {}
	if room then
		for _, session in sessions do
			if session.room == room then
				occupiedSpawns[session.spawnSlot] = true
			end
		end
	end
	local spawnSlot = InteriorRules.firstFreeSlot(occupiedSpawns, occupantLimit)
	if not spawnSlot then
		return { ok = false, message = "This interior is too busy. Try again shortly." }
	end
	local kind = if public
		then public.kind
		elseif not building then "Office"
		elseif building.zoneType == "Residential" then (if building.level >= 3 then "Apartments" else "Home")
		elseif building and building.zoneType == "Industrial" then "Office"
		else (if building.level >= 4 then "Office" else "Shop")
	local title = if public then public.title else kind
	local exterior = if public then public.model else BuildingService.getBuildingModel(buildingId)
	local modelName = exterior and exterior:GetAttribute("DisplayName")
	local exteriorColor: Color3? = if exterior and exterior.PrimaryPart then exterior.PrimaryPart.Color else nil
	if modelName == "Neighborhood Apartments" and kind == "Home" then
		kind = "Apartments"
	end
	if typeof(modelName) == "string" then
		title = modelName
	end
	if building and building.zoneType == "Industrial" then
		title = "Factory office"
	end
	local returnCFrame = returnAt(door, root, character)
	local seed = if public
		then public.seed
		elseif building then (building.styleSeed or building.x * 131 + building.z)
		else 0
	if not room then
		local slot = InteriorRules.firstFreeSlot(taken, roomLimit)
		if not slot then
			return { ok = false, message = "This interior is too busy. Try again shortly." }
		end
		local origin = Vector3.new(slot * 64, GameplayModeConfig.INTERIOR_Y, 0)
		local model = Instance.new("Model")
		model.Name = "Interior_" .. buildingId
		local shell = exterior and exterior.PrimaryPart
		local leaf = door.Parent
		local eastWest = math.abs(door.WorldCFrame.LookVector.X) > 0.5
		local span = PlayerScaleRules.MIN_BUILDING_SPAN
		local ground = exterior and exterior:GetAttribute("InteriorGroundHeight")
		local layout = PlayerScaleRules.roomLayout(
			if shell then (if eastWest then shell.Size.Z else shell.Size.X) else span,
			if shell then (if eastWest then shell.Size.X else shell.Size.Z) else span,
			if typeof(ground) == "number" then ground else 8.5,
			if leaf and leaf:IsA("BasePart") then math.max(leaf.Size.X, leaf.Size.Z) else PlayerScaleRules.DOOR_WIDTH,
			if leaf and leaf:IsA("BasePart") then leaf.Size.Y else PlayerScaleRules.DOOR_HEIGHT,
			kind == "Home" or kind == "Apartments"
		)
		local ok, light = pcall(function()
			local _, roomLight = InteriorRoom.build(model, origin, kind, title, seed, lowQuality, layout, exteriorColor)
			roomLight.Brightness = if EnvironmentService.isNight() then 1.6 else 0.95
			if not lowQuality and building and building.occupied > 0 then
				CitizenPresentationService.addInteriorFigure(
					model,
					origin
						+ Vector3.new(
							0,
							InteriorRules.FLOOR_TOP + SimulationConfig.PEDESTRIAN_Y,
							layout.depth / 2 - 1.75
						)
				)
			end
			model.Parent = folder
			return roomLight
		end)
		if not ok then
			model:Destroy()
			warn("[InteriorService] Room generation failed", light)
			return { ok = false, message = "This room could not be opened. Try again shortly." }
		end
		room = {
			model = model,
			origin = origin,
			slot = slot,
			light = light,
			layout = layout,
			occupants = 0,
			upper = nil,
			upstairs = 0,
		}
		if building and building.largeBuilding then
			installLift(room, model, origin, 1, seed)
		end
		rooms[buildingId] = room
	end

	local session: Session = {
		id = buildingId,
		room = room,
		spawnSlot = spawnSlot,
		floor = 1,
		lastLift = 0,
		character = character,
		returnCFrame = returnCFrame,
	}
	sessions[player] = session
	room.occupants += 1
	session.died = humanoid.Died:Connect(function()
		finish(player, true)
	end)
	local ok = pcall(move, root, roomSpawn(room.origin, room.layout.depth, spawnSlot, root, humanoid))
	if not ok then
		finish(player, false)
		return { ok = false, message = "Could not enter this building" }
	end
	player:SetAttribute(
		"InteriorDetails",
		if public then public.details() elseif building then describe(building) else ""
	)
	player:SetAttribute("InteriorFloor", 1)
	player:SetAttribute("InteriorName", title)
	updateStats()
	return { ok = true, message = "Entered " .. title }
end

function InteriorService.exit(player: Player): Types.ActionResult
	if not sessions[player] then
		return { ok = false, message = "You are already outside" }
	end
	finish(player, false)
	return { ok = true, message = "Returned to the street" }
end

function InteriorService.isInside(player: Player): boolean
	return sessions[player] ~= nil
end

local function watchPlayer(player: Player)
	player.CharacterRemoving:Connect(function()
		finish(player, true)
	end)
	player.CharacterAdded:Connect(function(character)
		local cf = pendingReturns[player]
		if not cf then
			return
		end
		character:WaitForChild("HumanoidRootPart", 5)
		if player.Character == character and pendingReturns[player] == cf then
			retryReturn(player, character)
		end
	end)
end

function InteriorService.init(getOwner: () -> Player?, isLow: () -> boolean, sessionEnded: () -> boolean)
	local city = MapService.getCityFolder()
	folder = Instance.new("Folder")
	folder.Name = GameplayModeConfig.FOLDER_INTERIORS
	folder.Parent = city
	BuildingService.setBeforeDemolish(evacuateBuilding)
	Architecture.onEntranceRemoved(evacuateBuilding)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	local function endSession(leaving: Player?)
		closed = true
		InteriorService.evacuateAll()
		for _, guest in Players:GetPlayers() do
			if guest ~= leaving then
				guest:SetAttribute("InteriorCitySessionEnded", true)
			end
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		finish(player, false)
		pendingReturns[player] = nil
		if getOwner() == player or (sessionEnded() and not closed) then
			endSession(player)
		end
	end)
	game:BindToClose(function()
		closed = true
		InteriorService.evacuateAll()
	end)

	readLowQuality = isLow
	refreshQuality()
	task.spawn(function()
		while true do
			task.wait(0.5)
			if not folder.Parent then
				InteriorService.evacuateAll()
			end
			local pendingList: { Player } = {}
			for player in pendingReturns do
				table.insert(pendingList, player)
			end
			for _, player in pendingList do
				retryReturn(player, player.Character)
			end
			refreshQuality()
			if sessionEnded() and not closed then
				endSession(nil)
			end
			local night = EnvironmentService.isNight()
			local activePlayers: { Player } = {}
			for player in sessions do
				table.insert(activePlayers, player)
			end
			for _, player in activePlayers do
				local session = sessions[player]
				if not session then
					continue
				end
				local root = rootFor(player.Character)
				local building = BuildingService.getBuildingById(session.id)
				local public = Architecture.getEntrance(session.id)
				local origin = session.room.origin + Vector3.new(0, (session.floor - 1) * 32, 0)
				if not root or player.Character ~= session.character then
					finish(player, true)
				elseif
					not folder.Parent
					or not session.room.model.Parent
					or not session.room.model:FindFirstChild("Floor")
					or (not building and not public)
					or (session.floor == 2 and (not session.room.upper or not session.room.upper:FindFirstChild("Floor")))
					or (root.Position - origin).Magnitude > 24
				then
					finish(player, false)
				else
					local offset = root.Position - origin
					if InteriorRules.onExitMat(offset.X, offset.Y, offset.Z, session.room.layout.depth) then
						finish(player, false)
					else
						session.room.light.Brightness = if night then 1.6 else 0.95
						player:SetAttribute(
							"InteriorDetails",
							if public then public.details() elseif building then describe(building) else ""
						)
					end
				end
			end
		end
	end)
	updateStats()
end

return InteriorService
