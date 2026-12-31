--!strict
--[[
	Phase 11 — physics cars (VehicleSeat) + scripted helicopter / airplane.
	Separate from TrafficSimulationService ambient agents.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local GameplayModeConfig = require(ReplicatedStorage.Shared.GameplayModeConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)
local VehicleKinematicsRules = require(ReplicatedStorage.Shared.VehicleKinematicsRules)
local okScale, PlayerScaleRules = pcall(function()
	return require(ReplicatedStorage.Shared.PlayerScaleRules)
end)

local function baseJumpPower(): number
	if okScale and typeof(PlayerScaleRules) == "table" and typeof(PlayerScaleRules.PLAYER_JUMP_POWER) == "number" then
		return PlayerScaleRules.PLAYER_JUMP_POWER
	end
	return 39
end

local MapService = require(script.Parent.MapService)
local TerrainService = require(script.Parent.TerrainService)

local PlayableVehicleService = {}

type Occupancy = {
	userId: number,
	kind: string, -- Car | Heli | Plane
	vehicleId: string,
}

local folder: Folder? = nil
local aviationFolder: Folder? = nil
local vehicles: { [string]: Model } = {}
local occupants: { [number]: Occupancy } = {} -- userId →
local vehicleDriver: { [string]: number } = {} -- vehicleId → userId
local personalCars: { [number]: { string } } = {} -- userId → vehicleIds purchased
local spawnCFrames: { [string]: CFrame } = {} -- recovery positions
local carSpeed: { [string]: number } = {}
local carSteer: { [string]: number } = {}
local carWheelSpin: { [string]: number } = {}
type HeliFlightState = { vx: number, vy: number, vz: number, yaw: number, rotorAngle: number }
type PlaneFlightState = { speed: number, throttle: number, pitch: number, yaw: number, roll: number, propAngle: number }
local heliState: { [string]: HeliFlightState } = {}
local planeState: { [string]: PlaneFlightState } = {}
local nextId = 1
local aircraftConn: RBXScriptConnection? = nil
local aircraftInput: { [number]: { throttle: number, pitch: number, yaw: number, roll: number, ascend: number } } = {}

local function ensureFolders()
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(GameplayModeConfig.FOLDER_PLAYABLE)
	if existing and existing:IsA("Folder") then
		folder = existing
	else
		local f = Instance.new("Folder")
		f.Name = GameplayModeConfig.FOLDER_PLAYABLE
		f.Parent = city
		folder = f
	end
	local av = city:FindFirstChild(GameplayModeConfig.FOLDER_AVIATION)
	if av and av:IsA("Folder") then
		aviationFolder = av
	else
		local a = Instance.new("Folder")
		a.Name = GameplayModeConfig.FOLDER_AVIATION
		a.Parent = city
		aviationFolder = a
	end
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
end

local function cellWorld(x: number, z: number, yOff: number): Vector3
	local y = Config.MAP_HEIGHT
	if TerrainService.getWorldY then
		y = TerrainService.getWorldY(x, z)
	end
	return GridUtil.gridToWorld(x, z, y + yOff)
end

local function makePad(name: string, pos: Vector3, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = true
	p.Material = Enum.Material.Concrete
	p.Color = color
	p.Size = size
	p.Position = pos
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = aviationFolder
	return p
end

function PlayableVehicleService.createAviationPads()
	ensureFolders()
	if not aviationFolder then
		return
	end
	aviationFolder:ClearAllChildren()

	-- City garage canopy structure (purchase / recover cars)
	local gCell = GameplayModeConfig.GARAGE_CELL
	local gPos = cellWorld(gCell.x, gCell.z, 0.5)
	local garage = makePad("Garage", gPos, Vector3.new(14, 0.7, 12), Color3.fromRGB(55, 70, 90))
	garage:SetAttribute("IsGarage", true)
	local gPrompt = Instance.new("ProximityPrompt")
	gPrompt.Name = "GaragePrompt"
	gPrompt.ActionText = "Garage"
	gPrompt.ObjectText = "City Garage"
	gPrompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	gPrompt.RequiresLineOfSight = false
	gPrompt.Parent = garage

	local function avDecor(name: string, size: Vector3, pos: Vector3, col: Color3, mat: Enum.Material): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Color = col
		p.Material = mat
		p.Parent = aviationFolder
		return p
	end

	local steelFrame = Color3.fromRGB(64, 72, 82)
	for _, sx in { -6.2, 6.2 } do
		for _, sz in { -5.2, 5.2 } do
			avDecor(
				"GaragePillar",
				Vector3.new(0.55, 5.6, 0.55),
				gPos + Vector3.new(sx, 2.8, sz),
				steelFrame,
				Enum.Material.Metal
			)
		end
	end
	avDecor(
		"GarageRoof",
		Vector3.new(14.4, 0.45, 12.4),
		gPos + Vector3.new(0, 5.8, 0),
		Color3.fromRGB(52, 62, 74),
		Enum.Material.Slate
	)
	avDecor(
		"GarageLight",
		Vector3.new(8.5, 0.16, 0.5),
		gPos + Vector3.new(0, 5.5, 0),
		Color3.fromRGB(255, 232, 178),
		Enum.Material.Neon
	)
	avDecor(
		"ToolCabinet",
		Vector3.new(3.6, 2.4, 1.0),
		gPos + Vector3.new(-3.2, 1.55, -5.0),
		Color3.fromRGB(186, 52, 46),
		Enum.Material.Metal
	)
	local sign = avDecor(
		"GarageSign",
		Vector3.new(6.8, 1.25, 0.28),
		gPos + Vector3.new(0, 5.8, 6.25),
		Color3.fromRGB(48, 128, 198),
		Enum.Material.SmoothPlastic
	)
	local gGui = Instance.new("SurfaceGui")
	gGui.Face = Enum.NormalId.Front
	gGui.Parent = sign
	local gLbl = Instance.new("TextLabel")
	gLbl.Size = UDim2.fromScale(1, 1)
	gLbl.BackgroundTransparency = 1
	gLbl.TextColor3 = Color3.new(1, 1, 1)
	gLbl.TextScaled = true
	gLbl.Font = Enum.Font.GothamBold
	gLbl.Text = "CITY GARAGE"
	gLbl.Parent = gGui

	-- Helipad with true 3-bar 'H' marking, safety ring, corner beacons & windsock mast
	local heli = GameplayModeConfig.HELI_PAD_CELL
	local heliPos = cellWorld(heli.x, heli.z, 0.4)
	makePad("Helipad", heliPos, Vector3.new(18, 0.6, 18), Color3.fromRGB(50, 55, 60))
	local hCol = Color3.fromRGB(242, 206, 68)
	avDecor("HBarLeft", Vector3.new(1.1, 0.16, 6.4), heliPos + Vector3.new(-2.4, 0.38, 0), hCol, Enum.Material.Neon)
	avDecor("HBarRight", Vector3.new(1.1, 0.16, 6.4), heliPos + Vector3.new(2.4, 0.38, 0), hCol, Enum.Material.Neon)
	avDecor("HBarMid", Vector3.new(4.8, 0.16, 1.1), heliPos + Vector3.new(0, 0.38, 0), hCol, Enum.Material.Neon)
	for _, side in { -1, 1 } do
		avDecor(
			"HelipadRing",
			Vector3.new(14.0, 0.12, 0.45),
			heliPos + Vector3.new(0, 0.36, side * 6.8),
			hCol,
			Enum.Material.SmoothPlastic
		)
		avDecor(
			"HelipadRing",
			Vector3.new(0.45, 0.12, 14.0),
			heliPos + Vector3.new(side * 6.8, 0.36, 0),
			hCol,
			Enum.Material.SmoothPlastic
		)
	end
	for _, lx in { -8.2, 8.2 } do
		for _, lz in { -8.2, 8.2 } do
			avDecor(
				"HelipadLight",
				Vector3.new(0.5, 0.45, 0.5),
				heliPos + Vector3.new(lx, 0.5, lz),
				Color3.fromRGB(255, 196, 64),
				Enum.Material.Neon
			)
		end
	end
	avDecor(
		"WindsockMast",
		Vector3.new(0.22, 6.4, 0.22),
		heliPos + Vector3.new(-8.2, 3.2, -8.2),
		steelFrame,
		Enum.Material.Metal
	)
	avDecor(
		"Windsock",
		Vector3.new(2.2, 0.65, 0.65),
		heliPos + Vector3.new(-7.0, 6.1, -8.2),
		Color3.fromRGB(242, 114, 48),
		Enum.Material.Fabric
	)

	-- Airport Runway with threshold piano keys, centerline dashes & edge guidance lights
	local origin = GameplayModeConfig.RUNWAY_ORIGIN
	local len = GameplayModeConfig.RUNWAY_LENGTH_CELLS
	local midX = origin.x + math.floor(len / 2)
	local runwayPos = cellWorld(midX, origin.z, 0.35)
	makePad("Runway", runwayPos, Vector3.new(len * Config.GRID_SIZE, 0.5, 10), Color3.fromRGB(45, 48, 52))
	for _, endIdx in { 0, len - 1 } do
		local endXOff = if endIdx == 0 then -6 else 6
		for _, keyZ in { -3.2, -1.6, 1.6, 3.2 } do
			avDecor(
				"RunwayThreshold",
				Vector3.new(4.2, 0.14, 0.75),
				cellWorld(origin.x + endIdx, origin.z, 0.68) + Vector3.new(endXOff, 0, keyZ),
				Color3.fromRGB(238, 240, 242),
				Enum.Material.SmoothPlastic
			)
		end
	end
	for i = 0, len - 1, 2 do
		avDecor(
			"Dash",
			Vector3.new(Config.GRID_SIZE * 0.8, 0.15, 0.5),
			cellWorld(origin.x + i, origin.z, 0.7),
			Color3.fromRGB(240, 230, 100),
			Enum.Material.SmoothPlastic
		)
		for _, ez in { -4.6, 4.6 } do
			avDecor(
				"RunwayEdgeLight",
				Vector3.new(0.45, 0.38, 0.45),
				cellWorld(origin.x + i, origin.z, 0.78) + Vector3.new(0, 0, ez),
				Color3.fromRGB(235, 242, 255),
				Enum.Material.Neon
			)
		end
	end
end

local function buildCar(id: string, pos: Vector3, color: Color3, isFireTruck: boolean?): Model
	local model = Instance.new("Model")
	model.Name = (if isFireTruck then "FireTruck_" else "Car_") .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Car")
	if isFireTruck then
		model:SetAttribute("FireTruck", true)
	end
	model:SetAttribute("Playable", true)

	local size = if isFireTruck then Vector3.new(3.55, 2.25, 11.4) else GameplayModeConfig.CAR.size
	local baseCol = if isFireTruck then Color3.fromRGB(204, 28, 28) else color
	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = size
	body.Color = baseCol
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = false
	body.CanCollide = true
	body.Massless = false
	body.CFrame = CFrame.new(pos + Vector3.new(0, 2, 0))
	body.Parent = model

	local function addWeldedPart(
		pName: string,
		pSize: Vector3,
		offset: Vector3,
		pCol: Color3,
		pMat: Enum.Material,
		transp: number?
	): Part
		local p = Instance.new("Part")
		p.Name = pName
		p.Size = pSize
		p.Color = pCol
		p.Material = pMat
		p.Transparency = transp or 0
		p.Anchored = false
		p.CanCollide = false
		p.CFrame = body.CFrame * CFrame.new(offset)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		weld(body, p)
		return p
	end

	local function addWeldedWedge(
		pName: string,
		pSize: Vector3,
		offset: Vector3,
		rot: CFrame,
		pCol: Color3,
		pMat: Enum.Material,
		transp: number?
	): WedgePart
		local p = Instance.new("WedgePart")
		p.Name = pName
		p.Size = pSize
		p.Color = pCol
		p.Material = pMat
		p.Transparency = transp or 0
		p.Anchored = false
		p.CanCollide = false
		p.CFrame = body.CFrame * CFrame.new(offset) * rot
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		weld(body, p)
		return p
	end

	local cabLen = if isFireTruck then size.Z * 0.28 else size.Z * 0.5
	local cabOffZ = if isFireTruck then -size.Z * 0.30 else -size.Z * 0.08
	local cabH = if isFireTruck then size.Y * 0.44 else size.Y * 0.62
	addWeldedPart(
		"Cabin",
		Vector3.new(size.X * 0.86, cabH, cabLen),
		Vector3.new(0, size.Y * 0.48, cabOffZ),
		Color3.fromRGB(58, 82, 108),
		Enum.Material.Glass,
		0.48
	)

	addWeldedPart(
		"RoofCap",
		Vector3.new(size.X * 0.84, 0.18, cabLen * 0.94),
		Vector3.new(0, size.Y * 0.48 + cabH * 0.5 + 0.08, cabOffZ),
		if isFireTruck then Color3.fromRGB(242, 244, 246) else baseCol:Lerp(Color3.new(1, 1, 1), 0.1),
		Enum.Material.SmoothPlastic
	)

	addWeldedPart(
		"PassengerSeatVis",
		Vector3.new(1.15, 0.85, 1.1),
		Vector3.new(size.X * 0.22, 0.55, if isFireTruck then cabOffZ else 0.2),
		Color3.fromRGB(45, 48, 56),
		Enum.Material.SmoothPlastic
	)

	addWeldedPart(
		"Hood",
		Vector3.new(size.X * 0.92, size.Y * 0.22, size.Z * 0.22),
		Vector3.new(0, size.Y * 0.15, -size.Z * 0.36),
		baseCol:Lerp(Color3.new(0, 0, 0), 0.08),
		Enum.Material.SmoothPlastic
	)

	local chrome = Color3.fromRGB(218, 224, 232)
	local darkTrim = Color3.fromRGB(36, 40, 46)
	if isFireTruck then
		addWeldedWedge(
			"CabWindshieldSlope",
			Vector3.new(size.X * 0.84, cabH * 0.82, 0.72),
			Vector3.new(0, size.Y * 0.48, cabOffZ - cabLen * 0.5 - 0.34),
			CFrame.identity,
			Color3.fromRGB(48, 72, 98),
			Enum.Material.Glass,
			0.44
		)
	else
		local glassSlopeCol = Color3.fromRGB(48, 72, 98)
		addWeldedWedge(
			"WindshieldSlope",
			Vector3.new(size.X * 0.84, cabH * 0.92, 1.05),
			Vector3.new(0, size.Y * 0.48, cabOffZ - cabLen * 0.5 - 0.50),
			CFrame.identity,
			glassSlopeCol,
			Enum.Material.Glass,
			0.44
		)
		addWeldedWedge(
			"RearWindowSlope",
			Vector3.new(size.X * 0.82, cabH * 0.88, 1.15),
			Vector3.new(0, size.Y * 0.48, cabOffZ + cabLen * 0.5 + 0.55),
			CFrame.Angles(0, math.pi, 0),
			glassSlopeCol,
			Enum.Material.Glass,
			0.44
		)
		addWeldedWedge(
			"HoodNoseSlope",
			Vector3.new(size.X * 0.90, size.Y * 0.20, 0.85),
			Vector3.new(0, size.Y * 0.14, -size.Z * 0.46),
			CFrame.identity,
			baseCol:Lerp(Color3.new(0, 0, 0), 0.08),
			Enum.Material.SmoothPlastic
		)
		addWeldedPart(
			"SunroofGlass",
			Vector3.new(size.X * 0.56, 0.08, cabLen * 0.42),
			Vector3.new(0, size.Y * 0.48 + cabH * 0.5 + 0.16, cabOffZ - 0.15),
			Color3.fromRGB(26, 38, 52),
			Enum.Material.Glass,
			0.22
		)
		addWeldedPart(
			"FrontSplitter",
			Vector3.new(size.X * 0.96, 0.12, 0.34),
			Vector3.new(0, -size.Y * 0.47, -size.Z * 0.52),
			darkTrim,
			Enum.Material.SmoothPlastic
		)
		addWeldedPart(
			"RearDiffuser",
			Vector3.new(size.X * 0.72, 0.22, 0.24),
			Vector3.new(0, -size.Y * 0.40, size.Z * 0.505),
			darkTrim,
			Enum.Material.SmoothPlastic
		)
		addWeldedPart(
			"RearSpoiler",
			Vector3.new(size.X * 0.84, 0.10, 0.46),
			Vector3.new(0, size.Y * 0.56 + 0.18, size.Z * 0.43),
			darkTrim,
			Enum.Material.SmoothPlastic
		)
		for _, side in { -1, 1 } do
			addWeldedPart(
				"B_Pillar",
				Vector3.new(0.12, cabH * 0.94, 0.24),
				Vector3.new(side * (size.X * 0.43), size.Y * 0.48, cabOffZ),
				darkTrim,
				Enum.Material.SmoothPlastic
			)
			addWeldedPart(
				"SpoilerStrut",
				Vector3.new(0.12, 0.24, 0.24),
				Vector3.new(side * (size.X * 0.28), size.Y * 0.50 + 0.08, size.Z * 0.43),
				darkTrim,
				Enum.Material.Metal
			)
		end
	end
	addWeldedPart(
		"Grille",
		Vector3.new(size.X * 0.48, 0.28, 0.12),
		Vector3.new(0, -size.Y * 0.1, -size.Z * 0.50),
		if isFireTruck then chrome else darkTrim,
		Enum.Material.Metal
	)
	addWeldedPart(
		"BumperF",
		Vector3.new(size.X * 0.98, 0.24, if isFireTruck then 0.32 else 0.18),
		Vector3.new(0, -size.Y * 0.35, -size.Z * 0.51),
		if isFireTruck then chrome else darkTrim,
		Enum.Material.Metal
	)
	addWeldedPart(
		"BumperR",
		Vector3.new(size.X * 0.98, 0.24, 0.20),
		Vector3.new(0, -size.Y * 0.35, size.Z * 0.51),
		if isFireTruck then chrome else darkTrim,
		Enum.Material.Metal
	)
	for _, side in { -1, 1 } do
		addWeldedPart(
			"Mirror",
			Vector3.new(0.32, 0.18, 0.24),
			Vector3.new(side * (size.X * 0.54), size.Y * 0.28, -size.Z * 0.26),
			darkTrim,
			Enum.Material.SmoothPlastic
		)
	end

	if isFireTruck then
		local gold = Color3.fromRGB(246, 206, 48)
		local alum = Color3.fromRGB(186, 194, 202)
		for _, side in { -1, 1 } do
			addWeldedPart(
				"FireStripe",
				Vector3.new(0.08, 0.26, size.Z * 0.94),
				Vector3.new(side * (size.X * 0.505), -0.05, 0),
				gold,
				Enum.Material.SmoothPlastic
			)
			addWeldedPart(
				"LockerDoor",
				Vector3.new(0.10, size.Y * 0.58, size.Z * 0.34),
				Vector3.new(side * (size.X * 0.495), 0.15, size.Z * 0.16),
				alum,
				Enum.Material.Metal
			)
			addWeldedPart(
				"LadderRail",
				Vector3.new(0.16, 0.26, size.Z * 0.76),
				Vector3.new(side * 0.56, size.Y * 0.62, size.Z * 0.04),
				chrome,
				Enum.Material.Metal
			)
		end
		addWeldedPart(
			"LadderTurntable",
			Vector3.new(1.65, 0.30, 1.9),
			Vector3.new(0, size.Y * 0.52, size.Z * 0.32),
			darkTrim,
			Enum.Material.Metal
		)
		for idx = -3, 3 do
			addWeldedPart(
				"LadderRung",
				Vector3.new(1.12, 0.12, 0.14),
				Vector3.new(0, size.Y * 0.62, size.Z * 0.04 + idx * 1.2),
				chrome,
				Enum.Material.Metal
			)
		end
		local fA = addWeldedPart(
			"FlashA",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(-size.X * 0.20, size.Y * 0.48 + cabH * 0.5 + 0.28, cabOffZ),
			Color3.fromRGB(255, 52, 52),
			Enum.Material.Neon,
			0.06
		)
		addWeldedPart(
			"BullBar",
			Vector3.new(size.X * 0.62, 0.52, 0.18),
			Vector3.new(0, -0.05, -size.Z * 0.525),
			chrome,
			Enum.Material.Metal
		)
		addWeldedPart(
			"RearStepPlate",
			Vector3.new(size.X * 0.90, 0.16, 0.55),
			Vector3.new(0, -size.Y * 0.38, size.Z * 0.53),
			alum,
			Enum.Material.DiamondPlate
		)
		local hoseReel = addWeldedPart(
			"HoseReel",
			Vector3.new(1.25, 0.72, 0.72),
			Vector3.new(0, 0.22, size.Z * 0.48),
			chrome,
			Enum.Material.Metal
		)
		hoseReel.Shape = Enum.PartType.Cylinder
		for _, side in { -1, 1 } do
			local horn = Instance.new("Part")
			horn.Name = "AirHorn"
			horn.Shape = Enum.PartType.Cylinder
			horn.Size = Vector3.new(0.55, 0.16, 0.16)
			horn.Color = chrome
			horn.Material = Enum.Material.Metal
			horn.Anchored = false
			horn.CanCollide = false
			horn.CFrame = body.CFrame
				* CFrame.new(side * (size.X * 0.26), size.Y * 0.48 + cabH * 0.5 + 0.24, cabOffZ - 0.15)
				* CFrame.Angles(0, math.rad(90), 0)
			horn.Parent = model
			weld(body, horn)
		end
		fA:SetAttribute("FlashGroup", "A")
		local fB = addWeldedPart(
			"FlashB",
			Vector3.new(size.X * 0.36, 0.24, 0.48),
			Vector3.new(size.X * 0.20, size.Y * 0.48 + cabH * 0.5 + 0.28, cabOffZ),
			Color3.fromRGB(255, 252, 240),
			Enum.Material.Neon,
			0.06
		)
		fB:SetAttribute("FlashGroup", "B")
	end

	local wheelAlongs = if isFireTruck
		then { -size.Z * 0.34, size.Z * 0.16, size.Z * 0.36 }
		else { -size.Z * 0.32, size.Z * 0.32 }
	local wheelDiam = size.X * 0.36
	local wheelWidth = 0.56
	model:SetAttribute("WheelRadius", wheelDiam * 0.5)
	for _, side in { -1, 1 } do
		for _, along in wheelAlongs do
			local relPos = Vector3.new(side * (size.X - 0.34) / 2, -size.Y * 0.34, along)
			local isFront = along < 0

			-- Flared wheel arch over each wheel well
			addWeldedPart(
				"WheelArch",
				Vector3.new(0.46, 0.24, wheelDiam + 0.34),
				Vector3.new(side * (size.X * 0.50), -size.Y * 0.18, along),
				darkTrim,
				Enum.Material.SmoothPlastic
			)

			-- Invisible rigid collider for smooth rolling ground contact
			local collider = Instance.new("Part")
			collider.Name = "WheelCollider"
			collider.Shape = Enum.PartType.Cylinder
			collider.Size = Vector3.new(wheelWidth, wheelDiam, wheelDiam)
			collider.Transparency = 1
			collider.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.08, 0, 1, 1)
			collider.Anchored = false
			collider.CanCollide = true
			collider.CFrame = body.CFrame * CFrame.new(relPos)
			collider.Parent = model
			weld(body, collider)

			local wheel = Instance.new("Part")
			wheel.Name = "Wheel"
			wheel.Shape = Enum.PartType.Cylinder
			wheel.Size = Vector3.new(wheelWidth, wheelDiam, wheelDiam)
			wheel.Color = Color3.fromRGB(24, 26, 30)
			wheel.Material = Enum.Material.Slate
			wheel.Anchored = false
			wheel.CanCollide = false
			wheel.CFrame = body.CFrame * CFrame.new(relPos)
			wheel.Parent = model
			local wWeld = Instance.new("Weld")
			wWeld.Name = "SpinWeld"
			wWeld.Part0 = body
			wWeld.Part1 = wheel
			wWeld.C0 = CFrame.new(relPos)
			wWeld.Parent = wheel
			wheel:SetAttribute("WheelOffset", relPos)
			if isFront then
				wheel:SetAttribute("FrontWheel", true)
			end

			local rim = Instance.new("Part")
			rim.Name = "WheelRim"
			rim.Shape = Enum.PartType.Cylinder
			rim.Size = Vector3.new(wheelWidth + 0.02, wheelDiam * 0.62, wheelDiam * 0.62)
			rim.Color = chrome
			rim.Material = Enum.Material.Metal
			rim.Anchored = false
			rim.CanCollide = false
			rim.CFrame = wheel.CFrame
			rim.Parent = model
			for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
				local rg = Instance.new("SurfaceGui")
				rg.Name = "AlloyRimFace"
				rg.Face = face
				rg.CanvasSize = Vector2.new(96, 96)
				rg.Parent = rim

				local outer = Instance.new("Frame")
				outer.Size = UDim2.fromScale(0.94, 0.94)
				outer.Position = UDim2.fromScale(0.03, 0.03)
				outer.BackgroundColor3 = Color3.fromRGB(192, 200, 210)
				outer.BorderSizePixel = 0
				outer.Parent = rg
				local oc = Instance.new("UICorner")
				oc.CornerRadius = UDim.new(0.5, 0)
				oc.Parent = outer
				local rimStroke = Instance.new("UIStroke")
				rimStroke.Color = Color3.fromRGB(36, 40, 48)
				rimStroke.Thickness = 4
				rimStroke.Parent = outer

				local vSpoke = Instance.new("Frame")
				vSpoke.Size = UDim2.fromScale(0.14, 0.72)
				vSpoke.Position = UDim2.fromScale(0.43, 0.14)
				vSpoke.BackgroundColor3 = Color3.fromRGB(48, 54, 62)
				vSpoke.BorderSizePixel = 0
				vSpoke.Parent = outer

				local hSpoke = Instance.new("Frame")
				hSpoke.Size = UDim2.fromScale(0.72, 0.14)
				hSpoke.Position = UDim2.fromScale(0.14, 0.43)
				hSpoke.BackgroundColor3 = Color3.fromRGB(48, 54, 62)
				hSpoke.BorderSizePixel = 0
				hSpoke.Parent = outer

				local caliper = Instance.new("Frame")
				caliper.Size = UDim2.fromScale(0.18, 0.18)
				caliper.Position = UDim2.fromScale(0.66, 0.22)
				caliper.BackgroundColor3 = Color3.fromRGB(206, 52, 48)
				caliper.BorderSizePixel = 0
				caliper.Parent = outer
				local cc = Instance.new("UICorner")
				cc.CornerRadius = UDim.new(0.5, 0)
				cc.Parent = caliper

				local hub = Instance.new("Frame")
				hub.Size = UDim2.fromScale(0.26, 0.26)
				hub.Position = UDim2.fromScale(0.37, 0.37)
				hub.BackgroundColor3 = Color3.fromRGB(32, 36, 44)
				hub.BorderSizePixel = 0
				hub.Parent = outer
				local hc = Instance.new("UICorner")
				hc.CornerRadius = UDim.new(0.5, 0)
				hc.Parent = hub
			end
			local rWeld = Instance.new("Weld")
			rWeld.Name = "SpinWeld"
			rWeld.Part0 = body
			rWeld.Part1 = rim
			rWeld.C0 = CFrame.new(relPos)
			rWeld.Parent = rim
			rim:SetAttribute("WheelOffset", relPos)
			if isFront then
				rim:SetAttribute("FrontWheel", true)
			end
		end

		addWeldedPart(
			"SideTrim",
			Vector3.new(0.08, 0.14, size.Z * 0.78),
			Vector3.new(side * (size.X * 0.50), -0.18, 0),
			darkTrim,
			Enum.Material.SmoothPlastic
		)
	end

	-- Interior dashboard, animated steering wheel & rear exhaust
	local seatZ = if isFireTruck then cabOffZ + 0.6 else 0.35
	addWeldedPart(
		"Dashboard",
		Vector3.new(size.X * 0.78, 0.42, 0.45),
		Vector3.new(0, 0.58, seatZ - 1.35),
		darkTrim,
		Enum.Material.SmoothPlastic
	)
	local steerOffset = Vector3.new(-size.X * 0.16, 0.86, seatZ - 1.05)
	local steerWheel = Instance.new("Part")
	steerWheel.Name = "SteeringWheel"
	steerWheel.Shape = Enum.PartType.Cylinder
	steerWheel.Size = Vector3.new(0.12, 0.62, 0.62)
	steerWheel.Color = Color3.fromRGB(26, 28, 32)
	steerWheel.Material = Enum.Material.SmoothPlastic
	steerWheel.Anchored = false
	steerWheel.CanCollide = false
	steerWheel.CFrame = body.CFrame * CFrame.new(steerOffset) * CFrame.Angles(0, math.rad(90), 0)
	steerWheel.Parent = model
	local sWeld = Instance.new("Weld")
	sWeld.Name = "SteerWeld"
	sWeld.Part0 = body
	sWeld.Part1 = steerWheel
	sWeld.C0 = CFrame.new(steerOffset) * CFrame.Angles(-0.42, math.rad(90), 0)
	sWeld.Parent = steerWheel
	steerWheel:SetAttribute("SteerOffset", steerOffset)

	addWeldedPart(
		"ExhaustPipe",
		Vector3.new(0.22, 0.22, 0.55),
		Vector3.new(-size.X * 0.34, -size.Y * 0.42, size.Z * 0.48),
		chrome,
		Enum.Material.Metal
	)
	addWeldedPart(
		"ExhaustPipeR",
		Vector3.new(0.22, 0.22, 0.55),
		Vector3.new(size.X * 0.34, -size.Y * 0.42, size.Z * 0.48),
		chrome,
		Enum.Material.Metal
	)
	local lpF = addWeldedPart(
		"LicensePlateF",
		Vector3.new(0.82, 0.30, 0.06),
		Vector3.new(0, -0.22, -size.Z * 0.505),
		Color3.fromRGB(240, 242, 246),
		Enum.Material.SmoothPlastic
	)
	local lpR = addWeldedPart(
		"LicensePlateR",
		Vector3.new(0.85, 0.34, 0.06),
		Vector3.new(0, -0.12, size.Z * 0.505),
		Color3.fromRGB(240, 242, 246),
		Enum.Material.SmoothPlastic
	)
	for _, entry in { { p = lpF, face = Enum.NormalId.Front }, { p = lpR, face = Enum.NormalId.Back } } do
		local pg = Instance.new("SurfaceGui")
		pg.Name = "PlateText"
		pg.Face = entry.face
		pg.CanvasSize = Vector2.new(120, 48)
		pg.Parent = entry.p
		local pl = Instance.new("TextLabel")
		pl.Size = UDim2.fromScale(1, 1)
		pl.BackgroundColor3 = Color3.fromRGB(240, 242, 246)
		pl.BorderSizePixel = 0
		pl.Font = Enum.Font.GothamBold
		pl.TextScaled = true
		pl.TextColor3 = Color3.fromRGB(24, 48, 96)
		pl.Text = if isFireTruck then "FD-01" else "CTY-" .. string.sub(id, -3)
		pl.Parent = pg
	end

	for _, spec in
		{
			{ name = "HeadL", color = Color3.fromRGB(255, 245, 200), z = -1, xMult = 0.28, yOff = 0, w = 0.35 },
			{ name = "HeadR", color = Color3.fromRGB(255, 245, 200), z = -1, xMult = 0.28, yOff = 0, w = 0.35 },
			{ name = "TailL", color = Color3.fromRGB(200, 40, 40), z = 1, xMult = 0.28, yOff = 0, w = 0.35 },
			{ name = "TailR", color = Color3.fromRGB(200, 40, 40), z = 1, xMult = 0.28, yOff = 0, w = 0.35 },
			{ name = "ReverseL", color = Color3.fromRGB(235, 240, 250), z = 1, xMult = 0.16, yOff = 0, w = 0.22 },
			{ name = "ReverseR", color = Color3.fromRGB(235, 240, 250), z = 1, xMult = 0.16, yOff = 0, w = 0.22 },
			{ name = "TurnL", color = Color3.fromRGB(255, 168, 32), z = 1, xMult = 0.40, yOff = 0.02, w = 0.22 },
			{ name = "TurnR", color = Color3.fromRGB(255, 168, 32), z = 1, xMult = 0.40, yOff = 0.02, w = 0.22 },
		}
	do
		local light = Instance.new("Part")
		light.Name = spec.name
		light.Size = Vector3.new(spec.w, 0.2, 0.12)
		light.Color = spec.color
		light.Material = Enum.Material.Neon
		light.Transparency = if string.find(spec.name, "Head") then 0.2 else 0.55
		light.Anchored = false
		light.CanCollide = false
		local xOff = if string.find(spec.name, "L") then -size.X * spec.xMult else size.X * spec.xMult
		light.CFrame = body.CFrame * CFrame.new(xOff, spec.yOff, spec.z * size.Z * 0.49)
		light.Parent = model
		weld(body, light)
	end

	local seat = Instance.new("VehicleSeat")
	seat.Name = "DriveSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Color = Color3.fromRGB(30, 30, 35)
	seat.Anchored = false
	seat.CanCollide = false
	seat.MaxSpeed = if isFireTruck then 78 else GameplayModeConfig.CAR.maxSpeed
	seat.Torque = GameplayModeConfig.CAR.torque
	seat.TurnSpeed = GameplayModeConfig.CAR.turnSpeed
	seat.HeadsUpDisplay = false
	seat.CFrame = body.CFrame * CFrame.new(0, 0.45, if isFireTruck then cabOffZ + 0.6 else 0.35)
	seat.Parent = model
	weld(body, seat)

	local driveAttachment = Instance.new("Attachment")
	driveAttachment.Name = "DriveAttachment"
	driveAttachment.Parent = body

	local driveVelocity = Instance.new("LinearVelocity")
	driveVelocity.Name = "DriveVelocity"
	driveVelocity.Attachment0 = driveAttachment
	driveVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	driveVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
	driveVelocity.PrimaryTangentAxis = Vector3.new(1, 0, 0)
	driveVelocity.SecondaryTangentAxis = Vector3.new(0, 0, 1)
	driveVelocity.MaxForce = 250000
	driveVelocity.PlaneVelocity = Vector2.zero
	driveVelocity.Parent = body

	local steerVelocity = Instance.new("AngularVelocity")
	steerVelocity.Name = "SteerVelocity"
	steerVelocity.Attachment0 = driveAttachment
	steerVelocity.RelativeTo = Enum.ActuatorRelativeTo.Attachment0
	steerVelocity.MaxTorque = 250000
	steerVelocity.AngularVelocity = Vector3.zero
	steerVelocity.Parent = body

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "EnterPrompt"
	prompt.ActionText = GameplayModeConfig.DRIVE_PROMPT
	prompt.ObjectText = if isFireTruck then "Fire Truck" else "Car"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

local function addCraftPart(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	if transparency then
		p.Transparency = transparency
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function addCraftWedge(
	model: Model,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if transparency then
		p.Transparency = transparency
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function buildHeli(id: string, pos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Heli_" .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Heli")
	model:SetAttribute("Playable", true)

	local bodyColor = Color3.fromRGB(38, 92, 168)
	local trimColor = Color3.fromRGB(232, 238, 246)
	local darkMetal = Color3.fromRGB(54, 60, 68)
	local glassColor = Color3.fromRGB(28, 46, 68)
	local baseCf = CFrame.new(pos + Vector3.new(0, 2.2, 0))

	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = Vector3.new(4.2, 2.6, 6.8)
	body.Color = bodyColor
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true -- scripted flight uses PivotTo
	body.CanCollide = true
	body.CFrame = baseCf
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Parent = model

	addCraftPart(
		model,
		"NoseCone",
		Vector3.new(3.6, 1.5, 1.6),
		baseCf * CFrame.new(0, -0.55, -4.1),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"CanopyWindshield",
		Vector3.new(3.55, 1.55, 2.3),
		baseCf * CFrame.new(0, 0.72, -3.55),
		glassColor,
		Enum.Material.Glass,
		0.24
	)
	addCraftWedge(
		model,
		"NoseBellyWedge",
		Vector3.new(3.5, 0.9, 1.8),
		baseCf * CFrame.new(0, -1.1, -4.0) * CFrame.Angles(math.pi, 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"InstrumentConsole",
		Vector3.new(1.8, 0.55, 0.7),
		baseCf * CFrame.new(0, -0.1, -2.5),
		darkMetal,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"EngineCowling",
		Vector3.new(2.2, 1.1, 3.8),
		baseCf * CFrame.new(0, 1.75, 0.4),
		trimColor,
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		addCraftPart(
			model,
			if side < 0 then "TurbineIntakeL" else "TurbineIntakeR",
			Vector3.new(0.85, 0.75, 2.2),
			baseCf * CFrame.new(side * 1.35, 1.58, -0.35),
			darkMetal,
			Enum.Material.Metal
		)
	end
	for _, side in { -1, 1 } do
		addCraftPart(
			model,
			if side < 0 then "SideWindowL" else "SideWindowR",
			Vector3.new(0.14, 1.05, 3.2),
			baseCf * CFrame.new(side * 2.12, 0.35, -0.7),
			glassColor,
			Enum.Material.Glass,
			nil,
			0.25
		)
		addCraftPart(
			model,
			if side < 0 then "AccentStripeL" else "AccentStripeR",
			Vector3.new(0.12, 0.36, 6.4),
			baseCf * CFrame.new(side * 2.13, -0.5, 0),
			Color3.fromRGB(242, 188, 56),
			Enum.Material.SmoothPlastic
		)
		addCraftPart(
			model,
			if side < 0 then "ExhaustL" else "ExhaustR",
			Vector3.new(0.65, 0.56, 0.56),
			baseCf * CFrame.new(side * 0.72, 1.8, 2.35) * CFrame.Angles(0, math.rad(90), 0),
			darkMetal,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addCraftPart(
			model,
			if side < 0 then "LandingSkidL" else "LandingSkidR",
			Vector3.new(0.28, 0.26, 7.6),
			baseCf * CFrame.new(side * 2.2, -2.25, -0.2),
			darkMetal,
			Enum.Material.Metal
		)
		addCraftWedge(
			model,
			if side < 0 then "SkidTipL" else "SkidTipR",
			Vector3.new(0.28, 0.55, 0.95),
			baseCf * CFrame.new(side * 2.2, -2.02, -4.45) * CFrame.Angles(0, math.pi, 0),
			darkMetal,
			Enum.Material.Metal
		)
		for _, zOff in { -2.0, 1.6 } do
			local strutName = (if zOff < 0 then "SkidStrutF" else "SkidStrutR") .. (if side < 0 then "L" else "R")
			addCraftPart(
				model,
				strutName,
				Vector3.new(0.2, 1.25, 0.2),
				baseCf * CFrame.new(side * 1.8, -1.68, zOff) * CFrame.Angles(0, 0, side * -0.45),
				darkMetal,
				Enum.Material.Metal
			)
		end
	end
	for _, cxZ in { -2.0, 1.6 } do
		addCraftPart(
			model,
			"SkidCrossbar",
			Vector3.new(4.2, 0.2, 0.24),
			baseCf * CFrame.new(0, -2.20, cxZ),
			darkMetal,
			Enum.Material.Metal
		)
	end

	addCraftPart(
		model,
		"TailBoom",
		Vector3.new(1.05, 1.05, 6.6),
		baseCf * CFrame.new(0, 0.45, 6.4),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"TailStabilizer",
		Vector3.new(3.6, 0.18, 0.9),
		baseCf * CFrame.new(0, 0.45, 7.8),
		trimColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"TailFin",
		Vector3.new(0.28, 2.2, 1.35),
		baseCf * CFrame.new(0, 1.15, 9.4),
		trimColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"TailFinWedge",
		Vector3.new(0.28, 1.65, 1.65),
		baseCf * CFrame.new(0, 2.65, 9.6),
		Color3.fromRGB(242, 188, 56),
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"FenestronShroud",
		Vector3.new(0.32, 2.55, 2.55),
		baseCf * CFrame.new(0.18, 1.45, 9.6),
		bodyColor,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addCraftPart(
		model,
		"TailSkid",
		Vector3.new(0.16, 1.1, 0.22),
		baseCf * CFrame.new(0, -0.45, 9.3) * CFrame.Angles(-0.35, 0, 0),
		darkMetal,
		Enum.Material.Metal
	)
	addCraftPart(
		model,
		"TailRotor",
		Vector3.new(0.14, 2.2, 0.28),
		baseCf * CFrame.new(0.36, 1.45, 9.6),
		Color3.fromRGB(242, 188, 56),
		Enum.Material.Metal
	)

	addCraftPart(
		model,
		"RotorMast",
		Vector3.new(0.55, 0.42, 0.42),
		baseCf * CFrame.new(0, 2.38, 0) * CFrame.Angles(0, 0, math.rad(90)),
		darkMetal,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addCraftPart(
		model,
		"RotorHub",
		Vector3.new(0.95, 0.32, 0.95),
		baseCf * CFrame.new(0, 2.62, 0),
		darkMetal,
		Enum.Material.Metal
	)
	local rotorMain = addCraftPart(
		model,
		"Rotor",
		Vector3.new(13.4, 0.14, 0.52),
		baseCf * CFrame.new(0, 2.75, 0),
		darkMetal,
		Enum.Material.Metal
	)
	local rotorCross = addCraftPart(
		model,
		"RotorCross",
		Vector3.new(0.52, 0.14, 13.4),
		baseCf * CFrame.new(0, 2.75, 0),
		darkMetal,
		Enum.Material.Metal
	)
	for _, rBlade in { rotorMain, rotorCross } do
		local bladeGui = Instance.new("SurfaceGui")
		bladeGui.Name = "RotorTips"
		bladeGui.Face = Enum.NormalId.Top
		bladeGui.CanvasSize = Vector2.new(256, 32)
		bladeGui.Parent = rBlade
		for _, posScale in { 0, 0.92 } do
			local tipStripe = Instance.new("Frame")
			tipStripe.Size = UDim2.fromScale(0.08, 1)
			tipStripe.Position = UDim2.fromScale(posScale, 0)
			tipStripe.BackgroundColor3 = Color3.fromRGB(246, 206, 48)
			tipStripe.BorderSizePixel = 0
			tipStripe.Parent = bladeGui
		end
	end

	addCraftPart(
		model,
		"NavLightL",
		Vector3.new(0.28, 0.28, 0.42),
		baseCf * CFrame.new(-2.22, -0.65, -2.5),
		Color3.fromRGB(255, 62, 62),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"NavLightR",
		Vector3.new(0.28, 0.28, 0.42),
		baseCf * CFrame.new(2.22, -0.65, -2.5),
		Color3.fromRGB(64, 240, 112),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"StrobeLight",
		Vector3.new(0.32, 0.28, 0.32),
		baseCf * CFrame.new(0, 2.86, 9.4),
		Color3.fromRGB(255, 246, 224),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"Searchlight",
		Vector3.new(0.55, 0.32, 0.55),
		baseCf * CFrame.new(0, -1.2, -3.9),
		Color3.fromRGB(255, 242, 198),
		Enum.Material.Neon
	)

	local seat = Instance.new("Seat")
	seat.Name = "PilotSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CFrame = baseCf * CFrame.new(0, 0.35, -1.2)
	seat.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = GameplayModeConfig.FLY_PROMPT
	prompt.ObjectText = "Helicopter"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

local function buildPlane(id: string, pos: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Plane_" .. id
	model:SetAttribute("VehicleId", id)
	model:SetAttribute("VehicleKind", "Plane")
	model:SetAttribute("Playable", true)

	local bodyColor = Color3.fromRGB(242, 246, 250)
	local accentColor = Color3.fromRGB(36, 98, 178)
	local wingColor = Color3.fromRGB(224, 232, 240)
	local darkMetal = Color3.fromRGB(54, 60, 68)
	local glassColor = Color3.fromRGB(26, 44, 66)
	local tireColor = Color3.fromRGB(32, 34, 38)
	local baseCf = CFrame.new(pos + Vector3.new(0, 2.4, 0)) * CFrame.Angles(0, math.rad(-90), 0)

	local body = Instance.new("Part")
	body.Name = "Chassis"
	body.Size = Vector3.new(3.4, 2.5, 11.8)
	body.Color = bodyColor
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = true
	body.CFrame = baseCf
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Parent = model

	addCraftPart(
		model,
		"NoseCone",
		Vector3.new(2.5, 1.4, 2.0),
		baseCf * CFrame.new(0, -0.25, -6.7),
		accentColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"NoseUpperWedge",
		Vector3.new(2.45, 0.95, 2.2),
		baseCf * CFrame.new(0, 0.65, -6.75),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"NoseLowerWedge",
		Vector3.new(2.4, 0.85, 2.2),
		baseCf * CFrame.new(0, -0.75, -6.75) * CFrame.Angles(math.pi, 0, 0),
		accentColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"PropSpinner",
		Vector3.new(1.05, 0.96, 0.96),
		baseCf * CFrame.new(0, -0.05, -7.85) * CFrame.Angles(0, math.rad(90), 0),
		darkMetal,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addCraftPart(
		model,
		"Propeller",
		Vector3.new(4.1, 0.24, 0.16),
		baseCf * CFrame.new(0, -0.05, -8.22),
		darkMetal,
		Enum.Material.Metal
	)
	addCraftPart(
		model,
		"PropellerCross",
		Vector3.new(0.24, 4.1, 0.16),
		baseCf * CFrame.new(0, -0.05, -8.22),
		darkMetal,
		Enum.Material.Metal
	)
	addCraftWedge(
		model,
		"CockpitWindshield",
		Vector3.new(2.85, 1.15, 2.5),
		baseCf * CFrame.new(0, 0.85, -4.3),
		glassColor,
		Enum.Material.Glass,
		0.24
	)
	addCraftPart(
		model,
		"FuselageSpine",
		Vector3.new(1.5, 0.65, 9.2),
		baseCf * CFrame.new(0, 1.48, 1.4),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"Wing",
		Vector3.new(20.4, 0.34, 3.0),
		baseCf * CFrame.new(0, -0.25, -0.4),
		wingColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"WingLeadingL",
		Vector3.new(0.34, 8.6, 1.1),
		baseCf * CFrame.new(-5.9, -0.25, -2.45) * CFrame.Angles(0, 0, math.rad(-90)),
		wingColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"WingLeadingR",
		Vector3.new(0.34, 8.6, 1.1),
		baseCf * CFrame.new(5.9, -0.25, -2.45) * CFrame.Angles(0, 0, math.rad(90)),
		wingColor,
		Enum.Material.SmoothPlastic
	)

	for _, side in { -1, 1 } do
		addCraftPart(
			model,
			if side < 0 then "CabinWindowL" else "CabinWindowR",
			Vector3.new(0.12, 0.65, 5.8),
			baseCf * CFrame.new(side * 1.72, 0.35, 0.4),
			glassColor,
			Enum.Material.Glass,
			nil,
			0.22
		)
		addCraftPart(
			model,
			if side < 0 then "LiveryStripeL" else "LiveryStripeR",
			Vector3.new(0.1, 0.36, 10.6),
			baseCf * CFrame.new(side * 1.72, -0.32, 0.2),
			accentColor,
			Enum.Material.SmoothPlastic
		)
		addCraftPart(
			model,
			if side < 0 then "WingletL" else "WingletR",
			Vector3.new(0.3, 1.3, 1.8),
			baseCf * CFrame.new(side * 10.25, 0.32, -0.3) * CFrame.Angles(0, 0, side * -0.25),
			accentColor,
			Enum.Material.SmoothPlastic
		)
		addCraftPart(
			model,
			if side < 0 then "EnginePylonL" else "EnginePylonR",
			Vector3.new(0.32, 0.65, 2.0),
			baseCf * CFrame.new(side * 4.6, -0.55, -1.1),
			wingColor,
			Enum.Material.Metal
		)
		addCraftPart(
			model,
			if side < 0 then "EnginePodL" else "EnginePodR",
			Vector3.new(3.1, 1.35, 1.35),
			baseCf * CFrame.new(side * 4.6, -0.95, -1.2) * CFrame.Angles(0, math.rad(90), 0),
			accentColor,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addCraftPart(
			model,
			if side < 0 then "EngineIntakeL" else "EngineIntakeR",
			Vector3.new(0.24, 1.12, 1.12),
			baseCf * CFrame.new(side * 4.6, -0.95, -2.72) * CFrame.Angles(0, math.rad(90), 0),
			Color3.fromRGB(22, 26, 30),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		addCraftPart(
			model,
			if side < 0 then "FanSpinnerL" else "FanSpinnerR",
			Vector3.new(0.36, 0.36, 0.36),
			baseCf * CFrame.new(side * 4.6, -0.95, -2.80) * CFrame.Angles(0, math.rad(90), 0),
			Color3.fromRGB(218, 224, 232),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addCraftPart(
			model,
			if side < 0 then "MainGearStrutL" else "MainGearStrutR",
			Vector3.new(0.24, 1.35, 0.24),
			baseCf * CFrame.new(side * 2.2, -1.55, 0.4),
			darkMetal,
			Enum.Material.Metal
		)
		addCraftPart(
			model,
			if side < 0 then "MainWheelL" else "MainWheelR",
			Vector3.new(0.46, 1.12, 1.12),
			baseCf * CFrame.new(side * 2.2, -2.25, 0.4),
			tireColor,
			Enum.Material.Slate,
			Enum.PartType.Cylinder
		)
		addCraftPart(
			model,
			if side < 0 then "MainRimL" else "MainRimR",
			Vector3.new(0.48, 0.62, 0.62),
			baseCf * CFrame.new(side * 2.2, -2.25, 0.4),
			Color3.fromRGB(206, 214, 224),
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	addCraftPart(
		model,
		"NoseGearStrut",
		Vector3.new(0.22, 1.25, 0.22),
		baseCf * CFrame.new(0, -1.6, -4.8),
		darkMetal,
		Enum.Material.Metal
	)
	addCraftPart(
		model,
		"NoseWheel",
		Vector3.new(0.40, 0.96, 0.96),
		baseCf * CFrame.new(0, -2.25, -4.8),
		tireColor,
		Enum.Material.Slate,
		Enum.PartType.Cylinder
	)
	addCraftPart(
		model,
		"NoseRim",
		Vector3.new(0.42, 0.54, 0.54),
		baseCf * CFrame.new(0, -2.25, -4.8),
		Color3.fromRGB(206, 214, 224),
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	addCraftWedge(
		model,
		"TailConeWedge",
		Vector3.new(2.2, 1.8, 3.4),
		baseCf * CFrame.new(0, 0.05, 7.0) * CFrame.Angles(0, math.pi, 0),
		bodyColor,
		Enum.Material.SmoothPlastic
	)
	addCraftWedge(
		model,
		"TailFinSweep",
		Vector3.new(0.32, 3.8, 2.8),
		baseCf * CFrame.new(0, 2.2, 7.3),
		accentColor,
		Enum.Material.SmoothPlastic
	)
	addCraftPart(
		model,
		"Tailplane",
		Vector3.new(7.4, 0.24, 1.75),
		baseCf * CFrame.new(0, 0.55, 7.6),
		wingColor,
		Enum.Material.SmoothPlastic
	)

	addCraftPart(
		model,
		"NavLightL",
		Vector3.new(0.32, 0.26, 0.48),
		baseCf * CFrame.new(-10.3, -0.15, -0.5),
		Color3.fromRGB(255, 58, 58),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"NavLightR",
		Vector3.new(0.32, 0.26, 0.48),
		baseCf * CFrame.new(10.3, -0.15, -0.5),
		Color3.fromRGB(64, 240, 112),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"TailStrobe",
		Vector3.new(0.30, 0.26, 0.36),
		baseCf * CFrame.new(0, 0.55, 8.7),
		Color3.fromRGB(255, 252, 240),
		Enum.Material.Neon
	)
	addCraftPart(
		model,
		"BeaconLight",
		Vector3.new(0.34, 0.28, 0.34),
		baseCf * CFrame.new(0, 4.18, 8.5),
		Color3.fromRGB(255, 210, 96),
		Enum.Material.Neon
	)

	local seat = Instance.new("Seat")
	seat.Name = "PilotSeat"
	seat.Size = Vector3.new(2, 0.5, 2)
	seat.Anchored = true
	seat.CanCollide = false
	seat.CanTouch = false
	seat.CFrame = baseCf * CFrame.new(0, 0.35, -2.0)
	seat.Parent = model

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = GameplayModeConfig.FLY_PROMPT
	prompt.ObjectText = "Airplane"
	prompt.MaxActivationDistance = GameplayModeConfig.INTERACTION_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	model.PrimaryPart = body
	model.Parent = folder
	spawnCFrames[id] = body.CFrame
	return model
end

function PlayableVehicleService.spawnFleet()
	ensureFolders()
	PlayableVehicleService.createAviationPads()
	if folder then
		folder:ClearAllChildren()
	end
	vehicles = {}
	vehicleDriver = {}
	occupants = {}
	personalCars = {}
	spawnCFrames = {}
	carSpeed = {}
	carSteer = {}
	carWheelSpin = {}
	heliState = {}
	planeState = {}

	local colors = GameplayModeConfig.CAR.colors
	for i, cell in GameplayModeConfig.CAR_SPAWN_CELLS do
		local id = "car" .. tostring(nextId)
		nextId += 1
		local pos = cellWorld(cell.x, cell.z, 1)
		local model = buildCar(id, pos, colors[((i - 1) % #colors) + 1])
		model:SetAttribute("CityFleet", true)
		vehicles[id] = model
	end

	local g = GameplayModeConfig.GARAGE_CELL
	local fireId = "fire1"
	local fireModel = buildCar(fireId, cellWorld(g.x, g.z + 2, 1), Color3.fromRGB(204, 28, 28), true)
	fireModel:SetAttribute("CityFleet", true)
	vehicles[fireId] = fireModel

	local heliId = "heli1"
	local heliCell = GameplayModeConfig.HELI_PAD_CELL
	vehicles[heliId] = buildHeli(heliId, cellWorld(heliCell.x, heliCell.z, 1))

	local planeId = "plane1"
	local run = GameplayModeConfig.RUNWAY_ORIGIN
	vehicles[planeId] = buildPlane(planeId, cellWorld(run.x + 2, run.z, 1))

	debugLog("[PlayableVehicleService] Fleet ready cars+heli+plane")
end

function PlayableVehicleService.countPersonalCars(userId: number): number
	local list = personalCars[userId]
	return if list then #list else 0
end

function PlayableVehicleService.purchasePersonalCar(player: Player): Types.ActionResult
	local owned = PlayableVehicleService.countPersonalCars(player.UserId)
	if owned >= GameplayModeConfig.MAX_PERSONAL_CARS then
		return {
			ok = false,
			message = "Personal car limit reached (" .. tostring(GameplayModeConfig.MAX_PERSONAL_CARS) .. ")",
		}
	end
	local cost = GameplayModeConfig.CAR_PURCHASE_COST
	local EconomyService = require(script.Parent.EconomyService)
	if not EconomyService.canAfford(cost) then
		return { ok = false, message = string.format("Need $%d in city treasury", cost) }
	end
	if not EconomyService.trySpend(cost, "vehicle_purchase") then
		return { ok = false, message = "Purchase failed" }
	end

	local g = GameplayModeConfig.GARAGE_CELL
	local id = "pcar_" .. tostring(player.UserId) .. "_" .. tostring(nextId)
	nextId += 1
	local colors = GameplayModeConfig.CAR.colors
	local color = colors[(owned % #colors) + 1]
	local pos = cellWorld(g.x + owned, g.z - 1, 1)
	local model = buildCar(id, pos, color)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("CityFleet", false)
	vehicles[id] = model
	if not personalCars[player.UserId] then
		personalCars[player.UserId] = {}
	end
	table.insert(personalCars[player.UserId], id)
	return {
		ok = true,
		message = string.format("Purchased car for $%d", cost),
		vehicleId = id,
		cost = cost,
	} :: any
end

function PlayableVehicleService.recoverVehicle(player: Player, vehicleId: string?): Types.ActionResult
	local id = vehicleId
	if not id then
		-- Prefer personal, else nearest city car spawn
		local list = personalCars[player.UserId]
		if list and #list > 0 then
			id = list[1]
		else
			for vid, model in vehicles do
				if model:GetAttribute("VehicleKind") == "Car" and model:GetAttribute("CityFleet") == true then
					id = vid
					break
				end
			end
		end
	end
	if not id or not vehicles[id] then
		return { ok = false, message = "No vehicle to recover" }
	end
	if vehicleDriver[id] then
		return { ok = false, message = "Vehicle is in use" }
	end
	local cost = GameplayModeConfig.CAR_RECOVER_COST
	local EconomyService = require(script.Parent.EconomyService)
	if cost > 0 then
		if not EconomyService.canAfford(cost) then
			return { ok = false, message = string.format("Recovery costs $%d", cost) }
		end
		if not EconomyService.trySpend(cost, "vehicle_recover") then
			return { ok = false, message = "Recovery payment failed" }
		end
	end
	local model = vehicles[id]
	local cf = spawnCFrames[id]
	if model.PrimaryPart and cf then
		model:PivotTo(cf + Vector3.new(0, 2, 0))
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.AssemblyLinearVelocity = Vector3.zero
				d.AssemblyAngularVelocity = Vector3.zero
			end
		end
	end
	return { ok = true, message = string.format("Vehicle recovered ($%d)", cost), vehicleId = id, cost = cost } :: any
end

function PlayableVehicleService.getGarageInfo(player: Player): {
	personalCars: number,
	maxPersonal: number,
	purchaseCost: number,
	recoverCost: number,
	money: number,
}
	local EconomyService = require(script.Parent.EconomyService)
	return {
		personalCars = PlayableVehicleService.countPersonalCars(player.UserId),
		maxPersonal = GameplayModeConfig.MAX_PERSONAL_CARS,
		purchaseCost = GameplayModeConfig.CAR_PURCHASE_COST,
		recoverCost = GameplayModeConfig.CAR_RECOVER_COST,
		money = EconomyService.getMoney(),
	}
end

local function getSeat(model: Model): (VehicleSeat | Seat)?
	local vs = model:FindFirstChild("DriveSeat")
	if vs and vs:IsA("VehicleSeat") then
		return vs
	end
	local ps = model:FindFirstChild("PilotSeat")
	if ps and ps:IsA("Seat") then
		return ps
	end
	return nil
end

local function setVehiclePromptEnabled(model: Model?, enabled: boolean)
	if not model then
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("ProximityPrompt") then
			desc.Enabled = enabled
		end
	end
end

local function stepOutOfVehicle(player: Player, model: Model?)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		humanoid.Sit = false
		humanoid.UseJumpPower = true
		humanoid.JumpPower = baseJumpPower()
	end
	if character then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and model and model.PrimaryPart then
			local right = model.PrimaryPart.CFrame.RightVector
			local candidate = model.PrimaryPart.Position + right * GameplayModeConfig.SAFE_EXIT_OFFSET
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { model, character }
			local origin = Vector3.new(candidate.X, math.max(candidate.Y + 60, Config.MAP_HEIGHT + 120), candidate.Z)
			local hit = Workspace:Raycast(origin, Vector3.new(0, -320, 0), params)
			local groundY = if hit then hit.Position.Y else Config.MAP_HEIGHT
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = CFrame.new(candidate.X, groundY + 3.5, candidate.Z)
		end
	end
end

function PlayableVehicleService.enterVehicle(player: Player, vehicleId: string): Types.ActionResult
	local model = vehicles[vehicleId]
	if not model or not model.Parent then
		return { ok = false, message = "Vehicle not found" }
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") or not model.PrimaryPart then
		return { ok = false, message = "Move closer to the vehicle first" }
	end
	if
		(root.CFrame.Position - model.PrimaryPart.CFrame.Position).Magnitude
		> GameplayModeConfig.INTERACTION_DISTANCE + 6
	then
		return { ok = false, message = "Move closer to the vehicle first" }
	end
	if vehicleDriver[vehicleId] and vehicleDriver[vehicleId] ~= player.UserId then
		return { ok = false, message = "Vehicle occupied" }
	end
	if occupants[player.UserId] then
		return { ok = false, message = "Already in a vehicle" }
	end
	if not character then
		return { ok = false, message = "No character" }
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not hrp or not hrp:IsA("BasePart") then
		return { ok = false, message = "Invalid character" }
	end
	local seat = getSeat(model)
	if not seat then
		return { ok = false, message = "No seat" }
	end
	if
		humanoid.Health <= 0
		or (humanoid.SeatPart and humanoid.SeatPart ~= seat)
		or (seat.Occupant and seat.Occupant ~= humanoid)
	then
		return { ok = false, message = "The seat is unavailable" }
	end

	local kind = model:GetAttribute("VehicleKind") :: string
	vehicleDriver[vehicleId] = player.UserId
	occupants[player.UserId] = { userId = player.UserId, kind = kind, vehicleId = vehicleId }

	-- Unanchor car for physics
	if kind == "Car" then
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = false
			end
		end
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
	end

	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.Jump = false
	setVehiclePromptEnabled(model, false)
	if seat.Occupant ~= humanoid then
		seat:Sit(humanoid)
	end

	return { ok = true, message = "Entered " .. kind, vehicleId = vehicleId, kind = kind } :: any
end

function PlayableVehicleService.exitVehicle(player: Player): Types.ActionResult
	local occ = occupants[player.UserId]
	if not occ then
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local seatPart = if humanoid then humanoid.SeatPart else nil
		if seatPart then
			local seatModel = if seatPart.Parent and seatPart.Parent:IsA("Model") then seatPart.Parent else nil
			stepOutOfVehicle(player, seatModel)
			setVehiclePromptEnabled(seatModel, true)
			return { ok = true, message = "Exited vehicle" }
		end
		return { ok = false, message = "Not in a vehicle" }
	end
	local model = vehicles[occ.vehicleId]
	stepOutOfVehicle(player, model)
	setVehiclePromptEnabled(model, true)

	if model and occ.kind == "Car" and model.PrimaryPart then
		pcall(function()
			model.PrimaryPart:SetNetworkOwner(nil)
		end)
	end

	vehicleDriver[occ.vehicleId] = nil
	occupants[player.UserId] = nil
	aircraftInput[player.UserId] = nil
	return { ok = true, message = "Exited vehicle" }
end

function PlayableVehicleService.setAircraftInput(
	player: Player,
	throttle: number,
	pitch: number,
	yaw: number,
	roll: number,
	ascend: number
)
	local occ = occupants[player.UserId]
	if not occ or (occ.kind ~= "Heli" and occ.kind ~= "Plane" and occ.kind ~= "Car") then
		return
	end
	aircraftInput[player.UserId] = {
		throttle = math.clamp(throttle, -1, 1),
		pitch = math.clamp(pitch, -1, 1),
		yaw = math.clamp(yaw, -1, 1),
		roll = math.clamp(roll, -1, 1),
		ascend = math.clamp(ascend, -1, 1),
	}
end

function PlayableVehicleService.getOccupancy(player: Player): Occupancy?
	return occupants[player.UserId]
end

function PlayableVehicleService.findNearestVehicle(worldPos: Vector3, maxDist: number): string?
	local bestId: string? = nil
	local bestD = maxDist
	for id, model in vehicles do
		if model.PrimaryPart and not vehicleDriver[id] then
			local d = (model.PrimaryPart.Position - worldPos).Magnitude
			if d < bestD then
				bestD = d
				bestId = id
			end
		end
	end
	return bestId
end

function PlayableVehicleService.getNearestVehicleInfo(player: Player, target: any): Types.ActionResult
	if target ~= nil and target ~= "Any" and target ~= "Drive" and target ~= "Fly" then
		return { ok = false, message = "Choose a vehicle mode first" }
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return { ok = false, message = "Your character is not ready" }
	end
	local bestId: string? = nil
	local bestKind: string? = nil
	local bestDistance = GameplayModeConfig.INTERACTION_DISTANCE + 6
	for id, model in vehicles do
		local kind = model:GetAttribute("VehicleKind")
		local kindMatches = target == nil
			or target == "Any"
			or target == "Drive" and kind == "Car"
			or target == "Fly" and (kind == "Heli" or kind == "Plane")
		local seat = if kindMatches then getSeat(model) else nil
		if seat and not seat.Occupant and model.Parent and model.PrimaryPart and not vehicleDriver[id] then
			local distance = (model.PrimaryPart.Position - root.Position).Magnitude
			if distance <= bestDistance then
				bestDistance = distance
				bestId = id
				bestKind = kind
			end
		end
	end
	if not bestId then
		return { ok = false, message = "No available vehicle nearby" }
	end
	return { ok = true, vehicleId = bestId, kind = bestKind } :: any
end

function PlayableVehicleService.releasePlayer(player: Player)
	if occupants[player.UserId] then
		PlayableVehicleService.exitVehicle(player)
	end
end

function PlayableVehicleService.init()
	ensureFolders()
	PlayableVehicleService.spawnFleet()

	if aircraftConn then
		aircraftConn:Disconnect()
	end
	aircraftConn = RunService.Heartbeat:Connect(function(dt)
		-- Physics propulsion and steering for playable cars
		for id, model in vehicles do
			if model:GetAttribute("VehicleKind") ~= "Car" then
				continue
			end
			local body = model.PrimaryPart
			if not body or not model.Parent then
				continue
			end
			local seat = model:FindFirstChild("DriveSeat")
			local driveVel = body:FindFirstChild("DriveVelocity")
			local steerVel = body:FindFirstChild("SteerVelocity")
			if
				not (seat and seat:IsA("VehicleSeat"))
				or not (driveVel and driveVel:IsA("LinearVelocity"))
				or not (steerVel and steerVel:IsA("AngularVelocity"))
			then
				continue
			end

			if seat.Occupant then
				local isFireTruck = model:GetAttribute("FireTruck") == true
				local maxSpd = if isFireTruck then 78 else GameplayModeConfig.CAR.maxSpeed
				local turnSpd = if isFireTruck
					then GameplayModeConfig.CAR.turnSpeed * 0.82
					else GameplayModeConfig.CAR.turnSpeed
				local occHum = seat.Occupant
				local drvId = vehicleDriver[id]
				local drvInp = if drvId then aircraftInput[drvId] else nil
				local handbrake = (drvInp ~= nil and drvInp.ascend > 0)
					or (occHum ~= nil and (occHum :: Humanoid).Jump == true)
				local nextSpd, yawRate, frontSteer, isBraking, isReversing, gearLabel =
					VehicleKinematicsRules.playableCarStep(
						carSpeed[id] or 0,
						seat.ThrottleFloat,
						seat.SteerFloat,
						maxSpd,
						turnSpd,
						dt,
						handbrake,
						carSteer[id] or 0
					)
				carSpeed[id] = nextSpd
				carSteer[id] = frontSteer
				local wheelRadius = tonumber(model:GetAttribute("WheelRadius")) or 0.58
				local spinDelta = -(nextSpd * dt) / math.max(0.2, wheelRadius)
				local totalSpin = ((carWheelSpin[id] or 0) + spinDelta) % (math.pi * 2)
				carWheelSpin[id] = totalSpin

				local look = body.CFrame.LookVector
				local flat = Vector3.new(look.X, 0, look.Z)
				local flatForward = if flat.Magnitude >= 1e-4 then flat.Unit else Vector3.new(0, 0, -1)
				driveVel.PlaneVelocity = Vector2.new(flatForward.X * nextSpd, flatForward.Z * nextSpd)
				steerVel.AngularVelocity = Vector3.new(0, yawRate, 0)
				model:SetAttribute("SpeedKmh", math.floor(math.abs(nextSpd) * 1.65 + 0.5))
				model:SetAttribute("Gear", gearLabel)
				model:SetAttribute("EngineRpm", VehicleKinematicsRules.computeEngineRpm(nextSpd, maxSpd, gearLabel))

				local nowClock = os.clock()
				local flashA = math.floor(nowClock * 5) % 2 == 0
				local blinkA = math.floor(nowClock * 3.2) % 2 == 0
				local turnLeft = seat.SteerFloat < -0.15
				local turnRight = seat.SteerFloat > 0.15
				local nightOn = false
				local okEnv, envSvc = pcall(function()
					return require(script.Parent.EnvironmentService)
				end)
				if okEnv and envSvc and envSvc.isNight then
					nightOn = envSvc.isNight() == true
				end
				for _, child in model:GetChildren() do
					if child:IsA("BasePart") then
						if child.Name == "TailL" or child.Name == "TailR" then
							child.Color = if isBraking then Color3.fromRGB(255, 42, 42) else Color3.fromRGB(180, 36, 36)
							child.Transparency = if isBraking then 0.04 elseif nightOn then 0.24 else 0.42
						elseif child.Name == "HeadL" or child.Name == "HeadR" then
							child.Material = if nightOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
							child.Transparency = if nightOn then 0.04 else 0.35
						elseif child.Name == "ReverseL" or child.Name == "ReverseR" then
							child.Transparency = if isReversing then 0.04 else 0.68
						elseif child.Name == "TurnL" then
							child.Transparency = if turnLeft and blinkA then 0.04 else 0.72
						elseif child.Name == "TurnR" then
							child.Transparency = if turnRight and blinkA then 0.04 else 0.72
						elseif child:GetAttribute("FlashGroup") == "A" then
							child.Transparency = if flashA then 0.04 else 0.55
						elseif child:GetAttribute("FlashGroup") == "B" then
							child.Transparency = if not flashA then 0.04 else 0.55
						elseif child.Name == "Wheel" or child.Name == "WheelRim" then
							local offset = child:GetAttribute("WheelOffset")
							local sw = child:FindFirstChild("SpinWeld")
							if typeof(offset) == "Vector3" and sw and sw:IsA("Weld") then
								local yawRad = if child:GetAttribute("FrontWheel") == true then frontSteer else 0
								sw.C0 = CFrame.new(offset)
									* CFrame.Angles(0, yawRad, 0)
									* CFrame.Angles(totalSpin, 0, 0)
							end
						elseif child.Name == "SteeringWheel" then
							local sOff = child:GetAttribute("SteerOffset")
							local sw = child:FindFirstChild("SteerWeld")
							if typeof(sOff) == "Vector3" and sw and sw:IsA("Weld") then
								sw.C0 = CFrame.new(sOff)
									* CFrame.Angles(-0.42, math.rad(90), 0)
									* CFrame.Angles(frontSteer * 2.4, 0, 0)
							end
						end
					end
				end
			else
				local driverId = vehicleDriver[id]
				if driverId then
					occupants[driverId] = nil
					vehicleDriver[id] = nil
					setVehiclePromptEnabled(model, true)
				end
				carSpeed[id] = 0
				carSteer[id] = 0
				driveVel.PlaneVelocity = Vector2.zero
				steerVel.AngularVelocity = Vector3.zero
				model:SetAttribute("SpeedKmh", 0)
				model:SetAttribute("Gear", "P")
			end
		end

		for userId, occ in occupants do
			if occ.kind ~= "Heli" and occ.kind ~= "Plane" then
				continue
			end
			local model = vehicles[occ.vehicleId]
			if not model or not model.PrimaryPart then
				continue
			end
			local player = Players:GetPlayerByUserId(userId)
			local character = if player then player.Character else nil
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local seat = getSeat(model)
			if not humanoid or humanoid.Health <= 0 or not seat or seat.Occupant ~= humanoid then
				vehicleDriver[occ.vehicleId] = nil
				occupants[userId] = nil
				aircraftInput[userId] = nil
				setVehiclePromptEnabled(model, true)
				local hs = heliState[occ.vehicleId]
				if hs then
					hs.vx, hs.vy, hs.vz = 0, 0, 0
				end
				local ps = planeState[occ.vehicleId]
				if ps then
					ps.speed, ps.throttle = 0, 0
				end
				continue
			end
			local inp = aircraftInput[userId] or { throttle = 0, pitch = 0, yaw = 0, roll = 0, ascend = 0 }
			local body = model.PrimaryPart
			local cf = body.CFrame
			if occ.kind == "Heli" then
				local cfg = GameplayModeConfig.HELI
				local st = heliState[occ.vehicleId]
				if not st then
					st = { vx = 0, vy = 0, vz = 0, yaw = 0, rotorAngle = 0 }
					heliState[occ.vehicleId] = st
				end
				local vx, vy, vz, newYaw, pitchTilt, rollTilt, airspeed = VehicleKinematicsRules.heliStep(
					st.vx,
					st.vy,
					st.vz,
					st.yaw,
					inp.throttle,
					inp.yaw,
					inp.ascend,
					inp.roll,
					cfg.maxSpeed,
					cfg.ascendSpeed,
					cfg.yawSpeed,
					dt
				)
				st.vx, st.vy, st.vz, st.yaw = vx, vy, vz, newYaw
				st.rotorAngle = (st.rotorAngle + (14 + airspeed * 0.25) * dt) % (math.pi * 2)
				local newPos = cf.Position + Vector3.new(vx, vy, vz) * dt
				local clampedY = math.clamp(newPos.Y, cfg.minAltitude, cfg.maxAltitude)
				if (clampedY == cfg.minAltitude and st.vy < 0) or (clampedY == cfg.maxAltitude and st.vy > 0) then
					st.vy = 0
				end
				newPos = Vector3.new(newPos.X, clampedY, newPos.Z)
				local newCf = CFrame.new(newPos) * CFrame.Angles(0, newYaw, 0) * CFrame.Angles(pitchTilt, 0, rollTilt)
				model:PivotTo(newCf)
				model:SetAttribute("SpeedKmh", math.floor(airspeed * 1.65 + 0.5))
				model:SetAttribute(
					"AircraftReadout",
					string.format("Alt %d ft · %d kts", math.floor(newPos.Y * 3.28), math.floor(airspeed * 0.9))
				)
				local spin = st.rotorAngle
				local rotor = model:FindFirstChild("Rotor")
				if rotor and rotor:IsA("BasePart") then
					rotor.CFrame = body.CFrame * CFrame.new(0, 2.75, 0) * CFrame.Angles(0, spin, 0)
				end
				local rotorCross = model:FindFirstChild("RotorCross")
				if rotorCross and rotorCross:IsA("BasePart") then
					rotorCross.CFrame = body.CFrame * CFrame.new(0, 2.75, 0) * CFrame.Angles(0, spin + math.pi / 2, 0)
				end
				local tailRotor = model:FindFirstChild("TailRotor")
				if tailRotor and tailRotor:IsA("BasePart") then
					tailRotor.CFrame = body.CFrame * CFrame.new(0.36, 1.45, 9.6) * CFrame.Angles(spin * 2.2, 0, 0)
				end
			else
				local cfg = GameplayModeConfig.PLANE
				local st = planeState[occ.vehicleId]
				if not st then
					st = { speed = 0, throttle = 0, pitch = 0, yaw = math.rad(-90), roll = 0, propAngle = 0 }
					planeState[occ.vehicleId] = st
				end
				local nextSpd, nextThr, nextPitch, nextYaw, nextRoll, isStalling = VehicleKinematicsRules.planeStep(
					st.speed,
					st.throttle,
					st.pitch,
					st.yaw,
					st.roll,
					inp.throttle,
					inp.pitch,
					inp.yaw,
					inp.roll,
					cf.Position.Y,
					cfg.minAltitude,
					cfg.maxSpeed,
					cfg.minTakeoffSpeed,
					cfg.pitchSpeed,
					cfg.yawSpeed,
					cfg.rollSpeed,
					dt,
					inp.ascend
				)
				st.speed, st.throttle, st.pitch, st.yaw, st.roll = nextSpd, nextThr, nextPitch, nextYaw, nextRoll
				st.propAngle = (st.propAngle + (8 + nextSpd * 0.35) * dt) % (math.pi * 2)
				local orient = CFrame.fromEulerAnglesYXZ(nextPitch, nextYaw, nextRoll)
				local climbLift = if inp.ascend > 0 and nextSpd >= cfg.minTakeoffSpeed * 0.8
					then Vector3.new(0, math.min(1, inp.ascend) * 14 * dt, 0)
					else Vector3.zero
				local newPos = cf.Position + orient.LookVector * nextSpd * dt + climbLift
				newPos = Vector3.new(newPos.X, math.clamp(newPos.Y, cfg.minAltitude, cfg.maxAltitude), newPos.Z)
				model:PivotTo(CFrame.new(newPos) * orient)
				model:SetAttribute("SpeedKmh", math.floor(nextSpd * 1.65 + 0.5))
				model:SetAttribute(
					"AircraftReadout",
					string.format(
						"THR %d%% · Alt %d ft%s",
						math.floor(nextThr * 100 + 0.5),
						math.floor(newPos.Y * 3.28),
						if isStalling then " · STALL" else ""
					)
				)
				local prop = model:FindFirstChild("Propeller")
				if prop and prop:IsA("BasePart") then
					prop.CFrame = body.CFrame * CFrame.new(0, -0.05, -8.22) * CFrame.Angles(0, 0, st.propAngle)
				end
				local propCross = model:FindFirstChild("PropellerCross")
				if propCross and propCross:IsA("BasePart") then
					propCross.CFrame = body.CFrame * CFrame.new(0, -0.05, -8.22) * CFrame.Angles(0, 0, st.propAngle)
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		PlayableVehicleService.releasePlayer(player)
	end)

	debugLog("[PlayableVehicleService] Ready")
end

return PlayableVehicleService
