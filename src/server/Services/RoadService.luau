--!strict
--[[
	Road placement, types, elevation, one-way graph, visuals (Phases 1 + 8).
	Still grid/cell based — multi-waypoint = chained straight segments.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerScaleRules = require(ReplicatedStorage.Shared.PlayerScaleRules)
local Config = require(ReplicatedStorage.Shared.Config)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local MapService = require(script.Parent.MapService)

local RoadService = {}

export type RoadCellMeta = {
	roadType: string,
	elevation: number, -- structural elevation (elevated roads); terrain adds separately
	oneWayDx: number, -- travel direction for one-way (0 if two-way)
	oneWayDz: number,
}

-- Undirected visual connectivity; directed travel uses getOutboundNeighbors
local graph: { [Types.CellKey]: { [Types.CellKey]: boolean } } = {}
local roadParts: { [Types.CellKey]: BasePart } = {}
local roadMeta: { [Types.CellKey]: RoadCellMeta } = {}
local markingParts: { [Types.CellKey]: BasePart } = {}
local curbParts: { [Types.CellKey]: { BasePart } } = {}
local crosswalkParts: { [Types.CellKey]: { BasePart } } = {}
local layoutExtraParts: { [Types.CellKey]: { BasePart } } = {}
local supportParts: { [Types.CellKey]: BasePart } = {}
local activeRoadType: string = RoadCatalog.DEFAULT

local function clearPartList(map: { [Types.CellKey]: { BasePart } }, key: Types.CellKey)
	local list = map[key]
	if list then
		for _, p in list do
			p:Destroy()
		end
		map[key] = nil
	end
end

local function roadsFolder(): Folder
	return MapService.getFolder(Config.FOLDER_ROADS)
end

local function terrainY(x: number, z: number): number
	local ok, TerrainService = pcall(function()
		return require(script.Parent.TerrainService)
	end)
	if ok and TerrainService then
		return TerrainService.getWorldY(x, z)
	end
	return Config.MAP_HEIGHT
end

local function neighborCount(key: Types.CellKey): number
	local n = graph[key]
	if not n then
		return 0
	end
	local c = 0
	for _ in n do
		c += 1
	end
	return c
end

local function getMeta(key: Types.CellKey): RoadCellMeta
	local m = roadMeta[key]
	if m then
		return m
	end
	return {
		roadType = RoadCatalog.DEFAULT,
		elevation = 0,
		oneWayDx = 0,
		oneWayDz = 0,
	}
end

local function surfaceY(x: number, z: number, elevation: number): number
	return terrainY(x, z) + Config.ROAD_Y_OFFSET + elevation * RoadCatalog.ELEVATION_STEP
end

local function updateRoadVisual(x: number, z: number)
	local key = GridUtil.cellKey(x, z)
	local part = roadParts[key]
	if not part then
		return
	end
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)
	local degree = neighborCount(key)
	local layout = PlayerScaleRules.roadLayout(meta.roadType, Config.GRID_SIZE)
	local sidewalks = meta.elevation == 0 and layout.hasSidewalks
	local width = layout.roadWidth
	local y = surfaceY(x, z, meta.elevation)
	local alongX, alongZ = false, false
	for neighbor in graph[key] or {} do
		local nx, nz = GridUtil.parseKey(neighbor)
		alongX = alongX or nx ~= x
		alongZ = alongZ or nz ~= z
	end
	local straightX, straightZ = alongX and not alongZ, alongZ and not alongX
	local isCornerOrJunction = alongX and alongZ
	part.Color = if degree >= 3 or isCornerOrJunction
		then def.color:Lerp(Config.ROAD_INTERSECT_COLOR, 0.35)
		else def.color
	-- Straight segments span the full cell axis; junctions keep a true carriageway core + directional arms.
	part.Size = Vector3.new(
		if straightX then math.max(width, Config.GRID_SIZE) else width,
		Config.ROAD_HEIGHT,
		if straightZ then math.max(width, Config.GRID_SIZE) else width
	)
	part.Position = Vector3.new(GridUtil.gridToWorld(x, z, 0).X, y, GridUtil.gridToWorld(x, z, 0).Z)
	part:SetAttribute("RoadType", meta.roadType)
	part:SetAttribute("Elevation", meta.elevation)
	part:SetAttribute("SpeedLimit", def.speedLimit)
	part:SetAttribute("Capacity", def.capacity)
	part:SetAttribute("LaneOffset", layout.laneOffset)

	-- Center lane marking (single or dashed base line for 2-lane carriageways without median)
	local mark = markingParts[key]
	if
		def.lanes >= 2
		and (straightX or straightZ)
		and degree <= 2
		and def.id ~= "Pedestrian"
		and def.id ~= "Highway"
		and layout.medianWidth == 0
	then
		if not mark then
			mark = Instance.new("Part")
			mark.Name = "Marking"
			mark.Anchored = true
			mark.CanCollide = false
			mark.CanQuery = false
			mark.CastShadow = false
			mark.Material = Enum.Material.SmoothPlastic
			mark.Parent = roadsFolder()
			markingParts[key] = mark
		end
		mark.Color = if def.oneWay then Color3.fromRGB(190, 230, 255) else def.markingColor
		mark.Transparency = 0.15
		local markLen = if def.id == "OneWay" or def.id == "BusLane"
			then Config.GRID_SIZE * 0.42
			else Config.GRID_SIZE * 0.88
		local centerShift = if def.id == "Standard" then 0.14 else 0
		if straightZ then
			mark.Size = Vector3.new(0.14, 0.05, markLen)
			mark.Position = part.Position + Vector3.new(centerShift, Config.ROAD_HEIGHT * 0.5 + 0.02, 0)
		else
			mark.Size = Vector3.new(markLen, 0.05, 0.14)
			mark.Position = part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.02, centerShift)
		end
	elseif mark then
		mark:Destroy()
		markingParts[key] = nil
	end

	-- Keep flush walking strips on every side without a road connection.
	clearPartList(curbParts, key)
	local graphEdges = graph[key] or {}
	local leftOpen = graphEdges[GridUtil.cellKey(x - 1, z)] == true
	local rightOpen = graphEdges[GridUtil.cellKey(x + 1, z)] == true
	local upOpen = graphEdges[GridUtil.cellKey(x, z - 1)] == true
	local downOpen = graphEdges[GridUtil.cellKey(x, z + 1)] == true
	if sidewalks then
		local walks = {}
		local walkWidth = layout.sidewalkWidth
		local halfCell = Config.GRID_SIZE * 0.5
		local outerHalf = width * 0.5 + walkWidth
		local offset = width * 0.5 + walkWidth * 0.5
		local height = Config.ROAD_HEIGHT + PlayerScaleRules.CURB_RISE
		for _, neighbor in GridUtil.neighbors4(x, z) do
			if not graphEdges[GridUtil.cellKey(neighbor.x, neighbor.z)] then
				local dx, dz = neighbor.x - x, neighbor.z - z
				local walk = Instance.new("Part")
				walk.Name = "Sidewalk"
				walk.Anchored = true
				walk.CanCollide = true
				walk.CastShadow = false
				walk.Material = Enum.Material.Concrete
				walk.Color = if def.id == "Local" then Color3.fromRGB(160, 160, 155) else Color3.fromRGB(148, 150, 148)
				if dx ~= 0 then
					local zMin = if upOpen then -halfCell else -outerHalf
					local zMax = if downOpen then halfCell else outerHalf
					walk.Size = Vector3.new(walkWidth, height, math.max(1, zMax - zMin))
					walk.Position = part.Position
						+ Vector3.new(dx * offset, PlayerScaleRules.CURB_RISE / 2, (zMin + zMax) * 0.5)
				else
					local xMin = if leftOpen then -halfCell else -width * 0.5
					local xMax = if rightOpen then halfCell else width * 0.5
					walk.Size = Vector3.new(math.max(1, xMax - xMin), height, walkWidth)
					walk.Position = part.Position
						+ Vector3.new((xMin + xMax) * 0.5, PlayerScaleRules.CURB_RISE / 2, dz * offset)
				end
				walk.Parent = roadsFolder()
				table.insert(walks, walk)
			end
		end
		curbParts[key] = walks
	end

	-- Realistic road-type trim, junction arms, lane striping, medians, and highway structures
	clearPartList(layoutExtraParts, key)
	local extras: { BasePart } = {}
	local yTop = part.Position.Y + Config.ROAD_HEIGHT * 0.5
	local function addExtra(name: string, size: Vector3, pos: Vector3, col: Color3, mat: Enum.Material, solid: boolean?)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = solid == true
		p.CanQuery = false
		p.CastShadow = false
		p.Size = size
		p.Position = pos
		p.Color = col
		p.Material = mat
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = roadsFolder()
		table.insert(extras, p)
	end

	-- Extend directional arms from intersection cores so narrow carriageways don't puff to 16x16 blocks
	if isCornerOrJunction and width < Config.GRID_SIZE then
		local armLen = (Config.GRID_SIZE - width) * 0.5
		if armLen > 0.05 then
			local armCenter = width * 0.5 + armLen * 0.5
			if leftOpen then
				addExtra(
					"JunctionArm",
					Vector3.new(armLen, Config.ROAD_HEIGHT, width),
					part.Position + Vector3.new(-armCenter, 0, 0),
					part.Color,
					part.Material,
					true
				)
			end
			if rightOpen then
				addExtra(
					"JunctionArm",
					Vector3.new(armLen, Config.ROAD_HEIGHT, width),
					part.Position + Vector3.new(armCenter, 0, 0),
					part.Color,
					part.Material,
					true
				)
			end
			if upOpen then
				addExtra(
					"JunctionArm",
					Vector3.new(width, Config.ROAD_HEIGHT, armLen),
					part.Position + Vector3.new(0, 0, -armCenter),
					part.Color,
					part.Material,
					true
				)
			end
			if downOpen then
				addExtra(
					"JunctionArm",
					Vector3.new(width, Config.ROAD_HEIGHT, armLen),
					part.Position + Vector3.new(0, 0, armCenter),
					part.Color,
					part.Material,
					true
				)
			end
		end
	end

	local function addStripeAlong(name: string, latOffset: number, stripeW: number, len: number, col: Color3)
		if straightZ then
			addExtra(
				name,
				Vector3.new(stripeW, 0.04, len),
				part.Position + Vector3.new(latOffset, Config.ROAD_HEIGHT * 0.5 + 0.02, 0),
				col,
				Enum.Material.SmoothPlastic
			)
		elseif straightX then
			addExtra(
				name,
				Vector3.new(len, 0.04, stripeW),
				part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.02, latOffset),
				col,
				Enum.Material.SmoothPlastic
			)
		end
	end

	local whiteLine = Color3.fromRGB(238, 240, 244)
	local yellowLine = Color3.fromRGB(236, 198, 58)
	local roadSpan = Config.GRID_SIZE * 0.94

	if def.id == "Highway" then
		-- 6-lane divided expressway: stepped concrete Jersey barrier, W-beam guardrails, 6 lanes, lights & gantries
		local barLen = if straightX or straightZ then Config.GRID_SIZE * 0.98 else width * 0.36
		if straightZ or straightX then
			-- Jersey barrier base + tall concrete wall + amber reflectors
			addExtra(
				"HighwayBarrierBase",
				if straightZ then Vector3.new(1.5, 0.35, barLen) else Vector3.new(barLen, 0.35, 1.5),
				part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.175, 0),
				Color3.fromRGB(168, 170, 174),
				Enum.Material.Concrete,
				true
			)
			addExtra(
				"HighwayBarrier",
				if straightZ then Vector3.new(0.85, 1.45, barLen) else Vector3.new(barLen, 1.45, 0.85),
				part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.725, 0),
				Color3.fromRGB(184, 186, 190),
				Enum.Material.Concrete,
				true
			)
			addExtra(
				"BarrierReflector",
				if straightZ then Vector3.new(0.92, 0.14, 0.4) else Vector3.new(0.4, 0.14, 0.92),
				part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 1.15, 0),
				Color3.fromRGB(245, 190, 50),
				Enum.Material.Neon
			)

			-- Inner yellow shoulder stripes, 2 dashed lane splits per side (3+3 lanes), and outer white shoulder stripes
			for _, sign in { -1, 1 } do
				addStripeAlong("HighwayInnerShoulder", sign * 1.15, 0.16, Config.GRID_SIZE * 0.96, yellowLine)
				addStripeAlong("HighwayOuterShoulder", sign * 9.0, 0.2, Config.GRID_SIZE * 0.96, whiteLine)
				for _, laneDiv in { 3.8, 6.4 } do
					for _, dashPos in { -4.4, 0, 4.4 } do
						addExtra(
							"HighwayLaneLine",
							if straightZ then Vector3.new(0.14, 0.04, 2.4) else Vector3.new(2.4, 0.04, 0.14),
							part.Position
								+ Vector3.new(
									if straightZ then sign * laneDiv else dashPos,
									Config.ROAD_HEIGHT * 0.5 + 0.02,
									if straightZ then dashPos else sign * laneDiv
								),
							whiteLine,
							Enum.Material.SmoothPlastic
						)
					end
				end
				-- Outer W-beam steel guardrails + posts
				local guardDist = width * 0.5 - 0.35
				addExtra(
					"HighwayGuardrail",
					if straightZ
						then Vector3.new(0.24, 0.36, Config.GRID_SIZE)
						else Vector3.new(Config.GRID_SIZE, 0.36, 0.24),
					part.Position
						+ Vector3.new(
							if straightZ then sign * guardDist else 0,
							Config.ROAD_HEIGHT * 0.5 + 0.72,
							if straightZ then 0 else sign * guardDist
						),
					Color3.fromRGB(172, 178, 186),
					Enum.Material.Metal,
					true
				)
				for _, pOff in { -4.8, 4.8 } do
					addExtra(
						"GuardrailPost",
						Vector3.new(0.24, 1.0, 0.24),
						part.Position
							+ Vector3.new(
								if straightZ then sign * (guardDist + 0.1) else pOff,
								Config.ROAD_HEIGHT * 0.5 + 0.5,
								if straightZ then pOff else sign * (guardDist + 0.1)
							),
						Color3.fromRGB(108, 114, 122),
						Enum.Material.Metal
					)
				end
			end

			-- Dual-arm expressway light masts every 4 cells
			if (x + z) % 4 == 0 then
				addExtra(
					"HighwayLampMast",
					Vector3.new(0.42, 11.5, 0.42),
					part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 5.75, 0),
					Color3.fromRGB(94, 102, 112),
					Enum.Material.Metal
				)
				addExtra(
					"HighwayLampArm",
					if straightZ then Vector3.new(7.4, 0.28, 0.28) else Vector3.new(0.28, 0.28, 7.4),
					part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 11.2, 0),
					Color3.fromRGB(94, 102, 112),
					Enum.Material.Metal
				)
				for _, side in { -1, 1 } do
					addExtra(
						"HighwayLampGlow",
						Vector3.new(1.1, 0.25, 0.65),
						part.Position
							+ Vector3.new(
								if straightZ then side * 3.4 else 0,
								Config.ROAD_HEIGHT * 0.5 + 10.95,
								if straightZ then 0 else side * 3.4
							),
						Color3.fromRGB(255, 224, 165),
						Enum.Material.Neon
					)
				end
			end

			-- Overhead green truss sign gantry every 10 cells
			if (x + z) % 10 == 0 then
				local postSpan = width * 0.5 - 0.55
				for _, side in { -1, 1 } do
					addExtra(
						"HighwayGantryPost",
						Vector3.new(0.55, 9.6, 0.55),
						part.Position
							+ Vector3.new(
								if straightZ then side * postSpan else 0,
								Config.ROAD_HEIGHT * 0.5 + 4.8,
								if straightZ then 0 else side * postSpan
							),
						Color3.fromRGB(76, 84, 92),
						Enum.Material.Metal
					)
				end
				addExtra(
					"HighwayGantry",
					if straightZ then Vector3.new(width - 0.8, 0.85, 0.8) else Vector3.new(0.8, 0.85, width - 0.8),
					part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 9.4, 0),
					Color3.fromRGB(82, 90, 98),
					Enum.Material.Metal
				)
				addExtra(
					"HighwayGantrySign",
					if straightZ then Vector3.new(8.2, 2.5, 0.26) else Vector3.new(0.26, 2.5, 8.2),
					part.Position
						+ Vector3.new(
							if straightZ then -4.2 else 0,
							Config.ROAD_HEIGHT * 0.5 + 8.6,
							if straightZ then 0 else 4.2
						),
					Color3.fromRGB(26, 114, 68),
					Enum.Material.SmoothPlastic
				)
				addExtra(
					"HighwaySignLegend",
					if straightZ then Vector3.new(6.8, 0.55, 0.3) else Vector3.new(0.3, 0.55, 6.8),
					part.Position
						+ Vector3.new(
							if straightZ then -4.2 else 0,
							Config.ROAD_HEIGHT * 0.5 + 8.85,
							if straightZ then 0 else 4.2
						),
					whiteLine,
					Enum.Material.Neon
				)
			end
		end
	elseif def.id == "Arterial" and (straightX or straightZ) and degree <= 2 then
		-- 4-lane arterial (16 studs = 2x of 8-stud Standard): center concrete median + 2 lanes per side + outer curbs
		addExtra(
			"Median",
			if straightZ
				then Vector3.new(layout.medianWidth, 0.26, Config.GRID_SIZE * 0.92)
				else Vector3.new(Config.GRID_SIZE * 0.92, 0.26, layout.medianWidth),
			part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.13, 0),
			Color3.fromRGB(168, 170, 172),
			Enum.Material.Concrete,
			true
		)
		for _, sign in { -1, 1 } do
			addStripeAlong("ArterialInnerLine", sign * 0.65, 0.14, roadSpan, yellowLine)
			addStripeAlong("ArterialOuterLine", sign * 7.25, 0.16, roadSpan, whiteLine)
			-- Outer narrow curb lip keeping all 16 studs cleanly bounded
			addExtra(
				"ArterialCurb",
				if straightZ
					then Vector3.new(0.42, 0.28, Config.GRID_SIZE)
					else Vector3.new(Config.GRID_SIZE, 0.28, 0.42),
				part.Position
					+ Vector3.new(
						if straightZ then sign * 7.79 else 0,
						Config.ROAD_HEIGHT * 0.5 + 0.14,
						if straightZ then 0 else sign * 7.79
					),
				Color3.fromRGB(154, 156, 152),
				Enum.Material.Concrete
			)
			-- Dashed lane divider separating inside & outside lanes (making 2 lanes per direction clearly legible)
			for _, dashPos in { -4.4, 0, 4.4 } do
				addExtra(
					"ArterialLaneLine",
					if straightZ then Vector3.new(0.14, 0.04, 2.3) else Vector3.new(2.3, 0.04, 0.14),
					part.Position
						+ Vector3.new(
							if straightZ then sign * 4.1 else dashPos,
							Config.ROAD_HEIGHT * 0.5 + 0.02,
							if straightZ then dashPos else sign * 4.1
						),
					whiteLine,
					Enum.Material.SmoothPlastic
				)
			end
		end
	elseif layout.medianWidth > 0 and (straightX or straightZ) and degree <= 2 then
		-- Avenue raised grass median + edge lines + periodic ornamental planters
		addExtra(
			"Median",
			if straightZ
				then Vector3.new(layout.medianWidth, 0.22, Config.GRID_SIZE * 0.88)
				else Vector3.new(Config.GRID_SIZE * 0.88, 0.22, layout.medianWidth),
			part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.11, 0),
			Color3.fromRGB(145, 152, 146),
			Enum.Material.Concrete,
			true
		)
		addExtra(
			"MedianGrass",
			if straightZ
				then Vector3.new(layout.medianWidth - 0.35, 0.08, Config.GRID_SIZE * 0.82)
				else Vector3.new(Config.GRID_SIZE * 0.82, 0.08, layout.medianWidth - 0.35),
			part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.24, 0),
			Color3.fromRGB(82, 128, 78),
			Enum.Material.Grass
		)
		for _, sign in { -1, 1 } do
			addStripeAlong("AvenueEdgeLine", sign * (width * 0.5 - 0.35), 0.12, roadSpan, whiteLine)
		end
	elseif def.id == "Standard" and (straightX or straightZ) and degree <= 2 then
		-- Complete double-yellow centerline + solid white edge stripes on 8-stud Two-Lane roads
		addStripeAlong("CenterLineL", -0.14, 0.12, Config.GRID_SIZE * 0.88, yellowLine)
		for _, sign in { -1, 1 } do
			addStripeAlong("EdgeLine", sign * (width * 0.5 - 0.3), 0.12, roadSpan, whiteLine)
		end
	elseif def.id == "OneWay" and (straightX or straightZ) and degree <= 2 then
		for _, sign in { -1, 1 } do
			addStripeAlong("EdgeLine", sign * (width * 0.5 - 0.3), 0.12, roadSpan, whiteLine)
		end
		local dirX = if meta.oneWayDx ~= 0 then math.sign(meta.oneWayDx) elseif straightX then 1 else 0
		local dirZ = if meta.oneWayDz ~= 0 then math.sign(meta.oneWayDz) elseif straightZ then 1 else 0
		addExtra(
			"OneWayArrow",
			if dirZ ~= 0 then Vector3.new(0.75, 0.04, 2.2) else Vector3.new(2.2, 0.04, 0.75),
			part.Position + Vector3.new(0, Config.ROAD_HEIGHT * 0.5 + 0.02, 0),
			Color3.fromRGB(96, 200, 255),
			Enum.Material.SmoothPlastic
		)
		addExtra(
			"OneWayTip",
			if dirZ ~= 0 then Vector3.new(1.5, 0.04, 0.7) else Vector3.new(0.7, 0.04, 1.5),
			part.Position + Vector3.new(dirX * 1.15, Config.ROAD_HEIGHT * 0.5 + 0.02, dirZ * 1.15),
			Color3.fromRGB(96, 200, 255),
			Enum.Material.SmoothPlastic
		)
	elseif def.id == "BusLane" and (straightX or straightZ) and degree <= 2 then
		addStripeAlong("BusStrip", width * 0.25, width * 0.42, roadSpan, Color3.fromRGB(168, 62, 54))
		for _, sign in { -1, 1 } do
			addStripeAlong("EdgeLine", sign * (width * 0.5 - 0.3), 0.12, roadSpan, whiteLine)
		end
	elseif def.id == "Local" and (straightX or straightZ) and degree <= 2 and meta.elevation == 0 then
		-- Narrow 4-stud single-lane street: crisp edge lines + subtle residential parking curb markers
		for _, sign in { -1, 1 } do
			addStripeAlong("LocalEdgeLine", sign * (width * 0.5 - 0.22), 0.1, roadSpan, whiteLine)
		end
	elseif def.id == "Pedestrian" and meta.elevation == 0 then
		for _, neighbor in GridUtil.neighbors4(x, z) do
			if not graphEdges[GridUtil.cellKey(neighbor.x, neighbor.z)] then
				local dx, dz = neighbor.x - x, neighbor.z - z
				addExtra(
					"WalkBorder",
					if dx ~= 0 then Vector3.new(0.45, 0.1, width) else Vector3.new(width, 0.1, 0.45),
					part.Position
						+ Vector3.new(
							dx * (width * 0.5 + 0.22),
							Config.ROAD_HEIGHT * 0.5 + 0.03,
							dz * (width * 0.5 + 0.22)
						),
					Color3.fromRGB(168, 162, 145),
					Enum.Material.Concrete
				)
			end
		end
	end

	-- Elevated parapet safety walls
	if def.id == "Elevated" and (straightX or straightZ) then
		for _, sign in { -1, 1 } do
			addExtra(
				"ElevatedParapet",
				if straightZ
					then Vector3.new(0.42, 1.15, Config.GRID_SIZE)
					else Vector3.new(Config.GRID_SIZE, 1.15, 0.42),
				part.Position
					+ Vector3.new(
						if straightZ then sign * (width * 0.5 - 0.2) else 0,
						Config.ROAD_HEIGHT * 0.5 + 0.55,
						if straightZ then 0 else sign * (width * 0.5 - 0.2)
					),
				Color3.fromRGB(152, 156, 164),
				Enum.Material.Concrete,
				true
			)
		end
	end

	if #extras > 0 then
		layoutExtraParts[key] = extras
	end

	-- Approach-aligned crosswalk stripes at intersections or Pedestrian crossings
	clearPartList(crosswalkParts, key)
	local adjPed = false
	for nk in graphEdges do
		if getMeta(nk).roadType == "Pedestrian" then
			adjPed = true
			break
		end
	end
	if (degree >= 3 or adjPed) and def.allowsPedestrians and def.id ~= "Pedestrian" and meta.elevation == 0 then
		local stripes = {}
		local yCw = yTop + 0.03
		for nk in graphEdges do
			local nx, nz = GridUtil.parseKey(nk)
			local nDef = RoadCatalog.get(getMeta(nk).roadType)
			if not nDef.allowsVehicles then
				continue
			end
			local dx, dz = nx - x, nz - z
			local edgeDist = math.min(Config.GRID_SIZE * 0.5 - 1.0, width * 0.5 + 1.15)
			local span = width * 0.72
			-- Solid stop bar just before the zebra (CS2 intersection readability)
			local stop = Instance.new("Part")
			stop.Name = "StopBar"
			stop.Anchored = true
			stop.CanCollide = false
			stop.CanQuery = false
			stop.CastShadow = false
			stop.Material = Enum.Material.SmoothPlastic
			stop.Color = Color3.fromRGB(248, 248, 252)
			stop.Transparency = 0.12
			local stopInset = math.max(0.55, edgeDist - 1.85)
			if dz ~= 0 then
				stop.Size = Vector3.new(span * 0.78, 0.045, 0.28)
				stop.Position = Vector3.new(part.Position.X, yCw + 0.01, part.Position.Z + dz * stopInset)
			else
				stop.Size = Vector3.new(0.28, 0.045, span * 0.78)
				stop.Position = Vector3.new(part.Position.X + dx * stopInset, yCw + 0.01, part.Position.Z)
			end
			stop.Parent = roadsFolder()
			table.insert(stripes, stop)
			for _, offset in { -span * 0.34, -span * 0.11, span * 0.11, span * 0.34 } do
				local s = Instance.new("Part")
				s.Name = "Crosswalk"
				s.Anchored = true
				s.CanCollide = false
				s.CanQuery = false
				s.CastShadow = false
				s.Material = Enum.Material.SmoothPlastic
				s.Color = Color3.fromRGB(240, 240, 245)
				s.Transparency = 0.2
				if dz ~= 0 then
					s.Size = Vector3.new(math.max(0.25, span * 0.14), 0.04, 1.45)
					s.Position = Vector3.new(part.Position.X + offset, yCw, part.Position.Z + dz * edgeDist)
				else
					s.Size = Vector3.new(1.45, 0.04, math.max(0.25, span * 0.14))
					s.Position = Vector3.new(part.Position.X + dx * edgeDist, yCw, part.Position.Z + offset)
				end
				s.Parent = roadsFolder()
				table.insert(stripes, s)
			end
		end
		crosswalkParts[key] = stripes
	end

	-- Elevated support pier + concrete hammerhead pier cap
	local support = supportParts[key]
	if meta.elevation > 0 or def.elevated then
		if not support then
			support = Instance.new("Part")
			support.Name = "Support"
			support.Anchored = true
			support.CanCollide = false
			support.CanQuery = false
			support.Material = Enum.Material.Concrete
			support.Color = Color3.fromRGB(120, 120, 125)
			support.Parent = roadsFolder()
			supportParts[key] = support
		end
		local pierH = math.max(1, y - Config.MAP_HEIGHT - 0.5)
		support.Size = Vector3.new(1.2, pierH, 1.2)
		support.Position = Vector3.new(part.Position.X, Config.MAP_HEIGHT + pierH / 2, part.Position.Z)
		if straightZ or straightX then
			addExtra(
				"PierCap",
				if straightZ then Vector3.new(width * 0.82, 0.75, 1.6) else Vector3.new(1.6, 0.75, width * 0.82),
				Vector3.new(part.Position.X, y - Config.ROAD_HEIGHT * 0.5 - 0.38, part.Position.Z),
				Color3.fromRGB(134, 136, 142),
				Enum.Material.Concrete
			)
			layoutExtraParts[key] = extras
		end
	elseif support then
		support:Destroy()
		supportParts[key] = nil
	end
