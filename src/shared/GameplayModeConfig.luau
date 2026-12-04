--!strict
--[[
	Phase 11 — Manager / Citizen / Drive / Fly configuration.
]]

local GameplayModeConfig = {}

export type ModeId = "Manager" | "Citizen" | "Drive" | "Fly"

GameplayModeConfig.MODES = { "Manager", "Citizen", "Drive", "Fly" }

GameplayModeConfig.FOLDER_PLAYABLE = "PlayableVehicles"
GameplayModeConfig.FOLDER_INTERIORS = "Interiors"
GameplayModeConfig.FOLDER_AVIATION = "AviationPads"

-- Spawn pads near map center (grid cells) — created as physical pads at runtime
GameplayModeConfig.CAR_SPAWN_CELLS = {
	{ x = 64, z = 60 },
	{ x = 66, z = 60 },
	{ x = 68, z = 60 },
}
GameplayModeConfig.HELI_PAD_CELL = { x = 70, z = 70 }
GameplayModeConfig.RUNWAY_ORIGIN = { x = 50, z = 80 } -- runway extends +X
GameplayModeConfig.RUNWAY_LENGTH_CELLS = 16

GameplayModeConfig.MAX_CARS_PER_CITY = 6
GameplayModeConfig.MAX_PERSONAL_CARS = 2 -- per player (purchased)
GameplayModeConfig.CITIZEN_SPAWN_HEIGHT = 4
GameplayModeConfig.SAFE_EXIT_OFFSET = 6

-- Economy (city treasury — host city shared; validated server-side)
GameplayModeConfig.CAR_PURCHASE_COST = 2500
GameplayModeConfig.CAR_RECOVER_COST = 150
GameplayModeConfig.HELI_RENTAL_COST = 0 -- city service craft; no charge
GameplayModeConfig.PLANE_RENTAL_COST = 0

GameplayModeConfig.GARAGE_CELL = { x = 62, z = 60 }

-- Car (VehicleSeat)
GameplayModeConfig.CAR = {
	maxSpeed = 65,
	torque = 12000,
	turnSpeed = 2.4,
	size = Vector3.new(5.8, 1.8, 11.5),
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
	maxSpeed = 90,
	ascendSpeed = 40,
	yawSpeed = 1.8,
	size = Vector3.new(8, 3.2, 10),
	maxAltitude = 220,
	minAltitude = 2,
}

-- Airplane (scripted)
GameplayModeConfig.PLANE = {
	maxSpeed = 140,
	minTakeoffSpeed = 35,
	pitchSpeed = 0.9,
	yawSpeed = 0.7,
	rollSpeed = 1.1,
	size = Vector3.new(14, 3, 18),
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
