--!strict
--[[
	Phase 7 — civic buildings, coverage caches, education/healthcare/waste metrics,
	service budgets. Server-authoritative placement.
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
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local ServiceUpgradeRules = require(ReplicatedStorage.Shared.ServiceUpgradeRules)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)

local PublicServiceService = {}

local civics: { [string]: Types.CivicBuildingData } = {}
local byCell: { [Types.CellKey]: string } = {}
local models: { [string]: Model } = {}
local nextId = 1

local budgets: Types.ServiceBudgets = {
	Power = ServiceConfig.BUDGET_DEFAULT,
	Water = ServiceConfig.BUDGET_DEFAULT,
	Transit = ServiceConfig.BUDGET_DEFAULT,
	Fire = ServiceConfig.BUDGET_DEFAULT,
	Police = ServiceConfig.BUDGET_DEFAULT,
	Healthcare = ServiceConfig.BUDGET_DEFAULT,
	Education = ServiceConfig.BUDGET_DEFAULT,
	Waste = ServiceConfig.BUDGET_DEFAULT,
}

local healthcareQuality = 55
local educationLevel = 40
local cleanliness = 70
local crimeRisk = 25
local wasteBacklog = 0

-- Coverage cache: cellKey → true for each service category
local coverFire: { [Types.CellKey]: boolean } = {}
local coverPolice: { [Types.CellKey]: boolean } = {}
local coverHealth: { [Types.CellKey]: boolean } = {}
local coverEdu: { [Types.CellKey]: boolean } = {}
local coverWaste: { [Types.CellKey]: boolean } = {}
local coverageDirty = true

local lastStats: Types.PublicServiceStats? = nil
local beforeDemolish: ((string) -> ())? = nil
local bonusRadiusFromDev = 0
local wasteGenMult = 1
local educationBonusFromDev = 0

function PublicServiceService.setBeforeDemolish(callback: (string) -> ())
	beforeDemolish = callback
end

local function folder(): Folder
	return MapService.getFolder(ServiceConfig.FOLDER_SERVICES)
end

local function budgetFor(category: Types.ServiceBudgetKey): number
	local b = budgets[category]
	return math.clamp(b or 1, ServiceConfig.BUDGET_MIN, ServiceConfig.BUDGET_MAX)
end

local Architecture = require(script.Parent.Architecture)

local function createModel(data: Types.CivicBuildingData): Model
	local def = ServiceConfig.CIVIC[data.kind]
	assert(def, "Unknown civic kind")
	local model = Instance.new("Model")
	model.Name = data.kind .. "_" .. data.id

	local terrain = require(script.Parent.TerrainService)
	local y = terrain.getWorldY(data.x, data.z) + Config.BUILDING_Y_OFFSET
	local storeys = math.max(1, math.ceil(def.height / 11))
	local ground = if def.category == "Fire" or def.category == "Waste" then 14.0 else 12.6
	local height = ground + (storeys - 1) * 11.0
	local hasWing = false
	for _, upgradeId in data.upgrades or {} do
		local upgrade = ServiceUpgradeRules.getDef(data.kind, upgradeId)
		if
			upgrade
			and upgrade.slot == "wing"
			and not ServiceUpgradeRules.hasUpgrade(data.disabledUpgrades, upgradeId)
		then
			hasWing = true
			break
		end
	end
	local wingW = 3
	local width = if hasWing then Config.GRID_SIZE - wingW - 1 else Config.GRID_SIZE - 2.6
	local faceDir = Architecture.roadDirection(data.x, data.z, 1)
	local faceRight = Vector3.new(-faceDir.Z, 0, faceDir.X)
	local center = GridUtil.gridToWorld(data.x, data.z, y + height / 2) - faceRight * (if hasWing then 1.45 else 0)
	model:SetAttribute("Storeys", storeys)
	model:SetAttribute("InteriorGroundHeight", ground)

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = true
	body.Material = if def.category == "Fire" or def.category == "Education"
		then Enum.Material.Brick
		else Enum.Material.SmoothPlastic
	body.Color = if data.operational then def.color else def.color:Lerp(Color3.new(0.3, 0.3, 0.3), 0.5)
	body.Size = Vector3.new(width, height, width)
	body.CFrame = CFrame.new(center)
	body:SetAttribute("CivicId", data.id)
	body:SetAttribute("CivicKind", data.kind)
	body:SetAttribute("GridX", data.x)
	body:SetAttribute("GridZ", data.z)
	body.Parent = model

	local foundation = Instance.new("Part")
	foundation.Name = "Foundation"
	foundation.Anchored = true
	foundation.CanCollide = true
	foundation.CastShadow = false
	foundation.Material = Enum.Material.Concrete
	foundation.Color = Color3.fromRGB(115, 118, 124)
	foundation.Size = Vector3.new(width * 1.08, 0.32, width * 1.08)
	foundation.Position = Vector3.new(center.X, y - 0.16, center.Z)
	foundation.Parent = model

	local roof = Instance.new("Part")
	roof.Name = "Roof"
	roof.Anchored = true
	roof.CanCollide = false
	roof.Material = if def.category == "Education" then Enum.Material.Slate else Enum.Material.Metal
	roof.Color = def.color:Lerp(Color3.new(0, 0, 0), 0.25)
	roof.Size = Vector3.new(width * 1.08, 0.55, width * 1.08)
	roof.Position = center + Vector3.new(0, height / 2 + 0.27, 0)
	roof.Parent = model

	local accent = Instance.new("Part")
	accent.Name = "Accent"
	accent.Anchored = true
	accent.CanCollide = false
	accent.Material = Enum.Material.Neon
	accent.Color = if def.category == "Healthcare"
		then Color3.fromRGB(220, 65, 65)
		elseif def.category == "Police" then Color3.fromRGB(65, 145, 240)
		else def.color:Lerp(Color3.new(1, 1, 1), 0.35)
	accent.Size = Vector3.new(Config.GRID_SIZE * 0.28, 0.5, 0.14)
	accent.CFrame = CFrame.lookAlong(center + faceDir * (width / 2 + 0.12) + Vector3.new(0, height * 0.34, 0), faceDir)
	accent.Parent = model

	local function addFeature(name: string, size: Vector3, cf: CFrame, col: Color3, mat: Enum.Material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = cf
		p.Color = col
		p.Material = mat
		p.Parent = model
		return p
	end

	-- Shared architectural corner pilasters & cornice trim for every civic facility
	local trimStone = def.color:Lerp(Color3.fromRGB(228, 224, 214), 0.55)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			addFeature(
				"CivicPilaster",
				Vector3.new(0.55, height, 0.55),
				CFrame.lookAlong(
					center + faceRight * (sx * (width * 0.5 - 0.12)) + faceDir * (sz * (width * 0.5 - 0.12)),
					faceDir
				),
				trimStone,
				Enum.Material.Concrete
			)
		end
	end
	addFeature(
		"CivicCornice",
		Vector3.new(width * 1.05, 0.36, width * 1.05),
		CFrame.new(center + Vector3.new(0, height / 2 - 0.18, 0)),
		trimStone,
		Enum.Material.Concrete
	)

	if def.category == "Fire" then
		-- Twin roll-up apparatus bay doors, yellow safety apron, station fascia & hose tower with roof
		local bayH = math.min(height - 2.2, 6.4)
		for _, bayOff in { -width * 0.25, width * 0.25 } do
			addFeature(
				"ApparatusBay",
				Vector3.new(3.1, bayH, 0.2),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.1)
						+ faceRight * bayOff
						+ Vector3.new(0, -height / 2 + bayH / 2 + 0.2, 0),
					faceDir
				),
				Color3.fromRGB(168, 44, 40),
				Enum.Material.Metal
			)
			addFeature(
				"BayIndicator",
				Vector3.new(0.42, 0.26, 0.24),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.16)
						+ faceRight * bayOff
						+ Vector3.new(0, -height / 2 + bayH + 0.45, 0),
					faceDir
				),
				Color3.fromRGB(245, 68, 54),
				Enum.Material.Neon
			)
			addFeature(
				"BayApron",
				Vector3.new(3.3, 0.14, 1.4),
				CFrame.lookAlong(
					center + faceDir * (width / 2 + 0.72) + faceRight * bayOff + Vector3.new(0, -height / 2 + 0.08, 0),
					faceDir
				),
				Color3.fromRGB(230, 185, 55),
				Enum.Material.Concrete
			)
		end
		addFeature(
			"StationFascia",
			Vector3.new(width * 0.78, 0.55, 0.26),
			CFrame.lookAlong(
				center + faceDir * (width / 2 + 0.14) + Vector3.new(0, -height / 2 + bayH + 0.95, 0),
				faceDir
			),
			Color3.fromRGB(48, 52, 60),
			Enum.Material.Metal
		)
		addFeature(
			"HoseTower",
			Vector3.new(2.6, 5.2, 2.6),
			CFrame.lookAlong(center - faceRight * (width * 0.28) + Vector3.new(0, height / 2 + 2.6, 0), faceDir),
			Color3.fromRGB(154, 72, 58),
			Enum.Material.Brick
		)
		addFeature(
			"TowerRoof",
			Vector3.new(3.1, 0.5, 3.1),
			CFrame.lookAlong(center - faceRight * (width * 0.28) + Vector3.new(0, height / 2 + 5.4, 0), faceDir),
			Color3.fromRGB(58, 66, 76),
			Enum.Material.Slate
		)
		addFeature(
			"FireBeacon",
			Vector3.new(0.85, 0.75, 0.85),
			CFrame.new(center - faceRight * (width * 0.28) + Vector3.new(0, height / 2 + 6.0, 0)),
			Color3.fromRGB(240, 68, 56),
			Enum.Material.Neon
		)
	elseif def.category == "Police" then
		-- Stepped limestone portico, frieze crest, precinct globes, security bollards & rooftop radar
		local pillarH = PlayerScaleRules.PUBLIC_DOOR_HEIGHT + 0.58
		for _, side in { -1, 1 } do
			addFeature(
				"PorticoPillar",
				Vector3.new(0.5, pillarH, 0.5),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.68)
						+ faceRight * (side * (PlayerScaleRules.PUBLIC_DOOR_WIDTH / 2 + 0.68))
						+ Vector3.new(0, -height / 2 + pillarH / 2, 0),
					faceDir
				),
				Color3.fromRGB(224, 224, 228),
				Enum.Material.Concrete
			)
			addFeature(
				"PrecinctLamp",
				Vector3.new(0.65, 0.65, 0.65),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.72)
						+ faceRight * (side * (PlayerScaleRules.PUBLIC_DOOR_WIDTH / 2 + 0.68))
						+ Vector3.new(0, -height / 2 + 2.4, 0),
					faceDir
				),
				Color3.fromRGB(72, 162, 250),
				Enum.Material.Neon
			)
			addFeature(
				"CivicBollard",
				Vector3.new(0.32, 1.35, 0.32),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 1.15)
						+ faceRight * (side * (PlayerScaleRules.PUBLIC_DOOR_WIDTH / 2 + 1.15))
						+ Vector3.new(0, -height / 2 + 0.68, 0),
					faceDir
				),
				Color3.fromRGB(64, 72, 84),
				Enum.Material.Metal
			)
		end
		addFeature(
			"PorticoRoof",
			Vector3.new(PlayerScaleRules.PUBLIC_DOOR_WIDTH + 2.4, 0.48, 1.8),
			CFrame.lookAlong(
				center + faceDir * (width / 2 + 0.72) + Vector3.new(0, -height / 2 + pillarH + 0.24, 0),
				faceDir
			),
			Color3.fromRGB(220, 222, 226),
			Enum.Material.Concrete
		)
		addFeature(
			"PrecinctCrest",
			Vector3.new(PlayerScaleRules.PUBLIC_DOOR_WIDTH + 0.8, 0.42, 0.22),
			CFrame.lookAlong(
				center + faceDir * (width / 2 + 1.56) + Vector3.new(0, -height / 2 + pillarH + 0.24, 0),
				faceDir
			),
			Color3.fromRGB(212, 175, 76),
			Enum.Material.Metal
		)
		addFeature(
			"CommsMast",
			Vector3.new(0.42, 4.6, 0.42),
			CFrame.new(center + Vector3.new(0, height / 2 + 2.6, 0)),
			Color3.fromRGB(96, 104, 114),
			Enum.Material.Metal
		)
		addFeature(
			"RadarDome",
			Vector3.new(1.55, 1.55, 1.55),
			CFrame.new(center + faceRight * (width * 0.26) + Vector3.new(0, height / 2 + 1.25, 0)),
			Color3.fromRGB(232, 236, 240),
			Enum.Material.SmoothPlastic
		).Shape =
			Enum.PartType.Ball
		addFeature(
			"CommsBeacon",
			Vector3.new(0.6, 0.6, 0.6),
			CFrame.new(center + Vector3.new(0, height / 2 + 5.1, 0)),
			Color3.fromRGB(68, 152, 245),
			Enum.Material.Neon
		)
	elseif def.category == "Healthcare" then
		-- Arrival canopy portico, glowing ER strip, facade louvers, Red Cross & Hospital helipad
		local pillarH = PlayerScaleRules.PUBLIC_DOOR_HEIGHT + 0.58
		for _, side in { -1, 1 } do
			addFeature(
				"PorticoPillar",
				Vector3.new(0.48, pillarH, 0.48),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.68)
						+ faceRight * (side * (PlayerScaleRules.PUBLIC_DOOR_WIDTH / 2 + 0.68))
						+ Vector3.new(0, -height / 2 + pillarH / 2, 0),
					faceDir
				),
				Color3.fromRGB(228, 232, 236),
				Enum.Material.Concrete
			)
		end
		addFeature(
			"MedicalCanopy",
			Vector3.new(PlayerScaleRules.PUBLIC_DOOR_WIDTH + 2.4, 0.42, 1.8),
			CFrame.lookAlong(
				center + faceDir * (width / 2 + 0.9) + Vector3.new(0, -height / 2 + pillarH + 0.2, 0),
				faceDir
			),
			Color3.fromRGB(220, 228, 234),
			Enum.Material.Metal
		)
		addFeature(
			"EmergencyStrip",
			Vector3.new(PlayerScaleRules.PUBLIC_DOOR_WIDTH + 2.2, 0.16, 0.14),
			CFrame.lookAlong(
				center + faceDir * (width / 2 + 1.82) + Vector3.new(0, -height / 2 + pillarH + 0.2, 0),
				faceDir
			),
			Color3.fromRGB(228, 56, 56),
			Enum.Material.Neon
		)
		addFeature(
			"SunshadeFin",
			Vector3.new(width * 0.82, 0.18, 0.55),
			CFrame.lookAlong(center + faceDir * (width / 2 + 0.28) + Vector3.new(0, height * 0.12, 0), faceDir),
			Color3.fromRGB(186, 202, 214),
			Enum.Material.Metal
		)
		local crossPos = center + faceDir * (width / 2 + 0.16) + Vector3.new(0, height * 0.28, 0)
		addFeature(
			"MedicalCrossH",
			Vector3.new(2.2, 0.68, 0.22),
			CFrame.lookAlong(crossPos, faceDir),
			Color3.fromRGB(224, 52, 52),
			Enum.Material.Neon
		)
		addFeature(
			"MedicalCrossV",
			Vector3.new(0.68, 2.2, 0.22),
			CFrame.lookAlong(crossPos, faceDir),
			Color3.fromRGB(224, 52, 52),
			Enum.Material.Neon
		)
		addFeature(
			"RoofPenthouse",
			Vector3.new(width * 0.48, 1.8, width * 0.44),
			CFrame.new(center + Vector3.new(0, height / 2 + 1.2, 0)),
			Color3.fromRGB(196, 206, 214),
			Enum.Material.Concrete
		)
		if data.kind == "Hospital" then
			addFeature(
				"HelipadMark",
				Vector3.new(width * 0.36, 0.14, width * 0.36),
				CFrame.new(center + Vector3.new(0, height / 2 + 2.15, 0)),
				Color3.fromRGB(240, 198, 62),
				Enum.Material.Neon
			)
		end
	elseif def.category == "Education" then
		-- Classical front pediment with clock dial, hipped roof cap, copper cupola & flagpole
		addFeature(
			"SchoolRoofCap",
			Vector3.new(width * 0.84, 0.85, width * 0.84),
			CFrame.new(center + Vector3.new(0, height / 2 + 0.85, 0)),
			Color3.fromRGB(68, 78, 88),
			Enum.Material.Slate
		)
		addFeature(
			"Pediment",
			Vector3.new(width * 0.62, 1.5, 1.1),
			CFrame.lookAlong(center + faceDir * (width * 0.25) + Vector3.new(0, height / 2 + 1.4, 0), faceDir),
			def.color:Lerp(Color3.fromRGB(232, 226, 212), 0.38),
			Enum.Material.Concrete
		)
		addFeature(
			"SchoolClock",
			Vector3.new(1.15, 1.15, 0.25),
			CFrame.lookAlong(center + faceDir * (width * 0.25 + 0.56) + Vector3.new(0, height / 2 + 1.45, 0), faceDir),
			Color3.fromRGB(255, 226, 168),
			Enum.Material.Neon
		)
		addFeature(
			"BellCupola",
			Vector3.new(2.4, 2.6, 2.4),
			CFrame.new(center + Vector3.new(0, height / 2 + 2.2, 0)),
			Color3.fromRGB(84, 140, 126),
			Enum.Material.Metal
		)
		local polePos = center
			+ faceDir * (width / 2 + 1.05)
			- faceRight * (width * 0.36)
			+ Vector3.new(0, -height / 2 + 4.0, 0)
		addFeature(
			"SchoolFlagpole",
			Vector3.new(0.14, 8.0, 0.14),
			CFrame.new(polePos),
			Color3.fromRGB(218, 222, 228),
			Enum.Material.Metal
		)
		addFeature(
			"SchoolPennant",
			Vector3.new(1.4, 0.85, 0.08),
			CFrame.lookAlong(polePos + faceRight * 0.72 + Vector3.new(0, 3.2, 0), faceDir),
			Color3.fromRGB(58, 134, 208),
			Enum.Material.Fabric
		)
		for _, side in { -1, 1 } do
			addFeature(
				"PorticoPillar",
				Vector3.new(0.45, PlayerScaleRules.PUBLIC_DOOR_HEIGHT + 0.5, 0.45),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.58)
						+ faceRight * (side * (PlayerScaleRules.PUBLIC_DOOR_WIDTH / 2 + 0.55))
						+ Vector3.new(0, -height / 2 + (PlayerScaleRules.PUBLIC_DOOR_HEIGHT + 0.5) / 2, 0),
					faceDir
				),
				Color3.fromRGB(232, 228, 218),
				Enum.Material.Marble
			)
		end
	elseif def.category == "Waste" then
		-- Sawtooth monitor roof, twin exhaust stacks, tipping canopy, bollards & sorting hoppers
		addFeature(
			"RoofMonitor",
			Vector3.new(width * 0.58, 1.9, width * 0.54),
			CFrame.new(center + Vector3.new(0, height / 2 + 1.35, 0)),
			Color3.fromRGB(82, 90, 96),
			Enum.Material.Metal
		)
		addFeature(
			"TippingCanopy",
			Vector3.new(width * 0.72, 0.28, 1.4),
			CFrame.lookAlong(center + faceDir * (width / 2 + 0.7) + Vector3.new(0, -height / 2 + 5.8, 0), faceDir),
			Color3.fromRGB(68, 76, 86),
			Enum.Material.Metal
		)
		local hopperColors = {
			Color3.fromRGB(52, 132, 204),
			Color3.fromRGB(64, 152, 86),
			Color3.fromRGB(224, 168, 54),
		}
		for idx, col in hopperColors do
			addFeature(
				"RecyclingHopper",
				Vector3.new(1.35, 1.45, 1.0),
				CFrame.lookAlong(
					center
						+ faceDir * (width / 2 + 0.75)
						+ faceRight * ((idx - 2) * 2.2)
						+ Vector3.new(0, -height / 2 + 0.72, 0),
					faceDir
				),
				col,
				Enum.Material.Metal
			)
		end
		for _, sx in { -width * 0.24, width * 0.24 } do
			addFeature(
				"WasteStack",
				Vector3.new(1.1, 4.2, 1.1),
				CFrame.new(center + faceRight * sx + Vector3.new(0, height / 2 + 2.5, 0)),
				Color3.fromRGB(98, 104, 110),
				Enum.Material.Metal
			)
			addFeature(
				"Bollard",
				Vector3.new(0.42, 1.5, 0.42),
				CFrame.lookAlong(
					center + faceDir * (width / 2 + 0.65) + faceRight * sx + Vector3.new(0, -height / 2 + 0.75, 0),
					faceDir
				),
				Color3.fromRGB(232, 186, 52),
				Enum.Material.Metal
			)
		end
	end

	-- Modular civic service upgrades (wing annex + roof extension)
	if data.upgrades and #data.upgrades > 0 then
		for _, upgradeId in data.upgrades do
			local upg = ServiceUpgradeRules.getDef(data.kind, upgradeId)
			if not upg or ServiceUpgradeRules.hasUpgrade(data.disabledUpgrades, upgradeId) then
				continue
			end
			if upg.slot == "wing" then
				local wingH = ground - 0.25
				local wingD = width * 0.56
				local wingPos = center
					+ faceRight * (width / 2 + wingW / 2 - 0.1)
					+ Vector3.new(0, -height / 2 + wingH / 2, 0)
				local wing = addFeature(
					"UpgradeWing_" .. upg.id,
					Vector3.new(wingW, wingH, wingD),
					CFrame.lookAlong(wingPos, faceDir),
					def.color:Lerp(Color3.fromRGB(230, 232, 236), 0.25),
					body.Material
				)
				wing.CanCollide = true
				addFeature(
					"UpgradeWingRoof_" .. upg.id,
					Vector3.new(wingW + 0.3, 0.35, wingD + 0.3),
					CFrame.lookAlong(wingPos + Vector3.new(0, wingH / 2 + 0.17, 0), faceDir),
					def.color:Lerp(Color3.new(0, 0, 0), 0.22),
					Enum.Material.Metal
				)
				addFeature(
					"UpgradeWingTrim_" .. upg.id,
					Vector3.new(wingW * 0.72, 2.2, 0.14),
					CFrame.lookAlong(
						wingPos + faceDir * (wingD / 2 + 0.08) + Vector3.new(0, -wingH / 2 + 1.4, 0),
						faceDir
					),
					Color3.fromRGB(52, 58, 66),
					Enum.Material.Metal
				)
			elseif upg.slot == "roof" then
				local roofTop = center + Vector3.new(0, height / 2 + 0.55, 0)
				if data.kind == "Hospital" then
					addFeature(
						"UpgradeHelipad_" .. upg.id,
						Vector3.new(width * 0.52, 0.35, width * 0.52),
						CFrame.new(roofTop + Vector3.new(0, 0.25, 0)),
						Color3.fromRGB(70, 82, 96),
						Enum.Material.Concrete
					)
					addFeature(
						"UpgradeHelipadRing_" .. upg.id,
						Vector3.new(width * 0.34, 0.08, width * 0.34),
						CFrame.new(roofTop + Vector3.new(0, 0.45, 0)),
						Color3.fromRGB(240, 200, 70),
						Enum.Material.Neon
					)
				elseif data.kind == "FireStation" or data.kind == "PoliceStation" then
					addFeature(
						"UpgradeTower_" .. upg.id,
						Vector3.new(2.2, 4.6, 2.2),
						CFrame.new(roofTop + faceRight * (-width * 0.24) + Vector3.new(0, 2.3, 0)),
						Color3.fromRGB(210, 215, 222),
						Enum.Material.Metal
					)
					addFeature(
						"UpgradeBeacon_" .. upg.id,
						Vector3.new(0.9, 0.8, 0.9),
						CFrame.new(roofTop + faceRight * (-width * 0.24) + Vector3.new(0, 4.9, 0)),
						if data.kind == "FireStation" then Color3.fromRGB(235, 80, 60) else Color3.fromRGB(65, 145, 240),
						Enum.Material.Neon
					)
				else
					addFeature(
						"UpgradeRoofAnnex_" .. upg.id,
						Vector3.new(width * 0.44, 2.2, width * 0.44),
						CFrame.new(roofTop + faceRight * (-width * 0.16) + Vector3.new(0, 1.1, 0)),
						def.color:Lerp(Color3.fromRGB(205, 215, 224), 0.3),
						Enum.Material.Glass
					)
				end
			end
		end
	end

	model.PrimaryPart = body
	model:SetAttribute("CivicId", data.id)
	model:SetAttribute("CivicKind", data.kind)
	model:SetAttribute("DisplayName", def.displayName)
	Architecture.addEntrance(model, body, "civic:" .. data.id, def.displayName, def.category, data.x, data.z, function()
		return if data.operational then "Service operational" else "Service unavailable"
	end)
	Architecture.decorate(model, body, data.kind, def.displayName, data.x, data.z, 1, 1, nil, nil, faceDir)
	model.Parent = folder()
	return model
