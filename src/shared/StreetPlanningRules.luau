--!strict
local StreetPlanningRules = {}
StreetPlanningRules.LOT_PRICE = 450
StreetPlanningRules.LOT_SPACES = 2
StreetPlanningRules.CURB_SPACES = 1

function StreetPlanningRules.snap(
	x: number,
	z: number,
	degreeAt: (number, number) -> number?
): (number, number, string?)
	local current = degreeAt(x, z)
	if current ~= nil then
		return x, z, if current > 2 then "Intersection" elseif current < 2 then "Road end" else "Road"
	end
	for _, delta in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
		local nx, nz = x + delta[1], z + delta[2]
		local degree = degreeAt(nx, nz)
		if degree ~= nil and (degree < 2 or degree > 2) then
			return nx, nz, if degree > 2 then "Intersection" else "Road end"
		end
	end
	return x, z, nil
end

function StreetPlanningRules.approach(x: number, z: number, fromX: number, fromZ: number): string
	if fromX < x then
		return "West"
	end
	if fromX > x then
		return "East"
	end
	return if fromZ < z then "North" else "South"
end

type Cell = { x: number, z: number }

function StreetPlanningRules.endpoint(
	sx: number,
	sz: number,
	x: number,
	z: number,
	angle: number,
	grid: boolean
): (number, number)
	local dx, dz = x - sx, z - sz
	if grid then
		dx, dz = math.round(dx / 4) * 4, math.round(dz / 4) * 4
	end
	if angle == 90 or angle == 45 then
		local ax, az = math.abs(dx), math.abs(dz)
		if angle == 45 and math.min(ax, az) > math.max(ax, az) * math.tan(math.pi / 8) then
			local length = math.round((ax + az) / 2)
			if grid then
				length = math.round(length / 4) * 4
			end
			dx, dz = math.sign(dx) * length, math.sign(dz) * length
		elseif ax >= az then
			dz = 0
		else
			dx = 0
		end
	end
	return sx + dx, sz + dz
end

-- Travel one cardinal edge per step to keep diagonal roads graph-connected.
function StreetPlanningRules.path(sx: number, sz: number, x: number, z: number): { Cell }
	local dx, dz = x - sx, z - sz
	local steps = math.abs(dx) + math.abs(dz)
	local cells = { { x = sx, z = sz } }
	for i = 1, steps do
		local run = math.round(i * math.abs(dx) / steps)
		table.insert(cells, { x = sx + math.sign(dx) * run, z = sz + math.sign(dz) * (i - run) })
	end
	return cells
end

function StreetPlanningRules.measure(sx: number, sz: number, x: number, z: number, metresPerCell: number): string
	local dx, dz = x - sx, z - sz
	local distance = math.sqrt(dx * dx + dz * dz)
	local angle = if distance == 0 then 0 else math.deg(math.atan2(dz, dx)) % 360
	return string.format(
		"%.1f m  ·  %.1f cells  ·  %d°",
		distance * metresPerCell,
		distance,
		math.round(angle) % 360
	)
end

--- Validates a unit cardinal one-way direction vector (dx, dz).
function StreetPlanningRules.isOneWayValid(dx: number, dz: number): boolean
	if typeof(dx) ~= "number" or typeof(dz) ~= "number" or dx ~= dx or dz ~= dz or dx % 1 ~= 0 or dz % 1 ~= 0 then
		return false
	end
	return math.abs(dx) + math.abs(dz) == 1
end

return table.freeze(StreetPlanningRules)
