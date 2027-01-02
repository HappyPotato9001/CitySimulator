--!strict
--[[
	Procedural Roblox BasePart builders for trains, halts, track segments, and
	level crossings. Respects RailModelRules Part ceilings and uses built-in
	materials only (zero invented Asset/SoundIds).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)

local RailModelKit = {}

local DARK_METAL = Color3.fromRGB(36, 42, 48)
local STEEL = Color3.fromRGB(118, 130, 140)
local GLASS = Color3.fromRGB(27, 54, 68)
local WINDOW_GLASS = Color3.fromRGB(24, 40, 56)
local CONCRETE = Color3.fromRGB(136, 139, 135)
local BALLAST = Color3.fromRGB(102, 98, 92)
local SLEEPER = Color3.fromRGB(108, 110, 108)
local WARM_LAMP = Color3.fromRGB(255, 248, 225)
local TAIL_LAMP = Color3.fromRGB(215, 48, 42)
local AMBER_LED = Color3.fromRGB(245, 178, 56)

local GEO = RailModelRules.TRACK_GEOMETRY

local function toColor3(rgb: RailModelRules.Rgb): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	collidable: boolean?,
	shape: ("Wedge" | "Cylinder")?
): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		if shape == "Cylinder" then
			block.Shape = Enum.PartType.Cylinder
		end
		p = block
	end
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = collidable == true
	p.CanTouch = false
	p.CanQuery = collidable == true
	p.Parent = parent
	return p
end

-- Paint directly onto existing side panels so markings do not add physical parts.
local function sideCanvas(panel: BasePart, side: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BodyMarkings"
	gui.Face = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right
	gui.CanvasSize = Vector2.new(512, 128)
	gui.LightInfluence = 1
	gui.MaxDistance = 140
	gui.Parent = panel
	return gui
end

local function paintRect(gui: SurfaceGui, x: number, y: number, w: number, h: number, color: Color3)
	local band = Instance.new("Frame")
	band.BorderSizePixel = 0
	band.Position = UDim2.fromScale(x, y)
	band.Size = UDim2.fromScale(w, h)
	band.BackgroundColor3 = color
	band.Parent = gui
end

local function resolveTier(tier: RailModelRules.QualityTier?): RailModelRules.QualityTier
	if tier == "Far" or tier == "Low" or tier == "Medium" or tier == "High" then
		return tier
	end
	return "Medium"
end

local function addStopMarker(
	add: (string, Vector3, CFrame, Color3, Enum.Material, boolean?) -> BasePart,
	x: number,
	z: number,
	stripeCol: Color3
)
	add("StopMarkerPost", Vector3.new(0.24, 3.4, 0.24), CFrame.new(x, 3.7, z), DARK_METAL, Enum.Material.Metal, false)
	local sign = add(
		"StopMarkerSign",
		Vector3.new(1.5, 1.5, 0.18),
		CFrame.new(x, 5.4, z) * CFrame.Angles(0, 0, math.rad(45)),
		WARM_LAMP,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 40
		sg.MaxDistance = 120
		sg.Parent = sign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = stripeCol
		lbl.BackgroundTransparency = 0.1
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = WARM_LAMP
		lbl.Text = "2C\nSTOP"
		lbl.Parent = sg
	end
end

local function addHeadlampLights(part: BasePart, enabled: boolean?)
	local beam = Instance.new("SpotLight")
	beam.Name = "HeadlightBeam"
	beam.Face = Enum.NormalId.Front
	beam.Color = WARM_LAMP
	beam.Brightness = 2.8
	beam.Range = 64
	beam.Angle = 52
	beam.Shadows = false
	beam.Enabled = if enabled ~= nil then enabled else true
	beam.Parent = part
end

type StyleSpec = {
	bodyH: number,
	bodyY: number,
	topY: number,
	winBot: number,
	winTop: number,
	winH: number,
	winY: number,
	shellLength: number,
}

local function getStyleSpec(style: RailModelRules.TrainStyle): StyleSpec
	local bodyH = if style == "Express" then 11.4 elseif style == "Subway" then 12.0 else 12.6
	local bodyY = -4.25 + bodyH * 0.5
	local topY = bodyY + bodyH * 0.5
	local winBot = if style == "Commuter" then 0.15 else 0.10
	local winTop = if style == "Express" then 1.40 elseif style == "Subway" then 1.85 else 2.20
	local shellLength = if style == "Express" then 18.0 elseif style == "Subway" then 20.4 else 21.6
	return {
		bodyH = bodyH,
		bodyY = bodyY,
		topY = topY,
		winBot = winBot,
		winTop = winTop,
		winH = winTop - winBot,
		winY = (winBot + winTop) * 0.5,
		shellLength = shellLength,
	}
end

local function paintWorldBand(
	gui: SurfaceGui,
	partY: number,
	partH: number,
	worldBot: number,
	worldTop: number,
	color: Color3
)
	local topEdge = partY + partH * 0.5
	local botEdge = partY - partH * 0.5
	local clampedTop = math.min(topEdge, worldTop)
	local clampedBot = math.max(botEdge, worldBot)
	if clampedTop <= clampedBot then
		return
	end
	local y0 = (topEdge - clampedTop) / partH
	local h = (clampedTop - clampedBot) / partH
	paintRect(gui, 0, y0, 1, h, color)
end

-- Paint identical world-Y livery stripes on rectangular side parts (never on WedgeParts).
local function paintStyleStripes(
	part: BasePart,
	side: number,
	style: RailModelRules.TrainStyle,
	partY: number,
	partH: number,
	bodyCol: Color3,
	stripeCol: Color3,
	accentCol: Color3,
	topY: number
)
	local parent = part.Parent
	local id = if parent then parent:GetAttribute("TrainModelId") else nil
	local design = if id then RailModelRules.getTrainModel(id) else nil
	local gui = sideCanvas(part, side)
	if design then
		paintWorldBand(gui, partY, partH, -4.25, -0.72, toColor3(design.lowerColor))
		if design.id == "N700S_Supreme" then
			-- Three cobalt-blue horizontal side stripes (1 thick + 2 thin)
			paintWorldBand(gui, partY, partH, -0.92, -0.42, stripeCol)
			paintWorldBand(gui, partY, partH, -1.22, -1.04, stripeCol)
			paintWorldBand(gui, partY, partH, -1.54, -1.36, stripeCol)
			return
		elseif design.noseStyle == "LongNeedleNose" then
			paintWorldBand(gui, partY, partH, -0.94, -0.52, stripeCol)
			return
		elseif design.id == "E259_Airport" then
			paintWorldBand(gui, partY, partH, topY - 0.56, topY, stripeCol)
			paintWorldBand(gui, partY, partH, -0.92, -0.60, stripeCol)
			return
		elseif design.id == "E353_Alpine" then
			paintWorldBand(gui, partY, partH, -0.92, -0.50, stripeCol)
			paintWorldBand(gui, partY, partH, -1.12, -0.94, accentCol)
			return
		elseif design.id == "E235_Yamanote" then
			paintWorldBand(gui, partY, partH, topY - 0.52, topY - 0.14, stripeCol)
			if string.sub(part.Name, 1, 4) == "Door" then
				paintRect(gui, 0, 0, 1, 1, stripeCol)
			end
			return
		elseif design.id == "E235_Yokosuka" then
			paintWorldBand(gui, partY, partH, -0.82, -0.48, stripeCol)
			paintWorldBand(gui, partY, partH, -1.28, -0.82, accentCol)
			paintWorldBand(gui, partY, partH, -1.66, -1.28, stripeCol)
			paintWorldBand(gui, partY, partH, topY - 0.52, topY - 0.18, stripeCol)
			return
		elseif design.id == "Series323_Loop" then
			if string.sub(part.Name, 1, 4) == "Door" then
				paintRect(gui, 0, 0, 0.08, 1, stripeCol)
				paintRect(gui, 0.92, 0, 0.08, 1, stripeCol)
			end
			paintWorldBand(gui, partY, partH, -1.10, -0.54, stripeCol)
			paintWorldBand(gui, partY, partH, -1.36, -1.10, accentCol)
			paintWorldBand(gui, partY, partH, topY - 0.52, topY - 0.18, stripeCol)
			return
		end
	end
	if style == "Express" then
		paintWorldBand(gui, partY, partH, -1.00, -0.45, stripeCol)
		paintWorldBand(gui, partY, partH, -1.42, -1.20, stripeCol)
		paintWorldBand(gui, partY, partH, topY - 0.34, topY - 0.14, stripeCol)
	elseif style == "Subway" then
		paintWorldBand(gui, partY, partH, topY - 1.05, topY - 0.30, stripeCol)
		paintWorldBand(gui, partY, partH, topY - 0.72, topY - 0.58, bodyCol)
	else
		paintWorldBand(gui, partY, partH, -1.15, -0.55, stripeCol)
		paintWorldBand(gui, partY, partH, -1.32, -1.18, accentCol)
		paintWorldBand(gui, partY, partH, topY - 0.52, topY - 0.18, stripeCol)
	end
end

local function paintDoorLeafVisibility(doorPart: BasePart, side: number, leafSign: number, stripeCol: Color3)
	local gui = doorPart:FindFirstChild("BodyMarkings") :: SurfaceGui?
	if not gui then
		gui = sideCanvas(doorPart, side)
	end
	if not gui then
		return
	end
	local safetyYellow = Color3.fromRGB(246, 204, 42)
	local openGreen = Color3.fromRGB(58, 224, 118)
	local glassOutline = Color3.fromRGB(28, 38, 52)
	local meetingAtZero = (side * leafSign) < 0
	-- Crisp outer door frame + center meeting seam so every bi-parting leaf stands out clearly
	paintRect(gui, 0, 0, 0.05, 1, DARK_METAL)
	paintRect(gui, 0.95, 0, 0.05, 1, DARK_METAL)
	paintRect(gui, 0, 0, 1, 0.04, DARK_METAL)
	paintRect(gui, 0, 0.96, 1, 0.04, DARK_METAL)
	paintRect(gui, if meetingAtZero then 0.05 else 0.85, 0.04, 0.10, 0.92, safetyYellow)
	paintRect(gui, if meetingAtZero then 0 else 0.95, 0, 0.05, 1, DARK_METAL)
	-- Single framed door-leaf window
	paintRect(gui, 0.18, 0.14, 0.64, 0.38, glassOutline)
	paintRect(gui, 0.22, 0.17, 0.56, 0.32, WINDOW_GLASS)
	-- Top alignment header bar + bottom safety-yellow threshold
	paintRect(gui, 0.18, 0.04, 0.64, 0.05, openGreen)
	paintRect(gui, 0.05, 0.90, 0.90, 0.06, safetyYellow)
	-- Subtle brushed-steel vertical depth gradient
	local sheen = Instance.new("Frame")
	sheen.BorderSizePixel = 0
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	sheen.BackgroundTransparency = 0.90
	sheen.Parent = gui
	local sheenGrad = Instance.new("UIGradient")
	sheenGrad.Transparency = NumberSequence.new(0.84, 0.96)
	sheenGrad.Rotation = 90
	sheenGrad.Parent = sheen
	-- Subtle accent bar tying into livery + inner waist highlight
	paintRect(gui, 0.16, 0.56, 0.68, 0.04, stripeCol)
	paintRect(gui, 0.10, 0.61, 0.80, 0.02, Color3.fromRGB(210, 218, 224))
end

local function addRoofCantrails(
	add: (
		string,
		Vector3,
		CFrame,
		Color3,
		Enum.Material,
		("Wedge" | "Cylinder")?
	) -> BasePart,
	roofHalfW: number,
	chamferW: number,
	chamferH: number,
	topY: number,
	centerZ: number,
	length: number,
	color: Color3,
	mat: Enum.Material
)
	add(
		"RoofCantL",
		Vector3.new(length, chamferH, chamferW),
		CFrame.new(-(roofHalfW + chamferW * 0.5), topY + chamferH * 0.5, centerZ) * CFrame.Angles(0, math.pi / 2, 0),
		color,
		mat,
		"Wedge"
	)
	add(
		"RoofCantR",
		Vector3.new(length, chamferH, chamferW),
		CFrame.new(roofHalfW + chamferW * 0.5, topY + chamferH * 0.5, centerZ) * CFrame.Angles(0, -math.pi / 2, 0),
		color,
		mat,
		"Wedge"
	)
end

local function paintWindowRow(
	part: BasePart,
	side: number,
	paneCount: number,
	isHollow: boolean,
	style: RailModelRules.TrainStyle?
)
	local gui = sideCanvas(part, side)
	gui.Name = "WindowMullions"
	local cornerRadius = if style == "Express"
		then UDim.new(0.28, 0)
		elseif style == "Commuter" or style == "Subway" then UDim.new(0.10, 0)
		else UDim.new(0.16, 0)
	local frameW = 0.028
	local span = (1 - frameW * (paneCount + 1)) / paneCount
	for idx = 0, paneCount do
		local x = idx * (span + frameW)
		paintRect(gui, x, 0, frameW, 1, DARK_METAL)
		if idx < paneCount then
			local pane = Instance.new("Frame")
			pane.BorderSizePixel = 0
			pane.Position = UDim2.fromScale(x + frameW + 0.005, 0.11)
			pane.Size = UDim2.fromScale(math.max(0.02, span - 0.010), 0.78)
			pane.BackgroundColor3 = if isHollow then Color3.fromRGB(28, 44, 62) else Color3.fromRGB(228, 214, 186)
			pane.BackgroundTransparency = if isHollow then 0.92 else 0.72
			pane.Parent = gui

			local corner = Instance.new("UICorner")
			corner.CornerRadius = cornerRadius
			corner.Parent = pane

			local gasket = Instance.new("UIStroke")
			gasket.Color = DARK_METAL
			gasket.Thickness = 2
			gasket.Parent = pane

			local sheen = Instance.new("Frame")
			sheen.BorderSizePixel = 0
			sheen.Size = UDim2.fromScale(1, 0.36)
			sheen.BackgroundColor3 = Color3.fromRGB(205, 228, 250)
			sheen.BackgroundTransparency = 0.80
			sheen.Parent = pane
			local grad = Instance.new("UIGradient")
			grad.Transparency = NumberSequence.new(0, 1)
			grad.Rotation = 90
			grad.Parent = sheen

			if not isHollow then
				paintRect(
					gui,
					x + frameW + 0.01,
					0.11,
					math.max(0.02, span - 0.02),
					0.06,
					Color3.fromRGB(255, 246, 218)
				)
				paintRect(gui, x + frameW + 0.01, 0.68, math.max(0.02, span - 0.02), 0.18, Color3.fromRGB(48, 56, 70))
			else
				paintRect(gui, x + frameW + 0.01, 0.11, math.max(0.02, span - 0.02), 0.07, Color3.fromRGB(16, 26, 38))
			end
		end
	end
	paintRect(gui, 0, 0, 1, 0.10, DARK_METAL)
	paintRect(gui, 0, 0.88, 1, 0.03, STEEL)
	paintRect(gui, 0, 0.91, 1, 0.09, DARK_METAL)
end

local function paintBogieDetail(bogie: BasePart)
	for _, side in { -1, 1 } do
		local gui = sideCanvas(bogie, side)
		gui.Name = "BogieDetail"
		gui.CanvasSize = Vector2.new(256, 96)
		gui.MaxDistance = 110
		paintRect(gui, 0.06, 0.18, 0.88, 0.24, STEEL)
		paintRect(gui, 0.36, 0.12, 0.28, 0.68, Color3.fromRGB(64, 72, 82))
		for _, sx in { 0.41, 0.53 } do
			for coil = 0, 2 do
				paintRect(gui, sx, 0.24 + coil * 0.18, 0.06, 0.09, STEEL)
			end
		end
		for _, hx in { 0.18, 0.72 } do
			local hub = Instance.new("Frame")
			hub.Size = UDim2.fromOffset(30, 30)
			hub.AnchorPoint = Vector2.new(0.5, 0.5)
			hub.Position = UDim2.fromScale(hx + 0.05, 0.58)
			hub.BackgroundColor3 = Color3.fromRGB(78, 86, 96)
			hub.BorderSizePixel = 0
			hub.Parent = gui
			local c = Instance.new("UICorner")
			c.CornerRadius = UDim.new(0.5, 0)
			c.Parent = hub
			local ring = Instance.new("UIStroke")
			ring.Color = DARK_METAL
			ring.Thickness = 2
			ring.Parent = hub
		end
	end
end

local function paintWheelFace(wheel: BasePart)
	for _, side in { -1, 1 } do
		local gui = sideCanvas(wheel, side)
		gui.Name = "WheelFace"
		gui.CanvasSize = Vector2.new(128, 128)
		gui.MaxDistance = 110
		local rim = Instance.new("Frame")
		rim.Size = UDim2.fromScale(0.96, 0.96)
		rim.Position = UDim2.fromScale(0.02, 0.02)
		rim.BackgroundColor3 = DARK_METAL
		rim.BorderSizePixel = 0
		rim.Parent = gui
		local rimCorner = Instance.new("UICorner")
		rimCorner.CornerRadius = UDim.new(0.5, 0)
		rimCorner.Parent = rim
		local flange = Instance.new("UIStroke")
		flange.Color = Color3.fromRGB(196, 206, 214)
		flange.Thickness = 5
		flange.Parent = rim

		local disc = Instance.new("Frame")
		disc.Size = UDim2.fromScale(0.68, 0.68)
		disc.Position = UDim2.fromScale(0.16, 0.16)
		disc.BackgroundColor3 = STEEL
		disc.BorderSizePixel = 0
		disc.Parent = rim
		local discCorner = Instance.new("UICorner")
		discCorner.CornerRadius = UDim.new(0.5, 0)
		discCorner.Parent = disc

		paintRect(gui, 0.45, 0.16, 0.10, 0.68, DARK_METAL)
		paintRect(gui, 0.16, 0.45, 0.68, 0.10, DARK_METAL)
		local mark = Instance.new("Frame")
		mark.Size = UDim2.fromScale(0.16, 0.16)
		mark.Position = UDim2.fromScale(0.66, 0.22)
		mark.BackgroundColor3 = Color3.fromRGB(224, 184, 72)
		mark.BorderSizePixel = 0
		mark.Parent = gui
		local markCorner = Instance.new("UICorner")
		markCorner.CornerRadius = UDim.new(0.5, 0)
		markCorner.Parent = mark

		local hub = Instance.new("Frame")
		hub.Size = UDim2.fromScale(0.28, 0.28)
		hub.Position = UDim2.fromScale(0.36, 0.36)
		hub.BackgroundColor3 = Color3.fromRGB(54, 60, 68)
		hub.BorderSizePixel = 0
		hub.Parent = gui
		local hubCorner = Instance.new("UICorner")
		hubCorner.CornerRadius = UDim.new(0.5, 0)
		hubCorner.Parent = hub
	end
end

local function addBogieWithWheels(
	add: (
		string,
		Vector3,
		CFrame,
		Color3,
		Enum.Material,
		("Wedge" | "Cylinder")?
	) -> BasePart,
	tier: RailModelRules.QualityTier,
	bogieZ: number,
	axleOffset: number
)
	local bogie =
		add("Bogie", Vector3.new(3.4, 0.56, 3.3), CFrame.new(0, -4.18, bogieZ), DARK_METAL, Enum.Material.Metal)
	if tier == "Medium" or tier == "High" then
		paintBogieDetail(bogie)
	end
	if tier == "Low" or tier == "Medium" or tier == "High" then
		for _, axle in { -axleOffset, axleOffset } do
			local w = add(
				"Wheelset",
				Vector3.new(4.75, 1.44, 1.44),
				CFrame.new(0, -4.33, bogieZ + axle),
				STEEL,
				Enum.Material.Metal,
				"Cylinder"
			)
			w:SetAttribute("BaseY", -4.33)
			w:SetAttribute("BaseZ", bogieZ + axle)
			paintWheelFace(w)
		end
	end
end

local function paintWindscreenGlare(wind: BasePart)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "GlassGlare"
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(256, 128)
	gui.LightInfluence = 1
	gui.MaxDistance = 140
	gui.Parent = wind

	local glare = Instance.new("Frame")
	glare.BorderSizePixel = 0
	glare.Size = UDim2.fromScale(1, 0.45)
	glare.BackgroundColor3 = Color3.fromRGB(205, 228, 252)
	glare.BackgroundTransparency = 0.72
	glare.Parent = gui
	local grad = Instance.new("UIGradient")
	grad.Transparency = NumberSequence.new(0, 1)
	grad.Rotation = 105
	grad.Parent = glare

	-- Upper tinted cab sun-shield band
	local sunShield = Instance.new("Frame")
	sunShield.BorderSizePixel = 0
	sunShield.Size = UDim2.fromScale(1, 0.22)
	sunShield.BackgroundColor3 = Color3.fromRGB(16, 28, 42)
	sunShield.BackgroundTransparency = 0.45
	sunShield.Parent = gui
	local ssGrad = Instance.new("UIGradient")
	ssGrad.Transparency = NumberSequence.new(0.25, 1)
	ssGrad.Rotation = 90
	ssGrad.Parent = sunShield

	-- Crisp bezel outline + wiper blades and pivot bosses near lower bezel
	paintRect(gui, 0, 0, 1, 0.04, DARK_METAL)
	paintRect(gui, 0, 0.96, 1, 0.04, DARK_METAL)
	paintRect(gui, 0.16, 0.84, 0.22, 0.05, DARK_METAL)
	paintRect(gui, 0.14, 0.86, 0.04, 0.08, DARK_METAL)
	paintRect(gui, 0.60, 0.84, 0.22, 0.05, DARK_METAL)
	paintRect(gui, 0.80, 0.86, 0.04, 0.08, DARK_METAL)
end

local function paintStyleBadges(
	part: BasePart,
	side: number,
	style: RailModelRules.TrainStyle,
	badgeText: string,
	stripeCol: Color3,
	bodyCol: Color3
)
	local gui = part:FindFirstChild("BodyMarkings") :: SurfaceGui?
	if not gui then
		gui = sideCanvas(part, side)
	end
	if not gui then
		return
	end
	if style == "Express" then
		local crest = Instance.new("TextLabel")
		crest.Size = UDim2.fromScale(0.38, 0.22)
		crest.Position = UDim2.fromScale(if side == -1 then 0.54 else 0.08, 0.18)
		crest.BackgroundColor3 = Color3.fromRGB(18, 36, 84)
		crest.BackgroundTransparency = 0.08
		crest.BorderSizePixel = 0
		crest.Font = Enum.Font.GothamBold
		crest.TextScaled = true
		crest.TextColor3 = Color3.fromRGB(242, 198, 72)
		crest.Text = badgeText
		crest.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.25, 0)
		corner.Parent = crest
		local trim = Instance.new("UIStroke")
		trim.Color = Color3.fromRGB(242, 198, 72)
		trim.Thickness = 1.5
		trim.Transparency = 0.25
		trim.Parent = crest
	elseif style == "Subway" then
		local plate = Instance.new("TextLabel")
		plate.Size = UDim2.fromScale(0.26, 0.14)
		plate.Position = UDim2.fromScale(0.37, 0.68)
		plate.BackgroundColor3 = stripeCol
		plate.BackgroundTransparency = 0.1
		plate.BorderSizePixel = 0
		plate.Font = Enum.Font.GothamBold
		plate.TextScaled = true
		plate.TextColor3 = DARK_METAL
		plate.Text = badgeText
		plate.Parent = gui
		local trim = Instance.new("UIStroke")
		trim.Color = Color3.fromRGB(242, 244, 248)
		trim.Thickness = 1.2
		trim.Transparency = 0.3
		trim.Parent = plate
	else
		local plate = Instance.new("TextLabel")
		plate.Size = UDim2.fromScale(0.28, 0.14)
		plate.Position = UDim2.fromScale(0.36, 0.68)
		plate.BackgroundColor3 = DARK_METAL
		plate.BackgroundTransparency = 0.15
		plate.BorderSizePixel = 0
		plate.Font = Enum.Font.GothamBold
		plate.TextScaled = true
		plate.TextColor3 = bodyCol
		plate.Text = badgeText
		plate.Parent = gui
		local trim = Instance.new("UIStroke")
		trim.Color = stripeCol
		trim.Thickness = 1.2
		trim.Transparency = 0.25
		trim.Parent = plate
	end
end

local function paintSubwayPorthole(panelPart: BasePart, side: number)
	local gui = panelPart:FindFirstChild("BodyMarkings") :: SurfaceGui?
	if not gui then
		gui = sideCanvas(panelPart, side)
	end
	if not gui then
		return
	end
	local rim = Instance.new("Frame")
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.30)
	rim.Size = UDim2.fromOffset(48, 48)
	rim.BackgroundColor3 = Color3.fromRGB(24, 40, 56)
	rim.BorderSizePixel = 0
	rim.Parent = gui
	local curve = Instance.new("UICorner")
	curve.CornerRadius = UDim.new(0.5, 0)
	curve.Parent = rim
	local seal = Instance.new("UIStroke")
	seal.Color = STEEL
	seal.Thickness = 3
	seal.Parent = rim