end

local function markCoverageDirty()
	coverageDirty = true
end

local function paintCoverage(store: { [Types.CellKey]: boolean }, ox: number, oz: number, radius: number)
	for dx = -radius, radius do
		for dz = -radius, radius do
			local x, z = ox + dx, oz + dz
			if GridUtil.inBounds(x, z) then
				store[GridUtil.cellKey(x, z)] = true
			end
		end
	end
end

local function rebuildCoverage()
	coverFire = {}
	coverPolice = {}
	coverHealth = {}
	coverEdu = {}
	coverWaste = {}
	for _, c in civics do
		if not c.operational then
			continue
		end
		local def = ServiceConfig.CIVIC[c.kind]
		if not def then
			continue
		end
		local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
		local rad =
			math.floor((def.radius + upgBonus.radiusBonus + bonusRadiusFromDev) * (0.7 + 0.3 * budgetFor(def.category)))
		if def.category == "Fire" then
			paintCoverage(coverFire, c.x, c.z, rad)
		elseif def.category == "Police" then
			paintCoverage(coverPolice, c.x, c.z, rad)
		elseif def.category == "Healthcare" then
			paintCoverage(coverHealth, c.x, c.z, rad)
		elseif def.category == "Education" then
			paintCoverage(coverEdu, c.x, c.z, rad)
		elseif def.category == "Waste" then
			paintCoverage(coverWaste, c.x, c.z, rad)
		end
	end
	coverageDirty = false
