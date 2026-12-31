-- Unit tests for station-track connectivity, aligned station absorption,
-- commuter station architecture, live clock/next-train LED screens,
-- interactive ticket gates, and animated platform home doors.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local PlacementRules =
	luau.load(fs.readFile("src/shared/RailPlacementRules.luau"), { debugName = "RailPlacementRules" })()
local GraphRules = luau.load(fs.readFile("src/shared/RailGraphRules.luau"), { debugName = "RailGraphRules" })()
local ModelRules = luau.load(fs.readFile("src/shared/RailModelRules.luau"), { debugName = "RailModelRules" })()

local sharedMock = {
	PlayerScaleRules = require("../src/shared/PlayerScaleRules"),
	Config = {},
	EconomyConfig = {},
	RailModelRules = ModelRules,
}
local env = {
	game = {
		GetService = function(_, svcName: string)
			if svcName == "ReplicatedStorage" then
				return { Shared = sharedMock }
			end
			return {}
		end,
	},
	require = function(module)
		return module
	end,
}
for _, name in { "CFrame", "Color3", "Vector3", "Vector2", "Instance", "Enum", "UDim", "UDim2", "NumberSequence" } do
	env[name] = roblox[name]
end
env.TweenInfo = (roblox :: any).TweenInfo or {
	new = function()
		return {}
	end,
}

local ModelKit = luau.load(fs.readFile("src/shared/RailModelKit.luau"), {
	debugName = "RailModelKit",
	injectGlobals = true,
	environment = env,
})()

local StationKit = luau.load(fs.readFile("src/server/Services/RailStationKit.luau"), {
	debugName = "RailStationKit",
	injectGlobals = true,
	environment = env,
})()

local checks = 0
local SimRules = luau.load(fs.readFile("src/shared/RailSimulationRules.luau"), { debugName = "RailSimulationRules" })()
local Pose = luau.load(fs.readFile("src/shared/RailPose.luau"), {
	debugName = "RailPose",
	injectGlobals = true,
	environment = {
		script = { Parent = { RailGraphRules = GraphRules } },
		require = function(m)
			return m
		end,
		Vector3 = roblox.Vector3,
		CFrame = roblox.CFrame,
	},
})()

local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- 1. Pure through-station track graph connectivity & collinear polyline across A -> B -> C
local stations = {
	{ anchorX = 10, anchorZ = 20, heading = 90, kind = "SmallHalt" },
	{ anchorX = 30, anchorZ = 20, heading = 90, kind = "ThroughStation" },
	{ anchorX = 50, anchorZ = 20, heading = 90, kind = "Terminal" },
}
local realTrack = {}
for x = 24, 29 do
	table.insert(realTrack, { x = x, z = 20, heading = 90, shape = "Straight" })
end
-- Dragged in reverse heading (270) between B and C to verify bidirectional connection into stations.
for x = 49, 44, -1 do
	table.insert(realTrack, { x = x, z = 20, heading = 270, shape = "Straight" })
end

