--!strict
--[[
	Production release candidate defaults (v1.0.0).

	Must stay false until reviewed: analytics, monetization, external assets,
	large buildings (schema v5), facade styles, tower interiors, HUD layout,
	Studio-only probes/previews/entrances.

	Public lobby stays ON so live joins land in the Grand Plaza, then teleport
	into reserved private city servers. Keep ENABLE_STUDIO_LOBBY_PREVIEW false
	in any published place.
]]
local ReleaseConfig = {
	VERSION = "1.0.0",
	ENABLE_ANALYTICS = false,
	ENABLE_MONETIZATION = false,
	ENABLE_EXTERNAL_ASSET_LOADING = false,
	ENABLE_LARGE_BUILDINGS = false,
	ENABLE_FACADE_STYLES = false,
	ENABLE_BUILDING_REMAKE = true,
	ENABLE_PUBLIC_INTERIORS = true,
	ENABLE_PILOT_ENTRANCES = false,
	ENABLE_SCALE_PROBE = false,
	ENABLE_EXPRESS_PREVIEW = false,
	ENABLE_TRAINS = true,
	ENABLE_NEIGHBORHOOD_PILOT = true,
	ENABLE_STREETS_PILOT = true,
	ENABLE_JUNCTION_RULES = true,
	ENABLE_LOCAL_ECONOMY = true,
	ENABLE_LIVING_NEIGHBORHOODS = true,
	ENABLE_VEHICLE_VISUALS = true,
	ENABLE_TOWER_INTERIORS = false,
	ENABLE_HUD_LAYOUT = false,
	ENABLE_PUBLIC_LOBBY = true,
	ENABLE_STUDIO_LOBBY_PREVIEW = false,
	ENABLE_NIGHT_LIGHT_POOL = false,
	ENABLE_PROGRESSION_GATING = false,
	ENABLE_CONTRACTS_AND_RUSH_HOUR = false,
	ENABLE_DRIVER_SCORECARD = false,
}

return table.freeze(ReleaseConfig)
