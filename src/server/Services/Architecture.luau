--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GridService = require(script.Parent.GridService)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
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

local function roadDirection(x: number, z: number, footprint: number): Vector3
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
	local height = math.min(body.Size.Y * 0.62, 2.8)
	local center = body.Position + direction * (depth / 2 + 0.12) + Vector3.new(0, (height - body.Size.Y) / 2, 0)
	local leaf = Instance.new("Part")
	leaf.Name = "Entrance"
	leaf.Size = Vector3.new(1.8, height, 0.18)
	leaf.CFrame = CFrame.lookAlong(center, direction)
	leaf.Color = Color3.fromRGB(53, 85, 92)
	leaf.Material = Enum.Material.Metal
	leaf.Anchored = true
	leaf.CanCollide = false
	leaf.CanQuery = false
	leaf.CanTouch = false
	local frame = leaf:Clone()
	frame.Name = "Entrance frame"
	frame.Size = leaf.Size + Vector3.new(0.26, 0.15, 0)
	frame.CFrame = leaf.CFrame * CFrame.new(0, 0.075, 0.045)
	frame.Color = Color3.fromRGB(192, 181, 151)
	frame.Parent = model
	leaf.Parent = model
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
	local front = CFrame.lookAlong(body.Position, direction)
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
		local entryHeight = if entrance and entrance:IsA("BasePart")
			then entrance.Size.Y
			else math.min(2.4, height * 0.5)
		local porch = category == "Residential" and level <= 2
		local awning = category == "Commercial"
		local canopy = CFrame.new(0, -height / 2 + entryHeight + 0.45, facadeZ - 0.24)
		detail(
			"Canopy",
			Vector3.new(width * (if awning then 0.58 else 0.32), 0.16, 0.72),
			canopy * CFrame.Angles(if porch or awning then math.rad(-12) else 0, 0, 0),
			if porch then dark else accent,
			if porch then Enum.Material.Slate elseif awning then Enum.Material.Fabric else Enum.Material.Metal
		)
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
		if (quality or 2) > 1 then
			for _, side in { -1, 1 } do
				local bay = detail(
					"Glazed bay",
					Vector3.new(width * 0.16, math.min(height * 0.24, 1.5), 0.11),
					CFrame.new(side * width * 0.34, height * 0.12, facadeZ - 0.07),
					accent,
					Enum.Material.Glass
				)
				bay:SetAttribute("WindowGlow", true)
				bay:AddTag("CityWindowGlow")
			end
		end
		if category ~= "Residential" then
			local plaque = detail(
				"Street sign",
				Vector3.new(width * 0.42, 0.4, 0.08),
				CFrame.new(0, height / 2 - 0.48, facadeZ - 0.14),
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
