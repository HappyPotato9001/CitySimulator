--!strict
--[[
	RemoteEvents / RemoteFunctions for client-server gameplay.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local FOLDER_NAME = "CityRemotes"

export type RemoteMap = {
	PlaceRoad: RemoteFunction,
	PlaceZone: RemoteFunction,
	Bulldoze: RemoteFunction,
	PlaceUtilityLine: RemoteFunction,
	PlaceUtilityFacility: RemoteFunction,
	PlaceBusStop: RemoteFunction,
	CreateBusRoute: RemoteFunction,
	DeleteBusRoute: RemoteFunction,
	SetTool: RemoteEvent,
	SetSimSpeed: RemoteEvent,
	SetTaxRates: RemoteFunction,
	TakeEmergencyBond: RemoteFunction,
	QuerySelection: RemoteFunction,
	SetUtilityOverlay: RemoteEvent,
	EconomyUpdated: RemoteEvent,
	CityStateUpdated: RemoteEvent,
	Notify: RemoteEvent,
	RequestState: RemoteFunction,
	-- Phase 5
	SaveStatusUpdated: RemoteEvent,
	RequestSaveStatus: RemoteFunction,
	RequestSlotIndex: RemoteFunction,
	SelectCitySlot: RemoteFunction,
	DeleteCitySlot: RemoteFunction,
	RequestManualSave: RemoteFunction,
	SetPlayerSettings: RemoteFunction,
	SetGuestBuildPermission: RemoteFunction,
	SetTutorialProgress: RemoteFunction,
	RequestMilestones: RemoteFunction,
	MilestoneUnlocked: RemoteEvent,
	SetCityName: RemoteFunction,
	-- Phase 7
	PlaceCivic: RemoteFunction,
	SetServiceBudgets: RemoteFunction,
	CreateDistrict: RemoteFunction,
	PaintDistrict: RemoteFunction,
	SetDistrictPolicies: RemoteFunction,
	RenameDistrict: RemoteFunction,
	DeleteDistrict: RemoteFunction,
	SetActiveDistrict: RemoteFunction,
	-- Phase 8
	UpgradeRoad: RemoteFunction,
	SetRoadType: RemoteFunction,
	PlaceTrafficControl: RemoteFunction,
	ModifyTerrain: RemoteFunction,
	-- Phase 9
	PlaceAttraction: RemoteFunction,
	PlaceRegionalGate: RemoteFunction,
	SetSpecialization: RemoteFunction,
	SetAutoTrade: RemoteFunction,
	-- Phase 10
	EnvironmentUpdated: RemoteEvent,
	SetWeather: RemoteFunction,
	RebuildStreetFurniture: RemoteFunction,
	-- Phase 11
	SetGameplayMode: RemoteFunction,
	GameplayModeChanged: RemoteEvent,
	EnterVehicle: RemoteFunction,
	ExitVehicle: RemoteFunction,
	AircraftInput: RemoteEvent,
	TrainControl: RemoteEvent,
	EnterInterior: RemoteFunction,
	ExitInterior: RemoteFunction,
	RequestNearestVehicle: RemoteFunction,
	QueryCitizen: RemoteFunction,
	PurchaseVehicle: RemoteFunction,
	RecoverVehicle: RemoteFunction,
	RequestGarageInfo: RemoteFunction,
	-- Phase 13
	UndoConstruction: RemoteFunction,
	RedoConstruction: RemoteFunction,
	PlaceMegaProject: RemoteFunction,
	PlaceOfficeTower: RemoteFunction,
	PlaceRail: RemoteFunction,
	PlaceTree: RemoteFunction,
	GetConstructionHistory: RemoteFunction,
	-- Phase 14
	DismissCityEvent: RemoteFunction,
	ClaimGoal: RemoteFunction,
	RequestEventCenter: RemoteFunction,
	UpgradeCivic: RemoteFunction,
	ToggleCityPolicy: RemoteFunction,
	UnlockDevelopmentNode: RemoteFunction,
	ReturnToLobby: RemoteFunction,
	-- Progression & Gameplay Loop upgrade
	ToggleSandboxMode: RemoteFunction,
	MilestoneTierUnlocked: RemoteEvent,
	ContractUpdated: RemoteEvent,
	DriverScorecard: RemoteEvent,
	FloatingPayout: RemoteEvent,
}

local function ensureFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

local function ensureRemoteFunction(folder: Folder, name: string): RemoteFunction
	local child = folder:FindFirstChild(name)
	if child and child:IsA("RemoteFunction") then
		return child
	end
	if child then
		child:Destroy()
	end
	local rf = Instance.new("RemoteFunction")
	rf.Name = name
	rf.Parent = folder
	return rf
end

local function ensureRemoteEvent(folder: Folder, name: string): RemoteEvent
	local child = folder:FindFirstChild(name)
	if child and child:IsA("RemoteEvent") then
		return child
	end
	if child then
		child:Destroy()
	end
	local re = Instance.new("RemoteEvent")
	re.Name = name
	re.Parent = folder
	return re
end

local function waitForRemote(folder: Folder, name: string, className: string): Instance
	local child = folder:WaitForChild(name, 30)
	assert(child, string.format("[Remotes] Timed out waiting for %s", name))
	assert(child.ClassName == className, string.format("[Remotes] %s is not a %s", name, className))
	return child
end

function Remotes.initServer(): RemoteMap
	assert(RunService:IsServer(), "Remotes.initServer must run on the server")
	local folder = ensureFolder()
	return {
		PlaceRoad = ensureRemoteFunction(folder, "PlaceRoad"),
		PlaceZone = ensureRemoteFunction(folder, "PlaceZone"),
		Bulldoze = ensureRemoteFunction(folder, "Bulldoze"),
		PlaceUtilityLine = ensureRemoteFunction(folder, "PlaceUtilityLine"),
		PlaceUtilityFacility = ensureRemoteFunction(folder, "PlaceUtilityFacility"),
		PlaceBusStop = ensureRemoteFunction(folder, "PlaceBusStop"),
		CreateBusRoute = ensureRemoteFunction(folder, "CreateBusRoute"),
		DeleteBusRoute = ensureRemoteFunction(folder, "DeleteBusRoute"),
		SetTool = ensureRemoteEvent(folder, "SetTool"),
		SetSimSpeed = ensureRemoteEvent(folder, "SetSimSpeed"),
		SetTaxRates = ensureRemoteFunction(folder, "SetTaxRates"),
		TakeEmergencyBond = ensureRemoteFunction(folder, "TakeEmergencyBond"),
		QuerySelection = ensureRemoteFunction(folder, "QuerySelection"),
		SetUtilityOverlay = ensureRemoteEvent(folder, "SetUtilityOverlay"),
		EconomyUpdated = ensureRemoteEvent(folder, "EconomyUpdated"),
		CityStateUpdated = ensureRemoteEvent(folder, "CityStateUpdated"),
		Notify = ensureRemoteEvent(folder, "Notify"),
		RequestState = ensureRemoteFunction(folder, "RequestState"),
		SaveStatusUpdated = ensureRemoteEvent(folder, "SaveStatusUpdated"),
		RequestSaveStatus = ensureRemoteFunction(folder, "RequestSaveStatus"),
		RequestSlotIndex = ensureRemoteFunction(folder, "RequestSlotIndex"),
		SelectCitySlot = ensureRemoteFunction(folder, "SelectCitySlot"),
		DeleteCitySlot = ensureRemoteFunction(folder, "DeleteCitySlot"),
		RequestManualSave = ensureRemoteFunction(folder, "RequestManualSave"),
		SetPlayerSettings = ensureRemoteFunction(folder, "SetPlayerSettings"),
		SetGuestBuildPermission = ensureRemoteFunction(folder, "SetGuestBuildPermission"),
		SetTutorialProgress = ensureRemoteFunction(folder, "SetTutorialProgress"),
		RequestMilestones = ensureRemoteFunction(folder, "RequestMilestones"),
		MilestoneUnlocked = ensureRemoteEvent(folder, "MilestoneUnlocked"),
		SetCityName = ensureRemoteFunction(folder, "SetCityName"),
		PlaceCivic = ensureRemoteFunction(folder, "PlaceCivic"),
		SetServiceBudgets = ensureRemoteFunction(folder, "SetServiceBudgets"),
		CreateDistrict = ensureRemoteFunction(folder, "CreateDistrict"),
		PaintDistrict = ensureRemoteFunction(folder, "PaintDistrict"),
		SetDistrictPolicies = ensureRemoteFunction(folder, "SetDistrictPolicies"),
		RenameDistrict = ensureRemoteFunction(folder, "RenameDistrict"),
		DeleteDistrict = ensureRemoteFunction(folder, "DeleteDistrict"),
		SetActiveDistrict = ensureRemoteFunction(folder, "SetActiveDistrict"),
		UpgradeRoad = ensureRemoteFunction(folder, "UpgradeRoad"),
		SetRoadType = ensureRemoteFunction(folder, "SetRoadType"),
		PlaceTrafficControl = ensureRemoteFunction(folder, "PlaceTrafficControl"),
		ModifyTerrain = ensureRemoteFunction(folder, "ModifyTerrain"),
		PlaceAttraction = ensureRemoteFunction(folder, "PlaceAttraction"),
		PlaceRegionalGate = ensureRemoteFunction(folder, "PlaceRegionalGate"),
		SetSpecialization = ensureRemoteFunction(folder, "SetSpecialization"),
		SetAutoTrade = ensureRemoteFunction(folder, "SetAutoTrade"),
		EnvironmentUpdated = ensureRemoteEvent(folder, "EnvironmentUpdated"),
		SetWeather = ensureRemoteFunction(folder, "SetWeather"),
		RebuildStreetFurniture = ensureRemoteFunction(folder, "RebuildStreetFurniture"),
		SetGameplayMode = ensureRemoteFunction(folder, "SetGameplayMode"),
		GameplayModeChanged = ensureRemoteEvent(folder, "GameplayModeChanged"),
		EnterVehicle = ensureRemoteFunction(folder, "EnterVehicle"),
		ExitVehicle = ensureRemoteFunction(folder, "ExitVehicle"),
		AircraftInput = ensureRemoteEvent(folder, "AircraftInput"),
		TrainControl = ensureRemoteEvent(folder, "TrainControl"),
		EnterInterior = ensureRemoteFunction(folder, "EnterInterior"),
		ExitInterior = ensureRemoteFunction(folder, "ExitInterior"),
		RequestNearestVehicle = ensureRemoteFunction(folder, "RequestNearestVehicle"),
		QueryCitizen = ensureRemoteFunction(folder, "QueryCitizen"),
		PurchaseVehicle = ensureRemoteFunction(folder, "PurchaseVehicle"),
		RecoverVehicle = ensureRemoteFunction(folder, "RecoverVehicle"),
		RequestGarageInfo = ensureRemoteFunction(folder, "RequestGarageInfo"),
		UndoConstruction = ensureRemoteFunction(folder, "UndoConstruction"),
		RedoConstruction = ensureRemoteFunction(folder, "RedoConstruction"),
		PlaceMegaProject = ensureRemoteFunction(folder, "PlaceMegaProject"),
		PlaceOfficeTower = ensureRemoteFunction(folder, "PlaceOfficeTower"),
		PlaceRail = ensureRemoteFunction(folder, "PlaceRail"),
		PlaceTree = ensureRemoteFunction(folder, "PlaceTree"),
		GetConstructionHistory = ensureRemoteFunction(folder, "GetConstructionHistory"),
		DismissCityEvent = ensureRemoteFunction(folder, "DismissCityEvent"),
		ClaimGoal = ensureRemoteFunction(folder, "ClaimGoal"),
		RequestEventCenter = ensureRemoteFunction(folder, "RequestEventCenter"),
		UpgradeCivic = ensureRemoteFunction(folder, "UpgradeCivic"),
		ToggleCityPolicy = ensureRemoteFunction(folder, "ToggleCityPolicy"),
		UnlockDevelopmentNode = ensureRemoteFunction(folder, "UnlockDevelopmentNode"),
		ReturnToLobby = ensureRemoteFunction(folder, "ReturnToLobby"),
		ToggleSandboxMode = ensureRemoteFunction(folder, "ToggleSandboxMode"),
		MilestoneTierUnlocked = ensureRemoteEvent(folder, "MilestoneTierUnlocked"),
		ContractUpdated = ensureRemoteEvent(folder, "ContractUpdated"),
		DriverScorecard = ensureRemoteEvent(folder, "DriverScorecard"),
		FloatingPayout = ensureRemoteEvent(folder, "FloatingPayout"),
	}
end

function Remotes.getClient(): RemoteMap
	assert(RunService:IsClient(), "Remotes.getClient must run on the client")
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 30) :: Folder
	assert(folder, "[Remotes] CityRemotes folder missing")
	return {
		PlaceRoad = waitForRemote(folder, "PlaceRoad", "RemoteFunction") :: RemoteFunction,
		PlaceZone = waitForRemote(folder, "PlaceZone", "RemoteFunction") :: RemoteFunction,
		Bulldoze = waitForRemote(folder, "Bulldoze", "RemoteFunction") :: RemoteFunction,
		PlaceUtilityLine = waitForRemote(folder, "PlaceUtilityLine", "RemoteFunction") :: RemoteFunction,
		PlaceUtilityFacility = waitForRemote(folder, "PlaceUtilityFacility", "RemoteFunction") :: RemoteFunction,
		PlaceBusStop = waitForRemote(folder, "PlaceBusStop", "RemoteFunction") :: RemoteFunction,
		CreateBusRoute = waitForRemote(folder, "CreateBusRoute", "RemoteFunction") :: RemoteFunction,
		DeleteBusRoute = waitForRemote(folder, "DeleteBusRoute", "RemoteFunction") :: RemoteFunction,
		SetTool = waitForRemote(folder, "SetTool", "RemoteEvent") :: RemoteEvent,
		SetSimSpeed = waitForRemote(folder, "SetSimSpeed", "RemoteEvent") :: RemoteEvent,
		SetTaxRates = waitForRemote(folder, "SetTaxRates", "RemoteFunction") :: RemoteFunction,
		TakeEmergencyBond = waitForRemote(folder, "TakeEmergencyBond", "RemoteFunction") :: RemoteFunction,
		QuerySelection = waitForRemote(folder, "QuerySelection", "RemoteFunction") :: RemoteFunction,
		SetUtilityOverlay = waitForRemote(folder, "SetUtilityOverlay", "RemoteEvent") :: RemoteEvent,
		EconomyUpdated = waitForRemote(folder, "EconomyUpdated", "RemoteEvent") :: RemoteEvent,
		CityStateUpdated = waitForRemote(folder, "CityStateUpdated", "RemoteEvent") :: RemoteEvent,
		Notify = waitForRemote(folder, "Notify", "RemoteEvent") :: RemoteEvent,
		RequestState = waitForRemote(folder, "RequestState", "RemoteFunction") :: RemoteFunction,
		SaveStatusUpdated = waitForRemote(folder, "SaveStatusUpdated", "RemoteEvent") :: RemoteEvent,
		RequestSaveStatus = waitForRemote(folder, "RequestSaveStatus", "RemoteFunction") :: RemoteFunction,
		RequestSlotIndex = waitForRemote(folder, "RequestSlotIndex", "RemoteFunction") :: RemoteFunction,
		SelectCitySlot = waitForRemote(folder, "SelectCitySlot", "RemoteFunction") :: RemoteFunction,
		DeleteCitySlot = waitForRemote(folder, "DeleteCitySlot", "RemoteFunction") :: RemoteFunction,
		RequestManualSave = waitForRemote(folder, "RequestManualSave", "RemoteFunction") :: RemoteFunction,
		SetPlayerSettings = waitForRemote(folder, "SetPlayerSettings", "RemoteFunction") :: RemoteFunction,
		SetGuestBuildPermission = waitForRemote(folder, "SetGuestBuildPermission", "RemoteFunction") :: RemoteFunction,
		SetTutorialProgress = waitForRemote(folder, "SetTutorialProgress", "RemoteFunction") :: RemoteFunction,
		RequestMilestones = waitForRemote(folder, "RequestMilestones", "RemoteFunction") :: RemoteFunction,
		MilestoneUnlocked = waitForRemote(folder, "MilestoneUnlocked", "RemoteEvent") :: RemoteEvent,
		SetCityName = waitForRemote(folder, "SetCityName", "RemoteFunction") :: RemoteFunction,
		PlaceCivic = waitForRemote(folder, "PlaceCivic", "RemoteFunction") :: RemoteFunction,
		SetServiceBudgets = waitForRemote(folder, "SetServiceBudgets", "RemoteFunction") :: RemoteFunction,
		CreateDistrict = waitForRemote(folder, "CreateDistrict", "RemoteFunction") :: RemoteFunction,
		PaintDistrict = waitForRemote(folder, "PaintDistrict", "RemoteFunction") :: RemoteFunction,
		SetDistrictPolicies = waitForRemote(folder, "SetDistrictPolicies", "RemoteFunction") :: RemoteFunction,
		RenameDistrict = waitForRemote(folder, "RenameDistrict", "RemoteFunction") :: RemoteFunction,
		DeleteDistrict = waitForRemote(folder, "DeleteDistrict", "RemoteFunction") :: RemoteFunction,
		SetActiveDistrict = waitForRemote(folder, "SetActiveDistrict", "RemoteFunction") :: RemoteFunction,
		UpgradeRoad = waitForRemote(folder, "UpgradeRoad", "RemoteFunction") :: RemoteFunction,
		SetRoadType = waitForRemote(folder, "SetRoadType", "RemoteFunction") :: RemoteFunction,
		PlaceTrafficControl = waitForRemote(folder, "PlaceTrafficControl", "RemoteFunction") :: RemoteFunction,
		ModifyTerrain = waitForRemote(folder, "ModifyTerrain", "RemoteFunction") :: RemoteFunction,
		PlaceAttraction = waitForRemote(folder, "PlaceAttraction", "RemoteFunction") :: RemoteFunction,
		PlaceRegionalGate = waitForRemote(folder, "PlaceRegionalGate", "RemoteFunction") :: RemoteFunction,
		SetSpecialization = waitForRemote(folder, "SetSpecialization", "RemoteFunction") :: RemoteFunction,
		SetAutoTrade = waitForRemote(folder, "SetAutoTrade", "RemoteFunction") :: RemoteFunction,
		EnvironmentUpdated = waitForRemote(folder, "EnvironmentUpdated", "RemoteEvent") :: RemoteEvent,
		SetWeather = waitForRemote(folder, "SetWeather", "RemoteFunction") :: RemoteFunction,
		RebuildStreetFurniture = waitForRemote(folder, "RebuildStreetFurniture", "RemoteFunction") :: RemoteFunction,
		SetGameplayMode = waitForRemote(folder, "SetGameplayMode", "RemoteFunction") :: RemoteFunction,
		GameplayModeChanged = waitForRemote(folder, "GameplayModeChanged", "RemoteEvent") :: RemoteEvent,
		EnterVehicle = waitForRemote(folder, "EnterVehicle", "RemoteFunction") :: RemoteFunction,
		ExitVehicle = waitForRemote(folder, "ExitVehicle", "RemoteFunction") :: RemoteFunction,
		AircraftInput = waitForRemote(folder, "AircraftInput", "RemoteEvent") :: RemoteEvent,
		TrainControl = waitForRemote(folder, "TrainControl", "RemoteEvent") :: RemoteEvent,
		EnterInterior = waitForRemote(folder, "EnterInterior", "RemoteFunction") :: RemoteFunction,
		ExitInterior = waitForRemote(folder, "ExitInterior", "RemoteFunction") :: RemoteFunction,
		RequestNearestVehicle = waitForRemote(folder, "RequestNearestVehicle", "RemoteFunction") :: RemoteFunction,
		QueryCitizen = waitForRemote(folder, "QueryCitizen", "RemoteFunction") :: RemoteFunction,
		PurchaseVehicle = waitForRemote(folder, "PurchaseVehicle", "RemoteFunction") :: RemoteFunction,
		RecoverVehicle = waitForRemote(folder, "RecoverVehicle", "RemoteFunction") :: RemoteFunction,
		RequestGarageInfo = waitForRemote(folder, "RequestGarageInfo", "RemoteFunction") :: RemoteFunction,
		UndoConstruction = waitForRemote(folder, "UndoConstruction", "RemoteFunction") :: RemoteFunction,
		RedoConstruction = waitForRemote(folder, "RedoConstruction", "RemoteFunction") :: RemoteFunction,
		PlaceMegaProject = waitForRemote(folder, "PlaceMegaProject", "RemoteFunction") :: RemoteFunction,
		PlaceOfficeTower = waitForRemote(folder, "PlaceOfficeTower", "RemoteFunction") :: RemoteFunction,
		PlaceRail = waitForRemote(folder, "PlaceRail", "RemoteFunction") :: RemoteFunction,
		PlaceTree = waitForRemote(folder, "PlaceTree", "RemoteFunction") :: RemoteFunction,
		GetConstructionHistory = waitForRemote(folder, "GetConstructionHistory", "RemoteFunction") :: RemoteFunction,
		DismissCityEvent = waitForRemote(folder, "DismissCityEvent", "RemoteFunction") :: RemoteFunction,
		ClaimGoal = waitForRemote(folder, "ClaimGoal", "RemoteFunction") :: RemoteFunction,
		RequestEventCenter = waitForRemote(folder, "RequestEventCenter", "RemoteFunction") :: RemoteFunction,
		UpgradeCivic = waitForRemote(folder, "UpgradeCivic", "RemoteFunction") :: RemoteFunction,
		ToggleCityPolicy = waitForRemote(folder, "ToggleCityPolicy", "RemoteFunction") :: RemoteFunction,
		UnlockDevelopmentNode = waitForRemote(folder, "UnlockDevelopmentNode", "RemoteFunction") :: RemoteFunction,
		ReturnToLobby = waitForRemote(folder, "ReturnToLobby", "RemoteFunction") :: RemoteFunction,
		ToggleSandboxMode = waitForRemote(folder, "ToggleSandboxMode", "RemoteFunction") :: RemoteFunction,
		MilestoneTierUnlocked = waitForRemote(folder, "MilestoneTierUnlocked", "RemoteEvent") :: RemoteEvent,
		ContractUpdated = waitForRemote(folder, "ContractUpdated", "RemoteEvent") :: RemoteEvent,
		DriverScorecard = waitForRemote(folder, "DriverScorecard", "RemoteEvent") :: RemoteEvent,
		FloatingPayout = waitForRemote(folder, "FloatingPayout", "RemoteEvent") :: RemoteEvent,
	}
end

return Remotes
