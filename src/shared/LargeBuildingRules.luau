--!strict
-- Pure 2x2 office-tower footprint helpers shared by server validation and previews.

local LargeBuildingRules = {}

LargeBuildingRules.TEMPLATE_ID = "office_tower_2x2"
LargeBuildingRules.SIZE = 2
LargeBuildingRules.ROTATIONS = { 0, 90, 180, 270 }
LargeBuildingRules.EXTERIOR_PART_BUDGET = 24 -- Static model fits the Low tier; no per-player geometry duplication.

export type Cell = { x: number, z: number }
export type CellState = {
	zoneType: string?,
	hasRoad: boolean?,
	hasBuilding: boolean?,
	hasUtility: boolean?,
	hasBusStop: boolean?,
}

function LargeBuildingRules.isRotation(rotation: any): boolean
	return typeof(rotation) == "number"
		and rotation == rotation
		and rotation % 90 == 0
		and rotation >= 0
		and rotation < 360
end

function LargeBuildingRules.cells(anchorX: number, anchorZ: number): { Cell }
	local cells = {}
	for dx = 0, LargeBuildingRules.SIZE - 1 do
		for dz = 0, LargeBuildingRules.SIZE - 1 do
			table.insert(cells, { x = anchorX + dx, z = anchorZ + dz })
		end
	end
	return cells
end

function LargeBuildingRules.constructionCost(zoneCostPerCell: number): number
	return zoneCostPerCell * LargeBuildingRules.SIZE * LargeBuildingRules.SIZE
end

function LargeBuildingRules.demolitionRefund(constructionCost: number, refundPercent: number): number
	return math.floor(constructionCost * refundPercent)
end

-- Returns the two cells immediately outside the selected facade edge.
function LargeBuildingRules.frontageCells(anchorX: number, anchorZ: number, rotation: number): { Cell }
	local cells = {}
	local size = LargeBuildingRules.SIZE
	if rotation == 0 then
		for dx = 0, size - 1 do
			table.insert(cells, { x = anchorX + dx, z = anchorZ - 1 })
		end
	elseif rotation == 90 then
		for dz = 0, size - 1 do
			table.insert(cells, { x = anchorX + size, z = anchorZ + dz })
		end
	elseif rotation == 180 then
		for dx = 0, size - 1 do
			table.insert(cells, { x = anchorX + dx, z = anchorZ + size })
		end
	elseif rotation == 270 then
		for dz = 0, size - 1 do
			table.insert(cells, { x = anchorX - 1, z = anchorZ + dz })
		end
	end
	return cells
end

function LargeBuildingRules.hasValidFrontage(
	anchorX: number,
	anchorZ: number,
	rotation: number,
	isEligibleRoad: (number, number) -> boolean
): boolean
	if not LargeBuildingRules.isRotation(rotation) then
		return false
	end
	for _, cell in LargeBuildingRules.frontageCells(anchorX, anchorZ, rotation) do
		if isEligibleRoad(cell.x, cell.z) then
			return true
		end
	end
	return false
end

function LargeBuildingRules.validatePlacement(
	anchorX: number,
	anchorZ: number,
	rotation: number,
	mapSize: number,
	inspectCell: (number, number) -> CellState,
	isEligibleRoad: (number, number) -> boolean
): (boolean, string?)
	if anchorX % 1 ~= 0 or anchorZ % 1 ~= 0 or not LargeBuildingRules.isRotation(rotation) then
		return false, "Choose a valid tower position and rotation"
	end
	for _, cell in LargeBuildingRules.cells(anchorX, anchorZ) do
		if cell.x < 0 or cell.z < 0 or cell.x >= mapSize or cell.z >= mapSize then
			return false, "The full tower footprint must fit on the map"
		end
		local state = inspectCell(cell.x, cell.z)
		if state.hasRoad then
			return false, "The tower cannot overlap a road"
		elseif state.hasBuilding then
			return false, "The tower footprint is occupied"
		elseif state.hasUtility then
			return false, "Move utilities out of the tower footprint"
		elseif state.hasBusStop then
			return false, "Move bus stops out of the tower footprint"
		elseif state.zoneType ~= "Commercial" then
			return false, "Zone all four cells Commercial first"
		end
	end
	if not LargeBuildingRules.hasValidFrontage(anchorX, anchorZ, rotation, isEligibleRoad) then
		return false, "Connect the tower entrance side to an eligible road"
	end
	return true, nil
end

return LargeBuildingRules
