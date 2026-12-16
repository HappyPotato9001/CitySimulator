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
			end
			if desc:IsA("Seat") then
				seatCount += 1
			end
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
	else
		check(kind .. " track continuity spans full 224 studs (-112..+112)", minRailZ <= -111.5 and maxRailZ >= 111.5)
	end

	if kind ~= "Depot" then
		check(
			kind .. " includes home doors, clock/arrival screens, ticket gates, tactile strip, nameboards & seats",
			homeDoorCount >= 8
				and boardCount >= 2
				and gatePromptCount >= 2
				and tactileCount >= 1
				and signboardCount >= 2
				and seatCount >= 2
		)

		-- Animate home doors open & closed and verify physical displacement + collision switch.
		local sampleDoor = upgrade:FindFirstChild("HomeDoorL", true) :: any
		assert(sampleDoor ~= nil, kind .. " missing sample HomeDoorL")
		local closedCf = sampleDoor:GetAttribute("ClosedCFrame")
		StationKit.setHomeDoorsProgress(model, 1)
		local openPos = sampleDoor.CFrame.Position
		local openCollide = sampleDoor.CanCollide
		StationKit.setHomeDoorsProgress(model, 0)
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

print(string.format("RailStationFeatures: %d checks passed", checks))