end

local function link(a: Types.CellKey, b: Types.CellKey)
	if not graph[a] then
		graph[a] = {}
	end
	if not graph[b] then
		graph[b] = {}
	end
	graph[a][b] = true
	graph[b][a] = true
end

local function unlink(a: Types.CellKey, b: Types.CellKey)
	if graph[a] then
		graph[a][b] = nil
	end
	if graph[b] then
		graph[b][a] = nil
	end
end

local function createRoadPart(x: number, z: number, meta: RoadCellMeta): BasePart
	local def = RoadCatalog.get(meta.roadType)
	local part = Instance.new("Part")
	part.Name = string.format("Road_%d_%d", x, z)
	part.Anchored = true
	part.CanCollide = true
	part.Material = if def.id == "Pedestrian" then Enum.Material.Cobblestone else Enum.Material.Asphalt
	part.Color = def.color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Size = Vector3.new(Config.ROAD_WIDTH * def.widthScale, Config.ROAD_HEIGHT, Config.ROAD_WIDTH * def.widthScale)
	local y = surfaceY(x, z, meta.elevation)
	part.Position = Vector3.new(GridUtil.gridToWorld(x, z, 0).X, y, GridUtil.gridToWorld(x, z, 0).Z)
	part:SetAttribute("GridX", x)
	part:SetAttribute("GridZ", z)
	part:SetAttribute("IsRoad", true)
	part:SetAttribute("RoadType", meta.roadType)
	part.Parent = roadsFolder()
	return part
