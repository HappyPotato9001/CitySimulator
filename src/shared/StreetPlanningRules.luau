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

return table.freeze(StreetPlanningRules)
