--!strict
-- Local adornments live under the active Info View folder.
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local GridUtil = require(Shared.GridUtil)
local Theme = require(Shared.Theme)
local TrafficConfig = require(Shared.TrafficConfig)
local CityDashboardRules = require(Shared.CityDashboardRules)
local Types = require(Shared.Types)

local Layers = {}

function Layers.badge(parent: Instance, target: BasePart, caption: string, tint: Color3, height: number): BillboardGui
	local badge = Instance.new("BillboardGui")
	badge.Name = "MapBadge"
	badge.Adornee = target
	badge.Size = UDim2.fromOffset(math.clamp(#caption * 7 + 18, 76, 224), 24)
	badge.MaxDistance = 320
	badge.AlwaysOnTop = true
	badge.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundColor3 = Theme.Colors.bgElevated
	text.BackgroundTransparency = 0.06
	text.BorderSizePixel = 0
	text.Font = Theme.Font.bold
	text.TextSize = Theme.TextSize.caption
	text.TextColor3 = tint
	text.Text = caption
	Theme.applyCorner(text, Theme.Radius.pill)
	Theme.applyStroke(text, tint, Theme.Stroke.hairline)
	text.Parent = badge
	badge.Parent = parent
	return badge
end

function Layers.traffic(folder: Folder, city: Instance, cells: { Types.CongestionOverlayCell }?)
	local roads = city:FindFirstChild(Config.FOLDER_ROADS)
	if not roads then
		folder:ClearAllChildren()
		return
	end
	-- Only busy cells are sent by the server. Reuse a plate on every road
	-- (including free-flowing streets) and discard demolished cells.
	local readings: { [string]: Types.CongestionOverlayCell } = {}
	for _, cell in cells or {} do
		readings[GridUtil.cellKey(cell.x, cell.z)] = cell
	end
	local remaining = {}
	for _, plate in folder:GetChildren() do
		if plate:IsA("BasePart") then
			remaining[plate.Name] = plate
		end
	end
	for _, road in roads:GetChildren() do
		if not road:IsA("BasePart") or not road:GetAttribute("IsRoad") then
			continue
		end
		local key = GridUtil.cellKey(road:GetAttribute("GridX"), road:GetAttribute("GridZ"))
		local plate = remaining[key]
		if not plate then
			plate = Instance.new("Part")
			plate.Name = key
			plate.Anchored = true
			plate.CanCollide, plate.CanQuery, plate.CanTouch, plate.CastShadow = false, false, false, false
			plate.Material = Enum.Material.Neon
			plate.Size = Vector3.new(Config.GRID_SIZE * 0.93, 0.2, Config.GRID_SIZE * 0.93)
			plate.Transparency = 0.29
			plate.Parent = folder
		end
		remaining[key] = nil
		local cell = readings[key]
		local flow = if cell then CityDashboardRules.flowRatio(cell) else 1
		plate.Color = if flow < 0.5
			then TrafficConfig.CONGESTION_HIGH:Lerp(TrafficConfig.CONGESTION_MED, flow * 2)
			else TrafficConfig.CONGESTION_MED:Lerp(TrafficConfig.CONGESTION_LOW, flow * 2 - 1)
		plate.Position = road.Position + Vector3.new(0, road.Size.Y / 2 + 0.32, 0)
		local queue = if cell then cell.waiting else nil
		if plate:GetAttribute("Queue") ~= queue then
			plate:SetAttribute("Queue", queue)
			plate:ClearAllChildren()
			if queue then
				Layers.badge(plate, plate, string.format("%d waiting", queue), Theme.Colors.warning, 5)
			end
		end
	end
	for _, plate in remaining do
		plate:Destroy()
	end
end

return Layers
