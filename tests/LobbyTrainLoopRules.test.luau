local Rules = require("../src/shared/LobbyTrainLoopRules")

local len = Rules.loopLength()
assert(len > 500, "Expected 360 loop length > 500 studs, got " .. tostring(len))

-- Closed continuity at loop wraparound
local p0 = Rules.samplePose(0)
local pEnd = Rules.samplePose(len)
local pNeg = Rules.samplePose(-len)
assert(math.abs(p0.x - pEnd.x) < 1e-4 and math.abs(p0.z - pEnd.z) < 1e-4, "Loop must close seamlessly")
assert(math.abs(p0.x - pNeg.x) < 1e-4 and math.abs(p0.z - pNeg.z) < 1e-4, "Negative wrap closes cleanly")

-- NaN safety
local pNan = Rules.samplePose(0 / 0)
assert(math.abs(pNan.x - p0.x) < 1e-4, "NaN falls back cleanly to d=0")

-- Samples all 4 cardinal sides (North, East, South, West) with unit tangents
local seenNorth, seenEast, seenSouth, seenWest = false, false, false, false
for i = 0, 120 do
	local d = (i / 120) * len
	local pose = Rules.samplePose(d)
	local mag = math.sqrt(pose.headingX * pose.headingX + pose.headingZ * pose.headingZ)
	assert(math.abs(mag - 1) < 1e-4, "Pose heading must have unit length")
	if math.abs(pose.z - Rules.NORTH_Z) < 0.1 then
		seenNorth = true
		assert(pose.headingX > 0.99, "North straight travels +X")
	elseif math.abs(pose.x - Rules.EAST_X) < 0.1 then
		seenEast = true
		assert(pose.headingZ > 0.99, "East straight travels +Z")
	elseif math.abs(pose.z - Rules.SOUTH_Z) < 0.1 then
		seenSouth = true
		assert(pose.headingX < -0.99, "South straight travels -X")
	elseif math.abs(pose.x - Rules.WEST_X) < 0.1 then
		seenWest = true
		assert(pose.headingZ < -0.99, "West straight travels -Z")
	end
end
assert(seenNorth and seenEast and seenSouth and seenWest, "Loop visits North, East, South, and West viaducts")

-- Station dwell pause and departure
local d1, s1, dwell1, stopped1 = Rules.stepLoop(Rules.STATION_DISTANCE, 0, Rules.STATION_DWELL, 1.0)
assert(stopped1 and s1 == 0 and math.abs(dwell1 - (Rules.STATION_DWELL - 1.0)) < 1e-4 and d1 == Rules.STATION_DISTANCE)
local d2, s2, dwell2, stopped2 = Rules.stepLoop(Rules.STATION_DISTANCE, 0, 0, 0.5)
assert(not stopped2 and dwell2 == 0 and s2 > 0 and d2 > Rules.STATION_DISTANCE, "Departing station accelerates forward")

print("LobbyTrainLoopRules: loop closure, 4 cardinal viaducts, unit tangents, station dwell, and NaN checks passed")