end

local function ensureCoverage()
	if coverageDirty then
		rebuildCoverage()
	end
end

local initialized = false
function PublicServiceService.init()
	if initialized then
		return
	end
	initialized = true
	folder()
	debugLog("[PublicServiceService] Ready")
end

function PublicServiceService.getBudgets(): Types.ServiceBudgets
	return table.clone(budgets)
end

function PublicServiceService.setBudget(key: string, value: number): (boolean, string?, Types.ServiceBudgets?)
	if key ~= "Fire" and key ~= "Police" and key ~= "Healthcare" and key ~= "Education" and key ~= "Waste" then
		return false, "Invalid budget key", nil
	end
	if typeof(value) ~= "number" or value ~= value then
		return false, "Invalid budget value", nil
	end
	budgets[key :: Types.ServiceBudgetKey] = math.clamp(value, ServiceConfig.BUDGET_MIN, ServiceConfig.BUDGET_MAX)
	if lastStats then
		lastStats.budgets = PublicServiceService.getBudgets()
	end
	markCoverageDirty()
	return true, "Budget updated", PublicServiceService.getBudgets()
end

function PublicServiceService.setPolicyModifiers(radiusBonus: number, wasteMult: number, eduBonus: number?)
	local changed = false
	if radiusBonus ~= bonusRadiusFromDev then
		bonusRadiusFromDev = radiusBonus
		changed = true
	end
	wasteGenMult = math.clamp(wasteMult, 0.3, 2)
	educationBonusFromDev = eduBonus or 0
	if changed then
		markCoverageDirty()
	end
