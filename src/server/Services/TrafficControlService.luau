--!strict
--[[
	Phase 8 — traffic lights and stop signs at intersections.
	Affects vehicle motion via canProceed queries.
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
local RunService = game:GetService("RunService")

local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local Config = require(ReplicatedStorage.Shared.Config)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local RoadNetworkService = require(script.Parent.RoadNetworkService)
local EconomyService = require(script.Parent.EconomyService)

local TrafficControlService = {}

export type ControlKind = "TrafficLight" | "StopSign"

type ControlData = {
	x: number,
	z: number,
	kind: ControlKind,
	-- light phase: 0 NS green, 1 yellow, 2 EW green, 3 yellow
	phase: number,
	phaseTimer: number,
	model: Model?,
}

local controls: { [Types.CellKey]: ControlData } = {}
local turnRules: { [Types.CellKey]: string } = {}
local connection: RBXScriptConnection? = nil

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild("TrafficControls")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "TrafficControls"
	f.Parent = city
	return f
end

local function addSignalPart(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Material = material
	p.Color = color
	p.Size = size
	p.CFrame = cf
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function createVisual(data: ControlData): Model
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.x .. "_" .. data.z
	local cellSpan = (Config :: any).GRID_SIZE or 16
	local cornerOffset = cellSpan * 0.42
	local basePos = GridUtil.gridToWorld(data.x, data.z, Config.MAP_HEIGHT) + Vector3.new(cornerOffset, 0, cornerOffset)
	local darkMetal = Color3.fromRGB(56, 62, 70)
	local housingColor = Color3.fromRGB(28, 32, 38)
	local concreteColor = Color3.fromRGB(160, 164, 170)

	local pole: Part
	if data.kind == "TrafficLight" then
		addSignalPart(
			model,
			"SignalPlinth",
			Vector3.new(0.85, 0.5, 0.85),
			CFrame.new(basePos + Vector3.new(0, 0.25, 0)),
			concreteColor,
			Enum.Material.Concrete
		)
		pole = addSignalPart(
			model,
			"Pole",
			Vector3.new(0.32, 7.2, 0.32),
			CFrame.new(basePos + Vector3.new(0, 3.6, 0)),
			darkMetal,
			Enum.Material.Metal
		)
		addSignalPart(
			model,
			"ControlBox",
			Vector3.new(0.55, 1.15, 0.45),
			CFrame.new(basePos + Vector3.new(0.35, 1.85, 0)),
			Color3.fromRGB(142, 148, 156),
			Enum.Material.Metal
		)

		local armLen = cornerOffset * 1.15
		addSignalPart(
			model,
			"MastArm",
			Vector3.new(armLen, 0.22, 0.22),
			CFrame.new(basePos + Vector3.new(-armLen * 0.48, 6.95, 0)),
			darkMetal,
			Enum.Material.Metal
		)
		addSignalPart(
			model,
			"ArmBracket",
			Vector3.new(0.38, 0.45, 0.38),
			CFrame.new(basePos + Vector3.new(0, 6.95, 0)),
			darkMetal,
			Enum.Material.Metal
		)

		local nsPos = basePos + Vector3.new(-armLen * 0.82, 5.95, 0)
		if ReleaseConfig.ENABLE_STREETS_PILOT then
			addSignalPart(
				model,
				"SignalHousingNS",
				Vector3.new(0.86, 1.85, 0.58),
				CFrame.new(nsPos),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"SignalVisorNS",
				Vector3.new(0.92, 0.14, 0.78),
				CFrame.new(nsPos + Vector3.new(0, 0.94, 0)),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"NorthSouth",
				Vector3.new(0.56, 1.42, 0.66),
				CFrame.new(nsPos),
				Color3.fromRGB(40, 200, 60),
				Enum.Material.Neon
			)

			addSignalPart(
				model,
				"MastArmEW",
				Vector3.new(0.22, 0.22, armLen),
				CFrame.new(basePos + Vector3.new(0, 6.95, -armLen * 0.48)),
				darkMetal,
				Enum.Material.Metal
			)
			local ewPos = basePos + Vector3.new(0, 5.95, -armLen * 0.82)
			addSignalPart(
				model,
				"SignalHousingEW",
				Vector3.new(0.58, 1.85, 0.86),
				CFrame.new(ewPos),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"SignalVisorEW",
				Vector3.new(0.78, 0.14, 0.92),
				CFrame.new(ewPos + Vector3.new(0, 0.94, 0)),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"EastWest",
				Vector3.new(0.66, 1.42, 0.56),
				CFrame.new(ewPos),
				Color3.fromRGB(220, 50, 40),
				Enum.Material.Neon
			)
		else
			addSignalPart(
				model,
				"SignalHousing",
				Vector3.new(0.86, 1.85, 0.58),
				CFrame.new(nsPos),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"SignalVisor",
				Vector3.new(0.92, 0.14, 0.78),
				CFrame.new(nsPos + Vector3.new(0, 0.94, 0)),
				housingColor,
				Enum.Material.Metal
			)
			addSignalPart(
				model,
				"Signal",
				Vector3.new(0.56, 1.42, 0.66),
				CFrame.new(nsPos),
				Color3.fromRGB(40, 200, 60),
				Enum.Material.Neon
			)
		end
	else
		addSignalPart(
			model,
			"SignalPlinth",
			Vector3.new(0.55, 0.3, 0.55),
			CFrame.new(basePos + Vector3.new(0, 0.15, 0)),
			concreteColor,
			Enum.Material.Concrete
		)
		pole = addSignalPart(
			model,
			"Pole",
			Vector3.new(0.18, 4.6, 0.18),
			CFrame.new(basePos + Vector3.new(0, 2.3, 0)),
			Color3.fromRGB(145, 152, 160),
			Enum.Material.Metal
		)
		addSignalPart(
			model,
			"SignBack",
			Vector3.new(1.46, 1.46, 0.08),
			CFrame.new(basePos + Vector3.new(0, 4.3, 0.06)),
			Color3.fromRGB(238, 242, 246),
			Enum.Material.Metal
		)
		local head = addSignalPart(
			model,
			"Signal",
			Vector3.new(1.36, 1.36, 0.12),
			CFrame.new(basePos + Vector3.new(0, 4.3, 0)),
			Color3.fromRGB(204, 34, 34),
			Enum.Material.SmoothPlastic
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Name = if face == Enum.NormalId.Front then "StopFrontGui" else "StopBackGui"
			gui.Face = face
			gui.Parent = head

			local label = Instance.new("TextLabel")
			label.Name = "StopLabel"
			label.Size = UDim2.fromScale(0.9, 0.55)
			label.Position = UDim2.fromScale(0.05, 0.225)
			label.BackgroundTransparency = 1
			label.TextColor3 = Color3.fromRGB(255, 255, 255)
			label.Font = Enum.Font.GothamBold
			label.TextScaled = true
			label.Text = "STOP"
			label.Parent = gui
		end
	end

	model.PrimaryPart = pole
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("ControlKind", data.kind)
	model.Parent = folder()
	return model
end

local function updateLightVisual(data: ControlData)
	if not data.model or data.kind ~= "TrafficLight" then
		return
	end
	if ReleaseConfig.ENABLE_STREETS_PILOT then
		for index, name in { "NorthSouth", "EastWest" } do
			local head = data.model:FindFirstChild(name)
			if head and head:IsA("BasePart") then
				local phase = (index - 1) * 2
				head.Color = if data.phase == phase
					then Color3.fromRGB(40, 200, 60)
					elseif data.phase == phase + 1 then Color3.fromRGB(230, 200, 40)
					else Color3.fromRGB(220, 50, 40)
			end
		end
		return
	end
	local head = data.model:FindFirstChild("Signal")
	if not head or not head:IsA("BasePart") then
		return
	end
	if data.phase == 0 or data.phase == 2 then
		head.Color = Color3.fromRGB(40, 200, 60)
	elseif data.phase == 1 or data.phase == 3 then
		head.Color = Color3.fromRGB(230, 200, 40)
	else
		head.Color = Color3.fromRGB(220, 50, 40)
	end
end

function TrafficControlService.init()
	folder()
	if connection then
		return
	end
	connection = RunService.Heartbeat:Connect(function(dt)
		for _, data in controls do
			if data.kind == "TrafficLight" then
				data.phaseTimer -= dt
				if data.phaseTimer <= 0 then
					data.phase = (data.phase + 1) % 4
					data.phaseTimer = if data.phase == 1 or data.phase == 3
						then RoadCatalog.LIGHT_YELLOW_SECONDS
						else RoadCatalog.LIGHT_CYCLE_SECONDS
					updateLightVisual(data)
				end
			end
		end
	end)
	debugLog("[TrafficControlService] Ready")
end

function TrafficControlService.place(_player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	if ReleaseConfig.ENABLE_JUNCTION_RULES then
		local JunctionRules = require(ReplicatedStorage.Shared.JunctionRules)
		if JunctionRules.isRestriction(kind) or kind == "AllTurns" then
			local key = GridUtil.cellKey(x, z)
			if not GridUtil.inBounds(x, z) or not GridService.hasRoad(x, z) then
				return { ok = false, message = "Select a road junction" }
			end
			local rule = if kind == "AllTurns" then nil else kind
			if rule ~= nil and not RoadNetworkService.canPostTurnRule(key) then
				return { ok = false, message = "Turn rules need at least three drivable approaches" }
			end
			if turnRules[key] == rule then
				return { ok = false, message = "This turn rule is already set" }
			end
			if rule and not turnRules[key] then
				local count = 0
				for _ in turnRules do
					count += 1
				end
				if count >= JunctionRules.LIMIT then
					return { ok = false, message = "Turn restriction limit reached" }
				end
			end
			turnRules[key] = rule
			RoadNetworkService.setTurnRule(key, rule)
			return { ok = true, message = "Junction turns updated", turnRuleChanged = true }
		end
	end
	if kind ~= "TrafficLight" and kind ~= "StopSign" then
		return { ok = false, message = "Invalid control type" }
	end
	if not GridService.hasRoad(x, z) then
		return { ok = false, message = "Place on a road intersection" }
	end
	if not RoadNetworkService.isIntersection(GridUtil.cellKey(x, z)) and kind == "TrafficLight" then
		-- Allow lights on degree >= 2 corners as well
		if RoadNetworkService.getDegree(GridUtil.cellKey(x, z)) < 2 then
			return { ok = false, message = "Need a junction (2+ connections)" }
		end
	end
	local key = GridUtil.cellKey(x, z)
	local previous = controls[key]
	if previous and (previous.kind == kind or not ReleaseConfig.ENABLE_STREETS_PILOT) then
		return { ok = false, message = "Control already present" }
	end
	local cost = if kind == "TrafficLight" then RoadCatalog.TRAFFIC_LIGHT_COST else RoadCatalog.STOP_SIGN_COST
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end
	if not EconomyService.trySpend(cost, kind) then
		return { ok = false, message = "Insufficient funds", cost = cost }
	end

	local data: ControlData = {
		x = x,
		z = z,
		kind = kind :: ControlKind,
		phase = 0,
		phaseTimer = RoadCatalog.LIGHT_CYCLE_SECONDS,
		model = nil,
	}
	data.model = createVisual(data)
	if previous and previous.model then
		previous.model:Destroy()
	end
	controls[key] = data
	return { ok = true, message = kind .. " placed", cost = cost, money = EconomyService.getMoney() }
end

function TrafficControlService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local key = GridUtil.cellKey(x, z)
	local data = controls[key]
	if not data then
		return nil
	end
	if data.model then
		data.model:Destroy()
	end
	controls[key] = nil
	if doRefund then
		local cost = if data.kind == "TrafficLight" then RoadCatalog.TRAFFIC_LIGHT_COST else RoadCatalog.STOP_SIGN_COST
		EconomyService.refund(math.floor(cost * 0.25), "Traffic control refund")
	end
	return { ok = true, message = "Control removed", money = EconomyService.getMoney() }
end

--- Returns false if vehicle approaching from (fromX,fromZ) must wait.
function TrafficControlService.canProceed(x: number, z: number, fromX: number, fromZ: number): boolean
	local data = controls[GridUtil.cellKey(x, z)]
	if not data then
		return true
	end
	if data.kind == "StopSign" then
		-- Simplified: always allow (dwell handled by vehicle); presence marks junction
		return true
	end
	-- Traffic light: NS approaches when phase 0; EW when phase 2; yellow = stop
	if data.phase == 1 or data.phase == 3 then
		return false
	end
	local ns = math.abs(fromZ - z) >= math.abs(fromX - x)
	if data.phase == 0 then
		return ns
	elseif data.phase == 2 then
		return not ns
	end
	return false
end

function TrafficControlService.getStopDwell(x: number, z: number): number
	local data = controls[GridUtil.cellKey(x, z)]
	if data and data.kind == "StopSign" then
		return RoadCatalog.STOP_DWELL_SECONDS
	end
	return 0
end

function TrafficControlService.getMaintenanceTotal(): number
	local sum = 0
	for _, c in controls do
		sum += if c.kind == "TrafficLight"
			then RoadCatalog.TRAFFIC_LIGHT_MAINTENANCE
			else RoadCatalog.STOP_SIGN_MAINTENANCE
	end
	return sum
end

function TrafficControlService.getAt(x: number, z: number): { kind: string, phase: number }?
	local data = controls[GridUtil.cellKey(x, z)]
	if not data then
		return nil
	end
	return { kind = data.kind, phase = data.phase }
end

function TrafficControlService.getTurnRule(x: number, z: number): string?
	return turnRules[GridUtil.cellKey(x, z)]
end

function TrafficControlService.removeTurnRule(x: number, z: number)
	local key = GridUtil.cellKey(x, z)
	if turnRules[key] then
		turnRules[key] = nil
		RoadNetworkService.setTurnRule(key, nil)
	end
end

function TrafficControlService.exportState(): { { x: number, z: number, kind: string } }
	local list = {}
	for _, c in controls do
		table.insert(list, { x = c.x, z = c.z, kind = c.kind })
	end
	for key, rule in turnRules do
		local x, z = GridUtil.parseKey(key)
		table.insert(list, { x = x, z = z, kind = rule })
	end
	return list
end

function TrafficControlService.restore(list: { { x: number, z: number, kind: string } }?)
	TrafficControlService.clearAll()
	if not list then
		return
	end
	for _, raw in list do
		if raw.kind == "NoLeftTurns" or raw.kind == "NoRightTurns" then
			if GridUtil.inBounds(raw.x, raw.z) and GridService.hasRoad(raw.x, raw.z) then
				local key = GridUtil.cellKey(raw.x, raw.z)
				turnRules[key] = raw.kind
				if ReleaseConfig.ENABLE_JUNCTION_RULES then
					RoadNetworkService.setTurnRule(key, raw.kind)
				end
			end
			continue
		end
		if typeof(raw) == "table" and (raw.kind == "TrafficLight" or raw.kind == "StopSign") then
			local x, z = math.floor(raw.x), math.floor(raw.z)
			if GridUtil.inBounds(x, z) and GridService.hasRoad(x, z) then
				local data: ControlData = {
					x = x,
					z = z,
					kind = raw.kind :: ControlKind,
					phase = 0,
					phaseTimer = RoadCatalog.LIGHT_CYCLE_SECONDS,
					model = nil,
				}
				data.model = createVisual(data)
				controls[GridUtil.cellKey(x, z)] = data
			end
		end
	end
end

function TrafficControlService.clearAll()
	for _, c in controls do
		if c.model then
			c.model:Destroy()
		end
	end
	controls = {}
	if next(turnRules) and ReleaseConfig.ENABLE_JUNCTION_RULES then
		RoadNetworkService.clearTurnRules()
	end
	table.clear(turnRules)
end

return TrafficControlService
