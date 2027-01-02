--!strict
--[[
	Procedural architectural building models from Parts.
	Deterministic from styleSeed + position + level. No MeshPart imports required.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local CityLotRules = require(ReplicatedStorage.Shared.CityLotRules)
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

local function statusGlyph(status: Types.BuildingStatus): string
	-- ASCII only — GothamBold does not reliably render emoji (tofu boxes)
	if status == "NoRoad" then
		return "!"
	elseif status == "NoPower" then
		return "P"
	elseif status == "NoWater" then
		return "W"
	elseif status == "NoSewage" then
		return "S"
	elseif status == "NoDemand" then
		return ""
	elseif status == "Abandoned" then
		return "X"
	elseif status == "Vacant" then
		return "o"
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
	if status == "Ok" or status == "NoDemand" or statusGlyph(status) == "" then
		return
	end
	local adornee = model.PrimaryPart
	if not adornee then
		return
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "StatusBillboard"
	bb:SetAttribute("Status", status)
	bb.MaxDistance = 140
	bb.Size = Config.STATUS_INDICATOR_SIZE or UDim2.fromOffset(28, 28)
	bb.StudsOffset = Vector3.new(0, adornee.Size.Y * 0.55 + 2.1, 0)
	bb.AlwaysOnTop = true
	bb.Adornee = adornee
	bb.Parent = model

	local label = Instance.new("TextLabel")
	label.Name = "Icon"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Config.STATUS_COLORS[status] or Color3.new(1, 0, 0)
	label.BackgroundTransparency = 0.05
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.BorderSizePixel = 0
	label.Text = statusGlyph(status)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(12, 16, 22)
	stroke.Thickness = 1.6
	stroke.Transparency = 0.15
	stroke.Parent = label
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
		if GridService.hasEligibleZoningRoad(x + d.dx, z + d.dz) then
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
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("Rotation", data.largeBuilding and data.largeBuilding.rotation or 0)
	model:SetAttribute("ZoneType", data.zoneType)
	model:SetAttribute("Level", data.level)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Status", data.status)
	model:SetAttribute("DisplayName", "Office Tower")
	model:SetAttribute("StyleSeed", seed)
	local baseHeight = PlayerScaleRules.THRESHOLD_RISE
	local podiumHeight = 9.0
	local towerStorey = 7.8
	local towerHeight = 8 * towerStorey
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
				local y = yBase + baseHeight + podiumHeight + (row * 2 - 0.48) * towerStorey
				local window = part(
					model,
					"Window",
					if math.abs(face.n.Z) > 0.5
						then Vector3.new(towerWidth * 0.72, 3.8, 0.1)
						else Vector3.new(0.1, 3.8, towerWidth * 0.72),
					CFrame.new(center + face.n * (towerWidth / 2 + 0.06) + Vector3.new(0, y - center.Y, 0)),
					Color3.fromRGB(125, 195, 225),
					Enum.Material.Glass,
					{ transparency = 0.3, castShadow = false }
				)
				window:SetAttribute("WindowGlow", true)
				window:AddTag("CityWindowGlow")
			end
		end
	end
	local towerDoorW = PlayerScaleRules.PUBLIC_DOOR_WIDTH
	local towerDoorH = PlayerScaleRules.PUBLIC_DOOR_HEIGHT
	model:SetAttribute("InteriorGroundHeight", podiumHeight)
	local doorPosition = center
		+ faceDir * (totalWidth / 2 + 0.08)
		+ Vector3.new(0, yBase + baseHeight + towerDoorH / 2 - center.Y, 0)
	part(
		model,
		"EntryFrame",
		Vector3.new(towerDoorW + 0.6, towerDoorH + 0.6, 0.35),
		CFrame.lookAlong(doorPosition + Vector3.new(0, 0.25, 0) - faceDir * 0.04, faceDir),
		Color3.fromRGB(175, 195, 205),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	local towerDoor = part(
		model,
		"Entrance",
		Vector3.new(towerDoorW, towerDoorH, 0.2),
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
		Vector3.new(2.8, 0.65, 0.12),
		CFrame.lookAlong(
			center
				+ faceDir * (totalWidth / 2 + 0.07)
				+ Vector3.new(0, yBase + baseHeight + PlayerScaleRules.DOOR_HEIGHT + 1.6 - center.Y, 0),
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
	part(
		model,
		"CrownSpire",
		Vector3.new(0.45, 5.5, 0.45),
		CFrame.new(center.X, yBase + baseHeight + podiumHeight + towerHeight + 3.95, center.Z),
		Color3.fromRGB(190, 208, 222),
		Enum.Material.Metal,
		{ castShadow = false }
	)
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

local function decorateLotFrame(
	model: Model,
	center: Vector3,
	faceDir: Vector3,
	faceRight: Vector3,
	footprint: number,
	_height: number,
	bodyH: number,
	yBase: number,
	foundationH: number,
	color: Color3
)
	local baseY = yBase + foundationH
	local trimCol = color:Lerp(Color3.fromRGB(218, 222, 226), 0.32)
	local darkTrim = darkenLocal(color, 0.34)
	part(
		model,
		"BaseTrim",
		Vector3.new(footprint * 1.03, 0.42, footprint * 1.03),
		CFrame.new(center.X, baseY + 0.21, center.Z),
		darkTrim,
		Enum.Material.Concrete,
		{ castShadow = false }
	)
	part(
		model,
		"PlinthSkirt",
		Vector3.new(footprint * 1.055, 0.22, footprint * 1.055),
		CFrame.new(center.X, baseY + 0.11, center.Z),
		darkenLocal(darkTrim, 0.14),
		Enum.Material.Slate,
		{ castShadow = false }
	)
	part(
		model,
		"RoofCoping",
		Vector3.new(footprint * 1.04, 0.26, footprint * 1.04),
		CFrame.new(center.X, baseY + bodyH - 0.08, center.Z),
		trimCol,
		Enum.Material.Concrete,
		{ castShadow = false }
	)
	local pilasterW = math.clamp(footprint * 0.05, 0.35, 0.58)
	local cornerOff = footprint * 0.5 - pilasterW * 0.35
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part(
				model,
				"CornerPilaster",
				Vector3.new(pilasterW, bodyH, pilasterW),
				CFrame.new(center + faceRight * (sx * cornerOff) + faceDir * (sz * cornerOff))
					+ Vector3.new(0, baseY + bodyH * 0.5 - center.Y, 0),
				trimCol,
				Enum.Material.Concrete,
				{ castShadow = false }
			)
		end
	end
end

local function decorateResidential(
	model: Model,
	center: Vector3,
	faceDir: Vector3,
	faceRight: Vector3,
	footprint: number,
	height: number,
	yBase: number,
	foundationH: number,
	groundHeight: number,
	upperHeight: number,
	floors: number,
	doorW: number,
	doorH: number,
	apronDepth: number,
	apartment: boolean,
	level: number,
	variant: number,
	roofY: number,
	roofPeakY: number,
	roofColor: Color3,
	color: Color3
)
	local baseY = yBase + foundationH
	local groundFloorCenter = -height / 2 + foundationH
	if not apartment and level <= 2 then
		-- Pitched/flat porch canopy bridging PorchPosts + warm PorchLantern + garden shrubs
		local porchOut = math.min(0.72, apronDepth - 0.11)
		local porchW = math.min(footprint - 0.6, doorW + 1.8)
		part(
			model,
			"PorchRoof",
			Vector3.new(porchW, 0.22, porchOut + 0.35),
			CFrame.lookAlong(
				center
					+ faceDir * (footprint * 0.5 + porchOut * 0.5)
					+ Vector3.new(0, groundFloorCenter + doorH + 0.42, 0),
				faceDir
			),
			darkenLocal(roofColor, 0.1),
			Enum.Material.Slate,
			{ castShadow = false }
		)
		part(
			model,
			"PorchLantern",
			Vector3.new(0.26, 0.34, 0.26),
			CFrame.lookAlong(
				center
					+ faceDir * (footprint * 0.5 + 0.24)
					+ faceRight * (doorW * 0.5 + 0.32)
					+ Vector3.new(0, groundFloorCenter + doorH * 0.78, 0),
				faceDir
			),
			Color3.fromRGB(255, 224, 152),
			Enum.Material.Neon,
			{ castShadow = false }
		)
		local lanternL = part(
			model,
			"PorchLantern",
			Vector3.new(0.26, 0.34, 0.26),
			CFrame.lookAlong(
				center
					+ faceDir * (footprint * 0.5 + 0.24)
					- faceRight * (doorW * 0.5 + 0.32)
					+ Vector3.new(0, groundFloorCenter + doorH * 0.78, 0),
				faceDir
			),
			Color3.fromRGB(255, 224, 152),
			Enum.Material.SmoothPlastic,
			{ castShadow = false }
		)
		lanternL:AddTag("CityStreetLight")
		part(
			model,
			"GableTrim",
			Vector3.new(footprint * 1.08, 0.22, 0.24),
			CFrame.lookAlong(
				center + faceDir * (footprint * 0.54) + Vector3.new(0, roofY - center.Y + 0.08, 0),
				faceDir
			),
			Color3.fromRGB(238, 234, 224),
			Enum.Material.Wood,
			{ castShadow = false }
		)
		for _, wbSide in { -1, 1 } do
			part(
				model,
				"WindowBox",
				Vector3.new(1.5, 0.34, 0.42),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + 0.21)
						+ faceRight * (wbSide * (doorW * 0.5 + 1.4))
						+ Vector3.new(0, groundFloorCenter + 2.4, 0),
					faceDir
				),
				Color3.fromRGB(98, 72, 52),
				Enum.Material.Wood,
				{ castShadow = false }
			)
		end
		local hedgeOut = math.min(0.55, apronDepth - 0.18)
		local hedgeW = math.clamp((footprint - doorW - 1.4) * 0.38, 0.8, 2.2)
		local hedgeOff = doorW * 0.5 + hedgeW * 0.5 + 0.45
		if hedgeOff + hedgeW * 0.5 <= footprint * 0.5 then
			for _, side in { -1, 1 } do
				part(
					model,
					"FrontHedge",
					Vector3.new(hedgeW, 0.72, math.max(0.45, hedgeOut)),
					CFrame.lookAlong(
						center
							+ faceDir * (footprint * 0.5 + hedgeOut * 0.5)
							+ faceRight * (side * hedgeOff)
							+ Vector3.new(0, -height / 2 + 0.44, 0),
						faceDir
					),
					Color3.fromRGB(64, 122, 62),
					Enum.Material.Grass,
					{ castShadow = false }
				)
			end
		end
		if variant % 3 ~= 2 then
			-- Gable RoofDormer + illuminated window pane
			local dormerCf =
				CFrame.lookAlong(Vector3.new(center.X, roofY + 1.05, center.Z) + faceDir * (footprint * 0.24), faceDir)
			part(
				model,
				"RoofDormer",
				Vector3.new(2.2, 1.35, 1.6),
				dormerCf,
				color:Lerp(Color3.fromRGB(240, 238, 232), 0.18),
				Enum.Material.SmoothPlastic,
				{ castShadow = false }
			)
			part(
				model,
				"DormerGlass",
				Vector3.new(1.3, 0.75, 0.12),
				dormerCf * CFrame.new(0, 0, -0.82),
				Color3.fromRGB(255, 228, 168),
				Enum.Material.Neon,
				{ castShadow = false }
			)
		end
	else
		-- Apartments & high-rise residential: multi-floor staggered balconies, coping & penthouse bulkhead
		local balW = math.clamp(footprint * 0.42, 3.8, 6.0)
		for f = 3, floors, 2 do
			local fY = baseY + groundHeight + (f - 1.5) * upperHeight
			local sideSign = if ((f + variant) % 4) < 2 then 1 else -1
			local fOff = if footprint >= 12 then sideSign * footprint * 0.16 else 0
			local bPos = center
				+ faceDir * (footprint * 0.5 + 0.42)
				+ faceRight * fOff
				+ Vector3.new(0, fY - center.Y, 0)
			part(
				model,
				"Balcony",
				Vector3.new(balW, 0.18, 0.82),
				CFrame.lookAlong(bPos, faceDir),
				color:Lerp(Color3.new(1, 1, 1), 0.16),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			part(
				model,
				"BalconyRail",
				Vector3.new(balW, PlayerScaleRules.RAILING_HEIGHT, 0.1),
				CFrame.lookAlong(
					bPos + faceDir * 0.36 + Vector3.new(0, PlayerScaleRules.RAILING_HEIGHT * 0.5 + 0.09, 0),
					faceDir
				),
				Color3.fromRGB(205, 210, 216),
				Enum.Material.Metal,
				{ castShadow = false }
			)
			part(
				model,
				"BalconyGlass",
				Vector3.new(balW - 0.16, PlayerScaleRules.RAILING_HEIGHT * 0.78, 0.06),
				CFrame.lookAlong(
					bPos + faceDir * 0.36 + Vector3.new(0, PlayerScaleRules.RAILING_HEIGHT * 0.44 + 0.09, 0),
					faceDir
				),
				Color3.fromRGB(186, 220, 236),
				Enum.Material.Glass,
				{ transparency = 0.45, castShadow = false }
			)
		end
		for _, finSide in { -1, 1 } do
			part(
				model,
				"FacadeFin",
				Vector3.new(0.26, math.max(8, height - groundHeight), 0.42),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + 0.21)
						+ faceRight * (finSide * (footprint * 0.36))
						+ Vector3.new(0, baseY + groundHeight + (height - groundHeight) * 0.5 - center.Y, 0),
					faceDir
				),
				color:Lerp(Color3.fromRGB(234, 232, 224), 0.28),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
		end
		part(
			model,
			"LobbyTransom",
			Vector3.new(doorW + 0.4, 0.85, 0.16),
			CFrame.lookAlong(
				center + faceDir * (footprint * 0.5 + 0.09) + Vector3.new(0, groundFloorCenter + doorH + 0.55, 0),
				faceDir
			),
			Color3.fromRGB(184, 222, 240),
			Enum.Material.Glass,
			{ transparency = 0.25, castShadow = false }
		)
		if level >= 3 then
			part(
				model,
				"RoofPenthouse",
				Vector3.new(footprint * 0.32, 1.8, footprint * 0.32),
				CFrame.new(center.X - footprint * 0.14, roofPeakY + 0.9, center.Z - footprint * 0.14),
				darkenLocal(roofColor, 0.14),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			part(
				model,
				"RoofTerrace",
				Vector3.new(footprint * 0.38, 0.2, footprint * 0.34),
				CFrame.new(center.X + footprint * 0.16, roofPeakY + 0.14, center.Z + footprint * 0.16),
				Color3.fromRGB(78, 140, 74),
				Enum.Material.Grass,
				{ castShadow = false }
			)
		end
	end
end

local function decorateCommercial(
	model: Model,
	center: Vector3,
	faceDir: Vector3,
	faceRight: Vector3,
	footprint: number,
	height: number,
	bodyH: number,
	lowerFloors: number,
	floors: number,
	yBase: number,
	foundationH: number,
	doorW: number,
	doorH: number,
	apronDepth: number,
	level: number,
	roofPeakY: number,
	color: Color3
)
	local groundFloorCenter = -height / 2 + foundationH
	if level <= 3 then
		-- Framed shopfront kickplate, vertical mullions, sign fascia backing & sidewalk planters
		local bayW = math.max(2.0, (footprint - doorW - 1.8) * 0.45)
		local bayOff = doorW * 0.5 + bayW * 0.5 + 0.45
		for _, side in { -1, 1 } do
			part(
				model,
				"StorefrontKickplate",
				Vector3.new(bayW, 0.88, 0.16),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + 0.08)
						+ faceRight * (side * bayOff)
						+ Vector3.new(0, groundFloorCenter + 0.44, 0),
					faceDir
				),
				darkenLocal(color, 0.42),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			local planterOut = math.min(0.62, apronDepth - 0.15)
			part(
				model,
				"EntryPlanter",
				Vector3.new(0.78, 0.72, math.max(0.45, planterOut)),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + planterOut * 0.5)
						+ faceRight * (side * (doorW * 0.5 + 0.55))
						+ Vector3.new(0, -height / 2 + 0.44, 0),
					faceDir
				),
				Color3.fromRGB(112, 116, 122),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			part(
				model,
				"PlanterShrub",
				Vector3.new(0.62, 0.55, math.max(0.34, planterOut * 0.8)),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + planterOut * 0.5)
						+ faceRight * (side * (doorW * 0.5 + 0.55))
						+ Vector3.new(0, -height / 2 + 0.98, 0),
					faceDir
				),
				Color3.fromRGB(64, 132, 68),
				Enum.Material.Grass,
				{ castShadow = false }
			)
		end
		part(
			model,
			"SignBacking",
			Vector3.new(math.min(footprint * 0.6, 6.6), 0.76, 0.14),
			CFrame.lookAlong(
				center + faceDir * (footprint * 0.5 + 0.06) + Vector3.new(0, groundFloorCenter + doorH + 1.05, 0),
				faceDir
			),
			Color3.fromRGB(36, 42, 50),
			Enum.Material.Metal,
			{ castShadow = false }
		)
		part(
			model,
			"StorefrontTransom",
			Vector3.new(math.min(footprint * 0.92, footprint - 0.5), 0.18, 0.22),
			CFrame.lookAlong(
				center + faceDir * (footprint * 0.5 + 0.11) + Vector3.new(0, groundFloorCenter + doorH + 0.18, 0),
				faceDir
			),
			Color3.fromRGB(168, 178, 190),
			Enum.Material.Metal,
			{ castShadow = false }
		)
		local fasciaGlow = part(
			model,
			"FasciaGlow",
			Vector3.new(math.min(footprint * 0.56, 6.0), 0.12, 0.12),
			CFrame.lookAlong(
				center + faceDir * (footprint * 0.5 + 0.14) + Vector3.new(0, groundFloorCenter + doorH + 1.48, 0),
				faceDir
			),
			Color3.fromRGB(250, 220, 148),
			Enum.Material.Neon,
			{ transparency = 0.2, castShadow = false }
		)
		fasciaGlow:AddTag("CityNightSign")
		for _, brSide in { -1, 1 } do
			part(
				model,
				"AwningBracket",
				Vector3.new(0.14, 0.14, math.min(0.8, apronDepth)),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + math.min(0.38, apronDepth * 0.45))
						+ faceRight * (brSide * math.min(footprint * 0.34, 4.0))
						+ Vector3.new(0, groundFloorCenter + doorH + 0.3, 0),
					faceDir
				),
				Color3.fromRGB(54, 60, 68),
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
	else
		-- High-rise office: sleek vertical curtain-wall mullions, mechanical louver band & skyscraper crown
		local mullionH = bodyH * 0.92
		for _, mOff in { -footprint * 0.24, footprint * 0.24 } do
			part(
				model,
				"CurtainMullion",
				Vector3.new(0.22, mullionH, 0.16),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + 0.08)
						+ faceRight * mOff
						+ Vector3.new(0, yBase + foundationH + bodyH * 0.5 - center.Y, 0),
					faceDir
				),
				Color3.fromRGB(168, 182, 194),
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		if lowerFloors < floors then
			local setback = 0.88
			part(
				model,
				"MechFloorBand",
				Vector3.new(footprint * setback * 1.03, 1.35, footprint * setback * 1.03),
				CFrame.new(center.X, yBase + foundationH + bodyH + 0.65, center.Z),
				Color3.fromRGB(52, 62, 72),
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		local topW = (if lowerFloors < floors then footprint * 0.88 else footprint) * 0.68
		part(
			model,
			"SkyscraperCrown",
			Vector3.new(topW, 1.65, topW),
			CFrame.new(center.X, roofPeakY + 0.85, center.Z),
			Color3.fromRGB(118, 184, 214),
			Enum.Material.Glass,
			{ transparency = 0.2, castShadow = false }
		)
		part(
			model,
			"CrownCollar",
			Vector3.new(topW * 1.08, 0.32, topW * 1.08),
			CFrame.new(center.X, roofPeakY + 1.68, center.Z),
			Color3.fromRGB(196, 208, 222),
			Enum.Material.Metal,
			{ castShadow = false }
		)
		local crownGlow = part(
			model,
			"CrownGlow",
			Vector3.new(topW * 1.04, 0.22, topW * 1.04),
			CFrame.new(center.X, roofPeakY + 1.48, center.Z),
			Color3.fromRGB(168, 228, 255),
			Enum.Material.Neon,
			{ transparency = 0.15, castShadow = false }
		)
		crownGlow:AddTag("CityNightSign")
		for _, pSide in { -1, 1 } do
			part(
				model,
				"LobbyPillar",
				Vector3.new(0.72, math.min(bodyH, doorH + 2.8), 0.72),
				CFrame.lookAlong(
					center
						+ faceDir * (footprint * 0.5 + 0.36)
						+ faceRight * (pSide * (doorW * 0.5 + 1.15))
						+ Vector3.new(0, groundFloorCenter + math.min(bodyH, doorH + 2.8) * 0.5, 0),
					faceDir
				),
				Color3.fromRGB(204, 212, 222),
				Enum.Material.Concrete,
				{ castShadow = false }
			)
		end
		part(
			model,
			"AviationBeacon",
			Vector3.new(0.45, 0.45, 0.45),
			CFrame.new(center.X, roofPeakY + 2.0, center.Z),
			Color3.fromRGB(235, 58, 52),
			Enum.Material.Neon,
			{ castShadow = false }
		)
	end
end

local function decorateIndustrial(
	model: Model,
	center: Vector3,
	faceDir: Vector3,
	faceRight: Vector3,
	footprint: number,
	height: number,
	bodyH: number,
	yBase: number,
	foundationH: number,
	doorW: number,
	level: number
)
	local groundFloorCenter = -height / 2 + foundationH
	local bayW = math.min(footprint * 0.28, 4.1)
	local bayOff = doorW * 0.5 + bayW * 0.5 + 0.55
	-- Cantilevered steel loading dock canopy + yellow safety bumper bollards
	part(
		model,
		"DockCanopy",
		Vector3.new(bayW + 0.6, 0.22, 1.25),
		CFrame.lookAlong(
			center
				+ faceDir * (footprint * 0.5 + 0.62)
				+ faceRight * bayOff
				+ Vector3.new(0, groundFloorCenter + 6.65, 0),
			faceDir
		),
		Color3.fromRGB(68, 76, 86),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	part(
		model,
		"DockStripe",
		Vector3.new(bayW + 0.4, 0.24, 0.16),
		CFrame.lookAlong(
			center
				+ faceDir * (footprint * 0.5 + 0.14)
				+ faceRight * bayOff
				+ Vector3.new(0, groundFloorCenter + 6.42, 0),
			faceDir
		),
		Color3.fromRGB(238, 192, 46),
		Enum.Material.SmoothPlastic,
		{ castShadow = false }
	)
	part(
		model,
		"RoofExhaust",
		Vector3.new(math.clamp(footprint * 0.22, 2.0, 3.6), 1.1, math.clamp(footprint * 0.18, 1.8, 3.0)),
		CFrame.new(center.X + footprint * 0.18, yBase + foundationH + bodyH + 0.65, center.Z - footprint * 0.14),
		Color3.fromRGB(92, 100, 108),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	for _, bSide in { -1, 1 } do
		part(
			model,
			"DockBollard",
			Vector3.new(0.28, 1.3, 0.28),
			CFrame.lookAlong(
				center
					+ faceDir * (footprint * 0.5 + 0.6)
					+ faceRight * (bayOff + bSide * (bayW * 0.5 + 0.18))
					+ Vector3.new(0, groundFloorCenter + 0.65, 0),
				faceDir
			),
			Color3.fromRGB(235, 190, 48),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	-- Corrugated horizontal wall ribs along industrial massing
	for _, yFrac in { 0.35, 0.72 } do
		part(
			model,
			"IndustrialRib",
			Vector3.new(footprint * 1.025, 0.22, footprint * 1.025),
			CFrame.new(center.X, yBase + foundationH + bodyH * yFrac, center.Z),
			Color3.fromRGB(78, 84, 92),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	if level >= 2 then
		-- Side cylindrical grain/material storage silo & collar on existing Smokestack
		local siloH = math.max(5.5, bodyH * 0.85)
		local siloD = math.clamp(footprint * 0.22, 2.2, 3.0)
		local siloPos =
			Vector3.new(center.X - footprint * 0.32, yBase + foundationH + siloH * 0.5, center.Z + footprint * 0.26)
		local silo = part(
			model,
			"FactorySilo",
			Vector3.new(siloH, siloD, siloD),
			CFrame.new(siloPos) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color3.fromRGB(168, 176, 184),
			Enum.Material.Metal
		)
		silo.Shape = Enum.PartType.Cylinder
		local siloCap = part(
			model,
			"SiloCap",
			Vector3.new(0.28, siloD * 1.08, siloD * 1.08),
			CFrame.new(siloPos.X, yBase + foundationH + siloH + 0.12, siloPos.Z) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color3.fromRGB(118, 126, 136),
			Enum.Material.Metal,
			{ castShadow = false }
		)
		siloCap.Shape = Enum.PartType.Cylinder
		local stack = model:FindFirstChild("Smokestack")
		if stack and stack:IsA("BasePart") then
			pcall(function()
				local sm = Instance.new("Smoke")
				sm.Color = Color3.fromRGB(210, 214, 220)
				sm.Opacity = 0.2
				sm.RiseVelocity = 4
				sm.Size = 2.0
				sm.Parent = stack
			end)
		end
	end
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

	local footprint, height, floors, groundHeight, upperHeight = CityLotRules.buildingDimensions(
		data.zoneType,
		data.level,
		Config.GRID_SIZE,
		levelInfo.sizeScale,
		variant,
		theme.heightScale
	)
	local ZoningService = require(script.Parent.ZoningService)
	local lot = ZoningService.getZone(data.x, data.z)
	local apartment = lot ~= nil and lot.density == "Apartments"
	local apronDepth = (Config.GRID_SIZE - footprint) / 2
	local function floorBase(storey: number): number
		return if storey <= 1 then 0 else groundHeight + (storey - 2) * upperHeight
	end
	local lowerFloors = if data.level >= 4
			and data.zoneType ~= "Industrial"
			and not abandoned
		then math.ceil(floors * 0.65)
		else floors
	local setback = 0.88
	local bodyH = floorBase(lowerFloors + 1)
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
	local foundationH = PlayerScaleRules.THRESHOLD_RISE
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
			Vector3.new(
				math.min(Config.GRID_SIZE - 0.12, footprint * 1.15),
				0.08,
				math.min(Config.GRID_SIZE - 0.12, footprint * 1.15)
			),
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
	if lowerFloors < floors then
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
	local lowLod = (lodQuality or 2) <= 1
	local publicDoor = data.zoneType == "Commercial"
		or apartment
		or (data.zoneType == "Residential" and data.level >= 3)
	local doorW = if publicDoor then PlayerScaleRules.PUBLIC_DOOR_WIDTH else PlayerScaleRules.DOOR_WIDTH
	local doorH = if publicDoor then PlayerScaleRules.PUBLIC_DOOR_HEIGHT else PlayerScaleRules.DOOR_HEIGHT

	-- Floor ledge bands (visual floors)
	if not abandoned and floors >= 2 and ornamental and not lowLod then
		local ledgeColor = color:Lerp(Color3.new(0, 0, 0), 0.25)
		for f = 1, floors - 1 do
			local y = yBase + foundationH + floorBase(f + 1)
			local width = if f >= lowerFloors and lowerFloors < floors then footprint * setback else footprint
			part(
				model,
				"FloorBand_" .. f,
				Vector3.new(width * 1.02, 0.12, width * 1.02),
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
			for row = 1, rows do
				local storey = math.floor((row - 0.5) * floors / rows) + 1
				local facadeWidth = if storey > lowerFloors then footprint * setback else footprint
				local faceCenter = center + fdef.n * (facadeWidth / 2 + 0.055)
				local floorHeight = if storey == 1 then groundHeight else upperHeight
				local yOff = -height / 2 + foundationH + floorBase(storey) + floorHeight * 0.49
				local paneHeight = if data.zoneType == "Commercial" then 2.9 else 2.3
				for col = 1, cols do
					local xSpan = facadeWidth * 0.72
					local colOff = if cols == 1 then 0 else ((col - 0.5) / cols - 0.5) * xSpan
					local paneW = if cols == 1 then facadeWidth * 0.78 else facadeWidth * 0.18
					local doorTop = -height / 2 + foundationH + doorH
					if face == 1 and yOff - paneHeight / 2 < doorTop and math.abs(colOff) < (paneW + doorW) / 2 then
						if cols > 1 then
							continue
						end
						local side = if variant % 2 == 0 then 1 else -1
						paneW = math.min(facadeWidth * 0.28, (facadeWidth - doorW) / 2 - 0.6)
						colOff = side * (doorW / 2 + paneW / 2 + 0.26)
					end
					local size = if math.abs(fdef.n.Z) > math.abs(fdef.n.X)
						then Vector3.new(paneW, paneHeight, 0.1)
						else Vector3.new(0.1, paneHeight, paneW)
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
			then (if apartment or data.level >= 3 then "Apartments" else "Home")
			elseif data.zoneType == "Industrial" then "Factory office"
			else (if data.level >= 4 then "Office" else "Shop")
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
		prompt.RequiresLineOfSight = true
		prompt.ClickablePrompt = true
		prompt:SetAttribute("BuildingId", data.id)
		prompt.Parent = doorway
		local doorLight = part(
			model,
			"DoorLight",
			Vector3.new(doorW * 0.65, 0.12, 0.18),
			CFrame.lookAlong(doorPos + Vector3.new(0, doorH / 2 + 0.14, 0) + faceDir * 0.16, faceDir),
			Color3.fromRGB(242, 204, 150),
			Enum.Material.SmoothPlastic,
			{ transparency = 0.25, castShadow = false }
		)
		doorLight:AddTag("CityStreetLight")
	end
	-- Steps / stoop toward road + street-facing modular details
	local stoopDepth = math.min(0.95, apronDepth)
	part(
		model,
		"Stoop",
		Vector3.new(doorW + 0.9, foundationH, stoopDepth),
		CFrame.lookAlong(
			center + faceDir * (footprint / 2 + stoopDepth / 2) + Vector3.new(0, -height / 2 + foundationH / 2, 0),
			faceDir
		),
		Color3.fromRGB(132, 132, 136),
		Enum.Material.Concrete,
		{ collide = true, castShadow = false }
	)
	if not lowLod and not abandoned then
		if data.zoneType == "Residential" and not apartment and data.level <= 2 then
			-- Detached home porch posts outside the wide doorway clearance
			local postSpan = doorW / 2 + 0.65
			for _, side in { -1, 1 } do
				part(
					model,
					"PorchPost",
					Vector3.new(0.22, doorH + 0.35, 0.22),
					CFrame.lookAlong(
						center
							+ faceDir * (footprint / 2 + math.min(0.72, apronDepth - 0.11))
							+ faceRight * (side * postSpan)
							+ Vector3.new(0, -height / 2 + foundationH + (doorH + 0.35) / 2, 0),
						faceDir
					),
					Color3.fromRGB(232, 226, 212),
					Enum.Material.Wood,
					{ castShadow = false }
				)
			end
		elseif data.zoneType == "Commercial" and data.level <= 3 and footprint >= 10 then
			-- Storefront display bays flanking the shop entrance
			local bayW = math.max(2.0, (footprint - doorW - 1.8) * 0.45)
			local bayH = math.min(doorH - 0.8, 4.4)
			local bayOff = doorW / 2 + bayW / 2 + 0.45
			for _, side in { -1, 1 } do
				local bayPos = center
					+ faceDir * (footprint / 2 + 0.08)
					+ faceRight * (side * bayOff)
					+ Vector3.new(0, -height / 2 + foundationH + 0.95 + bayH / 2, 0)
				local shopGlass = part(
					model,
					"StorefrontGlass",
					Vector3.new(bayW, bayH, 0.12),
					CFrame.lookAlong(bayPos, faceDir),
					Color3.fromRGB(185, 224, 240),
					Enum.Material.Glass,
					{ transparency = 0.25, castShadow = false }
				)
				shopGlass:SetAttribute("WindowGlow", true)
				shopGlass:AddTag("CityWindowGlow")
			end
		end
	end

	-- Residential balconies (road-facing, R15 railing height)
	if
		family
		and family.hasBalconies
		and ornamental
		and not lowLod
		and data.level >= 2
		and not abandoned
		and (apartment or variant % 2 == 0)
	then
		local balY = yBase + foundationH + groundHeight
		local balW = math.clamp(footprint * 0.44, 4.2, 6.4)
		local balPos = center
			+ faceDir * (footprint / 2 + 0.42)
			+ Vector3.new(0, balY - center.Y, 0)
			+ faceRight * (if apartment then 0 else footprint * 0.14)
		part(
			model,
			"Balcony",
			Vector3.new(balW, 0.18, 0.85),
			CFrame.lookAlong(balPos, faceDir),
			color:Lerp(Color3.new(1, 1, 1), 0.15),
			Enum.Material.Concrete,
			{ castShadow = false }
		)
		part(
			model,
			"BalconyRail",
			Vector3.new(balW, PlayerScaleRules.RAILING_HEIGHT, 0.1),
			CFrame.lookAlong(
				balPos + faceDir * 0.38 + Vector3.new(0, PlayerScaleRules.RAILING_HEIGHT / 2 + 0.09, 0),
				faceDir
			),
			Color3.fromRGB(205, 210, 216),
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	-- Commercial awning + sign (road-facing with guaranteed doorway headroom)
	if family and family.hasAwnings and not abandoned then
		local awningDepth = math.min(0.9, apronDepth - 0.05)
		local awningPos = center
			+ faceDir * (footprint / 2 + awningDepth / 2)
			+ Vector3.new(0, -height / 2 + foundationH + doorH + 0.44, 0)
		part(
			model,
			"Awning",
			Vector3.new(math.min(footprint * 0.82, footprint - 0.8), 0.14, awningDepth),
			CFrame.lookAlong(awningPos, faceDir) * CFrame.Angles(math.rad(-12), 0, 0),
			if finish then canopyFinishes[finish] else canopyFinishes[(variant % #canopyFinishes) + 1],
			Enum.Material.Fabric,
			{ castShadow = false }
		)
	end
	if family and family.hasSignage and not abandoned then
		local signY = -height / 2 + foundationH + doorH + 1.05
		local signPos = center + faceDir * (footprint / 2 + 0.12) + Vector3.new(0, signY, 0)
		local sign = part(
			model,
			"Sign",
			Vector3.new(math.min(footprint * 0.56, 6.2), 0.5, 0.1),
			CFrame.lookAlong(signPos, faceDir),
			Color3.fromRGB(230, 210, 80),
			Enum.Material.Neon,
			{ transparency = 0.15, castShadow = false }
		)
		sign:SetAttribute("NightSign", true)
		sign:AddTag("CityNightSign")
	end

	-- Industrial loading bay (oriented beside road-facing entrance) + smokestack
	if family and family.hasLoadingBay and not abandoned then
		local bayPos = center
			+ faceDir * (footprint / 2 + 0.12)
			+ faceRight * (doorW / 2 + math.min(footprint * 0.28, 4.1) / 2 + 0.55)
			+ Vector3.new(0, -height / 2 + foundationH + 3.2, 0)
		part(
			model,
			"LoadingBay",
			Vector3.new(math.min(footprint * 0.28, 4.1), 6.4, 0.2),
			CFrame.lookAlong(bayPos, faceDir),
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
	local roofWidth = if lowerFloors < floors then footprint * setback else footprint
	local roofStyle = variant % 3
	local roofPeakY = roofY
	if data.zoneType == "Residential" and data.level <= 2 and not abandoned and not apartment then
		if variant % 3 == 2 then
			part(
				model,
				"Roof",
				Vector3.new(roofWidth * 1.1, 0.34, roofWidth * 1.1),
				CFrame.new(center.X, roofY + 0.14, center.Z),
				roofColor,
				Enum.Material.Concrete
			)
			if not lowLod then
				part(
					model,
					"Skylight",
					Vector3.new(roofWidth * 0.38, 0.24, roofWidth * 0.38),
					CFrame.new(center.X, roofY + 0.42, center.Z),
					Color3.fromRGB(175, 215, 236),
					Enum.Material.Glass,
					{ transparency = 0.25, castShadow = false }
				)
			end
			roofPeakY = roofY + 0.55
		else
			local pitchH = 2.4 + (variant % 3) * 0.55
			local alongRoad = math.abs(faceDir.Z) > math.abs(faceDir.X)
			-- Orient the ridge along the street.
			local halfW = roofWidth * 1.08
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
					wedge.Size = Vector3.new(halfW, pitchH, halfD)
					wedge.CFrame = CFrame.new(center.X + side * halfD / 2, roofY + pitchH / 2, center.Z)
						* CFrame.Angles(0, if side > 0 then -math.pi / 2 else math.pi / 2, 0)
				end
				wedge.Parent = model
			end
			roofPeakY = roofY + pitchH
		end
	elseif roofStyle == 0 then
		part(
			model,
			"Roof",
			Vector3.new(roofWidth * 1.06, 0.4, roofWidth * 1.06),
			CFrame.new(center.X, roofY + 0.15, center.Z),
			roofColor,
			Enum.Material.SmoothPlastic
		)
		-- Parapet rim
		part(
			model,
			"Parapet",
			Vector3.new(roofWidth * 1.08, 0.35, roofWidth * 1.08),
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
			Vector3.new(roofWidth * 1.1, 0.28, roofWidth * 1.1),
			CFrame.new(center.X, roofY + 0.1, center.Z),
			roofColor,
			Enum.Material.Metal
		)
		if data.zoneType == "Commercial" and data.level >= 4 and not lowLod and not abandoned then
			part(
				model,
				"CrownSpire",
				Vector3.new(0.45, 4.2, 0.45),
				CFrame.new(center.X, roofY + 2.35, center.Z),
				color:Lerp(Color3.fromRGB(210, 224, 236), 0.45),
				Enum.Material.Metal,
				{ castShadow = false }
			)
		elseif
			data.zoneType == "Industrial"
			and data.level <= 3
			and variant % 2 == 1
			and not lowLod
			and not abandoned
		then
			part(
				model,
				"SawtoothMonitor",
				Vector3.new(roofWidth * 0.72, 1.35, roofWidth * 0.28),
				CFrame.new(center.X, roofY + 0.85, center.Z),
				Color3.fromRGB(185, 205, 215),
				Enum.Material.Glass,
				{ transparency = 0.25, castShadow = false }
			)
		end
		roofPeakY = roofY + 0.35
	end
	if apartment and not abandoned and not lowLod then
		part(
			model,
			"RoofBulkhead",
			Vector3.new(roofWidth * 0.34, 2.2, roofWidth * 0.34),
			CFrame.new(center.X - roofWidth * 0.18, roofPeakY + 1.0, center.Z + roofWidth * 0.16),
			darkenLocal(roofColor, 0.12),
			Enum.Material.Concrete,
			{ castShadow = false }
		)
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
	local frontagePos = center + faceDir * (footprint / 2 + apronDepth / 2)
	part(
		model,
		"Frontage",
		Vector3.new(
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then footprint * 0.95 else apronDepth,
			0.12,
			if math.abs(faceDir.Z) > math.abs(faceDir.X) then apronDepth else footprint * 0.95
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

	if not abandoned and not lowLod then
		decorateLotFrame(model, center, faceDir, faceRight, footprint, height, bodyH, yBase, foundationH, color)
		if data.zoneType == "Residential" then
			decorateResidential(
				model,
				center,
				faceDir,
				faceRight,
				footprint,
				height,
				yBase,
				foundationH,
				groundHeight,
				upperHeight,
				floors,
				doorW,
				doorH,
				apronDepth,
				apartment,
				data.level,
				variant,
				roofY,
				roofPeakY,
				roofColor,
				color
			)
		elseif data.zoneType == "Commercial" then
			decorateCommercial(
				model,
				center,
				faceDir,
				faceRight,
				footprint,
				height,
				bodyH,
				lowerFloors,
				floors,
				yBase,
				foundationH,
				doorW,
				doorH,
				apronDepth,
				data.level,
				roofPeakY,
				color
			)
		elseif data.zoneType == "Industrial" then
			decorateIndustrial(
				model,
				center,
				faceDir,
				faceRight,
				footprint,
				height,
				bodyH,
				yBase,
				foundationH,
				doorW,
				data.level
			)
		end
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
	model:SetAttribute("Storeys", floors)
	model:SetAttribute("InteriorGroundHeight", groundHeight)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("LandValue", data.landValue)
	model:SetAttribute("PollutionScore", data.pollutionScore or 0)
	model:SetAttribute("Status", data.status)
	model:SetAttribute(
		"DisplayName",
		if apartment then "Neighborhood Apartments" else BuildingDefs.displayName(data.zoneType, seed, data.level)
	)
	model:SetAttribute("Stage", BuildingDefs.stageLabel(data.level, data.status, data.upgradeProgress))
	model:SetAttribute("StyleSeed", seed)
	if finish then
		model:SetAttribute("FacadeBucket", finish)
	end

	BuildingVisualFactory.attachStatusIndicator(model, data.status)
	return model
end

local function clearUpgradeScaffold(model: Model)
	local old = model:FindFirstChild("UpgradeScaffold")
	if old then
		old:Destroy()
	end
end

local function attachUpgradeScaffold(model: Model, data: Types.BuildingData)
	clearUpgradeScaffold(model)
	if data.status ~= "Ok" then
		return
	end
	local progress = data.upgradeProgress or 0
	if progress < 0.22 or progress > 0.96 then
		return
	end
	local body = model:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		return
	end
	-- Skip scaffolds on low LOD / tiny buildings to keep Part budget sane
	if body.Size.Y < 4.5 or body.Size.X < 4 then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = "UpgradeScaffold"
	folder.Parent = model

	local safetyYellow = Color3.fromRGB(235, 188, 48)
	local wood = Color3.fromRGB(148, 118, 78)
	local halfX = body.Size.X * 0.48
	local halfZ = body.Size.Z * 0.48
	local topY = body.Position.Y + body.Size.Y * 0.5
	local bandY = math.min(body.Position.Y + body.Size.Y * (0.35 + 0.4 * math.clamp(progress, 0, 1)), topY - 0.4)
	local poleH = math.clamp(body.Size.Y * 0.55, 3.2, 14)

	local scaffoldOpts = { collide = false, castShadow = false, transparency = 0.1 }
	for _, corner in
		{
			Vector3.new(halfX, 0, halfZ),
			Vector3.new(-halfX, 0, halfZ),
			Vector3.new(halfX, 0, -halfZ),
			Vector3.new(-halfX, 0, -halfZ),
		}
	do
		part(
			folder,
			"ScaffoldPole",
			Vector3.new(0.28, poleH, 0.28),
			CFrame.new(body.Position.X + corner.X, bandY - poleH * 0.15, body.Position.Z + corner.Z),
			safetyYellow,
			Enum.Material.Metal,
			scaffoldOpts
		)
	end

	part(
		folder,
		"ScaffoldBand",
		Vector3.new(body.Size.X * 0.92, 0.35, body.Size.Z * 0.92),
		CFrame.new(body.Position.X, bandY, body.Position.Z),
		wood,
		Enum.Material.Wood,
		{ collide = false, castShadow = false, transparency = 0.35 }
	)

	part(
		folder,
		"ScaffoldTarp",
		Vector3.new(body.Size.X * 0.55, 0.12, body.Size.Z * 0.55),
		CFrame.new(body.Position.X, topY + 0.2, body.Position.Z),
		safetyYellow,
		Enum.Material.Fabric,
		{ collide = false, castShadow = false, transparency = 0.25 }
	)
end

function BuildingVisualFactory.playBirthEffect(model: Model)
	local body = model:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		return
	end
	if body.Size.Y < 3.5 or body.Size.X < 3.2 then
		return
	end
	local old = model:FindFirstChild("BirthScaffold")
	if old then
		old:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "BirthScaffold"
	folder.Parent = model

	local safetyYellow = Color3.fromRGB(235, 188, 48)
	local wood = Color3.fromRGB(148, 118, 78)
	local tarpBlue = Color3.fromRGB(70, 110, 160)
	local halfX = body.Size.X * 0.48
	local halfZ = body.Size.Z * 0.48
	local topY = body.Position.Y + body.Size.Y * 0.5
	local midY = body.Position.Y
	local poleH = math.clamp(body.Size.Y * 0.7, 2.8, 12)
	local opts = { collide = false, castShadow = false, transparency = 0.08 }

	-- Hide finished mass briefly so scaffold reads as "under construction"
	local hidden: { { part: BasePart, transparency: number } } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child.Name ~= "OccupancyStrip" then
			table.insert(hidden, { part = child, transparency = child.Transparency })
			child.Transparency = math.max(child.Transparency, 0.82)
		end
	end

	for _, corner in
		{
			Vector3.new(halfX, 0, halfZ),
			Vector3.new(-halfX, 0, halfZ),
			Vector3.new(halfX, 0, -halfZ),
			Vector3.new(-halfX, 0, -halfZ),
		}
	do
		part(
			folder,
			"BirthPole",
			Vector3.new(0.26, poleH, 0.26),
			CFrame.new(body.Position.X + corner.X, midY, body.Position.Z + corner.Z),
			safetyYellow,
			Enum.Material.Metal,
			opts
		)
	end
	part(
		folder,
		"BirthDeck",
		Vector3.new(body.Size.X * 0.88, 0.28, body.Size.Z * 0.88),
		CFrame.new(body.Position.X, midY + poleH * 0.15, body.Position.Z),
		wood,
		Enum.Material.Wood,
		{ collide = false, castShadow = false, transparency = 0.2 }
	)
	part(
		folder,
		"BirthTarp",
		Vector3.new(body.Size.X * 0.7, body.Size.Y * 0.55, 0.12),
		CFrame.new(body.Position.X, midY + body.Size.Y * 0.05, body.Position.Z + halfZ * 0.92),
		tarpBlue,
		Enum.Material.Fabric,
		{ collide = false, castShadow = false, transparency = 0.18 }
	)
	part(
		folder,
		"BirthRoof",
		Vector3.new(body.Size.X * 0.6, 0.12, body.Size.Z * 0.6),
		CFrame.new(body.Position.X, topY + 0.15, body.Position.Z),
		safetyYellow,
		Enum.Material.Fabric,
		{ collide = false, castShadow = false, transparency = 0.3 }
	)

	local dustHost = part(
		folder,
		"BirthDustHost",
		Vector3.new(0.4, 0.4, 0.4),
		CFrame.new(body.Position.X, body.Position.Y - body.Size.Y * 0.35, body.Position.Z),
		Color3.fromRGB(180, 170, 150),
		Enum.Material.SmoothPlastic,
		{ collide = false, castShadow = false, transparency = 1 }
	)
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "BirthDust"
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 178, 155))
	dust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1.4),
	})
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(0.4, 0.8)
	dust.Speed = NumberRange.new(1.5, 4)
	dust.SpreadAngle = Vector2.new(50, 50)
	dust.Acceleration = Vector3.new(0, 3, 0)
	dust.Rate = 0
	dust.Enabled = false
	dust.Parent = dustHost
	dust:Emit(16)

	task.delay(1.35, function()
		if not model.Parent then
			return
		end
		for _, entry in hidden do
			if entry.part.Parent then
				entry.part.Transparency = entry.transparency
			end
		end
		local scaffold = model:FindFirstChild("BirthScaffold")
		if scaffold then
			scaffold:Destroy()
		end
	end)
end

local function attachOccupancyStrip(model: Model, data: Types.BuildingData)
	local old = model:FindFirstChild("OccupancyStrip")
	if old then
		old:Destroy()
	end
	local body = model:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		return
	end
	if data.status == "Abandoned" or body.Size.X < 3.5 then
		return
	end
	local cap = math.max(1, data.capacity)
	local fill = math.clamp(data.occupied / cap, 0, 1)
	local stripColor = if fill < 0.15
		then Color3.fromRGB(230, 150, 70)
		elseif fill < 0.7 then Color3.fromRGB(90, 190, 150)
		else Color3.fromRGB(40, 180, 140)
	local width = math.max(0.4, body.Size.X * 0.72 * math.max(0.12, fill))
	part(
		model,
		"OccupancyStrip",
		Vector3.new(width, 0.14, 0.22),
		CFrame.new(body.Position.X, body.Position.Y + body.Size.Y * 0.5 + 0.12, body.Position.Z + body.Size.Z * 0.42),
		stripColor,
		Enum.Material.Neon,
		{ collide = false, castShadow = false, transparency = 0.15 }
	)
end

function BuildingVisualFactory.updateStatus(model: Model, data: Types.BuildingData)
	local u = data.utilities
	model:SetAttribute("PowerOut", u and not u.powerSupplied)
	model:SetAttribute("WaterOut", u and not u.waterSupplied)
	model:SetAttribute("SewageOut", u and not u.sewageCollected)
	model:SetAttribute("Occupied", data.occupied)
	model:SetAttribute("Capacity", data.capacity)
	model:SetAttribute("LandValue", data.landValue)
	model:SetAttribute("PollutionScore", data.pollutionScore or 0)
	model:SetAttribute("Status", data.status)
	model:SetAttribute("Level", data.level)
	model:SetAttribute("Stage", BuildingDefs.stageLabel(data.level, data.status, data.upgradeProgress))
	BuildingVisualFactory.attachStatusIndicator(model, data.status)
	attachUpgradeScaffold(model, data)
	attachOccupancyStrip(model, data)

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
