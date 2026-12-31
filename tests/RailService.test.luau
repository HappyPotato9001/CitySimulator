-- Load the actual placement, line and undo services with a small in-memory city.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local cash, locked, blockedX, driven = 1000000, true, nil, false
local calls = 0
local function model()
	local attrs = {}
	return {
		Destroy = function() end,
		PivotTo = function() end,
		SetAttribute = function(_, key, value)
			attrs[key] = value
		end,
		GetAttribute = function(_, key)
			return attrs[key]
		end,
	}
end
local shared = {
	Config = { MAP_CELLS = 128, GRID_SIZE = 16, FOLDER_CITY = "City" },
	GridUtil = { gridToWorld = rb.Vector3.new },
	Types = {},
	ReleaseConfig = { ENABLE_TRAINS = true },
	SaveConfig = { MAX_RAIL_SEGMENTS = 500, MAX_RAIL_LINES = 16, MAX_RAIL_STATIONS = 64 },
	RailGraphRules = require("../src/shared/RailGraphRules"),
	RailPlacementRules = require("../src/shared/RailPlacementRules"),
	RailModelRules = require("../src/shared/RailModelRules"),
	RailSimulationRules = require("../src/shared/RailSimulationRules"),
	RailSaveRules = require("../src/shared/RailSaveRules"),
	RailModelKit = { buildTrackSegment = model, buildSmallHalt = model, buildLevelCrossing = model },
}
-- Exercise the transaction paths even while pilot construction is free.
shared.RailPlacementRules.COSTS.Straight = 100
shared.RailPlacementRules.COSTS.CurveRight = 120
shared.RailPlacementRules.COSTS.LevelCrossing = 150
local function credit(amount)
	cash += amount
end
local services = {
	BuildingService = {
		getBuildingAt = function(x)
			return if x == blockedX then true else nil
		end,
	},
	UtilityService = { getFacilityAt = function() end },
	ZoningService = { getZone = function() end },
	GridService = {
		get = function()
			return {}
		end,
	},
	RoadService = {
		hasRoad = function(x, z)
			if x == 22 and z == 20 then
				return true
			end
			-- Crossroad intersection centered at (30, 40)
			if (x == 30 and (z == 39 or z == 40 or z == 41)) or (z == 40 and (x == 29 or x == 31)) then
				return true
			end
			return false
		end,
	},
	EconomicPolicyService = {
		checkConstruction = function(kind, elevation)
			return if locked and (kind == "Terminal" or kind == "Depot" or (elevation or 0) > 0) then "Locked" else nil
		end,
	},
	EconomyService = {
		getMoney = function()
			return cash
		end,
		canAfford = function(cost)
			return cash >= cost
		end,
		trySpend = function(cost)
			if cash < cost then
				return false
			end
			cash -= cost
			return true
		end,
		addMoney = credit,
		refund = credit,
	},
	RailStationKit = { enhanceStation = function() end },
	RailSimulationService = {
		clearAll = function() end,
		syncNetwork = function() end,
		isLineDriven = function()
			return driven
		end,
		despawnLineTrains = function(_, keepStats)
			assert(keepStats)
			calls += 1
		end,
		getStationWaiting = function()
			return 5
		end,
		getActiveCount = function()
			return 1
		end,
		getLineTrainCount = function()
			return 1
		end,
		getLineStats = function()
			return { ridership = 12, revenue = 48, onboard = 4, statusSummary = "Running" }
		end,
		getMaxTrains = function()
			return 6
		end,
	},
}
local workspace = rb.Instance.new("Folder")
local env = table.clone(rb)
env.game = {
	GetService = function(_, name)
		return if name == "Workspace" then workspace else { Shared = shared }
	end,
}
env.script = { Parent = services }
env.require = assert
local function loadService(name)
	local src = fs.readFile("src/server/Services/" .. name .. ".luau")
	services[name] = luau.load(src, { debugName = name, environment = env, injectGlobals = true })()
	return services[name]
end
local history = loadService("ConstructionHistoryService")
local rail = loadService("RailService")
assert(not rail.placeStation(50, 60, 90, "Terminal").ok)
assert(not rail.placeStation(50, 60, 90, "Depot").ok)
assert(not rail.placeSegment(30, 30, 90, "Straight", nil, 1).ok)
assert(not rail.placeSegmentChain(20, 20, 25, 20, 90, nil, 1).ok)
assert(cash == 1000000 and not history.canUndo())
locked = false
assert(rail.placeSegmentChain(20, 20, 25, 20, 90).ok)
local spent = cash
assert(spent < 1000000 and history.undo({}).ok)
assert(cash == 1000000 and not rail.exportState())
blockedX = 25
assert(not history.redo({}).ok and cash == 1000000 and not rail.exportState())
blockedX = nil
assert(history.redo({}).ok and cash == spent)
assert(rail.demolishAt(22, 20).ok and cash > spent)
local afterRefund = cash
assert(not history.undo({}).ok and cash == afterRefund)

