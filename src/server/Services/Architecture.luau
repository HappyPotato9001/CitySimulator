--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GridService = require(script.Parent.GridService)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local FacadeStyle = require(ReplicatedStorage.Shared.FacadeStyle)

local Architecture = {}
export type PublicEntrance = {
	model: Model,
	door: Attachment,
	title: string,
	kind: string,
	seed: number,
	details: () -> string,
}
local entrances: { [string]: PublicEntrance } = {}
local beforeRemove: ((string) -> ())? = nil
local directions = { Vector3.zAxis, Vector3.xAxis, -Vector3.zAxis, -Vector3.xAxis }

function Architecture.roadDirection(x: number, z: number, footprint: number): Vector3
	for distance = 1, 4 do
		for _, direction in directions do
			for edge = 0, footprint - 1 do
				local tx = x
					+ (
						if direction.X == 0 then edge elseif direction.X > 0 then footprint - 1 + distance else -distance
					)
				local tz = z
					+ (
						if direction.Z == 0 then edge elseif direction.Z > 0 then footprint - 1 + distance else -distance
					)
				if GridUtil.inBounds(tx, tz) and GridService.hasRoad(tx, tz) then
					return direction
				end
			end
		end
	end
	return directions[1]
end

local function roadDirection(x: number, z: number, footprint: number): Vector3
	return Architecture.roadDirection(x, z, footprint)
end

function Architecture.getEntrance(id: string): PublicEntrance?
	local entrance = entrances[id]
	return if entrance
			and entrance.model:IsDescendantOf(workspace)
			and entrance.door:IsDescendantOf(entrance.model)
		then entrance
		else nil
end

function Architecture.onEntranceRemoved(callback: (string) -> ())
	beforeRemove = callback
end

function Architecture.destroy(model: Model)
	local key = model:GetAttribute("PublicEntranceId")
	if typeof(key) == "string" and entrances[key] and entrances[key].model == model then
		if beforeRemove then
			beforeRemove(key)
		end
		entrances[key] = nil
	end
	model:Destroy()
end

function Architecture.addEntrance(
	model: Model,
	body: BasePart,
	id: string,
	title: string,
	kind: string,
	x: number,
	z: number,
	details: () -> string
)
	if not ReleaseConfig.ENABLE_PUBLIC_INTERIORS then
		return
	end
	local direction = roadDirection(x, z, 1)
	local depth = if direction.X == 0 then body.Size.Z else body.Size.X
	local span = if direction.X == 0 then body.Size.X else body.Size.Z
	local height = math.min(body.Size.Y - 0.5, PlayerScaleRules.PUBLIC_DOOR_HEIGHT)
	local doorW = math.min(span - 0.8, PlayerScaleRules.PUBLIC_DOOR_WIDTH)
	local center = body.CFrame.Position + direction * (depth / 2 + 0.12) + Vector3.new(0, (height - body.Size.Y) / 2, 0)
	local leaf = Instance.new("Part")
	leaf.Name = "Entrance"
	leaf.Size = Vector3.new(doorW, height, 0.18)
	leaf.CFrame = CFrame.lookAlong(center, direction)
	leaf.Color = Color3.fromRGB(53, 85, 92)
	leaf.Material = Enum.Material.Metal
	leaf.Anchored = true
	leaf.CanCollide = false
	leaf.CanQuery = false
	leaf.CanTouch = false
	local frame = leaf:Clone()
	frame.Name = "Entrance frame"
	frame.Size = leaf.Size + Vector3.new(0.48, 0.28, 0)
	frame.CFrame = leaf.CFrame * CFrame.new(0, 0.14, 0.045)
	frame.Color = Color3.fromRGB(208, 194, 162)
	frame.Parent = model
	leaf.Parent = model
	local transom = Instance.new("Part")
	transom.Name = "EntranceTransom"
	transom.Size = Vector3.new(doorW, 0.65, 0.14)
	transom.CFrame = leaf.CFrame * CFrame.new(0, height / 2 + 0.36, 0.02)
	transom.Color = Color3.fromRGB(190, 224, 240)
	transom.Material = Enum.Material.Glass
	transom.Transparency = 0.28
	transom.Anchored = true
	transom.CanCollide = false
	transom.CanQuery = false
	transom.CanTouch = false
	transom.CastShadow = false
	transom.Parent = model
	local sign = Instance.new("SurfaceGui")
	sign.Name = "EntranceSign"
	sign.Face = Enum.NormalId.Front
	sign.Parent = leaf
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.84, 0.15)
	label.Position = UDim2.fromScale(0.08, 0.22)
	label.BackgroundColor3 = Color3.fromRGB(29, 51, 60)
	label.TextColor3 = Color3.fromRGB(245, 239, 220)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "ENTRANCE"
	label.Parent = sign
	local door = Instance.new("Attachment")
	door.Name = "InteriorDoor"
	door.Position = Vector3.new(0, 0, -0.26)
	door.Parent = leaf
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterInteriorPrompt"
	prompt.ActionText = "Enter"
	prompt.ObjectText = title
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.MaxActivationDistance = require(ReplicatedStorage.Shared.GameplayModeConfig).INTERACTION_DISTANCE
	prompt:SetAttribute("BuildingId", id)
	prompt.Parent = door
	model:SetAttribute("PublicEntranceId", id)
	entrances[id] = { model = model, door = door, title = title, kind = kind, seed = x * 131 + z, details = details }
	model.Destroying:Connect(function()
		if entrances[id] and entrances[id].model == model then
			entrances[id] = nil
			if beforeRemove then
				beforeRemove(id)
			end
		end
	end)
