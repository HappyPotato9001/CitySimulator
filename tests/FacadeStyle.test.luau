local FacadeStyle = require("../src/shared/FacadeStyle")
local offsets = { Residential = 0, Commercial = 2, Industrial = 4 }
local count = 0
for zone, offset in offsets do
	for level = 1, 5 do
		for seed = 0, 5 do
			local expected = (seed + offset + level - 1) % 6 + 1
			assert(FacadeStyle.select(seed, zone, level) == expected)
			assert(FacadeStyle.select(seed + 60000, zone, level) == expected)
			count += 1
		end
	end
end
print(string.format("%d fixed facade mappings passed", count))
