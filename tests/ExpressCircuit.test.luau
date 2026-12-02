local circuit = require("../src/shared/ExpressCircuit")
local function near(a, b, epsilon)
	assert(math.abs(a - b) < epsilon, "Track continuity error")
end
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
print("PASS express loop joins, tangent, bank bounds and distance sampling")
