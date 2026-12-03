--!strict
--[[
	Server-authoritative transient train simulation, block locking, shuttle dwell,
	and compact state snapshot generation (no raw CFrame replication).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local RailGraphRules = require(ReplicatedStorage.Shared.RailGraphRules)
local RailModelKit = require(ReplicatedStorage.Shared.RailModelKit)
local RailPlacementRules = require(ReplicatedStorage.Shared.RailPlacementRules)
local RailSimulationRules = require(ReplicatedStorage.Shared.RailSimulationRules)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)

local RailSimulationService = {}

export type TrainState = "Dwelling" | "Running" | "Held" | "Stopped"

export type TrainRuntime = {
	id: string,
	lineId: string,
	distance: number,
	speed: number,
	direction: number, -- 1 forward, -1 reverse
	routeLength: number,
	dwellSeconds: number,
	dwellTimer: number,
	state: TrainState,
	doorsOpen: boolean,
	ownedBlocks: { string },
}

export type TrainSnapshot = {
	id: string,
	lineId: string,
	distance: number,
	speed: number,
	direction: number,
	state: TrainState,
	doorsOpen: boolean,
}

local trains: { [string]: TrainRuntime } = {}
local blockLocks: { [string]: string } = {}
local nextTrainSeq = 0
local shuttleConn: RBXScriptConnection? = nil
local shuttleModels: { Model } = {}
local activeShuttleId: string? = nil

local function stopShuttleLoop()
	if shuttleConn then
		shuttleConn:Disconnect()
		shuttleConn = nil
	end
	for _, model in shuttleModels do
		model:Destroy()
	end
	shuttleModels = {}
	if activeShuttleId then
		RailSimulationService.despawnTrain(activeShuttleId)
		activeShuttleId = nil
	end
end

local function ensureTrainsFolder(): Folder
	local city = Workspace:FindFirstChild(Config.FOLDER_CITY)
	local parent: Instance = if city then city else Workspace
	local rail = parent:FindFirstChild("Rail")
	if not rail then
		local r = Instance.new("Folder")
		r.Name = "Rail"
		r.Parent = parent
		rail = r
	end
	local trainsFolder = (rail :: Instance):FindFirstChild("Trains")
	if trainsFolder and trainsFolder:IsA("Folder") then
		return trainsFolder
	end
	local created = Instance.new("Folder")
	created.Name = "Trains"
	created.Parent = rail
	return created
end

function RailSimulationService.init()
	RailSimulationService.clearAll()
end

function RailSimulationService.clearAll()
	stopShuttleLoop()
	for id in trains do
		RailSimulationRules.releaseBlocks(blockLocks, id, nil)
	end
	trains = {}
	blockLocks = {}
	nextTrainSeq = 0
end

function RailSimulationService.getActiveCount(): number
	local count = 0
	for _ in trains do
		count += 1
	end
	return count
end

function RailSimulationService.spawnShuttle(lineId: string, routeLength: number, dwellSeconds: number?): string?
	if not ReleaseConfig.ENABLE_TRAINS then
		return nil
	end
	if RailSimulationService.getActiveCount() >= RailSimulationRules.MAX_TRAINS_NORMAL then
		return nil
	end
	if typeof(routeLength) ~= "number" or routeLength ~= routeLength or routeLength < 24 then
		return nil
	end
	nextTrainSeq += 1
	local id = "train_" .. tostring(nextTrainSeq)
	local startBlock = lineId .. ":0"
	if not RailSimulationRules.tryReserveBlocks(blockLocks, id, { startBlock }) then
		return nil
	end
	local dwell = math.clamp(dwellSeconds or RailSimulationRules.DEFAULT_DWELL, 3, 30)
	trains[id] = {
		id = id,
		lineId = lineId,
		distance = 0,
		speed = 0,
		direction = 1,
		routeLength = routeLength,
		dwellSeconds = dwell,
		dwellTimer = dwell,
		state = "Dwelling",
		doorsOpen = true,
		ownedBlocks = { startBlock },
	}
	return id
end

function RailSimulationService.despawnTrain(trainId: string)
	if trains[trainId] then
		RailSimulationRules.releaseBlocks(blockLocks, trainId, nil)
		trains[trainId] = nil
	end
end

function RailSimulationService.step(dt: number, simPaused: boolean)
	if not ReleaseConfig.ENABLE_TRAINS or simPaused then
		return
	end
	local clampedDt = math.clamp(dt, 0, 0.25)
	if clampedDt <= 0 then
		return
	end
	for _, train in trains do
		if train.state == "Dwelling" then
			train.dwellTimer -= clampedDt
			if train.dwellTimer <= 0 then
				local targetBlock = train.lineId .. ":shuttle"
				if RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { targetBlock }) then
					train.doorsOpen = false
					train.state = "Running"
					table.insert(train.ownedBlocks, targetBlock)
				else
					train.state = "Held"
				end
			end
		elseif train.state == "Held" then
			local targetBlock = train.lineId .. ":shuttle"
			if RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { targetBlock }) then
				train.doorsOpen = false
				train.state = "Running"
				table.insert(train.ownedBlocks, targetBlock)
			end
		elseif train.state == "Running" then
			local progress = if train.direction == 1 then train.distance else (train.routeLength - train.distance)
			local nextProg, nextSpd, arrived =
				RailSimulationRules.stepKinematics(progress, train.speed, train.routeLength, clampedDt)
			train.speed = nextSpd
			train.distance = if train.direction == 1 then nextProg else (train.routeLength - nextProg)
			if arrived then
				train.direction = -train.direction
				train.state = "Dwelling"
				train.dwellTimer = train.dwellSeconds
				train.doorsOpen = true
				local keepBlock = if train.direction == 1 then train.lineId .. ":0" else train.lineId .. ":end"
				RailSimulationRules.releaseBlocks(blockLocks, train.id, nil)
				RailSimulationRules.tryReserveBlocks(blockLocks, train.id, { keepBlock })
				train.ownedBlocks = { keepBlock }
			end
		end
	end