end

function PublicServiceService.getEffectiveRadius(c: Types.CivicBuildingData): number
	local def = ServiceConfig.CIVIC[c.kind]
	if not def then
		return 0
	end
	local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
	return math.floor((def.radius + upgBonus.radiusBonus + bonusRadiusFromDev) * (0.7 + 0.3 * budgetFor(def.category)))
end

function PublicServiceService.getEffectiveCapacity(c: Types.CivicBuildingData): number
	local def = ServiceConfig.CIVIC[c.kind]
	if not def then
		return 0
	end
	local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
	return math.floor((def.capacity + upgBonus.capacityBonus) * budgetFor(def.category) + 0.5)
end

function PublicServiceService.getEffectiveMaintenance(c: Types.CivicBuildingData): number
	local def = ServiceConfig.CIVIC[c.kind]
	if not def then
		return 0
	end
	local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
	return (def.maintenance + upgBonus.maintenanceBonus) * budgetFor(def.category)
end

function PublicServiceService.upgradeCivic(
	_player: Player,
	civicId: string,
	upgradeId: string,
	enabled: boolean
): Types.ActionResult
	local UtilityService = require(script.Parent.UtilityService)
	local civic = civics[civicId]
	local data = civic or UtilityService.getFacility(civicId)
	if not data then
		return { ok = false, message = "Service building not found" }
	end
	local plan, reason = ServiceUpgradeRules.plan(data.kind, data.upgrades, data.disabledUpgrades, upgradeId, enabled)
	if not plan then
		return { ok = false, message = reason }
	end
	if not EconomyService.trySpend(plan.cost, "Service upgrade: " .. upgradeId) then
		return { ok = false, message = "Insufficient funds", cost = plan.cost }
	end

	data.upgrades = plan.upgrades
	data.disabledUpgrades = plan.disabledUpgrades
	if civic then
		if models[civicId] then
			Architecture.destroy(models[civicId])
		end
		models[civicId] = createModel(civic)
		markCoverageDirty()
	else
		UtilityService.refreshFacility(civicId)
	end
	return { ok = true, message = plan.message, cost = plan.cost, money = EconomyService.getMoney() }
