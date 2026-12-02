local clearance = require("../src/server/Services/ScaleProbeClearance")
for _, case in
	{
		{ 0.38, 0.80, 0.05, 0.04, true },
		{ 0.48, 0.84, 0, 0, true },
		{ 0.50, 0.80, -0.01, 0.04, false },
		{ 0.38, 0.94, 0.05, -0.10, false },
	}
do
	local side, top, fits = clearance(case[1], case[2])
	assert(
		math.abs(side - case[3]) < 1e-9 and math.abs(top - case[4]) < 1e-9 and fits == case[5],
		"Incorrect doorway clearance"
	)
end
print("PASS four doorway clearance cases")
