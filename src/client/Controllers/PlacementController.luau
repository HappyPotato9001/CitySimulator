--!strict
--[[
	Construction placement: road drag, zone rectangle, bulldoze, inspect.
	- Cost preview on drag
	- UI clicks do not place in world
	- Preview parts never block raycasts
	- Selection highlight for Hand tool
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
local UserInputService = game:GetService("UserInputService")
local Keybinds = require(script.Parent.Keybinds)
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local StreetPlanningRules = require(ReplicatedStorage.Shared.StreetPlanningRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local CityLotRules = require(ReplicatedStorage.Shared.CityLotRules)
local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local PlacementRules = require(ReplicatedStorage.Shared.PlacementRules)
local LargeBuildingRules = require(ReplicatedStorage.Shared.LargeBuildingRules)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Theme = require(ReplicatedStorage.Shared.Theme)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local MegaProjectConfig = require(ReplicatedStorage.Shared.MegaProjectConfig)

local Feedback = require(script.Parent.Parent.UI.Feedback)

local MEGA_TOOL_MAP: { [string]: string } = {
	MegaStadium = "Stadium",
	MegaLandmark = "Landmark",
	MegaConvention = "ConventionCenter",
	MegaUniversity = "UniversityCampus",
	MegaCentralPark = "CentralPark",
}

local PlacementController = {}

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local remotes: Remotes.RemoteMap
local placementEnabled = true

local currentTool: Types.ToolId = "None"
local dragging = false
local touchDrag: InputObject? = nil
local touchDraft = false
local placementEffects = true
local onTouchDraft: ((boolean) -> ())? = nil
local FirstCityRules = require(ReplicatedStorage.Shared.FirstCityRules)
local dragStartX = 0
local dragStartZ = 0
local hoverX = 0
local hoverZ = 0
local roadPointerX: number? = nil
local roadPointerZ: number? = nil
local previewFolder: Folder
local busy = false
local costLabel: BillboardGui? = nil
local selectionBox: SelectionBox? = nil
local selectionPlate: Part? = nil
local selectionHighlight: Highlight? = nil
local selectedCell: Types.GridCoord? = nil

local selectedRoadType: string = RoadCatalog.DEFAULT
local officeTowerRotation = 0
local railHeading = 0
local railElevation = 0
local manualRailRotate = false
local lastEffectiveRailHeading = 0
local lastRailSnapped = false
local lastRailIsCrossing = false
local lastRailIsRamp = false
local lastRailValid = true
local railGhostKey: string? = nil
local railGhostModels: { Model } = {}
local railGhostPool: { [string]: { Model } } = {}
export type RailPreviewState = {
	active: boolean,
	tool: string,
	label: string,
	action: string,
	heading: number,
	elevation: number,
	snapped: boolean,
	isCrossing: boolean,
	isRamp: boolean,
	valid: boolean,
	touchDraft: boolean,
}
local onRailPreviewChangedCb: ((RailPreviewState) -> ())? = nil
local RAIL_TOOLS: { [string]: { action: string, kind: string, label: string } } = {
	RailStraight = { action = "Segment", kind = "Straight", label = "Rail Track" },
	RailCurveLeft = { action = "Segment", kind = "CurveLeft", label = "Rail Curve L" },
	RailCurveRight = { action = "Segment", kind = "CurveRight", label = "Rail Curve R" },
	RailCrossing = { action = "Segment", kind = "LevelCrossing", label = "Level Crossing" },
	RailStation = { action = "Station", kind = "SmallHalt", label = "Train Halt" },
	RailThroughStation = { action = "Station", kind = "ThroughStation", label = "Through Station" },
	RailTerminal = { action = "Station", kind = "Terminal", label = "Train Terminal" },
	RailDepot = { action = "Station", kind = "Depot", label = "Train Depot" },
	RailSpawnTrain = { action = "SpawnTrain", kind = "Commuter:2", label = "Spawn Train" },
}
local roadWaypoints: { { x: number, z: number } } = {}
local spawnModelId: string? = RailModelRules.DEFAULT_MODEL_ID
local multiSegmentMode = false
local terrainBrushRadius = RoadCatalog.TERRAIN_DEFAULT_BRUSH

local onToolChanged: ((Types.ToolId) -> ())? = nil
local onNotify: ((string, string?) -> ())? = nil
local onSelection: ((Types.SelectionInfo) -> ())? = nil
local onCostPreview: ((string?) -> ())? = nil

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function isPointerOverGui(position: Vector2?): boolean
	local pos = position or UserInputService:GetMouseLocation()
	local inset = GuiService:GetGuiInset()
	local objs = player.PlayerGui:GetGuiObjectsAtPosition(pos.X, pos.Y - inset.Y)
	for _, obj in objs do
		if obj:IsA("GuiObject") and obj.Visible and obj.Active then
			-- Ignore fully transparent decorative frames
			if
				obj.BackgroundTransparency < 1
				or obj:IsA("TextButton")
				or obj:IsA("ImageButton")
				or obj:IsA("TextBox")
			then
				return true
			end
		end
	end
	return false
end

local function releaseRailGhosts()
	for _, ghost in railGhostModels do
		if ghost.Parent then
			ghost.Parent = nil
		end
		local pool = railGhostPool[ghost.Name]
		if not pool then
			pool = {}
			railGhostPool[ghost.Name] = pool
		end
		table.insert(pool, ghost)
	end
	table.clear(railGhostModels)
	railGhostKey = nil
end

local function destroyRailGhostPool()
	releaseRailGhosts()
	for _, pool in railGhostPool do
		for _, ghost in pool do
			ghost:Destroy()
		end
	end
	table.clear(railGhostPool)
end

local function clearPreview()
	releaseRailGhosts()
	if previewFolder then
		previewFolder:ClearAllChildren()
	end
	if costLabel then
		costLabel:Destroy()
		costLabel = nil
	end
	if onCostPreview then
		onCostPreview(nil)
	end
end

local function clearSelectionHighlight()
	if selectionBox then
		selectionBox:Destroy()
		selectionBox = nil
	end
	if selectionPlate then
		selectionPlate:Destroy()
		selectionPlate = nil
	end
	if selectionHighlight then
		selectionHighlight:Destroy()
		selectionHighlight = nil
	end
	if previewFolder then
		for _, child in previewFolder:GetChildren() do
			if child.Name == "SelectionPlate" then
				child:Destroy()
			end
		end
	end
end

local function ensurePreviewFolder()
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local existing = parent:FindFirstChild(Config.FOLDER_PREVIEW)
	if existing and existing:IsA("Folder") then
		previewFolder = existing
	else
		previewFolder = Instance.new("Folder")
		previewFolder.Name = Config.FOLDER_PREVIEW
		previewFolder.Parent = parent
	end
end

local function makePreviewPart(x: number, z: number, color: Color3, height: number?, widthScale: number?): Part
	local part = Instance.new("Part")
	part.Name = "Preview"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = Config.PREVIEW_TRANSPARENCY
	local scale = widthScale or 1
	local footprint = Config.GRID_SIZE * 0.88 * scale
	part.Size = Vector3.new(footprint, height or 0.45, footprint)
	part.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 0.4)
	part.Parent = previewFolder
	return part
end

local function makeRoadPreviewPart(x: number, z: number, color: Color3, def: any, height: number?): Part
	local width = Config.ROAD_WIDTH * (def.widthScale or 1)
	local part = makePreviewPart(x, z, color, height or 0.32, def.widthScale or 1)
	part.Size = Vector3.new(width * 0.98, height or 0.32, width * 0.98)
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = math.clamp(Config.PREVIEW_TRANSPARENCY + 0.08, 0.35, 0.7)
	return part
end

function PlacementController.setPlacementEffects(enabled: boolean)
	placementEffects = enabled
end

local function showPlacementEffect(x: number, z: number, tint: Color3?)
	if not placementEffects or not GridUtil.inBounds(x, z) then
		return
	end
	local marker = makePreviewPart(x, z, tint or Theme.Colors.previewValid, 0.12)
	marker.Name = "BuildConfirmed"
	marker.Parent = Workspace
	local reduced = Theme.isReducedMotion()
	if not reduced then
		-- Short construction dust puff (engine particle texture — no invented asset IDs)
		local dust = Instance.new("ParticleEmitter")
		dust.Name = "ConfirmDust"
		dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
		dust.Color = ColorSequence.new((tint or Theme.Colors.previewValid):Lerp(Color3.fromRGB(180, 170, 150), 0.45))
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(1, 1.4),
		})
		dust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		dust.Lifetime = NumberRange.new(0.25, 0.45)
		dust.Speed = NumberRange.new(2, 6)
		dust.SpreadAngle = Vector2.new(40, 40)
		dust.Acceleration = Vector3.new(0, 4, 0)
		dust.Rate = 0
		dust.Enabled = false
		dust.Parent = marker
		dust:Emit(12)
	end
	local targetProps: { [string]: any } = if reduced
		then { Transparency = 1 }
		else {
			Size = Vector3.new(marker.Size.X * 1.45, marker.Size.Y, marker.Size.Z * 1.45),
			Position = marker.Position + Vector3.new(0, 0.55, 0),
			Transparency = 1,
		}
	local tween =
		TweenService:Create(marker, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), targetProps)
	tween.Completed:Once(function()
		marker:Destroy()
	end)
	tween:Play()
end

local function showCostBillboard(x: number, z: number, text: string, valid: boolean)
	if costLabel then
		costLabel:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "CostAnchor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 4)
	part.Parent = previewFolder

	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(140, 28)
	if ReleaseConfig.ENABLE_STREETS_PILOT and (currentTool == "Road" or currentTool == "RoadUpgrade") then
		bb.Size = UDim2.fromOffset(218, 44)
	end
	bb.AlwaysOnTop = true
	bb.Adornee = part
	bb.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Theme.Colors.bgElevated
	label.BackgroundTransparency = 0.15
	label.TextColor3 = if valid then Theme.Colors.success else Theme.Colors.danger
	label.Font = Theme.Font.bold
	label.TextSize = Theme.TextSize.sm
	label.Text = text
	label.TextWrapped = true
	label.BorderSizePixel = 0
	Theme.applyCorner(label, Theme.Radius.sm)
	label.Parent = bb
	costLabel = bb

	if onCostPreview then
		onCostPreview(text)
	end
end