-- Old routes survive reload, and editing ordered stops retains the line ID.
local stations, segments, stops = {}, {}, {}
for _, x in { 10, 30, 50 } do
	table.insert(stations, { anchorX = x, anchorZ = 60, heading = 90, kind = "SmallHalt" })
	table.insert(stops, { x = x, z = 60 })
end
for _, start in { 24, 44 } do
	for x = start, start + 5 do
		table.insert(segments, { x = x, z = 60, heading = 90, shape = "Straight" })
	end
end
rail.restoreState({ stations = stations, segments = segments, lines = {} })
assert(rail.createLineFromAnchors(stops, 2, 3, 5, "Subway").ok)
local edited = { stops[3], stops[1] }
driven = true
assert(not rail.updateLineConfig("Line 1", 2, 3, 5, "Subway", "LOCAL", edited).ok)
driven = false
assert(not rail.updateLineConfig("Line 1", 2, 3, 5, "Subway", "BAD").ok)
assert(not rail.updateLineConfig("Line 1", 2, 3, 5, "Subway", "LOCAL", { stops[1], { x = 99, z = 66 } }).ok)
assert(calls == 0 and #rail.exportState().lines[1].stopAnchors == 3)
assert(rail.updateLineConfig("Line 1", 2, 3, 5, "Subway", "EXPRESS", edited).ok)
assert(rail.updateLineConfig("Line 1", 2, 3, 0, "Subway").ok)
local line = rail.exportState().lines[1]
assert(calls == 1 and line.id == "Line 1" and #line.stopAnchors == 2 and line.stopAnchors[1].x == 50)
assert(line.ticketPrice == 0 and line.servicePattern == "EXPRESS")

-- Realism checks: elevated cost scaling, curve grade rejection, intersection crossing rejection,
-- duplicate stop rejection, NaN guard, dwell/headway update, Freight label, and getOverview metadata.
local beforeElev = cash
local e1 = rail.placeSegment(60, 10, 90, "Straight", nil, 1)
assert(e1.ok and e1.cost == 150 and cash == beforeElev - 150)
local e2 = rail.placeSegment(61, 10, 90, "Straight", nil, 2)
assert(e2.ok and e2.cost == 200 and cash == beforeElev - 350)

-- Reject elevation transition on a curved segment
assert(rail.placeSegment(70, 20, 90, "Straight", nil, 0).ok)
local badCurve = rail.placeSegment(71, 20, 90, "CurveRight", nil, 1)
assert(not badCurve.ok and string.find(badCurve.message or "", "Curves must stay level") ~= nil)

-- Reject level crossing on a road intersection at (30, 40)
local badCross = rail.placeSegment(30, 40, 90, "Straight", nil, 0)
assert(not badCross.ok and string.find(badCross.message or "", "intersection") ~= nil)

-- Reject adjacent duplicate stops and accept optional servicePattern on createLineFromAnchors
assert(not rail.createLineFromAnchors({ stops[1], stops[1] }, 1, 2, 4, "Subway").ok)
assert(rail.createLineFromAnchors({ stops[1], stops[3] }, 1, 2, 4, "E235_Yamanote", "EXPRESS").ok)
local line2 = rail.exportState().lines[2]
assert(line2.servicePattern == "EXPRESS")

-- Reject NaN in updateLineConfig, update dwell/headway, format Freight fareText
assert(not rail.updateLineConfig("Line 2", 0 / 0, 2, 4, "Freight").ok)
local frtUpd = rail.updateLineConfig("Line 2", 1, 2, 0, "Freight", nil, nil, 14, 90)
assert(frtUpd.ok and string.find(frtUpd.message or "", "Freight") ~= nil)
local updatedLine2 = rail.exportState().lines[2]
assert(updatedLine2.dwellSeconds == 14 and updatedLine2.headwaySeconds == 90)

-- Verify custom station name & overview metadata (servedByLines, isFreight, bidirectional arrow)
local stateWithName = rail.exportState()
stateWithName.stations[1].name = "West Central"
rail.restoreState(stateWithName)
local ov = rail.getOverview()
assert(ov.ok and #ov.stations == 3 and #ov.lines == 2)
assert(ov.stations[1].label == "West Central" and #ov.stations[1].servedByLines == 2)
assert(ov.lines[2].isFreight == true and not ov.lines[1].isFreight)
assert(string.find(ov.lines[2].stopSummary, " ↔ ", 1, true) ~= nil)

print("RailService: locks, crossing redo, stale undo and live line updates passed")