end

function RailSimulationService.getSnapshots(): { TrainSnapshot }
	local out: { TrainSnapshot } = {}
	if not ReleaseConfig.ENABLE_TRAINS then
		return out
	end
	for _, train in trains do
		table.insert(out, {
			id = train.id,
			lineId = train.lineId,
			distance = train.distance,
			speed = train.speed,
			direction = train.direction,
			state = train.state,
			doorsOpen = train.doorsOpen,
		})
	end
	return out
end

local function stationTrackWorldPos(stn: { anchorX: number, anchorZ: number, heading: number }): Vector3
	local fx, fz = RailPlacementRules.headingVector(stn.heading)
	local center = GridUtil.gridToWorld(stn.anchorX + fx * 6.5, stn.anchorZ + fz * 6.5, 0)
	return (CFrame.new(center) * CFrame.Angles(0, -math.rad(stn.heading), 0)) * Vector3.new(5, 0, 0)
end

function RailSimulationService.syncShuttleForStations(
	stationList: { { anchorX: number, anchorZ: number, heading: number } },
	segmentList: { RailGraphRules.SegmentRef }?
)
	stopShuttleLoop()
	if not ReleaseConfig.ENABLE_TRAINS or #stationList < 2 then
		return
	end
	local s1, s2 = stationList[1], stationList[2]
	local startPos = stationTrackWorldPos(s1)
	local endPos = stationTrackWorldPos(s2)
	local rawPts: { RailGraphRules.Point2D } = { { x = startPos.X, z = startPos.Z } }
	if segmentList and #segmentList > 0 then
		local path = RailGraphRules.findSegmentPath(segmentList, s1.anchorX, s1.anchorZ, s2.anchorX, s2.anchorZ)
		if path then
			for _, seg in path do
				local wp = GridUtil.gridToWorld(seg.x, seg.z, 0)
				table.insert(rawPts, { x = wp.X, z = wp.Z })
			end
		end
	end
	table.insert(rawPts, { x = endPos.X, z = endPos.Z })

	local poly = RailGraphRules.buildPolyline(rawPts)
	if poly.length < 24 then
		return
	end
	local id = RailSimulationService.spawnShuttle("shuttle_1", poly.length, 4)
	if not id then
		return
	end
	activeShuttleId = id

	local folder = ensureTrainsFolder()
	local leadCar = RailModelKit.buildPowerCar(1, "Medium")
	leadCar.Parent = folder
	local coachCar = RailModelKit.buildTrailerCar(1, "Medium")
	coachCar.Parent = folder
	shuttleModels = { leadCar, coachCar }

	local function carCFrame(dist: number, halfWheelbase: number): CFrame
		local cx, cz, dx, dz = RailGraphRules.sampleBogieChord(poly, dist, halfWheelbase)
		local p = Vector3.new(cx, 5.35, cz)
		return CFrame.lookAt(p, p + Vector3.new(dx, 0, dz))
	end

	local function positionShuttle()
		local runtime = trains[id]
		if not runtime then
			return
		end
		local leadDist = runtime.distance
		local coachDist = math.clamp(leadDist - 22 * runtime.direction, 0, poly.length)
		leadCar:PivotTo(carCFrame(leadDist, 6))
		coachCar:PivotTo(carCFrame(coachDist, 7.5))
	end

	positionShuttle()
	shuttleConn = RunService.Heartbeat:Connect(function(dt)
		RailSimulationService.step(dt, false)
		positionShuttle()
	end)
end

return RailSimulationService
