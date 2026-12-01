--!strict
-- Permanent seed buckets. Never index these using the length of a palette.
local FacadeStyle = {}
local zoneOffset: { [string]: number } = { Residential = 0, Commercial = 2, Industrial = 4 }
table.freeze(zoneOffset)

function FacadeStyle.select(seed: number, zone: string, level: number): number
	return (math.floor(seed) + (zoneOffset[zone] or 0) + level - 1) % 6 + 1
end

return table.freeze(FacadeStyle)
