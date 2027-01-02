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

function RailPose.bankedCarCFrame(
	poly: RailGraphRules.Polyline,
	dist: number,
	halfWheelbase: number,
	bankRad: number
): CFrame
	local clampedBank = math.clamp(bankRad, -math.rad(6), math.rad(6))
	return RailPose.carCFrame(poly, dist, halfWheelbase) * CFrame.Angles(0, 0, clampedBank)
end

function RailPose.couplerMidpointCFrame(frontCf: CFrame, rearCf: CFrame): CFrame
	local mid = (frontCf.Position + rearCf.Position) * 0.5
	local dir = frontCf.Position - rearCf.Position
	if dir.Magnitude < 1e-4 then
		return frontCf
	end
	return CFrame.lookAt(mid, mid + dir.Unit, Vector3.yAxis)
end

function RailPose.couplerSpanStuds(frontCf: CFrame, rearCf: CFrame): number
	return (frontCf.Position - rearCf.Position).Magnitude
end

function RailPose.bogieCFrame(poly: RailGraphRules.Polyline, dist: number, wheelRadius: number): CFrame
	local base = RailPose.carCFrame(poly, dist, 2.5)
	return base * CFrame.new(0, wheelRadius - 4.7, 0)
end

function RailPose.cabEyeCFrame(leadCf: CFrame, noseOffset: number, eyeHeight: number): CFrame
	return leadCf * CFrame.new(0, eyeHeight, -noseOffset)
end

function RailPose.chaseCameraCFrame(leadCf: CFrame, followDist: number, heightOffset: number): CFrame
	return leadCf * CFrame.new(0, heightOffset, followDist)
end

function RailPose.platformEdgeOffset(platformSide: number, carHalfWidth: number): number
	local side = if platformSide < 0 then -1 else 1
	return side * (carHalfWidth + 0.25)
end

function RailPose.pantographContactY(elevY: number): number
	return 15.2 + elevY
end

function RailPose.headlightBeamCFrame(leadCf: CFrame, noseOffset: number): CFrame
	return leadCf * CFrame.new(0, -0.4, -noseOffset - 0.35)
end

function RailPose.tailLampCFrame(rearCf: CFrame, tailOffset: number): CFrame
	return rearCf * CFrame.new(0, -0.35, tailOffset + 0.35)
end

return RailPose
