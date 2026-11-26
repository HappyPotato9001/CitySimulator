--!strict
-- Studio-only, in-memory size profiler. Not mapped by default.project.json.

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	warn("[SaveSizeHarness] This test harness runs only in Studio")
	return
end

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local ReleaseConfig = require(Shared:WaitForChild("ReleaseConfig"))
local SaveConfig = require(Shared:WaitForChild("SaveConfig"))
local SaveValidator = require(Shared:WaitForChild("SaveValidator"))

type Profile = {
	roads: number,
	zones: number,
	buildings: number,
	conduits: number,
	landscaping: number,
	terrain: number,
}

local PROFILES: { [string]: Profile } = {
	Small = { roads = 200, zones = 120, buildings = 80, conduits = 100, landscaping = 100, terrain = 80 },
	Medium = { roads = 1200, zones = 700, buildings = 500, conduits = 600, landscaping = 900, terrain = 700 },
	Large = { roads = 3000, zones = 2000, buildings = 1500, conduits = 1000, landscaping = 2500, terrain = 2000 },
}

local function coordinates(index: number): (number, number)
	local zeroIndex = index - 1
	return zeroIndex % Config.MAP_CELLS, math.floor(zeroIndex / Config.MAP_CELLS)
end

local function addCells(target: { any }, startAt: number, count: number, builder: (number, number, number) -> any)
	for index = 1, count do
		local x, z = coordinates(startAt + index)
		table.insert(target, builder(x, z, index))
	end
end

local function generate(name: string, profile: Profile): any
	local blob = SaveValidator.createEmpty(1, "Synthetic " .. name)
	blob.meta.gameVersion = ReleaseConfig.VERSION
	addCells(blob.roads, 0, profile.roads, function(x, z)
		return { x = x, z = z, roadType = "TwoLane" }
	end)
	addCells(blob.zones, profile.roads, profile.zones, function(x, z, index)
		return {
			x = x,
			z = z,
			zoneType = if index % 3 == 0 then "Industrial" elseif index % 3 == 1 then "Residential" else "Commercial",
		}
	end)
	addCells(blob.buildings, profile.roads + profile.zones, profile.buildings, function(x, z, index)
		local zoneType = if index % 3 == 0 then "Industrial" elseif index % 3 == 1 then "Residential" else "Commercial"
		return {
			id = "synthetic_building_" .. tostring(index),
			x = x,
			z = z,
			zoneType = zoneType,
			level = 1,
			capacity = 20,
			occupied = index % 21,
			status = "Ok",
			upgradeProgress = 0,
			abandonmentProgress = 0,
			landValue = 50,
		}
	end)
	local utilityStart = profile.roads + profile.zones + profile.buildings
	addCells(blob.utilities.conduits.Power, utilityStart, profile.conduits, function(x, z)
		return { x = x, z = z }
	end)
	addCells(blob.utilities.conduits.Water, utilityStart + profile.conduits, profile.conduits, function(x, z)
		return { x = x, z = z }
	end)
	addCells(blob.utilities.conduits.Sewage, utilityStart + profile.conduits * 2, profile.conduits, function(x, z)
		return { x = x, z = z }
	end)
	addCells(blob.landscaping, utilityStart + profile.conduits * 3, profile.landscaping, function(x, z)
		return { x = x, z = z }
	end)
	addCells(
		blob.terrain,
		utilityStart + profile.conduits * 3 + profile.landscaping,
		profile.terrain,
		function(x, z, index)
			return { x = x, z = z, h = index % 4 + 1 }
		end
	)
	return blob
end

local function measure(name: string, profile: Profile)
	local generated = generate(name, profile)
	local validated, issues = SaveValidator.validate(generated, 1)
	assert(validated ~= nil, "Synthetic " .. name .. " profile did not validate: " .. table.concat(issues, "; "))
	assert(#issues == 0, "Synthetic " .. name .. " profile was normalized unexpectedly: " .. table.concat(issues, "; "))
	local encoded = HttpService:JSONEncode(validated)
	local bytes = #encoded
	print(
		string.format(
			"[SaveSizeHarness] %s total=%d bytes cap=%d percent=%.2f%% warning=%d",
			name,
			bytes,
			SaveConfig.MAX_SAVE_BYTES,
			bytes / SaveConfig.MAX_SAVE_BYTES * 100,
			SaveConfig.SAVE_WARNING_BYTES
		)
	)
	local sections = {
		roads = validated.roads,
		zones = validated.zones,
		buildings = validated.buildings,
		utilities = validated.utilities,
		landscaping = validated.landscaping,
		terrain = validated.terrain,
		transit = validated.transit,
		districts = validated.districts,
		services = validated.services,
		tradeState = validated.tradeState,
		attractions = validated.attractions,
		megaProjects = validated.megaProjects,
	}
	for sectionName, section in sections do
		local count = if typeof(section) == "table" then #section else 0
		local sectionBytes = #HttpService:JSONEncode(section)
		print(string.format("[SaveSizeHarness] %s.%s count=%d bytes=%d", name, sectionName, count, sectionBytes))
	end
	print(
		string.format(
			"[SaveSizeHarness] %s aggregate counts roads=%d zones=%d buildings=%d conduits=%d landscaping=%d terrain=%d",
			name,
			#validated.roads,
			#validated.zones,
			#validated.buildings,
			#validated.utilities.conduits.Power
				+ #validated.utilities.conduits.Water
				+ #validated.utilities.conduits.Sewage,
			#validated.landscaping,
			#validated.terrain
		)
	)
end

for name, profile in PROFILES do
	measure(name, profile)
end
