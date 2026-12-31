local ZoneFillRules = require("../src/shared/ZoneFillRules")

local function makeRoadLoop(minX: number, minZ: number, maxX: number, maxZ: number): (number, number) -> boolean
	return function(x: number, z: number): boolean
		return x <= minX or x >= maxX or z <= minZ or z >= maxZ
	end
end

-- 1. Road-enclosed 4x3 block (roads at x=0/5, z=0/4 -> interior x in [1..4], z in [1..3])
local enclosed = ZoneFillRules.findEnclosedBlock(2, 2, makeRoadLoop(0, 0, 5, 4), 10, 64)
assert(enclosed.found == true, "Enclosed block should be found")
assert(enclosed.enclosed == true, "Enclosed flag should be true")
assert(enclosed.minX == 1 and enclosed.maxX == 4, "Expected X bounds 1..4")
assert(enclosed.minZ == 1 and enclosed.maxZ == 3, "Expected Z bounds 1..3")
assert(enclosed.cellCount == 12, "Expected 12 interior lots, got " .. tostring(enclosed.cellCount))
assert(enclosed.reason == nil, "No failure reason expected")

-- 2. Blocked seed tile (e.g. clicking directly on a road or occupied tile)
local blockedSeed = ZoneFillRules.findEnclosedBlock(0, 2, makeRoadLoop(0, 0, 5, 4), 10, 64)
assert(blockedSeed.found == false and blockedSeed.enclosed == false, "Blocked seed rejected")
assert(blockedSeed.reason == "Tile is not empty", "Unexpected blocked seed reason: " .. tostring(blockedSeed.reason))

-- 3. Unenclosed open field rejects cleanly
local openField = ZoneFillRules.findEnclosedBlock(5, 5, function()
	return false
end, 6, 64)
assert(openField.found == false and openField.enclosed == false, "Open field should fail")
assert(openField.reason == "Area not enclosed by roads", "Unexpected open field reason: " .. tostring(openField.reason))

-- 4. Exceeding max area cap inside a huge enclosed loop rejects cleanly with accurate cap reason
local tooBig = ZoneFillRules.findEnclosedBlock(10, 10, makeRoadLoop(0, 0, 15, 15), 20, 64)
assert(tooBig.found == false and tooBig.enclosed == false, "Oversized block exceeding areaCap should fail")
assert(tooBig.reason == "Block exceeds max fill area", "Unexpected oversized reason: " .. tostring(tooBig.reason))

-- 5. Single-cell enclosed pocket
local tiny = ZoneFillRules.findEnclosedBlock(3, 3, makeRoadLoop(2, 2, 4, 4), 10, 64)
assert(tiny.found == true and tiny.minX == 3 and tiny.maxX == 3 and tiny.minZ == 3 and tiny.maxZ == 3, "1x1 pocket")
assert(tiny.cellCount == 1, "1x1 pocket has 1 cell")

-- 6. Irregular L-shaped enclosed block (cellCount <= 64, bboxArea > 64)
local function makeLBlock(x: number, z: number): boolean
	-- Outer box x in [1..9], z in [1..9] with upper-right cutout x in [4..9], z in [4..9] blocked
	if x < 1 or x > 9 or z < 1 or z > 9 then
		return true
	end
	if x >= 4 and z >= 4 then
		return true
	end
	return false
end
local lBlock = ZoneFillRules.findEnclosedBlock(2, 2, makeLBlock, 12, 64)
assert(lBlock.found == true and lBlock.enclosed == true, "Enclosed L-block with <= 64 cells should succeed")
assert(lBlock.cellCount == 45, "Expected 45 interior cells in L-block, got " .. tostring(lBlock.cellCount))
assert(lBlock.cells ~= nil and #lBlock.cells == lBlock.cellCount, "L-block should return exact flooded cells list")
for _, c in lBlock.cells do
	assert(not makeLBlock(c.x, c.z), "Returned cell must lie inside enclosed L-block")
end
local lBlockCapped = ZoneFillRules.findEnclosedBlock(2, 2, makeLBlock, 12, 64, 64)
assert(
	lBlockCapped.found == false and lBlockCapped.reason == "Block too large",
	"Optional maxBboxArea enforces bbox cap"
)

print("ZoneFillRules: enclosed block BFS, L-shaped blocks, blocked seed, open field, and area cap checks passed")