local stnSegs = GraphRules.stationThroughSegments(stations)
check("stationThroughSegments emits 14+14+12 = 40 cells", #stnSegs == 40)

local augmented = GraphRules.augmentWithStations(realTrack, stations)
local throughPath = GraphRules.findSegmentPath(augmented, 16, 20, 56, 20, 2)
check(
	"findSegmentPath routes continuously from Station A THROUGH Station B into Terminal C",
	throughPath ~= nil and #throughPath >= 36
)

if throughPath then
	local pts = GraphRules.chainPoints(throughPath, 16, 0, 0)
	local poly = GraphRules.buildPolyline(pts)
	check(
		"through-station route builds clean gap-free collinear polyline",
		#poly.points == 2 and poly.length >= 30 * 16
	)
end

-- 2. Station centerline matching & track absorption alignment rules
check(
	"headingsParallel matches equal and 180-deg opposite",
	PlacementRules.headingsParallel(90, 270) and not PlacementRules.headingsParallel(90, 0)
)
check(
	"isStationCenterlineCell matches aligned parallel drag inside SmallHalt",
	PlacementRules.isStationCenterlineCell(15, 20, 270, stations) == stations[1]
)
check(
	"isStationCenterlineCell rejects perpendicular heading or platform side cell",
	PlacementRules.isStationCenterlineCell(15, 20, 0, stations) == nil
		and PlacementRules.isStationCenterlineCell(15, 19, 90, stations) == nil
)
check(
	"canStationAbsorbSegment accepts ground Straight aligned on centerline and rejects Curve/Elevated/Perp",
	PlacementRules.canStationAbsorbSegment(
		10,
		20,
		90,
		"SmallHalt",
		{ x = 15, z = 20, heading = 270, shape = "Straight", elevation = 0 }
	)
		and not PlacementRules.canStationAbsorbSegment(
			10,
			20,
			90,
			"SmallHalt",
			{ x = 15, z = 20, heading = 90, shape = "CurveRight", elevation = 0 }
		)
		and not PlacementRules.canStationAbsorbSegment(
			10,
			20,
			90,
			"SmallHalt",
			{ x = 15, z = 20, heading = 90, shape = "Straight", elevation = 1 }
		)
		and not PlacementRules.canStationAbsorbSegment(
			10,
			20,
			90,
			"SmallHalt",
			{ x = 15, z = 20, heading = 0, shape = "Straight", elevation = 0 }
		)
)
local hMid, snappedMid = PlacementRules.snapHeading(15, 20, {}, 0, stations)
check("snapHeading aligns when hovering a station centerline cell", hMid == 90 and snappedMid)

-- 3. Station clock formatter checks
check(
	"formatClockTime formats city hours into HH:MM cleanly",
	StationKit.formatClockTime(0) == "00:00"
		and StationKit.formatClockTime(8.5) == "08:30"
		and StationKit.formatClockTime(14.75) == "14:45"
		and StationKit.formatClockTime(24) == "00:00"
		and StationKit.formatClockTime(0 / 0) == "00:00"
)

-- 4. Commuter-rail station model enhancements, home doors animation, & LED screens
local builders = {
	SmallHalt = ModelKit.buildSmallHalt,
	ThroughStation = ModelKit.buildThroughStation,
	Terminal = ModelKit.buildTerminal,
	Depot = ModelKit.buildDepot,
}

for _, kind in { "SmallHalt", "ThroughStation", "Terminal", "Depot" } do
	local model = builders[kind](101, "Medium")
	local baseCf = roblox.CFrame.new(0, 0, 0)
	local upgrade = StationKit.enhanceStation(model, kind, baseCf, 1, kind .. " (10,20)")
	assert(upgrade ~= nil, kind .. " StationUpgrade missing")

	local minRailZ, maxRailZ = math.huge, -math.huge
	local homeDoorCount = 0
	local seatCount = 0
	local gatePromptCount = 0
	local boardCount = 0
	local tactileCount = 0
	local signboardCount = 0
	local rampCount = 0
	local kioskCount = 0
	local markerCount = 0
	local windbreakCount = 0
	local overpassDeckY: number? = nil
	local concourseSkylightCount = 0
	local depotGantryCount = 0
	local depotWalkwayCount = 0
	local badBrand = false

	for _, desc in upgrade:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "ApproachRail" then
				minRailZ = math.min(minRailZ, desc.CFrame.Position.Z - desc.Size.Z * 0.5)
				maxRailZ = math.max(maxRailZ, desc.CFrame.Position.Z + desc.Size.Z * 0.5)
			elseif desc.Name == "HomeDoorL" or desc.Name == "HomeDoorR" then
				homeDoorCount += 1
			elseif desc.Name == "TactileStrip" then
				tactileCount += 1
			elseif desc.Name == "StationSignboard" then
				signboardCount += 1
			elseif desc.Name == "StationInfoBoard" then
				boardCount += 1
			elseif desc.Name == "AccessRamp" then
				rampCount += 1
			elseif desc.Name == "BoardingMarker" then
				markerCount += 1
			elseif desc.Name == "WindbreakGlass" then
				windbreakCount += 1
			elseif desc.Name == "OverpassDeck" then
				overpassDeckY = desc.CFrame.Position.Y
			elseif desc.Name == "ConcourseSkylight" then
				concourseSkylightCount += 1
			elseif desc.Name == "DepotGantryBeam" then
				depotGantryCount += 1
			elseif desc.Name == "DepotWalkway" then
				depotWalkwayCount += 1
			end
			if desc:IsA("Seat") then
				seatCount += 1
			end
		elseif desc:IsA("Model") and desc.Name == "TicketKiosk" then
			kioskCount += 1
		elseif desc:IsA("ProximityPrompt") and desc.Name == "TicketGatePrompt" then
			gatePromptCount += 1
		elseif desc:IsA("TextLabel") then
			local upper = string.upper(desc.Text)
			if string.find(upper, "%f[%a]JR%f[%A]") or string.find(upper, "SUICA") or string.find(upper, "PASMO") then
				badBrand = true
			end
		end
	end

	check(kind .. " uses zero commercial trademarks", not badBrand)
	if kind == "Terminal" then
		check(kind .. " approach rail reaches +112 entry edge cleanly", maxRailZ >= 111.5)
		check(kind .. " includes TerminalConcourse skylights", concourseSkylightCount >= 2)
	elseif kind == "ThroughStation" then
		check(kind .. " track continuity spans full 224 studs (-112..+112)", minRailZ <= -111.5 and maxRailZ >= 111.5)
		check(
			kind .. " PedestrianOverpass clears catenary height",
			overpassDeckY ~= nil and overpassDeckY > ModelRules.TRACK_GEOMETRY.CATENARY_ARM_Y
		)
	elseif kind == "Depot" then
		check(kind .. " track continuity spans full 224 studs (-112..+112)", minRailZ <= -111.5 and maxRailZ >= 111.5)
		check(kind .. " includes gantry crane & inspection walkway", depotGantryCount >= 1 and depotWalkwayCount >= 1)
	else
		check(kind .. " track continuity spans full 224 studs (-112..+112)", minRailZ <= -111.5 and maxRailZ >= 111.5)
	end

	if kind ~= "Depot" then
		if kind == "SmallHalt" or kind == "Terminal" then
			local hasLegacyBlocker = false
			for _, child in model:GetChildren() do
				if
					child:IsA("BasePart")
					and (
						child.Name == "TicketKiosk"
						or child.Name == "TicketRoof"
						or child.Name == "SignBoard"
						or child.Name == "Ramp"
					)
				then
					hasLegacyBlocker = true
					break
				end
			end
			check(
				kind .. " removes legacy colliding TicketKiosk/TicketRoof/SignBoard/Ramp clutter",
				not hasLegacyBlocker
			)
		end

		local gateCount = 0
		local gatesComplete = true
		for _, desc in upgrade:GetDescendants() do
			if desc:IsA("Model") and desc.Name == "TicketGate" then
				gateCount += 1
				for _, partName in
					{
						"GateReaderIn",
						"GateReaderOut",
						"GateLcdIn",
						"GateLcdOut",
						"GateFlapL",
						"GateFlapR",
						"GateFloorGuide",
						"GateStatusSign",
					}
				do
					if not desc:FindFirstChild(partName) then
						gatesComplete = false
					end
				end
				if not desc:FindFirstChild("TicketGatePrompt", true) then
					gatesComplete = false
				end
			end
		end
		check(
			kind .. " TicketGates expose dual readers, fare LCDs, flaps, floor guide, and high sign",
			gateCount >= 2 and gatesComplete
		)

		check(
			kind .. " includes home doors, clock/arrival screens, ticket gates, tactile strip, nameboards & seats",
			homeDoorCount >= 8
				and boardCount >= 2
				and gatePromptCount >= 2
				and tactileCount >= 1
				and signboardCount >= 2
				and seatCount >= 2
				and rampCount >= 2
				and kioskCount >= 1
				and markerCount >= 4
				and windbreakCount >= 1
		)

		-- Animate home doors open & closed and verify physical displacement + collision switch.
		local sampleDoor = upgrade:FindFirstChild("HomeDoorL", true) :: any
		assert(sampleDoor ~= nil, kind .. " missing sample HomeDoorL")
		local closedCf = sampleDoor:GetAttribute("ClosedCFrame")
		StationKit.setHomeDoorsProgress(model, 1)
		check(kind .. " platform status reports fully open", model:GetAttribute("PlatformDoors") == "open")
		local openPos = sampleDoor.CFrame.Position
		local openCollide = sampleDoor.CanCollide
		StationKit.setHomeDoorsProgress(model, 0)
		check(kind .. " platform status reports closed", model:GetAttribute("PlatformDoors") == "closed")
		local resetPos = sampleDoor.CFrame.Position
		local resetCollide = sampleDoor.CanCollide
		check(
			kind .. " home doors slide open >2 studs cleanly and close back flush",
			(openPos - closedCf.Position).Magnitude >= 2.0
				and openCollide == false
				and (resetPos - closedCf.Position).Magnitude < 1e-4
				and resetCollide == true
		)

		StationKit.updateStationDisplay(
			model,
			"18:45",
			"1st  Rapid · E235 -> Central  |  BOARDING (05s)",
			"2nd  Local -> Bay  |  In 22s"
		)
		local sampleBoard = upgrade:FindFirstChild("StationInfoBoard", true)
		local clkLbl = sampleBoard and sampleBoard:FindFirstChild("ClockLabel", true) :: any
		local nxtLbl = sampleBoard and sampleBoard:FindFirstChild("NextTrainLabel", true) :: any
		check(
			kind .. " overhead clock & arrival LED screen updates text",
			clkLbl ~= nil and clkLbl.Text == "18:45" and nxtLbl ~= nil and string.find(nxtLbl.Text, "BOARDING") ~= nil
		)
	end
	model:Destroy()
end

-- 5. Endpoint station route extension keeps 2-4 car train doorways aligned within 0.05 studs of HomeDoors
local gridSz = 16
local stnA = { anchorX = 10, anchorZ = 20, heading = 90, kind = "SmallHalt" }
local stnB = { anchorX = 34, anchorZ = 20, heading = 90, kind = "SmallHalt" }
local segsAB = {}
for x = 24, 33 do
	table.insert(segsAB, { x = x, z = 20, heading = 90, shape = "Straight" })
end
local augAB = GraphRules.augmentWithStations(segsAB, { stnA, stnB })
local rawAB = GraphRules.findSegmentPath(augAB, 16, 20, 40, 20, 4)
assert(rawAB ~= nil, "expected path between stnA and stnB")
local extAB = GraphRules.extendPathThroughStation(rawAB, stnA, true)
extAB = GraphRules.extendPathThroughStation(extAB, stnB, false)
local polyAB = GraphRules.buildPolyline(GraphRules.chainPoints(extAB, gridSz, 0, 0))

local stnBModel = ModelKit.buildSmallHalt(101, "Medium")
local stnBBaseCf = roblox.CFrame.new((34 + 6.5 + 0.5) * gridSz, 0, (20 + 0.5) * gridSz)
	* roblox.CFrame.Angles(0, -math.rad(90), 0)
local stnBUpgrade = StationKit.enhanceStation(stnBModel, "SmallHalt", stnBBaseCf, 2, "Station (34,20)")
local homeDoorPositions: { any } = {}
for _, hd in stnBUpgrade:FindFirstChild("HomeDoors"):GetChildren() do
	local p = hd:GetAttribute("DoorWorldPos")
	if p then
		table.insert(homeDoorPositions, p)
	end
end
local berthBX = (34 + 6.5 + 0.5) * gridSz
local berthBZ = (20 + 0.5) * gridSz
local rawDistB = GraphRules.closestDistance(polyAB, berthBX, berthBZ)
for _, cars in { 2, 3, 4 } do
	local minL, maxL, fits = SimRules.consistBounds(polyAB.length, cars)
	assert(fits, string.format("%d-car consist should fit extended route", cars))
	local halfSpan = ((cars - 1) * SimRules.CAR_SPACING) * 0.5
	local unclampedStopB = rawDistB + halfSpan
	check(
		string.format("%d-car endpoint station stop stays unclamped inside [minLead, maxLead]", cars),
		unclampedStopB >= minL and unclampedStopB <= maxL
	)
	local carDists = SimRules.consistCarDistances(unclampedStopB, polyAB.length, cars)
	for carIdx, dist in carDists do
		local hwb = if carIdx == 1 then SimRules.LEAD_HALF_WHEELBASE else SimRules.TRAILER_HALF_WHEELBASE
		local carCf = Pose.carCFrame(polyAB, dist, hwb)
		for _, doorZ in { -7.0, 7.0 } do
			local doorWorld = carCf * roblox.Vector3.new(-4.34, 0, doorZ)
			local minLongErr = math.huge
			local latClearance = math.huge
			for _, hp in homeDoorPositions do
				local delta = doorWorld - hp
				local longErr = math.abs(delta:Dot(stnBBaseCf.LookVector))
				if longErr < minLongErr then
					minLongErr = longErr
					latClearance = math.abs(delta:Dot(stnBBaseCf.RightVector))
				end
			end
			assert(
				minLongErr <= 0.05 and latClearance <= 0.35,
				string.format(
					"%d-car car %d doorZ %.1f misaligned (long %.3f, lat %.3f)",
					cars,
					carIdx,
					doorZ,
					minLongErr,
					latClearance
				)
			)
		end
	end
	checks += 1
	print(string.format("PASS %d-car train doors align within 0.05 studs of platform HomeDoors", cars))
end
stnBModel:Destroy()

local stand = ModelKit.buildTurnoutStand(true)
local blade = stand:FindFirstChild("Blade")
local straight = blade.CFrame
check(
	"Straight blade is emerald and upright",
	blade.Color.G > blade.Color.R and stand:GetAttribute("PreferBranch") == false
)
ModelKit.setTurnoutStand(stand, true)
check(
	"Branch blade moves and turns amber",
	blade.Color.R > blade.Color.G and blade.CFrame ~= straight and stand:GetAttribute("PreferBranch") == true
)
ModelKit.setTurnoutStand(stand, false)
check("Switch resets without duplicate parts", blade.CFrame == straight and #stand:GetChildren() == 4)
stand:Destroy()
local head = ModelKit.buildSignalHead("GREEN")
for _, aspect in { "GREEN", "YELLOW", "RED" } do
	ModelKit.setSignalAspect(head, aspect)
	check("Signal replicates " .. aspect, head:GetAttribute("BlockAspect") == aspect)
end
head:Destroy()

-- Realism checks: platform end fences, Terminal CAR 1..CAR 4 labels, night-lamp CityStreetLight tags, IC gate labels
do
	local expectedEndFences = { SmallHalt = 2, ThroughStation = 4, Terminal = 2 }
	local lampNames = {
		CanopyLamp = true,
		PortalLamp = true,
		OverpassLight = true,
		ConcourseHallLamp = true,
		DepotYardLamp = true,
	}
	for _, kind in { "SmallHalt", "ThroughStation", "Terminal", "Depot" } do
		local model = builders[kind](202, "Medium")
		local upgrade = StationKit.enhanceStation(model, kind, roblox.CFrame.new(0, 0, 0), 2, kind .. " Test")
		local fenceCount = 0
		local lampCount = 0
		local taggedLamps = 0
		local carLabels: { [string]: number } = {}
		local sawEntry, sawExit = false, false
		for _, desc in upgrade:GetDescendants() do
			if desc:IsA("BasePart") then
				if desc.Name == "PlatformEndFence" and desc.CanCollide then
					fenceCount += 1
				end
				if lampNames[desc.Name] then
					lampCount += 1
					if desc:HasTag("CityStreetLight") then
						taggedLamps += 1
					end
				end
				if desc.Name == "BoardingMarker" then
					for _, lbl in desc:GetDescendants() do
						if lbl:IsA("TextLabel") then
							carLabels[lbl.Text] = (carLabels[lbl.Text] or 0) + 1
						end
					end
				elseif desc.Name == "GateStatusSign" then
					for _, lbl in desc:GetDescendants() do
						if lbl:IsA("TextLabel") then
							if lbl.Text == "↑ ENTRY · IC" then
								sawEntry = true
							elseif lbl.Text == "↓ EXIT · IC" then
								sawExit = true
							end
						end
					end
				end
			end
		end
		if expectedEndFences[kind] then
			check(kind .. " includes collidable PlatformEndFence barriers", fenceCount == expectedEndFences[kind])
		end
		check(kind .. " tags all station lamps with CityStreetLight", lampCount > 0 and taggedLamps == lampCount)
		if kind == "Terminal" then
			check(
				"Terminal BoardingMarkers label CAR 1..CAR 4 distinctly",
				carLabels["CAR 1\nBOARD"] == 2
					and carLabels["CAR 2\nBOARD"] == 2
					and carLabels["CAR 3\nBOARD"] == 2
					and carLabels["CAR 4\nBOARD"] == 2
			)
		end
		if kind ~= "Depot" then
			check(kind .. " ticket gates show directional ENTRY/EXIT IC signs", sawEntry and sawExit)
		end
		model:Destroy()
	end
end

print(string.format("RailStationFeatures: %d checks passed", checks))