end

local function refreshAround(x: number, z: number)
	updateRoadVisual(x, z)
	for _, n in GridUtil.neighbors4(x, z) do
		if GridService.hasRoad(n.x, n.z) then
			updateRoadVisual(n.x, n.z)
		end
	end
end

function RoadService.init()
	table.clear(graph)
	table.clear(roadParts)
	table.clear(roadMeta)
	table.clear(markingParts)
	table.clear(curbParts)
	table.clear(crosswalkParts)
	table.clear(layoutExtraParts)
	table.clear(supportParts)
	activeRoadType = RoadCatalog.DEFAULT
	debugLog("[RoadService] Ready (Phase 16 road visuals)")
end

function RoadService.setActiveRoadType(id: string): boolean
	if RoadCatalog.TYPES[id] then
		activeRoadType = id
		return true
	end
	return false
end

function RoadService.getActiveRoadType(): string
	return activeRoadType
end

function RoadService.hasRoad(x: number, z: number): boolean
	return GridService.hasRoad(x, z)
end

function RoadService.getRoadType(x: number, z: number): string
	return getMeta(GridUtil.cellKey(x, z)).roadType
end

function RoadService.getMetaAt(x: number, z: number): RoadCellMeta?
	local key = GridUtil.cellKey(x, z)
	if not roadParts[key] then
		return nil
	end
	return getMeta(key)