end

function Architecture.decorate(
	model: Model,
	body: BasePart,
	category: string,
	title: string,
	x: number,
	z: number,
	footprint: number,
	level: number,
	seed: number?,
	quality: number?,
	facing: Vector3?
)
	if not ReleaseConfig.ENABLE_BUILDING_REMAKE then
		return
	end
	local direction = facing or roadDirection(x, z, footprint)
	local bodyPosition = body.CFrame.Position
	local front = CFrame.lookAlong(bodyPosition, direction)
	local width = if direction.X == 0 then body.Size.X else body.Size.Z
	local depth = if direction.X == 0 then body.Size.Z else body.Size.X
	local height = body.Size.Y
	local style = FacadeStyle.select(seed or (x * 73856093 + z * 19349663), category, level)
	local accent = body.Color:Lerp(Color3.fromRGB(220, 224, 220), 0.2 + style * 0.045)
	local dark = body.Color:Lerp(Color3.fromRGB(29, 40, 46), 0.65)
	local details = Instance.new("Folder")
	details.Name = "ArchitecturalDetails"
	details.Parent = model

	local function detail(name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = front * offset
		part.Color = color
		part.Material = material
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Parent = details
		return part
	end

	local facadeZ = -depth / 2 - 0.18
	detail(
		"Base course",
		Vector3.new(width, 0.16, 0.18),
		CFrame.new(0, -height / 2 + 0.12, facadeZ),
		dark,
		Enum.Material.Concrete
	)
	if category ~= "Park" then
		local entrance = model:FindFirstChild("Entrance")
		local doorTop = if entrance and entrance:IsA("BasePart")
			then entrance.CFrame.Position.Y - bodyPosition.Y + entrance.Size.Y / 2
			else -height / 2 + math.min(height - 0.8, PlayerScaleRules.DOOR_HEIGHT)
		local porch = category == "Residential" and level <= 2
		local awning = category == "Commercial"
		local canopy = CFrame.new(0, doorTop + 0.58, facadeZ - 0.24)
		if not model:FindFirstChild("Awning") then
			detail(
				"Canopy",
				Vector3.new(width * (if awning then 0.58 else 0.36), 0.16, 0.62),
				canopy * CFrame.Angles(if porch or awning then math.rad(-12) else 0, 0, 0),
				if porch then dark else accent,
				if porch then Enum.Material.Slate elseif awning then Enum.Material.Fabric else Enum.Material.Metal
			)
		end
		if category == "Industrial" then
			for bay = -1, 1 do
				detail(
					"Sawtooth",
					Vector3.new(width * 0.27, 0.24, depth * 0.75),
					CFrame.new(bay * width / 3, height / 2 + 0.85, 0) * CFrame.Angles(0, 0, math.rad(12)),
					dark,
					Enum.Material.Metal
				)
			end
		elseif category ~= "Residential" or level >= 3 then
			detail(
				"Cornice",
				Vector3.new(width, 0.2, 0.22),
				CFrame.new(0, height / 2 - 0.16, facadeZ),
				accent,
				Enum.Material.Metal
			)
		end
		local public = model:GetAttribute("PublicEntranceId") ~= nil
		local groundHeight = model:GetAttribute("InteriorGroundHeight")
		local storeys = model:GetAttribute("Storeys")
		if public and typeof(groundHeight) == "number" and typeof(storeys) == "number" and storeys > 1 then
			local upperHeight = (height - groundHeight) / (storeys - 1)
			for floor = 1, storeys - 1 do
				local bay = detail(
					"Upper glazing",
					Vector3.new(width * 0.62, 2.35, 0.12),
					CFrame.new(0, -height / 2 + groundHeight + (floor - 0.48) * upperHeight, facadeZ),
					accent,
					Enum.Material.Glass
				)
				bay:SetAttribute("WindowGlow", true)
				bay:AddTag("CityWindowGlow")
			end
		end
		if (quality or 2) > 1 then
			for _, side in { -1, 1 } do
				if category == "Residential" and level < 3 then
					detail(
						"CornerTrim",
						Vector3.new(0.28, height, 0.24),
						CFrame.new(side * (width / 2 - 0.12), 0, facadeZ),
						accent,
						Enum.Material.Concrete
					)
				end
				local bay = detail(
					"Glazed bay",
					Vector3.new(width * 0.16, math.min(height * 0.24, 1.5), 0.11),
					CFrame.new(
						side * width * 0.34,
						if public then -height / 2 + 3.65 else height * 0.12,
						facadeZ - 0.07
					),
					accent,
					Enum.Material.Glass
				)
				bay:SetAttribute("WindowGlow", true)
				bay:AddTag("CityWindowGlow")
			end
		end
		if category ~= "Residential" then
			local plaqueY = if public then doorTop + 1.14 else math.max(height / 2 - 0.5, doorTop + 1.45)
			local plaque = detail(
				"Street sign",
				Vector3.new(width * 0.42, 0.42, 0.08),
				CFrame.new(0, plaqueY, facadeZ - 0.14),
				dark,
				Enum.Material.Metal
			)
			local surface = Instance.new("SurfaceGui")
			surface.Face = Enum.NormalId.Front
			surface.Parent = plaque
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.TextColor3 = Color3.fromRGB(239, 240, 232)
			label.TextScaled = true
			label.Text = title
			label.Parent = surface
		end
	end
	if RunService:IsStudio() then
		model:SetAttribute("RemakeDetailParts", #details:GetChildren())
	end
end

return Architecture
