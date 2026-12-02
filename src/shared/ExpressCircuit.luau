--!strict
-- Arc-length parameterization of the dedicated express test circuit.
local Circuit = {
	radius = 40,
	straight = 128,
	speed = 64,
	carSpacing = 19.8,
	partBudgets = {
		drivingCar = 39,
		coach = 35,
		gangway = 2,
		maxDrivingCar = 64,
		maxCoach = 52,
	},
}
local arc = math.pi * Circuit.radius
Circuit.length = 2 * (Circuit.straight + arc)

function Circuit.sample(distance: number): (number, number, number, number, number)
	local d = distance % Circuit.length
	local half = Circuit.straight / 2
	local r = Circuit.radius
	if d < Circuit.straight then
		return -half + d, -r, 1, 0, 0
	end
	d -= Circuit.straight
	local sign = 1
	if d >= arc then
		d -= arc
		if d < Circuit.straight then
			return half - d, r, -1, 0, 0
		end
		d -= Circuit.straight
		sign = -1
	end
	local angle = d / r
	local bank = math.rad(5) * math.min(1, d / 8, (arc - d) / 8)
	return sign * (half + r * math.sin(angle)),
		-sign * r * math.cos(angle),
		sign * math.cos(angle),
		sign * math.sin(angle),
		bank
end

return Circuit