end

function RoadService.getRoadSurfaceY(x: number, z: number): number
	local part = roadParts[GridUtil.cellKey(x, z)]
	return if part then part.Position.Y + part.Size.Y / 2 else terrainY(x, z)
end

function RoadService.getPedestrianSurface(x: number, z: number): Vector3?
	local key = GridUtil.cellKey(x, z)
	local walks = curbParts[key]
	local roadPart = roadParts[key]
	local surface = if walks and #walks > 0
		then walks[1]
		elseif roadPart and getMeta(key).roadType == "Pedestrian" then roadPart
		else nil
	return if surface then surface.Position + Vector3.new(0, surface.Size.Y / 2, 0) else nil
end

function RoadService.getLaneOffset(x: number, z: number): number
	return PlayerScaleRules.roadLayout(getMeta(GridUtil.cellKey(x, z)).roadType, Config.GRID_SIZE).laneOffset
end

function RoadService.getGraph(): { [Types.CellKey]: { [Types.CellKey]: boolean } }
	return graph
end

--- Directed outbound neighbors respecting one-way and elevation slope.
function RoadService.getOutboundNeighbors(key: Types.CellKey): { Types.CellKey }
	local result = {}
	local neighbors = graph[key]
	if not neighbors then
		return result
	end
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)
	if not def.allowsVehicles then
		return result
	end
	local x, z = GridUtil.parseKey(key)
	for nk in neighbors do
		local nx, nz = GridUtil.parseKey(nk)
		local nMeta = getMeta(nk)
		local nDef = RoadCatalog.get(nMeta.roadType)
		if not nDef.allowsVehicles then
			continue
		end
		-- Elevation step limit
		if math.abs(meta.elevation - nMeta.elevation) > RoadCatalog.MAX_SLOPE_DELTA then
			continue
		end
		-- Terrain height slope (natural slopes beyond elevation step remain passable)
		if meta.oneWayDx ~= 0 or meta.oneWayDz ~= 0 then
			local dx, dz = nx - x, nz - z
			if dx ~= meta.oneWayDx or dz ~= meta.oneWayDz then
				-- Allow if neighbor is not continuing the one-way (incoming from sides at intersections: only forward)
				continue
			end
		end
		-- Entering a neighbor cell is OK from any side; departure one-way constraint is enforced when leaving n.
		table.insert(result, nk)
	end
	return result