local function highlightCell(x: number, z: number, rejected: boolean?)
	clearSelectionHighlight()
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if not city then
		return
	end
	local adornee: BasePart? = nil
	local buildingModel: Model? = nil
	local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
	if buildings then
		for _, child in buildings:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("GridX") == x and child:GetAttribute("GridZ") == z then
				buildingModel = child
				adornee = child.PrimaryPart
				break
			end
		end
	end
	if not adornee then
		for _, folderName in { Config.FOLDER_ZONES, Config.FOLDER_ROADS } do
			local folder = city:FindFirstChild(folderName)
			if folder then
				for _, child in folder:GetDescendants() do
					if child:IsA("BasePart") and child:GetAttribute("GridX") == x and child:GetAttribute("GridZ") == z then
						adornee = child
						break
					end
				end
			end
			if adornee then
				break
			end
		end
	end
	if not adornee then
		ensurePreviewFolder()
		local plate = Instance.new("Part")
		plate.Name = "SelectionPlate"
		plate.Anchored = true
		plate.CanCollide = false
		plate.CanQuery = false
		plate.Material = Enum.Material.Neon
		plate.Color = if rejected then Theme.Colors.previewInvalid else Theme.Colors.selection
		plate.Transparency = 0.55
		plate.Size = Vector3.new(Config.GRID_SIZE * 0.95, 0.2, Config.GRID_SIZE * 0.95)
		plate.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 0.5)
		plate.Parent = previewFolder
		selectionPlate = plate
		adornee = plate
	end
	local accent = if rejected then Theme.Colors.previewInvalid else Theme.Colors.selection
	local box = Instance.new("SelectionBox")
	box.Adornee = adornee
	box.Color3 = accent
	box.LineThickness = 0.08
	box.SurfaceTransparency = 0.82
	box.Parent = adornee
	selectionBox = box
	if buildingModel and not rejected then
		local hl = Instance.new("Highlight")
		hl.Name = "SelectionHighlight"
		hl.Adornee = buildingModel
		hl.FillColor = accent
		hl.OutlineColor = accent
		hl.FillTransparency = 0.78
		hl.OutlineTransparency = 0.12
		hl.DepthMode = Enum.HighlightDepthMode.Occluded
		hl.Parent = buildingModel
		selectionHighlight = hl
	elseif selectionPlate and not Theme.isReducedMotion() then
		TweenService:Create(
			selectionPlate,
			TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.32 }
		):Play()
	end
	if rejected then
		task.delay(1.8, function()
			if selectionBox == box then
				clearSelectionHighlight()
			end
		end)
	end
end

local function raycastMouse(touch: (InputObject | Vector2)?): (number?, number?, Vector3?)
	local camera = Workspace.CurrentCamera
	local location = if typeof(touch) == "Vector2"
		then touch
		elseif touch then Vector2.new(touch.Position.X, touch.Position.Y)
		else UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(location.X, location.Y)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	if previewFolder then
		table.insert(exclude, previewFolder)
	end
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	if city then
		local buildings = city:FindFirstChild(Config.FOLDER_BUILDINGS)
		if buildings then
			table.insert(exclude, buildings)
		end
	end
	params.FilterDescendantsInstances = exclude

	local rayReach = math.max(4000, Config.CAMERA_MAX_DISTANCE * 2.5)
	local result = Workspace:Raycast(ray.Origin, ray.Direction * rayReach, params)
	if not result then
		if math.abs(ray.Direction.Y) < 1e-4 then
			return nil, nil, nil
		end
		local t = (Config.MAP_HEIGHT - ray.Origin.Y) / ray.Direction.Y
		if t > 0 then
			local hit = ray.Origin + ray.Direction * t
			local gx, gz = GridUtil.clampWorldToGrid(hit)
			return gx, gz, hit
		end
		return nil, nil, nil
	end
	local gx, gz = GridUtil.clampWorldToGrid(result.Position)
	return gx, gz, result.Position
end

local function cellsFromLocalWaypoints(pts: { { x: number, z: number } }): { Types.GridCoord }
	local cells = {}
	local seen: { [string]: boolean } = {}
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		for _, cell in GridUtil.straightPath(a.x, a.z, b.x, b.z) do
			local key = GridUtil.cellKey(cell.x, cell.z)
			if not seen[key] then
				seen[key] = true
				table.insert(cells, cell)
			end
		end
	end
	return cells
end

local function snapRoadCell(x: number, z: number): (number, number, string?)
	local lookup = PlacementRules.zonePreviewLookup(x - 2, z - 2, x + 2, z + 2)
	return StreetPlanningRules.snap(x, z, function(cx, cz)
		local flags = lookup[GridUtil.cellKey(cx, cz)]
		if not flags or not flags.hasRoad then
			return nil
		end
		local degree = 0
		for _, cell in GridUtil.neighbors4(cx, cz) do
			local neighbor = lookup[GridUtil.cellKey(cell.x, cell.z)]
			if neighbor and neighbor.hasRoad then
				degree += 1
			end
		end
		return degree
	end)
end

local function previewStreet(path: { Types.GridCoord }, snap: string?)
	local def = RoadCatalog.get(selectedRoadType)
	local newCells, blocked, lost = 0, 0, 0
	local newRoads: { [Types.CellKey]: boolean } = {}
	local frontage: { [Types.CellKey]: boolean } = {}
	if #path > Config.MAX_ROAD_LENGTH_CELLS then
		showCostBillboard(hoverX, hoverZ, "Road is too long", false)
		return
	end
	local lowX, highX, lowZ, highZ = hoverX, hoverX, hoverZ, hoverZ
	for _, cell in path do
		lowX, highX = math.min(lowX, cell.x), math.max(highX, cell.x)
		lowZ, highZ = math.min(lowZ, cell.z), math.max(highZ, cell.z)
	end
	local lookup = PlacementRules.zonePreviewLookup(lowX - 1, lowZ - 1, highX + 1, highZ + 1)
	for _, cell in path do
		local key = GridUtil.cellKey(cell.x, cell.z)
		local flags = lookup[key] or {}
		if flags.hasRoad then
			makeRoadPreviewPart(cell.x, cell.z, Theme.Colors.selection, def, 0.22)
		elseif flags.hasBuilding or flags.hasUtility or flags.hasBusStop or flags.hasParking then
			blocked += 1
			makePreviewPart(cell.x, cell.z, Theme.Colors.previewInvalid, 0.4)
		else
			newCells += 1
			newRoads[key] = true
			if flags.hasZone then
				lost += 1
			end
			makeRoadPreviewPart(cell.x, cell.z, def.color, def, 0.3)
		end
	end
	local gained = 0
	if def.allowsZoning then
		for _, cell in path do
			if not newRoads[GridUtil.cellKey(cell.x, cell.z)] then
				continue
			end
			for _, neighbor in GridUtil.neighbors4(cell.x, cell.z) do
				local key = GridUtil.cellKey(neighbor.x, neighbor.z)
				local flags = lookup[key]
				if
					not newRoads[key]
					and not frontage[key]
					and flags
					and flags.hasZone
					and not PlacementRules.hasPreviewFrontage(neighbor.x, neighbor.z, lookup)
				then
					frontage[key] = true
					gained += 1
					makePreviewPart(neighbor.x, neighbor.z, Theme.Colors.zoneRes, 0.14)
				end
			end
		end
	end
	local info = string.format(
		"%s · $%d · %d blocked\nFrontage +%d · Lots replaced %d",
		snap or def.displayName,
		newCells * def.costPerCell,
		blocked,
		gained,
		lost
	)
	showCostBillboard(hoverX, hoverZ, info, blocked == 0 and newCells > 0)
end

