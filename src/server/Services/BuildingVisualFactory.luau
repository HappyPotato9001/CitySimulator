--!strict
--[[
	Procedural architectural building models from Parts.
	Deterministic from styleSeed + position + level. No MeshPart imports required.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local BuildingDefs = require(ReplicatedStorage.Shared.BuildingDefs)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)
local LargeBuildingRules = require(ReplicatedStorage.Shared.LargeBuildingRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local FacadeStyle = require(ReplicatedStorage.Shared.FacadeStyle)

local BuildingVisualFactory = {}
local Architecture = require(script.Parent.Architecture)

local roofFinishes = {
	Color3.fromRGB(91, 55, 44),
	Color3.fromRGB(66, 78, 84),
	Color3.fromRGB(54, 72, 64),
	Color3.fromRGB(97, 83, 65),
	Color3.fromRGB(68, 65, 72),
	Color3.fromRGB(78, 88, 101),
}
local canopyFinishes = {
	Color3.fromRGB(132, 61, 48),
	Color3.fromRGB(44, 84, 104),
	Color3.fromRGB(54, 95, 76),
	Color3.fromRGB(151, 111, 59),
	Color3.fromRGB(103, 70, 85),
	Color3.fromRGB(65, 78, 97),
}

local function darkenLocal(c: Color3, amount: number): Color3
	return Color3.new(
		math.clamp(c.R * (1 - amount), 0, 1),
		math.clamp(c.G * (1 - amount), 0, 1),
		math.clamp(c.B * (1 - amount), 0, 1)
	)
end

local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	opts: { collide: boolean?, query: boolean?, transparency: number?, castShadow: boolean? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = if opts and opts.collide ~= nil then opts.collide else false
	p.CanQuery = if opts and opts.query ~= nil then opts.query else false
	p.CastShadow = if opts and opts.castShadow ~= nil then opts.castShadow else true
	p.Material = material
	p.Color = color
	p.Transparency = if opts and opts.transparency then opts.transparency else 0
	p.Size = size
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function statusLabel(status: Types.BuildingStatus): string
	if status == "NoRoad" then
		return "R"
	elseif status == "NoPower" then
		return "P"
	elseif status == "NoWater" then
		return "W"
	elseif status == "NoSewage" then
		return "S"
	elseif status == "NoDemand" then
		return "D"
	elseif status == "Abandoned" then
		return "A"
	elseif status == "Vacant" then
		return "V"
	end
	return ""
end

function BuildingVisualFactory.attachStatusIndicator(model: Model, status: Types.BuildingStatus)
	local old = model:FindFirstChild("StatusBillboard")
	if old and old:GetAttribute("Status") == status then
		return
	end
	if old then
		old:Destroy()
	end
	if status == "Ok" or statusLabel(status) == "" then
		return
	end
	local adornee = model.PrimaryPart
	if not adornee then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "StatusBillboard"
	bb:SetAttribute("Status", status)
	bb.MaxDistance = 110
	bb.Size = Config.STATUS_INDICATOR_SIZE
	bb.StudsOffset = Vector3.new(0, adornee.Size.Y * 0.55 + 2, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = adornee
	bb.Parent = model

	local label = Instance.new("TextLabel")
	label.Name = "Icon"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Config.STATUS_COLORS[status] or Color3.new(1, 0, 0)
	label.BackgroundTransparency = 0.12
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.BorderSizePixel = 0
	label.Text = statusLabel(status)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = label
	label.Parent = bb
end

local function roadFacing(x: number, z: number): Vector3
	local GridService = require(script.Parent.GridService)
	local dirs = {
		{ dx = 0, dz = 1 },
		{ dx = 0, dz = -1 },
		{ dx = 1, dz = 0 },
		{ dx = -1, dz = 0 },
	}
	for _, d in dirs do
		if GridService.hasRoad(x + d.dx, z + d.dz) then
			return Vector3.new(d.dx, 0, d.dz)
		end
	end
	return Vector3.new(0, 0, 1)
end

local function buildOfficeTower(data: Types.BuildingData): Model
	local seed = data.styleSeed or (data.x * 73856093 + data.z * 19349663)
	data.styleSeed = seed
	local abandoned = data.status == "Abandoned"
	local baseColor = BuildingDefs.bodyColor(data.zoneType, seed, data.level, abandoned)
	local faceDir = if data.largeBuilding and data.largeBuilding.rotation == 90
		then Vector3.new(1, 0, 0)
		elseif data.largeBuilding and data.largeBuilding.rotation == 180 then Vector3.new(0, 0, 1)
		elseif data.largeBuilding and data.largeBuilding.rotation == 270 then Vector3.new(-1, 0, 0)
		else Vector3.new(0, 0, -1)
	local faceRight = Vector3.new(-faceDir.Z, 0, faceDir.X)
	local anchor = GridUtil.gridToWorld(data.x, data.z, Config.MAP_HEIGHT)
	local center = anchor + Vector3.new(Config.GRID_SIZE / 2, 0, Config.GRID_SIZE / 2)
	local yBase = Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET
	local okTerrain, TerrainService = pcall(function()
		return require(script.Parent.TerrainService)
	end)
	if okTerrain and TerrainService and TerrainService.getWorldY then
		yBase = TerrainService.getWorldY(data.x, data.z) + Config.BUILDING_Y_OFFSET
	end
	local model = Instance.new("Model")
	model.Name = "Bldg_OfficeTower_L5_" .. data.id
	model:SetAttribute("BuildingId", data.id)
	model:SetAttribute("BuildingTemplate", LargeBuildingRules.TEMPLATE_ID)
	model:SetAttribute("Rotation", data.largeBuilding and data.largeBuilding.rotation or 0)
	model:SetAttribute("ZoneType", data.zoneType)
	model:SetAttribute("Level", data.level)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Status", data.status)
	model:SetAttribute("DisplayName", "Office Tower")
	model:SetAttribute("StyleSeed", seed)
	local baseHeight = 0.35
	local podiumHeight = 3.2
	local towerHeight = 25
	local totalWidth = Config.GRID_SIZE * LargeBuildingRules.SIZE * 0.94
	local towerWidth = totalWidth * 0.72
	local basePosition = Vector3.new(center.X, yBase + baseHeight / 2, center.Z)
	part(
		model,
		"Foundation",
		Vector3.new(totalWidth, baseHeight, totalWidth),
		CFrame.new(basePosition),
		Color3.fromRGB(85, 90, 98),
		Enum.Material.Concrete,
		{ castShadow = false }
	)
	part(
		model,
		"Podium",
		Vector3.new(totalWidth * 0.94, podiumHeight, totalWidth * 0.94),
		CFrame.new(center.X, yBase + baseHeight + podiumHeight / 2, center.Z),
		baseColor:Lerp(Color3.fromRGB(30, 40, 54), 0.2),
		Enum.Material.Concrete,
		{ collide = true, query = false }
	)
	local shaftCenterY = yBase + baseHeight + podiumHeight + towerHeight / 2
	local shaftColor = if abandoned then Config.ABANDONED_COLOR else baseColor
	local shaft = part(
		model,
		"Body",
		Vector3.new(towerWidth, towerHeight, towerWidth),
		CFrame.new(center.X, shaftCenterY, center.Z),
		shaftColor,
		Enum.Material.SmoothPlastic,
		{ collide = true, query = true }
	)
	shaft:SetAttribute("BuildingId", data.id)
	shaft:SetAttribute("ArchitecturalColor", shaftColor)
	shaft:SetAttribute("GridX", data.x)
	shaft:SetAttribute("GridZ", data.z)
	part(
		model,
		"Crown",
		Vector3.new(towerWidth * 1.12, 1.2, towerWidth * 1.12),
		CFrame.new(center.X, yBase + baseHeight + podiumHeight + towerHeight + 0.6, center.Z),
		Color3.fromRGB(105, 170, 205),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	for _, bandY in { yBase + baseHeight + podiumHeight, yBase + baseHeight + podiumHeight + towerHeight * 0.5 } do
		part(
			model,
			"FloorBand",
			Vector3.new(towerWidth * 1.03, 0.18, towerWidth * 1.03),
			CFrame.new(center.X, bandY, center.Z),
			Color3.fromRGB(175, 190, 200),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	if not abandoned then
		local faces = {
			{ n = faceDir, u = faceRight },
			{ n = -faceDir, u = faceRight },
			{ n = faceRight, u = faceDir },
			{ n = -faceRight, u = faceDir },
		}
		for _, face in faces do
			for row = 1, 3 do
				for column = 1, 1 do
					local y = yBase + baseHeight + podiumHeight + (row * towerHeight / 4)
					local sideOffset = if column == 1 then 0 else towerWidth * 0.19
					local window = part(
						model,
						"Window",
						if math.abs(face.n.Z) > 0.5
							then Vector3.new(towerWidth * 0.32, 2.4, 0.1)
							else Vector3.new(0.1, 2.4, towerWidth * 0.32),
						CFrame.new(
							center
								+ face.n * (towerWidth / 2 + 0.06)
								+ face.u * sideOffset
								+ Vector3.new(0, y - center.Y, 0)
						),
						Color3.fromRGB(125, 195, 225),
						Enum.Material.Glass,
						{ transparency = 0.3, castShadow = false }
					)
					window:SetAttribute("WindowGlow", true)
					window:AddTag("CityWindowGlow")
				end
			end
		end
	end
	local doorPosition = center + faceDir * (totalWidth / 2 + 0.08) + Vector3.new(0, yBase + 3.8 - center.Y, 0)
	part(
		model,
		"EntryFrame",
		Vector3.new(6.0, 8.1, 0.35),
		CFrame.lookAlong(doorPosition - faceDir * 0.04, faceDir),
		Color3.fromRGB(175, 195, 205),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	local towerDoor = part(
		model,
		"Entrance",
		Vector3.new(5.2, 7.6, 0.2),
		CFrame.lookAlong(doorPosition, faceDir),
		Color3.fromRGB(35, 55, 72),
		Enum.Material.SmoothPlastic,
		{ castShadow = false }
	)
	if ReleaseConfig.ENABLE_TOWER_INTERIORS then
		local attachment = Instance.new("Attachment")
		attachment.Name = "InteriorDoor"
		attachment.Position = Vector3.new(0, 0, -0.22)
		attachment.Parent = towerDoor
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "EnterInteriorPrompt"
		prompt.ActionText = "Enter lobby"
		prompt.ObjectText = "Office tower"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
		prompt.RequiresLineOfSight = true
		prompt.ClickablePrompt = true
		prompt:SetAttribute("BuildingId", data.id)
		prompt.Parent = attachment
	end
	part(
		model,
		"OfficeSign",
		Vector3.new(2.2, 0.55, 0.12),
		CFrame.lookAlong(
			center + faceDir * (totalWidth / 2 + 0.07) + Vector3.new(0, yBase + 2.65 - center.Y, 0),
			faceDir
		),
		Color3.fromRGB(25, 90, 135),
		Enum.Material.SmoothPlastic,
		{ castShadow = false }
	)
	for _, finSide in { -1, 1 } do
		part(
			model,
			"CrownFin",
			Vector3.new(0.2, 2, 0.2),
			CFrame.new(
				center
					+ faceRight * (finSide * towerWidth * 0.38)
					+ Vector3.new(0, yBase + baseHeight + podiumHeight + towerHeight + 0.2, 0)
			),
			Color3.fromRGB(190, 205, 215),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	model.PrimaryPart = shaft
	model:SetAttribute("ArchTheme", "Modern")
	model:SetAttribute("LandValue", data.landValue)
	model:SetAttribute("Stage", BuildingDefs.stageLabel(data.level, data.status, data.upgradeProgress))
	local partCount = 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			partCount += 1
		end
	end
	assert(partCount <= LargeBuildingRules.EXTERIOR_PART_BUDGET, "Office tower exceeded its exterior part budget")
	model:SetAttribute("PartCount", partCount)
	BuildingVisualFactory.attachStatusIndicator(model, data.status)
	return model
end

function BuildingVisualFactory.build(data: Types.BuildingData, lodQuality: number?): Model
	if data.largeBuilding then
		return buildOfficeTower(data)
	end
	local levelInfo = Config.BUILDING_LEVELS[data.level]
	assert(levelInfo, "Invalid building level")

	local seed = data.styleSeed or (data.x * 73856093 + data.z * 19349663 + data.level * 83492791)
	data.styleSeed = seed
	local variant = BuildingDefs.variantIndex(seed)
	local family = BuildingDefs.FAMILIES[data.zoneType]
	local abandoned = data.status == "Abandoned"
	local color = BuildingDefs.bodyColor(data.zoneType, seed, data.level, abandoned)

	-- District architectural theme (Phase 10)
	local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
	local themeId = VisualConfig.DEFAULT_ARCH_THEME
	local okDist, DistrictService = pcall(function()
		return require(script.Parent.DistrictService)
	end)
	if okDist and DistrictService and DistrictService.getArchThemeAt then
		themeId = DistrictService.getArchThemeAt(data.x, data.z)
	end
	local variantSpec =
		FacadeStyle.describe(ReleaseConfig.ENABLE_FACADE_STYLES, seed, data.zoneType, data.level, themeId, lodQuality)
	local finish: number? = if variantSpec then variantSpec.bucket else nil
	local ornamental = if variantSpec then variantSpec.includeOrnamentalDetails else true
	local theme = VisualConfig.ARCH_THEMES[themeId] or VisualConfig.ARCH_THEMES.Traditional
	color = Color3.new(
		math.clamp(0.5 + (color.R - 0.5) * theme.saturation, 0, 1),
		math.clamp(0.5 + (color.G - 0.5) * theme.saturation, 0, 1),
		math.clamp(0.5 + (color.B - 0.5) * theme.saturation, 0, 1)
	)

	local faceDir = roadFacing(data.x, data.z)
	local faceRight = Vector3.new(-faceDir.Z, 0, faceDir.X)

	local model = Instance.new("Model")
	model.Name = string.format("Bldg_%s_L%d_%s", data.zoneType, data.level, data.id)
	model:SetAttribute("ArchTheme", themeId)

	local scaleJitter = 1 + ((variant % 5) - 2) * 0.025
	local footprint = Config.GRID_SIZE * levelInfo.sizeScale * scaleJitter
	-- Density-aware massing: suburbs stay low; downtown themes + high levels stretch
	local heightBoost = if data.level >= 4 then (variant % 3) * 2.2 else (variant % 3) * 0.8
	if themeId == "Downtown" or themeId == "Modern" then
		heightBoost += data.level * 0.85
	elseif themeId == "Suburban" then
		heightBoost *= 0.55
	end
	local height = (levelInfo.height + heightBoost) * theme.heightScale
	-- Tower setback (visual upper volume) for L4+
	local setback = if data.level >= 4 then 0.88 else 1
	local floors = math.max(1, math.floor(height / 3.2))
	local yBase = Config.MAP_HEIGHT + Config.BUILDING_Y_OFFSET
	-- Terrain-aware base when available
	local okT, TerrainService = pcall(function()
		return require(script.Parent.TerrainService)
	end)
	if okT and TerrainService and TerrainService.getWorldY then
		yBase = TerrainService.getWorldY(data.x, data.z) + Config.BUILDING_Y_OFFSET
	end
	local center = GridUtil.gridToWorld(data.x, data.z, yBase + height / 2)

	-- Foundation / sidewalk pad
	local foundationH = 0.35
	part(
		model,
		"Foundation",
		Vector3.new(footprint * 1.08, foundationH, footprint * 1.08),
		CFrame.new(center.X, yBase + foundationH / 2, center.Z),
		if family then family.foundationColor else Color3.fromRGB(90, 90, 95),
		Enum.Material.Concrete,
		{ collide = true, query = false, castShadow = false }
	)

	-- Landscaping pad (lot greenery) for residential/suburban
	if data.zoneType == "Residential" and not abandoned and (themeId == "Suburban" or data.level <= 2) then
		part(
			model,
			"Yard",
			Vector3.new(footprint * 1.15, 0.08, footprint * 1.15),
			CFrame.new(center.X, yBase + 0.04, center.Z),
			Color3.fromRGB(70, 110, 65),
			Enum.Material.Grass,
			{ collide = false, castShadow = false }
		)
	end

	-- Main body
	local bodyMat = if abandoned
		then Enum.Material.Concrete
		elseif theme.preferBrick and data.zoneType == "Residential" then Enum.Material.Brick
		elseif not theme.preferBrick and data.zoneType ~= "Industrial" then Enum.Material.SmoothPlastic
		elseif family then family.bodyMaterial
		else Enum.Material.Brick
	local bodyH = if data.level >= 4 then height * 0.62 else height
	local body = part(
		model,
		"Body",
		Vector3.new(footprint, bodyH, footprint),
		CFrame.new(center.X, yBase + foundationH + bodyH / 2, center.Z),
		color,
		bodyMat,
		{ collide = true, query = true }
	)
	-- Upper tower setback volume
	if data.level >= 4 and not abandoned then
		local topH = height - bodyH
		part(
			model,
			"TowerTop",
			Vector3.new(footprint * setback, topH, footprint * setback),
			CFrame.new(center.X, yBase + foundationH + bodyH + topH / 2, center.Z),
			color:Lerp(Color3.new(1, 1, 1), 0.08),
			bodyMat,
			{ collide = true, query = false }
		)
	end
	body:SetAttribute("BuildingId", data.id)
	body:SetAttribute("ArchitecturalColor", color)
	body:SetAttribute("GridX", data.x)
	body:SetAttribute("GridZ", data.z)
	local doorW = math.clamp(footprint * 0.34, 4.2, 5.4)
	local doorH = math.min(7.2, height * 0.58)

	-- Floor ledge bands (visual floors)
	if not abandoned and floors >= 2 and ornamental then
		local ledgeColor = color:Lerp(Color3.new(0, 0, 0), 0.25)
		for f = 1, floors - 1 do
			local y = yBase + foundationH + (height / floors) * f
			part(
				model,
				"FloorBand_" .. f,
				Vector3.new(footprint * 1.02, 0.12, footprint * 1.02),
				CFrame.new(center.X, y, center.Z),
				ledgeColor,
				Enum.Material.SmoothPlastic,
				{ castShadow = false }
			)
		end
	end

	-- Windows: strip panels on low buildings, grid panes on mid/high-rise
	if not abandoned then
		local winColor = if family then family.windowColor else Color3.fromRGB(180, 210, 230)
		if variantSpec and variantSpec.windowToneShift > 0 then
			winColor = winColor:Lerp(Color3.fromRGB(235, 245, 255), variantSpec.windowToneShift)
		end
		local rows = math.clamp(math.floor(floors * theme.windowDensity), 1, 8)
		local faceCount = if data.level <= 2 then 2 else 4
		local cols = if data.level >= 3 then math.clamp(math.floor(2 + theme.windowDensity), 2, 4) else 1
		if variantSpec then
			rows = math.min(rows, variantSpec.maxWindowRows)
			faceCount = math.min(faceCount, variantSpec.maxWindowFaces)
			cols = math.min(cols, variantSpec.maxWindowCols)
		end
		local faces = {
			{ n = faceDir, u = faceRight },
			{ n = -faceDir, u = faceRight },
			{ n = faceRight, u = faceDir },
			{ n = -faceRight, u = faceDir },
		}
		for face = 1, faceCount do
			local fdef = faces[face]
			local faceCenter = center + fdef.n * (footprint / 2 + 0.05)
			for row = 1, rows do
				local yOff = -height / 2 + 1.2 + (row - 0.5) * (height / (rows + 0.5))
				for col = 1, cols do
					local xSpan = footprint * 0.72
					local colOff = if cols == 1 then 0 else ((col - 0.5) / cols - 0.5) * xSpan
					local paneW = if cols == 1 then footprint * 0.78 else footprint * 0.18
					local doorTop = -height / 2 + foundationH + doorH
					if face == 1 and yOff - 0.325 < doorTop and math.abs(colOff) < (paneW + doorW) / 2 then
						if cols > 1 then
							continue
						end
						local side = if variant % 2 == 0 then 1 else -1
						colOff = footprint * 0.31 * side
						paneW = footprint * 0.28
					end
					local size = if math.abs(fdef.n.Z) > math.abs(fdef.n.X)
						then Vector3.new(paneW, 0.65, 0.1)
						else Vector3.new(0.1, 0.65, paneW)
					local win = part(
						model,
						string.format("Win_%d_%d_%d", face, row, col),
						size,
						CFrame.new(faceCenter + fdef.u * colOff + Vector3.new(0, yOff, 0)),
						winColor,
						Enum.Material.Glass,
						{ transparency = 0.32, castShadow = false }
					)
					win:SetAttribute("WindowGlow", true)
					win:AddTag("CityWindowGlow")
				end
			end
		end
	end

	-- Entrance faces nearest road (frame + door leaf)
	local doorColor = Color3.fromRGB(40, 40, 45)
	local doorPos = center + faceDir * (footprint / 2 + 0.08) + Vector3.new(0, -height / 2 + foundationH + doorH / 2, 0)
	local doorSize = if math.abs(faceDir.Z) > math.abs(faceDir.X)
		then Vector3.new(doorW, doorH, 0.15)
		else Vector3.new(0.15, doorH, doorW)
	local frameSize = if math.abs(faceDir.Z) > math.abs(faceDir.X)
		then Vector3.new(doorW + 0.45, doorH + 0.35, 0.16)
		else Vector3.new(0.16, doorH + 0.35, doorW + 0.45)
	local doorFrame = part(
		model,
		"DoorFrame",
		frameSize,
		CFrame.new(doorPos - faceDir * 0.04),
		if data.zoneType == "Residential" then Color3.fromRGB(182, 158, 124) else Color3.fromRGB(112, 127, 128),
		Enum.Material.Concrete,
		{ castShadow = false }
	)
	local entrance = part(
		model,
		"Entrance",
		doorSize,
		CFrame.new(doorPos),
		doorColor,
		Enum.Material.SmoothPlastic,
		{ castShadow = false }
	)
	if ReleaseConfig.ENABLE_PILOT_ENTRANCES and not abandoned then
		if data.zoneType == "Residential" and data.level <= 2 then
			doorFrame.Material = Enum.Material.WoodPlanks
			doorFrame.Color = Color3.fromRGB(153, 114, 79)
			entrance.Material = Enum.Material.Wood
		elseif data.zoneType == "Commercial" then
			doorFrame.Material = if data.level >= 4 then Enum.Material.Metal else Enum.Material.Wood
			doorFrame.Color = if data.level >= 4 then Color3.fromRGB(151, 162, 169) else color
			entrance.Material = Enum.Material.Glass
			entrance.Color = Color3.fromRGB(54, 78, 87)
		end
	end
	if
		data.zoneType == "Residential"
		or data.zoneType == "Commercial"
		or (ReleaseConfig.ENABLE_BUILDING_REMAKE and data.zoneType == "Industrial" and not abandoned)
	then
		local doorway = Instance.new("Attachment")
		doorway.Name = "InteriorDoor"
		doorway.CFrame = CFrame.lookAlong(faceDir * 0.2, faceDir)
		doorway.Parent = entrance
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "EnterInteriorPrompt"
		prompt.ActionText = "Enter"
		prompt.ObjectText = if data.zoneType == "Residential"
			then (if data.level >= 3 then "Apartments" else "Home")
			elseif data.zoneType == "Industrial" then "Factory office"
			else (if data.level >= 4 then "Office" else "Shop")
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
		prompt.RequiresLineOfSight = true
		prompt.ClickablePrompt = true
		prompt:SetAttribute("BuildingId", data.id)
		prompt.Parent = doorway
		part(
			model,
			"DoorLight",
			Vector3.new(doorW * 0.65, 0.12, 0.18),
			CFrame.lookAlong(doorPos + Vector3.new(0, doorH / 2 + 0.14, 0) + faceDir * 0.16, faceDir),
			Color3.fromRGB(242, 204, 150),
			Enum.Material.Neon,
			{ castShadow = false }
		)
	end
	-- Steps / stoop toward road
	part(
		model,
		"Stoop",
		Vector3.new(
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then doorW + 0.4 else 0.55,
			0.18,
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then 0.55 else doorW + 0.4
		),
		CFrame.new(center + faceDir * (footprint / 2 + 0.35) + Vector3.new(0, -height / 2 + foundationH / 2, 0)),
		Color3.fromRGB(120, 120, 125),
		Enum.Material.Concrete,
		{ castShadow = false }
	)

	-- Residential balconies (road-facing)
	if family and family.hasBalconies and ornamental and data.level >= 2 and not abandoned and variant % 2 == 0 then
		local balY = yBase + height * 0.45
		local balPos = center
			+ faceDir * (footprint / 2 + 0.35)
			+ Vector3.new(0, balY - center.Y, 0)
			+ faceRight * (footprint * 0.12)
		part(
			model,
			"Balcony",
			Vector3.new(
				if math.abs(faceDir.Z) > math.abs(faceDir.X) then footprint * 0.4 else 0.55,
				0.14,
				if math.abs(faceDir.Z) > math.abs(faceDir.X) then 0.55 else footprint * 0.4
			),
			CFrame.new(balPos),
			color:Lerp(Color3.new(1, 1, 1), 0.15),
			Enum.Material.Concrete,
			{ castShadow = false }
		)
		part(
			model,
			"BalconyRail",
			Vector3.new(
				if math.abs(faceDir.Z) > math.abs(faceDir.X) then footprint * 0.38 else 0.08,
				0.45,
				if math.abs(faceDir.Z) > math.abs(faceDir.X) then 0.08 else footprint * 0.38
			),
			CFrame.new(balPos + faceDir * 0.22 + Vector3.new(0, 0.25, 0)),
			Color3.fromRGB(200, 200, 205),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	-- Commercial awning + sign (road-facing)
	if family and family.hasAwnings and not abandoned then
		local awningPos = center + faceDir * (footprint / 2 + 0.35) + Vector3.new(0, -height / 2 + doorH + 0.3, 0)
		part(
			model,
			"Awning",
			Vector3.new(footprint * 0.7, 0.12, 0.7),
			CFrame.lookAlong(awningPos, faceDir),
			if finish then canopyFinishes[finish] else Color3.fromRGB(180, 60, 60),
			Enum.Material.Fabric,
			{ castShadow = false }
		)
	end
	if family and family.hasSignage and not abandoned then
		local signPos = center + faceDir * (footprint / 2 + 0.1) + Vector3.new(0, height * 0.05, 0)
		local sign = part(
			model,
			"Sign",
			if math.abs(faceDir.Z) > math.abs(faceDir.X)
				then Vector3.new(footprint * 0.5, 0.45, 0.08)
				else Vector3.new(0.08, 0.45, footprint * 0.5),
			CFrame.new(signPos),
			Color3.fromRGB(230, 210, 80),
			Enum.Material.Neon,
			{ transparency = 0.15, castShadow = false }
		)
		sign:SetAttribute("NightSign", true)
		sign:AddTag("CityNightSign")
	end

	-- Industrial loading bay + smokestack
	if family and family.hasLoadingBay and not abandoned then
		part(
			model,
			"LoadingBay",
			Vector3.new(footprint * 0.4, height * 0.35, 0.2),
			CFrame.new(center.X - footprint * 0.15, yBase + height * 0.2, center.Z + footprint / 2 + 0.12),
			Color3.fromRGB(50, 50, 55),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	if family and family.hasSmokestack and data.level >= 2 and not abandoned then
		local stackH = height * 0.55 + 2
		part(
			model,
			"Smokestack",
			Vector3.new(0.7, stackH, 0.7),
			CFrame.new(center.X + footprint * 0.28, yBase + height + stackH / 2 - 1, center.Z - footprint * 0.2),
			Color3.fromRGB(70, 70, 75),
			Enum.Material.Metal
		)
	end

	-- Roof — houses get real WedgePart gables; towers get parapet / crown
	local roofColor = if abandoned
		then Config.ABANDONED_COLOR
		elseif finish then roofFinishes[finish]
		else (if family then family.roofColor else darkenLocal(color, 0.3))
	local roofY = yBase + foundationH + height + 0.12
	local roofStyle = variant % 3
	local roofPeakY = roofY
	if data.zoneType == "Residential" and data.level <= 2 and not abandoned then
		local pitchH = 1.55 + (variant % 3) * 0.4
		local alongRoad = math.abs(faceDir.Z) > math.abs(faceDir.X)
		-- Ridge runs parallel to road face so gable faces the street
		local halfW = footprint * 1.08
		local halfD = footprint * 0.54
		for side = -1, 1, 2 do
			local wedge = Instance.new("WedgePart")
			wedge.Name = if side < 0 then "RoofA" else "RoofB"
			wedge.Anchored = true
			wedge.CanCollide = false
			wedge.CanQuery = false
			wedge.Material = Enum.Material.Slate
			wedge.Color = roofColor
			wedge.TopSurface = Enum.SurfaceType.Smooth
			wedge.BottomSurface = Enum.SurfaceType.Smooth
			if alongRoad then
				-- ridge along X
				wedge.Size = Vector3.new(halfW, pitchH, halfD)
				wedge.CFrame = CFrame.new(center.X, roofY + pitchH / 2, center.Z + side * halfD / 2)
					* CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
			else
				wedge.Size = Vector3.new(halfD, pitchH, halfW)
				wedge.CFrame = CFrame.new(center.X + side * halfD / 2, roofY + pitchH / 2, center.Z)
					* CFrame.Angles(0, if side > 0 then math.pi / 2 else -math.pi / 2, 0)
			end
			wedge.Parent = model
		end
		roofPeakY = roofY + pitchH
	elseif roofStyle == 0 then
		part(
			model,
			"Roof",
			Vector3.new(footprint * 1.06, 0.4, footprint * 1.06),
			CFrame.new(center.X, roofY + 0.15, center.Z),
			roofColor,
			Enum.Material.SmoothPlastic
		)
		-- Parapet rim
		part(
			model,
			"Parapet",
			Vector3.new(footprint * 1.08, 0.35, footprint * 1.08),
			CFrame.new(center.X, roofY + 0.4, center.Z),
			darkenLocal(roofColor, 0.15),
			Enum.Material.Concrete,
			{ transparency = 0.35, castShadow = false }
		)
		roofPeakY = roofY + 0.5
	elseif roofStyle == 1 then
		part(
			model,
			"Roof",
			Vector3.new(footprint * 0.55, 1.5, footprint * 0.55),
			CFrame.new(center.X, roofY + 0.7, center.Z),
			roofColor,
			Enum.Material.SmoothPlastic
		)
		if data.level >= 4 then
			part(
				model,
				"Crown",
				Vector3.new(footprint * 0.72, 0.32, footprint * 0.72),
				CFrame.new(center.X, roofY + 1.55, center.Z),
				color:Lerp(Color3.fromRGB(200, 210, 220), 0.4),
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		roofPeakY = roofY + 1.7
	else
		part(
			model,
			"Roof",
			Vector3.new(footprint * 1.1, 0.28, footprint * 1.1),
			CFrame.new(center.X, roofY + 0.1, center.Z),
			roofColor,
			Enum.Material.Metal
		)
		roofPeakY = roofY + 0.35
	end

	-- Chimney (residential)
	if family and family.hasChimney and ornamental and variant % 3 ~= 0 and not abandoned then
		part(
			model,
			"Chimney",
			Vector3.new(0.55, 1.6, 0.55),
			CFrame.new(center.X - footprint * 0.25, roofPeakY + 0.7, center.Z - footprint * 0.2),
			Color3.fromRGB(100, 80, 75),
			Enum.Material.Brick,
			{ castShadow = false }
		)
	end

	-- Rooftop AC gear
	if family and family.hasRooftopGear and ornamental and data.level >= 3 and not abandoned then
		part(
			model,
			"HVAC",
			Vector3.new(footprint * 0.25, 0.7, footprint * 0.25),
			CFrame.new(center.X + footprint * 0.2, roofPeakY + 0.4, center.Z + footprint * 0.15),
			Color3.fromRGB(150, 155, 160),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	-- Sidewalk / frontage strip toward nearest road
	local frontagePos = center + faceDir * (footprint / 2 + 0.5) + Vector3.new(0, -height / 2 + 0.08, 0)
	part(
		model,
		"Frontage",
		Vector3.new(
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then footprint * 0.95 else 0.55,
			0.12,
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then 0.55 else footprint * 0.95
		),
		CFrame.new(frontagePos.X, yBase + 0.08, frontagePos.Z),
		Color3.fromRGB(130, 130, 135),
		Enum.Material.Concrete,
		{ collide = false, castShadow = false }
	)

	-- Distress tint overlay for utility shortages (non-abandoned)
	if not abandoned and (data.status == "NoPower" or data.status == "NoWater" or data.status == "NoSewage") then
		body.Color = color:Lerp(Color3.fromRGB(40, 40, 50), 0.35)
	end

	if not abandoned then
		local category = if data.zoneType == "Commercial" and data.level >= 4 then "Office" else data.zoneType
		Architecture.decorate(model, body, category, category, data.x, data.z, 1, data.level, seed, lodQuality, faceDir)
	end
	model.PrimaryPart = body
	model:SetAttribute("BuildingId", data.id)
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("ZoneType", data.zoneType)
	model:SetAttribute("Level", data.level)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("LandValue", data.landValue)
	model:SetAttribute("PollutionScore", data.pollutionScore or 0)
	model:SetAttribute("Status", data.status)
	model:SetAttribute("DisplayName", BuildingDefs.displayName(data.zoneType, seed, data.level))
	model:SetAttribute("Stage", BuildingDefs.stageLabel(data.level, data.status, data.upgradeProgress))
	model:SetAttribute("StyleSeed", seed)
	if finish then
		model:SetAttribute("FacadeBucket", finish)
	end

	BuildingVisualFactory.attachStatusIndicator(model, data.status)
	return model
end

function BuildingVisualFactory.updateStatus(model: Model, data: Types.BuildingData)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("LandValue", data.landValue)
	model:SetAttribute("PollutionScore", data.pollutionScore or 0)
	model:SetAttribute("Status", data.status)
	model:SetAttribute("Level", data.level)
	model:SetAttribute("Stage", BuildingDefs.stageLabel(data.level, data.status, data.upgradeProgress))
	BuildingVisualFactory.attachStatusIndicator(model, data.status)

	local body = model:FindFirstChild("Body")
	if body and body:IsA("BasePart") and data.styleSeed then
		local abandoned = data.status == "Abandoned"
		local architecturalColor = body:GetAttribute("ArchitecturalColor")
		local base = if typeof(architecturalColor) == "Color3" and not abandoned
			then architecturalColor
			else BuildingDefs.bodyColor(data.zoneType, data.styleSeed, data.level, abandoned)
		if not abandoned and (data.status == "NoPower" or data.status == "NoWater" or data.status == "NoSewage") then
			body.Color = base:Lerp(Color3.fromRGB(40, 40, 50), 0.35)
		else
			body.Color = base
		end
	end
end

return BuildingVisualFactory
