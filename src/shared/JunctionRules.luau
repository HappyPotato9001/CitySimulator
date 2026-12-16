--!strict
local JunctionRules = {}

export type Restriction = "NoLeftTurns" | "NoRightTurns"

JunctionRules.LIMIT = 128

function JunctionRules.isRestriction(value: any): boolean
	return value == "NoLeftTurns" or value == "NoRightTurns"
end

function JunctionRules.allows(restriction: Restriction, inX: number, inZ: number, outX: number, outZ: number): boolean
	if inX == -outX and inZ == -outZ then
		return false
	end
	-- On the city grid, positive Z points south.
	local turn = inX * outZ - inZ * outX
	return if restriction == "NoLeftTurns" then turn >= 0 else turn <= 0
end

return table.freeze(JunctionRules)
