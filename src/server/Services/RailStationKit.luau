--!strict
--[[
	Commuter-rail station architectural & interactive upgrade kit.
	Adds full 224-stud rail-to-rail continuity, tactile yellow platform edges,
	emerald commuter station nameboards, overhead dual-sided live clock &
	next-train LED displays, IC ticket gates, sit-able benches, and animated
	sliding platform home doors without modifying base RailModelKit ceilings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	mat: Enum.Material,
	collide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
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
	lineText.Text = "<  PREV STATION          CENTRAL METRO LINE          NEXT STATION  >"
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
		local doorSize = Vector3.new(0.18, 2.9, 2.2)
		for _, side in { -1, 1 } do
			local closedCf = baseCf * CFrame.new(edgeX, deckY + 1.5, zCenter + side * 1.1)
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

			local windowTrim = Instance.new("SurfaceGui")
			windowTrim.Name = "DoorBadge"
			windowTrim.Face = if trackDirOutwardSign < 0 then Enum.NormalId.Right else Enum.NormalId.Left
			windowTrim.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			windowTrim.PixelsPerStud = 28
			windowTrim.Parent = leaf
			local stripe = Instance.new("Frame")
			stripe.Size = UDim2.fromScale(1, 0.16)
			stripe.Position = UDim2.fromScale(0, 0.12)
			stripe.BackgroundColor3 = LINE_GREEN
			stripe.BorderSizePixel = 0
			stripe.Parent = windowTrim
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

local function buildTicketGate(folder: Instance, baseCf: CFrame, pos: Vector3, rotYDeg: number)
	local gateCf = baseCf * CFrame.new(pos) * CFrame.Angles(0, math.rad(rotYDeg), 0)
	local gate = Instance.new("Model")
	gate.Name = "TicketGate"
	gate.Parent = folder

	local leftPost = makePart(
		gate,
		"GateHousingL",
		Vector3.new(0.45, 2.8, 3.2),
		gateCf * CFrame.new(-1.35, 1.4, 0),
		DOOR_SILVER,
		Enum.Material.Metal,
		true
	)
	makePart(
		gate,
		"GateHousingR",
		Vector3.new(0.45, 2.8, 3.2),
		gateCf * CFrame.new(1.35, 1.4, 0),
		DOOR_SILVER,
		Enum.Material.Metal,
		true
	)
	makePart(
		gate,
		"GateTopBandL",
		Vector3.new(0.48, 0.24, 3.24),
		gateCf * CFrame.new(-1.35, 2.68, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)
	makePart(
		gate,
		"GateTopBandR",
		Vector3.new(0.48, 0.24, 3.24),
		gateCf * CFrame.new(1.35, 2.68, 0),
		LINE_GREEN,
		Enum.Material.SmoothPlastic,
		false
	)

	local readerL = makePart(
		gate,
		"GateReader",
		Vector3.new(0.36, 0.12, 0.56),
		gateCf * CFrame.new(-1.35, 2.84, 1.15) * CFrame.Angles(math.rad(-18), 0, 0),
		LED_CYAN,
		Enum.Material.Neon,
		false
	)
	local flapL = makePart(
		gate,
		"GateFlapL",
		Vector3.new(0.95, 1.4, 0.16),
		gateCf * CFrame.new(-0.68, 1.45, 0),
		Color3.fromRGB(220, 62, 62),
		Enum.Material.SmoothPlastic,
		false
	)
	local flapR = makePart(
		gate,
		"GateFlapR",
		Vector3.new(0.95, 1.4, 0.16),
		gateCf * CFrame.new(0.68, 1.45, 0),
		Color3.fromRGB(220, 62, 62),
		Enum.Material.SmoothPlastic,
		false
	)
	local closedLCf = flapL.CFrame
	local closedRCf = flapR.CFrame

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TicketGatePrompt"
	prompt.ActionText = "Tap IC Card"
	prompt.ObjectText = "Ticket Gate"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = leftPost

	pcall(function()
		prompt.Triggered:Connect(function()
			readerL.Color = LED_GREEN
			flapL.CFrame = closedLCf * CFrame.new(-0.55, 0, 0)
			flapR.CFrame = closedRCf * CFrame.new(0.55, 0, 0)
			task.delay(1.6, function()
				if readerL.Parent then
					readerL.Color = LED_CYAN
				end
				if flapL.Parent then
					flapL.CFrame = closedLCf
				end
				if flapR.Parent then
					flapR.CFrame = closedRCf
				end
			end)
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
	makePart(
		folder,
		"VendingBody",
		Vector3.new(1.8, 4.4, 2.6),
		cf * CFrame.new(0, 2.2, 0),
		Color3.fromRGB(48, 128, 198),
		Enum.Material.SmoothPlastic,
		true
	)
	makePart(
		folder,
		"VendingDisplay",
		Vector3.new(0.14, 2.0, 2.1),
		cf * CFrame.new(0.9, 2.75, 0),
		Color3.fromRGB(224, 242, 255),
		Enum.Material.Neon,
		false
	)
	makePart(
		folder,
		"VendingTray",
		Vector3.new(0.32, 0.7, 1.7),
		cf * CFrame.new(0.84, 0.9, 0),
		DARK_METAL,
		Enum.Material.Metal,
		false
	)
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

	local function addCanopySpan(xCenter: number, width: number, zMin: number, zMax: number)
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
		makePart(
			root,
			"CanopyLamp",
			Vector3.new(0.45, 0.16, len - 4),
			stationBaseCf * CFrame.new(xCenter, 11.85, zMid),
			WARM_LAMP,
			Enum.Material.Neon,
			false
		)
		for _, pz in { zMin + 8, 0, zMax - 8 } do
			makePart(
				root,
				"CanopyColumn",
				Vector3.new(0.45, 10.1, 0.45),
				stationBaseCf * CFrame.new(xCenter, 7.05, pz),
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
		-- Extend single side platform cleanly to 108 studs (-54..+54) flush to X = -4.25
		addPlatformApron(-8.8, 9.1, -54, 54, -4.35)
		addCanopySpan(-8.4, 7.8, -48, 48)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.35, deckY, { -36, -18, 0, 18, 36 }, -1)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-8.2, 8.8, -12), "Platform 1", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-8.2, 8.8, 18), "Platform 1", code)
		addNameboard(Vector3.new(-8.2, 7.4, -30), "P1", 90)
		addNameboard(Vector3.new(-8.2, 7.4, 30), "P1", 90)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.2, deckY, -20), 0)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.2, deckY, 22), 0)
		buildVendingMachine(root, stationBaseCf, Vector3.new(-12.2, deckY, -4), 0)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.6, deckY, 8), 90)
		buildTicketGate(root, stationBaseCf, Vector3.new(-12.6, deckY, 12), 90)
	elseif kind == "ThroughStation" then
		-- Dual commuter side platforms hugging central track cleanly at X = +-4.55 (-56..+56)
		addPlatformApron(-9.5, 9.9, -56, 56, -4.55)
		addPlatformApron(9.5, 9.9, -56, 56, 4.55)
		addCanopySpan(-9.2, 8.4, -50, 50)
		addCanopySpan(9.2, 8.4, -50, 50)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.55, deckY, { -36, -18, 0, 18, 36 }, -1)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, 4.55, deckY, { -36, -18, 0, 18, 36 }, 1)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(-9.0, 9.0, -14), "Platform 1", code)
		buildOverheadDisplayScreen(root, stationBaseCf, Vector3.new(9.0, 9.0, 14), "Platform 2", code)
		addNameboard(Vector3.new(-9.2, 7.5, 24), "P1", 90)
		addNameboard(Vector3.new(9.2, 7.5, -24), "P2", 90)
		buildSeatBench(root, stationBaseCf, Vector3.new(-10.8, deckY, -24), 0)
		buildSeatBench(root, stationBaseCf, Vector3.new(10.8, deckY, 24), 180)
		buildVendingMachine(root, stationBaseCf, Vector3.new(-13.0, deckY, 12), 0)
		buildVendingMachine(root, stationBaseCf, Vector3.new(13.0, deckY, -12), 180)
		buildTicketGate(root, stationBaseCf, Vector3.new(-13.6, deckY, -6), 90)
		buildTicketGate(root, stationBaseCf, Vector3.new(13.6, deckY, 6), 90)
	elseif kind == "Terminal" then
		-- Dual terminal platforms reaching from concourse Z = -14 out to Z = +54
		addPlatformApron(-9.4, 9.7, -14, 54, -4.55)
		addPlatformApron(9.4, 9.7, -14, 54, 4.55)
		addCanopySpan(-9.2, 8.4, -10, 50)
		addCanopySpan(9.2, 8.4, -10, 50)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, -4.55, deckY, { -2, 16, 34, 48 }, -1)
		buildHomeDoorRow(homeDoorsFolder, stationBaseCf, 4.55, deckY, { -2, 16, 34, 48 }, 1)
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
		buildTicketGate(root, stationBaseCf, Vector3.new(-8.5, deckY, -13.5), 0)
		buildTicketGate(root, stationBaseCf, Vector3.new(8.5, deckY, -13.5), 0)
	end

	return root
end

function RailStationKit.setHomeDoorsProgress(stationModel: Model, progress: number)
	local upgrade = stationModel:FindFirstChild("StationUpgrade")
	local homeDoors = if upgrade then upgrade:FindFirstChild("HomeDoors") else nil
	if not homeDoors then
		return
	end
	local t = math.clamp(progress, 0, 1)
	local lampColor = if t > 0.7 then DOOR_LAMP_OPEN elseif t > 0.05 then DOOR_LAMP_WARN else DOOR_LAMP_IDLE
	local solidWhenClosed = t < 0.55

	for _, desc in homeDoors:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "HomeDoorL" or desc.Name == "HomeDoorR" then
				local side = desc:GetAttribute("HomeDoorSide")
				local slide = desc:GetAttribute("SlideDistance")
				local closedCf = desc:GetAttribute("ClosedCFrame")
				if typeof(side) == "number" and typeof(slide) == "number" and typeof(closedCf) == "CFrame" then
					desc.CFrame = closedCf * CFrame.new(0, 0, side * slide * t)
					desc.CanCollide = solidWhenClosed
				end
			elseif desc.Name == "HomeDoorLamp" then
				desc.Color = lampColor
			end
		end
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
	for _, desc in upgrade:GetDescendants() do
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