end

function RoadService.areConnected(ax: number, az: number, bx: number, bz: number, directedOnly: boolean?): boolean
	local startKey = GridUtil.cellKey(ax, az)
	local goalKey = GridUtil.cellKey(bx, bz)
	if not graph[startKey] or not graph[goalKey] then
		return false
	end
	if startKey == goalKey then
		return true
	end
	local visited: { [Types.CellKey]: boolean } = {}
	local queue: { Types.CellKey } = { startKey }
	visited[startKey] = true
	local head = 1
	while head <= #queue do
		local current = queue[head]
		head += 1
		for _, nk in RoadService.getOutboundNeighbors(current) do
			if nk == goalKey then
				return true
			end
			if not visited[nk] then
				visited[nk] = true
				table.insert(queue, nk)
			end
		end
		if directedOnly ~= true then
			-- Also undirected fallback for connectivity checks (utilities)
			local undirected = graph[current]
			if undirected then
				for nk in undirected do
					if not visited[nk] then
						visited[nk] = true
						table.insert(queue, nk)
					end
				end
			end
		end
	end
	return visited[goalKey] == true
end

local function placeSingleRoad(
	x: number,
	z: number,
	roadType: string?,
	oneWayDx: number?,
	oneWayDz: number?,
	elevation: number?
): boolean
	local ok, _reason = GridService.canPlaceRoad(x, z)
	if not ok then
		if GridService.hasRoad(x, z) then
			return false
		end
		return false
	end

	if GridService.hasZone(x, z) then
		local ZoningService = require(script.Parent.ZoningService)
		ZoningService.removeZone(x, z, false)
	end

	local rType = roadType or activeRoadType
	local def = RoadCatalog.get(rType)
	local elev = elevation or (if def.elevated then 1 else 0)
	local meta: RoadCellMeta = {
		roadType = def.id,
		elevation = elev,
		oneWayDx = if def.oneWay then (oneWayDx or 0) else 0,
		oneWayDz = if def.oneWay then (oneWayDz or 0) else 0,
	}

	local key = GridUtil.cellKey(x, z)
	GridService.setRoad(x, z, true)
	graph[key] = graph[key] or {}
	roadMeta[key] = meta
	roadParts[key] = createRoadPart(x, z, meta)

	for _, n in GridUtil.neighbors4(x, z) do
		if GridUtil.inBounds(n.x, n.z) and GridService.hasRoad(n.x, n.z) then
			local nMeta = getMeta(GridUtil.cellKey(n.x, n.z))
			if math.abs(nMeta.elevation - meta.elevation) <= RoadCatalog.MAX_SLOPE_DELTA then
				link(key, GridUtil.cellKey(n.x, n.z))
			end
		end
	end

	refreshAround(x, z)
	return true
