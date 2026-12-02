--!strict
--[[
	Server-authoritative transient train simulation, block locking, shuttle dwell,
	and compact state snapshot generation (no raw CFrame replication).
	Gated by ReleaseConfig.ENABLE_TRAINS.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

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

function RailSimulationService.init()
	RailSimulationService.clearAll()
end

function RailSimulationService.clearAll()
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

return RailSimulationService