end

type TrainModel = RailModelRules.TrainModel
type AddCarPart = (string, Vector3, CFrame, Color3, Enum.Material, ("Wedge" | "Cylinder")?) -> BasePart

local function passengerModel(style: RailModelRules.TrainStyle?, id: string?): TrainModel?
	if style == "Subway" or style == "Freight" then
		return nil
	end
	return RailModelRules.getTrainModel(id or (if style == "Express" then "N700S_Supreme" else nil))
end

-- Distances are measured outward from the saloon end. Reusing this frame on
-- the tail keeps the paint and windscreen pitch mirrored at either cab.
local function fleetCab(add: AddCarPart, frame: CFrame, design: TrainModel, spec: StyleSpec, tail: boolean): CFrame
	local nose = design.noseStyle
	local style: RailModelRules.TrainStyle = if design.category == "Commuter" then "Commuter" else "Express"
	local upper, lower = toColor3(design.bodyColor), toColor3(design.lowerColor)
	local stripe, accent, mask =
		toColor3(design.stripePrimary), toColor3(design.stripeSecondary), toColor3(design.maskColor)
	local mat = Enum.Material.SmoothPlastic
	local face: CFrame
	local lampY = -1.3
	local lampX = 3.0
	if nose == "FlatCommuter" then
		local cabNose =
			add("CabNose", Vector3.new(8.55, spec.bodyH, 1.65), frame * CFrame.new(0, spec.bodyY, -0.825), stripe, mat)
		if design.id == "E235_Yokosuka" then
			local frontBand = sideCanvas(cabNose, 1)
			frontBand.Face = Enum.NormalId.Front
			paintRect(frontBand, 0, 0.74, 1, 0.26, accent)
		end
		for _, side in { -1, 1 } do
			paintStyleStripes(cabNose, side, style, spec.bodyY, spec.bodyH, upper, stripe, accent, spec.topY)
		end
		face = frame * CFrame.new(0, spec.bodyY, -1.72)
		add("FrontGlassMask", Vector3.new(7.85, spec.bodyH - 0.75, 0.16), face, mask, mat)
		lampY = 2.88
	elseif nose == "SlopedCommuter" or nose == "ExpressCab" then
		local limited = nose == "ExpressCab"
		local length = if limited then 4.2 else 1.9
		local height = if limited then 4.6 else 3.5
		local joint = spec.topY - height
		local lowerHeight = joint + 4.25
		local lowerY = -4.25 + lowerHeight / 2
		local bottom = add(
			"CabApron",
			Vector3.new(8.48, lowerHeight, length),
			frame * CFrame.new(0, lowerY, -length / 2),
			lower,
			mat
		)
		local panel = sideCanvas(bottom, 1)
		panel.Face = Enum.NormalId.Front
		paintRect(
			panel,
			0,
			if design.id == "E259_Airport" then 0.08 else 0.12,
			1,
			if design.id == "E259_Airport" then 0.62 else 0.22,
			stripe
		)
		for _, side in { -1, 1 } do
			paintStyleStripes(bottom, side, style, lowerY, lowerHeight, upper, stripe, accent, spec.topY)
		end
		add(
			"CabBrow",
			Vector3.new(8.48, height, length),
			frame * CFrame.new(0, joint + height / 2, -length / 2),
			if limited then mask else Color3.fromRGB(246, 247, 248),
			mat,
			"Wedge"
		)
		face = frame * CFrame.new(0, joint + height / 2, -length / 2) * CFrame.Angles(math.atan2(length, height), 0, 0)
		add(
			"FrontGlassMask",
			Vector3.new(8.12, if limited then 3.25 else 2.9, 0.14),
			face * CFrame.new(0, 0, -0.06),
			mask,
			mat
		)
		lampY = if design.id == "Series323_Loop" then 1.25 else -1.18
		if design.id == "E353_Alpine" then
			lampX = 3.64
			lampY = 0
		end
	else
		local needle = nose == "LongNeedleNose"
		local cowlLength = if needle then 4.8 else 3.9
		local billLength = if needle then 5.8 else 3.8
		local joint = -1.20
		local height = spec.topY - joint
		local cabLower = add(
			"CabLower",
			Vector3.new(8.52, 3.05, cowlLength),
			frame * CFrame.new(0, -2.725, -cowlLength / 2),
			lower,
			mat
		)
		for _, side in { -1, 1 } do
			paintStyleStripes(cabLower, side, style, -2.725, 3.05, upper, stripe, accent, spec.topY)
		end
		add(
			"CabCowl",
			Vector3.new(8.48, height, cowlLength),
			frame * CFrame.new(0, joint + height / 2, -cowlLength / 2),
			upper,
			mat,
			"Wedge"
		)
		if needle then
			add(
				"NoseBase",
				Vector3.new(7.2, 1.90, billLength),
				frame * CFrame.new(0, -3.30, -cowlLength - billLength / 2),
				lower,
				mat,
				"Wedge"
			)
			add(
				"NeedleCap",
				Vector3.new(6.2, 2.85, billLength - 0.2),
				frame * CFrame.new(0, -2.675, -cowlLength - (billLength - 0.2) / 2),
				upper,
				mat,
				"Wedge"
			)
			add(
				"NoseTip",
				Vector3.new(1.35, 5.4, 1.35),
				frame * CFrame.new(0, -3.55, -cowlLength - billLength + 0.1) * CFrame.Angles(0, 0, math.rad(90)),
				lower,
				mat,
				"Cylinder"
			)
		else
			add(
				"NoseCone",
				Vector3.new(7.4, 2.55, billLength),
				frame * CFrame.new(0, -2.95, -cowlLength - billLength / 2),
				upper,
				mat,
				"Wedge"
			)
			add(
				"NoseTip",
				Vector3.new(1.55, 6.4, 1.55),
				frame * CFrame.new(0, -3.45, -cowlLength - billLength + 0.1) * CFrame.Angles(0, 0, math.rad(90)),
				lower,
				mat,
				"Cylinder"
			)
			for _, side in { -1, 1 } do
				add(
					"NoseWing",
					Vector3.new(3.6, 2.85, billLength),
					frame
						* CFrame.new(side * 2.05, -2.825, -cowlLength - billLength / 2)
						* CFrame.Angles(0, side * math.rad(6), 0),
					upper,
					mat,
					"Wedge"
				)
			end
		end
		face = frame
			* CFrame.new(0, joint + height / 2, -cowlLength / 2)
			* CFrame.Angles(math.atan2(cowlLength, height), 0, 0)
		lampY = -1.22
		lampX = 3.54
	end
	local flat = nose == "FlatCommuter"
	local glassCf = face * CFrame.new(0, if flat then 0.9 else 0, -0.18)
	local wind = add(
		if tail then "TailWindscreen" else "Windscreen",
		Vector3.new(if design.category == "Shinkansen" then 6.45 else 7.24, 2.30, 0.12),
		glassCf,
		mask,
		Enum.Material.Glass
	)
	wind.Reflectance = 0.16
	paintWindscreenGlare(wind)
	if design.id == "Series323_Loop" or design.id == "E259_Airport" then
		local divider = sideCanvas(wind, 1)
		divider.Face = Enum.NormalId.Front
		paintRect(divider, 0.39, 0, 0.025, 1, upper)
		paintRect(divider, 0.59, 0, 0.025, 1, upper)
	end
	for _, side in { -1, 1 } do
		local lamp = add(
			if tail then "TailLamp" else "Headlamp",
			if design.id == "E353_Alpine" then Vector3.new(0.26, 2.4, 0.13) else Vector3.new(0.93, 0.30, 0.16),
			face * CFrame.new(side * lampX, lampY, -0.25),
			if tail then TAIL_LAMP else WARM_LAMP,
			Enum.Material.Neon
		)
		lamp:SetAttribute("EndSign", if tail then 1 else -1)
		-- Keep SpotLight on both cabs for push-pull reversal, but start tail lamps disabled
		addHeadlampLights(lamp, not tail)
	end
	return face * CFrame.new(0, if flat then 2.88 else 1.40, -0.23)