end

local function cellsFromWaypoints(waypoints: { { x: number, z: number } }): { Types.GridCoord }
	local cells = {}
	local seen: { [Types.CellKey]: boolean } = {}
	for i = 1, #waypoints - 1 do
		local a = waypoints[i]
		local b = waypoints[i + 1]
		local path = require(ReplicatedStorage.Shared.StreetPlanningRules).path(a.x, a.z, b.x, b.z)
		for _, cell in path do
			local key = GridUtil.cellKey(cell.x, cell.z)
			if not seen[key] then
				seen[key] = true
				table.insert(cells, cell)
			end
		end
	end
	return cells
end

function RoadService.placeRoad(
	player: Player,
	startX: number,
	startZ: number,
	endX: number,
	endZ: number,
	roadType: string?,
	waypoints: { { x: number, z: number } }?
): Types.ActionResult
	local function validCell(x: number, z: number): boolean
		return x % 1 == 0 and z % 1 == 0 and GridUtil.inBounds(x, z)
	end
	if
		not validCell(startX, startZ)
		or not validCell(endX, endZ)
		or (roadType ~= nil and not RoadCatalog.TYPES[roadType])
	then
		return { ok = false, message = "Invalid road endpoints or type" }
	end
	local okProg, ProgressionService = pcall(function()
		return require(script.Parent.ProgressionService)
	end)
	if okProg and ProgressionService and ProgressionService.checkUnlock then
		local lockReason = ProgressionService.checkUnlock("Road", roadType or "Standard")
		if lockReason then
			return { ok = false, message = lockReason }
		end
	end

	local path: { Types.GridCoord }
	if waypoints then
		if #waypoints < 1 or #waypoints > 32 then
			return { ok = false, message = "Too many road waypoints" }
		end
		local pts = {}
		for index, w in waypoints do
			if index ~= #pts + 1 or typeof(w) ~= "table" or typeof(w.x) ~= "number" or typeof(w.z) ~= "number" then
				return { ok = false, message = "Invalid road waypoint" }
			end
			local wx, wz = w.x, w.z
			if not validCell(wx, wz) then
				return { ok = false, message = "Road waypoint out of bounds" }
			end
			table.insert(pts, { x = wx, z = wz })
		end
		path = if #pts == 1 then pts else cellsFromWaypoints(pts)
	else
		if not GridUtil.inBounds(startX, startZ) or not GridUtil.inBounds(endX, endZ) then
			return { ok = false, message = "Road path out of bounds" }
		end
		path = require(ReplicatedStorage.Shared.StreetPlanningRules).path(startX, startZ, endX, endZ)
	end

	if #path > Config.MAX_ROAD_LENGTH_CELLS then
		return {
			ok = false,
			message = string.format("Road too long (max %d cells)", Config.MAX_ROAD_LENGTH_CELLS),
		}
	end
	if #path < 1 then
		return { ok = false, message = "Empty path" }
	end

	local rType = if roadType and RoadCatalog.TYPES[roadType] then roadType else activeRoadType
	local def = RoadCatalog.get(rType)

	-- Carry local edge direction through corners, including history replay.
	local newCells = {}
	for i, cell in path do
		if not GridUtil.inBounds(cell.x, cell.z) then
			return { ok = false, message = "Path out of bounds" }
		end
		local can, reason = GridService.canPlaceRoad(cell.x, cell.z)
		if can then
			local nextCell = path[i + 1]
			if
				not nextCell
				and waypoints
				and #waypoints > 2
				and waypoints[1].x == waypoints[#waypoints].x
				and waypoints[1].z == waypoints[#waypoints].z
			then
				nextCell = path[1]
			end
			local a, b = if nextCell then cell else path[i - 1] or cell, nextCell or cell
			table.insert(newCells, { x = cell.x, z = cell.z, dx = b.x - a.x, dz = b.z - a.z })
		elseif not GridService.hasRoad(cell.x, cell.z) then
			return { ok = false, message = reason or "Cannot place road", blockedX = cell.x, blockedZ = cell.z }
		end
	end

	if #newCells == 0 then
		return { ok = false, message = "No new road cells to place" }
	end

	local cost = #newCells * def.costPerCell
	if not EconomyService.canAfford(cost) then
		EconomyService.notify(player, "Not enough money for road.", "error")
		return { ok = false, message = "Insufficient funds", cost = cost, money = EconomyService.getMoney() }
	end
	if not EconomyService.trySpend(cost, def.displayName .. " construction") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local elev = if def.elevated then 1 else 0
	local placed = 0
	local placedCells = {}
	local zoning = require(script.Parent.ZoningService)
	for _, cell in newCells do
		local previous = zoning.getZone(cell.x, cell.z)
		if placeSingleRoad(cell.x, cell.z, rType, cell.dx, cell.dz, elev) then
			placed += 1
			table.insert(placedCells, { x = cell.x, z = cell.z, dx = cell.dx, dz = cell.dz, previous = previous })
		end
	end

	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses(path)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local TransitService = require(script.Parent.TransitService)
	TransitService.onRoadChanged()
	local okF, StreetFurnitureService = pcall(function()
		return require(script.Parent.StreetFurnitureService)
	end)
	if okF and StreetFurnitureService then
		StreetFurnitureService.markDirty()
	end

	local okH, ConstructionHistoryService = pcall(function()
		return require(script.Parent.ConstructionHistoryService)
	end)
	if okH and ConstructionHistoryService and ConstructionHistoryService.recordRoadPlace then
		ConstructionHistoryService.recordRoadPlace(placedCells, rType, cost)
	end

	return {
		ok = true,
		message = string.format("Placed %d × %s", placed, def.displayName),
		cost = cost,
		money = EconomyService.getMoney(),
		cellsPlaced = placed,
	}
end

--- Place a single road cell without charging (undo/redo / restore helper).
function RoadService.restoreRoadCell(
	x: number,
	z: number,
	roadType: string,
	elevation: number?,
	dx: number?,
	dz: number?
)
	placeSingleRoad(x, z, roadType, dx or 0, dz or 0, elevation or 0)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
end

function RoadService.upgradeRoad(_player: Player, x: number, z: number, toType: string): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "No road here" }
	end
	local key = GridUtil.cellKey(x, z)
	local meta = getMeta(key)
	if not RoadCatalog.canUpgrade(meta.roadType, toType) then
		return { ok = false, message = "Cannot upgrade to that type" }
	end
	local cost = RoadCatalog.upgradeCost(meta.roadType, toType)
	if not cost then
		return { ok = false, message = "Invalid upgrade" }
	end
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, "Road upgrade") then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local def = RoadCatalog.get(toType)
	local prevElev = meta.elevation
	meta.roadType = def.id
	if def.elevated then
		meta.elevation = math.max(meta.elevation, 1)
	end
	if meta.elevation ~= prevElev then
		-- Re-evaluate neighbor links against MAX_SLOPE_DELTA after elevation changes
		for _, n in GridUtil.neighbors4(x, z) do
			if GridService.hasRoad(n.x, n.z) then
				local nk = GridUtil.cellKey(n.x, n.z)
				local nMeta = getMeta(nk)
				if math.abs(nMeta.elevation - meta.elevation) <= RoadCatalog.MAX_SLOPE_DELTA then
					link(key, nk)
				else
					unlink(key, nk)
				end
			end
		end
	end
	if not def.oneWay then
		meta.oneWayDx = 0
		meta.oneWayDz = 0
	elseif meta.oneWayDx == 0 and meta.oneWayDz == 0 then
		-- Infer deterministically from sorted neighbor keys
		local neighbors = graph[key]
		if neighbors then
			local sortedKeys: { string } = {}
			for nk in neighbors do
				table.insert(sortedKeys, nk)
			end
			table.sort(sortedKeys)
			for _, nk in sortedKeys do
				local nx, nz = GridUtil.parseKey(nk)
				local dx, dz = nx - x, nz - z
				if math.abs(dx) + math.abs(dz) == 1 then
					meta.oneWayDx = dx
					meta.oneWayDz = dz
					break
				end
			end
		end
	end
	roadMeta[key] = meta
	refreshAround(x, z)
	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses({ { x = x, z = z } })
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local okT, TransitService = pcall(function()
		return require(script.Parent.TransitService)
	end)
	if okT and TransitService and TransitService.onRoadChanged then
		TransitService.onRoadChanged()
	end
	local okF, StreetFurnitureService = pcall(function()
		return require(script.Parent.StreetFurnitureService)
	end)
	if okF and StreetFurnitureService and StreetFurnitureService.markDirty then
		StreetFurnitureService.markDirty()
	end
	return {
		ok = true,
		message = "Upgraded to " .. def.displayName,
		cost = cost,
		money = EconomyService.getMoney(),
	}
