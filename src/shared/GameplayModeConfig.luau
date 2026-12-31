--!strict
--[[
	Phase 11 — Manager / Citizen / Drive / Fly configuration.
]]

local Config = require(script.Parent.Config)

local GameplayModeConfig = {}

local MAP_CENTER = math.floor(Config.MAP_CELLS / 2)

export type ModeId = "Manager" | "Citizen" | "Drive" | "Fly"

GameplayModeConfig.MODES = { "Manager", "Citizen", "Drive", "Fly" }

GameplayModeConfig.FOLDER_PLAYABLE = "PlayableVehicles"
GameplayModeConfig.FOLDER_INTERIORS = "Interiors"
GameplayModeConfig.FOLDER_AVIATION = "AviationPads"

-- Spawn pads near map center (anchored to spawn at MAP_CENTER) — created at runtime
GameplayModeConfig.CAR_SPAWN_CELLS = {
	{ x = MAP_CENTER, z = MAP_CENTER - 1 },
	{ x = MAP_CENTER + 2, z = MAP_CENTER - 4 },
	{ x = MAP_CENTER + 4, z = MAP_CENTER - 4 },
}
GameplayModeConfig.HELI_PAD_CELL = { x = MAP_CENTER + 6, z = MAP_CENTER + 6 }
GameplayModeConfig.RUNWAY_ORIGIN = { x = MAP_CENTER - 14, z = MAP_CENTER + 16 } -- runway extends +X
GameplayModeConfig.RUNWAY_LENGTH_CELLS = 16

GameplayModeConfig.MAX_CARS_PER_CITY = 6
GameplayModeConfig.MAX_PERSONAL_CARS = 2 -- per player (purchased)
GameplayModeConfig.CITIZEN_SPAWN_HEIGHT = 2.8
GameplayModeConfig.SAFE_EXIT_OFFSET = 6

-- Economy (city treasury — host city shared; validated server-side)
GameplayModeConfig.CAR_PURCHASE_COST = 2500
GameplayModeConfig.CAR_RECOVER_COST = 150
GameplayModeConfig.HELI_RENTAL_COST = 0 -- city service craft; no charge
GameplayModeConfig.PLANE_RENTAL_COST = 0

GameplayModeConfig.GARAGE_CELL = { x = MAP_CENTER - 2, z = MAP_CENTER - 4 }

-- Car (VehicleSeat)
GameplayModeConfig.CAR = {
	maxSpeed = 120,
	torque = 12000,
	turnSpeed = 2.9,
	size = Vector3.new(6.4, 5.2, 15.0),
	colors = {
		Color3.fromRGB(210, 70, 70),
		Color3.fromRGB(55, 100, 180),
		Color3.fromRGB(40, 40, 45),
		Color3.fromRGB(230, 230, 220),
		Color3.fromRGB(70, 150, 90),
	},
}

-- Helicopter (scripted)
GameplayModeConfig.HELI = {
	maxSpeed = 98,
	ascendSpeed = 48,
	yawSpeed = 2.1,
	size = Vector3.new(13, 5.2, 16),
	maxAltitude = 220,
	minAltitude = 2,
}

-- Airplane (scripted)
GameplayModeConfig.PLANE = {
	maxSpeed = 155,
	minTakeoffSpeed = 24,
	pitchSpeed = 1.15,
	yawSpeed = 0.9,
	rollSpeed = 1.25,
	size = Vector3.new(22, 4.8, 28),
	maxAltitude = 280,
	minAltitude = 2,
}

-- Interiors (teleport rooms above map)
GameplayModeConfig.INTERIOR_Y = 400
GameplayModeConfig.INTERIOR_TYPES = {
	House = true,
	Shop = true,
	OfficeLobby = true,
	PoliceLobby = true,
	HospitalLobby = true,
	ApartmentLobby = true,
}

GameplayModeConfig.INTERACTION_DISTANCE = 12
GameplayModeConfig.ENTER_PROMPT = "Enter"
GameplayModeConfig.EXIT_PROMPT = "Exit"
GameplayModeConfig.DRIVE_PROMPT = "Drive"
GameplayModeConfig.FLY_PROMPT = "Pilot"

return GameplayModeConfig