end

function PublicServiceService.setBudgets(raw: any): boolean
	local changes = require(ReplicatedStorage.Shared.CityDashboardRules).validateFunding(raw)
	if not changes then
		return false
	end
	for key, value in changes do
		budgets[key] = value
	end
	if lastStats then
		lastStats.budgets = PublicServiceService.getBudgets()
	end
	markCoverageDirty()
	return true
end

function PublicServiceService.getCivicAt(x: number, z: number): Types.CivicBuildingData?
	local id = byCell[GridUtil.cellKey(x, z)]
	return if id then civics[id] else nil
end

function PublicServiceService.getCivics(): { [string]: Types.CivicBuildingData }
	return civics
end

function PublicServiceService.isCovered(category: string, x: number, z: number): boolean
	ensureCoverage()
	local key = GridUtil.cellKey(x, z)
	if category == "Fire" then
		return coverFire[key] == true
	elseif category == "Police" then
		return coverPolice[key] == true
	elseif category == "Healthcare" then
		return coverHealth[key] == true
	elseif category == "Education" then
		return coverEdu[key] == true
	elseif category == "Waste" then
		return coverWaste[key] == true
	end
	return false
end

function PublicServiceService.findNearestStation(
	category: Types.ServiceBudgetKey,
	x: number,
	z: number
): Types.CivicBuildingData?
	local best: Types.CivicBuildingData? = nil
	local bestDist = math.huge
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def and def.category == category and c.operational then
			local d = math.max(math.abs(c.x - x), math.abs(c.z - z))
			if d < bestDist then
				bestDist = d
				best = c
			end
		end
	end
	return best
