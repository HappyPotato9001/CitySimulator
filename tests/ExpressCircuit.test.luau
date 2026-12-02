local circuit = require("../src/shared/ExpressCircuit")
local releaseConfig = require("../src/shared/ReleaseConfig")
local function near(a, b, epsilon)
	assert(math.abs(a - b) < epsilon, "Track continuity error")
end
assert(releaseConfig.ENABLE_EXPRESS_PREVIEW == false, "Express preview flag must default false")
assert(circuit.partBudgets.drivingCar <= circuit.partBudgets.maxDrivingCar, "DrivingCar exceeds High Part budget")
assert(circuit.partBudgets.coach <= circuit.partBudgets.maxCoach, "Coach exceeds High Part budget")
assert(circuit.carSpacing > 18, "Car spacing must exceed car shell length")
for _, join in
	{
		0,
		circuit.straight,
		circuit.straight + math.pi * circuit.radius,
		2 * circuit.straight + math.pi * circuit.radius,
		circuit.length,
	}
do
	local a = { circuit.sample(join - 0.0001) }
	local b = { circuit.sample(join + 0.0001) }
	for k = 1, 5 do
		near(a[k], b[k], 0.001)
	end
end
for d = -50, 550 do
	local x, z, dx, dz, bank = circuit.sample(d)
	local nx, nz = circuit.sample(d + 0.01)
	near((nx - x) / 0.01, dx, 0.001)
	near((nz - z) / 0.01, dz, 0.001)
	near(dx * dx + dz * dz, 1, 0.00001)
	assert(bank >= 0 and bank <= math.rad(5), "Bank out of bounds")
end
for _, d in { 0, circuit.straight, circuit.straight + 20, circuit.length - 5 } do
	local mid = d - 0.5 * circuit.carSpacing
	local _, _, dx, dz = circuit.sample(mid)
	near(dx * dx + dz * dz, 1, 0.00001)
	assert(d - circuit.carSpacing < mid and mid < d, "Gangway midpoint not between car centers")
end
print("PASS express loop joins, tangent, bank bounds, part budgets, and gangway spacing")