end

--- Flips the travel direction of an existing one-way road cell without demolishing it.
function RoadService.reverseOneWay(x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "No road here" }
	end
	local key = GridUtil.cellKey(x, z)
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)
	if not def.oneWay then
		return { ok = false, message = "Road is not one-way" }
	end
	if meta.oneWayDx == 0 and meta.oneWayDz == 0 then
		meta.oneWayDx = 1
		meta.oneWayDz = 0
	else
		meta.oneWayDx = -meta.oneWayDx
		meta.oneWayDz = -meta.oneWayDz
	end
	roadMeta[key] = meta
	refreshAround(x, z)
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local okT, TransitService = pcall(function()
		return require(script.Parent.TransitService)
	end)
	if okT and TransitService and TransitService.onRoadChanged then
		TransitService.onRoadChanged()
	end
	return { ok = true, message = "Reversed one-way direction" }
end

function RoadService.refreshElevation(x: number, z: number)
	if GridService.hasRoad(x, z) then
		updateRoadVisual(x, z)
	end
end

local function removeRoadInternal(x: number, z: number, doRefund: boolean, deferNotify: boolean): Types.ActionResult
	x = math.floor(x)
	z = math.floor(z)
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "No road here" }
	end

	local key = GridUtil.cellKey(x, z)
	local meta = getMeta(key)
	local def = RoadCatalog.get(meta.roadType)

	local neighbors = graph[key]
	local neighborList: { Types.GridCoord } = {}
	if neighbors then
		for nk in neighbors do
			unlink(key, nk)
			local nx, nz = GridUtil.parseKey(nk)
			table.insert(neighborList, { x = nx, z = nz })
		end
	end
	graph[key] = nil
	roadMeta[key] = nil

	local part = roadParts[key]
	if part then
		part:Destroy()
		roadParts[key] = nil
	end
	if markingParts[key] then
		markingParts[key]:Destroy()
		markingParts[key] = nil
	end
	clearPartList(curbParts, key)
	clearPartList(crosswalkParts, key)
	clearPartList(layoutExtraParts, key)
	if supportParts[key] then
		supportParts[key]:Destroy()
		supportParts[key] = nil
	end
	GridService.setRoad(x, z, false)

	if not deferNotify then
		for _, n in neighborList do
			updateRoadVisual(n.x, n.z)
		end
	end

	if doRefund then
		local refund = math.floor(def.costPerCell * Config.BULLDOZE_ROAD_REFUND_PERCENT)
		EconomyService.refund(refund, "Road demolition refund")
	end

	local TrafficControlService = require(script.Parent.TrafficControlService)
	TrafficControlService.removeTurnRule(x, z)
	local TrafficSimulationService = require(script.Parent.TrafficSimulationService)
	TrafficSimulationService.onRoadRemoved(x, z)
	TrafficControlService.removeAt(x, z, false)

	if not deferNotify then
		-- Warn about buildings losing access (don't auto-delete)
		local BuildingService = require(script.Parent.BuildingService)
		BuildingService.refreshNearbyStatuses({ { x = x, z = z } })
		local TransitService = require(script.Parent.TransitService)
		TransitService.onRoadChanged()
		local RoadNetworkService = require(script.Parent.RoadNetworkService)
		RoadNetworkService.notifyGraphChanged()
		local okF, StreetFurnitureService = pcall(function()
			return require(script.Parent.StreetFurnitureService)
		end)
		if okF and StreetFurnitureService then
			StreetFurnitureService.markDirty()
		end
	end

	return { ok = true, message = "Road removed", money = EconomyService.getMoney() }
end

function RoadService.removeRoad(x: number, z: number, doRefund: boolean): Types.ActionResult
	return removeRoadInternal(x, z, doRefund, false)
end

function RoadService.getAllRoadCells(): { Types.GridCoord }
	local list = {}
	for key in roadParts do
		local x, z = GridUtil.parseKey(key)
		table.insert(list, { x = x, z = z })
	end
	return list
end

function RoadService.getRoadCount(): number
	local n = 0
	for _ in roadParts do
		n += 1
	end
	return n
end

function RoadService.getMaintenanceTotal(): number
	local sum = 0
	for _, meta in roadMeta do
		local def = RoadCatalog.get(meta.roadType)
		sum += def.maintenancePerCell
	end
	-- Fallback for roads without meta
	for key in roadParts do
		if not roadMeta[key] then
			sum += Config.ROAD_MAINTENANCE_PER_CELL
		end
	end
	return sum
end

function RoadService.getCapacity(x: number, z: number): number
	local def = RoadCatalog.get(getMeta(GridUtil.cellKey(x, z)).roadType)
	return def.capacity
end

function RoadService.getSpeedLimit(x: number, z: number): number
	local def = RoadCatalog.get(getMeta(GridUtil.cellKey(x, z)).roadType)
	return def.speedLimit
end

function RoadService.exportRoads(): {
	{
		x: number,
		z: number,
		roadType: string?,
		elevation: number?,
		oneWayDx: number?,
		oneWayDz: number?,
	}
}
	local list = {}
	for key in roadParts do
		local x, z = GridUtil.parseKey(key)
		local meta = getMeta(key)
		table.insert(list, {
			x = x,
			z = z,
			roadType = meta.roadType,
			elevation = meta.elevation,
			oneWayDx = meta.oneWayDx,
			oneWayDz = meta.oneWayDz,
		})
	end
	return list
end

function RoadService.restoreRoads(cells: { any })
	for _, cell in cells do
		local x, z = math.floor(cell.x), math.floor(cell.z)
		if GridUtil.inBounds(x, z) and not GridService.hasRoad(x, z) then
			local rType = if typeof(cell.roadType) == "string" then cell.roadType else RoadCatalog.DEFAULT
			local elev = if typeof(cell.elevation) == "number" then cell.elevation else 0
			local odx = if typeof(cell.oneWayDx) == "number" then cell.oneWayDx else 0
			local odz = if typeof(cell.oneWayDz) == "number" then cell.oneWayDz else 0
			placeSingleRoad(x, z, rType, odx, odz, elev)
		end
	end
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
end

function RoadService.clearAll()
	local removedCells: { Types.GridCoord } = {}
	for key in roadParts do
		local x, z = GridUtil.parseKey(key)
		table.insert(removedCells, { x = x, z = z })
	end
	if #removedCells == 0 then
		return
	end
	for _, cell in removedCells do
		removeRoadInternal(cell.x, cell.z, false, true)
	end
	local BuildingService = require(script.Parent.BuildingService)
	BuildingService.refreshNearbyStatuses(removedCells)
	local TransitService = require(script.Parent.TransitService)
	TransitService.onRoadChanged()
	local RoadNetworkService = require(script.Parent.RoadNetworkService)
	RoadNetworkService.notifyGraphChanged()
	local okF, StreetFurnitureService = pcall(function()
		return require(script.Parent.StreetFurnitureService)
	end)
	if okF and StreetFurnitureService then
		StreetFurnitureService.markDirty()
	end
end

return RoadService