end

--- Spawn civic without charging (mega-project completion).
function PublicServiceService.spawnCompleted(kind: string, x: number, z: number): boolean
	local def = ServiceConfig.CIVIC[kind]
	if not def then
		return false
	end
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) or GridService.hasRoad(x, z) then
		return false
	end
	local key = GridUtil.cellKey(x, z)
	if byCell[key] then
		return false
	end
	local occ = GridService.get(x, z)
	if occ.parking or (occ.buildingId and not string.find(occ.buildingId, "mega", 1, true)) then
		return false
	end
	local id = string.format("svc%d", nextId)
	nextId += 1
	local data: Types.CivicBuildingData = {
		id = id,
		kind = kind :: Types.CivicKind,
		x = x,
		z = z,
		operational = true,
		staffed = true,
	}
	civics[id] = data
	byCell[key] = id
	models[id] = createModel(data)
	GridService.setBuilding(x, z, id)
	markCoverageDirty()
	return true
end

function PublicServiceService.placeCivic(_player: Player, kind: string, x: number, z: number): Types.ActionResult
	local lock = require(script.Parent.EconomicPolicyService).checkConstruction(kind)
	if lock then
		return { ok = false, message = lock }
	end
	local okProg, ProgressionService = pcall(function()
		return require(script.Parent.ProgressionService)
	end)
	if okProg and ProgressionService and ProgressionService.checkUnlock then
		local tierLock = ProgressionService.checkUnlock("Service", kind)
		if tierLock then
			return { ok = false, message = tierLock }
		end
	end
	local def = ServiceConfig.CIVIC[kind]
	if not def then
		return { ok = false, message = "Unknown civic building" }
	end
	x, z = math.floor(x), math.floor(z)
	if not GridUtil.inBounds(x, z) then
		return { ok = false, message = "Out of bounds" }
	end
	if GridService.hasRoad(x, z) or GridService.hasBuilding(x, z) then
		return { ok = false, message = "Cell occupied" }
	end
	if byCell[GridUtil.cellKey(x, z)] then
		return { ok = false, message = "Service already here" }
	end
	-- Utility facilities check
	local UtilityService = require(script.Parent.UtilityService)
	if UtilityService.getFacilityAt(x, z) or UtilityService.getConduitAt(x, z) then
		return { ok = false, message = "Utilities occupy this cell" }
	end
	if not GridService.hasRoadAccess(x, z) then
		return { ok = false, message = "Needs adjacent road access" }
	end
	if not EconomyService.canAfford(def.cost) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end
	if not EconomyService.trySpend(def.cost, def.displayName) then
		return { ok = false, message = "Payment failed", cost = def.cost }
	end

	if not PublicServiceService.spawnCompleted(kind, x, z) then
		EconomyService.refund(def.cost, "Civic place failed")
		return { ok = false, message = "Could not place civic" }
	end

	return {
		ok = true,
		message = def.displayName .. " built",
		cost = def.cost,
		money = EconomyService.getMoney(),
	}
end

function PublicServiceService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	local key = GridUtil.cellKey(x, z)
	local id = byCell[key]
	if not id then
		return nil
	end
	if beforeDemolish then
		beforeDemolish(id)
	end
	local data = civics[id]
	local def = if data then ServiceConfig.CIVIC[data.kind] else nil
	if models[id] then
		Architecture.destroy(models[id])
	end
	civics[id] = nil
	models[id] = nil
	byCell[key] = nil
	local occ = GridService.get(x, z)
	if occ.buildingId == id then
		GridService.setBuilding(x, z, nil)
	end
	markCoverageDirty()
	if doRefund and def then
		EconomyService.refund(math.floor(def.cost * 0.35), "Service demolition refund")
	end
	return { ok = true, message = "Service removed", money = EconomyService.getMoney() }
end

function PublicServiceService.getMaintenanceByCategory(): { [string]: number }
	local out = {
		Fire = 0,
		Police = 0,
		Healthcare = 0,
		Education = 0,
		Waste = 0,
	}
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def then
			local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
			local baseCost = def.maintenance + upgBonus.maintenanceBonus
			if c.operational then
				out[def.category] += baseCost * budgetFor(def.category)
			elseif not c.staffed and GridService.hasRoadAccess(c.x, c.z) then
				-- Underfunded road-connected facilities still incur a 25% standby upkeep
				out[def.category] += baseCost * 0.25
			end
		end
	end
	return out
end

function PublicServiceService.getTotalMaintenance(): number
	local sum = 0
	for _, v in PublicServiceService.getMaintenanceByCategory() do
		sum += v
	end
	return sum
end

function PublicServiceService.getEducationLevel(): number
	return educationLevel
end

function PublicServiceService.getHealthcareQuality(): number
	return healthcareQuality
end

function PublicServiceService.getCleanliness(): number
	return cleanliness
end

