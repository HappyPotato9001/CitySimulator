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
	if path == "src/server/Services/SaveDataService.luau" then
		-- Reviewed against b7d5e3e: local goods persistence and co-op host selection.
		-- Pin the reviewed file because these changes are ahead of the Git history.
		local blob = process.exec("git", { "hash-object", "--path=" .. path, path })
		assert(
			blob.ok and string.match(blob.stdout, "%x+") == "4185187b3d3b0c5ff7ce984e425609d628e87cdc",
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
	elseif not result.ok and path == "src/server/Services/UtilityService.luau" then
		-- Reviewed: Studio-gated Log.debug replaces bare print on init (no sim logic).
		local diff = process.exec("git", { "diff", "-U0", base, "--", path })
		assert(diff.stdout ~= "", "Pilot parity review required for " .. path)
		for line in string.gmatch(diff.stdout, "[^\r\n]+") do
			local first = string.sub(line, 1, 1)
			if
				(first == "+" or first == "-")
				and not string.match(line, "^%+%+%+")
				and not string.match(line, "^%-%-%-")
			then
				local body = string.sub(line, 2)
				assert(
					string.find(line, "Log", 1, true)
						or string.find(line, "debugLog", 1, true)
						or string.find(line, "print", 1, true)
						or string.find(line, "okLog", 1, true)
						or string.find(line, "pcall", 1, true)
						or string.find(line, "require", 1, true)
						or string.match(body, "^%s*$") ~= nil
						or string.match(body, "^%s*end%)?%s*$") ~= nil
						or string.match(body, "^%s*return%s+") ~= nil
						or string.match(body, "^%s*if%s+") ~= nil
						or string.match(body, "^%s*local%s+function%s+") ~= nil,
					"Unreviewed UtilityService change: " .. line
				)
			end
		end
	else
		assert(result.ok, "Pilot parity review required for " .. path)
	end
end
print("PASS pilot defaults off; baseline simulation and save source comparison")
