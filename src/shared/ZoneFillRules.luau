--!strict
--[[
	Pure 1-Click Zone Block Fill rules.
	Runs a bounded flood-fill inside road-enclosed city blocks with zero
	Roblox APIs so Lune tests validate directly.
]]

local ZoneFillRules = {}

export type FillResult = {
	found: boolean,
	minX: number,
	minZ: number,
	maxX: number,
	maxZ: number,
	cellCount: number,
	enclosed: boolean,
	reason: string?,
	cells: { { x: number, z: number } }?,
}

local function keyOf(x: number, z: number): string
	return tostring(x) .. "," .. tostring(z)
end

function ZoneFillRules.findEnclosedBlock(
	seedX: number,
	seedZ: number,
	isBlocked: (number, number) -> boolean,
	maxRadius: number?,
	maxArea: number?,
	maxBboxArea: number?
): FillResult
	local sx = math.floor(seedX)
	local sz = math.floor(seedZ)
	local radius = math.max(1, math.floor(maxRadius or 10))
	local areaCap = math.max(1, math.floor(maxArea or 64))

	if isBlocked(sx, sz) then
		return {
			found = false,
			minX = sx,
			minZ = sz,
			maxX = sx,
			maxZ = sz,
			cellCount = 0,
			enclosed = false,
			reason = "Tile is not empty",
		}
	end

	local queue: { { x: number, z: number } } = { { x = sx, z = sz } }
	local visited: { [string]: boolean } = { [keyOf(sx, sz)] = true }
	local head = 1
	local minX, maxX, minZ, maxZ = sx, sx, sz, sz
	local cellCount = 0

	while head <= #queue do
		local cur = queue[head]
		head += 1
		cellCount += 1

		if cellCount > areaCap then
			return {
				found = false,
				minX = sx,
				minZ = sz,
				maxX = sx,
				maxZ = sz,
				cellCount = 0,
				enclosed = false,
				reason = "Block exceeds max fill area",
			}
		end

		if cur.x < minX then
			minX = cur.x
		end
		if cur.x > maxX then
			maxX = cur.x
		end
		if cur.z < minZ then
			minZ = cur.z
		end
		if cur.z > maxZ then
			maxZ = cur.z
		end

		local neighbors = {
			{ x = cur.x + 1, z = cur.z },
			{ x = cur.x - 1, z = cur.z },
			{ x = cur.x, z = cur.z + 1 },
			{ x = cur.x, z = cur.z - 1 },
		}

		for _, n in neighbors do
			if math.abs(n.x - sx) > radius or math.abs(n.z - sz) > radius then
				if not isBlocked(n.x, n.z) then
					return {
						found = false,
						minX = sx,
						minZ = sz,
						maxX = sx,
						maxZ = sz,
						cellCount = 0,
						enclosed = false,
						reason = "Area not enclosed by roads",
					}
				end
				continue
			end

			local k = keyOf(n.x, n.z)
			if not visited[k] and not isBlocked(n.x, n.z) then
				visited[k] = true
				table.insert(queue, n)
			end
		end
	end

	local bboxArea = (maxX - minX + 1) * (maxZ - minZ + 1)
	if maxBboxArea ~= nil and bboxArea > math.max(1, math.floor(maxBboxArea)) then
		return {
			found = false,
			minX = minX,
			minZ = minZ,
			maxX = maxX,
			maxZ = maxZ,
			cellCount = cellCount,
			enclosed = false,
			reason = "Block too large",
		}
	end

	local cells: { { x: number, z: number } } = {}
	for i, c in queue do
		cells[i] = { x = c.x, z = c.z }
	end

	return {
		found = true,
		minX = minX,
		minZ = minZ,
		maxX = maxX,
		maxZ = maxZ,
		cellCount = cellCount,
		enclosed = true,
		reason = nil,
		cells = cells,
	}
end

return table.freeze(ZoneFillRules)
