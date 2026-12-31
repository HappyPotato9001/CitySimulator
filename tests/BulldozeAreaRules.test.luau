local Rules = require("../src/shared/BulldozeAreaRules")

-- 1. Single tile plan
local single = Rules.planArea(4, 9, 4, 9)
assert(single.valid == true and single.area == 1, "Single tile plan should be valid")
assert(single.minX == 4 and single.maxX == 4 and single.minZ == 9 and single.maxZ == 9, "Single bounds")
assert(Rules.formatSummary(single) == "Demolish · 1 tile", "Single summary: " .. Rules.formatSummary(single))

-- 2. Reversed drag rectangle
local area = Rules.planArea(10, 8, 5, 4)
assert(area.valid == true, "6x5 area (30 tiles) within 36 cap")
assert(area.minX == 5 and area.maxX == 10 and area.minZ == 4 and area.maxZ == 8, "Ordered bounds")
assert(area.width == 6 and area.depth == 5 and area.area == 30, "Dimensions and area")
assert(Rules.formatSummary(area) == "Demolish · 6x5 · 30 tiles", "Multi-tile summary: " .. Rules.formatSummary(area))

-- 3. Area cap rejection
local tooBig = Rules.planArea(0, 0, 6, 5) -- 7x6 = 42 > 36
assert(tooBig.valid == false and tooBig.area == 42, "7x6 should exceed default 36 cap")
assert(type(tooBig.reason) == "string" and string.find(tooBig.reason, "42/36", 1, true) ~= nil, "Reason shows cap")
assert(string.find(Rules.formatSummary(tooBig), "42/36", 1, true) ~= nil, "Invalid summary returns reason")

-- 4. Custom cap + non-finite inputs
local customOk = Rules.planArea(0, 0, 3, 3, 16)
assert(customOk.valid == true and customOk.area == 16, "Custom cap boundary")
local nanPlan = Rules.planArea(0 / 0, 1, 2, 3)
assert(nanPlan.valid == false and nanPlan.reason == "Invalid demolish coordinates", "NaN input rejected")

print("BulldozeAreaRules: single tile, area ordering, cap enforcement, and invalid coordinate checks passed")
