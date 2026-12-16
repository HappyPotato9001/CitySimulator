--!strict
--[[
	Procedural 3D architectural models for power lines, pipes, power plants,
	substations, water towers, pump stations, sewage outlets, and reclamation plants.
	All pure Part geometry sized to PlayerScaleRules — zero external asset IDs.
]]

local okScale, PlayerScaleRules = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.PlayerScaleRules)
end)

local DOOR_W = if okScale
		and typeof(PlayerScaleRules) == "table"
		and typeof(PlayerScaleRules.DOOR_WIDTH) == "number"
	then PlayerScaleRules.DOOR_WIDTH
	else 3.0
local DOOR_H = if okScale
		and typeof(PlayerScaleRules) == "table"
		and typeof(PlayerScaleRules.DOOR_HEIGHT) == "number"
	then PlayerScaleRules.DOOR_HEIGHT
	else 4.8
local RAIL_H = if okScale
		and typeof(PlayerScaleRules) == "table"
		and typeof(PlayerScaleRules.RAILING_HEIGHT) == "number"
	then PlayerScaleRules.RAILING_HEIGHT
	else 2.0

local UtilityVisualKit = {}

export type Neighbors = {
	n: boolean,
	s: boolean,
	e: boolean,
	w: boolean,
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	opts: { collide: boolean?, shape: Enum.PartType?, transparency: number?, castShadow: boolean? }?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = if opts and opts.collide ~= nil then opts.collide else false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = if opts and opts.castShadow ~= nil then opts.castShadow else true
	p.Material = material
	p.Color = color
	p.Transparency = if opts and opts.transparency then opts.transparency else 0
	if opts and opts.shape then
		p.Shape = opts.shape
	end
	p.Size = size
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeCylinderY(
	parent: Instance,
	name: string,
	pos: Vector3,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	opts: { collide: boolean?, transparency: number?, castShadow: boolean? }?
): Part
	return makePart(
		parent,
		name,
		Vector3.new(height, diameter, diameter),
		CFrame.new(pos) * CFrame.Angles(0, 0, math.pi * 0.5),
		color,
		material,
		{
			collide = if opts then opts.collide else nil,
			shape = Enum.PartType.Cylinder,
			transparency = if opts then opts.transparency else nil,
			castShadow = if opts then opts.castShadow else nil,
		}
	)
end

local function addFlangedPipe(
	parent: Instance,
	name: string,
	p1: Vector3,
	p2: Vector3,
	diameter: number,
	color: Color3,
	flangeColor: Color3?
)
	local delta = p2 - p1
	local len = delta.Magnitude
	if len < 0.05 then
		return
	end
	local mid = (p1 + p2) * 0.5
	local look = CFrame.lookAt(mid, p2) * CFrame.Angles(0, math.pi * 0.5, 0)
	makePart(parent, name, Vector3.new(len, diameter, diameter), look, color, Enum.Material.Metal, {
		shape = Enum.PartType.Cylinder,
		castShadow = false,
	})
	if len > 1.2 then
		local fColor = flangeColor or Color3.fromRGB(54, 62, 72)
		for _, frac in { 0.12, 0.88 } do
			local fPos = p1:Lerp(p2, frac)
			local fCf = CFrame.lookAt(fPos, p2) * CFrame.Angles(0, math.pi * 0.5, 0)
			makePart(
				parent,
				name .. "Flange",
				Vector3.new(0.24, diameter * 1.38, diameter * 1.38),
				fCf,
				fColor,
				Enum.Material.Metal,
				{ shape = Enum.PartType.Cylinder, castShadow = false }
			)
		end
	end
end

local function addSmokeEmitter(parentPart: BasePart, color: Color3, opacity: number, riseVelocity: number, size: number)
	pcall(function()
		local smoke = Instance.new("Smoke")
		smoke.Color = color
		smoke.Opacity = opacity
		smoke.RiseVelocity = riseVelocity
		smoke.Size = size
		smoke.Parent = parentPart
	end)
end

local function addDoorway(
	parent: Instance,
	originCf: CFrame,
	doorW: number,
	doorH: number,
	doorColor: Color3,
	frameColor: Color3
)
	-- Local +Z is outward from facade; originCf.Position sits flush at wall base (top of slab)
	makePart(
		parent,
		"DoorThreshold",
		Vector3.new(doorW + 0.9, 0.24, 1.3),
		originCf * CFrame.new(0, 0.12, 0.55),
		Color3.fromRGB(142, 146, 152),
		Enum.Material.Concrete,
		{ collide = true, castShadow = false }
	)
	makePart(
		parent,
		"DoorFrame",
		Vector3.new(doorW + 0.42, doorH + 0.22, 0.28),
		originCf * CFrame.new(0, (doorH + 0.22) * 0.5, 0.08),
		frameColor,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makePart(
		parent,
		"EntranceDoor",
		Vector3.new(doorW, doorH, 0.18),
		originCf * CFrame.new(0, doorH * 0.5, 0.16),
		doorColor,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makePart(
		parent,
		"DoorHandle",
		Vector3.new(0.14, 0.55, 0.16),
		originCf * CFrame.new(doorW * 0.34, doorH * 0.46, 0.28),
		Color3.fromRGB(218, 222, 228),
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makePart(
		parent,
		"DoorCanopy",
		Vector3.new(doorW + 1.2, 0.2, 1.6),
		originCf * CFrame.new(0, doorH + 0.36, 0.72),
		frameColor,
		Enum.Material.Metal
	)
end

local function addWindowRow(
	parent: Instance,
	centerCf: CFrame,
	width: number,
	height: number,
	panes: number,
	lit: boolean
)
	local mullion = Color3.fromRGB(48, 56, 66)
	makePart(
		parent,
		"WindowFrame",
		Vector3.new(width + 0.28, height + 0.28, 0.18),
		centerCf,
		mullion,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	local glassColor = if lit then Color3.fromRGB(255, 226, 164) else Color3.fromRGB(98, 134, 162)
	local glassMat = if lit then Enum.Material.Neon else Enum.Material.Glass
	local paneW = (width - 0.14 * math.max(0, panes - 1)) / panes
	for i = 1, panes do
		local xOff = -width * 0.5 + paneW * (i - 0.5) + 0.14 * (i - 1)
		makePart(
			parent,
			"CityWindowGlow",
			Vector3.new(paneW, height, 0.12),
			centerCf * CFrame.new(xOff, 0, 0.05),
			glassColor,
			glassMat,
			{ castShadow = false }
		)
	end
end

local function addPerimeterFence(
	parent: Instance,
	gx: number,
	topY: number,
	gz: number,
	halfW: number,
	halfD: number,
	fenceH: number,
	gateW: number
)
	local postColor = Color3.fromRGB(94, 102, 112)
	local railColor = Color3.fromRGB(132, 140, 150)

	local function buildSpan(p1: Vector3, p2: Vector3)
		local seg = p2 - p1
		local len = seg.Magnitude
		if len < 0.8 then
			return
		end
		local mid = (p1 + p2) * 0.5
		local orient = CFrame.lookAt(mid, p2)
		for _, ry in { fenceH * 0.38, fenceH * 0.88 } do
			makePart(
				parent,
				"PerimeterFence",
				Vector3.new(0.14, 0.14, len),
				orient + Vector3.new(0, ry, 0),
				railColor,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		local steps = math.max(2, math.floor(len / 4.2))
		for i = 0, steps do
			local p = p1:Lerp(p2, i / steps)
			makePart(
				parent,
				"FencePost",
				Vector3.new(0.22, fenceH, 0.22),
				CFrame.new(p.X, topY + fenceH * 0.5, p.Z),
				postColor,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
	end

	-- Back, left, right, and split front edge leaving a vehicle/pedestrian gate
	buildSpan(Vector3.new(gx - halfW, topY, gz - halfD), Vector3.new(gx + halfW, topY, gz - halfD))
	buildSpan(Vector3.new(gx - halfW, topY, gz - halfD), Vector3.new(gx - halfW, topY, gz + halfD))
	buildSpan(Vector3.new(gx + halfW, topY, gz - halfD), Vector3.new(gx + halfW, topY, gz + halfD))
	buildSpan(Vector3.new(gx - halfW, topY, gz + halfD), Vector3.new(gx - gateW * 0.5, topY, gz + halfD))
	buildSpan(Vector3.new(gx + gateW * 0.5, topY, gz + halfD), Vector3.new(gx + halfW, topY, gz + halfD))
end

local function addRailingRun(parent: Instance, p1: Vector3, p2: Vector3, height: number, color: Color3, name: string)
	local delta = p2 - p1
	local len = delta.Magnitude
	if len < 0.3 then
		return
	end
	local mid = (p1 + p2) * 0.5
	local orient = CFrame.lookAt(mid, p2)
	for _, yFrac in { 0.5, 0.96 } do
		makePart(
			parent,
			name,
			Vector3.new(0.12, 0.12, len),
			orient + Vector3.new(0, height * yFrac, 0),
			color,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
	local posts = math.max(2, math.floor(len / 2.6))
	for i = 0, posts do
		local p = p1:Lerp(p2, i / posts)
		makePart(
			parent,
			name .. "Post",
			Vector3.new(0.14, height, 0.14),
			CFrame.new(p.X, p.Y + height * 0.5, p.Z),
			color,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
end

function UtilityVisualKit.buildConduitVisual(
	kind: string,
	worldCenter: Vector3,
	gridSize: number,
	neighbors: Neighbors
): Model
	local model = Instance.new("Model")
	model.Name = "ConduitVisual"

	local half = gridSize * 0.5
	local gx, gy, gz = worldCenter.X, worldCenter.Y, worldCenter.Z

	if kind == "Power" then
		local darkSteel = Color3.fromRGB(68, 76, 86)
		local lightSteel = Color3.fromRGB(112, 122, 134)
		local porcelain = Color3.fromRGB(230, 234, 240)
		local wireDark = Color3.fromRGB(36, 42, 48)
		local concrete = Color3.fromRGB(142, 146, 150)

		makePart(
			model,
			"PylonPlinth",
			Vector3.new(3.4, 0.35, 3.4),
			CFrame.new(gx, gy + 0.175, gz),
			concrete,
			Enum.Material.Concrete,
			{ collide = true, castShadow = false }
		)
		local towerH = 14.5
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local legPos = Vector3.new(gx + sx * 0.72, gy + towerH * 0.5, gz + sz * 0.72)
				local legCf = CFrame.new(legPos) * CFrame.Angles(sz * 0.055, 0, -sx * 0.055)
				makePart(
					model,
					"PylonLeg",
					Vector3.new(0.28, towerH, 0.28),
					legCf,
					darkSteel,
					Enum.Material.Metal,
					{ collide = false }
				)
			end
		end
		makePart(
			model,
			"PylonBrace",
			Vector3.new(1.45, 0.28, 1.45),
			CFrame.new(gx, gy + 5.8, gz),
			lightSteel,
			Enum.Material.Metal,
			{ castShadow = false }
		)
		makePart(
			model,
			"PylonPeak",
			Vector3.new(0.45, 2.2, 0.45),
			CFrame.new(gx, gy + towerH + 0.8, gz),
			lightSteel,
			Enum.Material.Metal
		)

		local alongZ = neighbors.n or neighbors.s or not (neighbors.e or neighbors.w)
		local armAxisX = alongZ
		for _, armY in { gy + 10.6, gy + 13.6 } do
			local spanW = if armY > gy + 12 then 5.2 else 6.8
			makePart(
				model,
				"PylonCrossarm",
				if armAxisX then Vector3.new(spanW, 0.32, 0.38) else Vector3.new(0.38, 0.32, spanW),
				CFrame.new(gx, armY, gz),
				lightSteel,
				Enum.Material.Metal
			)
			for _, side in { -1, 1 } do
				local endOff = side * (spanW * 0.42)
				local wireAnchor = if armAxisX
					then Vector3.new(gx + endOff, armY - 0.55, gz)
					else Vector3.new(gx, armY - 0.55, gz + endOff)
				makeCylinderY(
					model,
					"Insulator",
					wireAnchor + Vector3.new(0, 0.26, 0),
					0.72,
					0.32,
					porcelain,
					Enum.Material.SmoothPlastic,
					{ castShadow = false }
				)
				if neighbors.n then
					makePart(
						model,
						"ConductorWire",
						Vector3.new(0.08, 0.08, half),
						CFrame.new(wireAnchor + Vector3.new(0, 0, -half * 0.5)),
						wireDark,
						Enum.Material.Metal,
						{ castShadow = false }
					)
				end
				if neighbors.s then
					makePart(
						model,
						"ConductorWire",
						Vector3.new(0.08, 0.08, half),
						CFrame.new(wireAnchor + Vector3.new(0, 0, half * 0.5)),
						wireDark,
						Enum.Material.Metal,
						{ castShadow = false }
					)
				end
				if neighbors.w then
					makePart(
						model,
						"ConductorWire",
						Vector3.new(half, 0.08, 0.08),
						CFrame.new(wireAnchor + Vector3.new(-half * 0.5, 0, 0)),
						wireDark,
						Enum.Material.Metal,
						{ castShadow = false }
					)
				end
				if neighbors.e then
					makePart(
						model,
						"ConductorWire",
						Vector3.new(half, 0.08, 0.08),
						CFrame.new(wireAnchor + Vector3.new(half * 0.5, 0, 0)),
						wireDark,
						Enum.Material.Metal,
						{ castShadow = false }
					)
				end
			end
		end
	elseif kind == "Water" then
		local pipeBlue = Color3.fromRGB(48, 138, 214)
		local ironDark = Color3.fromRGB(60, 72, 86)
		local valveRed = Color3.fromRGB(205, 58, 52)
		local pipeY = gy + 0.72

		makePart(
			model,
			"PipeSaddle",
			Vector3.new(2.2, 0.36, 2.2),
			CFrame.new(gx, gy + 0.18, gz),
			ironDark,
			Enum.Material.Concrete,
			{ castShadow = false }
		)
		makeCylinderY(model, "WaterPipeMain", Vector3.new(gx, pipeY, gz), 1.35, 1.55, ironDark, Enum.Material.Metal)
		makeCylinderY(
			model,
			"ValveStem",
			Vector3.new(gx, pipeY + 0.92, gz),
			0.55,
			0.22,
			ironDark,
			Enum.Material.Metal,
			{ castShadow = false }
		)
		makeCylinderY(
			model,
			"ValveHub",
			Vector3.new(gx, pipeY + 1.24, gz),
			0.16,
			0.95,
			valveRed,
			Enum.Material.Metal,
			{ castShadow = false }
		)

		local anyDir = neighbors.n or neighbors.s or neighbors.e or neighbors.w
		local function addBranch(dx: number, dz: number)
			local pos = Vector3.new(gx + dx * (half * 0.5), pipeY, gz + dz * (half * 0.5))
			local cf = if dz ~= 0 then CFrame.new(pos) * CFrame.Angles(0, math.pi * 0.5, 0) else CFrame.new(pos)
			makePart(
				model,
				"WaterPipeBranch",
				Vector3.new(half, 1.05, 1.05),
				cf,
				pipeBlue,
				Enum.Material.Metal,
				{ shape = Enum.PartType.Cylinder }
			)
		end
		if neighbors.n then
			addBranch(0, -1)
		end
		if neighbors.s then
			addBranch(0, 1)
		end
		if neighbors.e then
			addBranch(1, 0)
		end
		if neighbors.w then
			addBranch(-1, 0)
		end
		if not anyDir then
			addBranch(0, -1)
			addBranch(0, 1)
		end
	else
		local sewerDark = Color3.fromRGB(98, 86, 72)
		local concreteRim = Color3.fromRGB(132, 134, 130)
		local ironLid = Color3.fromRGB(70, 74, 78)
		local pipeY = gy + 0.62

		makeCylinderY(
			model,
			"SewagePipeMain",
			Vector3.new(gx, pipeY, gz),
			1.1,
			2.4,
			concreteRim,
			Enum.Material.Concrete
		)
		makeCylinderY(
			model,
			"ManholeCover",
			Vector3.new(gx, pipeY + 0.62, gz),
			0.18,
			1.95,
			ironLid,
			Enum.Material.Metal,
			{ castShadow = false }
		)

		local anyDir = neighbors.n or neighbors.s or neighbors.e or neighbors.w
		local function addBranch(dx: number, dz: number)
			local pos = Vector3.new(gx + dx * (half * 0.5), pipeY, gz + dz * (half * 0.5))
			local cf = if dz ~= 0 then CFrame.new(pos) * CFrame.Angles(0, math.pi * 0.5, 0) else CFrame.new(pos)
			makePart(
				model,
				"SewagePipeBranch",
				Vector3.new(half, 1.25, 1.25),
				cf,
				sewerDark,
				Enum.Material.Concrete,
				{ shape = Enum.PartType.Cylinder }
			)
		end
		if neighbors.n then
			addBranch(0, -1)
		end
		if neighbors.s then
			addBranch(0, 1)
		end
		if neighbors.e then
			addBranch(1, 0)
		end
		if neighbors.w then
			addBranch(-1, 0)
		end
		if not anyDir then
			addBranch(0, -1)
			addBranch(0, 1)
		end
	end

	return model
end

function UtilityVisualKit.buildFacilityVisual(
	kind: string,
	groundCenter: Vector3,
	sizeCells: number,
	gridSize: number
): Model
	local model = Instance.new("Model")
	model.Name = "FacilityVisual_" .. kind

	local span = gridSize * math.max(1, sizeCells) * 0.9
	local halfSpan = span * 0.5
	local gx, gy, gz = groundCenter.X, groundCenter.Y, groundCenter.Z
	local slabH = 0.45
	local deckY = gy + slabH

	local concrete = Color3.fromRGB(160, 164, 168)
	local darkConcrete = Color3.fromRGB(88, 94, 100)
	local trimStone = Color3.fromRGB(198, 194, 184)
	local steel = Color3.fromRGB(68, 76, 86)
	local galvSteel = Color3.fromRGB(142, 150, 160)
	local brick = Color3.fromRGB(154, 84, 66)
	local slateRoof = Color3.fromRGB(58, 66, 76)
	local redBand = Color3.fromRGB(198, 56, 48)
	local safetyYellow = Color3.fromRGB(235, 192, 52)
	local whiteMat = Color3.fromRGB(236, 238, 242)
	local waterBlue = Color3.fromRGB(48, 138, 214)
	local copperWire = Color3.fromRGB(172, 112, 68)

	-- Shared concrete foundation compound slab
	makePart(
		model,
		"CompoundSlab",
		Vector3.new(span, slabH, span),
		CFrame.new(gx, gy + slabH * 0.5, gz),
		darkConcrete,
		Enum.Material.Concrete,
		{ collide = true, castShadow = false }
	)

	if kind == "SmallPowerPlant" then
		-- 1x1 Gas-Turbine Generator Station: fenced compound, ribbed turbine hall, human doorway,
		-- twin striped exhaust stacks with breech ducts + wisps, and radiator transformer bank.
		addPerimeterFence(model, gx, deckY, gz, halfSpan - 0.35, halfSpan - 0.35, 2.5, 4.4)

		local hallW, hallH, hallD = 7.4, 6.2, 8.8
		local hallX, hallZ = gx - 2.1, gz - 0.4
		makePart(
			model,
			"TurbineHall",
			Vector3.new(hallW, hallH, hallD),
			CFrame.new(hallX, deckY + hallH * 0.5, hallZ),
			Color3.fromRGB(184, 168, 136),
			Enum.Material.Concrete,
			{ collide = true }
		)
		-- Base plinth trim & structural vertical ribs along side walls
		makePart(
			model,
			"HallPlinth",
			Vector3.new(hallW + 0.32, 0.75, hallD + 0.32),
			CFrame.new(hallX, deckY + 0.375, hallZ),
			concrete,
			Enum.Material.Concrete,
			{ castShadow = false }
		)
		for _, rz in { -3.2, 0, 3.2 } do
			makePart(
				model,
				"StructuralRib",
				Vector3.new(hallW + 0.36, hallH, 0.42),
				CFrame.new(hallX, deckY + hallH * 0.5, hallZ + rz),
				steel,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		-- Roof deck, clerestory monitor & rooftop HVAC condenser
		makePart(
			model,
			"RoofCap",
			Vector3.new(hallW + 0.5, 0.45, hallD + 0.5),
			CFrame.new(hallX, deckY + hallH + 0.225, hallZ),
			slateRoof,
			Enum.Material.Slate
		)
		makePart(
			model,
			"Clerestory",
			Vector3.new(hallW * 0.65, 1.3, hallD * 0.68),
			CFrame.new(hallX, deckY + hallH + 1.05, hallZ),
			steel,
			Enum.Material.Metal
		)
		makePart(
			model,
			"RoofHVAC",
			Vector3.new(1.8, 0.95, 1.6),
			CFrame.new(hallX, deckY + hallH + 2.15, hallZ - 1.6),
			galvSteel,
			Enum.Material.Metal
		)
		-- Human-scaled entrance door & control room window gallery on +Z facade
		addDoorway(
			model,
			CFrame.new(hallX - 1.6, deckY, hallZ + hallD * 0.5),
			DOOR_W,
			DOOR_H,
			Color3.fromRGB(76, 94, 114),
			steel
		)
		addWindowRow(model, CFrame.new(hallX + 1.8, deckY + 3.4, hallZ + hallD * 0.5 + 0.08), 2.8, 1.45, 2, true)

		-- Twin red/white striped exhaust stacks with angled steel breech ducts
		for _, dz in { -2.4, 2.4 } do
			local sx, sz = gx + 3.6, gz + dz
			addFlangedPipe(
				model,
				"ExhaustDuct",
				Vector3.new(hallX + hallW * 0.48, deckY + 3.8, hallZ + dz * 0.85),
				Vector3.new(sx - 0.5, deckY + 2.4, sz),
				1.05,
				steel,
				steel
			)
			local stack = makeCylinderY(
				model,
				"Smokestack",
				Vector3.new(sx, deckY + 6.6, sz),
				13.2,
				1.65,
				concrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
			makeCylinderY(
				model,
				"StackBandRed",
				Vector3.new(sx, deckY + 11.4, sz),
				1.5,
				1.76,
				redBand,
				Enum.Material.SmoothPlastic
			)
			makeCylinderY(
				model,
				"StackBandWhite",
				Vector3.new(sx, deckY + 9.9, sz),
				1.15,
				1.73,
				whiteMat,
				Enum.Material.SmoothPlastic
			)
			addSmokeEmitter(stack, Color3.fromRGB(224, 228, 234), 0.18, 4.5, 2.4)
		end

		-- Step-up radiator transformer yard & porcelain insulators
		local tx, tz = gx + 3.8, gz
		makePart(
			model,
			"TransformerBank",
			Vector3.new(2.8, 2.45, 2.3),
			CFrame.new(tx, deckY + 1.225, tz),
			steel,
			Enum.Material.Metal,
			{ collide = true }
		)
		for _, fz in { -0.7, 0, 0.7 } do
			makePart(
				model,
				"RadiatorFin",
				Vector3.new(3.15, 1.85, 0.16),
				CFrame.new(tx, deckY + 1.2, tz + fz),
				galvSteel,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		for _, ix in { -0.65, 0, 0.65 } do
			makeCylinderY(
				model,
				"Insulator",
				Vector3.new(tx + ix, deckY + 2.95, tz),
				0.92,
				0.34,
				whiteMat,
				Enum.Material.SmoothPlastic,
				{ castShadow = false }
			)
		end
	elseif kind == "LargePowerPlant" then
		-- 2x2 Industrial Power Station: gated fence campus, gatehouse, twin hyperbolic cooling towers on stilts,
		-- overhead steam manifold pipes, fuel bunker & conveyor, turbine hall, tall striped stacks & switchyard.
		addPerimeterFence(model, gx, deckY, gz, halfSpan - 0.45, halfSpan - 0.45, 2.8, 5.8)

		-- Entry Gatehouse near front (+Z) entrance
		local ghW, ghH, ghD = 4.4, 5.4, 4.0
		local ghX, ghZ = gx - 5.6, gz + halfSpan - 3.2
		makePart(
			model,
			"Gatehouse",
			Vector3.new(ghW, ghH, ghD),
			CFrame.new(ghX, deckY + ghH * 0.5, ghZ),
			concrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		makePart(
			model,
			"GatehouseRoof",
			Vector3.new(ghW + 0.5, 0.4, ghD + 0.5),
			CFrame.new(ghX, deckY + ghH + 0.2, ghZ),
			slateRoof,
			Enum.Material.Slate
		)
		addDoorway(model, CFrame.new(ghX, deckY, ghZ + ghD * 0.5), DOOR_W, DOOR_H, Color3.fromRGB(68, 92, 118), steel)

		-- Twin stepped hyperbolic cooling towers raised on concrete basins & V-struts
		for _, sz in { -6.8, 6.8 } do
			local tx, tz = gx - 6.8, gz + sz
			makeCylinderY(
				model,
				"CoolingBasin",
				Vector3.new(tx, deckY + 0.45, tz),
				0.9,
				9.8,
				darkConcrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
			for s = 0, 5 do
				local ang = s * math.pi / 3
				local sx = tx + math.cos(ang) * 4.1
				local szPos = tz + math.sin(ang) * 4.1
				makePart(
					model,
					"CoolingStrut",
					Vector3.new(0.48, 2.6, 0.48),
					CFrame.lookAt(Vector3.new(sx, deckY + 1.4, szPos), Vector3.new(tx, deckY + 3.2, tz))
						* CFrame.Angles(math.pi * 0.36, 0, 0),
					concrete,
					Enum.Material.Concrete
				)
			end
			makeCylinderY(
				model,
				"CoolingTower",
				Vector3.new(tx, deckY + 5.6, tz),
				7.6,
				9.2,
				concrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
			makeCylinderY(
				model,
				"CoolingTowerMid",
				Vector3.new(tx, deckY + 11.4, tz),
				5.2,
				7.2,
				concrete,
				Enum.Material.Concrete
			)
			local towerTop = makeCylinderY(
				model,
				"CoolingTowerRim",
				Vector3.new(tx, deckY + 15.2, tz),
				3.4,
				8.0,
				Color3.fromRGB(174, 178, 184),
				Enum.Material.Concrete
			)
			addSmokeEmitter(towerTop, Color3.fromRGB(246, 248, 252), 0.3, 6.5, 5.2)
			local steam = makePart(
				model,
				"SteamPlume",
				Vector3.new(5.6, 3.2, 5.6),
				CFrame.new(tx, deckY + 18.0, tz),
				Color3.fromRGB(240, 244, 248),
				Enum.Material.SmoothPlastic,
				{ shape = Enum.PartType.Ball, transparency = 0.55, castShadow = false }
			)
			steam.Transparency = 0.55
		end

		-- Main Turbine Hall with architectural ribs, clerestory monitors & human doorway
		local thW, thH, thD = 9.8, 9.0, 17.6
		local thX, thZ = gx + 2.4, gz
		makePart(
			model,
			"TurbineHall",
			Vector3.new(thW, thH, thD),
			CFrame.new(thX, deckY + thH * 0.5, thZ),
			Color3.fromRGB(156, 142, 118),
			Enum.Material.Concrete,
			{ collide = true }
		)
		for _, rz in { -6.6, -2.2, 2.2, 6.6 } do
			makePart(
				model,
				"HallPilaster",
				Vector3.new(thW + 0.45, thH, 0.55),
				CFrame.new(thX, deckY + thH * 0.5, thZ + rz),
				steel,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		makePart(
			model,
			"TurbineRoof",
			Vector3.new(thW + 0.6, 0.55, thD + 0.6),
			CFrame.new(thX, deckY + thH + 0.275, thZ),
			slateRoof,
			Enum.Material.Slate
		)
		for _, mz in { -4.4, 4.4 } do
			makePart(
				model,
				"RoofMonitor",
				Vector3.new(thW * 0.62, 1.75, 5.8),
				CFrame.new(thX, deckY + thH + 1.35, thZ + mz),
				steel,
				Enum.Material.Metal
			)
		end
		addDoorway(
			model,
			CFrame.new(thX - 2.4, deckY, thZ + thD * 0.5),
			DOOR_W,
			DOOR_H,
			Color3.fromRGB(68, 92, 118),
			steel
		)
		addWindowRow(model, CFrame.new(thX + 1.8, deckY + 4.4, thZ + thD * 0.5 + 0.08), 4.0, 1.8, 3, true)
		addWindowRow(
			model,
			CFrame.new(thX + thW * 0.5 + 0.08, deckY + 5.6, thZ) * CFrame.Angles(0, math.pi * 0.5, 0),
			11.0,
			2.0,
			4,
			true
		)

		-- Overhead steam collector pipes connecting TurbineHall to both CoolingTowers
		for _, sz in { -6.8, 6.8 } do
			addFlangedPipe(
				model,
				"SteamPipe",
				Vector3.new(thX - thW * 0.5, deckY + 6.4, gz + sz),
				Vector3.new(gx - 2.4, deckY + 5.4, gz + sz),
				1.35,
				galvSteel,
				steel
			)
		end

		-- Concrete Fuel Bunker & inclined covered FuelConveyor into TurbineHall
		local fbX, fbZ = gx - 7.8, gz
		makePart(
			model,
			"FuelBunker",
			Vector3.new(5.6, 4.2, 4.4),
			CFrame.new(fbX, deckY + 2.1, fbZ),
			darkConcrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		makePart(
			model,
			"FuelConveyor",
			Vector3.new(6.8, 1.35, 1.65),
			CFrame.new(gx - 4.0, deckY + 4.8, fbZ) * CFrame.Angles(0, 0, 0.36),
			steel,
			Enum.Material.Metal
		)

		-- Twin tall aviation-striped smokestacks + 3-transformer Switchyard
		for _, sz in { -5.4, 5.4 } do
			local sx = gx + 10.6
			local st = makeCylinderY(
				model,
				"Smokestack",
				Vector3.new(sx, deckY + 11.0, gz + sz),
				22.0,
				2.3,
				concrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
			makeCylinderY(
				model,
				"StackBandRed",
				Vector3.new(sx, deckY + 19.8, gz + sz),
				2.2,
				2.44,
				redBand,
				Enum.Material.SmoothPlastic
			)
			makeCylinderY(
				model,
				"StackBeacon",
				Vector3.new(sx, deckY + 22.3, gz + sz),
				0.75,
				1.15,
				redBand,
				Enum.Material.Neon
			)
			addSmokeEmitter(st, Color3.fromRGB(205, 210, 218), 0.22, 6.0, 3.2)
		end
		makePart(
			model,
			"SwitchyardGantry",
			Vector3.new(1.1, 5.4, 12.6),
			CFrame.new(gx + 11.4, deckY + 3.2, gz),
			steel,
			Enum.Material.Metal
		)
		for _, tz in { -2.8, 0, 2.8 } do
			makePart(
				model,
				"SwitchyardTransformer",
				Vector3.new(2.4, 2.6, 2.0),
				CFrame.new(gx + 10.8, deckY + 1.3, gz + tz),
				steel,
				Enum.Material.Metal
			)
		end
	elseif kind == "Substation" then
		-- 1x1 High-Voltage Switchyard: gravel yard, perimeter fence, dual oil-conservator transformer banks,
		-- 3 SF6 circuit breakers, twin H-frame gantries + copper busbars, and walk-in relay control house.
		makePart(
			model,
			"CrushedGravel",
			Vector3.new(span - 0.9, 0.14, span - 0.9),
			CFrame.new(gx, deckY + 0.07, gz),
			Color3.fromRGB(130, 134, 138),
			Enum.Material.Pebble,
			{ castShadow = false }
		)
		addPerimeterFence(model, gx, deckY, gz, halfSpan - 0.35, halfSpan - 0.35, 2.6, 4.2)

		-- Dual step-down TransformerBanks with cooling fins, oil conservator drums & triple insulators
		for _, sx in { -3.2, 2.8 } do
			local tx, tz = gx + sx, gz - 2.6
			makePart(
				model,
				"TransformerPad",
				Vector3.new(4.0, 0.28, 4.8),
				CFrame.new(tx, deckY + 0.14, tz),
				concrete,
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			makePart(
				model,
				"TransformerBank",
				Vector3.new(3.2, 3.2, 3.8),
				CFrame.new(tx, deckY + 1.88, tz),
				Color3.fromRGB(86, 98, 110),
				Enum.Material.Metal,
				{ collide = true }
			)
			for _, fz in { -1.1, 0, 1.1 } do
				makePart(
					model,
					"RadiatorFin",
					Vector3.new(3.75, 2.35, 0.18),
					CFrame.new(tx, deckY + 1.85, tz + fz),
					galvSteel,
					Enum.Material.Metal,
					{ castShadow = false }
				)
			end
			-- Cylindrical oil conservator tank mounted above transformer
			makePart(
				model,
				"OilConservator",
				Vector3.new(2.8, 0.85, 0.85),
				CFrame.new(tx, deckY + 4.0, tz + 1.15) * CFrame.Angles(0, math.pi * 0.5, 0),
				steel,
				Enum.Material.Metal,
				{ shape = Enum.PartType.Cylinder }
			)
			for _, ix in { -0.95, 0, 0.95 } do
				makeCylinderY(
					model,
					"InsulatorStack",
					Vector3.new(tx + ix, deckY + 4.25, tz - 0.55),
					1.45,
					0.42,
					whiteMat,
					Enum.Material.SmoothPlastic,
					{ castShadow = false }
				)
			end
		end

		-- Three cylindrical high-voltage circuit breakers & overhead H-frame gantry + busbar conductors
		for _, bx in { -2.4, 0, 2.4 } do
			makeCylinderY(
				model,
				"CircuitBreaker",
				Vector3.new(gx + bx, deckY + 1.7, gz + 0.9),
				2.4,
				0.72,
				galvSteel,
				Enum.Material.Metal
			)
			makeCylinderY(
				model,
				"BreakerHead",
				Vector3.new(gx + bx, deckY + 3.2, gz + 0.9),
				0.95,
				0.44,
				whiteMat,
				Enum.Material.SmoothPlastic,
				{ castShadow = false }
			)
			makePart(
				model,
				"BusbarConductor",
				Vector3.new(0.14, 0.14, 7.6),
				CFrame.new(gx + bx, deckY + 6.95, gz - 0.6),
				copperWire,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end

		for _, gzRow in { -5.1, 2.2 } do
			for _, px in { -4.6, 4.6 } do
				makePart(
					model,
					"GantryPost",
					Vector3.new(0.55, 7.4, 0.55),
					CFrame.new(gx + px, deckY + 3.7, gz + gzRow),
					steel,
					Enum.Material.Metal
				)
			end
			makePart(
				model,
				"BusbarGantry",
				Vector3.new(10.0, 0.5, 0.6),
				CFrame.new(gx, deckY + 7.25, gz + gzRow),
				steel,
				Enum.Material.Metal
			)
		end

		-- Walk-in concrete Relay Control Kiosk sized cleanly for human EntranceDoor
		local rkX, rkZ = gx - 3.6, gz + 4.3
		makePart(
			model,
			"RelayKiosk",
			Vector3.new(4.4, 5.4, 3.2),
			CFrame.new(rkX, deckY + 2.7, rkZ),
			concrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		makePart(
			model,
			"RelayRoof",
			Vector3.new(4.75, 0.35, 3.55),
			CFrame.new(rkX, deckY + 5.55, rkZ),
			slateRoof,
			Enum.Material.Slate
		)
		addDoorway(model, CFrame.new(rkX, deckY, rkZ + 1.6), DOOR_W, DOOR_H, Color3.fromRGB(72, 96, 120), steel)
		makePart(
			model,
			"StatusBeacon",
			Vector3.new(0.5, 0.5, 0.5),
			CFrame.new(rkX + 1.6, deckY + 5.95, rkZ - 0.8),
			Color3.fromRGB(72, 224, 128),
			Enum.Material.Neon
		)
	elseif kind == "WaterTower" then
		-- 1x1 Municipal Water Tower: safety bollard apron, brick base ValveShed with human doorway,
		-- 4 braced steel legs, access ladder, catwalk grating & safety rail, painted tank, cupola & beacon.
		for _, bx in { -4.2, 4.2 } do
			makeCylinderY(
				model,
				"SafetyBollard",
				Vector3.new(gx + bx, deckY + 0.9, gz + 5.4),
				1.8,
				0.38,
				safetyYellow,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end

		-- Base brick ValveShed sized cleanly around EntranceDoor
		local vsW, vsH, vsD = 4.5, 5.6, 4.5
		makePart(
			model,
			"ValveShed",
			Vector3.new(vsW, vsH, vsD),
			CFrame.new(gx, deckY + vsH * 0.5, gz),
			brick,
			Enum.Material.Brick,
			{ collide = true }
		)
		makePart(
			model,
			"ValveShedRoof",
			Vector3.new(vsW + 0.5, 0.42, vsD + 0.5),
			CFrame.new(gx, deckY + vsH + 0.21, gz),
			slateRoof,
			Enum.Material.Slate
		)
		addDoorway(model, CFrame.new(gx, deckY, gz + vsD * 0.5), DOOR_W, DOOR_H, Color3.fromRGB(58, 114, 174), steel)

		local deckTopY = deckY + 11.4
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local lx, lz = gx + sx * 3.7, gz + sz * 3.7
				makePart(
					model,
					"LegPier",
					Vector3.new(1.15, 0.65, 1.15),
					CFrame.new(lx + sx * 0.42, deckY + 0.325, lz + sz * 0.42),
					concrete,
					Enum.Material.Concrete
				)
				makePart(
					model,
					"TowerLeg",
					Vector3.new(0.62, 11.4, 0.62),
					CFrame.new(lx, deckY + 5.7, lz) * CFrame.Angles(sz * 0.075, 0, -sx * 0.075),
					steel,
					Enum.Material.Metal,
					{ collide = true }
				)
			end
		end
		-- Two horizontal bracing tiers connecting the four splayed legs
		for _, tierY in { deckY + 4.4, deckY + 8.4 } do
			local spanAtY = if tierY > deckY + 6 then 6.7 else 7.2
			for _, side in { -1, 1 } do
				makePart(
					model,
					"CrossBrace",
					Vector3.new(spanAtY, 0.24, 0.24),
					CFrame.new(gx, tierY, gz + side * spanAtY * 0.5),
					galvSteel,
					Enum.Material.Metal,
					{ castShadow = false }
				)
				makePart(
					model,
					"CrossBrace",
					Vector3.new(0.24, 0.24, spanAtY),
					CFrame.new(gx + side * spanAtY * 0.5, tierY, gz),
					galvSteel,
					Enum.Material.Metal,
					{ castShadow = false }
				)
			end
		end

		-- Central flanged riser pipe & exterior maintenance AccessLadder up the -X leg
		addFlangedPipe(
			model,
			"RiserPipe",
			Vector3.new(gx, deckY + vsH, gz),
			Vector3.new(gx, deckTopY + 0.6, gz),
			1.55,
			waterBlue,
			steel
		)
		for _, rx in { -0.28, 0.28 } do
			makePart(
				model,
				"AccessLadder",
				Vector3.new(0.12, 12.2, 0.12),
				CFrame.new(gx - 4.0, deckY + 6.1, gz + rx),
				safetyYellow,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end

		-- Lower conical bowl, grated CatwalkRing, safety railing & cylindrical WaterTank
		makeCylinderY(
			model,
			"TankBowl",
			Vector3.new(gx, deckTopY - 0.5, gz),
			1.2,
			6.6,
			Color3.fromRGB(168, 198, 222),
			Enum.Material.Metal
		)
		makeCylinderY(
			model,
			"CatwalkRing",
			Vector3.new(gx, deckTopY + 0.2, gz),
			0.36,
			10.4,
			steel,
			Enum.Material.DiamondPlate
		)
		for idx = 0, 7 do
			local ang = idx * math.pi / 4
			local rx = gx + math.cos(ang) * 5.0
			local rz = gz + math.sin(ang) * 5.0
			makePart(
				model,
				"CatwalkRailPost",
				Vector3.new(0.14, RAIL_H, 0.14),
				CFrame.new(rx, deckTopY + 0.35 + RAIL_H * 0.5, rz),
				safetyYellow,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		makeCylinderY(
			model,
			"WaterTank",
			Vector3.new(gx, deckTopY + 3.5, gz),
			6.2,
			8.8,
			Color3.fromRGB(218, 230, 240),
			Enum.Material.Metal,
			{ collide = true }
		)
		makeCylinderY(
			model,
			"TankStripe",
			Vector3.new(gx, deckTopY + 3.5, gz),
			1.35,
			8.95,
			waterBlue,
			Enum.Material.SmoothPlastic
		)
		makeCylinderY(
			model,
			"TankRoofCap",
			Vector3.new(gx, deckTopY + 7.25, gz),
			1.5,
			7.1,
			Color3.fromRGB(164, 196, 222),
			Enum.Material.Metal
		)
		makeCylinderY(model, "VentCupola", Vector3.new(gx, deckTopY + 8.35, gz), 0.9, 1.6, steel, Enum.Material.Metal)
		makeCylinderY(
			model,
			"AviationBeacon",
			Vector3.new(gx, deckTopY + 9.15, gz),
			0.75,
			0.85,
			redBand,
			Enum.Material.Neon
		)
	elseif kind == "WaterPump" then
		-- 1x1 Booster Pumping Station: brick & limestone pump house, pitched slate roof + ridge vent,
		-- human entrance door, illuminated control windows, outdoor pressure tanks, valves & SCADA cabinet.
		local phW, phH, phD = 7.4, 5.8, 9.0
		local phX, phZ = gx - 2.2, gz - 0.5
		makePart(
			model,
			"PumpHouse",
			Vector3.new(phW, phH, phD),
			CFrame.new(phX, deckY + phH * 0.5, phZ),
			brick,
			Enum.Material.Brick,
			{ collide = true }
		)
		for _, cx in { -phW * 0.5, phW * 0.5 } do
			for _, cz in { -phD * 0.5, phD * 0.5 } do
				makePart(
					model,
					"CornerPilaster",
					Vector3.new(0.45, phH, 0.45),
					CFrame.new(phX + cx, deckY + phH * 0.5, phZ + cz),
					trimStone,
					Enum.Material.Concrete,
					{ castShadow = false }
				)
			end
		end
		makePart(
			model,
			"PumpRoof",
			Vector3.new(phW + 0.8, 0.7, phD + 0.8),
			CFrame.new(phX, deckY + phH + 0.35, phZ),
			slateRoof,
			Enum.Material.Slate
		)
		makePart(
			model,
			"RoofRidgeVent",
			Vector3.new(2.2, 0.9, 4.4),
			CFrame.new(phX, deckY + phH + 1.15, phZ),
			galvSteel,
			Enum.Material.Metal
		)
		addDoorway(
			model,
			CFrame.new(phX - 1.6, deckY, phZ + phD * 0.5),
			DOOR_W,
			DOOR_H,
			Color3.fromRGB(58, 114, 174),
			steel
		)
		addWindowRow(model, CFrame.new(phX + 1.85, deckY + 3.3, phZ + phD * 0.5 + 0.08), 2.6, 1.45, 2, true)

		-- Outdoor booster skid with twin blue horizontal pressure tanks, pipe manifold, red valves & cabinet
		for _, tz in { -2.4, 2.0 } do
			local tkX, tkZ = gx + 3.6, gz + tz
			makePart(
				model,
				"TankSaddle",
				Vector3.new(2.8, 0.85, 1.8),
				CFrame.new(tkX, deckY + 0.425, tkZ),
				darkConcrete,
				Enum.Material.Concrete
			)
			makePart(
				model,
				"PressureTank",
				Vector3.new(4.2, 2.35, 2.35),
				CFrame.new(tkX, deckY + 1.9, tkZ),
				waterBlue,
				Enum.Material.Metal,
				{ shape = Enum.PartType.Cylinder, collide = true }
			)
		end
		addFlangedPipe(
			model,
			"PipeManifold",
			Vector3.new(phX + phW * 0.48, deckY + 3.4, gz - 2.4),
			Vector3.new(gx + 3.2, deckY + 3.4, gz + 2.0),
			0.95,
			Color3.fromRGB(64, 152, 224),
			steel
		)
		for _, vz in { -2.4, 2.0 } do
			makeCylinderY(
				model,
				"ValveStem",
				Vector3.new(gx + 2.2, deckY + 4.15, gz + vz),
				0.6,
				0.2,
				steel,
				Enum.Material.Metal,
				{ castShadow = false }
			)
			makeCylinderY(
				model,
				"ValveWheel",
				Vector3.new(gx + 2.2, deckY + 4.5, gz + vz),
				0.16,
				0.85,
				redBand,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		makePart(
			model,
			"ControlCabinet",
			Vector3.new(1.2, 2.8, 1.5),
			CFrame.new(gx + 4.8, deckY + 1.4, gz + 4.6),
			galvSteel,
			Enum.Material.Metal,
			{ collide = true }
		)
		makePart(
			model,
			"CabinetLED",
			Vector3.new(0.12, 0.25, 0.25),
			CFrame.new(gx + 4.18, deckY + 2.2, gz + 4.6),
			Color3.fromRGB(72, 224, 128),
			Enum.Material.Neon,
			{ castShadow = false }
		)
	elseif kind == "SewageOutlet" then
		-- 1x1 Concrete Outfall Structure: stepped headwall + angled retaining wing walls, barred culvert bore,
		-- splash basin & outflow water channel + foam crest, safety yellow railing, manhole hatch & telemetry.
		makePart(
			model,
			"OutfallHeadwall",
			Vector3.new(10.6, 5.0, 2.4),
			CFrame.new(gx, deckY + 2.5, gz - 3.2),
			concrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		for _, sx in { -1, 1 } do
			makePart(
				model,
				"WingWall",
				Vector3.new(1.4, 3.8, 5.4),
				CFrame.new(gx + sx * 5.2, deckY + 1.9, gz - 0.8) * CFrame.Angles(0, sx * 0.22, 0),
				concrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
		end
		makePart(
			model,
			"CulvertPipe",
			Vector3.new(5.6, 3.3, 3.3),
			CFrame.new(gx, deckY + 2.05, gz - 1.2) * CFrame.Angles(0, math.pi * 0.5, 0),
			Color3.fromRGB(82, 86, 90),
			Enum.Material.Concrete,
			{ collide = true, shape = Enum.PartType.Cylinder }
		)
		makePart(
			model,
			"TunnelBore",
			Vector3.new(0.45, 2.4, 2.4),
			CFrame.new(gx, deckY + 2.05, gz + 1.5) * CFrame.Angles(0, math.pi * 0.5, 0),
			Color3.fromRGB(24, 28, 32),
			Enum.Material.SmoothPlastic,
			{ shape = Enum.PartType.Cylinder, castShadow = false }
		)
		for _, bx in { -0.75, -0.25, 0.25, 0.75 } do
			makePart(
				model,
				"TrashGrate",
				Vector3.new(0.14, 2.35, 0.14),
				CFrame.new(gx + bx, deckY + 2.05, gz + 1.75),
				steel,
				Enum.Material.Metal,
				{ castShadow = false }
			)
		end
		makeCylinderY(
			model,
			"ManholeHatch",
			Vector3.new(gx, deckY + 3.8, gz - 0.6),
			0.32,
			1.9,
			steel,
			Enum.Material.Metal
		)
		addRailingRun(
			model,
			Vector3.new(gx - 5.0, deckY + 5.0, gz - 3.2),
			Vector3.new(gx + 5.0, deckY + 5.0, gz - 3.2),
			RAIL_H,
			safetyYellow,
			"SafetyRail"
		)
		-- Outflow apron, flowing grey-teal channel & white aeration foam
		makePart(
			model,
			"OutflowChannel",
			Vector3.new(5.4, 0.3, 5.2),
			CFrame.new(gx, deckY + 0.15, gz + 4.1),
			Color3.fromRGB(58, 128, 138),
			Enum.Material.Glass,
			{ castShadow = false }
		)
		makePart(
			model,
			"OutflowFoam",
			Vector3.new(3.8, 0.36, 1.4),
			CFrame.new(gx, deckY + 0.2, gz + 2.2),
			Color3.fromRGB(224, 238, 240),
			Enum.Material.SmoothPlastic,
			{ castShadow = false }
		)
		-- Telemetry monitoring box on side pier
		makePart(
			model,
			"TelemetryPost",
			Vector3.new(0.24, 3.2, 0.24),
			CFrame.new(gx + 5.8, deckY + 1.6, gz - 3.2),
			galvSteel,
			Enum.Material.Metal
		)
		makePart(
			model,
			"TelemetryBox",
			Vector3.new(1.1, 1.35, 0.8),
			CFrame.new(gx + 5.8, deckY + 2.9, gz - 3.2),
			galvSteel,
			Enum.Material.Metal
		)
	else
		-- 2x2 Water Reclamation Facility: fenced landscaped compound, modern glazed ControlLab with
		-- human entrance, twin railed ClarifierBasins, 3-bay AerationTank + blower pipes,
		-- anaerobic DigesterDome & methane FlareStack.
		addPerimeterFence(model, gx, deckY, gz, halfSpan - 0.45, halfSpan - 0.45, 2.6, 5.4)

		-- Twin circular ClarifierBasins with teal water, center well & railed rotating scraper bridges
		for _, sz in { -6.6, 6.6 } do
			local cx, cz = gx - 6.6, gz + sz
			makeCylinderY(
				model,
				"ClarifierBasin",
				Vector3.new(cx, deckY + 1.65, cz),
				3.3,
				11.4,
				concrete,
				Enum.Material.Concrete,
				{ collide = true }
			)
			makeCylinderY(
				model,
				"ClarifierWater",
				Vector3.new(cx, deckY + 3.18, cz),
				0.28,
				10.2,
				Color3.fromRGB(44, 134, 146),
				Enum.Material.Glass,
				{ castShadow = false }
			)
			makeCylinderY(model, "CenterWell", Vector3.new(cx, deckY + 3.35, cz), 0.55, 2.1, steel, Enum.Material.Metal)
			makePart(
				model,
				"ScraperBridge",
				Vector3.new(10.6, 0.45, 1.15),
				CFrame.new(cx, deckY + 3.65, cz),
				galvSteel,
				Enum.Material.DiamondPlate
			)
			addRailingRun(
				model,
				Vector3.new(cx - 5.1, deckY + 3.85, cz - 0.52),
				Vector3.new(cx + 5.1, deckY + 3.85, cz - 0.52),
				RAIL_H * 0.85,
				safetyYellow,
				"BridgeRail"
			)
		end

		-- Multi-bay biological AerationTank + frothy cyan basins + blower diffuser headers
		local atX, atZ = gx + 6.4, gz - 6.4
		makePart(
			model,
			"AerationTank",
			Vector3.new(10.4, 3.4, 10.6),
			CFrame.new(atX, deckY + 1.7, atZ),
			concrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		for _, bz in { -3.0, 0, 3.0 } do
			makePart(
				model,
				"AerationWater",
				Vector3.new(8.8, 0.25, 2.3),
				CFrame.new(atX, deckY + 3.32, atZ + bz),
				Color3.fromRGB(76, 178, 188),
				Enum.Material.SmoothPlastic,
				{ castShadow = false }
			)
		end
		addFlangedPipe(
			model,
			"BlowerPipe",
			Vector3.new(atX - 4.2, deckY + 4.1, atZ - 4.4),
			Vector3.new(atX - 4.2, deckY + 4.1, atZ + 4.4),
			0.75,
			galvSteel,
			steel
		)

		-- Anaerobic DigesterDome + connecting sludge pipe & methane FlareStack
		local dgX, dgZ = gx + 0.6, gz + 0.2
		makeCylinderY(
			model,
			"DigesterDome",
			Vector3.new(dgX, deckY + 2.8, dgZ),
			5.6,
			7.8,
			concrete,
			Enum.Material.Concrete,
			{ collide = true }
		)
		makeCylinderY(
			model,
			"DigesterCap",
			Vector3.new(dgX, deckY + 6.3, dgZ),
			1.45,
			6.6,
			galvSteel,
			Enum.Material.Metal
		)
		addFlangedPipe(
			model,
			"SludgePipe",
			Vector3.new(atX - 5.0, deckY + 2.8, atZ + 2.0),
			Vector3.new(dgX + 3.4, deckY + 2.8, dgZ),
			0.85,
			steel,
			steel
		)
		local flX, flZ = gx + 1.2, gz - 7.8
		makeCylinderY(
			model,
			"FlareStack",
			Vector3.new(flX, deckY + 4.8, flZ),
			9.6,
			0.75,
			galvSteel,
			Enum.Material.Metal
		)
		makePart(
			model,
			"FlareFlame",
			Vector3.new(0.85, 1.35, 0.85),
			CFrame.new(flX, deckY + 10.1, flZ),
			Color3.fromRGB(255, 162, 54),
			Enum.Material.Neon,
			{ shape = Enum.PartType.Ball }
		)

		-- Modern glazed ControlLab with human-scaled EntranceDoor + rooftop HVAC
		local labW, labH, labD = 10.0, 6.2, 7.6
		local labX, labZ = gx + 6.4, gz + 6.8
		makePart(
			model,
			"ControlLab",
			Vector3.new(labW, labH, labD),
			CFrame.new(labX, deckY + labH * 0.5, labZ),
			Color3.fromRGB(152, 162, 158),
			Enum.Material.Concrete,
			{ collide = true }
		)
		makePart(
			model,
			"LabRoof",
			Vector3.new(labW + 0.5, 0.42, labD + 0.5),
			CFrame.new(labX, deckY + labH + 0.21, labZ),
			slateRoof,
			Enum.Material.Slate
		)
		makePart(
			model,
			"LabHVAC",
			Vector3.new(2.2, 1.0, 2.0),
			CFrame.new(labX + 1.8, deckY + labH + 0.9, labZ - 1.2),
			galvSteel,
			Enum.Material.Metal
		)
		addDoorway(
			model,
			CFrame.new(labX - 2.2, deckY, labZ + labD * 0.5),
			DOOR_W,
			DOOR_H,
			Color3.fromRGB(58, 128, 154),
			steel
		)
		addWindowRow(model, CFrame.new(labX + 2.2, deckY + 3.5, labZ + labD * 0.5 + 0.08), 4.2, 1.9, 3, true)
	end

	return model
end

return UtilityVisualKit
