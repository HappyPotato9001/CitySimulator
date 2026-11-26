--!strict
--[[
	Phase 8 — traffic lights and stop signs at intersections.
	Affects vehicle motion via canProceed queries.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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

local function createVisual(data: ControlData): Model
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.x .. "_" .. data.z
	local y = Config.MAP_HEIGHT + 3.5
	local pos = GridUtil.gridToWorld(data.x, data.z, y)

	local pole = Instance.new("Part")
	pole.Name = "Pole"
	pole.Anchored = true
	pole.CanCollide = false
	pole.Material = Enum.Material.Metal
	pole.Color = Color3.fromRGB(60, 60, 65)
	pole.Size = Vector3.new(0.25, 4, 0.25)
	pole.Position = pos
	pole.Parent = model

	local head = Instance.new("Part")
	head.Name = "Signal"
	head.Anchored = true
	head.CanCollide = false
	head.Material = Enum.Material.Neon
	head.Size = Vector3.new(0.7, 1.4, 0.4)
	head.Position = pos + Vector3.new(0, 2.2, 0)
	head.Parent = model

	if data.kind == "TrafficLight" then
		head.Color = Color3.fromRGB(40, 200, 60)
	else
		head.Color = Color3.fromRGB(220, 60, 50)
		head.Size = Vector3.new(0.9, 0.9, 0.15)
		head.Shape = Enum.PartType.Cylinder
		head.CFrame = CFrame.new(pos + Vector3.new(0, 2.0, 0)) * CFrame.Angles(0, 0, math.rad(90))
	end

	model.PrimaryPart = pole
	model:SetAttribute("GridX", data.x)
	model:SetAttribute("GridZ", data.z)
	model:SetAttribute("ControlKind", data.kind)
	model.Parent = folder()
	return model
end

local function updateLightVisual(data: ControlData)
	if not data.model then
		return
	end
	local head = data.model:FindFirstChild("Signal")
	if not head or not head:IsA("BasePart") then
		return
	end
	if data.kind ~= "TrafficLight" then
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
	print("[TrafficControlService] Ready")
end

function TrafficControlService.place(player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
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
	if controls[key] then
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

function TrafficControlService.exportState(): { { x: number, z: number, kind: string } }
	local list = {}
	for _, c in controls do
		table.insert(list, { x = c.x, z = c.z, kind = c.kind })
	end
	return list
end

function TrafficControlService.restore(list: { { x: number, z: number, kind: string } }?)
	TrafficControlService.clearAll()
	if not list then
		return
	end
	for _, raw in list do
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
end

return TrafficControlService
