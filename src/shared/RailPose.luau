--!strict
local RailGraphRules = require(script.Parent.RailGraphRules)
local RailPose = {}

function RailPose.carCFrame(poly: RailGraphRules.Polyline, dist: number, halfWheelbase: number): CFrame
	local clamped = math.clamp(dist, 0, poly.length)
	local cx, cz, dx, dz = RailGraphRules.sampleBogieChord(poly, clamped, halfWheelbase)
	local elevY, gradeSlope = RailGraphRules.sampleGrade(poly, clamped)
	local p = Vector3.new(cx, 5.65 + elevY, cz)
	local base = CFrame.lookAt(p, p + Vector3.new(dx, 0, dz), Vector3.yAxis)
	local pitch = math.asin(math.clamp(gradeSlope, -0.5, 0.5))
	return base * CFrame.Angles(pitch, 0, 0)
end

return RailPose