function PublicServiceService.getCrimeRisk(): number
	return crimeRisk
end

function PublicServiceService.getWasteBacklog(): number
	return wasteBacklog
end

function PublicServiceService.setWasteBacklog(v: number)
	wasteBacklog = math.max(0, v)
end

--- Effective response capacity factor for a category (budget + upgraded station capacity weight).
function PublicServiceService.getEffectiveness(category: Types.ServiceBudgetKey): number
	local capacityWeight = 0
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def and def.category == category and c.operational then
			local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
			capacityWeight += 1 + upgBonus.capacityBonus / math.max(1, def.capacity)
		end
	end
	if capacityWeight <= 0 then
		return 0
	end
	return math.clamp(budgetFor(category) * math.min(1.2, 0.5 + capacityWeight * 0.25), 0, 1.5)
end

local function coverageShare(store: { [Types.CellKey]: boolean }, buildings: { [string]: Types.BuildingData }): number
	local total = 0
	local covered = 0
	for _, b in buildings do
		total += 1
		if store[GridUtil.cellKey(b.x, b.z)] then
			covered += 1
		end
	end
	if total == 0 then
		return 1
	end
	return covered / total
end

function PublicServiceService.simulationTick(
	agg: Types.CityAggregates,
	buildings: { [string]: Types.BuildingData },
	happiness: number,
	activeCrime: number,
	activeFires: number
): Types.PublicServiceStats
	-- Update staffing & operational status before computing coverage and capacities
	local statusChanged = false
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if def then
			local wasOp = c.operational
			c.staffed = budgetFor(def.category) >= 0.65
			c.operational = c.staffed and GridService.hasRoadAccess(c.x, c.z)
			if c.operational ~= wasOp then
				statusChanged = true
			end
		end
	end
	if statusChanged then
		markCoverageDirty()
	end
	ensureCoverage()

	local fireShare = coverageShare(coverFire, buildings)
	local policeShare = coverageShare(coverPolice, buildings)
	local healthShare = coverageShare(coverHealth, buildings)
	local eduShare = coverageShare(coverEdu, buildings)
	local wasteShare = coverageShare(coverWaste, buildings)

	-- Capacities
	local healthCap = 0
	local eduCap = 0
	local wasteCap = 0
	local recycleCap = 0
	local counts = {
		fire = 0,
		police = 0,
		clinic = 0,
		hospital = 0,
		school = 0,
		waste = 0,
	}
	for _, c in civics do
		local def = ServiceConfig.CIVIC[c.kind]
		if not def or not c.operational then
			continue
		end
		local eff = budgetFor(def.category)
		local upgBonus = ServiceUpgradeRules.computeBonuses(c.kind, c.upgrades, c.disabledUpgrades)
		local effectiveCap = def.capacity + upgBonus.capacityBonus
		if def.category == "Fire" then
			counts.fire += 1
		elseif def.category == "Police" then
			counts.police += 1
		elseif def.category == "Healthcare" then
			healthCap += effectiveCap * eff
			if c.kind == "Hospital" then
				counts.hospital += 1
			else
				counts.clinic += 1
			end
		elseif def.category == "Education" then
			eduCap += effectiveCap * eff
			counts.school += 1
		elseif def.category == "Waste" then
			wasteCap += effectiveCap * eff
			counts.waste += 1
			if c.kind == "RecyclingCenter" then
				recycleCap += effectiveCap * ServiceConfig.RECYCLE_EFFICIENCY * eff
			end
		end
	end

	local healthNeed = agg.population * ServiceConfig.HEALTH_NEED_PER_POP
	local eduNeed = agg.population * ServiceConfig.EDU_NEED_PER_POP
	local wasteGen = (
		agg.population * ServiceConfig.WASTE_PER_RESIDENT + agg.totalJobsFilled * ServiceConfig.WASTE_PER_JOB
	) * wasteGenMult

	local healthRatio = if healthNeed > 0
		then math.clamp(healthCap / healthNeed, 0, 1.5)
		elseif healthCap > 0 then 1
		else 0.5
	local eduRatio = if eduNeed > 0 then math.clamp(eduCap / eduNeed, 0, 1.5) else 0.5

	local recycle = math.min(wasteGen, recycleCap)
	local remaining = math.max(0, wasteGen - recycle)
	local processed = math.min(remaining + wasteBacklog, wasteCap) + recycle
	wasteBacklog = math.max(0, wasteBacklog + wasteGen - processed)

	local healthTarget = math.clamp(35 + healthRatio * 50 + healthShare * 15, 0, 100)
	local eduTarget = math.clamp(20 + eduRatio * 55 + eduShare * 20 + educationBonusFromDev, 0, 100)
	local cleanTarget = math.clamp(90 - wasteBacklog * 0.8 - (1 - wasteShare) * 25, 0, 100)

	local unempRatio = if agg.availableWorkers > 0 then agg.unemployment / agg.availableWorkers else 0
	local crimeTarget = math.clamp(
		15
			+ unempRatio * 40 * ServiceConfig.CRIME_UNEMPLOYMENT_WEIGHT
			+ (1 - happiness / 100) * 30 * ServiceConfig.CRIME_HAPPINESS_WEIGHT
			+ (1 - policeShare) * 25
			+ activeCrime * 4,
		5,
		95
	)

	local hs = ServiceConfig.HEALTHCARE_SMOOTHING
	local es = ServiceConfig.EDUCATION_SMOOTHING
	local cs = ServiceConfig.CLEANLINESS_SMOOTHING
	healthcareQuality = healthcareQuality * (1 - hs) + healthTarget * hs
	educationLevel = educationLevel * (1 - es) + eduTarget * es
	cleanliness = cleanliness * (1 - cs) + cleanTarget * cs
	crimeRisk = crimeRisk * 0.7 + crimeTarget * 0.3

	local maintCats = PublicServiceService.getMaintenanceByCategory()
	local totalMaint = 0
	for _, v in maintCats do
		totalMaint += v
	end

	lastStats = {
		fireCoverageShare = fireShare,
		policeCoverageShare = policeShare,
		healthcareCoverageShare = healthShare,
		educationCoverageShare = eduShare,
		wasteCoverageShare = wasteShare,
		healthcareQuality = math.floor(healthcareQuality + 0.5),
		educationLevel = math.floor(educationLevel + 0.5),
		cleanliness = math.floor(cleanliness + 0.5),
		crimeRisk = math.floor(crimeRisk + 0.5),
		wasteGenerated = math.floor(wasteGen * 10) / 10,
		wasteProcessed = math.floor(processed * 10) / 10,
		wasteBacklog = math.floor(wasteBacklog * 10) / 10,
		activeIncidents = activeFires + activeCrime,
		fireStations = counts.fire,
		policeStations = counts.police,
		clinics = counts.clinic,
		hospitals = counts.hospital,
		schools = counts.school,
		wasteFacilities = counts.waste,
		serviceMaintenance = math.floor(totalMaint * 100) / 100,
		budgets = PublicServiceService.getBudgets(),
	}
	return lastStats
