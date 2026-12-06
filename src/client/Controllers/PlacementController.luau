--!strict
--[[
	Construction placement: road drag, zone rectangle, bulldoze, inspect.
	- Cost preview on drag
	- UI clicks do not place in world
	- Preview parts never block raycasts
	- Selection highlight for Hand tool
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Keybinds = require(script.Parent.Keybinds)
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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
local previewFolder: Folder
local busy = false
local costLabel: BillboardGui? = nil
local selectionBox: SelectionBox? = nil
local selectionAdornee: BasePart? = nil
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
	selectionAdornee = nil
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

local function makePreviewPart(x: number, z: number, color: Color3, height: number?): Part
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
	part.Size = Vector3.new(Config.GRID_SIZE * 0.88, height or 0.45, Config.GRID_SIZE * 0.88)
	part.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 0.4)
	part.Parent = previewFolder
	return part
end

function PlacementController.setPlacementEffects(enabled: boolean)
	placementEffects = enabled
end

local function showPlacementEffect(x: number, z: number)
	if not placementEffects or not GridUtil.inBounds(x, z) then
		return
	end
	local marker = makePreviewPart(x, z, Theme.Colors.previewValid, 0.12)
	marker.Name = "BuildConfirmed"
	marker.Parent = Workspace
	local tween = TweenService:Create(marker, Theme.getTween("slow"), { Transparency = 1 })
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
	for _, folderName in { Config.FOLDER_BUILDINGS, Config.FOLDER_ZONES, Config.FOLDER_ROADS } do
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
	if not adornee then
		-- Temporary highlight plate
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
		adornee = plate
	end
	selectionAdornee = adornee
	local box = Instance.new("SelectionBox")
	box.Adornee = adornee
	box.Color3 = if rejected then Theme.Colors.previewInvalid else Theme.Colors.selection
	box.LineThickness = 0.06
	box.SurfaceTransparency = 0.85
	box.Parent = adornee
	selectionBox = box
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

local function updateRoadPreview()
	clearPreview()
	ensurePreviewFolder()
	local def = RoadCatalog.get(selectedRoadType)
	if multiSegmentMode and #roadWaypoints > 0 then
		local pts = table.clone(roadWaypoints)
		table.insert(pts, { x = hoverX, z = hoverZ })
		local path = if #pts >= 2 then cellsFromLocalWaypoints(pts) else { { x = hoverX, z = hoverZ } }
		local valid = #path <= Config.MAX_ROAD_LENGTH_CELLS and #path > 0
		local color = if valid then Theme.Colors.previewValid else Theme.Colors.previewInvalid
		for i, cell in path do
			if GridUtil.inBounds(cell.x, cell.z) then
				local p = makePreviewPart(cell.x, cell.z, color)
				p.Size = Vector3.new(
					Config.GRID_SIZE * 0.88 * def.widthScale,
					0.45,
					Config.GRID_SIZE * 0.88 * def.widthScale
				)
			end
		end
		for _, wp in roadWaypoints do
			makePreviewPart(wp.x, wp.z, Theme.Colors.selection, 0.7)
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
		makePreviewPart(hoverX, hoverZ, def.color)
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
			local p = makePreviewPart(cell.x, cell.z, color)
			p.Size =
				Vector3.new(Config.GRID_SIZE * 0.88 * def.widthScale, 0.45, Config.GRID_SIZE * 0.88 * def.widthScale)
			if i == 1 or i == #path then
				p.Color = Theme.Colors.selection
				p.Transparency = 0.25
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

local function updateZonePreview(zoneType: Types.ZoneType)
	clearPreview()
	ensurePreviewFolder()
	local color = Config.ZONE_COLORS[zoneType]
	if not dragging then
		local okCell = PlacementRules.canPreviewZone(hoverX, hoverZ)
		makePreviewPart(hoverX, hoverZ, if okCell then color else Theme.Colors.previewInvalid)
		return
	end
	local cells = GridUtil.rectCells(dragStartX, dragStartZ, hoverX, hoverZ)
	local tooBig = PlacementRules.zoneRectTooLarge(#cells)
	local validCount = 0
	for _, cell in cells do
		if GridUtil.inBounds(cell.x, cell.z) then
			local okCell = not tooBig and PlacementRules.canPreviewZone(cell.x, cell.z)
			if okCell then
				validCount += 1
			end
			makePreviewPart(cell.x, cell.z, if okCell then color else Theme.Colors.previewInvalid, 0.3)
		end
	end
	local valid = not tooBig and validCount > 0
	local cost = validCount * Config.ZONE_COST_PER_CELL
	local midX = math.floor((dragStartX + hoverX) / 2)
	local midZ = math.floor((dragStartZ + hoverZ) / 2)
	local msg = if tooBig
		then "Area too large"
		else string.format("%s · %d/%d lots", FormatUtil.money(cost), validCount, #cells)
	showCostBillboard(midX, midZ, msg, valid)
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
			local exitZ = if kind == "Terminal" then -8 else -30
			chevron.CFrame = primary.CFrame * CFrame.new(trackX, markerY + 0.6, exitZ - 4)

			local function addAlignMarker(name: string, zPos: number)
				local marker = Instance.new("Part")
				marker.Name = name
				marker.Size = Vector3.new(5.6, 0.35, 3.2)
				marker.Material = Enum.Material.Neon
				marker.Color = Theme.Colors.previewValid
				marker.CFrame = primary.CFrame * CFrame.new(trackX, markerY, zPos)
				marker.Parent = model
			end
			addAlignMarker("EntryMarker", if kind == "Terminal" then 52 else 30)
			if kind ~= "Terminal" then
				addAlignMarker("ExitMarker", -30)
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
		showCostBillboard(hoverX, hoverZ, "Click a road to upgrade it", true)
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
		updateZonePreview("Residential")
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
			if railSpec.action == "SpawnTrain" then
				clearPreview()
				ensurePreviewFolder()
				makePreviewPart(hoverX, hoverZ, Theme.Colors.accent, 0.9)
				lastRailSnapped = false
				lastRailIsCrossing = false
				lastRailIsRamp = false
				lastRailValid = true
				showCostBillboard(hoverX, hoverZ, "Spawn Train · Click station or track", true)
				emitRailPreviewState()
				return
			end
			local existingSegments = clientCollectRailSegments()
			local existingStations = clientCollectRailStations()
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
				local firstReason: string? = nil
				local ghostTier = if #chain > 48 then "Far" else "Low"
				for _, seg in chain do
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
					if clientHasRoadAt(c.x, c.z) or clientHasRailAt(c.x, c.z) then
						blocked = true
						roadErr = "Blocked by road or rail"
						break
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
			makePreviewPart(hoverX, hoverZ, civicDef.color, 0.85)
			showCostBillboard(hoverX, hoverZ, FormatUtil.money(civicDef.cost) .. " · " .. civicDef.displayName, true)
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
		if currentTool == "PlantTree" then
			clearPreview()
			ensurePreviewFolder()
			makePreviewPart(hoverX, hoverZ, Theme.Colors.toolTree, 0.7)
			showCostBillboard(hoverX, hoverZ, "$75 · Tree", true)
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
			local color = if currentTool == "DistrictErase" then Theme.Colors.previewInvalid else Theme.Colors.accent
			for x = minX, maxX do
				for z = minZ, maxZ do
					makePreviewPart(x, z, color, 0.55)
				end
			end
		end
	end
end

local function zoneTypeFromTool(tool: Types.ToolId): Types.ZoneType?
	if tool == "ZoneResidential" then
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
			if currentTool == "Road" then
				return remotes.PlaceRoad:InvokeServer(dragStartX, dragStartZ, hoverX, hoverZ, selectedRoadType, nil)
			end
			local zt = zoneTypeFromTool(currentTool)
			if zt then
				local minX = math.min(dragStartX, hoverX)
				local maxX = math.max(dragStartX, hoverX)
				local minZ = math.min(dragStartZ, hoverZ)
				local maxZ = math.max(dragStartZ, hoverZ)
				return remotes.PlaceZone:InvokeServer(minX, minZ, maxX, maxZ, zt)
			end
			local ck = conduitKindFromTool(currentTool)
			if ck then
				return remotes.PlaceUtilityLine:InvokeServer(ck, dragStartX, dragStartZ, hoverX, hoverZ)
			end
			if currentTool == "DistrictPaint" or currentTool == "DistrictErase" then
				local cells = {}
				local minX = math.min(dragStartX, hoverX)
				local maxX = math.max(dragStartX, hoverX)
				local minZ = math.min(dragStartZ, hoverZ)
				local maxZ = math.max(dragStartZ, hoverZ)
				for x = minX, maxX do
					for z = minZ, maxZ do
						table.insert(cells, { x = x, z = z })
					end
				end
				return remotes.PaintDistrict:InvokeServer(cells, currentTool == "DistrictErase")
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
		dragging = false
	end
end

local function inspectCell(x: number, z: number)
	selectedCell = { x = x, z = z }
	highlightCell(x, z)
	Feedback.select()
	task.spawn(function()
		local ok, info = pcall(function()
			return remotes.QuerySelection:InvokeServer(x, z)
		end)
		if ok and info and onSelection then
			onSelection(info)
		end
	end)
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
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceRail:InvokeServer(
						railSpec.action,
						gx,
						gz,
						lastEffectiveRailHeading,
						railSpec.kind,
						if railSpec.action == "Segment" then railElevation else 0,
						if railSpec.action == "SpawnTrain" and hit then hit.X else nil,
						if railSpec.action == "SpawnTrain" and hit then hit.Z else nil,
						if railSpec.action == "SpawnTrain" then spawnModelId else nil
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

		if currentTool == "PlantTree" then
			dragging = false
			busy = true
			task.spawn(function()
				local ok, result = pcall(function()
					return remotes.PlaceTree:InvokeServer(gx, gz)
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
					return remotes.UpgradeRoad:InvokeServer(gx, gz, selectedRoadType)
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
		if gx ~= hoverX or gz ~= hoverZ or dragging or multiSegmentMode then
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

	print("[PlacementController] Ready (Phase 8 roads / terrain / traffic)")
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
