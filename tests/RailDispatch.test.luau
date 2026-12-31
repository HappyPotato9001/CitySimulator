-- Exercise the actual server timestep without Roblox objects. Expose private
-- state only in this in-memory test copy so no debug hooks ship to players.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local Rules = require("../src/shared/RailSimulationRules")
local Graph = require("../src/shared/RailGraphRules")

local a = { id = "A", blocker = "B", wait = 4, retreat = 150, driven = false }
local b = { id = "B", blocker = "A", wait = 4, retreat = 150, driven = false }
assert(Rules.yieldingTrain(a, b) == "B" and Rules.yieldingTrain(b, a) == "B", "stable pair priority")
b.retreat = 1
assert(Rules.yieldingTrain(a, b) == "A", "do not reverse into a buffer")
b.retreat = 150
b.driven = true
assert(Rules.yieldingTrain(a, b) == "A", "never force a driver's cab to reverse")
b.blocker = "C"
assert(Rules.yieldingTrain(a, b) == nil, "unrelated signal holds must not trigger reversals")

local source = fs.readFile("src/server/Services/RailSimulationService.luau")
local testSource = string.gsub(
	source,
	"return RailSimulationService%s*$",
	"return { sim = RailSimulationService, consists = consists, trains = trains, signals = blockSignallingHeads }"
)
local shared = { RailGraphRules = Graph, RailSimulationRules = Rules, ReleaseConfig = { ENABLE_TRAINS = true } }
local loadSim = luau.load(testSource, {
	debugName = "RailDispatch",
	injectGlobals = true,
	environment = {
		game = {
			GetService = function()
				return { Shared = shared }
			end,
		},
		script = { Parent = {} },
		require = function(module)
			return module
		end,
	},
})

local function runCorridor(cars, count, length, stations)
	local state = loadSim()
	local poly = Graph.buildPolyline({ { x = 0, z = 0 }, { x = length, z = 0 } })
	state.signals.track =
		{ blockCount = math.ceil(length / Rules.SIGNAL_BLOCK_LENGTH), folder = { Parent = {} }, heads = {} }
	local halfSpan = (cars - 1) * Rules.CAR_SPACING / 2
	local stops = {}
	for i = 1, stations do
		table.insert(stops, {
			key = tostring(i),
			name = tostring(i),
			kind = "ThroughStation",
			platformSide = 0,
			distance = 112 + (length - 224) * (i - 1) / (stations - 1) + halfSpan,
		})
	end
	for index = 1, count do
		local id = assert(state.sim.spawnShuttle("corridor", length, 5, "Subway", cars))
		local train = state.trains[id]
		train.distance = 112 + (length - 224) * (index - 1) / (count - 1) + halfSpan
		train.direction = if index == count then -1 else 1
		state.consists[id] = {
			id = id,
			poly = poly,
			routeSegmentKeys = { "track" },
			doorProgress = 1,
			cars = {},
			sourceLineId = "corridor",
			stationStops = stops,
			dwellingAtTerminus = false,
			heldSeconds = 0,
		}
	end
	local motion, maxHold, turns = {}, 0, 0
	for _ = 1, 2400 do
		state.sim.step(0.05, false)
		local previous = nil
		for index = 1, count do
			local id = "train_" .. index
			local rt = state.trains[id]
			motion[id] = (motion[id] or 0) + rt.speed * 0.05
			maxHold = math.max(maxHold, state.consists[id].heldSeconds)
			if rt.dwellStatus == "Yielding · reversing" then
				turns += 1
			end
			if previous then
				assert(rt.distance - previous > 2 * halfSpan + 27, "overlap or unphysical pass")
			end
			previous = rt.distance
		end
	end
	assert(maxHold < 35, "persistent signal hold " .. tostring(maxHold))
	for id, distance in motion do
		assert(distance > 120, id .. " failed to resume service: " .. distance)
	end
	assert(turns > 0 and turns < 40, "oscillating direction")
end

runCorridor(2, 2, 544, 2)
runCorridor(4, 2, 464, 2)
runCorridor(4, 2, 896, 3)
runCorridor(3, 3, 1312, 5)
runCorridor(4, 3, 960, 4)
print("RailDispatch: stable priority, separated trains, two-minute opposing corridor runs passed")