end

function PublicServiceService.getStats(): Types.PublicServiceStats
	if lastStats then
		return lastStats
	end
	return {
		fireCoverageShare = 0,
		policeCoverageShare = 0,
		healthcareCoverageShare = 0,
		educationCoverageShare = 0,
		wasteCoverageShare = 0,
		healthcareQuality = math.floor(healthcareQuality + 0.5),
		educationLevel = math.floor(educationLevel + 0.5),
		cleanliness = math.floor(cleanliness + 0.5),
		crimeRisk = math.floor(crimeRisk + 0.5),
		wasteGenerated = 0,
		wasteProcessed = 0,
		wasteBacklog = wasteBacklog,
		activeIncidents = 0,
		fireStations = 0,
		policeStations = 0,
		clinics = 0,
		hospitals = 0,
		schools = 0,
		wasteFacilities = 0,
		serviceMaintenance = 0,
		budgets = PublicServiceService.getBudgets(),
	}
end

function PublicServiceService.getHappinessPenalties(): (number, { string })
	local pen = 0
	local reasons = {}
	local s = PublicServiceService.getStats()
	if s.healthcareQuality < 40 then
		local p = (40 - s.healthcareQuality) / 40 * ServiceConfig.HAPPINESS_HEALTH_WEIGHT
		pen += p
		table.insert(reasons, "Inadequate healthcare")
	end
	if s.educationLevel < 35 then
		pen += (35 - s.educationLevel) / 35 * ServiceConfig.HAPPINESS_EDU_WEIGHT
		table.insert(reasons, "Education shortages")
	end
	if s.cleanliness < 45 then
		pen += (45 - s.cleanliness) / 45 * ServiceConfig.HAPPINESS_WASTE_WEIGHT
		table.insert(reasons, "Poor waste management")
	end
	if s.crimeRisk > 55 then
		pen += (s.crimeRisk - 55) / 45 * ServiceConfig.HAPPINESS_CRIME_WEIGHT
		table.insert(reasons, "Elevated crime risk")
	end
	if s.fireCoverageShare < 0.5 then
		pen += (0.5 - s.fireCoverageShare) / 0.5 * ServiceConfig.HAPPINESS_FIRE_RISK_WEIGHT
		table.insert(reasons, "Low fire station coverage")
	end
	return pen, reasons
end

function PublicServiceService.exportState(): {
	budgets: Types.ServiceBudgets,
	civic: {
		{
			id: string,
			kind: Types.CivicKind,
			x: number,
			z: number,
			upgrades: { string }?,
			disabledUpgrades: { string }?,
		}
	},
	wasteBacklog: number,
}
	local list = {}
	for _, c in civics do
		local entry: {
			id: string,
			kind: Types.CivicKind,
			x: number,
			z: number,
			upgrades: { string }?,
			disabledUpgrades: { string }?,
		} =
			{
				id = c.id,
				kind = c.kind,
				x = c.x,
				z = c.z,
			}
		if c.upgrades and #c.upgrades > 0 then
			entry.upgrades = table.clone(c.upgrades)
			entry.disabledUpgrades = if c.disabledUpgrades then table.clone(c.disabledUpgrades) else nil
		end
		table.insert(list, entry)
	end
	return {
		budgets = PublicServiceService.getBudgets(),
		civic = list,
		wasteBacklog = wasteBacklog,
	}
end

function PublicServiceService.restoreCivic(raw: {
	id: string,
	kind: string,
	x: number,
	z: number,
	upgrades: { string }?,
	disabledUpgrades: { string }?,
}): boolean
	if not ServiceConfig.CIVIC[raw.kind] then
		return false
	end
	local x, z = math.floor(raw.x), math.floor(raw.z)
	if not GridUtil.inBounds(x, z) then
		return false
	end
	local id = raw.id
	local upgrades, disabled = ServiceUpgradeRules.normalize(raw.kind, raw.upgrades, raw.disabledUpgrades)
	local data: Types.CivicBuildingData = {
		id = id,
		kind = raw.kind :: Types.CivicKind,
		x = x,
		z = z,
		operational = true,
		staffed = true,
		upgrades = upgrades,
		disabledUpgrades = disabled,
	}
	civics[id] = data
	byCell[GridUtil.cellKey(x, z)] = id
	models[id] = createModel(data)
	local num = tonumber(string.match(id, "%d+"))
	if num and num >= nextId then
		nextId = num + 1
	end
	markCoverageDirty()
	return true
end

function PublicServiceService.clearAll()
	for _, m in models do
		Architecture.destroy(m)
	end
	civics = {}
	byCell = {}
	models = {}
	nextId = 1
	wasteBacklog = 0
	healthcareQuality = 55
	educationLevel = 40
	cleanliness = 70
	crimeRisk = 25
	budgets = {
		Power = ServiceConfig.BUDGET_DEFAULT,
		Water = ServiceConfig.BUDGET_DEFAULT,
		Transit = ServiceConfig.BUDGET_DEFAULT,
		Fire = ServiceConfig.BUDGET_DEFAULT,
		Police = ServiceConfig.BUDGET_DEFAULT,
		Healthcare = ServiceConfig.BUDGET_DEFAULT,
		Education = ServiceConfig.BUDGET_DEFAULT,
		Waste = ServiceConfig.BUDGET_DEFAULT,
	}
	markCoverageDirty()
	lastStats = nil
end

return PublicServiceService
