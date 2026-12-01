-- Run as a temporary server Script in a private Studio copy with facade styles enabled.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end
local shared = game.ReplicatedStorage.Shared
assert(require(shared.ReleaseConfig).ENABLE_FACADE_STYLES)
local factory = require(game.ServerScriptService.Server.Services.BuildingVisualFactory)
local config = require(shared.Config)
for _, zone in { "Residential", "Commercial", "Industrial" } do
	for level = 1, 5 do
		local base = {
			id = "fixture",
			x = 8,
			z = 8,
			zoneType = zone,
			level = level,
			capacity = config.BUILDING_LEVELS[level].capacity,
			occupied = 1,
			status = "Ok",
			operational = true,
			landValue = 40,
			upgradeProgress = 0,
			abandonmentProgress = 0,
		}
		for seed = 0, 5 do
			local building = table.clone(base)
			building.styleSeed = seed
			local model = factory.build(building)
			model:Destroy()
			for key, value in building do
				assert(if key == "styleSeed" then value == seed else value == base[key], key)
			end
			for key, value in base do
				assert(building[key] == value, key)
			end
		end
	end
end
print("90 facade builds preserved all building simulation fields")
