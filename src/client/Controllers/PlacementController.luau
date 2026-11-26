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
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local PlacementRules = require(ReplicatedStorage.Shared.PlacementRules)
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
local roadWaypoints: { { x: number, z: number } } = {}
local multiSegmentMode = false
local terrainBrushRadius = RoadCatalog.TERRAIN_DEFAULT_BRUSH

local onToolChanged: ((Types.ToolId) -> ())? = nil
local onNotify: ((string, string?) -> ())? = nil
local onSelection: ((Types.SelectionInfo) -> ())? = nil
local onCostPreview: ((string?) -> ())? = nil

local function isTyping(): boolean
	return UserInputService:GetFocusedTextBox() ~= nil
end

local function isPointerOverGui(): boolean
	local pos = UserInputService:GetMouseLocation()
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

local function clearPreview()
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

local function highlightCell(x: number, z: number)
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
		plate.Color = Theme.Colors.selection
		plate.Transparency = 0.55
		plate.Size = Vector3.new(Config.GRID_SIZE * 0.95, 0.2, Config.GRID_SIZE * 0.95)
		plate.Position = GridUtil.gridToWorld(x, z, Config.MAP_HEIGHT + 0.5)
		plate.Parent = previewFolder
		adornee = plate
	end
	selectionAdornee = adornee
	local box = Instance.new("SelectionBox")
	box.Adornee = adornee
	box.Color3 = Theme.Colors.selection
	box.LineThickness = 0.06
	box.SurfaceTransparency = 0.85
	box.Parent = adornee
	selectionBox = box
end

local function raycastMouse(): (number?, number?)
	local camera = Workspace.CurrentCamera
	local location = UserInputService:GetMouseLocation()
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

	local result = Workspace:Raycast(ray.Origin, ray.Direction * 2000, params)
	if not result then
		if math.abs(ray.Direction.Y) < 1e-4 then
			return nil, nil
		end
		local t = (Config.MAP_HEIGHT - ray.Origin.Y) / ray.Direction.Y
		if t > 0 then
			local hit = ray.Origin + ray.Direction * t
			local gx, gz = GridUtil.clampWorldToGrid(hit)
			return gx, gz
		end
		return nil, nil
	end
	local gx, gz = GridUtil.clampWorldToGrid(result.Position)
	return gx, gz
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
		showCostBillboard(hoverX, hoverZ, "Click road to upgrade (cycle type with [ ])", true)
	elseif currentTool == "TrafficLight" or currentTool == "StopSign" then
		clearPreview()
		ensurePreviewFolder()
		local c = if currentTool == "TrafficLight" then Color3.fromRGB(40, 200, 60) else Color3.fromRGB(220, 60, 50)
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
		makePreviewPart(hoverX, hoverZ, Color3.fromRGB(50, 110, 200), 0.5)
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
			makePreviewPart(hoverX, hoverZ, Color3.fromRGB(50, 130, 60), 0.7)
			showCostBillboard(hoverX, hoverZ, "$75 · Tree", true)
			return
		end
		if currentTool == "RegionalGate" then
			clearPreview()
			ensurePreviewFolder()
			makePreviewPart(hoverX, hoverZ, Color3.fromRGB(80, 90, 110), 0.85)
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
	busy = true

	task.spawn(function()
		local okInvoke, result = pcall(function()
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
		else
			Feedback.fail()
		end
		if action and action.message and onNotify then
			onNotify(action.message, if action.ok then "success" else "error")
		end
	end)
end

function PlacementController.setPlacementEnabled(value: boolean)
	placementEnabled = value
	if not value then
		PlacementController.setTool("None")
		dragging = false
	end
end

function PlacementController.init(remoteMap: Remotes.RemoteMap)
	remotes = remoteMap
	ensurePreviewFolder()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or busy or isTyping() or not placementEnabled then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if isPointerOverGui() then
			return
		end

		local gx, gz = raycastMouse()
		if gx == nil or gz == nil then
			return
		end

		if currentTool == "None" then
			selectedCell = { x = gx, z = gz }
			highlightCell(gx, gz)
			Feedback.select()
			task.spawn(function()
				local ok, info = pcall(function()
					return remotes.QuerySelection:InvokeServer(gx, gz)
				end)
				if ok and info and onSelection then
					onSelection(info)
				end
			end)
			return
		end

		hoverX = gx
		hoverZ = gz
		dragStartX = gx
		dragStartZ = gz
		dragging = true

		local facilityKind = facilityKindFromTool(currentTool)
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
					else
						Feedback.fail()
					end
					if onNotify then
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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

		if currentTool == "Road" and UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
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
						onNotify(result.message or "", if result.ok then "success" else "error")
					end
				end
			end)
		end

		refreshPreview()
	end)

	UserInputService.InputEnded:Connect(function(input)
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
		if currentTool == "None" then
			return
		end
		ensurePreviewFolder()
		local gx, gz = raycastMouse()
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
		if processed or isTyping() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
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
		elseif input.KeyCode == Enum.KeyCode.Escape then
			if multiSegmentMode then
				multiSegmentMode = false
				table.clear(roadWaypoints)
				clearPreview()
				if onNotify then
					onNotify("Road draft cancelled", "info")
				end
			end
		elseif input.KeyCode == Enum.KeyCode.LeftBracket or input.KeyCode == Enum.KeyCode.RightBracket then
			local order = RoadCatalog.ORDER
			local idx = 1
			for i, id in order do
				if id == selectedRoadType then
					idx = i
					break
				end
			end
			if input.KeyCode == Enum.KeyCode.RightBracket then
				idx = idx % #order + 1
			else
				idx = if idx <= 1 then #order else idx - 1
			end
			PlacementController.setRoadType(order[idx])
		elseif input.KeyCode == Enum.KeyCode.Equals or input.KeyCode == Enum.KeyCode.Plus then
			terrainBrushRadius = math.min(RoadCatalog.TERRAIN_MAX_BRUSH, terrainBrushRadius + 1)
			refreshPreview()
		elseif input.KeyCode == Enum.KeyCode.Minus then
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
	refreshPreview()
end

function PlacementController.getRoadType(): string
	return selectedRoadType
end

function PlacementController.setTool(tool: Types.ToolId)
	currentTool = tool
	dragging = false
	if tool ~= "Road" then
		multiSegmentMode = false
		table.clear(roadWaypoints)
	end
	clearPreview()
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

return PlacementController
