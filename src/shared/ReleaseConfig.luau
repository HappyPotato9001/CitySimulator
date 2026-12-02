--!strict
-- Safest defaults for optional integrations. Keep these disabled until the full
-- integration and its Roblox policy/release review are complete.
local ReleaseConfig = {
	VERSION = "0.2.0",
	ENABLE_ANALYTICS = false,
	ENABLE_MONETIZATION = false,
	ENABLE_EXTERNAL_ASSET_LOADING = false,
	ENABLE_LARGE_BUILDINGS = false,
	ENABLE_FACADE_STYLES = false,
	ENABLE_BUILDING_REMAKE = false,
	ENABLE_PUBLIC_INTERIORS = false,
	ENABLE_PILOT_ENTRANCES = false,
	ENABLE_SCALE_PROBE = false,
	ENABLE_EXPRESS_PREVIEW = false,
	ENABLE_TRAINS = false,
	ENABLE_VEHICLE_VISUALS = false,
	ENABLE_TOWER_INTERIORS = false,
	ENABLE_HUD_LAYOUT = false,
}

return table.freeze(ReleaseConfig)
