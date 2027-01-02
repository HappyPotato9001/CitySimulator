--!strict
--[[
	Commuter-rail station architectural & interactive upgrade kit.
	Adds full 224-stud rail-to-rail continuity, tactile yellow platform edges,
	emerald commuter station nameboards, overhead dual-sided live clock &
	next-train LED displays, IC ticket gates, sit-able benches, and animated
	sliding platform home doors without modifying base RailModelKit ceilings.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local RailModelRules = require(ReplicatedStorage.Shared.RailModelRules)

local RailStationKit = {}

local GEO = RailModelRules.TRACK_GEOMETRY

local STEEL = Color3.fromRGB(168, 174, 182)
local DARK_METAL = Color3.fromRGB(40, 45, 52)
local PLATFORM_TILE = Color3.fromRGB(192, 194, 196)
local BALLAST = Color3.fromRGB(122, 118, 112)
local SLEEPER = Color3.fromRGB(98, 94, 90)
local LINE_GREEN = Color3.fromRGB(0, 152, 74)
local SAFETY_YELLOW = Color3.fromRGB(242, 198, 34)
local GLASS_TINT = Color3.fromRGB(178, 214, 232)
local DOOR_SILVER = Color3.fromRGB(216, 222, 228)
local LED_BG = Color3.fromRGB(16, 20, 26)
local LED_AMBER = Color3.fromRGB(255, 196, 62)
local LED_GREEN = Color3.fromRGB(76, 228, 128)
local LED_CYAN = Color3.fromRGB(96, 212, 255)
local LED_WHITE = Color3.fromRGB(240, 244, 248)
local DOOR_LAMP_IDLE = Color3.fromRGB(140, 152, 166)
local DOOR_LAMP_OPEN = Color3.fromRGB(58, 224, 118)
local DOOR_LAMP_WARN = Color3.fromRGB(255, 178, 48)
local WARM_LAMP = Color3.fromRGB(255, 228, 176)

local DEFAULT_IC_BALANCE = 1000
local IC_FARE = 180
local IC_RECHARGE_AMOUNT = 1000
local IC_MAX_BALANCE = 9999
local VENDING_PRICE = 120

local function getICBalance(plr: Player): number
	local cur = plr:GetAttribute("ICCardBalance")
	if typeof(cur) ~= "number" then
		plr:SetAttribute("ICCardBalance", DEFAULT_IC_BALANCE)
		return DEFAULT_IC_BALANCE
	end
	return math.max(0, math.floor(cur))
end

local function emitICCardEvent(plr: Player?, text: string, kind: "success" | "info" | "warning")
	if not plr then
		return
	end
	plr:SetAttribute("ICCardLastEvent", text)
	plr:SetAttribute("ICCardLastEventKind", kind)
	local seq = tonumber(plr:GetAttribute("ICCardEventSeq")) or 0
	plr:SetAttribute("ICCardEventSeq", seq + 1)
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	collide: boolean?,
	shape: "Wedge"?
): BasePart
	local p: BasePart
	if shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		local block = Instance.new("Part")
		block.TopSurface = Enum.SurfaceType.Smooth
		block.BottomSurface = Enum.SurfaceType.Smooth
		p = block
	end
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CastShadow = false
	p.Parent = parent
	return p
end

function RailStationKit.formatClockTime(clockTime: number): string
	if typeof(clockTime) ~= "number" or clockTime ~= clockTime then
		return "00:00"
	end
	local wrapped = clockTime % 24
	if wrapped < 0 then
		wrapped += 24
	end
	local totalMinutes = math.floor(wrapped * 60 + 0.5) % (24 * 60)
	local hh = math.floor(totalMinutes / 60)
	local mm = totalMinutes % 60
	return string.format("%02d:%02d", hh, mm)
end

local function buildContinuousTrackSpan(
	folder: Instance,
	baseCf: CFrame,
	trackX: number,
	zMin: number,
	zMax: number,
	withBallastAndSleepers: boolean,
	withCatenary: boolean
)
	local length = zMax - zMin
	local zMid = (zMin + zMax) * 0.5
	if withBallastAndSleepers then
		makePart(
			folder,
			"ApproachBallast",
			Vector3.new(6.8, GEO.BALLAST_HEIGHT, length),
			baseCf * CFrame.new(trackX, GEO.BALLAST_Y, zMid),
			BALLAST,
			Enum.Material.Pebble,
			false
		)
	end
	for _, side in { -1, 1 } do
		makePart(
			folder,
			"ApproachRail",
			Vector3.new(GEO.RAIL_WIDTH, GEO.RAIL_HEIGHT, length),
			baseCf * CFrame.new(trackX + side * GEO.GAUGE_HALF, GEO.RAIL_Y, zMid),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	if withBallastAndSleepers then
		local z = zMin + 4
		while z <= zMax - 4 do
			makePart(
				folder,
				"ApproachSleeper",
				Vector3.new(5.2, GEO.SLEEPER_HEIGHT, 0.45),
				baseCf * CFrame.new(trackX, GEO.SLEEPER_Y, z),
				SLEEPER,
				Enum.Material.Concrete,
				false
			)
			z += 8
		end
	end
	if withCatenary then
		local z = zMin + 16
		while z <= zMax - 16 do
			for _, side in { -1, 1 } do
				makePart(
					folder,
					"CatenaryMast",
					Vector3.new(0.28, GEO.CATENARY_MAST_HEIGHT, 0.28),
					baseCf * CFrame.new(trackX + side * 4.4, GEO.CATENARY_MAST_HEIGHT * 0.5, z),
					DARK_METAL,
					Enum.Material.Metal,
					false
				)
			end
			makePart(
				folder,
				"CatenaryCrossbar",
				Vector3.new(9.2, 0.24, 0.24),
				baseCf * CFrame.new(trackX, GEO.CATENARY_ARM_Y + 0.4, z),
				STEEL,
				Enum.Material.Metal,
				false
			)
			z += 32
		end
		makePart(
			folder,
			"ContactWire",
			Vector3.new(0.08, 0.08, length),
			baseCf * CFrame.new(trackX, GEO.CATENARY_ARM_Y, zMid),
			DARK_METAL,
			Enum.Material.Metal,
			false
		)
	end
end

local function buildNameboardGui(
	part: BasePart,
	face: Enum.NormalId,
	stationCode: string,
	stationName: string,
	platformLabel: string
)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "StationNameGui_" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.AlwaysOnTop = false
	gui.Parent = part

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = LED_WHITE
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(28, 34, 44)
	border.Thickness = 2
	border.Parent = bg
	local topAccent = Instance.new("Frame")
	topAccent.Size = UDim2.fromScale(1, 0.06)
	topAccent.BackgroundColor3 = LINE_GREEN
	topAccent.BorderSizePixel = 0
	topAccent.Parent = bg

	local band = Instance.new("Frame")
	band.Size = UDim2.fromScale(1, 0.24)
	band.Position = UDim2.fromScale(0, 0.76)
	band.BackgroundColor3 = LINE_GREEN
	band.BorderSizePixel = 0
	band.Parent = bg

	local badge = Instance.new("TextLabel")
	badge.Size = UDim2.fromScale(0.22, 0.52)
	badge.Position = UDim2.fromScale(0.04, 0.14)
	badge.BackgroundColor3 = LINE_GREEN
	badge.BorderSizePixel = 0
	badge.Font = Enum.Font.GothamBold
	badge.Text = stationCode
	badge.TextColor3 = LED_WHITE
	badge.TextScaled = true
	badge.Parent = bg
	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.16, 0)
	badgeCorner.Parent = badge

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(0.56, 0.56)
	title.Position = UDim2.fromScale(0.28, 0.10)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.Text = stationName
	title.TextColor3 = Color3.fromRGB(22, 26, 32)
	title.TextScaled = true
	title.Parent = bg

	local plat = Instance.new("TextLabel")
	plat.Size = UDim2.fromScale(0.14, 0.46)
	plat.Position = UDim2.fromScale(0.84, 0.16)
	plat.BackgroundColor3 = Color3.fromRGB(28, 34, 44)
	plat.BorderSizePixel = 0
	plat.Font = Enum.Font.GothamBold
	plat.Text = platformLabel
	plat.TextColor3 = LED_WHITE
	plat.TextScaled = true
	plat.Parent = bg

	local lineText = Instance.new("TextLabel")
	lineText.Size = UDim2.fromScale(1, 1)
	lineText.BackgroundTransparency = 1
	lineText.Font = Enum.Font.GothamBold
	lineText.Text = "METRO RAIL TRANSIT  ·  BOARD AT MARKED DOORS"
	lineText.TextColor3 = LED_WHITE
	lineText.TextScaled = true
	lineText.Parent = band
end

local function createInfoBoardFace(board: BasePart, face: Enum.NormalId, platformLabel: string, stationCode: string)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "InfoScreenGui_" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 42
	gui.AlwaysOnTop = false
	gui.Parent = board

	local root = Instance.new("Frame")
	root.Name = "ScreenRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = LED_BG
	root.BorderSizePixel = 0
	root.Parent = gui

	local headerBar = Instance.new("Frame")
	headerBar.Size = UDim2.fromScale(1, 0.30)
	headerBar.BackgroundColor3 = LINE_GREEN
	headerBar.BorderSizePixel = 0
	headerBar.Parent = root

	local header = Instance.new("TextLabel")
	header.Name = "HeaderLabel"
	header.Size = UDim2.new(0.72, -6, 1, 0)
	header.Position = UDim2.fromOffset(6, 0)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.GothamBold
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextColor3 = LED_WHITE
	header.TextScaled = true
	header.Text = string.format("%s · %s", platformLabel, stationCode)
	header.Parent = headerBar

	local clockLabel = Instance.new("TextLabel")
	clockLabel.Name = "ClockLabel"
	clockLabel.Size = UDim2.new(0.26, -6, 0.88, 0)
	clockLabel.Position = UDim2.fromScale(0.74, 0.06)
	clockLabel.BackgroundColor3 = Color3.fromRGB(14, 24, 18)
	clockLabel.BorderSizePixel = 0
	clockLabel.Font = Enum.Font.Code
	clockLabel.TextColor3 = LED_CYAN
	clockLabel.TextScaled = true
	clockLabel.Text = "12:00"
	clockLabel.Parent = headerBar

	local nextLabel = Instance.new("TextLabel")
	nextLabel.Name = "NextTrainLabel"
	nextLabel.Size = UDim2.new(1, -10, 0.35, 0)
	nextLabel.Position = UDim2.new(0, 5, 0.33, 0)
	nextLabel.BackgroundTransparency = 1
	nextLabel.Font = Enum.Font.Code
	nextLabel.TextXAlignment = Enum.TextXAlignment.Left
	nextLabel.TextColor3 = LED_AMBER
	nextLabel.TextScaled = true
	nextLabel.Text = "1st  Service Ready  |  Awaiting trains"
	nextLabel.Parent = root

	local secondLabel = Instance.new("TextLabel")
	secondLabel.Name = "SecondTrainLabel"
	secondLabel.Size = UDim2.new(1, -10, 0.28, 0)
	secondLabel.Position = UDim2.new(0, 5, 0.70, 0)
	secondLabel.BackgroundTransparency = 1
	secondLabel.Font = Enum.Font.Code
	secondLabel.TextXAlignment = Enum.TextXAlignment.Left
	secondLabel.TextColor3 = LED_GREEN
	secondLabel.TextScaled = true
	secondLabel.Text = "Stand behind yellow line · Home doors automatic"
	secondLabel.Parent = root
end

local function buildHomeDoorRow(
	homeDoorsFolder: Instance,
	baseCf: CFrame,
	edgeX: number,
	deckY: number,
	zPositions: { number },
	trackDirOutwardSign: number
)
	for idx, zCenter in zPositions do
		local pairModel = Instance.new("Model")
		pairModel.Name = string.format("DoorPair_%d", idx)
		pairModel:SetAttribute("DoorWorldPos", (baseCf * CFrame.new(edgeX, deckY, zCenter)).Position)
		pairModel.Parent = homeDoorsFolder

		-- Left & right fixed tempered glass screen stanchions flanking each sliding door pair
		for _, postSign in { -1, 1 } do
			makePart(
				pairModel,
				"HomeBarrierPost",
				Vector3.new(0.32, 3.3, 1.3),
				baseCf * CFrame.new(edgeX, deckY + 1.65, zCenter + postSign * 5.2),
				DARK_METAL,
				Enum.Material.Metal,
				true
			)
			local glass = makePart(
				pairModel,
				"HomeBarrierGlass",
				Vector3.new(0.14, 2.7, 3.0),
				baseCf * CFrame.new(edgeX, deckY + 1.55, zCenter + postSign * 3.1),
				GLASS_TINT,
				Enum.Material.Glass,
				true
			)
			glass.Transparency = 0.42
			makePart(
				pairModel,
				"HomeBarrierBand",
				Vector3.new(0.22, 0.26, 3.0),
				baseCf * CFrame.new(edgeX, deckY + 2.75, zCenter + postSign * 3.1),
				LINE_GREEN,
				Enum.Material.SmoothPlastic,
				false
			)
		end

		-- Animated Left & Right sliding leaves meeting seamlessly at zCenter
		local doorSize = Vector3.new(0.16, 2.9, 2.2)
		local doorX = edgeX + trackDirOutwardSign * 0.17
		for _, side in { -1, 1 } do
			local closedCf = baseCf * CFrame.new(doorX, deckY + 1.5, zCenter + side * 1.1)
			local leaf = makePart(
				pairModel,
				if side < 0 then "HomeDoorL" else "HomeDoorR",
				doorSize,
				closedCf,
				DOOR_SILVER,
				Enum.Material.Metal,
				true
			)
			leaf:SetAttribute("HomeDoorSide", side)
			leaf:SetAttribute("SlideDistance", 2.15)
			leaf:SetAttribute("ClosedCFrame", closedCf)

			for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
				local windowTrim = Instance.new("SurfaceGui")
				windowTrim.Name = "DoorBadge"
				windowTrim.Face = face
				windowTrim.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
				windowTrim.PixelsPerStud = 28
				windowTrim.Parent = leaf

				local stripe = Instance.new("Frame")
				stripe.Size = UDim2.fromScale(1, 0.14)
				stripe.Position = UDim2.fromScale(0, 0.08)
				stripe.BackgroundColor3 = LINE_GREEN
				stripe.BorderSizePixel = 0
				stripe.Parent = windowTrim

				-- High-visibility safety-yellow inner meeting-seam & cyan track-door alignment bar
				local isLeftFace = face == Enum.NormalId.Left
				local seamAtZero = if isLeftFace then (side > 0) else (side < 0)
				local seam = Instance.new("Frame")
				seam.Size = UDim2.fromScale(0.14, 1)
				seam.Position = UDim2.fromScale(if seamAtZero then 0 else 0.86, 0)
				seam.BackgroundColor3 = SAFETY_YELLOW
				seam.BorderSizePixel = 0
				seam.Parent = windowTrim

				local alignBar = Instance.new("Frame")
				alignBar.Size = UDim2.fromScale(1, 0.08)
				alignBar.Position = UDim2.fromScale(0, 0.84)
				alignBar.BackgroundColor3 = LED_CYAN
				alignBar.BorderSizePixel = 0
				alignBar.Parent = windowTrim
			end
		end

		-- Door status LED strip
		makePart(
			pairModel,
			"HomeDoorLamp",
			Vector3.new(0.28, 0.18, 1.8),
			baseCf * CFrame.new(edgeX, deckY + 3.12, zCenter),
			DOOR_LAMP_IDLE,
			Enum.Material.Neon,
			false
		)
	end
end

local function buildTicketGate(folder: Instance, baseCf: CFrame, pos: Vector3, rotYDeg: number, stationCode: string?)
	local stationTag = stationCode or "METRO"
	local gateCf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	local gate = Instance.new("Model")
	gate.Name = "TicketGate"
	gate.Parent = folder

	makePart(
		gate,
		"GateHousingL",
		Vector3.new(0.42, 2.55, 3.4),
		gateCf * CFrame.new(-1.28, 1.28, 0),
		DOOR_SILVER,
		Enum.Material.Metal,
		true
	)
	local rightPost = makePart(
		gate,
		"GateHousingR",
		Vector3.new(0.42, 2.55, 3.4),
		gateCf * CFrame.new(1.28, 1.28, 0),
		DOOR_SILVER,
		Enum.Material.Metal,
		true
	)
	makePart(
		gate,
		"GateSideTrimL",
		Vector3.new(0.45, 1.85, 2.8),
		gateCf * CFrame.new(-1.28, 1.05, 0),
		DARK_METAL,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		gate,
		"GateSideTrimR",
		Vector3.new(0.45, 1.85, 2.8),
		gateCf * CFrame.new(1.28, 1.05, 0),
		DARK_METAL,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		gate,
		"GateTopBandL",
		Vector3.new(0.44, 0.14, 3.44),
		gateCf * CFrame.new(-1.28, 2.56, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		gate,
		"GateTopBandR",
		Vector3.new(0.44, 0.14, 3.44),
		gateCf * CFrame.new(1.28, 2.56, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Clean floor lane guide with subtle entry/exit lines
	local floorGuide = makePart(
		gate,
		"GateFloorGuide",
		Vector3.new(2.0, 0.04, 3.6),
		gateCf * CFrame.new(0, 0.03, 0),
		DARK_METAL,
		Enum.Material.SmoothPlastic,
		false
	)
	local fgGui = Instance.new("SurfaceGui")
	fgGui.Name = "FloorGuideGui"
	fgGui.Face = Enum.NormalId.Top
	fgGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	fgGui.PixelsPerStud = 32
	fgGui.Parent = floorGuide
	for _, lx in { 0.06, 0.90 } do
		local line = Instance.new("Frame")
		line.Size = UDim2.fromScale(0.04, 0.92)
		line.Position = UDim2.fromScale(lx, 0.04)
		line.BackgroundColor3 = LINE_GREEN
		line.BorderSizePixel = 0
		line.Parent = fgGui
	end
	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromScale(0.6, 0.5)
	arrow.Position = UDim2.fromScale(0.2, 0.25)
	arrow.BackgroundTransparency = 1
	arrow.Font = Enum.Font.GothamBold
	arrow.TextScaled = true
	arrow.TextColor3 = Color3.fromRGB(160, 210, 180)
	arrow.Text = "||"
	arrow.Parent = fgGui

	-- Dual-sided IC contactless reader pads + angled fare/balance LCD screens
	local readers: { BasePart } = {}
	for _, rPair in { { "GateReaderIn", 1.20, -22 }, { "GateReaderOut", -1.20, 22 } } do
		local rName = rPair[1] :: string
		local rZ = rPair[2] :: number
		local rTilt = rPair[3] :: number
		local pad = makePart(
			gate,
			rName,
			Vector3.new(0.40, 0.10, 0.64),
			gateCf * CFrame.new(1.28, 2.66, rZ) * CFrame.Angles(math.rad(rTilt), 0, 0),
			LED_CYAN,
			Enum.Material.Neon,
			false
		)
		local rGui = Instance.new("SurfaceGui")
		rGui.Face = Enum.NormalId.Top
		rGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		rGui.PixelsPerStud = 48
		rGui.Parent = pad
		for wIdx = 1, 3 do
			local wave = Instance.new("Frame")
			wave.Size = UDim2.fromScale(0.18 + wIdx * 0.16, 0.07)
			wave.Position = UDim2.fromScale(0.5 - (0.18 + wIdx * 0.16) * 0.5, 0.08 + (wIdx - 1) * 0.10)
			wave.BackgroundColor3 = DARK_METAL
			wave.BorderSizePixel = 0
			wave.Parent = rGui
		end
		local rLbl = Instance.new("TextLabel")
		rLbl.Size = UDim2.fromScale(1, 0.52)
		rLbl.Position = UDim2.fromScale(0, 0.44)
		rLbl.BackgroundTransparency = 1
		rLbl.Font = Enum.Font.GothamBold
		rLbl.TextScaled = true
		rLbl.TextColor3 = DARK_METAL
		rLbl.Text = "IC"
		rLbl.Parent = rGui
		table.insert(readers, pad)
	end

	local lcdLabels: { TextLabel } = {}
	for _, lPair in { { "GateLcdIn", 0.55, -18 }, { "GateLcdOut", -0.55, 18 } } do
		local lName = lPair[1] :: string
		local lZ = lPair[2] :: number
		local lTilt = lPair[3] :: number
		local lcd = makePart(
			gate,
			lName,
			Vector3.new(0.40, 0.08, 0.52),
			gateCf * CFrame.new(1.28, 2.64, lZ) * CFrame.Angles(math.rad(lTilt), 0, 0),
			LED_BG,
			Enum.Material.SmoothPlastic,
			false
		)
		local lGui = Instance.new("SurfaceGui")
		lGui.Face = Enum.NormalId.Top
		lGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		lGui.PixelsPerStud = 48
		lGui.Parent = lcd
		local lLbl = Instance.new("TextLabel")
		lLbl.Size = UDim2.fromScale(1, 1)
		lLbl.BackgroundColor3 = LED_BG
		lLbl.BorderSizePixel = 0
		lLbl.Font = Enum.Font.Code
		lLbl.TextScaled = true
		lLbl.TextColor3 = LED_CYAN
		lLbl.Text = string.format("TAP IC\n¥%d", IC_FARE)
		lLbl.Parent = lGui
		table.insert(lcdLabels, lLbl)
	end

	-- High-clearance overhead IC gate lane indicator sign (cleanly above avatar head height)
	for _, px in { -1.28, 1.28 } do
		makePart(
			gate,
			if px < 0 then "GateArchPostL" else "GateArchPostR",
			Vector3.new(0.12, 1.75, 0.12),
			gateCf * CFrame.new(px, 3.45, 0),
			DARK_METAL,
			Enum.Material.Metal,
			false
		)
	end
	local statusSign = makePart(
		gate,
		"GateStatusSign",
		Vector3.new(2.55, 0.56, 0.18),
		gateCf * CFrame.new(0, 4.35, 0),
		LED_BG,
		Enum.Material.SmoothPlastic,
		false
	)
	local statusLabels: { TextLabel } = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sg.PixelsPerStud = 42
		sg.Parent = statusSign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = LED_GREEN
		lbl.Text = if face == Enum.NormalId.Front then "↑ ENTRY · IC" else "↓ EXIT · IC"
		lbl.Parent = sg
		table.insert(statusLabels, lbl)
	end

	-- Semi-transparent crimson acrylic bi-parting wing flaps; retract cleanly into housings
	local flapL = makePart(
		gate,
		"GateFlapL",
		Vector3.new(0.86, 1.55, 0.10),
		gateCf * CFrame.new(-0.64, 1.35, 0),
		Color3.fromRGB(224, 52, 62),
		Enum.Material.Glass,
		true
	)
	flapL.Transparency = 0.24
	local flapR = makePart(
		gate,
		"GateFlapR",
		Vector3.new(0.86, 1.55, 0.10),
		gateCf * CFrame.new(0.64, 1.35, 0),
		Color3.fromRGB(224, 52, 62),
		Enum.Material.Glass,
		true
	)
	flapR.Transparency = 0.24
	for _, flap in { flapL, flapR } do
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local fGui = Instance.new("SurfaceGui")
			fGui.Name = "FlapTrim_" .. face.Name
			fGui.Face = face
			fGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			fGui.PixelsPerStud = 36
			fGui.Parent = flap
			local band = Instance.new("Frame")
			band.Size = UDim2.fromScale(1, 0.14)
			band.Position = UDim2.fromScale(0, 0.43)
			band.BackgroundColor3 = LED_WHITE
			band.BackgroundTransparency = 0.15
			band.BorderSizePixel = 0
			band.Parent = fGui
		end
	end
	local closedLCf = flapL.CFrame
	local closedRCf = flapR.CFrame
	local openLCf = closedLCf * CFrame.new(-0.78, 0, 0)
	local openRCf = closedRCf * CFrame.new(0.78, 0, 0)

	local sensor = makePart(
		gate,
		"GateSensor",
		Vector3.new(2.1, 3.4, 4.6),
		gateCf * CFrame.new(0, 1.7, 0),
		LED_CYAN,
		Enum.Material.SmoothPlastic,
		false
	)
	sensor.Transparency = 1

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TicketGatePrompt"
	prompt.ActionText = "Tap Metro IC Card"
	prompt.ObjectText = "IC Ticket Gate"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = rightPost

	local openSeq = 0
	local lastTouchByUid: { [number]: number } = {}
	local gateTweenInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local function resetVisuals()
		for _, r in readers do
			if r.Parent then
				r.Color = LED_CYAN
			end
		end
		for _, lbl in statusLabels do
			if lbl.Parent then
				lbl.Text = "↑ METRO IC"
				lbl.TextColor3 = LED_GREEN
			end
		end
		for _, lLbl in lcdLabels do
			if lLbl.Parent then
				lLbl.Text = string.format("TAP IC\n¥%d", IC_FARE)
				lLbl.TextColor3 = LED_CYAN
			end
		end
	end

	local function triggerGate(plr: Player?, fromTouch: boolean)
		if plr and fromTouch then
			local now = os.clock()
			if now - (lastTouchByUid[plr.UserId] or -math.huge) < 2.5 then
				return
			end
			lastTouchByUid[plr.UserId] = now
		end
		local bal = if plr then getICBalance(plr) else DEFAULT_IC_BALANCE
		local wasIn = if plr then plr:GetAttribute("ICCardInStation") == true else false
		if plr and not wasIn and bal < IC_FARE then
			openSeq += 1
			local warnSeq = openSeq
			for _, r in readers do
				if r.Parent then
					r.Color = LED_AMBER
				end
			end
			for _, lbl in statusLabels do
				if lbl.Parent then
					lbl.Text = "✕ LOW BALANCE"
					lbl.TextColor3 = LED_AMBER
				end
			end
			for _, lLbl in lcdLabels do
				if lLbl.Parent then
					lLbl.Text = string.format("LOW BAL\n¥%d", bal)
					lLbl.TextColor3 = LED_AMBER
				end
			end
			emitICCardEvent(plr, string.format("Low IC balance (¥%d) — recharge at IC Kiosk", bal), "warning")
			task.delay(1.8, function()
				if openSeq ~= warnSeq then
					return
				end
				resetVisuals()
			end)
			return
		end

		local entering = not wasIn
		if plr then
			if wasIn then
				bal = math.max(0, bal - IC_FARE)
				plr:SetAttribute("ICCardBalance", bal)
				plr:SetAttribute("ICCardEntryStation", nil)
			else
				plr:SetAttribute("ICCardEntryStation", stationTag)
			end
			plr:SetAttribute("ICCardInStation", entering)
			local prevTaps = tonumber(plr:GetAttribute("ICCardTaps")) or 0
			plr:SetAttribute("ICCardTaps", prevTaps + 1)
			if entering then
				emitICCardEvent(plr, string.format("IC Tap IN · %s · Bal ¥%d", stationTag, bal), "info")
			else
				emitICCardEvent(plr, string.format("IC Tap OUT -¥%d · Bal ¥%d", IC_FARE, bal), "success")
			end
		end

		openSeq += 1
		local mySeq = openSeq
		for _, r in readers do
			if r.Parent then
				r.Color = LED_GREEN
			end
		end
		for _, lbl in statusLabels do
			if lbl.Parent then
				lbl.Text = if plr then (if entering then "✓ PASS · IN" else "✓ PASS · OUT") else "✓ PASS · IC"
				lbl.TextColor3 = LED_CYAN
			end
		end
		for _, lLbl in lcdLabels do
			if lLbl.Parent then
				lLbl.Text = if plr
					then (if entering
						then string.format("IN\n¥%d", bal)
						else string.format("OUT -¥%d\n¥%d", IC_FARE, bal))
					else "IC TAP IN"
				lLbl.TextColor3 = LED_GREEN
			end
		end
		flapL.CanCollide = false
		flapR.CanCollide = false
		TweenService:Create(flapL, gateTweenInfo, { CFrame = openLCf }):Play()
		TweenService:Create(flapR, gateTweenInfo, { CFrame = openRCf }):Play()

		task.delay(2.4, function()
			if openSeq ~= mySeq then
				return
			end
			resetVisuals()
			if flapL.Parent then
				TweenService:Create(flapL, gateTweenInfo, { CFrame = closedLCf }):Play()
				flapL.CanCollide = true
			end
			if flapR.Parent then
				TweenService:Create(flapR, gateTweenInfo, { CFrame = closedRCf }):Play()
				flapR.CanCollide = true
			end
		end)
	end

	pcall(function()
		prompt.Triggered:Connect(function(plr)
			triggerGate(plr, false)
		end)
		sensor.Touched:Connect(function(hit)
			local hitModel = hit and hit:FindFirstAncestorOfClass("Model")
			local plr = if hitModel then Players:GetPlayerFromCharacter(hitModel) else nil
			if plr then
				triggerGate(plr, true)
			end
		end)
	end)
end

local function buildSeatBench(folder: Instance, baseCf: CFrame, pos: Vector3, yawDeg: number)
	local cf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local seat = Instance.new("Seat")
	seat.Name = "BenchSeat"
	seat.Size = Vector3.new(1.5, 0.35, 5.2)
	seat.CFrame = cf * CFrame.new(0, 1.05, 0)
	seat.Color = Color3.fromRGB(132, 92, 58)
	seat.Material = Enum.Material.Wood
	seat.Anchored = true
	seat.CanCollide = true
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Parent = folder

	makePart(
		folder,
		"BenchBack",
		Vector3.new(0.25, 1.1, 5.2),
		cf * CFrame.new(-0.65, 1.65, 0),
		DARK_METAL,
		Enum.Material.Metal,
		true
	)
	for _, lz in { -2.1, 2.1 } do
		makePart(
			folder,
			"BenchLeg",
			Vector3.new(1.2, 0.9, 0.28),
			cf * CFrame.new(0, 0.45, lz),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
end

local function buildVendingMachine(folder: Instance, baseCf: CFrame, pos: Vector3, yawDeg: number)
	local cf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local body = makePart(
		folder,
		"VendingBody",
		Vector3.new(1.8, 4.4, 2.6),
		cf * CFrame.new(0, 2.2, 0),
		Color3.fromRGB(48, 128, 198),
		Enum.Material.SmoothPlastic,
		true
	)
	local display = makePart(
		folder,
		"VendingDisplay",
		Vector3.new(0.14, 2.0, 2.1),
		cf * CFrame.new(0.9, 2.75, 0),
		Color3.fromRGB(224, 242, 255),
		Enum.Material.Neon,
		false
	)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "VendingMenuGui"
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.Parent = display
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(235, 245, 255)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local hdr = Instance.new("TextLabel")
	hdr.Size = UDim2.fromScale(1, 0.22)
	hdr.BackgroundColor3 = Color3.fromRGB(22, 92, 168)
	hdr.BorderSizePixel = 0
	hdr.Font = Enum.Font.GothamBold
	hdr.TextScaled = true
	hdr.TextColor3 = LED_WHITE
	hdr.Text = "COLD DRINKS"
	hdr.Parent = bg
	local rowColors = {
		Color3.fromRGB(64, 178, 92),
		Color3.fromRGB(232, 148, 44),
		Color3.fromRGB(46, 142, 224),
		Color3.fromRGB(214, 62, 74),
	}
	for r = 0, 1 do
		for c = 0, 3 do
			local slot = Instance.new("Frame")
			slot.BorderSizePixel = 0
			slot.Position = UDim2.fromScale(0.08 + c * 0.22, 0.30 + r * 0.32)
			slot.Size = UDim2.fromScale(0.16, 0.24)
			slot.BackgroundColor3 = rowColors[c + 1]
			slot.Parent = bg
		end
	end

	makePart(
		folder,
		"VendingTray",
		Vector3.new(0.32, 0.7, 1.7),
		cf * CFrame.new(0.84, 0.9, 0),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VendingPrompt"
	prompt.ActionText = string.format("Buy Drink (¥%d)", VENDING_PRICE)
	prompt.ObjectText = "Station Vending"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	local dispSeq = 0
	pcall(function()
		prompt.Triggered:Connect(function(plr)
			if plr then
				local bal = getICBalance(plr)
				if bal < VENDING_PRICE then
					dispSeq += 1
					local mySeq = dispSeq
					hdr.Text = "LOW IC BAL · KIOSK"
					hdr.BackgroundColor3 = LED_AMBER
					emitICCardEvent(
						plr,
						string.format("Need ¥%d on IC card — recharge at IC Kiosk", VENDING_PRICE),
						"warning"
					)
					task.delay(2.2, function()
						if dispSeq == mySeq and hdr.Parent then
							hdr.Text = "COLD DRINKS"
							hdr.BackgroundColor3 = Color3.fromRGB(22, 92, 168)
						end
					end)
					return
				end
				local nextBal = bal - VENDING_PRICE
				plr:SetAttribute("ICCardBalance", nextBal)
				emitICCardEvent(
					plr,
					string.format("Vending -¥%d · +Speed · Bal ¥%d", VENDING_PRICE, nextBal),
					"success"
				)
				local nextBoost = (tonumber(plr:GetAttribute("VendingBoostSeq")) or 0) + 1
				plr:SetAttribute("VendingBoostSeq", nextBoost)
				local char = plr.Character
				local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
				if hum then
					hum.WalkSpeed = PlayerScaleRules.PLAYER_WALK_SPEED + 4
					task.delay(12, function()
						if plr.Parent and plr:GetAttribute("VendingBoostSeq") == nextBoost and hum.Parent then
							hum.WalkSpeed = PlayerScaleRules.PLAYER_WALK_SPEED
						end
					end)
				end
			end
			dispSeq += 1
			local mySeq = dispSeq
			hdr.Text = "DISPENSED! +SPEED"
			hdr.BackgroundColor3 = LINE_GREEN
			task.delay(2.2, function()
				if dispSeq == mySeq and hdr.Parent then
					hdr.Text = "COLD DRINKS"
					hdr.BackgroundColor3 = Color3.fromRGB(22, 92, 168)
				end
			end)
		end)
	end)
end

local function buildAccessRamp(
	folder: Instance,
	baseCf: CFrame,
	pos: Vector3,
	width: number,
	length: number,
	yawDeg: number
)
	local rampCf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	makePart(
		folder,
		"AccessRamp",
		Vector3.new(width, 2.0, length),
		rampCf * CFrame.new(0, 1.0, 0),
		PLATFORM_TILE,
		Enum.Material.Concrete,
		true,
		"Wedge"
	)
	local railLen = math.sqrt(length * length + 4.0)
	local railPitch = -math.atan2(2.0, length)
	for _, side in { -1, 1 } do
		makePart(
			folder,
			if side < 0 then "RampRailL" else "RampRailR",
			Vector3.new(0.14, 0.14, railLen),
			rampCf * CFrame.new(side * (width * 0.5 - 0.14), 1.9, 0) * CFrame.Angles(railPitch, 0, 0),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
end

local function buildPlatformWindbreak(
	folder: Instance,
	baseCf: CFrame,
	xPos: number,
	deckY: number,
	zMin: number,
	zMax: number,
	gaps: { { number } }?
)
	local sortedGaps = if gaps then table.clone(gaps) else {}
	table.sort(sortedGaps, function(a, b)
		return a[1] < b[1]
	end)
	local segments: { { number } } = {}
	local cursor = zMin
	for _, gap in sortedGaps do
		local gs = math.max(cursor, gap[1])
		local ge = math.min(zMax, gap[2])
		if gs - cursor > 1.0 then
			table.insert(segments, { cursor, gs })
		end
		cursor = math.max(cursor, ge)
	end
	if zMax - cursor > 1.0 then
		table.insert(segments, { cursor, zMax })
	end

	for _, seg in segments do
		local sMin, sMax = seg[1], seg[2]
		local len = sMax - sMin
		local zMid = (sMin + sMax) * 0.5
		local glass = makePart(
			folder,
			"WindbreakGlass",
			Vector3.new(0.16, 3.8, len),
			baseCf * CFrame.new(xPos, deckY + 2.1, zMid),
			GLASS_TINT,
			Enum.Material.Glass,
			true
		)
		glass.Transparency = 0.48
		makePart(
			folder,
			"WindbreakBase",
			Vector3.new(0.28, 0.45, len),
			baseCf * CFrame.new(xPos, deckY + 0.22, zMid),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
		makePart(
			folder,
			"WindbreakRail",
			Vector3.new(0.24, 0.22, len),
			baseCf * CFrame.new(xPos, deckY + 4.05, zMid),
			STEEL,
			Enum.Material.Metal,
			false
		)
		local z = sMin
		while z <= sMax do
			makePart(
				folder,
				"WindbreakMullion",
				Vector3.new(0.26, 4.1, 0.26),
				baseCf * CFrame.new(xPos, deckY + 2.05, z),
				DARK_METAL,
				Enum.Material.Metal,
				false
			)
			z += 16
		end
	end
end

local function buildPlatformEndFence(
	folder: Instance,
	baseCf: CFrame,
	xCenter: number,
	width: number,
	deckY: number,
	zPos: number
)
	local span = math.max(1.5, width - 0.6)
	makePart(
		folder,
		"PlatformEndFence",
		Vector3.new(span, 3.2, 0.24),
		baseCf * CFrame.new(xCenter, deckY + 1.6, zPos),
		DARK_METAL,
		Enum.Material.Metal,
		true
	)
	makePart(
		folder,
		"PlatformEndRail",
		Vector3.new(span, 0.26, 0.30),
		baseCf * CFrame.new(xCenter, deckY + 3.28, zPos),
		SAFETY_YELLOW,
		Enum.Material.SmoothPlastic,
		true
	)
end

local function buildBoardingMarkers(
	folder: Instance,
	baseCf: CFrame,
	edgeX: number,
	deckY: number,
	zPositions: { number },
	inwardSign: number,
	doorsPerCar: number?
)
	local perCar = doorsPerCar or (if #zPositions <= 4 then 1 else 2)
	for idx, zCenter in zPositions do
		local carIdx = math.clamp(math.ceil(idx / perCar), 1, 4)
		local marker = makePart(
			folder,
			"BoardingMarker",
			Vector3.new(1.5, 0.06, 3.8),
			baseCf * CFrame.new(edgeX + inwardSign * 1.85, deckY + 0.05, zCenter),
			Color3.fromRGB(36, 98, 72),
			Enum.Material.SmoothPlastic,
			false
		)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "BoardingZoneGui"
		gui.Face = Enum.NormalId.Top
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 32
		gui.Parent = marker
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = LED_WHITE
		lbl.Text = string.format("CAR %d\nBOARD", carIdx)
		lbl.Parent = gui
	end
end

local function buildTicketKiosk(folder: Instance, baseCf: CFrame, pos: Vector3, yawDeg: number)
	local cf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local kiosk = Instance.new("Model")
	kiosk.Name = "TicketKiosk"
	kiosk.Parent = folder

	local body = makePart(
		kiosk,
		"KioskBody",
		Vector3.new(1.5, 4.8, 2.9),
		cf * CFrame.new(0, 2.4, 0),
		DOOR_SILVER,
		Enum.Material.Metal,
		true
	)
	makePart(
		kiosk,
		"KioskBase",
		Vector3.new(1.58, 0.35, 3.0),
		cf * CFrame.new(0, 0.175, 0),
		DARK_METAL,
		Enum.Material.Metal,
		true
	)
	local header = makePart(
		kiosk,
		"KioskHeader",
		Vector3.new(1.56, 0.56, 2.96),
		cf * CFrame.new(0, 4.62, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Right } do
		local hGui = Instance.new("SurfaceGui")
		hGui.Face = face
		hGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		hGui.PixelsPerStud = 36
		hGui.Parent = header
		local hLbl = Instance.new("TextLabel")
		hLbl.Size = UDim2.fromScale(1, 1)
		hLbl.BackgroundTransparency = 1
		hLbl.Font = Enum.Font.GothamBold
		hLbl.TextScaled = true
		hLbl.TextColor3 = LED_WHITE
		hLbl.Text = "METRO IC · CHARGE"
		hLbl.Parent = hGui
	end
	makePart(
		kiosk,
		"KioskGlowStrip",
		Vector3.new(0.10, 0.14, 2.6),
		cf * CFrame.new(0.76, 4.22, 0),
		LED_GREEN,
		Enum.Material.Neon,
		false
	)
	local screen = makePart(
		kiosk,
		"KioskScreen",
		Vector3.new(0.12, 1.65, 2.2),
		cf * CFrame.new(0.76, 3.05, 0),
		LED_BG,
		Enum.Material.SmoothPlastic,
		false
	)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "KioskScreenGui"
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = screen

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromRGB(14, 22, 34)
	root.BorderSizePixel = 0
	root.Parent = gui

	local scrHdr = Instance.new("TextLabel")
	scrHdr.Size = UDim2.fromScale(1, 0.24)
	scrHdr.BackgroundColor3 = LINE_GREEN
	scrHdr.BorderSizePixel = 0
	scrHdr.Font = Enum.Font.GothamBold
	scrHdr.TextScaled = true
	scrHdr.TextColor3 = LED_WHITE
	scrHdr.Text = "METRO IC KIOSK"
	scrHdr.Parent = root

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 0.48)
	lbl.Position = UDim2.fromScale(0, 0.26)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextScaled = true
	lbl.TextColor3 = LED_CYAN
	lbl.Text = string.format("TOP UP +¥%d", IC_RECHARGE_AMOUNT)
	lbl.Parent = root

	local subLbl = Instance.new("TextLabel")
	subLbl.Size = UDim2.fromScale(0.9, 0.22)
	subLbl.Position = UDim2.fromScale(0.05, 0.74)
	subLbl.BackgroundColor3 = Color3.fromRGB(24, 52, 68)
	subLbl.BorderSizePixel = 0
	subLbl.Font = Enum.Font.GothamBold
	subLbl.TextScaled = true
	subLbl.TextColor3 = LED_WHITE
	subLbl.Text = "[F] TAP TO RECHARGE"
	subLbl.Parent = root

	local readerPad = makePart(
		kiosk,
		"KioskReaderPad",
		Vector3.new(0.42, 0.10, 0.72),
		cf * CFrame.new(0.84, 1.92, 0) * CFrame.Angles(0, 0, math.rad(-24)),
		LED_CYAN,
		Enum.Material.Neon,
		false
	)
	local pGui = Instance.new("SurfaceGui")
	pGui.Face = Enum.NormalId.Top
	pGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	pGui.PixelsPerStud = 48
	pGui.Parent = readerPad
	local pLbl = Instance.new("TextLabel")
	pLbl.Size = UDim2.fromScale(1, 1)
	pLbl.BackgroundTransparency = 1
	pLbl.Font = Enum.Font.GothamBold
	pLbl.TextScaled = true
	pLbl.TextColor3 = DARK_METAL
	pLbl.Text = "TOUCH IC"
	pLbl.Parent = pGui

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TicketKioskPrompt"
	prompt.ActionText = string.format("Recharge IC Card (+¥%d)", IC_RECHARGE_AMOUNT)
	prompt.ObjectText = "Metro IC Kiosk"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	local kioskSeq = 0
	pcall(function()
		prompt.Triggered:Connect(function(plr)
			local nextBal = DEFAULT_IC_BALANCE + IC_RECHARGE_AMOUNT
			if plr then
				nextBal = math.min(IC_MAX_BALANCE, getICBalance(plr) + IC_RECHARGE_AMOUNT)
				plr:SetAttribute("ICCardBalance", nextBal)
				emitICCardEvent(
					plr,
					string.format("IC Recharged +¥%d · Bal ¥%d", IC_RECHARGE_AMOUNT, nextBal),
					"success"
				)
			end
			kioskSeq += 1
			local mySeq = kioskSeq
			readerPad.Color = LED_GREEN
			lbl.Text = string.format("IC CHARGED!\nBAL: ¥%d", nextBal)
			lbl.TextColor3 = LED_GREEN
			task.delay(2.6, function()
				if kioskSeq == mySeq and lbl.Parent then
					readerPad.Color = LED_CYAN
					lbl.Text = string.format("TOP UP +¥%d", IC_RECHARGE_AMOUNT)
					lbl.TextColor3 = LED_CYAN
				end
			end)
		end)
	end)
end

local function buildEntrancePortal(
	folder: Instance,
	baseCf: CFrame,
	pos: Vector3,
	width: number,
	yawDeg: number,
	stationCode: string,
	displayName: string
)
	local cf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg), 0)
	local portal = Instance.new("Model")
	portal.Name = "EntrancePortal"
	portal.Parent = folder
	local halfW = width * 0.5 - 0.35
	for _, side in { -1, 1 } do
		makePart(
			portal,
			"PortalPillar",
			Vector3.new(0.65, 7.4, 0.65),
			cf * CFrame.new(side * halfW, 3.7, 0),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	local fascia = makePart(
		portal,
		"PortalFascia",
		Vector3.new(width + 0.6, 1.5, 0.75),
		cf * CFrame.new(0, 7.6, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "PortalSign_" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 36
		gui.Parent = fascia
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = DARK_METAL
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = LED_WHITE
		lbl.Text = string.format("%s  ·  %s", stationCode, displayName)
		lbl.Parent = gui
	end
	local lightPart = makePart(
		portal,
		"PortalLamp",
		Vector3.new(width - 1.2, 0.18, 0.35),
		cf * CFrame.new(0, 6.75, 0),
		WARM_LAMP,
		Enum.Material.Neon,
		false
	)
	lightPart:AddTag("CityStreetLight")
	local pl = Instance.new("PointLight")
	pl.Name = "PortalLight"
	pl.Color = WARM_LAMP
	pl.Range = 22
	pl.Brightness = 0.75
	pl.Shadows = false
	pl.Parent = lightPart
end

local function buildPedestrianOverpass(folder: Instance, baseCf: CFrame, deckY: number, zPos: number)
	local bridge = Instance.new("Model")
	bridge.Name = "PedestrianOverpass"
	bridge.Parent = folder
	local bridgeY = 17.2
	local spanW = 23.6

	makePart(
		bridge,
		"OverpassDeck",
		Vector3.new(spanW, 0.5, 5.4),
		baseCf * CFrame.new(0, bridgeY, zPos),
		PLATFORM_TILE,
		Enum.Material.Concrete,
		true
	)
	makePart(
		bridge,
		"OverpassRoof",
		Vector3.new(spanW + 0.6, 0.35, 5.8),
		baseCf * CFrame.new(0, bridgeY + 4.4, zPos),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	local overpassLight = makePart(
		bridge,
		"OverpassLight",
		Vector3.new(spanW - 2.0, 0.16, 0.5),
		baseCf * CFrame.new(0, bridgeY + 4.15, zPos),
		WARM_LAMP,
		Enum.Material.Neon,
		false
	)
	overpassLight:AddTag("CityStreetLight")
	for _, zOff in { -2.6, 2.6 } do
		local glassW = if zOff > 0 then (spanW - 7.6) else spanW
		local glass = makePart(
			bridge,
			"OverpassGlass",
			Vector3.new(glassW, 3.8, 0.16),
			baseCf * CFrame.new(0, bridgeY + 2.15, zPos + zOff),
			GLASS_TINT,
			Enum.Material.Glass,
			true
		)
		glass.Transparency = 0.45
	end
	local waySign = makePart(
		bridge,
		"OverpassWayfinding",
		Vector3.new(8.0, 1.0, 0.25),
		baseCf * CFrame.new(0, bridgeY + 3.4, zPos),
		DARK_METAL,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "WayfindingGui_" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 36
		gui.Parent = waySign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = DARK_METAL
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = LED_WHITE
		lbl.Text = "<- Platform 1   |   Platform 2 ->"
		lbl.Parent = gui
	end

	-- Walkable ramp flights descending along +Z from the skybridge onto both platforms
	local dropH = bridgeY - deckY
	local rampLen = 18.0
	for _, side in { -1, 1 } do
		local px = side * 11.4
		makePart(
			bridge,
			"OverpassLanding",
			Vector3.new(3.6, 0.5, 5.4),
			baseCf * CFrame.new(px, bridgeY, zPos),
			PLATFORM_TILE,
			Enum.Material.Concrete,
			true
		)
		makePart(
			bridge,
			"OverpassColumn",
			Vector3.new(0.55, dropH, 0.55),
			baseCf * CFrame.new(px, deckY + dropH * 0.5, zPos),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
		makePart(
			bridge,
			"OverpassRamp",
			Vector3.new(3.2, dropH, rampLen),
			baseCf * CFrame.new(px, deckY + dropH * 0.5, zPos + 2.7 + rampLen * 0.5) * CFrame.Angles(0, math.pi, 0),
			PLATFORM_TILE,
			Enum.Material.Concrete,
			true,
			"Wedge"
		)
	end
end

local function buildTerminalConcourse(
	folder: Instance,
	baseCf: CFrame,
	deckY: number,
	stationCode: string,
	displayName: string
)
	local concourse = Instance.new("Model")
	concourse.Name = "TerminalConcourse"
	concourse.Parent = folder

	for _, side in { -1, 1 } do
		local roof = makePart(
			concourse,
			"ConcourseSkylight",
			Vector3.new(14.5, 4.2, 13.5),
			baseCf * CFrame.new(side * 7.25, 10.9, -22.0) * CFrame.Angles(0, side * math.rad(90), 0),
			GLASS_TINT,
			Enum.Material.Glass,
			false,
			"Wedge"
		)
		roof.Transparency = 0.36
		buildTicketKiosk(concourse, baseCf, Vector3.new(side * 6.2, deckY, -15.2), if side < 0 then 0 else 180)
	end
	for _, rz in { -28.0, -22.0, -16.0 } do
		makePart(
			concourse,
			"ConcourseTruss",
			Vector3.new(28.6, 0.45, 0.45),
			baseCf * CFrame.new(0, 8.85, rz),
			STEEL,
			Enum.Material.Metal,
			false
		)
	end
	local hallLamp = makePart(
		concourse,
		"ConcourseHallLamp",
		Vector3.new(16.0, 0.22, 1.2),
		baseCf * CFrame.new(0, 8.65, -20.0),
		WARM_LAMP,
		Enum.Material.Neon,
		false
	)
	hallLamp:AddTag("CityStreetLight")
	local pl = Instance.new("PointLight")
	pl.Name = "ConcourseLight"
	pl.Color = WARM_LAMP
	pl.Range = 34
	pl.Brightness = 0.9
	pl.Shadows = false
	pl.Parent = hallLamp

	buildEntrancePortal(concourse, baseCf, Vector3.new(0, 0, -29.2), 14.0, 0, stationCode, displayName)
end

local function buildDepotYardUpgrade(folder: Instance, baseCf: CFrame)
	local gantryY = 14.4
	makePart(
		folder,
		"DepotGantryBeam",
		Vector3.new(16.4, 0.8, 1.2),
		baseCf * CFrame.new(0, gantryY, 32.0),
		LED_AMBER,
		Enum.Material.Metal,
		false
	)
	for _, side in { -1, 1 } do
		makePart(
			folder,
			"DepotGantryLeg",
			Vector3.new(0.75, gantryY, 0.75),
			baseCf * CFrame.new(side * 7.6, gantryY * 0.5, 32.0),
			DARK_METAL,
			Enum.Material.Metal,
			true
		)
	end
	makePart(
		folder,
		"DepotWalkway",
		Vector3.new(3.8, 0.45, 28.0),
		baseCf * CFrame.new(9.6, 0.25, 42.0),
		PLATFORM_TILE,
		Enum.Material.Concrete,
		true
	)
	local sign = makePart(
		folder,
		"DepotYardSign",
		Vector3.new(11.0, 1.6, 0.35),
		baseCf * CFrame.new(0, gantryY - 1.2, 32.65),
		DARK_METAL,
		Enum.Material.SmoothPlastic,
		false
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "DepotSignGui_" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 36
		gui.Parent = sign
		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = DARK_METAL
		lbl.BorderSizePixel = 0
		lbl.Font = Enum.Font.GothamBold
		lbl.TextScaled = true
		lbl.TextColor3 = LED_AMBER
		lbl.Text = "RAIL DEPOT  ·  SERVICE BAY"
		lbl.Parent = gui
	end
	local flood = makePart(
		folder,
		"DepotYardLamp",
		Vector3.new(2.4, 0.24, 0.6),
		baseCf * CFrame.new(0, gantryY - 0.5, 32.0),
		WARM_LAMP,
		Enum.Material.Neon,
		false
	)
	flood:AddTag("CityStreetLight")
	local pl = Instance.new("PointLight")
	pl.Name = "YardFloodLight"
	pl.Color = WARM_LAMP
	pl.Range = 36
	pl.Brightness = 0.85
	pl.Shadows = false
	pl.Parent = flood
end

local function buildOverheadDisplayScreen(
	folder: Instance,
	baseCf: CFrame,
	pos: Vector3,
	platformLabel: string,
	stationCode: string
)
	makePart(
		folder,
		"BoardHangerL",
		Vector3.new(0.16, 2.4, 0.16),
		baseCf * CFrame.new(pos.X - 2.6, pos.Y + 2.0, pos.Z),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	makePart(
		folder,
		"BoardHangerR",
		Vector3.new(0.16, 2.4, 0.16),
		baseCf * CFrame.new(pos.X + 2.6, pos.Y + 2.0, pos.Z),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
	local board = makePart(
		folder,
		"StationInfoBoard",
		Vector3.new(7.4, 2.2, 0.42),
		baseCf * CFrame.new(pos),
		LED_BG,
		Enum.Material.SmoothPlastic,
		false
	)
	createInfoBoardFace(board, Enum.NormalId.Front, platformLabel, stationCode)
	createInfoBoardFace(board, Enum.NormalId.Back, platformLabel, stationCode)
end

function RailStationKit.enhanceStation(
	model: Model,
	kind: string,
	stationBaseCf: CFrame,
	stationIndex: number,
	stationLabel: string?
): Folder
	local existing = model:FindFirstChild("StationUpgrade")
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "StationUpgrade"
	root.Parent = model

	local homeDoorsFolder = Instance.new("Folder")
	homeDoorsFolder.Name = "HomeDoors"
	homeDoorsFolder.Parent = root

	local code = string.format("MR-%02d", math.clamp(stationIndex, 1, 99))
	local displayName = stationLabel or string.format("Central %s #%d", kind, stationIndex)
	local berthZ = if kind == "Terminal" then 20 else 0
	model:SetAttribute("BerthWorldPos", (stationBaseCf * CFrame.new(0, 0, berthZ)).Position)

	-- 1. Full 224-stud rail-to-rail track continuity (eliminates the dead zone on station approaches)
	if kind == "Terminal" then
		-- Terminal track enters from Z = +112 into Z = -16, stopping cleanly at buffer stops
		buildContinuousTrackSpan(root, stationBaseCf, 0, 28, 112, true, true)
		buildContinuousTrackSpan(root, stationBaseCf, -3.5, 28, 56, false, false)
		buildContinuousTrackSpan(root, stationBaseCf, 3.5, 28, 56, false, false)
		for _, tx in { -3.5, 3.5 } do
			makePart(
				root,
				"TerminalBufferBeacon",
				Vector3.new(1.4, 0.35, 0.35),
				stationBaseCf * CFrame.new(tx, 2.8, -14.2),
				DOOR_LAMP_WARN,
				Enum.Material.Neon,
				false
			)
		end
	else
		-- Main through corridor spans the entire 14-cell length (Z = -112..+112) rail-to-rail
		buildContinuousTrackSpan(root, stationBaseCf, 0, -112, 112, true, true)
		if kind == "ThroughStation" then
			buildContinuousTrackSpan(root, stationBaseCf, -3.5, -56, 56, false, false)
			buildContinuousTrackSpan(root, stationBaseCf, 3.5, -56, 56, false, false)
		end
	end

	if kind == "Depot" then
		makePart(
			root,
			"DepotYardBeacon",
			Vector3.new(4.2, 0.5, 0.35),
			stationBaseCf * CFrame.new(0, 8.8, 22.4),
			LED_AMBER,
			Enum.Material.Neon,
			false
		)
		buildDepotYardUpgrade(root, stationBaseCf)
		return root
	end

	local deckY = 2.0
	local function addPlatformApron(xCenter: number, width: number, zMin: number, zMax: number, edgeX: number)
		local len = zMax - zMin
		local zMid = (zMin + zMax) * 0.5
		makePart(
			root,
			"PlatformDeckExt",
			Vector3.new(width, 2.0, len),
			stationBaseCf * CFrame.new(xCenter, 1.0, zMid),
			PLATFORM_TILE,
			Enum.Material.Concrete,
			true
		)
		makePart(
			root,
			"TactileStrip",
			Vector3.new(0.75, 0.08, len - 1),
			stationBaseCf * CFrame.new(edgeX + (if xCenter < 0 then -0.85 else 0.85), deckY + 0.05, zMid),
			SAFETY_YELLOW,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	local function addCanopySpan(
		xCenter: number,
		width: number,
		zMin: number,
		zMax: number,
		colX: number?,
		colZs: { number }?
	)
		local len = zMax - zMin
		local zMid = (zMin + zMax) * 0.5
		makePart(
			root,
			"GlassCanopy",
			Vector3.new(width, 0.32, len),
			stationBaseCf * CFrame.new(xCenter, 12.15, zMid),
			GLASS_TINT,
			Enum.Material.Glass,
			false
		)
		local lamp = makePart(
			root,
			"CanopyLamp",
			Vector3.new(0.45, 0.16, len - 4),
			stationBaseCf * CFrame.new(xCenter, 11.85, zMid),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		lamp:AddTag("CityStreetLight")
		local pl = Instance.new("PointLight")
		pl.Name = "PlatformLight"
		pl.Color = WARM_LAMP
		pl.Range = 30
		pl.Brightness = 0.75
		pl.Shadows = false
		pl.Parent = lamp
		local resolvedColX = colX or xCenter
		local resolvedColZs = colZs or { zMin + 8, 0, zMax - 8 }
		for _, pz in resolvedColZs do
			makePart(
				root,
				"CanopyColumn",
				Vector3.new(0.45, 10.1, 0.45),
				stationBaseCf * CFrame.new(resolvedColX, 7.05, pz),
				DARK_METAL,
				Enum.Material.Metal,
				true
			)
		end
	end

	local function addNameboard(pos: Vector3, platLabel: string, yawDeg: number?)
		local board = makePart(
			root,
			"StationSignboard",
			Vector3.new(8.2, 1.9, 0.36),
			stationBaseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(yawDeg or 0), 0),
			DARK_METAL,
			Enum.Material.SmoothPlastic,
			false
		)
		buildNameboardGui(board, Enum.NormalId.Front, code, displayName, platLabel)
		buildNameboardGui(board, Enum.NormalId.Back, code, displayName, platLabel)
	end

	if kind == "SmallHalt" then
		local legacySmallHaltClutter = {
			Canopy = true,
			FasciaStripe = true,
			CanopyPost = true,
			Bench = true,
			SignBoard = true,
			Ramp = true,
			TicketKiosk = true,
			TicketRoof = true,
			StopMarkerPost = true,
			StopMarkerSign = true,
			LampPost = true,
			LampHead = true,
			SafetyBollard = true,
			TrashBin = true,
			EdgeStripe = true,
		}
		for _, child in model:GetChildren() do
			if child ~= model.PrimaryPart and child ~= root and legacySmallHaltClutter[child.Name] then
				child:Destroy()
			end
		end
		local legacyPlat = model:FindFirstChild("Platform")
		if legacyPlat and legacyPlat:IsA("BasePart") then
			legacyPlat.Size = Vector3.new(9.0, 2.0, 56)
			legacyPlat.CFrame = stationBaseCf * CFrame.new(-9.05, 1.0, 0)
		end
		-- Extend single side platform cleanly to 112 studs (-56..+56) flush to X = -4.55
		addPlatformApron(-9.05, 9.0, -56, 56, -4.55)
		buildPlatformEndFence(root, stationBaseCf, -9.05, 9.0, deckY, -55.7)
		buildPlatformEndFence(root, stationBaseCf, -9.05, 9.0, deckY, 55.7)
		addCanopySpan(-8.4, 7.8, -48, 48)
		buildPlatformWindbreak(root, stationBaseCf, -13.15, deckY, -46, 46, { { -32, -24 }, { 5, 15 } })
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, -1)
		buildBoardingMarkers(root, stationBaseCf, -4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, -1)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-8.2, 8.8, -12), "Platform 1", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-8.2, 8.8, 18), "Platform 1", code)
		addNameboard(Vector3.new(-8.2, 7.4, -30), "P1", 90)
		addNameboard(Vector3.new(-8.2, 7.4, 30), "P1", 90)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.2, deckY, -20), 0)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.2, deckY, 22), 0)
		buildVendingMachine(root, stationBaseCf, Vector3.new(-12.2, deckY, -4), 0)
		buildTicketKiosk(root, stationBaseCf, Vector3.new(-12.2, deckY, 2), 0)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.6, deckY, 8.4), 90, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.6, deckY, 11.6), 90, code)
		buildAccessRamp(root, stationBaseCf, Vector3.new(-17.35, 0, 10), 7.8, 8.0, 90)
		buildAccessRamp(root, stationBaseCf, Vector3.new(-17.35, 0, -28), 4.2, 8.0, 90)
		buildEntrancePortal(root, stationBaseCf, Vector3.new(-13.2, 0, 10), 8.2, 90, code, displayName)
	elseif kind == "ThroughStation" then
		local legacyClutterNames = {
			Canopy = true,
			FasciaStripe = true,
			CanopyPost = true,
			Overpass = true,
			TicketHall = true,
			Bench = true,
			SignBoard = true,
			StopMarkerPost = true,
			StopMarkerSign = true,
			LampPost = true,
			LampHead = true,
			DestBoard = true,
			EdgeStripe = true,
		}
		for _, child in model:GetChildren() do
			if child ~= model.PrimaryPart and child ~= root and legacyClutterNames[child.Name] then
				child:Destroy()
			end
		end
		-- Dual commuter side platforms hugging central track cleanly at X = +-4.55 (-56..+56)
		addPlatformApron(-9.5, 9.9, -56, 56, -4.55)
		addPlatformApron(9.5, 9.9, -56, 56, 4.55)
		buildPlatformEndFence(root, stationBaseCf, -9.5, 9.9, deckY, -55.7)
		buildPlatformEndFence(root, stationBaseCf, -9.5, 9.9, deckY, 55.7)
		buildPlatformEndFence(root, stationBaseCf, 9.5, 9.9, deckY, -55.7)
		buildPlatformEndFence(root, stationBaseCf, 9.5, 9.9, deckY, 55.7)
		addCanopySpan(-9.2, 8.4, -22, 50, -12.9, { -18, 12, 42 })
		addCanopySpan(9.2, 8.4, -22, 50, 12.9, { -18, 12, 42 })
		buildPlatformWindbreak(root, stationBaseCf, -14.2, deckY, -48, 48, { { -10.2, -1.8 } })
		buildPlatformWindbreak(root, stationBaseCf, 14.2, deckY, -48, 48, { { 1.8, 10.2 } })
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, -1)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, 4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, 1)
		buildBoardingMarkers(root, stationBaseCf, -4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, -1)
		buildBoardingMarkers(root, stationBaseCf, 4.55, deckY, { -49, -35, -21, -7, 7, 21, 35, 49 }, 1)
		buildPedestrianOverpass(root, stationBaseCf, deckY, -44)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-9.0, 9.2, -14), "Platform 1", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(9.0, 9.2, 14), "Platform 2", code)
		addNameboard(Vector3.new(-9.2, 8.0, 24), "P1", 90)
		addNameboard(Vector3.new(9.2, 8.0, -12), "P2", 90)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.8, deckY, 26), 0)
		buildSeatBench(root, stationBaseCf, Vector3.new(10.8, deckY, 26), 180)
		buildVendingMachine(root, stationBaseCf, Vector3.new(-13.0, deckY, 16), 0)
		buildVendingMachine(root, stationBaseCf, Vector3.new(13.0, deckY, -12), 180)
		buildTicketKiosk(root, stationBaseCf, Vector3.new(-13.0, deckY, 3), 0)
		buildTicketKiosk(root, stationBaseCf, Vector3.new(13.0, deckY, -3), 180)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.75, deckY, -7.6), 90, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.75, deckY, -4.4), 90, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(12.75, deckY, 4.4), -90, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(12.75, deckY, 7.6), -90, code)
		buildAccessRamp(root, stationBaseCf, Vector3.new(-18.45, 0, -6), 7.6, 8.0, 90)
		buildAccessRamp(root, stationBaseCf, Vector3.new(18.45, 0, 6), 7.6, 8.0, -90)
		buildEntrancePortal(root, stationBaseCf, Vector3.new(-14.2, 0, -6), 8.6, 90, code, displayName)
		buildEntrancePortal(root, stationBaseCf, Vector3.new(14.2, 0, 6), 8.6, -90, code, displayName)
	elseif kind == "Terminal" then
		local legacyTerminalClutter = {
			TicketKiosk = true,
			Bench = true,
			EdgeStripe = true,
			SignBoard = true,
			LampPost = true,
			LampHead = true,
			StopMarkerPost = true,
			StopMarkerSign = true,
			DestBoard = true,
		}
		for _, child in model:GetChildren() do
			if child ~= model.PrimaryPart and child ~= root and legacyTerminalClutter[child.Name] then
				child:Destroy()
			end
		end
		-- Dual terminal platforms reaching from concourse Z = -14 out to Z = +54
		addPlatformApron(-9.4, 9.7, -14, 54, -4.55)
		addPlatformApron(9.4, 9.7, -14, 54, 4.55)
		buildPlatformEndFence(root, stationBaseCf, -9.4, 9.7, deckY, 53.7)
		buildPlatformEndFence(root, stationBaseCf, 9.4, 9.7, deckY, 53.7)
		addCanopySpan(-9.2, 8.4, -10, 50)
		addCanopySpan(9.2, 8.4, -10, 50)
		buildPlatformWindbreak(root, stationBaseCf, -14.0, deckY, -10, 50, { { 16, 24 } })
		buildPlatformWindbreak(root, stationBaseCf, 14.0, deckY, -10, 50, { { 16, 24 } })
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.55, deckY, { -1, 13, 27, 41 }, -1)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, 4.55, deckY, { -1, 13, 27, 41 }, 1)
		buildBoardingMarkers(root, stationBaseCf, -4.55, deckY, { -1, 13, 27, 41 }, -1)
		buildBoardingMarkers(root, stationBaseCf, 4.55, deckY, { -1, 13, 27, 41 }, 1)
		buildTerminalConcourse(root, stationBaseCf, deckY, code, displayName)
		-- Main concourse departure screen + per-platform boards
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(0, 7.6, -15.4), "Main Concourse", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-9.0, 9.0, 18), "Track 1", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(9.0, 9.0, 18), "Track 2", code)
		addNameboard(Vector3.new(0, 11.4, -28.6), "TERM", 0)
		addNameboard(Vector3.new(-9.2, 7.5, 42), "T1", 90)
		addNameboard(Vector3.new(9.2, 7.5, 42), "T2", 90)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.8, deckY, 6), 0)
		buildSeatBench(root, stationBaseCf, Vector3.new(10.8, deckY, 6), 180)
		buildVendingMachine(root, stationBaseCf, Vector3.new(-12.8, deckY, -6), 0)
		buildVendingMachine(root, stationBaseCf, Vector3.new(12.8, deckY, -6), 180)
		buildTicketGate(root, stationBaseCf, Vector3.new(-10.2, deckY, -13.5), 0, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(-7.0, deckY, -13.5), 0, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(7.0, deckY, -13.5), 0, code)
		buildTicketGate(root, stationBaseCf, Vector3.new(10.2, deckY, -13.5), 0, code)
		buildAccessRamp(root, stationBaseCf, Vector3.new(-18.25, 0, 20), 4.4, 8.0, 90)
		buildAccessRamp(root, stationBaseCf, Vector3.new(18.25, 0, 20), 4.4, 8.0, -90)
	end

	return root
