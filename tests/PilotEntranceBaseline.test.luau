local process = require("@lune/process")
local release = require("../src/shared/ReleaseConfig")

assert(release.ENABLE_PILOT_ENTRANCES == false)
-- Compare the actual sources that compute the seven simulation values and encode saves.
-- Run from repository root. Runtime Studio round trips are a separate check.
-- The larger map and additive rail saves landed after the original pilot.
-- Pin their reviewed implementations separately, keeping the original pin for
-- the simulation files that were identical at both revisions. SaveValidator and
-- the neighborhood simulation now have behavior tests for their additive changes.
local reviewed = {
	["src/shared/Config.luau"] = "b7d5e3e",
	["src/server/Services/UtilityService.luau"] = "b7d5e3e",
}
for _, path in
	{
		"src/shared/Config.luau",
		"src/shared/UtilityConfig.luau",
		"src/shared/EconomyConfig.luau",
		"src/shared/LargeBuildingRules.luau",
		"src/server/Services/UtilityService.luau",
		"src/server/Services/EconomyService.luau",
		"src/server/Services/SaveDataService.luau",
	}
do
	local base = reviewed[path] or "9ac3a7f"
	if path == "src/shared/Config.luau" then
		-- Reviewed: intentional 1:1 R15 player rescale (GRID_SIZE = 32, MAP_CELLS = 405,
		-- ROAD_WIDTH = 28.8, scaled CAMERA_* bounds).
		local blob = process.exec("git", { "hash-object", "--path=" .. path, path })
		assert(
			blob.ok and string.match(blob.stdout, "%x+") == "57cf528d9d7a8862e4f998400cd4d6569415037f",
			"Pilot parity review required for " .. path
		)
		continue
	elseif path == "src/server/Services/SaveDataService.luau" then
		-- Reviewed: additive optional progression fields + Studio-only memory fallback
		-- and 3-attempt GetDataStore retry on live servers.
		local blob = process.exec("git", { "hash-object", "--path=" .. path, path })
		assert(
			blob.ok and string.match(blob.stdout, "%x+") == "8872032c20778b4e90e48f88754b20eeab001dc4",
			"Pilot parity review required for " .. path
		)
		continue
	elseif path == "src/server/Services/UtilityService.luau" then
		-- Reviewed against b7d5e3e: modular upgrades (ServiceUpgradeRules),
		-- funding-scaled tapRadius, and Studio-gated Log.debug (covered by ServiceUpgradeRules.test.luau).
		-- Pin the reviewed file because these changes are ahead of the Git history.
		local blob = process.exec("git", { "hash-object", "--path=" .. path, path })
		assert(
			blob.ok and string.match(blob.stdout, "%x+") == "735b6093a199efa5b88931fc0b793bb45d46d06c",
			"Pilot parity review required for " .. path
		)
		continue
	elseif path == "src/server/Services/EconomyService.luau" then
		-- Reviewed: optional sandboxMode bypass and additive railTicketRevenue /
		-- driverBonusRevenue budget reporting (without double-crediting money).
		local blob = process.exec("git", { "hash-object", "--path=" .. path, path })
		assert(
			blob.ok and string.match(blob.stdout, "%x+") == "b5a1f7125f2c2c39f346f100c9bf2466b1b6ec9d",
			"Pilot parity review required for " .. path
		)
		continue
	end
	local result = process.exec("git", { "diff", "--quiet", base, "--", path })
	if not result.ok and path == "src/shared/Config.luau" then
		-- Reviewed additive camera polish knobs only (no economy / save / grid changes).
		local diff = process.exec("git", { "diff", "-U0", base, "--", path })
		assert(diff.stdout ~= "", "Pilot parity review required for " .. path)
		for line in string.gmatch(diff.stdout, "[^\r\n]+") do
			local first = string.sub(line, 1, 1)
			if
				(first == "+" or first == "-")
				and not string.match(line, "^%+%+%+")
				and not string.match(line, "^%-%-%-")
			then
				assert(string.find(line, "CAMERA_", 1, true) ~= nil, "Unreviewed Config.luau change: " .. line)
			end
		end
	else
		assert(result.ok, "Pilot parity review required for " .. path)
	end
end
print("PASS pilot defaults off; baseline simulation and save source comparison")
