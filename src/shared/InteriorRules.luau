--!strict
local InteriorRules = {}

function InteriorRules.firstFreeSlot(taken: { [number]: boolean }, limit: number): number?
	for slot = 1, limit do
		if not taken[slot] then
			return slot
		end
	end
	return nil
end

InteriorRules.BURST = 3
InteriorRules.REFILL_PER_SECOND = 2

function InteriorRules.consume(bucket: { tokens: number, updatedAt: number }, now: number): boolean
	bucket.tokens =
		math.min(InteriorRules.BURST, bucket.tokens + (now - bucket.updatedAt) * InteriorRules.REFILL_PER_SECOND)
	bucket.updatedAt = now
	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

function InteriorRules.limits(low: boolean): (number, number)
	return if low then 1 else 3, if low then 4 else 8
end

function InteriorRules.canAdmit(low: boolean, rooms: number, occupants: number, hasRoom: boolean): boolean
	local roomLimit, occupantLimit = InteriorRules.limits(low)
	return occupants < occupantLimit and (hasRoom or rooms < roomLimit)
end

function InteriorRules.validId(id: any): boolean
	return typeof(id) == "string" and #id > 0 and #id <= 128
end

function InteriorRules.canReach(distance: number, frontage: number, limit: number): boolean
	return distance >= 0 and distance <= limit and frontage >= -0.75 and frontage < math.huge
end

function InteriorRules.variant(seed: number): number
	return math.floor(math.abs(seed)) % 5 + 1
end

InteriorRules.FLOOR_TOP = 0.5
InteriorRules.EXIT_MAT_WIDTH = 3.8
InteriorRules.EXIT_MAT_DEPTH = 1.3

function InteriorRules.exitMatCenter(depth: number): number
	return -depth / 2 + 1.02
end

function InteriorRules.onExitMat(x: number, y: number, z: number, depth: number): boolean
	return math.abs(x) <= InteriorRules.EXIT_MAT_WIDTH / 2
		and y >= 0
		and y <= 5.5
		and math.abs(z - InteriorRules.exitMatCenter(depth)) <= InteriorRules.EXIT_MAT_DEPTH / 2
end

function InteriorRules.spawnOffset(slot: number, depth: number): (number, number)
	if slot <= 2 then
		return if slot == 1 then -2.9 else 2.9, -depth / 2 + 1.65
	end
	local row = math.floor((slot - 3) / 3) + 1
	return ((slot - 3) % 3 - 1) * 2.9, -depth / 2 + 1.65 + row * 2.9
end

return InteriorRules