end

function RailStationKit.setHomeDoorsProgress(
	stationModel: Model,
	progress: number,
	trainApproaching: boolean?,
	pairProgress: { [Model]: number }?
)
	local upgrade = stationModel:FindFirstChild("StationUpgrade")
	local homeDoors = if upgrade then upgrade:FindFirstChild("HomeDoors") else nil
	if not homeDoors then
		return
	end
	local openAmount = 0
	for _, child in homeDoors:GetChildren() do
		if child:IsA("Model") then
			local rawP = if pairProgress then (pairProgress[child] or 0) else progress
			local t = math.clamp(rawP, 0, 1)
			openAmount = math.max(openAmount, t)
			local eased = t * t * (3 - 2 * t)
			local lampColor = if eased > 0.7
				then DOOR_LAMP_OPEN
				elseif eased > 0.05 or trainApproaching == true then DOOR_LAMP_WARN
				else DOOR_LAMP_IDLE
			local solidWhenClosed = eased < 0.25

			for _, desc in child:GetDescendants() do
				if desc:IsA("BasePart") then
					if desc.Name == "HomeDoorL" or desc.Name == "HomeDoorR" then
						local side = desc:GetAttribute("HomeDoorSide")
						local slide = desc:GetAttribute("SlideDistance")
						local closedCf = desc:GetAttribute("ClosedCFrame")
						if typeof(side) == "number" and typeof(slide) == "number" and typeof(closedCf) == "CFrame" then
							desc.CFrame = closedCf * CFrame.new(0, 0, side * slide * eased)
							desc.CanCollide = solidWhenClosed
						end
					elseif desc.Name == "HomeDoorLamp" then
						desc.Color = lampColor
					end
				end
			end
		end
	end
	local state = if openAmount >= 0.95 then "open" elseif openAmount > 0.05 then "moving" else "closed"
	if stationModel:GetAttribute("PlatformDoors") ~= state then
		stationModel:SetAttribute("PlatformDoors", state)
	end