end

function RailModelKit.buildPowerCar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	trainStyle: RailModelRules.TrainStyle?,
	trainModelId: string?
): (Model, number)
	local t = resolveTier(tier)
	local design = passengerModel(trainStyle, trainModelId)
	local style: RailModelRules.TrainStyle = if design
		then (if design.category == "Commuter" then "Commuter" else "Express")
		else trainStyle or "Commuter"
	local liv = RailModelRules.liveryForStyle(style, seed)
	local bodyCol, stripeCol, roofCol, accentCol =
		toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof), toColor3(liv.accent)
	if design then
		bodyCol = toColor3(design.bodyColor)
		stripeCol = toColor3(design.stripePrimary)
		accentCol = toColor3(design.stripeSecondary)
		roofCol = if design.id == "E259_Airport"
			then stripeCol
			elseif design.category == "Commuter" then Color3.fromRGB(145, 150, 151)
			else bodyCol
	end
	local bodyMat = if design
		then (if design.category == "Commuter" then Enum.Material.Metal else Enum.Material.SmoothPlastic)
		elseif
			liv.name == "LimeSilver"
			or liv.name == "SlateEmerald"
			or liv.name == "PearlTeal"
		then Enum.Material.Metal
		else Enum.Material.SmoothPlastic
	local spec = getStyleSpec(style)
	local bodyH, bodyY, topY = spec.bodyH, spec.bodyY, spec.topY
	local shellLength = spec.shellLength
	local skirtCol = if design and design.category ~= "Commuter"
		then toColor3(design.lowerColor)
		elseif style == "Express" then bodyCol
		else DARK_METAL

	local model = Instance.new("Model")
	model.Name = "RailPowerCar"
	model:SetAttribute("TrainStyle", style)
	model:SetAttribute("TrainModelId", if design then design.id else nil)
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local rearZ = shellLength * 0.5
	local frontZ = -shellLength * 0.5
	local rearExtLen = math.max(0.4, 12.2 - rearZ)
	local shell = add("Shell", Vector3.new(8.6, bodyH, shellLength), CFrame.new(0, bodyY, 0), bodyCol, bodyMat)
	model.PrimaryPart = shell
	model:SetAttribute("PrimaryOffsetY", bodyY)

	if t == "Far" then
		add(
			"Roof",
			Vector3.new(7.4, 0.5, shellLength - 0.4),
			CFrame.new(0, topY + 0.25, 0),
			roofCol,
			Enum.Material.SmoothPlastic
		)
		local noseLen = if design and design.noseStyle == "LongNeedleNose"
			then 10.2
			elseif style == "Express" then 7.5
			else 2.2
		add(
			"NoseFront",
			Vector3.new(8.4, bodyH - 0.6, noseLen),
			CFrame.new(0, bodyY - 0.3, frontZ - noseLen * 0.5),
			bodyCol,
			bodyMat,
			if style == "Express" then "Wedge" else nil
		)
		add(
			"RearBody",
			Vector3.new(8.6, bodyH, rearExtLen),
			CFrame.new(0, bodyY, rearZ + rearExtLen * 0.5),
			bodyCol,
			bodyMat
		)
		add("Stripe", Vector3.new(8.7, 0.55, shellLength), CFrame.new(0, -0.75, 0), stripeCol, Enum.Material.Metal)
		return model, count
	end

	local hasCantrails = (t == "Medium" or t == "High")
	add(
		"RoofCap",
		Vector3.new(if hasCantrails then 7.0 else 7.4, 0.5, 12.2 - frontZ - 0.4),
		CFrame.new(0, topY + 0.25, (frontZ + 12.2) * 0.5),
		roofCol,
		Enum.Material.SmoothPlastic
	)
	if hasCantrails then
		addRoofCantrails(add, 3.50, 0.80, 0.50, topY, (frontZ + 12.2) * 0.5, 12.2 - frontZ - 0.2, roofCol, bodyMat)
	end
	add(
		"Underframe",
		Vector3.new(7.2, 0.7, shellLength - 4.0),
		CFrame.new(0, -4.45, 0),
		DARK_METAL,
		Enum.Material.Metal
	)
	local rearBody = add(
		"RearBody",
		Vector3.new(8.6, bodyH, rearExtLen),
		CFrame.new(0, bodyY, rearZ + rearExtLen * 0.5),
		bodyCol,
		bodyMat
	)

	if t == "Medium" or t == "High" then
		local cabinLight = Instance.new("PointLight")
		cabinLight.Name = "CabinLight"
		cabinLight.Color = Color3.fromRGB(240, 236, 226)
		cabinLight.Range = 14
		cabinLight.Brightness = 0.26
		cabinLight.Shadows = false
		cabinLight.Parent = shell
	end

	for _, endSign in { -1, 1 } do
		addBogieWithWheels(add, t, endSign * 6.0, 1.10)
		if t == "Medium" or t == "High" then
			local hvacSize = if style == "Express"
				then Vector3.new(3.6, 0.24, 3.4)
				elseif style == "Subway" then Vector3.new(3.2, 0.32, 2.6)
				else Vector3.new(3.6, 0.45, 3.0)
			local hvacCol = if style == "Subway" then DARK_METAL else roofCol
			add("HvacPod", hvacSize, CFrame.new(0, topY + 0.58, endSign * 4.2), hvacCol, Enum.Material.Metal)
		end
	end

	-- Style-distinct, watertight sculpted front cab (-Z)
	local destCf: CFrame
	if design then
		destCf = fleetCab(add, CFrame.new(0, 0, frontZ), design, spec, false)
	else
		local noseLen = 2.4
		local browH = 2.6
		local browPitch = math.atan2(noseLen, browH)
		local cabNose = add(
			"CabNose",
			Vector3.new(8.56, bodyH - browH, noseLen),
			CFrame.new(0, -4.25 + (bodyH - browH) * 0.5, frontZ - noseLen * 0.5),
			bodyCol,
			bodyMat
		)
		for _, side in { -1, 1 } do
			paintStyleStripes(
				cabNose,
				side,
				style,
				-4.25 + (bodyH - browH) * 0.5,
				bodyH - browH,
				bodyCol,
				stripeCol,
				accentCol,
				topY
			)
		end
		add(
			"CabBrow",
			Vector3.new(8.56, browH, noseLen),
			CFrame.new(0, topY - browH * 0.5, frontZ - noseLen * 0.5),
			bodyCol,
			bodyMat,
			"Wedge"
		)
		local maskZ = frontZ - noseLen - 0.04
		add(
			"FrontGlassMask",
			Vector3.new(7.9, 2.7, 0.12),
			CFrame.new(0, -0.1, maskZ),
			DARK_METAL,
			Enum.Material.SmoothPlastic
		)
		local wind = add(
			"Windscreen",
			Vector3.new(7.4, 2.2, 0.12),
			CFrame.new(0, -0.1, maskZ - 0.06),
			WINDOW_GLASS,
			Enum.Material.Glass
		)
		wind.Reflectance = 0.22
		paintWindscreenGlare(wind)
		local cabGlass = sideCanvas(wind, 1)
		cabGlass.Face = Enum.NormalId.Front
		paintRect(cabGlass, 0.61, 0, 0.035, 1, bodyCol)
		paintRect(cabGlass, 0, 0.88, 1, 0.12, stripeCol)
		destCf = CFrame.new(0, topY - browH * 0.5, frontZ - noseLen * 0.5)
			* CFrame.Angles(browPitch, 0, 0)
			* CFrame.new(0, 0, -0.09)
		for _, side in { -1, 1 } do
			if t == "High" then
				add(
					"HeadlampBezel",
					Vector3.new(1.05, 0.64, 0.16),
					CFrame.new(side * 2.75, -2.65, maskZ - 0.01),
					DARK_METAL,
					Enum.Material.Metal
				)
			end
			local lamp = add(
				"Headlamp",
				Vector3.new(0.85, 0.48, 0.18),
				CFrame.new(side * 2.75, -2.65, maskZ - 0.04),
				WARM_LAMP,
				Enum.Material.Neon
			)
			lamp:SetAttribute("EndSign", -1)
			addHeadlampLights(lamp)
		end
		if t == "Medium" or t == "High" then
			for _, side in { -1, 1 } do
				local csw = add(
					"CabSideWindow",
					Vector3.new(0.08, spec.winH, 1.8),
					CFrame.new(side * 4.31, spec.winY, frontZ + 1.4),
					WINDOW_GLASS,
					Enum.Material.Glass
				)
				csw.Reflectance = 0.22
			end
		end
		if t == "High" then
			add(
				"NoseSkirt",
				Vector3.new(8.2, 0.50, 2.2),
				CFrame.new(0, -4.50, frontZ - 1.1),
				DARK_METAL,
				Enum.Material.Metal
			)
			add("Coupler", Vector3.new(1.2, 0.45, 1.0), CFrame.new(0, -4.35, maskZ - 0.4), STEEL, Enum.Material.Metal)
		end
	end

	if t == "Medium" or t == "High" then
		local board = add("DestBoard", Vector3.new(3.2, 0.45, 0.14), destCf, DARK_METAL, Enum.Material.SmoothPlastic)
		if design then
			local gui = sideCanvas(board, 1)
			gui.Name = "BoardGui"
			gui.Face = Enum.NormalId.Front
			local label = Instance.new("TextLabel")
			label.Name = "Text"
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.TextColor3 = AMBER_LED
			label.Text = design.destLabel
			label.Parent = gui
		end
	end
	if t == "High" then
		add(
			"RearTrim",
			Vector3.new(5.8, bodyH - 1.2, 0.24),
			CFrame.new(0, bodyY, 12.22),
			DARK_METAL,
			Enum.Material.Metal
		)
		if design and design.category == "Shinkansen" then
			add(
				"AeroPantograph",
				Vector3.new(3.2, 0.42, 4.4),
				CFrame.new(0, topY + 0.68, 3.8),
				roofCol,
				Enum.Material.SmoothPlastic,
				"Wedge"
			)
		else
			add(
				"CabAntenna",
				Vector3.new(0.22, 0.55, 0.95),
				CFrame.new(0, topY + 0.72, frontZ + 2.4),
				roofCol,
				Enum.Material.Metal
			)
		end
		for _, side in { -1, 1 } do
			add(
				"UnderEquip",
				Vector3.new(1.2, 0.85, 5.2),
				CFrame.new(side * 2.5, -4.55, 0),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	end

	local doorPositions = if style == "Express" then { 7.0 } else { -7.0, 7.0 }
	local doorWidth = if style == "Express" then 4.4 else 5.0
	local doorHeight = bodyH - 0.25
	local doorY = -4.25 + doorHeight * 0.5
	local doorMode = if style == "Express" then "Plug" else "Pocket"
	local doorContrastCol = Color3.fromRGB(220, 226, 234)

	for _, side in { -1, 1 } do
		paintStyleStripes(shell, side, style, bodyY, bodyH, bodyCol, stripeCol, accentCol, topY)
		local expectedFace = if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right
		local shellGui: SurfaceGui? = nil
		for _, ch in shell:GetChildren() do
			if ch:IsA("SurfaceGui") and ch.Face == expectedFace then
				shellGui = ch
				break
			end
		end
		paintStyleStripes(rearBody, side, style, bodyY, bodyH, bodyCol, stripeCol, accentCol, topY)
		if t == "Medium" or t == "High" then
			local badge = if design
				then string.split(design.displayName, " ")[1]
				elseif style == "Express" then "CAR 1"
				elseif style == "Subway" then "2101"
				else "E235 · 01"
			paintStyleBadges(shell, side, style, badge, stripeCol, bodyCol)
			if style == "Subway" then
				paintSubwayPorthole(rearBody, side)
			end
		end

		if t == "Medium" or t == "High" then
			add(
				"SideSkirt",
				Vector3.new(0.18, 0.50, 12.2 - frontZ),
				CFrame.new(side * 4.21, -4.50, (frontZ + 12.2) * 0.5),
				skirtCol,
				if style == "Express" then bodyMat else Enum.Material.Metal
			)
		end

		for _, doorZ in doorPositions do
			if shellGui then
				local uW = math.clamp((doorWidth - 0.15) / shellLength, 0.04, 0.4)
				local uCenter = 0.5 - side * (doorZ / shellLength)
				local uLeft = math.clamp(uCenter - uW * 0.5, 0, 1 - uW)
				local yTop = math.clamp((topY - (doorY + doorHeight * 0.5)) / bodyH, 0, 1)
				local yH = math.clamp(doorHeight / bodyH, 0.1, 1 - yTop)
				paintRect(shellGui, uLeft, yTop, uW, yH, Color3.fromRGB(22, 26, 34))
			end
			if t == "High" then
				add(
					"DoorBacking",
					Vector3.new(0.02, doorHeight - 0.1, doorWidth - 0.1),
					CFrame.new(side * 4.302, doorY, doorZ),
					DARK_METAL,
					Enum.Material.Metal
				)
			end
			local leafW = doorWidth * 0.5
			for _, leafSign in { -1, 1 } do
				local leafBaseZ = doorZ + leafSign * (leafW * 0.5)
				local slideDelta = leafSign * (leafW * 0.95)
				local leafName = if leafSign < 0 then "DoorL" else "DoorR"
				local doorPart = add(
					leafName,
					Vector3.new(0.06, doorHeight, leafW),
					CFrame.new(side * 4.34, doorY, leafBaseZ),
					doorContrastCol,
					Enum.Material.Metal
				)
				paintStyleStripes(doorPart, side, style, doorY, doorHeight, bodyCol, stripeCol, accentCol, topY)
				paintDoorLeafVisibility(doorPart, side, leafSign, stripeCol)
				doorPart:SetAttribute("DoorSide", side)
				doorPart:SetAttribute("DoorMode", doorMode)
				doorPart:SetAttribute("DoorLeafSign", leafSign)
				doorPart:SetAttribute("DoorCenterZ", doorZ)
				doorPart:SetAttribute("BaseX", side * 4.34)
				doorPart:SetAttribute("BaseY", doorY)
				doorPart:SetAttribute("BaseZ", leafBaseZ)
				doorPart:SetAttribute("SlideDelta", slideDelta)
			end
		end

		local winCenterZ = if style == "Express" then -0.4 else 0.0
		local winSpanZ = if style == "Express" then 11.2 else 9.6
		local paneCount = if style == "Express" then 6 else 4
		local ws = add(
			"WindowStrip",
			Vector3.new(0.04, spec.winH, winSpanZ),
			CFrame.new(side * 4.315, spec.winY, winCenterZ),
			WINDOW_GLASS,
			Enum.Material.Glass
		)
		ws.Reflectance = 0.22
		paintWindowRow(ws, side, paneCount, false, style)
	end

	return model, count
end

function RailModelKit.buildTrailerCar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	trainStyle: RailModelRules.TrainStyle?,
	tailCab: boolean?,
	trainModelId: string?
): (Model, number)
	local t = resolveTier(tier)
	local design = passengerModel(trainStyle, trainModelId)
	local style: RailModelRules.TrainStyle = if design
		then (if design.category == "Commuter" then "Commuter" else "Express")
		else trainStyle or "Commuter"
	local liv = RailModelRules.liveryForStyle(style, seed)
	local bodyCol, stripeCol, roofCol, accentCol =
		toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof), toColor3(liv.accent)
	if design then
		bodyCol = toColor3(design.bodyColor)
		stripeCol = toColor3(design.stripePrimary)
		accentCol = toColor3(design.stripeSecondary)
		roofCol = if design.id == "E259_Airport"
			then stripeCol
			elseif design.category == "Commuter" then Color3.fromRGB(145, 150, 151)
			else bodyCol
	end
	local bodyMat = if design
		then (if design.category == "Commuter" then Enum.Material.Metal else Enum.Material.SmoothPlastic)
		elseif
			liv.name == "LimeSilver"
			or liv.name == "SlateEmerald"
			or liv.name == "PearlTeal"
		then Enum.Material.Metal
		else Enum.Material.SmoothPlastic
	local spec = getStyleSpec(style)
	local bodyH, bodyY, topY = spec.bodyH, spec.bodyY, spec.topY
	local skirtCol = if design and design.category ~= "Commuter"
		then toColor3(design.lowerColor)
		elseif style == "Express" then bodyCol
		else DARK_METAL
	local isShinkansenOrExpress = design ~= nil and design.category ~= "Commuter"
	local floorCol = if design and design.id == "N700S_Supreme"
		then Color3.fromRGB(60, 68, 82)
		elseif isShinkansenOrExpress then Color3.fromRGB(64, 68, 76)
		else Color3.fromRGB(82, 88, 96)
	local floorMat = if isShinkansenOrExpress then Enum.Material.SmoothPlastic else Enum.Material.Slate
	local seatStyle = RailModelRules.seatStyleForModel(design, style)
	local seatCol = if design and design.id == "E235_Yamanote"
		then Color3.fromRGB(44, 98, 78)
		elseif design and design.id == "N700S_Supreme" then Color3.fromRGB(28, 62, 128)
		elseif design and design.id == "E5_Hayabusa" then Color3.fromRGB(118, 106, 98)
		elseif design and design.id == "E6_Komachi" then Color3.fromRGB(146, 114, 62)
		elseif design and design.id == "E259_Airport" then Color3.fromRGB(142, 34, 48)
		elseif design and design.id == "E353_Alpine" then Color3.fromRGB(82, 68, 118)
		elseif design and design.id == "Vista_Panorama" then Color3.fromRGB(36, 56, 94)
		elseif design then Color3.fromRGB(48, 96, 158)
		else stripeCol:Lerp(Color3.fromRGB(48, 56, 68), 0.45)
	local interiorWallCol = if isShinkansenOrExpress
		then Color3.fromRGB(164, 158, 148)
		else Color3.fromRGB(154, 160, 168)
	local interiorCeilingCol = if isShinkansenOrExpress
		then Color3.fromRGB(168, 164, 158)
		else Color3.fromRGB(158, 164, 172)

	local model = Instance.new("Model")
	model.Name = "RailTrailerCar"
	model:SetAttribute("TrainStyle", style)
	model:SetAttribute("TrainModelId", if design then design.id else nil)
	model:SetAttribute("SeatStyle", seatStyle)
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?,
		_collidable: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local function addSeat(name: string, cf: CFrame, seatIndex: number, seatSize: Vector3?): Seat
		count += 1
		local seat = Instance.new("Seat")
		seat.Name = name
		seat.Size = seatSize or Vector3.new(4.0, 0.5, 1.5)
		seat.CFrame = cf
		seat.Color = seatCol
		seat.Material = Enum.Material.SmoothPlastic
		seat.Anchored = true
		seat.CanCollide = false
		seat.CanTouch = true
		seat.CanQuery = true
		seat:SetAttribute("SeatIndex", seatIndex)
		seat:SetAttribute("SeatStyle", seatStyle)
		seat.Parent = model
		return seat
	end

	if t == "Far" then
		local shell = add("Shell", Vector3.new(8.6, bodyH, 24), CFrame.new(0, bodyY, 0), bodyCol, bodyMat)
		model.PrimaryPart = shell
		model:SetAttribute("PrimaryOffsetY", bodyY)
		if t == "Medium" or t == "High" then
			add("Underframe", Vector3.new(7.2, 0.7, 14.0), CFrame.new(0, -4.45, 0), DARK_METAL, Enum.Material.Metal)
		end
		add("Roof", Vector3.new(7.4, 0.5, 23.6), CFrame.new(0, topY + 0.25, 0), roofCol, Enum.Material.SmoothPlastic)
		add("Stripe", Vector3.new(8.7, 0.55, 24), CFrame.new(0, -0.75, 0), stripeCol, Enum.Material.Metal)
		return model, count
	end

	local floor = add("Floor", Vector3.new(8.2, 0.44, 24), CFrame.new(0, -3.76, 0), floorCol, floorMat, nil, true)
	model.PrimaryPart = floor
	model:SetAttribute("PrimaryOffsetY", -3.76)

	if t == "Medium" or t == "High" then
		local floorGui = Instance.new("SurfaceGui")
		floorGui.Name = "AisleFloor"
		floorGui.Face = Enum.NormalId.Top
		floorGui.CanvasSize = Vector2.new(128, 384)
		floorGui.LightInfluence = 1
		floorGui.MaxDistance = 120
		floorGui.Parent = floor
		local aisleCol = if design and design.id == "N700S_Supreme"
			then Color3.fromRGB(48, 56, 68)
			elseif isShinkansenOrExpress then Color3.fromRGB(50, 54, 62)
			else Color3.fromRGB(64, 70, 78)
		paintRect(floorGui, 0.32, 0.02, 0.36, 0.96, aisleCol)
		if isShinkansenOrExpress then
			paintRect(floorGui, 0.31, 0.02, 0.015, 0.96, stripeCol)
			paintRect(floorGui, 0.675, 0.02, 0.015, 0.96, stripeCol)
		else
			-- Tactile amber doorway thresholds and brushed anti-slip floor mats
			for _, dz in { 0.16, 0.73 } do
				paintRect(floorGui, 0.02, dz, 0.09, 0.12, Color3.fromRGB(184, 152, 54))
				paintRect(floorGui, 0.89, dz, 0.09, 0.12, Color3.fromRGB(184, 152, 54))
				paintRect(floorGui, 0.12, dz + 0.02, 0.18, 0.08, Color3.fromRGB(108, 114, 122))
				paintRect(floorGui, 0.70, dz + 0.02, 0.18, 0.08, Color3.fromRGB(108, 114, 122))
			end
		end
	end

	local hasTailCantrails = (t == "High")
	local roofCap = add(
		"RoofCap",
		Vector3.new(if hasTailCantrails then 7.0 elseif style == "Express" then 7.8 else 8.4, 0.5, 24.0),
		CFrame.new(0, topY + 0.25, 0),
		roofCol,
		Enum.Material.SmoothPlastic,
		nil,
		true
	)
	if hasTailCantrails then
		addRoofCantrails(add, 3.50, 0.80, 0.50, topY, 0, 23.8, roofCol, bodyMat)
	end
	if t == "Medium" or t == "High" then
		add("Underframe", Vector3.new(7.2, 0.7, 14.0), CFrame.new(0, -4.45, 0), DARK_METAL, Enum.Material.Metal)
	end
	local frontBulk = add(
		"FrontBulkhead",
		Vector3.new(8.4, bodyH - 0.1, 0.3),
		CFrame.new(0, bodyY, -11.85),
		bodyCol,
		bodyMat,
		nil,
		true
	)
	local rearBulk = add(
		"RearBulkhead",
		Vector3.new(8.4, bodyH - 0.1, 0.3),
		CFrame.new(0, bodyY, 11.85),
		bodyCol,
		bodyMat,
		nil,
		true
	)

	if t == "Medium" or t == "High" then
		-- Matte transit ceiling with recessed HVAC duct & slim diffused cove strips
		local ceilGui = Instance.new("SurfaceGui")
		ceilGui.Name = "InteriorCeiling"
		ceilGui.Face = Enum.NormalId.Bottom
		ceilGui.CanvasSize = Vector2.new(128, 384)
		ceilGui.LightInfluence = 1
		ceilGui.MaxDistance = 120
		ceilGui.Parent = roofCap
		paintRect(ceilGui, 0, 0, 1, 1, interiorCeilingCol)
		paintRect(ceilGui, 0.36, 0.04, 0.28, 0.92, Color3.fromRGB(122, 128, 138))
		paintRect(ceilGui, 0.115, 0.03, 0.015, 0.94, Color3.fromRGB(92, 98, 108))
		paintRect(ceilGui, 0.87, 0.03, 0.015, 0.94, Color3.fromRGB(92, 98, 108))
		paintRect(ceilGui, 0.13, 0.03, 0.045, 0.94, Color3.fromRGB(214, 212, 204))
		paintRect(ceilGui, 0.825, 0.03, 0.045, 0.94, Color3.fromRGB(214, 212, 204))

		-- Composite end bulkheads with framed inter-car sliding door & calm LED header
		for _, pair in { { frontBulk, Enum.NormalId.Back }, { rearBulk, Enum.NormalId.Front } } do
			local bulkPart = pair[1] :: BasePart
			local faceId = pair[2] :: Enum.NormalId
			local bGui = Instance.new("SurfaceGui")
			bGui.Name = "BulkheadInterior"
			bGui.Face = faceId
			bGui.CanvasSize = Vector2.new(256, 256)
			bGui.LightInfluence = 1
			bGui.MaxDistance = 120
			bGui.Parent = bulkPart
			paintRect(bGui, 0, 0, 1, 1, interiorWallCol)
			paintRect(bGui, 0.35, 0.18, 0.30, 0.82, Color3.fromRGB(116, 122, 130))
			paintRect(bGui, 0.36, 0.20, 0.28, 0.78, Color3.fromRGB(134, 140, 148))
			paintRect(bGui, 0.42, 0.26, 0.16, 0.34, WINDOW_GLASS)
			paintRect(bGui, 0.34, 0.07, 0.32, 0.07, Color3.fromRGB(24, 28, 36))
			paintRect(
				bGui,
				0.36,
				0.085,
				0.28,
				0.04,
				if isShinkansenOrExpress then Color3.fromRGB(198, 146, 56) else Color3.fromRGB(58, 162, 108)
			)
		end

		local cabinLight = Instance.new("PointLight")
		cabinLight.Name = "CabinLight"
		cabinLight.Color = Color3.fromRGB(240, 236, 226)
		cabinLight.Range = 18
		cabinLight.Brightness = 0.28
		cabinLight.Shadows = false
		cabinLight.Parent = roofCap
	end

	for _, endSign in { -1, 1 } do
		addBogieWithWheels(add, t, endSign * 7.5, 1.10)
	end

	if t == "High" and not tailCab then
		add("Coupler", Vector3.new(1.2, 0.45, 1.2), CFrame.new(0, -4.35, -12.5), STEEL, Enum.Material.Metal)
		add("Coupler", Vector3.new(1.2, 0.45, 1.2), CFrame.new(0, -4.35, 12.5), STEEL, Enum.Material.Metal)
		local tailBar =
			add("Headlamp", Vector3.new(5.4, 0.28, 0.16), CFrame.new(0, -2.5, 12.02), TAIL_LAMP, Enum.Material.Neon)
		tailBar:SetAttribute("EndSign", 1)
	end

	if t == "Medium" then
		local hvacSize = if style == "Express"
			then Vector3.new(3.6, 0.24, 3.4)
			elseif style == "Subway" then Vector3.new(3.2, 0.32, 2.6)
			else Vector3.new(3.4, 0.45, 2.8)
		local hvacCol = if style == "Subway" then DARK_METAL else roofCol
		add("HvacPod", hvacSize, CFrame.new(0, topY + 0.58, 4.5), hvacCol, Enum.Material.Metal)
	elseif t == "High" then
		local shroudCol = if style == "Subway" then DARK_METAL else roofCol
		local shroud = add(
			"RoofShroud",
			Vector3.new(3.8, 0.26, 12.6),
			CFrame.new(0, topY + 0.58, 0),
			shroudCol,
			Enum.Material.Metal
		)
		local fanGui = Instance.new("SurfaceGui")
		fanGui.Name = "HvacFans"
		fanGui.Face = Enum.NormalId.Top
		fanGui.CanvasSize = Vector2.new(96, 256)
		fanGui.LightInfluence = 1
		fanGui.Parent = shroud
		for _, fy in { 0.20, 0.80 } do
			paintRect(fanGui, 0.16, fy - 0.08, 0.68, 0.16, DARK_METAL)
		end
		if style == "Subway" then
			add(
				"RoofVent",
				Vector3.new(2.2, 0.24, 2.4),
				CFrame.new(0, topY + 0.58, 8.6),
				DARK_METAL,
				Enum.Material.Metal
			)
			add(
				"RoofVent",
				Vector3.new(2.2, 0.24, 2.4),
				CFrame.new(0, topY + 0.58, -8.6),
				DARK_METAL,
				Enum.Material.Metal
			)
		else
			local pantoY = topY + 0.72
			add(
				"PantographBase",
				Vector3.new(2.2, 0.20, 2.2),
				CFrame.new(0, pantoY, 0),
				DARK_METAL,
				Enum.Material.Metal
			)
			add(
				"PantographLowerArm",
				Vector3.new(0.18, 0.18, 2.2),
				CFrame.new(0, pantoY + 0.55, 0.55) * CFrame.Angles(math.rad(32), 0, 0),
				STEEL,
				Enum.Material.Metal
			)
			add(
				"PantographUpperArm",
				Vector3.new(0.16, 0.16, 2.1),
				CFrame.new(0, pantoY + 1.35, 0.45) * CFrame.Angles(-math.rad(28), 0, 0),
				STEEL,
				Enum.Material.Metal
			)
			add(
				"PantographHead",
				Vector3.new(3.4, 0.14, 0.35),
				CFrame.new(0, pantoY + 1.85, -0.45),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	end

	local lowerH = spec.winBot - -4.25
	local lowerY = -4.25 + lowerH * 0.5
	local doorTop = math.min(topY - 0.35, -3.85 + PlayerScaleRules.DOOR_HEIGHT)
	local headerH = topY - doorTop
	local headerY = doorTop + headerH * 0.5
	local doorH = doorTop - -4.25
	local doorY = -4.25 + doorH * 0.5
	local seatIdx = 0

	local trailerDoorMode = if style == "Express" then "Plug" else "Pocket"
	for _, side in { -1, 1 } do
		local sideLabel = if side == -1 then "L" else "R"
		local doorPrefix = if side == -1 then "DoorLeft_" else "DoorRight_"
		local benchYaw = if side == -1 then -math.rad(90) else math.rad(90)

		local lowerWall = add(
			"LowerWallCenter",
			Vector3.new(0.24, lowerH, 10.3),
			CFrame.new(side * 4.18, lowerY, 0),
			bodyCol,
			bodyMat,
			nil,
			true
		)
		local header = add(
			"UpperHeader",
			Vector3.new(0.24, headerH, 17.4),
			CFrame.new(side * 4.18, headerY, 0),
			bodyCol,
			bodyMat,
			nil,
			true
		)
		paintStyleStripes(lowerWall, side, style, lowerY, lowerH, bodyCol, stripeCol, accentCol, topY)
		paintStyleStripes(header, side, style, headerY, headerH, bodyCol, stripeCol, accentCol, topY)
		if t == "Medium" or t == "High" then
			local badge = if design
				then string.split(design.displayName, " ")[1]
				elseif style == "Express" then "CAR 2"
				elseif style == "Subway" then "2201"
				else "E235 · 02"
			paintStyleBadges(lowerWall, side, style, badge, stripeCol, bodyCol)

			-- Matte interior side wall cladding + dark-mode over-door LCD passenger screens
			local innerLower = sideCanvas(lowerWall, -side)
			innerLower.Name = "InteriorLowerWall"
			paintRect(innerLower, 0, 0, 1, 1, interiorWallCol)
			paintRect(innerLower, 0, 0, 1, 0.08, Color3.fromRGB(112, 118, 126))
			paintRect(innerLower, 0, 0.72, 1, 0.28, DARK_METAL)

			local innerGui = sideCanvas(header, -side)
			innerGui.Name = "InteriorDisplays"
			paintRect(innerGui, 0, 0, 1, 1, interiorWallCol)
			for _, dx in { 0.11, 0.70 } do
				paintRect(innerGui, dx, 0.20, 0.19, 0.56, Color3.fromRGB(22, 26, 34))
				paintRect(innerGui, dx + 0.01, 0.25, 0.08, 0.46, Color3.fromRGB(30, 38, 52))
				paintRect(innerGui, dx + 0.015, 0.44, 0.07, 0.12, stripeCol)
				paintRect(innerGui, dx + 0.015, 0.30, 0.07, 0.07, Color3.fromRGB(178, 188, 200))
				paintRect(innerGui, dx + 0.10, 0.25, 0.08, 0.46, Color3.fromRGB(30, 38, 52))
				paintRect(innerGui, dx + 0.105, 0.30, 0.07, 0.10, Color3.fromRGB(64, 136, 212))
				paintRect(innerGui, dx + 0.105, 0.46, 0.06, 0.07, Color3.fromRGB(178, 188, 200))
			end
		end

		if t == "Medium" or t == "High" then
			for _, endSign in { -1, 1 } do
				local pillar = add(
					"CornerPillar",
					Vector3.new(0.24, bodyH, 3.15),
					CFrame.new(side * 4.18, bodyY, endSign * 10.425),
					bodyCol,
					bodyMat,
					nil,
					true
				)
				paintStyleStripes(pillar, side, style, bodyY, bodyH, bodyCol, stripeCol, accentCol, topY)
				local innerPillar = sideCanvas(pillar, -side)
				innerPillar.Name = "InteriorPillar"
				paintRect(innerPillar, 0, 0, 1, 1, interiorWallCol)
				if style == "Subway" then
					paintSubwayPorthole(pillar, side)
				end
			end
		end

		if seatStyle == "LongitudinalBench" then
			if t == "Medium" or t == "High" then
				local backrest = add(
					"SeatBackrest",
					Vector3.new(0.3, 1.9, 8.8),
					CFrame.new(side * 3.92, -1.65, 0),
					seatCol,
					Enum.Material.SmoothPlastic
				)
				local backGui = sideCanvas(backrest, -side)
				backGui.Name = "SeatDetails"
				-- Segmented seat cushions, brushed stanchion bars & steel-blue priority end zone
				for seg = 1, 6 do
					paintRect(backGui, seg / 7, 0.06, 0.012, 0.88, seatCol:Lerp(DARK_METAL, 0.35))
				end
				paintRect(backGui, 0.84, 0.04, 0.16, 0.92, Color3.fromRGB(52, 86, 128))
				for _, px in { 0.32, 0.66 } do
					paintRect(backGui, px, 0, 0.022, 1, Color3.fromRGB(164, 172, 180))
				end
			end
			for i, seatZ in { -2.4, 2.4 } do
				seatIdx += 1
				addSeat(
					"Seat_" .. sideLabel .. tostring(i),
					CFrame.new(side * 3.25, -2.85, seatZ) * CFrame.Angles(0, benchYaw, 0),
					seatIdx,
					Vector3.new(4.0, 0.5, 1.5)
				)
			end
		elseif seatStyle == "PanoramaLounge" then
			local loungeYaw = side * math.rad(35)
			for i, seatZ in { -2.4, 2.4 } do
				seatIdx += 1
				local seatCf = CFrame.new(side * 2.65, -2.85, seatZ) * CFrame.Angles(0, loungeYaw, 0)
				addSeat("Seat_" .. sideLabel .. tostring(i), seatCf, seatIdx, Vector3.new(2.3, 0.5, 1.8))
				if t == "Medium" or t == "High" then
					local backCf = seatCf * CFrame.new(0, 1.15, 0.72) * CFrame.Angles(math.rad(-10), 0, 0)
					add("SeatBackrest", Vector3.new(2.2, 2.0, 0.34), backCf, seatCol, Enum.Material.SmoothPlastic)
					if t == "High" then
						add(
							"SeatHeadrest",
							Vector3.new(1.5, 0.45, 0.36),
							seatCf * CFrame.new(0, 2.25, 0.84),
							Color3.fromRGB(192, 170, 108),
							Enum.Material.SmoothPlastic
						)
					end
				end
			end
		else
			-- ShinkansenRecliner or TransverseExpress: forward-facing transverse seats
			local isShinkansen = seatStyle == "ShinkansenRecliner"
			local seatSize = if isShinkansen then Vector3.new(2.5, 0.5, 1.8) else Vector3.new(2.4, 0.5, 1.75)
			local tiltRad = if isShinkansen then math.rad(-14) else math.rad(-10)
			for i, seatZ in { -2.4, 2.4 } do
				seatIdx += 1
				local seatCf = CFrame.new(side * 2.55, -2.85, seatZ)
				addSeat("Seat_" .. sideLabel .. tostring(i), seatCf, seatIdx, seatSize)
				if t == "Medium" or t == "High" then
					local backPart = add(
						"SeatBackrest",
						Vector3.new(seatSize.X - 0.15, 2.15, 0.34),
						seatCf * CFrame.new(0, 1.20, 0.76) * CFrame.Angles(tiltRad, 0, 0),
						seatCol,
						Enum.Material.SmoothPlastic
					)
					local frontGui = Instance.new("SurfaceGui")
					frontGui.Name = "SeatDetails"
					frontGui.Face = Enum.NormalId.Front
					frontGui.CanvasSize = Vector2.new(128, 128)
					frontGui.LightInfluence = 1
					frontGui.MaxDistance = 80
					frontGui.Parent = backPart
					paintRect(frontGui, 0.08, 0.06, 0.84, 0.24, Color3.fromRGB(192, 190, 184))
					paintRect(frontGui, 0.48, 0.08, 0.04, 0.86, seatCol:Lerp(DARK_METAL, 0.25))

					local trayGui = Instance.new("SurfaceGui")
					trayGui.Name = "SeatTray"
					trayGui.Face = Enum.NormalId.Back
					trayGui.CanvasSize = Vector2.new(128, 128)
					trayGui.LightInfluence = 1
					trayGui.MaxDistance = 80
					trayGui.Parent = backPart
					paintRect(trayGui, 0.12, 0.36, 0.76, 0.38, Color3.fromRGB(148, 154, 162))
					if t == "High" then
						add(
							"SeatHeadrest",
							Vector3.new(seatSize.X - 0.55, 0.46, 0.36),
							seatCf * CFrame.new(0, 2.35, 0.94) * CFrame.Angles(tiltRad, 0, 0),
							if isShinkansen then Color3.fromRGB(192, 190, 184) else accentCol,
							Enum.Material.SmoothPlastic
						)
					end
				end
			end
		end

		if t == "High" then
			add(
				"SideSkirt",
				Vector3.new(0.18, 0.50, 24.0),
				CFrame.new(side * 4.21, -4.50, 0),
				skirtCol,
				if style == "Express" then bodyMat else Enum.Material.Metal
			)
		end

		for doorIdx, doorZ in { -7.0, 7.0 } do
			local leafW = 1.85
			for _, leafSign in { -1, 1 } do
				local leafBaseZ = doorZ + leafSign * (leafW * 0.5)
				local slideDelta = leafSign * 1.75
				local leafSuffix = if leafSign < 0 then "A" else "B"
				local doorPart = add(
					doorPrefix .. tostring(doorIdx) .. leafSuffix,
					Vector3.new(0.10, doorH, leafW),
					CFrame.new(side * 4.24, doorY, leafBaseZ),
					Color3.fromRGB(220, 226, 234),
					Enum.Material.Metal,
					nil,
					true
				)
				paintStyleStripes(doorPart, side, style, doorY, doorH, bodyCol, stripeCol, accentCol, topY)
				paintDoorLeafVisibility(doorPart, side, leafSign, stripeCol)
				local innerDoor = sideCanvas(doorPart, -side)
				innerDoor.Name = "DoorInterior"
				local innerMeetingAtZero = (-side * leafSign) < 0
				paintRect(innerDoor, 0, 0, 1, 1, Color3.fromRGB(136, 142, 150))
				paintRect(innerDoor, 0.18, 0.14, 0.64, 0.38, Color3.fromRGB(28, 38, 52))
				paintRect(innerDoor, 0.22, 0.17, 0.56, 0.32, WINDOW_GLASS)
				paintRect(innerDoor, 0, 0.90, 1, 0.10, Color3.fromRGB(184, 152, 54))
				paintRect(innerDoor, if innerMeetingAtZero then 0 else 0.95, 0.04, 0.05, 0.92, DARK_METAL)

				doorPart:SetAttribute("DoorSide", side)
				doorPart:SetAttribute("DoorMode", trailerDoorMode)
				doorPart:SetAttribute("DoorLeafSign", leafSign)
				doorPart:SetAttribute("DoorCenterZ", doorZ)
				doorPart:SetAttribute("BaseX", side * 4.24)
				doorPart:SetAttribute("BaseY", doorY)
				doorPart:SetAttribute("BaseZ", leafBaseZ)
				doorPart:SetAttribute("SlideDelta", slideDelta)
			end
		end

		local ws = add(
			"WindowStrip",
			Vector3.new(0.10, doorTop - spec.winBot, 10.0),
			CFrame.new(side * 4.18, (doorTop + spec.winBot) / 2, 0),
			WINDOW_GLASS,
			Enum.Material.Glass
		)
		ws.Transparency = 0.48
		ws.Reflectance = 0.12
		paintWindowRow(ws, side, 4, true, style)
	end

	-- Double-ended mirrored rear cab (+Z) when tailCab = true on Medium/High quality
	if tailCab and (t == "Medium" or t == "High") then
		local rearFaceZ = 12.0
		local flip = CFrame.Angles(0, math.pi, 0)
		if design then
			fleetCab(add, CFrame.new(0, 0, rearFaceZ) * flip, design, spec, true)
		else
			local noseLen = 2.4
			local browH = 2.6
			local tailNose = add(
				"TailNose",
				Vector3.new(8.56, bodyH - browH, noseLen),
				CFrame.new(0, -4.25 + (bodyH - browH) * 0.5, rearFaceZ + noseLen * 0.5),
				bodyCol,
				bodyMat
			)
			for _, side in { -1, 1 } do
				paintStyleStripes(
					tailNose,
					side,
					style,
					-4.25 + (bodyH - browH) * 0.5,
					bodyH - browH,
					bodyCol,
					stripeCol,
					accentCol,
					topY
				)
			end
			add(
				"TailBrow",
				Vector3.new(8.56, browH, noseLen),
				CFrame.new(0, topY - browH * 0.5, rearFaceZ + noseLen * 0.5) * flip,
				bodyCol,
				bodyMat,
				"Wedge"
			)
			local maskZ = rearFaceZ + noseLen + 0.04
			add(
				"TailGlassMask",
				Vector3.new(7.9, 2.7, 0.12),
				CFrame.new(0, -0.1, maskZ),
				DARK_METAL,
				Enum.Material.SmoothPlastic
			)
			local tw = add(
				"TailWindscreen",
				Vector3.new(7.4, 2.2, 0.12),
				CFrame.new(0, -0.1, maskZ + 0.06) * flip,
				WINDOW_GLASS,
				Enum.Material.Glass
			)
			tw.Reflectance = 0.22
			paintWindscreenGlare(tw)
			for _, side in { -1, 1 } do
				local tl = add(
					"Headlamp",
					Vector3.new(0.85, 0.48, 0.18),
					CFrame.new(side * 2.75, -2.65, maskZ + 0.04) * flip,
					TAIL_LAMP,
					Enum.Material.Neon
				)
				tl:SetAttribute("EndSign", 1)
			end
			add(
				"TailSkirt",
				Vector3.new(8.2, 0.50, 2.2),
				CFrame.new(0, -4.50, rearFaceZ + 1.1),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	end

	return model, count
end

function RailModelKit.buildSmallHalt(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailSmallHalt"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local trackBed = add(
		"TrackBed",
		Vector3.new(6.8, GEO.BALLAST_HEIGHT, 56),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		BALLAST,
		Enum.Material.Pebble,
		true
	)
	model.PrimaryPart = trackBed
	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add("Platform", Vector3.new(10, 2, 56), CFrame.new(-8.5, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	add(
		"Canopy",
		Vector3.new(8.5, 0.4, 32),
		CFrame.new(-8.5, 12.2, 0),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("SignBoard", Vector3.new(0.3, 1.4, 7), CFrame.new(-13.1, 5.2, 0), stripeCol, Enum.Material.SmoothPlastic, false)

	if t == "Far" then
		return model, count
	end

	add(
		"EdgeStripe",
		Vector3.new(0.6, 0.08, 56),
		CFrame.new(-3.8, 2.02, 0),
		AMBER_LED,
		Enum.Material.SmoothPlastic,
		false
	)
	add(
		"Ramp",
		Vector3.new(6, 0.5, 6),
		CFrame.new(-16.0, 0.9, 0) * CFrame.Angles(0, 0, math.rad(16)),
		CONCRETE,
		Enum.Material.Concrete,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-10.0, 2.45, -8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add("TicketKiosk", Vector3.new(2.2, 4.2, 3.6), CFrame.new(-12.0, 4.1, 10), DARK_METAL, Enum.Material.Metal, true)

	local postOffsets = if t == "Low" then { -12, 12 } else { -12, 0, 12 }
	for _, pz in postOffsets do
		add("CanopyPost", Vector3.new(0.45, 10.2, 0.45), CFrame.new(-12.1, 7.1, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.45, 10.2, 0.45), CFrame.new(-5.7, 7.1, pz), STEEL, Enum.Material.Metal, true)
	end
	addStopMarker(add, -4.0, -22, stripeCol)
	if t == "Low" then
		return model, count
	end

	add("FasciaStripe", Vector3.new(0.2, 0.5, 32), CFrame.new(-4.25, 12.2, 0), stripeCol, Enum.Material.Metal, false)
	add("TicketRoof", Vector3.new(3.2, 0.3, 4.4), CFrame.new(-12.0, 6.35, 10), stripeCol, Enum.Material.Metal, false)
	for _, bz in { 0, 8 } do
		add(
			"Bench",
			Vector3.new(1.6, 0.9, 5),
			CFrame.new(-10.0, 2.45, bz),
			Color3.fromRGB(122, 86, 58),
			Enum.Material.Wood,
			true
		)
	end
	for _, sz in { -16, 16 } do
		add(
			"Sleeper",
			Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
			CFrame.new(0, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	for _, lz in { -22, 22 } do
		add("LampPost", Vector3.new(0.35, 6.2, 0.35), CFrame.new(-5.7, 5.1, lz), DARK_METAL, Enum.Material.Metal, true)
	end

	if t == "High" then
		for _, sz in { -24, -8, 8, 24 } do
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.new(0, GEO.SLEEPER_Y, sz),
				SLEEPER,
				Enum.Material.Concrete,
				false
			)
		end
		for _, lz in { -22, 22 } do
			add(
				"LampHead",
				Vector3.new(0.7, 0.25, 0.7),
				CFrame.new(-5.7, 8.3, lz),
				WARM_LAMP,
				Enum.Material.Neon,
				false
			)
			add(
				"SignPost",
				Vector3.new(0.3, 2.4, 0.3),
				CFrame.new(-13.1, 3.2, lz * 0.1),
				STEEL,
				Enum.Material.Metal,
				false
			)
			add(
				"SafetyBollard",
				Vector3.new(0.45, 1.4, 0.45),
				CFrame.new(-13.0, 2.7, lz * 0.8),
				AMBER_LED,
				Enum.Material.Metal,
				true
			)
			add(
				"TrashBin",
				Vector3.new(1.0, 1.6, 1.0),
				CFrame.new(-12.0, 2.8, lz * 0.5),
				DARK_METAL,
				Enum.Material.Metal,
				true
			)
		end
	end

	return model, count
end

function RailModelKit.buildThroughStation(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailThroughStation"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local mainPlat =
		add("Platform", Vector3.new(9, 2, 56), CFrame.new(-10, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = mainPlat
	add("PlatformEast", Vector3.new(9, 2, 56), CFrame.new(10, 1, 0), CONCRETE, Enum.Material.Concrete, true)
	for _, tx in { -3.5, 3.5 } do
		add(
			"TrackBed",
			Vector3.new(6.4, GEO.BALLAST_HEIGHT, 56),
			CFrame.new(tx, GEO.BALLAST_Y, 0),
			BALLAST,
			Enum.Material.Pebble,
			true
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(tx - GEO.GAUGE_HALF, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56),
			CFrame.new(tx + GEO.GAUGE_HALF, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add(
		"Canopy",
		Vector3.new(28, 0.5, 34),
		CFrame.new(0, 12.6, 0),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("Overpass", Vector3.new(26, 1.2, 6), CFrame.new(0, 11.2, 0), CONCRETE, Enum.Material.Concrete, true)
	add("SignBoard", Vector3.new(0.4, 1.8, 9), CFrame.new(-14.6, 5.4, 0), stripeCol, Enum.Material.SmoothPlastic, false)
	if t == "Far" then
		return model, count
	end

	for _, ex in { -5.7, 5.7 } do
		add(
			"EdgeStripe",
			Vector3.new(0.5, 0.08, 56),
			CFrame.new(ex, 2.02, 0),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for _, pz in { -14, 14 } do
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(-12, 7.3, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(12, 7.3, pz), STEEL, Enum.Material.Metal, true)
	end
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-11, 2.45, -8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(11, 2.45, 8),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add("TicketHall", Vector3.new(4, 5.2, 8), CFrame.new(-12.5, 4.6, 0), DARK_METAL, Enum.Material.Metal, true)
	addStopMarker(add, -5.8, -22, stripeCol)
	if t == "Low" then
		return model, count
	end

	for _, pz in { -6, 6 } do
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(-12, 7.3, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.6, 0.5), CFrame.new(12, 7.3, pz), STEEL, Enum.Material.Metal, true)
	end
	for _, side in { -1, 1 } do
		add(
			"FasciaStripe",
			Vector3.new(0.25, 0.5, 34),
			CFrame.new(side * 14.1, 12.6, 0),
			stripeCol,
			Enum.Material.Metal,
			false
		)
		add(
			"Bench",
			Vector3.new(1.6, 0.9, 5),
			CFrame.new(side * 11, 2.45, -side * 8),
			Color3.fromRGB(122, 86, 58),
			Enum.Material.Wood,
			true
		)
		add(
			"LampPost",
			Vector3.new(0.35, 6.2, 0.35),
			CFrame.new(side * 9, 5.1, 22),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -16, 16 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	if t == "Medium" then
		return model, count
	end

	for _, side in { -1, 1 } do
		add(
			"LampHead",
			Vector3.new(0.7, 0.25, 0.7),
			CFrame.new(side * 9, 8.3, 22),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		add("DestBoard", Vector3.new(0.3, 1.0, 4.5), CFrame.new(side * 8, 7.5, 0), AMBER_LED, Enum.Material.Neon, false)
		add(
			"SafetyBollard",
			Vector3.new(0.45, 1.4, 0.45),
			CFrame.new(-14.2, 2.7, side * 18),
			AMBER_LED,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -24, 24 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	return model, count
end

function RailModelKit.buildTerminal(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForSeed(seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailTerminal"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collide: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collide)
	end

	local concourse =
		add("Concourse", Vector3.new(28, 8, 12), CFrame.new(0, 4, -22), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = concourse
	add("Platform", Vector3.new(7, 2, 44), CFrame.new(-10.5, 1, 6), CONCRETE, Enum.Material.Concrete, true)
	add("PlatformEast", Vector3.new(7, 2, 44), CFrame.new(10.5, 1, 6), CONCRETE, Enum.Material.Concrete, true)
	for _, tx in { -3.5, 3.5 } do
		add(
			"TrackBed",
			Vector3.new(6.4, GEO.BALLAST_HEIGHT, 44),
			CFrame.new(tx, GEO.BALLAST_Y, 6),
			BALLAST,
			Enum.Material.Pebble,
			true
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 44),
			CFrame.new(tx - GEO.GAUGE_HALF, GEO.RAIL_Y, 6),
			STEEL,
			Enum.Material.Metal,
			false
		)
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 44),
			CFrame.new(tx + GEO.GAUGE_HALF, GEO.RAIL_Y, 6),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	add(
		"Canopy",
		Vector3.new(28, 0.6, 44),
		CFrame.new(0, 12.8, 6),
		Color3.fromRGB(204, 210, 214),
		Enum.Material.Metal,
		false
	)
	add("BufferStop", Vector3.new(4.2, 2.2, 1.4), CFrame.new(-3.5, 1.5, -14.5), TAIL_LAMP, Enum.Material.Metal, true)
	add(
		"SignBoard",
		Vector3.new(12, 2.0, 0.4),
		CFrame.new(0, 9.6, -28.2),
		stripeCol,
		Enum.Material.SmoothPlastic,
		false
	)
	if t == "Far" then
		return model, count
	end

	add("ConcourseRoof", Vector3.new(30, 0.8, 14), CFrame.new(0, 8.4, -22), stripeCol, Enum.Material.Metal, false)
	add("BufferStop", Vector3.new(4.2, 2.2, 1.4), CFrame.new(3.5, 1.5, -14.5), TAIL_LAMP, Enum.Material.Metal, true)
	for _, ex in { -6.7, 6.7 } do
		add(
			"EdgeStripe",
			Vector3.new(0.5, 0.08, 44),
			CFrame.new(ex, 2.02, 6),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	for _, pz in { -8, 22 } do
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(-12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
	end
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(-10.5, 2.45, 4),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	add(
		"Bench",
		Vector3.new(1.6, 0.9, 5),
		CFrame.new(10.5, 2.45, 4),
		Color3.fromRGB(122, 86, 58),
		Enum.Material.Wood,
		true
	)
	addStopMarker(add, -6.8, -12, stripeCol)
	if t == "Low" then
		return model, count
	end

	for _, pz in { 2, 12 } do
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(-12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
		add("CanopyPost", Vector3.new(0.5, 10.8, 0.5), CFrame.new(12.5, 7.4, pz), STEEL, Enum.Material.Metal, true)
	end
	add("FasciaStripe", Vector3.new(28.2, 0.5, 0.3), CFrame.new(0, 12.8, 28.1), stripeCol, Enum.Material.Metal, false)
	for _, side in { -1, 1 } do
		add(
			"DestBoard",
			Vector3.new(4.2, 1.2, 0.3),
			CFrame.new(side * 5.5, 6.8, -15.8),
			AMBER_LED,
			Enum.Material.Neon,
			false
		)
		add(
			"TicketKiosk",
			Vector3.new(3, 4.2, 2.4),
			CFrame.new(side * 10, 4.1, -14),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
		add(
			"LampPost",
			Vector3.new(0.35, 6.2, 0.35),
			CFrame.new(side * 9.5, 5.1, 24),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { -4, 14 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	if t == "Medium" then
		return model, count
	end

	for _, side in { -1, 1 } do
		add(
			"LampHead",
			Vector3.new(0.7, 0.25, 0.7),
			CFrame.new(side * 9.5, 8.3, 24),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		add(
			"BufferBeam",
			Vector3.new(4.4, 0.4, 0.6),
			CFrame.new(side * 3.5, 2.5, -14.2),
			AMBER_LED,
			Enum.Material.SmoothPlastic,
			false
		)
		add(
			"SafetyBollard",
			Vector3.new(0.45, 1.4, 0.45),
			CFrame.new(side * 12, 2.7, -28),
			AMBER_LED,
			Enum.Material.Metal,
			true
		)
	end
	for _, sz in { 4, 22 } do
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(-3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
		add(
			"Sleeper",
			Vector3.new(4.8, GEO.SLEEPER_HEIGHT, 0.55),
			CFrame.new(3.5, GEO.SLEEPER_Y, sz),
			SLEEPER,
			Enum.Material.Concrete,
			false
		)
	end
	add("ClockTower", Vector3.new(2.8, 5.4, 2.8), CFrame.new(0, 11.2, -24), DARK_METAL, Enum.Material.Metal, false)
	return model, count
end

function RailModelKit.buildFreightLocomotive(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local bodyCol, stripeCol, roofCol = toColor3(liv.body), toColor3(liv.stripe), toColor3(liv.roof)

	local model = Instance.new("Model")
	model.Name = "RailPowerCar"
	model:SetAttribute("TrainStyle", "Freight")
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local chassis = add("Shell", Vector3.new(8.2, 1.4, 24), CFrame.new(0, -3.5, 0), DARK_METAL, Enum.Material.Metal)
	model.PrimaryPart = chassis
	model:SetAttribute("PrimaryOffsetY", -3.5)

	if t == "Far" then
		add("CabHouse", Vector3.new(7.8, 6.2, 6.5), CFrame.new(0, 0.2, -5.5), bodyCol, Enum.Material.Metal)
		add("LongHood", Vector3.new(6.2, 5.4, 14.0), CFrame.new(0, -0.2, 4.5), bodyCol, Enum.Material.Metal)
		add("NoseHood", Vector3.new(6.2, 3.6, 3.4), CFrame.new(0, -1.0, -10.5), bodyCol, Enum.Material.Metal)
		add("Stripe", Vector3.new(8.3, 0.55, 24), CFrame.new(0, -2.5, 0), stripeCol, Enum.Material.SmoothPlastic)
		return model, count
	end

	add("CabHouse", Vector3.new(8.0, 6.4, 6.6), CFrame.new(0, 0.3, -5.4), bodyCol, Enum.Material.Metal)
	add(
		"CabRoof",
		Vector3.new(if t == "High" then 7.2 else 8.2, 0.4, 7.0),
		CFrame.new(0, 3.65, -5.4),
		roofCol,
		Enum.Material.Metal
	)
	if t == "High" then
		addRoofCantrails(add, 3.60, 0.50, 0.38, 3.45, -5.4, 6.8, roofCol, Enum.Material.Metal)
		add(
			"PilotPlow",
			Vector3.new(7.4, 1.35, 1.4),
			CFrame.new(0, -4.35, -12.35),
			DARK_METAL,
			Enum.Material.Metal,
			"Wedge"
		)
		add(
			"CabVisor",
			Vector3.new(7.8, 0.22, 0.85),
			CFrame.new(0, 2.85, -9.05) * CFrame.Angles(math.rad(-12), 0, 0),
			roofCol,
			Enum.Material.Metal
		)
		for _, fz in { 5.4, 8.6 } do
			add(
				"FanShroud",
				Vector3.new(0.28, 2.8, 2.8),
				CFrame.new(0, 2.75, fz) * CFrame.Angles(0, 0, math.pi / 2),
				DARK_METAL,
				Enum.Material.Metal,
				"Cylinder"
			)
		end
	end
	local longHood =
		add("LongHood", Vector3.new(5.8, 5.4, 13.8), CFrame.new(0, -0.1, 4.6), bodyCol, Enum.Material.Metal)
	local shortNose =
		add("ShortNose", Vector3.new(5.8, 3.4, 3.2), CFrame.new(0, -1.1, -10.3), bodyCol, Enum.Material.Metal)
	local frontChev = sideCanvas(shortNose, 1)
	frontChev.Face = Enum.NormalId.Front
	paintRect(frontChev, 0, 0.65, 1, 0.14, stripeCol)
	local rearChev = sideCanvas(longHood, 1)
	rearChev.Face = Enum.NormalId.Back
	paintRect(rearChev, 0, 0.65, 1, 0.14, stripeCol)
	if t == "Medium" or t == "High" then
		for _, side in { -1, 1 } do
			local hoodGui = sideCanvas(longHood, side)
			hoodGui.Name = "HoodStencil"
			local stencil = Instance.new("TextLabel")
			stencil.Size = UDim2.fromScale(0.46, 0.34)
			stencil.Position = UDim2.fromScale(0.22, 0.32)
			stencil.BackgroundColor3 = DARK_METAL
			stencil.BackgroundTransparency = 0.2
			stencil.BorderSizePixel = 0
			stencil.Font = Enum.Font.GothamBold
			stencil.TextScaled = true
			stencil.TextColor3 = WARM_LAMP
			stencil.Text = "CITY CARGO · DE-60"
			stencil.Parent = hoodGui
		end
	end
	local wind = add("Windscreen", Vector3.new(6.8, 1.8, 0.14), CFrame.new(0, 1.8, -8.72), GLASS, Enum.Material.Glass)
	wind.Reflectance = 0.22
	paintWindscreenGlare(wind)
	add("ExhaustStack", Vector3.new(1.4, 1.2, 2.2), CFrame.new(0, 3.1, 2.4), DARK_METAL, Enum.Material.Metal)
	add(
		"DynamicBrakeFan",
		Vector3.new(0.35, 2.6, 2.6),
		CFrame.new(0, 2.75, 0.4) * CFrame.Angles(0, 0, math.pi / 2),
		DARK_METAL,
		Enum.Material.Metal,
		"Cylinder"
	)

	for _, endSign in { -1, 1 } do
		addBogieWithWheels(add, t, endSign * 6.0, 1.10)
		add("Coupler", Vector3.new(1.4, 0.6, 1.8), CFrame.new(0, -4.2, endSign * 12.6), STEEL, Enum.Material.Metal)
		local lampColor = if endSign == -1 then WARM_LAMP else TAIL_LAMP
		local lampZ = if endSign == -1 then -11.96 else 11.56
		local lampRot = if endSign == -1 then CFrame.identity else CFrame.Angles(0, math.pi, 0)
		if t == "Low" then
			local lamp = add(
				"Headlamp",
				Vector3.new(2.2, 0.45, 0.2),
				CFrame.new(0, -0.85, lampZ) * lampRot,
				lampColor,
				Enum.Material.Neon
			)
			lamp:SetAttribute("EndSign", endSign)
			addHeadlampLights(lamp)
		else
			for _, side in { -1, 1 } do
				local lamp = add(
					"Headlamp",
					Vector3.new(0.7, 0.45, 0.2),
					CFrame.new(side * 1.8, -0.85, lampZ) * lampRot,
					lampColor,
					Enum.Material.Neon
				)
				lamp:SetAttribute("EndSign", endSign)
				addHeadlampLights(lamp)
			end
		end
	end
	if t == "Medium" or t == "High" then
		local cabinLight = Instance.new("PointLight")
		cabinLight.Name = "CabinLight"
		cabinLight.Color = Color3.fromRGB(240, 236, 226)
		cabinLight.Range = 14
		cabinLight.Brightness = 0.30
		cabinLight.Shadows = false
		cabinLight.Parent = chassis
		add("DestBoard", Vector3.new(3.6, 0.55, 0.16), CFrame.new(0, 3.15, -8.92), AMBER_LED, Enum.Material.Neon)
	end
	for _, side in { -1, 1 } do
		add(
			"WaistStripe",
			Vector3.new(0.15, 0.55, 24),
			CFrame.new(side * 4.12, -2.5, 0),
			stripeCol,
			Enum.Material.Metal
		)
		add(
			"CabDoor",
			Vector3.new(0.14, 4.4, 1.8),
			CFrame.new(side * 4.02, -0.2, -5.4),
			DARK_METAL,
			Enum.Material.Metal
		)
		if t == "Medium" or t == "High" then
			add(
				"WalkwayDeck",
				Vector3.new(1.2, 0.25, 23.6),
				CFrame.new(side * 3.5, -2.75, 0),
				STEEL,
				Enum.Material.DiamondPlate
			)
			add(
				"FuelTank",
				Vector3.new(0.4, 1.6, 7.6),
				CFrame.new(side * 2.6, -4.4, 0),
				DARK_METAL,
				Enum.Material.Metal
			)
			local rad = add(
				"RadiatorGrille",
				Vector3.new(0.16, 1.8, 4.4),
				CFrame.new(side * 2.92, 1.3, 8.2),
				DARK_METAL,
				Enum.Material.Metal
			)
			local radGui = sideCanvas(rad, side)
			radGui.Name = "Louvers"
			for lv = 1, 5 do
				paintRect(radGui, 0.06, lv / 6, 0.88, 0.07, STEEL)
			end
			local csw = add(
				"CabSideWindow",
				Vector3.new(0.14, 1.5, 2.2),
				CFrame.new(side * 4.02, 1.9, -5.4),
				WINDOW_GLASS,
				Enum.Material.Glass
			)
			csw.Reflectance = 0.22
		end
		if t == "High" then
			add(
				"Handrail",
				Vector3.new(0.1, 1.6, 23.4),
				CFrame.new(side * 4.05, -1.9, 0),
				AMBER_LED,
				Enum.Material.Metal
			)
			local ditch = add(
				"DitchLight",
				Vector3.new(0.55, 0.55, 0.25),
				CFrame.new(side * 2.1, -2.6, -12.05),
				WARM_LAMP,
				Enum.Material.Neon
			)
			ditch:SetAttribute("EndSign", -1)
			for _, endSign in { -1, 1 } do
				add(
					"Stairwell",
					Vector3.new(1.0, 1.4, 1.0),
					CFrame.new(side * 3.5, -3.5, endSign * 11.4),
					DARK_METAL,
					Enum.Material.Metal
				)
			end
		end
	end
	if t == "High" then
		add("HornCluster", Vector3.new(0.9, 0.35, 1.2), CFrame.new(0, 4.0, -4.5), STEEL, Enum.Material.Metal)
		add("NumberBoard", Vector3.new(2.8, 0.5, 0.2), CFrame.new(0, 2.75, -8.8), WARM_LAMP, Enum.Material.Neon)
		add("Beacon", Vector3.new(0.5, 0.45, 0.5), CFrame.new(0, 4.05, -7.8), AMBER_LED, Enum.Material.Neon)
	end

	return model, count
end

function RailModelKit.buildContainerFlatcar(
	seed: number,
	tier: RailModelRules.QualityTier?,
	loaded: boolean?
): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local sillCol = toColor3(liv.stripe)
	local isLoaded = loaded ~= false
	local cargoKeys = { "Raw", "Materials", "Goods", "Food", "Consumer" }
	local norm = if typeof(seed) == "number"
			and seed == seed
			and math.abs(seed) < math.huge
		then math.abs(math.floor(seed))
		else 0
	local c1 = EconomyConfig.RESOURCES[cargoKeys[(norm % #cargoKeys) + 1]].color
	local c2 = EconomyConfig.RESOURCES[cargoKeys[((norm + 2) % #cargoKeys) + 1]].color

	local cargoKind = RailModelRules.freightCargoVariant(seed)
	local model = Instance.new("Model")
	model.Name = "RailTrailerCar"
	model:SetAttribute("TrainStyle", "Freight")
	model:SetAttribute("FreightCargo", cargoKind)
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: ("Wedge" | "Cylinder")?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false, shape)
	end

	local deck = add("Deck", Vector3.new(8.2, 0.55, 24), CFrame.new(0, -3.9, 0), DARK_METAL, Enum.Material.Metal)
	model.PrimaryPart = deck
	model:SetAttribute("PrimaryOffsetY", -3.9)
	add("Underframe", Vector3.new(6.8, 0.85, 14.0), CFrame.new(0, -4.5, 0), DARK_METAL, Enum.Material.Metal)

	local cargoCodes = { "RAW", "MAT", "GDS", "FOD", "CON" }
	local code1 = cargoCodes[(norm % #cargoKeys) + 1]
	local code2 = cargoCodes[((norm + 2) % #cargoKeys) + 1]
	local cont1: BasePart
	local cont2: BasePart
	if cargoKind == "Tanker" then
		cont1 = add(
			"CargoContainer",
			Vector3.new(10.4, 4.9, 4.9),
			CFrame.new(0, -1.1, -5.6) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(214, 220, 226),
			Enum.Material.Metal,
			"Cylinder"
		)
		cont2 = add(
			"CargoContainer",
			Vector3.new(10.4, 4.9, 4.9),
			CFrame.new(0, -1.1, 5.6) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(198, 206, 214),
			Enum.Material.Metal,
			"Cylinder"
		)
	elseif cargoKind == "Timber" then
		cont1 = add(
			"CargoContainer",
			Vector3.new(7.4, 4.4, 10.6),
			CFrame.new(0, -1.4, -5.6),
			Color3.fromRGB(146, 102, 62),
			Enum.Material.WoodPlanks
		)
		cont2 = add(
			"CargoContainer",
			Vector3.new(7.4, 4.4, 10.6),
			CFrame.new(0, -1.4, 5.6),
			Color3.fromRGB(132, 88, 52),
			Enum.Material.WoodPlanks
		)
	elseif cargoKind == "SteelCoil" then
		cont1 = add(
			"CargoContainer",
			Vector3.new(4.6, 5.0, 5.0),
			CFrame.new(0, -1.15, -5.4) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(118, 128, 138),
			Enum.Material.Metal,
			"Cylinder"
		)
		cont2 = add(
			"CargoContainer",
			Vector3.new(4.6, 5.0, 5.0),
			CFrame.new(0, -1.15, 5.4) * CFrame.Angles(0, math.pi / 2, 0),
			Color3.fromRGB(102, 112, 124),
			Enum.Material.Metal,
			"Cylinder"
		)
	else
		cont1 = add("CargoContainer", Vector3.new(7.4, 5.2, 10.6), CFrame.new(0, -1.0, -5.6), c1, Enum.Material.Metal)
		cont2 = add("CargoContainer", Vector3.new(7.4, 5.2, 10.6), CFrame.new(0, -1.0, 5.6), c2, Enum.Material.Metal)
	end
	cont1.Transparency = if isLoaded then 0 else 1
	cont2.Transparency = if isLoaded then 0 else 1

	if isLoaded and (t == "Medium" or t == "High") then
		for idx, container in { cont1, cont2 } do
			local code = if idx == 1 then code1 else code2
			for _, side in { -1, 1 } do
				local gui = sideCanvas(container, side)
				if cargoKind == "Tanker" then
					paintRect(gui, 0.42, 0, 0.16, 1, Color3.fromRGB(224, 152, 28))
					paintRect(gui, 0.46, 0, 0.08, 1, Color3.fromRGB(192, 46, 42))
				elseif cargoKind == "Timber" then
					for strap = 1, 3 do
						paintRect(gui, strap / 4 - 0.025, 0, 0.05, 1, DARK_METAL)
					end
				elseif cargoKind == "SteelCoil" then
					paintRect(gui, 0.18, 0, 0.08, 1, Color3.fromRGB(226, 168, 36))
					paintRect(gui, 0.74, 0, 0.08, 1, Color3.fromRGB(226, 168, 36))
				else
					local shadow = container.Color:Lerp(DARK_METAL, 0.28)
					paintRect(gui, 0, 0, 1, 0.06, shadow)
					paintRect(gui, 0, 0.94, 1, 0.06, shadow)
					for rib = 1, 10 do
						paintRect(gui, rib / 11, 0.08, 0.016, 0.84, shadow)
					end
					local badge = Instance.new("TextLabel")
					badge.Size = UDim2.fromScale(0.38, 0.36)
					badge.Position = UDim2.fromScale(0.06, 0.14)
					badge.BackgroundColor3 = DARK_METAL
					badge.BackgroundTransparency = 0.16
					badge.BorderSizePixel = 0
					badge.Font = Enum.Font.GothamBold
					badge.TextScaled = true
					badge.TextColor3 = WARM_LAMP
					badge.Text = "FREIGHT · " .. code
					badge.Parent = gui
				end
			end
		end
	end

	if t == "Far" then
		return model, count
	end

	add("SideSillStripe", Vector3.new(8.3, 0.25, 24), CFrame.new(0, -3.7, 0), sillCol, Enum.Material.Metal)
	for _, endSign in { -1, 1 } do
		add(
			"BulkheadEnd",
			Vector3.new(8.0, 2.2, 0.4),
			CFrame.new(0, -2.6, endSign * 11.8),
			DARK_METAL,
			Enum.Material.Metal
		)
		addBogieWithWheels(add, t, endSign * 7.5, 1.10)
		add("Coupler", Vector3.new(1.2, 0.5, 1.6), CFrame.new(0, -4.4, endSign * 12.6), STEEL, Enum.Material.Metal)
		if t == "Medium" or t == "High" then
			for _, side in { -1, 1 } do
				add(
					"TwistLockCorner",
					Vector3.new(0.45, 0.45, 0.45),
					CFrame.new(side * 3.7, -3.4, endSign * 10.8),
					AMBER_LED,
					Enum.Material.Metal
				)
			end
		end
	end

	if t == "High" then
		local rearMarker =
			add("Headlamp", Vector3.new(1.6, 0.35, 0.18), CFrame.new(0, -2.9, 12.05), TAIL_LAMP, Enum.Material.Neon)
		rearMarker:SetAttribute("EndSign", 1)
		for _, side in { -1, 1 } do
			add(
				"AirBrakeTank",
				Vector3.new(4.2, 0.95, 0.95),
				CFrame.new(side * 2.4, -4.35, 0) * CFrame.Angles(0, math.pi / 2, 0),
				STEEL,
				Enum.Material.Metal,
				"Cylinder"
			)
			for _, cz in { -8.0, 8.0 } do
				add(
					"SideStake",
					Vector3.new(0.28, 2.2, 0.28),
					CFrame.new(side * 4.05, -2.6, cz),
					STEEL,
					Enum.Material.Metal
				)
			end
			add(
				"BrakeWheelPost",
				Vector3.new(0.24, 1.6, 0.24),
				CFrame.new(side * 3.6, -2.9, 11.9),
				AMBER_LED,
				Enum.Material.Metal
			)
		end
		for _, endSign in { -1, 1 } do
			local sill = add(
				"EndSillBeam",
				Vector3.new(8.2, 0.55, 0.35),
				CFrame.new(0, -3.95, endSign * 12.15),
				AMBER_LED,
				Enum.Material.Metal
			)
			local sillGui = sideCanvas(sill, 1)
			sillGui.Face = if endSign < 0 then Enum.NormalId.Front else Enum.NormalId.Back
			for stripeIdx = 0, 5 do
				paintRect(sillGui, stripeIdx / 6, 0, 0.08, 1, DARK_METAL)
			end
		end
		for _, cz in { -5.6, 5.6 } do
			local rib = add(
				"CargoContainer",
				Vector3.new(7.55, 0.6, 0.5),
				CFrame.new(0, 1.35, cz),
				DARK_METAL,
				Enum.Material.Metal
			)
			rib.Transparency = if isLoaded then 0 else 1
		end
	end

	return model, count
end

function RailModelKit.buildDepot(seed: number, tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local liv = RailModelRules.liveryForStyle("Freight", seed)
	local stripeCol = toColor3(liv.stripe)

	local model = Instance.new("Model")
	model.Name = "RailDepot"
	local count = 0
	local function add(
		name: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		mat: Enum.Material,
		collidable: boolean?
	): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, collidable == true)
	end

	local basePad =
		add("BasePad", Vector3.new(28, 0.5, 56), CFrame.new(0, 0.25, 0), CONCRETE, Enum.Material.Concrete, true)
	model.PrimaryPart = basePad
	add(
		"TrackBed",
		Vector3.new(6.8, GEO.BALLAST_HEIGHT, 56.25),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		BALLAST,
		Enum.Material.Pebble,
		false
	)

	if t == "Far" then
		add("ShedBody", Vector3.new(14, 10, 44), CFrame.new(0, 5.2, 0), DARK_METAL, Enum.Material.Metal, true)
		add("Roof", Vector3.new(15, 0.8, 46), CFrame.new(0, 10.6, 0), STEEL, Enum.Material.Metal, false)
		add("Stripe", Vector3.new(14.4, 0.5, 44), CFrame.new(0, 9.2, 0), stripeCol, Enum.Material.Metal, false)
		add("OfficeWing", Vector3.new(8, 6, 14), CFrame.new(-10, 3.2, 0), CONCRETE, Enum.Material.Concrete, true)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, 56.25),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	for _, side in { -1, 1 } do
		add("SideWall", Vector3.new(0.8, 10.5, 44), CFrame.new(side * 6.8, 5.5, 0), STEEL, Enum.Material.Metal, true)
		add(
			"WalkwayApron",
			Vector3.new(5.5, 0.6, 54),
			CFrame.new(side * 9.8, 0.8, 0),
			CONCRETE,
			Enum.Material.Concrete,
			true
		)
		add(
			"FloodlightPost",
			Vector3.new(0.4, 8.5, 0.4),
			CFrame.new(side * 12, 4.5, -24),
			DARK_METAL,
			Enum.Material.Metal,
			false
		)
	end
	add("RoofShed", Vector3.new(14.8, 0.8, 45), CFrame.new(0, 11.1, 0), DARK_METAL, Enum.Material.Metal, false)
	add("HeaderFront", Vector3.new(14.0, 2.6, 0.6), CFrame.new(0, 9.6, -22), DARK_METAL, Enum.Material.Metal, false)
	add("HeaderBack", Vector3.new(14.0, 2.6, 0.6), CFrame.new(0, 9.6, 22), DARK_METAL, Enum.Material.Metal, false)
	add("OfficeBlock", Vector3.new(6.0, 6.4, 14.0), CFrame.new(-10.5, 3.7, 4), CONCRETE, Enum.Material.Concrete, true)
	add("DestBoard", Vector3.new(5.2, 1.2, 0.3), CFrame.new(0, 9.5, -22.4), AMBER_LED, Enum.Material.Neon, false)
	add("FasciaStripe", Vector3.new(14.9, 0.5, 45.2), CFrame.new(0, 10.7, 0), stripeCol, Enum.Material.Metal, false)

	if t == "Medium" or t == "High" then
		for _, sz in { -18, -6, 6, 18 } do
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.55),
				CFrame.new(0, GEO.SLEEPER_Y, sz),
				SLEEPER,
				Enum.Material.Concrete,
				false
			)
		end
		for _, endSign in { -1, 1 } do
			add(
				"BayDoorFrame",
				Vector3.new(1.0, 9.0, 0.8),
				CFrame.new(endSign * 5.6, 4.8, -22),
				AMBER_LED,
				Enum.Material.Metal,
				false
			)
			add(
				"ToolCabinet",
				Vector3.new(1.6, 3.2, 3.6),
				CFrame.new(-5.2, 2.2, endSign * 12),
				DARK_METAL,
				Enum.Material.Metal,
				false
			)
			add(
				"Skylight",
				Vector3.new(4.2, 0.3, 14.0),
				CFrame.new(endSign * 3.2, 11.55, 0),
				GLASS,
				Enum.Material.Glass,
				false
			)
		end
	end

	if t == "High" then
		for _, sz in { -16, -6, 6, 16 } do
			add("RoofTruss", Vector3.new(13.0, 0.5, 0.5), CFrame.new(0, 10.2, sz), STEEL, Enum.Material.Metal, false)
		end
		for _, side in { -1, 1 } do
			add(
				"CraneGantry",
				Vector3.new(0.8, 0.8, 38),
				CFrame.new(side * 4.5, 9.2, 0),
				AMBER_LED,
				Enum.Material.Metal,
				false
			)
			add(
				"CatenaryMast",
				Vector3.new(0.32, GEO.CATENARY_MAST_HEIGHT, 0.32),
				CFrame.new(side * 5.6, GEO.CATENARY_MAST_HEIGHT * 0.5, 25),
				STEEL,
				Enum.Material.Metal,
				false
			)
			add(
				"FloodLampHead",
				Vector3.new(0.9, 0.35, 0.9),
				CFrame.new(side * 12, 8.9, -24),
				WARM_LAMP,
				Enum.Material.Neon,
				false
			)
		end
	end

	return model, count
end

function RailModelKit.buildTrackSegment(
	shape: string,
	tier: RailModelRules.QualityTier?,
	elevation: number?,
	rampSlope: number?
): (Model, number)
	local t = resolveTier(tier)
	local elev = math.clamp(elevation or 0, 0, 2)
	local elevH = elev * 12
	local cellLen = Config.GRID_SIZE
	local half = cellLen * 0.5
	local slope = if shape == "Straight" and elev >= 1 and (rampSlope == 1 or rampSlope == -1) then rampSlope else 0
	local pitch = slope * math.atan2(12, cellLen)

	local model = Instance.new("Model")
	model.Name = "RailTrack_" .. shape
	local count = 0
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false)
	end

	local deckMat = if elev >= 1 then Enum.Material.Concrete else Enum.Material.Pebble
	local deckColor = if elev >= 1 then CONCRETE else BALLAST

	if shape == "CurveLeft" or shape == "CurveRight" then
		local sign = if shape == "CurveRight" then 1 else -1
		local deckW = if elev >= 1 then 7.6 else 6.8
		local anchor = add(
			"Ballast",
			Vector3.new(deckW, GEO.BALLAST_HEIGHT, cellLen + 0.25),
			CFrame.new(0, GEO.BALLAST_Y, 0),
			deckColor,
			deckMat
		)
		model.PrimaryPart = anchor

		if t == "Far" then
			add(
				"RailStrip",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(sign * half * 0.45, GEO.RAIL_Y, -half * 0.45) * CFrame.Angles(0, -sign * math.rad(45), 0),
				STEEL,
				Enum.Material.Metal
			)
			return model, count
		end

		local arcCenter = Vector3.new(sign * half, 0, -half)
		local pStart = Vector3.new(0, 0, -half)
		local pEnd = Vector3.new(sign * half, 0, -cellLen)
		local arcChordCf = CFrame.lookAt((pStart + pEnd) * 0.5, pEnd)

		if t == "Low" then
			if elev >= 1 then
				add(
					"Pier",
					Vector3.new(2.8, elevH, 2.8),
					CFrame.new(0, -elevH * 0.5, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
			else
				add(
					"BallastArc",
					Vector3.new(7.4, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
					arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
					deckColor,
					deckMat
				)
			end
			add(
				"RailStrip",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(0, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
			add(
				"RailStripArc",
				Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, (pEnd - pStart).Magnitude + 0.6),
				arcChordCf * CFrame.new(0, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
			return model, count
		end

		-- Medium (8 parts) and High (12 parts): twin lead rails + concentric inner/outer curved chords
		for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
			add(
				"Rail",
				Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, cellLen + 0.25),
				CFrame.new(rx, GEO.RAIL_Y, 0),
				STEEL,
				Enum.Material.Metal
			)
		end

		if elev >= 1 then
			add("Pier", Vector3.new(2.8, elevH, 2.8), CFrame.new(0, -elevH * 0.5, 0), CONCRETE, Enum.Material.Concrete)
			if t == "High" then
				add(
					"BallastArc",
					Vector3.new(deckW + 0.8, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
					arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
					deckColor,
					deckMat
				)
				add(
					"Parapet",
					Vector3.new(0.45, 1.25, cellLen + 0.25),
					CFrame.new(-sign * 3.6, 0.625, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
			end
		else
			add(
				"BallastArc",
				Vector3.new(7.4, GEO.BALLAST_HEIGHT, (pEnd - pStart).Magnitude + 1.4),
				arcChordCf * CFrame.new(0, GEO.BALLAST_Y, 0),
				deckColor,
				deckMat
			)
		end

		local arcSteps = if t == "High" then 3 else 2
		for stepIdx = 1, arcSteps do
			local a0 = ((stepIdx - 1) / arcSteps) * (math.pi * 0.5)
			local a1 = (stepIdx / arcSteps) * (math.pi * 0.5)
			for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
				local rRad = half - sign * rx
				local rp0 = arcCenter + Vector3.new(-sign * rRad * math.cos(a0), 0, -rRad * math.sin(a0))
				local rp1 = arcCenter + Vector3.new(-sign * rRad * math.cos(a1), 0, -rRad * math.sin(a1))
				local rMid = (rp0 + rp1) * 0.5
				add(
					"Rail",
					Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, (rp1 - rp0).Magnitude + 0.35),
					CFrame.lookAt(rMid, rp1) * CFrame.new(0, GEO.RAIL_Y, 0),
					STEEL,
					Enum.Material.Metal
				)
			end
		end

		if t == "High" and elev == 0 then
			local am = math.pi * 0.25
			local tanDir = arcCenter + Vector3.new(-sign * half * math.cos(am + 0.05), 0, -half * math.sin(am + 0.05))
			local sPos = arcCenter + Vector3.new(-sign * half * math.cos(am), 0, -half * math.sin(am))
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.new(0, GEO.SLEEPER_Y, 0),
				SLEEPER,
				Enum.Material.Concrete
			)
			add(
				"Sleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				CFrame.lookAt(sPos, tanDir) * CFrame.new(0, GEO.SLEEPER_Y, 0),
				SLEEPER,
				Enum.Material.Concrete
			)
		end
		return model, count
	end

	local len = (if slope ~= 0 then math.sqrt(cellLen * cellLen + 144) else cellLen) + 0.25
	local deckSize = Vector3.new(if elev >= 1 then 7.6 else 6.8, GEO.BALLAST_HEIGHT, len)
	local ballast = add("Ballast", deckSize, CFrame.new(0, GEO.BALLAST_Y, 0), deckColor, deckMat)
	model.PrimaryPart = ballast

	if t == "Far" then
		add(
			"RailStrip",
			Vector3.new(GEO.GAUGE + 0.2, GEO.RAIL_HEIGHT, len),
			CFrame.new(0, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, len),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	if elev >= 1 then
		local pierH = if slope ~= 0 then math.max(1, elevH - 6) else elevH
		local pierRot = if slope ~= 0 then CFrame.Angles(-pitch, 0, 0) else CFrame.identity
		if t == "Low" then
			add(
				"Pier",
				Vector3.new(2.8, pierH, 2.8),
				pierRot * CFrame.new(0, -pierH * 0.5, 0),
				CONCRETE,
				Enum.Material.Concrete
			)
		else
			for _, px in { -4.6, 4.6 } do
				add(
					"BridgePier",
					Vector3.new(1.6, pierH, 1.8),
					pierRot * CFrame.new(px, -pierH * 0.5, 0),
					CONCRETE,
					Enum.Material.Concrete
				)
				add(
					"BridgeGirder",
					Vector3.new(0.55, 1.85, len),
					CFrame.new(px * 0.78, -0.35, 0),
					STEEL,
					Enum.Material.Metal
				)
			end
		end
	end

	local sleepers = if elev >= 1
		then (if t == "Low" then 0 elseif t == "Medium" then 1 else 3)
		elseif t == "Low" then 1
		elseif t == "Medium" then 5
		else 7
	for s = 1, sleepers do
		local zOff = -len * 0.4 + (s - 1) * (len * 0.8 / math.max(1, sleepers - 1))
		if sleepers == 1 then
			zOff = 0
		end
		add(
			"Sleeper",
			Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
			CFrame.new(0, GEO.SLEEPER_Y, zOff),
			SLEEPER,
			Enum.Material.Concrete
		)
	end

	if t == "High" then
		add(
			"CatenaryMast",
			Vector3.new(0.32, GEO.CATENARY_MAST_HEIGHT, 0.32),
			CFrame.new(GEO.CATENARY_MAST_X, GEO.CATENARY_MAST_HEIGHT * 0.5, 0),
			STEEL,
			Enum.Material.Metal
		)
		add(
			"CatenaryArm",
			Vector3.new(6.0, 0.22, 0.22),
			CFrame.new(-2.6, GEO.CATENARY_ARM_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	return model, count
end

function RailModelKit.buildLevelCrossing(tier: RailModelRules.QualityTier?): (Model, number)
	local t = resolveTier(tier)
	local model = Instance.new("Model")
	model.Name = "RailLevelCrossing"
	local count = 0
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): BasePart
		count += 1
		return makePart(model, name, size, cf, color, mat, false)
	end

	local len = Config.GRID_SIZE + 0.25
	local apron = add(
		"Apron",
		Vector3.new(12.4, GEO.BALLAST_HEIGHT, len),
		CFrame.new(0, GEO.BALLAST_Y, 0),
		CONCRETE,
		Enum.Material.Concrete
	)
	model.PrimaryPart = apron

	if t == "Far" then
		add("Beacon", Vector3.new(1, 3, 1), CFrame.new(-5.5, 1.6, -4.5), TAIL_LAMP, Enum.Material.Neon)
		return model, count
	end

	for _, rx in { -GEO.GAUGE_HALF, GEO.GAUGE_HALF } do
		add(
			"Rail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, len),
			CFrame.new(rx, GEO.RAIL_Y, 0),
			STEEL,
			Enum.Material.Metal
		)
	end

	for _, side in { -1, 1 } do
		add("Post", Vector3.new(0.4, 5.2, 0.4), CFrame.new(side * 5.2, 2.6, side * 4.5), STEEL, Enum.Material.Metal)
		if t == "Medium" or t == "High" then
			local lamp = add(
				"StopLamp",
				Vector3.new(0.5, 0.5, 0.3),
				CFrame.new(side * 5.2, 4.4, side * 4.2),
				TAIL_LAMP,
				Enum.Material.Neon
			)
			lamp:SetAttribute("CrossingSide", side)
			local arm = add(
				"GateArm",
				Vector3.new(5.4, 0.2, 0.2),
				CFrame.new(side * 2.5, 2.2, side * 4.5),
				Color3.fromRGB(235, 235, 235),
				Enum.Material.SmoothPlastic
			)
			arm:SetAttribute("CrossingSide", side)
			arm:SetAttribute("PivotX", side * 5.2)
			arm:SetAttribute("PivotY", 2.2)
			arm:SetAttribute("PivotZ", side * 4.5)
			arm:SetAttribute("BaseLocalPos", Vector3.new(side * 2.5, 2.2, side * 4.5))
			local tip = add(
				"GateTip",
				Vector3.new(1.4, 0.22, 0.22),
				CFrame.new(side * 0.4, 2.2, side * 4.5),
				TAIL_LAMP,
				Enum.Material.SmoothPlastic
			)
			tip:SetAttribute("CrossingSide", side)
			tip:SetAttribute("PivotX", side * 5.2)
			tip:SetAttribute("PivotY", 2.2)
			tip:SetAttribute("PivotZ", side * 4.5)
			tip:SetAttribute("BaseLocalPos", Vector3.new(side * 0.4, 2.2, side * 4.5))
		end
		if t == "High" then
			add(
				"Crossbuck",
				Vector3.new(2.0, 0.35, 0.12),
				CFrame.new(side * 5.2, 4.9, side * 4.3) * CFrame.Angles(0, 0, math.rad(35)),
				WARM_LAMP,
				Enum.Material.SmoothPlastic
			)
			local pedGate = add(
				"PedGate",
				Vector3.new(1.8, 0.16, 0.16),
				CFrame.new(side * 4.2, 1.8, side * 4.5),
				AMBER_LED,
				Enum.Material.SmoothPlastic
			)
			pedGate:SetAttribute("CrossingSide", side)
			pedGate:SetAttribute("PivotX", side * 5.2)
			pedGate:SetAttribute("PivotY", 2.2)
			pedGate:SetAttribute("PivotZ", side * 4.5)
			pedGate:SetAttribute("BaseLocalPos", Vector3.new(side * 4.2, 1.8, side * 4.5))
			add(
				"ControlBox",
				Vector3.new(1.2, 2.0, 1.0),
				CFrame.new(side * 6.4, 1.0, side * 4.5),
				DARK_METAL,
				Enum.Material.Metal
			)
		end
	end
	if t == "Low" then
		add(
			"SignPlate",
			Vector3.new(1.8, 0.6, 0.15),
			CFrame.new(-5.2, 3.6, -4.3),
			AMBER_LED,
			Enum.Material.SmoothPlastic
		)
	end

	return model, count
end

local SIGNAL_LAMP_DIM = Color3.fromRGB(28, 32, 36)
local SIGNAL_LAMP_RED = Color3.fromRGB(255, 58, 52)
local SIGNAL_LAMP_YELLOW = Color3.fromRGB(255, 198, 42)
local SIGNAL_LAMP_GREEN = Color3.fromRGB(48, 232, 128)

-- Both colour and blade angle show the requested path in either travel direction.
function RailModelKit.setTurnoutStand(stand: Model, branch: boolean)
	if stand:GetAttribute("PreferBranch") == branch then
		return
	end
	local blade = stand:FindFirstChild("Blade")
	local post = stand.PrimaryPart
	if blade and blade:IsA("BasePart") and post then
		local sign = if stand:GetAttribute("BranchLeft") then 1 else -1
		blade.CFrame = post.CFrame
			* CFrame.new(0, 1.85, 0)
			* CFrame.Angles(0, 0, if branch then sign * math.pi / 4 else 0)
		blade.Color = if branch then SIGNAL_LAMP_YELLOW else SIGNAL_LAMP_GREEN
		stand:SetAttribute("PreferBranch", branch)
	end
end

function RailModelKit.buildTurnoutStand(branchLeft: boolean): Model
	local stand = Instance.new("Model")
	stand.Name = "TurnoutStand"
	stand:SetAttribute("BranchLeft", branchLeft)
	stand.PrimaryPart =
		makePart(stand, "Post", Vector3.new(0.32, 3.6, 0.32), CFrame.new(), STEEL, Enum.Material.Metal, false)
	makePart(
		stand,
		"Plinth",
		Vector3.new(1.4, 0.42, 1.4),
		CFrame.new(0, -1.6, 0),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	makePart(
		stand,
		"Target",
		Vector3.new(2.1, 2.1, 0.32),
		CFrame.new(0, 1.85, 0),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	makePart(stand, "Blade", Vector3.new(0.4, 1.65, 0.4), CFrame.new(), SIGNAL_LAMP_GREEN, Enum.Material.Neon, false)
	RailModelKit.setTurnoutStand(stand, false)
	return stand
end

--[[ Updates aspect lamp colors only when CurrentAspect changes. ]]
function RailModelKit.setSignalAspect(signalModel: Model, aspect: string)
	local norm = if aspect == "RED" or aspect == "YELLOW" then aspect else "GREEN"
	if signalModel:GetAttribute("CurrentAspect") == norm then
		return
	end
	signalModel:SetAttribute("CurrentAspect", norm)
	signalModel:SetAttribute("BlockAspect", norm)
	local redLamp = signalModel:FindFirstChild("RedLamp")
	local yellowLamp = signalModel:FindFirstChild("YellowLamp")
	local greenLamp = signalModel:FindFirstChild("GreenLamp")
	local function applyLamp(lamp: Instance?, active: boolean, litColor: Color3)
		if lamp and lamp:IsA("BasePart") then
			lamp.Color = if active then litColor else SIGNAL_LAMP_DIM
			lamp.Material = if active then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
	applyLamp(redLamp, norm == "RED", SIGNAL_LAMP_RED)
	applyLamp(yellowLamp, norm == "YELLOW", SIGNAL_LAMP_YELLOW)
	applyLamp(greenLamp, norm == "GREEN", SIGNAL_LAMP_GREEN)
end

--[[ Builds a compact 5-part wayside block signal head. ]]
function RailModelKit.buildSignalHead(initialAspect: string?): Model
	local model = Instance.new("Model")
	model.Name = "RailSignalHead"
	local post =
		makePart(model, "Post", Vector3.new(0.32, 9.2, 0.32), CFrame.new(0, 4.6, 0), STEEL, Enum.Material.Metal, false)
	model.PrimaryPart = post
	makePart(
		model,
		"HeadBox",
		Vector3.new(1.1, 3.2, 0.55),
		CFrame.new(0, 9.4, 0),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	makePart(
		model,
		"RedLamp",
		Vector3.new(0.56, 0.56, 0.62),
		CFrame.new(0, 10.25, -0.04),
		SIGNAL_LAMP_DIM,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"YellowLamp",
		Vector3.new(0.56, 0.56, 0.62),
		CFrame.new(0, 9.4, -0.04),
		SIGNAL_LAMP_DIM,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		model,
		"GreenLamp",
		Vector3.new(0.56, 0.56, 0.62),
		CFrame.new(0, 8.55, -0.04),
		SIGNAL_LAMP_DIM,
		Enum.Material.SmoothPlastic,
		false
	)
	RailModelKit.setSignalAspect(model, initialAspect or "GREEN")
	return model
end

--[[ Builds a metallic Scharfenberg coupler drawbar linking two coupled train units. ]]
function RailModelKit.buildCouplerLink(parent: Instance?): BasePart
	local link = Instance.new("Part")
	link.Name = "CouplerLink"
	link.Size = Vector3.new(1.3, 0.75, 4.4)
	link.Color = STEEL
	link.Material = Enum.Material.Metal
	link.Anchored = true
	link.CanCollide = false
	link.TopSurface = Enum.SurfaceType.Smooth
	link.BottomSurface = Enum.SurfaceType.Smooth
	link:SetAttribute("GangwayOffsetY", -4.15)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CouplerLockBand"
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(64, 128)
	gui.MaxDistance = 90
	gui.Parent = link
	paintRect(gui, 0, 0.42, 1, 0.16, AMBER_LED)
	if parent then
		link.Parent = parent
	end
	return link
end

function RailModelKit.getCabAccentColor(): Color3
	return STEEL
end

function RailModelKit.getInteriorWarmthColor(): Color3
	return WARM_LAMP
end

function RailModelKit.getHeadlampColor(): Color3
	return WARM_LAMP
end

function RailModelKit.getTailLampColor(): Color3
	return TAIL_LAMP
end

function RailModelKit.getSleeperColor(): Color3
	return SLEEPER
end

function RailModelKit.getBallastColor(): Color3
	return BALLAST
end

function RailModelKit.getWindowGlassColor(): Color3
	return WINDOW_GLASS
end

function RailModelKit.getCouplerMetalColor(): Color3
	return STEEL
end

function RailModelKit.getAmberLedColor(): Color3
	return AMBER_LED
end

function RailModelKit.getPantographMetalColor(): Color3
	return DARK_METAL
end

return RailModelKit
