-- Pure unit tests for RailGraphRules: BFS pathfinding, polyline arc-length
-- sampling, and bogie-chord articulation through curves.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Graph = luau.load(fs.readFile("src/shared/RailGraphRules.luau"), { debugName = "RailGraphRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

local function near(a: number, b: number, eps: number): boolean
	return math.abs(a - b) <= eps
end

-- Connected straight + 90-degree curve chain
local segments = {
	{ x = 10, z = 10, heading = 0, shape = "Straight" },
	{ x = 10, z = 9, heading = 0, shape = "CurveRight" },
	{ x = 11, z = 8, heading = 90, shape = "Straight" },
	{ x = 12, z = 8, heading = 90, shape = "Straight" },
}
local path = Graph.findSegmentPath(segments, 10, 10, 12, 8)
check("finds shortest connected path across straight + curve", path ~= nil and #path == 4)
check("returns nil on disconnected track", Graph.findSegmentPath(segments, 10, 10, 80, 80) == nil)
check("returns nil on empty track list", Graph.findSegmentPath({}, 10, 10, 12, 8) == nil)

-- Polyline arc-length & sampling across a 90-degree bend
local poly = Graph.buildPolyline({
	{ x = 0, z = 0 },
	{ x = 0, z = 0 }, -- duplicate point should deduplicate
	{ x = 0, z = -100 },
	{ x = 100, z = -100 },
})
check("polyline deduplicates and computes total length 200", #poly.points == 3 and near(poly.length, 200, 1e-4))

local sx, sz, sdx, sdz = Graph.samplePolyline(poly, 0)
check(
	"start sample matches origin and unit -Z tangent",
	near(sx, 0, 1e-4) and near(sz, 0, 1e-4) and near(sdx, 0, 1e-4) and near(sdz, -1, 1e-4)
)

local mx, mz, mdx, mdz = Graph.samplePolyline(poly, 150)
check(
	"second leg sample sits at (50, -100) facing +X",
	near(mx, 50, 1e-4) and near(mz, -100, 1e-4) and near(mdx, 1, 1e-4) and near(mdz, 0, 1e-4)
)

-- Bogie chord articulation through the 90-degree corner at distance 100
local bx, bz, bdx, bdz = Graph.sampleBogieChord(poly, 100, 6)
local mag = math.sqrt(bdx * bdx + bdz * bdz)
check("bogie chord stays finite and unit-length across curve", near(mag, 1, 1e-4) and bx > 0 and bz < -90)

print(string.format("RailGraphRules: %d checks passed", checks))