end

function RailStationKit.updateStationDisplay(
	stationModel: Model,
	clockText: string,
	nextTrainText: string,
	secondTrainText: string,
	headerOverride: string?
)
	local upgrade = stationModel:FindFirstChild("StationUpgrade")
	if not upgrade then
		return
	end
	for _, desc in upgrade:GetChildren() do
		if desc:IsA("BasePart") and desc.Name == "StationInfoBoard" then
			for _, child in desc:GetChildren() do
				if child:IsA("SurfaceGui") then
					local root = child:FindFirstChild("ScreenRoot")
					if root then
						local clk = root:FindFirstChild("ClockLabel", true)
						if clk and clk:IsA("TextLabel") then
							clk.Text = clockText
						end
						local nxt = root:FindFirstChild("NextTrainLabel", true)
						if nxt and nxt:IsA("TextLabel") then
							nxt.Text = nextTrainText
						end
						local snd = root:FindFirstChild("SecondTrainLabel", true)
						if snd and snd:IsA("TextLabel") then
							snd.Text = secondTrainText
						end
						if headerOverride then
							local hdr = root:FindFirstChild("HeaderLabel", true)
							if hdr and hdr:IsA("TextLabel") then
								hdr.Text = headerOverride
							end
						end
					end
				end
			end
		end
	end
end

return RailStationKit
