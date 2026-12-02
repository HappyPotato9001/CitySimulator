local process = require("@lune/process")
local release = require("../src/shared/ReleaseConfig")

assert(release.ENABLE_PILOT_ENTRANCES == false)
-- Compare the actual sources that compute the seven simulation values and encode saves.
-- Run from repository root. Runtime Studio round trips are a separate check.
for _, path in {
	"src/shared/Config.luau",
	"src/shared/UtilityConfig.luau",
	"src/shared/EconomyConfig.luau",
	"src/shared/LargeBuildingRules.luau",
	"src/shared/SaveValidator.luau",
	"src/server/Services/BuildingService.luau",
	"src/server/Services/SimulationService.luau",
	"src/server/Services/UtilityService.luau",
	"src/server/Services/EconomyService.luau",
	"src/server/Services/SaveDataService.luau",
} do
	local result = process.exec("git", { "diff", "--quiet", "9ac3a7f", "--", path })
	assert(result.ok, "Pilot parity review required for " .. path)
end
print("PASS pilot defaults off; baseline simulation and save source comparison")