local function updateRoadPreview()
	clearPreview()
	ensurePreviewFolder()
	if ReleaseConfig.ENABLE_STREETS_PILOT then
		local rawX, rawZ = hoverX, hoverZ
		local sx, sz, snap = snapRoadCell(rawX, rawZ)
		if (dragging or touchDraft) and (sx ~= dragStartX and sz ~= dragStartZ) then
			sx, sz, snap = rawX, rawZ, nil
		end
		local pts = table.clone(roadWaypoints)
		table.insert(pts, { x = sx, z = sz })
		local path = if multiSegmentMode and #pts > 1
			then cellsFromLocalWaypoints(pts)
			elseif dragging or touchDraft then GridUtil.straightPath(dragStartX, dragStartZ, sx, sz)
			else { { x = sx, z = sz } }
		hoverX, hoverZ = sx, sz
		previewStreet(path, snap)
		return
	end
	local def = RoadCatalog.get(selectedRoadType)
	if multiSegmentMode and #roadWaypoints > 0 then
		local pts = table.clone(roadWaypoints)
		table.insert(pts, { x = hoverX, z = hoverZ })
		local path = if #pts >= 2 then cellsFromLocalWaypoints(pts) else { { x = hoverX, z = hoverZ } }
		local valid = #path <= Config.MAX_ROAD_LENGTH_CELLS and #path > 0
		local color = if valid then Theme.Colors.previewValid else Theme.Colors.previewInvalid
		for _, cell in path do
			if GridUtil.inBounds(cell.x, cell.z) then
				makeRoadPreviewPart(cell.x, cell.z, color, def, 0.36)
			end
		end
		for _, wp in roadWaypoints do
			makeRoadPreviewPart(wp.x, wp.z, Theme.Colors.selection, def, 0.55)
		end
		local cost = #path * def.costPerCell
		showCostBillboard(
			hoverX,
			hoverZ,
			string.format(
				"%s · %s · %d cells · Enter confirm · Esc cancel",
				FormatUtil.money(cost),
				def.displayName,
				#path
			),
			valid
		)
		return
	end
	if not dragging then
		makeRoadPreviewPart(hoverX, hoverZ, def.color, def, 0.3)
		showCostBillboard(
			hoverX,
			hoverZ,
			string.format("%s · $%d/cell · [ hold Shift = multi ]", def.displayName, def.costPerCell),
			true
		)
		return
	end
	local path = GridUtil.straightPath(dragStartX, dragStartZ, hoverX, hoverZ)
	local valid = #path <= Config.MAX_ROAD_LENGTH_CELLS and #path > 0
	local color = if valid then Theme.Colors.previewValid else Theme.Colors.previewInvalid
	for i, cell in path do
		if GridUtil.inBounds(cell.x, cell.z) then
			local p = makeRoadPreviewPart(cell.x, cell.z, color, def, 0.36)
			if i == 1 or i == #path then
				p.Color = Theme.Colors.selection
				p.Transparency = 0.22
			end
		end
	end
	local cost = #path * def.costPerCell
	local mid = path[math.ceil(#path / 2)] or path[1]
	if mid then
		showCostBillboard(
			mid.x,
			mid.z,
			string.format("%s · %s · %d cells", FormatUtil.money(cost), def.displayName, #path),
			valid
		)
	end
end

local function updateTerrainPreview(mode: string)
	clearPreview()
	ensurePreviewFolder()
	local r = terrainBrushRadius
	local costPer = if mode == "Raise"
		then RoadCatalog.TERRAIN_RAISE_COST
		elseif mode == "Lower" then RoadCatalog.TERRAIN_LOWER_COST
		else RoadCatalog.TERRAIN_FLATTEN_COST
	local cells = 0
	for dx = -r, r do
		for dz = -r, r do
			if dx * dx + dz * dz <= r * r + 0.1 then
				local x, z = hoverX + dx, hoverZ + dz
				if GridUtil.inBounds(x, z) then
					makePreviewPart(x, z, Theme.Colors.previewValid, 0.55)
					cells += 1
				end
			end
		end
	end
	showCostBillboard(
		hoverX,
		hoverZ,
		string.format("%s · ~%s · r=%d", mode, FormatUtil.money(cells * costPer), r),
		true
	)
end

local zoneDemand: { [string]: number } = {}
function PlacementController.setZoneDemand(demand: Types.DemandValues)
	zoneDemand = { residential = demand.residential, commercial = demand.commercial, industrial = demand.industrial }
end

local function updateZonePreview(zoneType: Types.ZoneType, density: Types.ResidentialDensity?)
	clearPreview()
	ensurePreviewFolder()
	local fromX, fromZ = hoverX, hoverZ
	if dragging or touchDraft then
		fromX, fromZ = dragStartX, dragStartZ
	end
	local area = CityLotRules.rectangleArea(fromX, fromZ, hoverX, hoverZ)
	if PlacementRules.zoneRectTooLarge(area) then
		showCostBillboard(hoverX, hoverZ, "Area too large", false)
		return
	end
	local lookup = PlacementRules.zonePreviewLookup(fromX, fromZ, hoverX, hoverZ)
	local color = Config.ZONE_COLORS[zoneType]
	local emptyColor = (Config.ZONE_COLORS_EMPTY and Config.ZONE_COLORS_EMPTY[zoneType]) or color
	local priced, roadside, blocked = 0, 0, 0
	local demandKey = string.lower(zoneType)
	local lowDemand = zoneDemand[demandKey] ~= nil and zoneDemand[demandKey] < Config.GROW_MIN_DEMAND
	local densityHatch = density == "Apartments"
	for _, cell in GridUtil.rectCells(fromX, fromZ, hoverX, hoverZ) do
		local flags = lookup[GridUtil.cellKey(cell.x, cell.z)] or {}
		if
			not PlacementRules.canPlaceZoneFlags(flags)
			or (flags.zoneType ~= nil and (flags.zoneDensity ~= nil or density ~= nil) and flags.zoneDensity ~= density)
		then
			blocked += 1
			makePreviewPart(cell.x, cell.z, Theme.Colors.previewInvalid, 0.28)
		elseif flags.zoneType ~= zoneType or flags.zoneDensity ~= density then
			priced += 1
			local frontage = PlacementRules.hasPreviewFrontage(cell.x, cell.z, lookup)
			if frontage then
				roadside += 1
			end
			local tint = if frontage then color else emptyColor
			if lowDemand and frontage then
				tint = tint:Lerp(Color3.fromRGB(120, 120, 110), 0.35)
			end
			local part = makePreviewPart(cell.x, cell.z, tint, 0.22)
			part.Material = Enum.Material.SmoothPlastic
			part.Transparency = if frontage
				then (if lowDemand then 0.42 else Config.ZONE_TRANSPARENCY - 0.12)
				else 0.62
			-- Dense residential: thin hatch stripe so density reads before paint settles
			if densityHatch and frontage then
				local hatch = makePreviewPart(cell.x, cell.z, color:Lerp(Color3.new(1, 1, 1), 0.25), 0.32, 0.35)
				hatch.Material = Enum.Material.SmoothPlastic
				hatch.Transparency = 0.35
				hatch.Size = Vector3.new(Config.GRID_SIZE * 0.28, 0.34, Config.GRID_SIZE * 0.78)
			end
		end
	end
	local densityLabel = if density then (" · " .. density) else ""
	local message = if priced == 0
		then (if blocked > 0 then "Blocked · Clear existing lots" else "No new lots")
		else string.format(
			"%s%s · %d roadside · %d need roads",
			FormatUtil.money(priced * Config.ZONE_COST_PER_CELL),
			densityLabel,
			roadside,
			priced - roadside
		)
	if lowDemand and roadside > 0 then
		message ..= " · Low demand"
	end
	showCostBillboard(hoverX, hoverZ, message, priced > 0)
end

local function updateBulldozePreview()
	clearPreview()
	ensurePreviewFolder()
	makePreviewPart(hoverX, hoverZ, Theme.Colors.previewInvalid, 0.55)
end

local function conduitKindFromTool(tool: Types.ToolId): Types.UtilityNetworkKind?
	if tool == "PowerLine" then
		return "Power"
	elseif tool == "WaterPipe" then
		return "Water"
	elseif tool == "SewagePipe" then
		return "Sewage"
	end
	return nil
end

local function facilityKindFromTool(tool: Types.ToolId): Types.UtilityFacilityKind?
	local map: { [Types.ToolId]: Types.UtilityFacilityKind } = {
		SmallPowerPlant = "SmallPowerPlant",
		LargePowerPlant = "LargePowerPlant",
		Substation = "Substation",
		WaterTower = "WaterTower",
		WaterPump = "WaterPump",
		SewageOutlet = "SewageOutlet",
		SewagePlant = "SewagePlant",
	}
	return map[tool]
end

local routeDraftStops: { string } = {}
local onRouteDraft: (({ string }) -> ())? = nil

function PlacementController.getRouteDraft(): { string }
	return table.clone(routeDraftStops)
end

function PlacementController.clearRouteDraft()
	table.clear(routeDraftStops)
	if onRouteDraft then
		onRouteDraft(routeDraftStops)
	end
end

function PlacementController.onRouteDraftChanged(callback: ({ string }) -> ())
	onRouteDraft = callback
end

local function updateConduitPreview(kind: Types.UtilityNetworkKind)
	clearPreview()
	ensurePreviewFolder()
	local color = if kind == "Power"
		then UtilityConfig.POWER_LINE_COLOR
		elseif kind == "Water" then UtilityConfig.WATER_PIPE_COLOR
		else UtilityConfig.SEWAGE_PIPE_COLOR
	if not dragging then
		makePreviewPart(hoverX, hoverZ, color)
		return
	end
	local path = GridUtil.straightPath(dragStartX, dragStartZ, hoverX, hoverZ)
	local valid = #path <= UtilityConfig.MAX_CONDUIT_LENGTH
	local previewColor = if valid then color else Theme.Colors.previewInvalid
	for _, cell in path do
		if GridUtil.inBounds(cell.x, cell.z) then
			makePreviewPart(cell.x, cell.z, previewColor)
		end
	end
	local costPer = if kind == "Power"
		then UtilityConfig.POWER_LINE_COST
		elseif kind == "Water" then UtilityConfig.WATER_PIPE_COST
		else UtilityConfig.SEWAGE_PIPE_COST
	local mid = path[math.ceil(#path / 2)] or path[1]
	if mid then
		showCostBillboard(mid.x, mid.z, string.format("%s · %d", FormatUtil.money(#path * costPer), #path), valid)
	end
end

local function updateFacilityPreview(kind: Types.UtilityFacilityKind)
	clearPreview()
	ensurePreviewFolder()
	local def = UtilityConfig.FACILITIES[kind]
	if not def then
		return
	end
	for dx = 0, def.size - 1 do
		for dz = 0, def.size - 1 do
			makePreviewPart(hoverX + dx, hoverZ + dz, def.color, 0.8)
		end
	end
	showCostBillboard(hoverX, hoverZ, FormatUtil.money(def.cost) .. " · " .. def.displayName, true)
end

local function clientHasRoadAt(x: number, z: number): boolean
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local roads = if city then city:FindFirstChild(Config.FOLDER_ROADS) else nil
	return if roads then roads:FindFirstChild(string.format("Road_%d_%d", x, z)) ~= nil else false
end

local function clientRoadIsParallel(x: number, z: number, heading: number): boolean
	local fx, fz = RailPlacementRules.headingVector(heading)
	local rx, rz = RailPlacementRules.rightVector(heading)
	local along = clientHasRoadAt(x + fx, z + fz) or clientHasRoadAt(x - fx, z - fz)
	local across = clientHasRoadAt(x + rx, z + rz) or clientHasRoadAt(x - rx, z - rz)
	return along and not across
end

local function clientCollectRailSegments(): { RailPlacementRules.SegmentRef }
	local list: { RailPlacementRules.SegmentRef } = {}
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if city then city:FindFirstChild("Rail") else nil
	if not railFolder then
		return list
	end
	for _, child in railFolder:GetChildren() do
		local sx, sz, sh = string.match(child.Name, "^seg:(%-?%d+),(%-?%d+),(%-?%d+)$")
		if sx and sz and sh then
			local nx = tonumber(sx)
			local nz = tonumber(sz)
			local nh = tonumber(sh)
			local shapeAttr = child:GetAttribute("RailShape")
			local elevAttr = child:GetAttribute("RailElevation")
			if nx and nz and nh then
				table.insert(list, {
					x = nx,
					z = nz,
					heading = nh,
					shape = if typeof(shapeAttr) == "string" then shapeAttr else "Straight",
					elevation = if typeof(elevAttr) == "number" then elevAttr else 0,
				})
			end
		end
	end
	return list
end

local function clientCollectRailStations(): { RailPlacementRules.StationRef }
	local list: { RailPlacementRules.StationRef } = {}
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if city then city:FindFirstChild("Rail") else nil
	if not railFolder then
		return list
	end
	for _, child in railFolder:GetChildren() do
		local sx, sz = string.match(child.Name, "^stn:(%-?%d+),(%-?%d+)$")
		if sx and sz then
			local ax = tonumber(sx)
			local az = tonumber(sz)
			local hAttr = child:GetAttribute("RailHeading")
			local kAttr = child:GetAttribute("RailStationKind")
			if ax and az and typeof(hAttr) == "number" then
				table.insert(list, {
					anchorX = ax,
					anchorZ = az,
					heading = hAttr,
					kind = if typeof(kAttr) == "string" then kAttr else "SmallHalt",
				})
			end
		end
	end
	return list
end

local function clientHasRailAt(x: number, z: number): boolean
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local railFolder = if city then city:FindFirstChild("Rail") else nil
	if not railFolder then
		return false
	end
	local prefix = string.format("seg:%d,%d,", x, z)
	for _, child in railFolder:GetChildren() do
		if string.sub(child.Name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

local function styleRailGhost(model: Model, valid: boolean)
	local tint = if valid then Theme.Colors.previewValid else Theme.Colors.previewInvalid
	for _, desc in model:GetDescendants() do
		if desc:IsA("ProximityPrompt") or desc:IsA("SurfaceGui") or desc:IsA("BillboardGui") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
			desc.CastShadow = false
			local base = desc:GetAttribute("BaseColor")
			local orig = if typeof(base) == "Color3" then base else desc.Color
			if typeof(base) ~= "Color3" then
				desc:SetAttribute("BaseColor", orig)
			end
			local isRail = string.find(desc.Name, "Rail") ~= nil
				or desc.Name == "DirChevron"
				or desc.Name == "EntryMarker"
				or desc.Name == "ExitMarker"
			desc.Transparency = if isRail then 0.35 else 0.5
			desc.Color = orig:Lerp(tint, if isRail then 0.45 else 0.72)
		end
	end
end

local function buildRailGhost(
	action: string,
	kind: string,
	elevation: number?,
	rampSlope: number?,
	tier: string?
): Model
	local model: Model
	if action == "Station" then
		if kind == "ThroughStation" then
			model = RailModelKit.buildThroughStation(1, "Low")
		elseif kind == "Terminal" then
			model = RailModelKit.buildTerminal(1, "Low")
		elseif kind == "Depot" then
			model = RailModelKit.buildDepot(1, "Low")
		else
			model = RailModelKit.buildSmallHalt(1, "Low")
		end
	elseif action == "SpawnTrain" then
		local style = string.split(kind, ":")[1]
		if style == "Freight" then
			model = RailModelKit.buildFreightLocomotive(1, "Low")
		elseif style == "Express" or style == "Subway" or style == "Commuter" then
			model = RailModelKit.buildPowerCar(1, "Low", style :: any, spawnModelId)
		else
			model = RailModelKit.buildPowerCar(1, "Low", "Commuter", spawnModelId)
		end
	elseif kind == "LevelCrossing" then
		model = RailModelKit.buildLevelCrossing((tier or "Medium") :: any)
	else
		model = RailModelKit.buildTrackSegment(kind, (tier or "Medium") :: any, elevation, rampSlope)
	end

	local primary = model.PrimaryPart
	if primary then
		local chevron = Instance.new("WedgePart")
		chevron.Name = "DirChevron"
		chevron.Size = Vector3.new(2.4, 0.4, 3.6)
		chevron.Material = Enum.Material.Neon
		chevron.Color = Theme.Colors.previewValid
		if action == "Station" then
			local trackX = if kind == "ThroughStation" then 10 else 0
			local markerY = if kind == "Terminal" then -3.5 else 0.5
			local entryZ = if kind == "Terminal" then 130 else 108
			local exitZ = -108
			chevron.CFrame = primary.CFrame
				* CFrame.new(trackX, markerY + 0.6, if kind == "Terminal" then 10 else exitZ - 4)

			local function addAlignMarker(name: string, zPos: number)
				local marker = Instance.new("Part")
				marker.Name = name
				marker.Size = Vector3.new(5.6, 0.35, 3.2)
				marker.Material = Enum.Material.Neon
				marker.Color = Theme.Colors.previewValid
				marker.CFrame = primary.CFrame * CFrame.new(trackX, markerY, zPos)
				marker.Parent = model
			end
			addAlignMarker("EntryMarker", entryZ)
			if kind ~= "Terminal" then
				addAlignMarker("ExitMarker", exitZ)
			end
		elseif kind == "CurveLeft" then
			chevron.CFrame = primary.CFrame * CFrame.new(-10, 1.1, -16) * CFrame.Angles(0, math.rad(90), 0)
		elseif kind == "CurveRight" then
			chevron.CFrame = primary.CFrame * CFrame.new(10, 1.1, -16) * CFrame.Angles(0, math.rad(-90), 0)
		elseif action == "SpawnTrain" then
			local offYAttr = model:GetAttribute("PrimaryOffsetY")
			local offY = if typeof(offYAttr) == "number" then offYAttr else 0
			chevron.CFrame = primary.CFrame * CFrame.new(0, -offY + 1.0, -14.8)
		else
			chevron.CFrame = primary.CFrame * CFrame.new(0, 1.1, -6.2)
		end
		chevron.Parent = model
	end
	return model
end

local function acquireRailGhost(
	action: string,
	kind: string,
	elevation: number?,
	rampSlope: number?,
	tier: string?
): Model
	local slope = rampSlope or 0
	local elev = elevation or 0
	local t = tier or "Medium"
	local tag = string.format("Ghost_%s_%s_%d_%d_%s", action, kind, elev, slope, t)
	if action == "SpawnTrain" and spawnModelId then
		tag ..= "_" .. spawnModelId
	end
	local pool = railGhostPool[tag]
	if pool and #pool > 0 then
		local cached = table.remove(pool) :: Model
		return cached
	end
	local built = buildRailGhost(action, kind, elev, slope, t)
	built.Name = tag
	return built
end

local function pivotRailGhost(
	model: Model,
	action: string,
	kind: string,
	x: number,
	z: number,
	heading: number,
	elevation: number?,
	rampSlope: number?
)
	local ax, az, ay = RailPlacementRules.placementAnchor(x, z, heading, action, elevation)
	if action == "Station" then
		local ox, oy, oz = RailPlacementRules.stationPivotOffset(kind)
		local worldCenter = GridUtil.gridToWorld(ax, az, 0)
		model:PivotTo(CFrame.new(worldCenter) * CFrame.Angles(0, -math.rad(heading), 0) * CFrame.new(ox, oy, oz))
	elseif rampSlope and rampSlope ~= 0 then
		local world = GridUtil.gridToWorld(ax, az, ay)
		local pitch = rampSlope * math.atan2(12, Config.GRID_SIZE)
		model:PivotTo(
			CFrame.new(world - Vector3.new(0, 6, 0))
				* CFrame.Angles(0, -math.rad(heading), 0)
				* CFrame.Angles(pitch, 0, 0)
		)
	elseif action == "SpawnTrain" then
		local world = GridUtil.gridToWorld(ax, az, ay)
		local offYAttr = model:GetAttribute("PrimaryOffsetY")
		local offY = if typeof(offYAttr) == "number" then offYAttr else 0
		model:PivotTo(CFrame.new(world + Vector3.new(0, 5.65 + offY, 0)) * CFrame.Angles(0, -math.rad(heading), 0))
	else
		local world = GridUtil.gridToWorld(ax, az, ay)
		model:PivotTo(CFrame.new(world) * CFrame.Angles(0, -math.rad(heading), 0))
	end
end

local function findSpawnSnapTarget(
	tx: number,
	tz: number,
	existingSegments: { RailPlacementRules.SegmentRef },
	existingStations: { RailPlacementRules.StationRef }
): (boolean, number, number, number, number)
	local exactSeg: RailPlacementRules.SegmentRef? = nil
	for _, seg in existingSegments do
		local d = math.abs(seg.x - tx) + math.abs(seg.z - tz)
		local fx, fz = RailPlacementRules.headingVector(seg.heading)
		local onCurve = (seg.shape == "CurveLeft" or seg.shape == "CurveRight")
			and tx == seg.x + fx
			and tz == seg.z + fz
		if d == 0 or onCurve then
			exactSeg = seg
			break
		end
	end
	if exactSeg then
		return true, exactSeg.x, exactSeg.z, exactSeg.heading, exactSeg.elevation or 0
	end
	for _, stn in existingStations do
		local fp = RailPlacementRules.stationFootprint(stn.anchorX, stn.anchorZ, stn.heading, stn.kind or "SmallHalt")
		for _, c in fp do
			if c.x == tx and c.z == tz then
				return true, c.x, c.z, stn.heading, 0
			end
		end
	end
	for _, seg in existingSegments do
		if math.abs(seg.x - tx) + math.abs(seg.z - tz) <= 1 then
			return true, seg.x, seg.z, seg.heading, seg.elevation or 0
		end
	end
	return false, tx, tz, railHeading, 0
end

local function emitRailPreviewState()
	if not onRailPreviewChangedCb then
		return
	end
	local spec = RAIL_TOOLS[currentTool]
	if not spec then
		onRailPreviewChangedCb({
			active = false,
			tool = currentTool,
			label = "",
			action = "",
			heading = 0,
			elevation = 0,
			snapped = false,
			isCrossing = false,
			isRamp = false,
			valid = true,
			touchDraft = false,
		})
		return
	end
	onRailPreviewChangedCb({
		active = true,
		tool = currentTool,
		label = spec.label,
		action = spec.action,
		heading = lastEffectiveRailHeading,
		elevation = if spec.action == "Segment" then railElevation else 0,
		snapped = lastRailSnapped,
		isCrossing = lastRailIsCrossing,
		isRamp = lastRailIsRamp,
		valid = lastRailValid,
		touchDraft = touchDraft,
	})
end

local function selectUpgrade(x: number, z: number, drawPreview: boolean?): (string?, string)
	local lookup = PlacementRules.zonePreviewLookup(x - 1, z - 1, x + 1, z + 1)
	local flags = lookup[GridUtil.cellKey(x, z)]
	if not flags or not flags.hasRoad then
		return nil, "Select an existing street"
	end
	local current = flags.roadType or RoadCatalog.DEFAULT
	local target: string? = selectedRoadType
	if not RoadCatalog.canUpgrade(current, selectedRoadType) then
		target = nil
		for _, id in RoadCatalog.ORDER do
			if RoadCatalog.canUpgrade(current, id) then
				target = id
				break
			end
		end
	end
	if not target then
		return nil, "No compatible upgrade"
	end
	local def = RoadCatalog.get(target)
	local loss = 0
	if not def.allowsZoning and RoadCatalog.get(current).allowsZoning then
		for _, lot in GridUtil.neighbors4(x, z) do
			local lotFlags = lookup[GridUtil.cellKey(lot.x, lot.z)]
			if lotFlags and lotFlags.hasZone then
				local alternative = false
				for _, edge in GridUtil.neighbors4(lot.x, lot.z) do
					local road = lookup[GridUtil.cellKey(edge.x, edge.z)]
					if
						(edge.x ~= x or edge.z ~= z)
						and road
						and road.hasRoad
						and RoadCatalog.get(road.roadType).allowsZoning
					then
						alternative = true
					end
				end
				if not alternative then
					loss += 1
					if drawPreview then
						makePreviewPart(lot.x, lot.z, Theme.Colors.previewInvalid, 0.25)
					end
				end
			end
		end
	end
	return target,
		string.format(
			"%s · $%d · frontage lost %d",
			def.displayName,
			RoadCatalog.upgradeCost(current, target) or 0,
			loss
		)
end

local function refreshPreview()
	if currentTool == "None" then
		return
	end
	if currentTool == "Road" then
		updateRoadPreview()
	elseif currentTool == "RoadUpgrade" then
		clearPreview()
		ensurePreviewFolder()
		makePreviewPart(hoverX, hoverZ, Theme.Colors.accent, 0.7)
		if ReleaseConfig.ENABLE_STREETS_PILOT then
			local target, info = selectUpgrade(hoverX, hoverZ, true)
			showCostBillboard(hoverX, hoverZ, info, target ~= nil)
		else
			showCostBillboard(hoverX, hoverZ, "Click a road to upgrade it", true)
		end
	elseif currentTool == "TrafficLight" or currentTool == "StopSign" then
		clearPreview()
		ensurePreviewFolder()
		local c = if currentTool == "TrafficLight" then Theme.Colors.toolTrafficLight else Theme.Colors.toolStopSign
		makePreviewPart(hoverX, hoverZ, c, 0.9)
		local cost = if currentTool == "TrafficLight"
			then RoadCatalog.TRAFFIC_LIGHT_COST
			else RoadCatalog.STOP_SIGN_COST
		showCostBillboard(hoverX, hoverZ, FormatUtil.money(cost) .. " · " .. currentTool, true)
	elseif currentTool == "TerrainRaise" then
		updateTerrainPreview("Raise")
	elseif currentTool == "TerrainLower" then
		updateTerrainPreview("Lower")
	elseif currentTool == "TerrainFlatten" then
		updateTerrainPreview("Flatten")
	elseif currentTool == "TerrainSmooth" then
		updateTerrainPreview("Smooth")
	elseif currentTool == "ZoneResidential" then
		updateZonePreview("Residential", if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then "Detached" else nil)
	elseif currentTool == "ZoneApartments" and ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then
		updateZonePreview("Residential", "Apartments")
	elseif currentTool == "ZoneCommercial" then
		updateZonePreview("Commercial")
	elseif currentTool == "ZoneIndustrial" then
		updateZonePreview("Industrial")
	elseif currentTool == "Bulldozer" then
		updateBulldozePreview()
	elseif currentTool == "BusStop" then
		clearPreview()
		ensurePreviewFolder()
		local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
		makePreviewPart(hoverX, hoverZ, TrafficConfig.BUS_STOP_COLOR, 0.85)
		showCostBillboard(hoverX, hoverZ, FormatUtil.money(TrafficConfig.BUS_STOP_COST) .. " · Bus Stop", true)
	elseif currentTool == "BusRoute" then
		clearPreview()
		ensurePreviewFolder()
		makePreviewPart(hoverX, hoverZ, Theme.Colors.accent, 0.5)
		showCostBillboard(hoverX, hoverZ, string.format("Route draft: %d stops · click stops", #routeDraftStops), true)
	else
		local ck = conduitKindFromTool(currentTool)
		if ck then
			updateConduitPreview(ck)
			return
		end
		local fk = facilityKindFromTool(currentTool)
		if fk then
			updateFacilityPreview(fk)
			return
		end
		if currentTool == "OfficeTower2x2" then
			clearPreview()
			ensurePreviewFolder()
			local valid = PlacementRules.canPreviewOfficeTower(hoverX, hoverZ, officeTowerRotation)
			local color = if valid then Theme.Colors.zoneTint else Theme.Colors.previewInvalid
			for dx = 0, 1 do
				for dz = 0, 1 do
					local x, z = hoverX + dx, hoverZ + dz
					if GridUtil.inBounds(x, z) then
						makePreviewPart(x, z, color, 0.55)
					end
				end
			end
			showCostBillboard(
				hoverX,
				hoverZ,
				string.format(
					"Office Tower · %s · %d° · [ ] rotate",
					FormatUtil.money(LargeBuildingRules.constructionCost(Config.ZONE_COST_PER_CELL)),
					officeTowerRotation
				),
				valid
			)
			return
		end
		local railSpec = RAIL_TOOLS[currentTool]
		if railSpec then
			local existingSegments = clientCollectRailSegments()
			local existingStations = clientCollectRailStations()
			if railSpec.action == "SpawnTrain" then
				local found, snapX, snapZ, snapHeading, snapElev =
					findSpawnSnapTarget(hoverX, hoverZ, existingSegments, existingStations)
				lastEffectiveRailHeading = snapHeading
				lastRailSnapped = found
				lastRailIsCrossing = false
				lastRailIsRamp = false
				lastRailValid = found
				local spawnTag = string.format("Ghost_SpawnTrain_%s_%d_0_Low", railSpec.kind, snapElev)
				if spawnModelId then
					spawnTag ..= "_" .. spawnModelId
				end
				local key = string.format("%s|%d,%d|%d|%s", spawnTag, snapX, snapZ, snapHeading, tostring(found))
				if railGhostKey ~= key or #railGhostModels == 0 then
					local reused = #railGhostModels == 1 and railGhostModels[1].Name == spawnTag
					if reused then
						local ghost = railGhostModels[1]
						pivotRailGhost(ghost, "SpawnTrain", railSpec.kind, snapX, snapZ, snapHeading, snapElev, 0)
						styleRailGhost(ghost, found)
						railGhostKey = key
					else
						clearPreview()
						ensurePreviewFolder()
						railGhostKey = key
						local ghost = acquireRailGhost("SpawnTrain", railSpec.kind, snapElev, 0, "Low")
						pivotRailGhost(ghost, "SpawnTrain", railSpec.kind, snapX, snapZ, snapHeading, snapElev, 0)
						styleRailGhost(ghost, found)
						ghost.Parent = previewFolder
						table.insert(railGhostModels, ghost)
					end
				end
				local parts = string.split(railSpec.kind, ":")
				local style = parts[1] or "Commuter"
				local carsLabel = parts[2] or "2"
				local modelTitle = if style == "Freight"
					then "Freight Loco"
					elseif spawnModelId then RailModelRules.getTrainModel(spawnModelId).displayName
					else style
				local promptText = if found
					then string.format("Spawn %s (%s cars) · Click to place", modelTitle, carsLabel)
					else "Move over a rail track or station to spawn"
				showCostBillboard(snapX, snapZ, promptText, found)
				emitRailPreviewState()
				return
			end
			local effectiveHeading: number
			local isSnapped = false
			if manualRailRotate then
				effectiveHeading = railHeading
			else
				effectiveHeading, isSnapped =
					RailPlacementRules.snapHeading(hoverX, hoverZ, existingSegments, railHeading, existingStations)
			end
			lastEffectiveRailHeading = effectiveHeading
			lastRailSnapped = isSnapped
			local elev = if railSpec.action == "Segment" then railElevation else 0
			local elevName = if elev == 0 then "Ground" elseif elev == 1 then "Elevated 1" else "Elevated 2"

			if currentTool == "RailStraight" and dragging then
				local chain, chainHeading = RailPlacementRules.straightChain(
					dragStartX,
					dragStartZ,
					hoverX,
					hoverZ,
					RailPlacementRules.MAX_DRAG_SEGMENTS,
					effectiveHeading
				)
				lastEffectiveRailHeading = chainHeading
				local key =
					string.format("chain|%d,%d|%d,%d|%d|%d", dragStartX, dragStartZ, hoverX, hoverZ, chainHeading, elev)
				if railGhostKey == key and #railGhostModels > 0 then
					emitRailPreviewState()
					return
				end
				clearPreview()
				ensurePreviewFolder()
				railGhostKey = key
				local allValid = true
				local anyCrossing = false
				local anyStationConn = false
				local firstReason: string? = nil
				local ghostTier = if #chain > 48 then "Far" else "Low"
				for _, seg in chain do
					if
						elev == 0
						and RailPlacementRules.isStationCenterlineCell(seg.x, seg.z, seg.heading, existingStations)
					then
						anyStationConn = true
						continue
					end
					local hasRoadHere = clientHasRoadAt(seg.x, seg.z)
					local parallel = hasRoadHere and clientRoadIsParallel(seg.x, seg.z, seg.heading)
					local effShape, shapeOk, shapeErr =
						RailPlacementRules.resolveShapeForRoad("Straight", hasRoadHere, parallel, elev)
					if effShape == "LevelCrossing" then
						anyCrossing = true
					end
					local segCells = RailPlacementRules.segmentFootprint(seg.x, seg.z, seg.heading, effShape)
					local inMap = RailPlacementRules.inBounds(segCells, Config.MAP_CELLS)
					local segValid = inMap and shapeOk
					if not segValid then
						allValid = false
						if not firstReason then
							firstReason = shapeErr or "Outside map bounds"
						end
					end
					local ghost = acquireRailGhost("Segment", effShape, elev, 0, ghostTier)
					pivotRailGhost(ghost, "Segment", effShape, seg.x, seg.z, seg.heading, elev, 0)
					styleRailGhost(ghost, segValid)
					ghost.Parent = previewFolder
					table.insert(railGhostModels, ghost)
				end
				lastRailIsCrossing = anyCrossing
				lastRailIsRamp = false
				lastRailValid = allValid
				local text = if firstReason
					then string.format("%s (%s) · %d · %s", railSpec.label, elevName, #chain, firstReason)
					elseif anyStationConn then string.format(
						"%s (%s) · Connects into station · Release to build",
						railSpec.label,
						elevName
					)
					else string.format(
						"%s (%s) · %d segments · Release to build",
						railSpec.label,
						elevName,
						#chain
					)
				showCostBillboard(hoverX, hoverZ, text, allValid)
				emitRailPreviewState()
				return
			end

			local effKind = railSpec.kind
			local roadOk = true
			local roadErr: string? = nil
			if railSpec.action == "Segment" then
				local hasRoadHere = clientHasRoadAt(hoverX, hoverZ)
				local parallel = hasRoadHere and clientRoadIsParallel(hoverX, hoverZ, effectiveHeading)
				effKind, roadOk, roadErr =
					RailPlacementRules.resolveShapeForRoad(railSpec.kind, hasRoadHere, parallel, elev)
			end
			local cells = if railSpec.action == "Station"
				then RailPlacementRules.stationFootprint(hoverX, hoverZ, effectiveHeading, effKind)
				else RailPlacementRules.segmentFootprint(hoverX, hoverZ, effectiveHeading, effKind)
			local blocked = false
			if railSpec.action == "Station" then
				for _, c in cells do
					if clientHasRoadAt(c.x, c.z) then
						blocked = true
						roadErr = "Blocked by road"
						break
					elseif clientHasRailAt(c.x, c.z) then
						local matchedAbsorb = false
						for _, seg in existingSegments do
							if
								seg.x == c.x
								and seg.z == c.z
								and RailPlacementRules.canStationAbsorbSegment(
									hoverX,
									hoverZ,
									effectiveHeading,
									effKind,
									seg
								)
							then
								matchedAbsorb = true
								break
							end
						end
						if not matchedAbsorb then
							blocked = true
							roadErr = "Blocked by unaligned track"
							break
						end
					end
				end
			end
			local rampSlope = if railSpec.action == "Segment"
					and effKind == "Straight"
					and elev >= 1
				then RailPlacementRules.rampSlopeForSegment({
					x = hoverX,
					z = hoverZ,
					heading = effectiveHeading,
					shape = "Straight",
					elevation = elev,
				}, existingSegments)
				else 0
			local valid = RailPlacementRules.inBounds(cells, Config.MAP_CELLS) and roadOk and not blocked
			lastRailIsCrossing = effKind == "LevelCrossing"
			lastRailIsRamp = rampSlope ~= 0
			lastRailValid = valid
			local key = string.format(
				"single|%s|%s|%d|%d,%d|%d|%d|%s|%s",
				currentTool,
				effKind,
				effectiveHeading,
				hoverX,
				hoverZ,
				elev,
				rampSlope,
				tostring(valid),
				tostring(touchDraft)
			)
			if railGhostKey == key and #railGhostModels > 0 then
				emitRailPreviewState()
				return
			end
			ensurePreviewFolder()
			local ghostTag = string.format("Ghost_%s_%s_%d_%d_Medium", railSpec.action, effKind, elev, rampSlope)
			local reused = #railGhostModels == 1 and railGhostModels[1].Name == ghostTag
			if reused then
				local ghost = railGhostModels[1]
				pivotRailGhost(ghost, railSpec.action, effKind, hoverX, hoverZ, effectiveHeading, elev, rampSlope)
				styleRailGhost(ghost, valid)
				railGhostKey = key
				if costLabel then
					costLabel:Destroy()
					costLabel = nil
				end
			else
				clearPreview()
				ensurePreviewFolder()
				railGhostKey = key
				local ghost = acquireRailGhost(railSpec.action, effKind, elev, rampSlope, "Medium")
				pivotRailGhost(ghost, railSpec.action, effKind, hoverX, hoverZ, effectiveHeading, elev, rampSlope)
				styleRailGhost(ghost, valid)
				ghost.Parent = previewFolder
				table.insert(railGhostModels, ghost)
			end
			local labelText = if roadErr
				then roadErr
				elseif effKind == "LevelCrossing" then string.format(
					"Level Crossing · %d° · Auto on road",
					effectiveHeading
				)
				elseif railSpec.action == "Segment" then string.format(
					"%s · %s · %d° · Q/E height · R / [ ] rotate",
					railSpec.label,
					elevName,
					effectiveHeading
				)
				elseif valid then string.format("%s · %d° · R / [ ] rotate", railSpec.label, effectiveHeading)
				else "Outside map bounds"
			showCostBillboard(hoverX, hoverZ, labelText, valid)
			emitRailPreviewState()
			return
		end
		local civicDef = ServiceConfig.CIVIC[currentTool]
		if civicDef then
			clearPreview()
			ensurePreviewFolder()
			-- Chebyshev coverage disk: soft fill + brighter ring (CS2 service-radius preview)
			local radius = math.clamp(civicDef.radius or 1, 1, 24)
			local step = if radius >= 14 then 2 elseif radius >= 9 then 2 else 1
			local fillColor = civicDef.color:Lerp(Color3.new(1, 1, 1), 0.35)
			local ringColor = civicDef.color
			for dx = -radius, radius, step do
				for dz = -radius, radius, step do
					local cheb = math.max(math.abs(dx), math.abs(dz))
					if cheb <= radius and GridUtil.inBounds(hoverX + dx, hoverZ + dz) then
						local onRing = cheb >= radius - (if step > 1 then step else 0)
						local plate = makePreviewPart(
							hoverX + dx,
							hoverZ + dz,
							if onRing then ringColor else fillColor,
							if onRing then 0.28 else 0.14,
							if onRing then 0.92 else 0.78
						)
						plate.Transparency = if onRing then 0.45 else 0.72
						plate.Material = Enum.Material.SmoothPlastic
					end
				end
			end
			makePreviewPart(hoverX, hoverZ, civicDef.color, 0.95, 1.05)
			showCostBillboard(
				hoverX,
				hoverZ,
				string.format(
					"%s · %s · coverage %d cells",
					FormatUtil.money(civicDef.cost),
					civicDef.displayName,
					radius
				),
				true
			)
			return
		end
		local attrDef = EconomyConfig.ATTRACTIONS[currentTool]
		if attrDef then
			clearPreview()
			ensurePreviewFolder()
			makePreviewPart(hoverX, hoverZ, attrDef.color, 0.9)
			showCostBillboard(hoverX, hoverZ, FormatUtil.money(attrDef.cost) .. " · " .. attrDef.displayName, true)
			return
		end
		local megaKind = MEGA_TOOL_MAP[currentTool]
		if megaKind then
			local def = MegaProjectConfig.PROJECTS[megaKind]
			if def then
				clearPreview()
				ensurePreviewFolder()
				local side = def.footprint
				for dx = 0, side - 1 do
					for dz = 0, side - 1 do
						makePreviewPart(hoverX + dx, hoverZ + dz, def.color, 0.55)
					end
				end
				showCostBillboard(
					hoverX,
					hoverZ,
					string.format("%s · %s · %d stages", FormatUtil.money(def.cost), def.displayName, def.stages),
					true
				)
			end
			return
		end
		if currentTool == "PlantTree" or currentTool == "ParkingLot" then
			clearPreview()
			ensurePreviewFolder()
			makePreviewPart(hoverX, hoverZ, Theme.Colors.toolTree, 0.7)
			showCostBillboard(
				hoverX,
				hoverZ,
				if currentTool == "ParkingLot" then "$450 · 2 parking spaces" else "$75 · Tree",
				true
			)
			return
		end
		if currentTool == "RegionalGate" then
			clearPreview()
			ensurePreviewFolder()
			makePreviewPart(hoverX, hoverZ, Theme.Colors.toolRegionalGate, 0.85)
			showCostBillboard(
				hoverX,
				hoverZ,
				FormatUtil.money(EconomyConfig.CONNECTION_COST) .. " · Regional Gate",
				true
			)
			return
		end
		if currentTool == "DistrictPaint" or currentTool == "DistrictErase" then
			clearPreview()
			ensurePreviewFolder()
			local minX = if dragging then math.min(dragStartX, hoverX) else hoverX
			local maxX = if dragging then math.max(dragStartX, hoverX) else hoverX
			local minZ = if dragging then math.min(dragStartZ, hoverZ) else hoverZ
			local maxZ = if dragging then math.max(dragStartZ, hoverZ) else hoverZ
			if
				ReleaseConfig.ENABLE_LOCAL_ECONOMY
				and (maxX - minX + 1) * (maxZ - minZ + 1) > ServiceConfig.DISTRICT_PAINT_MAX
			then
				showCostBillboard(hoverX, hoverZ, "District stroke too large", false)
				return
			end
			local paintColor = ServiceConfig.DISTRICT_COLORS[1] or Theme.Colors.accent
			local color = if currentTool == "DistrictErase" then Theme.Colors.previewInvalid else paintColor
			for x = minX, maxX do
				for z = minZ, maxZ do
					local p = makePreviewPart(x, z, color, 0.42)
					p.Material = Enum.Material.SmoothPlastic
					p.Transparency = if currentTool == "DistrictErase" then 0.4 else 0.48
				end
			end
			local cells = (maxX - minX + 1) * (maxZ - minZ + 1)
			showCostBillboard(
				hoverX,
				hoverZ,
				if currentTool == "DistrictErase"
					then string.format("Erase district · %d cells", cells)
					else string.format("Paint district · %d cells", cells),
				true
			)
		end
	end
end

local function zoneTypeFromTool(tool: Types.ToolId): Types.ZoneType?
	if tool == "ZoneResidential" or tool == "ZoneApartments" then
		return "Residential"
	elseif tool == "ZoneCommercial" then
		return "Commercial"
	elseif tool == "ZoneIndustrial" then
		return "Industrial"
	end
	return nil
end

local function finishDrag()
	if busy or not dragging then
		dragging = false
		return
	end
	dragging = false
	touchDraft = false
	if onTouchDraft then
		onTouchDraft(false)
	end
	busy = true
	local targetX, targetZ = hoverX, hoverZ
	local submittedTool = currentTool

	task.spawn(function()
		local okInvoke, result = pcall(function()
			local facility = facilityKindFromTool(submittedTool)
			if facility then
				return remotes.PlaceUtilityFacility:InvokeServer(facility, dragStartX, dragStartZ)
			end
			local submittedRail = RAIL_TOOLS[submittedTool]
			if submittedRail then
				if submittedTool == "RailStraight" then
					if dragStartX == targetX and dragStartZ == targetZ then
						return remotes.PlaceRail:InvokeServer(
							"Segment",
							dragStartX,
							dragStartZ,
							lastEffectiveRailHeading,
							"Straight",
							railElevation
						)
					end
					return remotes.PlaceRail:InvokeServer(
						"Chain",
						dragStartX,
						dragStartZ,
						lastEffectiveRailHeading,
						string.format("%d,%d", targetX, targetZ),
						railElevation
					)
				end
				return remotes.PlaceRail:InvokeServer(
					submittedRail.action,
					targetX,
					targetZ,
					lastEffectiveRailHeading,
					submittedRail.kind,
					if submittedRail.action == "Segment" then railElevation else 0,
					nil,
					nil,
					if submittedRail.action == "SpawnTrain" then spawnModelId else nil
				)
			end
			if submittedTool == "Road" then
				return remotes.PlaceRoad:InvokeServer(dragStartX, dragStartZ, targetX, targetZ, selectedRoadType, nil)
			end
			if submittedTool == "RoadUpgrade" and ReleaseConfig.ENABLE_STREETS_PILOT then
				local target = selectUpgrade(targetX, targetZ)
				if not target then
					return { ok = false, message = "No compatible upgrade here" }
				end
				return remotes.UpgradeRoad:InvokeServer(targetX, targetZ, target)
			end
			local zt = zoneTypeFromTool(currentTool)
			if zt then
				local minX = math.min(dragStartX, hoverX)
				local maxX = math.max(dragStartX, hoverX)
				local minZ = math.min(dragStartZ, hoverZ)
				local maxZ = math.max(dragStartZ, hoverZ)
				local density = if not ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT
					then nil
					elseif submittedTool == "ZoneApartments" then "Apartments"
					elseif submittedTool == "ZoneResidential" then "Detached"
					else nil
				return remotes.PlaceZone:InvokeServer(minX, minZ, maxX, maxZ, zt, density)
			end
			local ck = conduitKindFromTool(currentTool)
			if ck then
				return remotes.PlaceUtilityLine:InvokeServer(ck, dragStartX, dragStartZ, hoverX, hoverZ)
			end
			if submittedTool == "DistrictPaint" or submittedTool == "DistrictErase" then
				local cells = {}
				local minX = math.min(dragStartX, targetX)
				local maxX = math.max(dragStartX, targetX)
				local minZ = math.min(dragStartZ, targetZ)
				local maxZ = math.max(dragStartZ, targetZ)
				if (maxX - minX + 1) * (maxZ - minZ + 1) > ServiceConfig.DISTRICT_PAINT_MAX then
					return { ok = false, message = "District stroke too large. Paint a smaller area." }
				end
				for x = minX, maxX do
					for z = minZ, maxZ do
						table.insert(cells, { x = x, z = z })
					end
				end
				return remotes.PaintDistrict:InvokeServer(cells, submittedTool == "DistrictErase")
			end
			return { ok = false, message = "No tool" }
		end)

		busy = false
		clearPreview()

		if not okInvoke then
			Feedback.fail()
			if onNotify then
				onNotify("The city did not confirm that action. Check your connection and try again.", "error")
			end
			return
		end

		local action = result :: Types.ActionResult
		if action and action.ok then
			Feedback.success()
			showPlacementEffect(targetX, targetZ)
		else
			Feedback.fail()
			highlightCell(
				if action and action.blockedX then action.blockedX else targetX,
				if action and action.blockedZ then action.blockedZ else targetZ,
				true
			)
		end
		if action and action.message and onNotify then
			onNotify(
				if action.ok then action.message else FirstCityRules.placementMessage(action.message),
				if action.ok then "success" else "error"
			)
		end
	end)
end

function PlacementController.onTouchDraft(callback: (boolean) -> ())
	onTouchDraft = callback
end

function PlacementController.confirmTouchDraft()
	if touchDraft then
		finishDrag()
	end
end

function PlacementController.cancelTouchDraft()
	touchDrag = nil
	touchDraft = false
	dragging = false
	clearPreview()
	if onTouchDraft then
		onTouchDraft(false)
	end
end

function PlacementController.setPlacementEnabled(value: boolean)
	placementEnabled = value
	if not value then
		PlacementController.setTool("None")
		PlacementController.clearSelection()
		dragging = false
	end
end

local function inspectCell(x: number, z: number)
	if selectedCell ~= nil and selectedCell.x == x and selectedCell.z == z then
		clearSelectionHighlight()
		selectedCell = nil
		if onSelection then
			onSelection({ kind = "empty", x = x, z = z, message = "Cleared" })
		end
		return
	end
	local selection = { x = x, z = z }
	selectedCell = selection
	highlightCell(x, z)
	Feedback.select()
	task.spawn(function()
		local ok, info = pcall(function()
			return remotes.QuerySelection:InvokeServer(x, z)
		end)
		if ok and info and info.kind and selectedCell == selection and onSelection then
			onSelection(info)
		end
	end)
end

function PlacementController.inspectAt(x: number, z: number)
	PlacementController.setTool("None")
	inspectCell(x, z)
end

local function notifyPlacementResult(result: Types.ActionResult, x: number, z: number)
	if result.ok then
		showPlacementEffect(x, z)
	else
		highlightCell(result.blockedX or x, result.blockedZ or z, true)
	end
	if onNotify then
		local message = result.message or "That build could not be placed."
		onNotify(
			if result.ok then message else FirstCityRules.placementMessage(message),
			if result.ok then "success" else "error"
		)
	end
end

function PlacementController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	ensurePreviewFolder()
	-- A GUI can disappear on release (Create city, Close, or a tool button).
	-- Inspect only a single tap that also began on the map.
	local touchBeganOnMap = false
	UserInputService.TouchTap:Connect(function(positions, processed)
		local canInspect = touchBeganOnMap
		touchBeganOnMap = false
		if not canInspect or #positions ~= 1 or processed or busy or not placementEnabled or currentTool ~= "None" then
			return
		end
		local x, z = raycastMouse(positions[1])
		if x ~= nil and z ~= nil then
			inspectCell(x, z)
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		local isTouch = input.UserInputType == Enum.UserInputType.Touch
		if isTouch then
			touchBeganOnMap = false
		end
		if processed or busy or touchDraft or touchDrag or isTyping() or not placementEnabled then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local screenPosition = if isTouch then Vector2.new(input.Position.X, input.Position.Y) else nil
		local titleMenu = player.PlayerGui:FindFirstChild("CityTitleMenu")
		if (titleMenu and titleMenu:IsA("ScreenGui") and titleMenu.Enabled) or isPointerOverGui(screenPosition) then
			return
		end

		local gx, gz, hit = raycastMouse(if isTouch then input else nil)
		if gx == nil or gz == nil then
			return
		end

		if currentTool == "None" then
			if isTouch then
				touchBeganOnMap = true
			else
				inspectCell(gx, gz)
			end
			return
		end

		if currentTool == "Road" and ReleaseConfig.ENABLE_STREETS_PILOT then
			gx, gz = snapRoadCell(gx, gz)
		end
		hoverX = gx
		hoverZ = gz
		dragStartX = gx
		dragStartZ = gz
		dragging = true

		local railSpec = RAIL_TOOLS[currentTool]
		local facilityKind = facilityKindFromTool(currentTool)
		if
			isTouch
			and (
				facilityKind
				or currentTool == "Road"
				or (ReleaseConfig.ENABLE_STREETS_PILOT and currentTool == "RoadUpgrade")
				or (ReleaseConfig.ENABLE_LOCAL_ECONOMY and (currentTool == "DistrictPaint" or currentTool == "DistrictErase"))
				or (railSpec ~= nil and railSpec.action ~= "SpawnTrain")
				or zoneTypeFromTool(currentTool)
				or conduitKindFromTool(currentTool)
			)
		then
			touchDrag = input
			refreshPreview()
			return
		end
		if facilityKind then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceUtilityFacility:InvokeServer(facilityKind, gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
						officeTowerRotation = 0
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if ServiceConfig.CIVIC[currentTool] then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceCivic:InvokeServer(currentTool, gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
						showPlacementEffect(gx, gz)
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "OfficeTower2x2" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceOfficeTower:InvokeServer(gx, gz, officeTowerRotation)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
						showPlacementEffect(gx, gz)
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if railSpec then
			if currentTool == "RailStraight" then
				refreshPreview()
				return
			end
			dragging = false
			busy = true
			local submitX, submitZ = gx, gz
			local submitHeading = lastEffectiveRailHeading
			if railSpec.action == "SpawnTrain" then
				local snappedOk, snapX, snapZ, snapHeading =
					findSpawnSnapTarget(gx, gz, clientCollectRailSegments(), clientCollectRailStations())
				if snappedOk then
					submitX = snapX
					submitZ = snapZ
					submitHeading = snapHeading
				end
			end
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceRail:InvokeServer(
						railSpec.action,
						submitX,
						submitZ,
						submitHeading,
						railSpec.kind,
						if railSpec.action == "Segment" then railElevation else 0,
						if railSpec.action == "SpawnTrain" and hit then hit.X else nil,
						if railSpec.action == "SpawnTrain" and hit then hit.Z else nil,
						if railSpec.action == "SpawnTrain" then spawnModelId else nil
					)
				end)
				busy = false
				clearPreview()
				if currentTool == "RailSpawnTrain" then
					refreshPreview()
				end
				if ok and result then
					if result.ok then
						Feedback.success()
						showPlacementEffect(submitX, submitZ)
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, submitX, submitZ)
					end
				end
			end)
			return
		end

		if EconomyConfig.ATTRACTIONS[currentTool] then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceAttraction:InvokeServer(currentTool, gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
						showPlacementEffect(gx, gz)
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		local megaKind = MEGA_TOOL_MAP[currentTool]
		if megaKind then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceMegaProject:InvokeServer(megaKind, gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "PlantTree" or currentTool == "ParkingLot" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceTree:InvokeServer(
						gx,
						gz,
						if currentTool == "ParkingLot" then "ParkingLot" else nil
					)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "RegionalGate" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceRegionalGate:InvokeServer(gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "BusStop" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceBusStop:InvokeServer(gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "BusRoute" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, info = pcall(function()
					return remotes.QuerySelection:InvokeServer(gx, gz)
				end)
				busy = false
				if ok and info and info.kind == "bus_stop" and info.busStopId then
					local already = false
					for _, sid in routeDraftStops do
						if sid == info.busStopId then
							already = true
							break
						end
					end
					if not already then
						table.insert(routeDraftStops, info.busStopId)
						Feedback.select()
						if onNotify then
							onNotify(
								string.format("Added stop %s (%d total)", info.busStopId, #routeDraftStops),
								"info"
							)
						end
						if onRouteDraft then
							onRouteDraft(routeDraftStops)
						end
					elseif onNotify then
						onNotify("Stop already in route draft", "warning")
					end
				elseif onNotify then
					onNotify("Click an existing bus stop to add it to the route", "warning")
				end
			end)
			return
		end

		if currentTool == "Road" and Keybinds.held("waypoint") then
			dragging = false
			multiSegmentMode = true
			table.insert(roadWaypoints, { x = gx, z = gz })
			Feedback.select()
			if onNotify then
				onNotify(string.format("Waypoint %d — Enter to build, Esc to cancel", #roadWaypoints), "info")
			end
			refreshPreview()
			return
		end

		if currentTool == "RoadUpgrade" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					local target = if ReleaseConfig.ENABLE_STREETS_PILOT
						then selectUpgrade(gx, gz)
						else selectedRoadType
					if not target then
						return { ok = false, message = "No compatible upgrade here" }
					end
					return remotes.UpgradeRoad:InvokeServer(gx, gz, target)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "TrafficLight" or currentTool == "StopSign" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceTrafficControl:InvokeServer(currentTool, gx, gz)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		local terrainMode = if currentTool == "TerrainRaise"
			then "Raise"
			elseif currentTool == "TerrainLower" then "Lower"
			elseif currentTool == "TerrainFlatten" then "Flatten"
			elseif currentTool == "TerrainSmooth" then "Smooth"
			else nil
		if terrainMode then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.ModifyTerrain:InvokeServer(terrainMode, gx, gz, terrainBrushRadius, 1)
				end)
				busy = false
				clearPreview()
				if ok and result then
					if result.ok then
						Feedback.success()
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
			return
		end

		if currentTool == "Bulldozer" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.Bulldoze:InvokeServer(gx, gz)
				end)
				busy = false
				if ok and result then
					if result.ok then
						Feedback.demolish()
						showPlacementEffect(gx, gz, Theme.Colors.danger)
						if selectedCell and selectedCell.x == gx and selectedCell.z == gz then
							clearSelectionHighlight()
							selectedCell = nil
							if onSelection then
								onSelection({ kind = "empty", x = gx, z = gz, message = "Cleared" })
							end
						end
					else
						Feedback.fail()
					end
					if onNotify then
						notifyPlacementResult(result, gx, gz)
					end
				end
			end)
		end

		refreshPreview()
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input == touchDrag then
			local gx, gz = raycastMouse(input)
			if gx ~= nil and gz ~= nil and not facilityKindFromTool(currentTool) then
				hoverX, hoverZ = gx, gz
			end
			touchDrag = nil
			if input.UserInputState == Enum.UserInputState.Cancel then
				PlacementController.cancelTouchDraft()
				return
			end
			touchDraft = true
			refreshPreview()
			if RAIL_TOOLS[currentTool] == nil and onTouchDraft then
				onTouchDraft(true)
			end
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			if dragging then
				finishDrag()
			end
		end
	end)

	RunService.RenderStepped:Connect(function()
		if currentTool == "None" or touchDraft or (touchDrag and facilityKindFromTool(currentTool)) then
			return
		end
		ensurePreviewFolder()
		local gx, gz = raycastMouse(touchDrag)
		if gx == nil or gz == nil then
			return
		end
		local roadPilot = currentTool == "Road" and ReleaseConfig.ENABLE_STREETS_PILOT
		if roadPilot then
			if gx ~= roadPointerX or gz ~= roadPointerZ then
				roadPointerX, roadPointerZ = gx, gz
				hoverX, hoverZ = gx, gz
				refreshPreview()
			end
			return
		end
		if gx ~= hoverX or gz ~= hoverZ or (dragging and not zoneTypeFromTool(currentTool)) or multiSegmentMode then
			hoverX = gx
			hoverZ = gz
			refreshPreview()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if
			processed
			or isTyping()
			or not placementEnabled
			or Keybinds.isCapturing()
			or input.UserInputType ~= Enum.UserInputType.Keyboard
		then
			return
		end
		if Keybinds.matches("commit", input.KeyCode) then
			if multiSegmentMode and #roadWaypoints >= 2 and not busy then
				busy = true
				local pts = table.clone(roadWaypoints)
				local first, last = pts[1], pts[#pts]
				task.spawn(function()
					local ok, result = pcall(function()
						return remotes.PlaceRoad:InvokeServer(first.x, first.z, last.x, last.z, selectedRoadType, pts)
					end)
					busy = false
					multiSegmentMode = false
					table.clear(roadWaypoints)
					clearPreview()
					if ok and result then
						if result.ok then
							Feedback.success()
						else
							Feedback.fail()
						end
						if onNotify then
							onNotify(result.message or "", if result.ok then "success" else "error")
						end
					end
				end)
			end
		elseif Keybinds.matches("cancel", input.KeyCode) then
			if multiSegmentMode then
				multiSegmentMode = false
				table.clear(roadWaypoints)
				clearPreview()
				if onNotify then
					onNotify("Road draft cancelled", "info")
				end
			end
		elseif
			currentTool == "OfficeTower2x2"
			and (Keybinds.matches("rotateLeft", input.KeyCode) or Keybinds.matches("rotateRight", input.KeyCode))
		then
			officeTowerRotation = (
				officeTowerRotation + if Keybinds.matches("rotateRight", input.KeyCode) then 90 else 270
			) % 360
			refreshPreview()
		elseif
			RAIL_TOOLS[currentTool]
			and (
				Keybinds.matches("rotateLeft", input.KeyCode)
				or Keybinds.matches("rotateRight", input.KeyCode)
				or input.KeyCode == Enum.KeyCode.R
			)
		then
			manualRailRotate = true
			local rotStep = if Keybinds.matches("rotateLeft", input.KeyCode) then 270 else 90
			railHeading = (railHeading + rotStep) % 360
			refreshPreview()
		elseif
			RAIL_TOOLS[currentTool]
			and RAIL_TOOLS[currentTool].action == "Segment"
			and (
				input.KeyCode == Enum.KeyCode.E
				or input.KeyCode == Enum.KeyCode.PageUp
				or input.KeyCode == Enum.KeyCode.Q
				or input.KeyCode == Enum.KeyCode.PageDown
			)
		then
			local delta = if input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.PageUp then 1 else -1
			railElevation = math.clamp(railElevation + delta, 0, 2)
			refreshPreview()
		elseif Keybinds.matches("rotateLeft", input.KeyCode) or Keybinds.matches("rotateRight", input.KeyCode) then
			local order = RoadCatalog.ORDER
			local idx = 1
			for i, id in order do
				if id == selectedRoadType then
					idx = i
					break
				end
			end
			if Keybinds.matches("rotateRight", input.KeyCode) then
				idx = idx % #order + 1
			else
				idx = if idx <= 1 then #order else idx - 1
			end
			PlacementController.setRoadType(order[idx])
		elseif Keybinds.matches("brushUp", input.KeyCode) then
			terrainBrushRadius = math.min(RoadCatalog.TERRAIN_MAX_BRUSH, terrainBrushRadius + 1)
			refreshPreview()
		elseif Keybinds.matches("brushDown", input.KeyCode) then
			terrainBrushRadius = math.max(0, terrainBrushRadius - 1)
			refreshPreview()
		end
	end)

	debugLog("[PlacementController] Ready (Phase 8 roads / terrain / traffic)")
end

function PlacementController.setRoadType(id: string)
	if not RoadCatalog.TYPES[id] then
		return
	end
	selectedRoadType = id
	pcall(function()
		remotes.SetRoadType:InvokeServer(id)
	end)
	if onNotify then
		onNotify("Road type: " .. RoadCatalog.get(id).displayName, "info")
	end
	if currentTool == "Road" and onToolChanged then
		onToolChanged(currentTool)
	end
	refreshPreview()
end

function PlacementController.getRoadType(): string
	return selectedRoadType
end

function PlacementController.syncTrainSpawnChoice(trainType: string, carCount: number, modelId: string?)
	local nextKind = string.format("%s:%d", trainType, carCount)
	if RAIL_TOOLS.RailSpawnTrain.kind == nextKind and spawnModelId == modelId then
		return
	end
	spawnModelId = modelId
	RAIL_TOOLS.RailSpawnTrain.kind = nextKind
	if currentTool == "RailSpawnTrain" then
		clearPreview()
		refreshPreview()
	end
end

function PlacementController.selectTrainSpawn(trainType: string, carCount: number, modelId: string?)
	PlacementController.syncTrainSpawnChoice(trainType, carCount, modelId)
	PlacementController.setTool("RailSpawnTrain")
end

function PlacementController.setTool(tool: Types.ToolId)
	if touchDraft or touchDrag then
		PlacementController.cancelTouchDraft()
	end
	currentTool = tool
	roadPointerX, roadPointerZ = nil, nil
	manualRailRotate = false
	railElevation = 0
	dragging = false
	if tool ~= "Road" then
		multiSegmentMode = false
		table.clear(roadWaypoints)
	end
	if not RAIL_TOOLS[tool] then
		destroyRailGhostPool()
	end
	clearPreview()
	if RAIL_TOOLS[tool] then
		refreshPreview()
	else
		emitRailPreviewState()
	end
	if tool ~= "None" then
		clearSelectionHighlight()
	end
	pcall(function()
		remotes.SetTool:FireServer(tool)
	end)
	if onToolChanged then
		onToolChanged(tool)
	end
	mouse.Icon = if tool == "None" then "" else "rbxasset://textures/CursorFarCursor.png"
end

function PlacementController.commitBusRoute(name: string?, busCount: number?): Types.ActionResult?
	if #routeDraftStops < 2 then
		if onNotify then
			onNotify("Select at least 2 bus stops first", "error")
		end
		return nil
	end
	local result: Types.ActionResult? = nil
	local ok, res = pcall(function()
		return remotes.CreateBusRoute:InvokeServer(table.clone(routeDraftStops), name, busCount)
	end)
	if ok then
		result = res
		if res and res.ok then
			table.clear(routeDraftStops)
			if onRouteDraft then
				onRouteDraft(routeDraftStops)
			end
		end
	end
	return result
end

function PlacementController.getHoverCell(): (number, number)
	return hoverX, hoverZ
end

function PlacementController.getTool(): Types.ToolId
	return currentTool
end

function PlacementController.clearSelection()
	clearSelectionHighlight()
	selectedCell = nil
end

function PlacementController.onToolChanged(callback: (Types.ToolId) -> ())
	onToolChanged = callback
end

function PlacementController.onNotify(callback: (string, string?) -> ())
	onNotify = callback
end

function PlacementController.onSelection(callback: (Types.SelectionInfo) -> ())
	onSelection = callback
end

function PlacementController.onCostPreview(callback: (string?) -> ())
	onCostPreview = callback
end

function PlacementController.getRailPreviewState(): RailPreviewState
	local spec = RAIL_TOOLS[currentTool]
	if not spec then
		return {
			active = false,
			tool = currentTool,
			label = "",
			action = "",
			heading = 0,
			elevation = 0,
			snapped = false,
			isCrossing = false,
			isRamp = false,
			valid = true,
			touchDraft = false,
		}
	end
	return {
		active = true,
		tool = currentTool,
		label = spec.label,
		action = spec.action,
		heading = lastEffectiveRailHeading,
		elevation = if spec.action == "Segment" then railElevation else 0,
		snapped = lastRailSnapped,
		isCrossing = lastRailIsCrossing,
		isRamp = lastRailIsRamp,
		valid = lastRailValid,
		touchDraft = touchDraft,
	}
end

function PlacementController.onRailPreviewChanged(callback: (RailPreviewState) -> ())
	onRailPreviewChangedCb = callback
end

function PlacementController.rotateRail(deltaDeg: number)
	if not RAIL_TOOLS[currentTool] then
		return
	end
	manualRailRotate = true
	railHeading = (lastEffectiveRailHeading + deltaDeg) % 360
	refreshPreview()
end

function PlacementController.stepRailElevation(delta: number)
	local spec = RAIL_TOOLS[currentTool]
	if not spec or spec.action ~= "Segment" then
		return
	end
	railElevation = math.clamp(railElevation + delta, 0, 2)
	refreshPreview()
end

function PlacementController.confirmRailTouch()
	if RAIL_TOOLS[currentTool] and touchDraft then
		finishDrag()
		emitRailPreviewState()
	end
end

function PlacementController.cancelRailTouch()
	if RAIL_TOOLS[currentTool] then
		PlacementController.cancelTouchDraft()
		refreshPreview()
	end
end

return PlacementController
