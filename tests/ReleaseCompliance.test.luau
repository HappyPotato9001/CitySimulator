-- Pure release-compliance guard test: print hygiene, default-off flags, and text filtering.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local checks = 0
local function check(label: string, cond: boolean)
	assert(cond, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- 1. Zero bare print( calls outside approved debug/Studio modules.
local allowedPrint = {
	["src/shared/Log.luau"] = true,
	["src/server/Services/StudioPerfHarness.luau"] = true,
	["src/server/Services/StudioScaleProbe.luau"] = true,
}

local violations = {}
local function scanDir(dir: string)
	for _, entry in fs.readDir(dir) do
		local full = dir .. "/" .. entry
		if fs.isDir(full) then
			scanDir(full)
		elseif string.sub(entry, -5) == ".luau" then
			if allowedPrint[full] then
				continue
			end
			local content = fs.readFile(full)
			for line in string.gmatch(content, "[^\r\n]+") do
				if string.match(line, "^%s*print%(") then
					table.insert(violations, full .. ": " .. line)
				end
			end
		end
	end
end
scanDir("src")
check("zero bare print() calls in production src/ modules", #violations == 0)

-- 2. All optional/risky ReleaseConfig flags default to false.
local ReleaseConfig = luau.load(fs.readFile("src/shared/ReleaseConfig.luau"), { debugName = "ReleaseConfig" })()
local mustBeFalse = {
	"ENABLE_ANALYTICS",
	"ENABLE_MONETIZATION",
	"ENABLE_EXTERNAL_ASSET_LOADING",
	"ENABLE_LARGE_BUILDINGS",
	"ENABLE_FACADE_STYLES",
	"ENABLE_TOWER_INTERIORS",
	"ENABLE_HUD_LAYOUT",
	"ENABLE_STUDIO_LOBBY_PREVIEW",
	"ENABLE_NIGHT_LIGHT_POOL",
	"ENABLE_PROGRESSION_GATING",
	"ENABLE_CONTRACTS_AND_RUSH_HOUR",
	"ENABLE_DRIVER_SCORECARD",
}
for _, flag in mustBeFalse do
	check("ReleaseConfig." .. flag .. " defaults false", ReleaseConfig[flag] == false)
end

-- 3. Player-authored text remotes route through TextFilteringService.filterPublicName.
local serverInit = fs.readFile("src/server/init.server.luau")
check(
	"SetCityName uses TextFilteringService.filterPublicName",
	string.match(serverInit, "bindRF%(remotes%.SetCityName.-TextFilteringService%.filterPublicName") ~= nil
)
check(
	"RenameDistrict uses TextFilteringService.filterPublicName",
	string.match(serverInit, "bindRF%(remotes%.RenameDistrict.-TextFilteringService%.filterPublicName") ~= nil
)
check(
	"CreateBusRoute uses TextFilteringService.filterPublicName",
	string.match(serverInit, "bindRF%(remotes%.CreateBusRoute.-TextFilteringService%.filterPublicName") ~= nil
)
check(
	"CreateDistrict uses TextFilteringService.filterPublicName",
	string.match(serverInit, "bindRF%(remotes%.CreateDistrict.-TextFilteringService%.filterPublicName") ~= nil
)

-- 4. DataStore shutdown flush & retry helpers are present.
local saveService = fs.readFile("src/server/Services/SaveDataService.luau")
check(
	"SaveDataService contains game:BindToClose and withRetries",
	string.find(saveService, "game:BindToClose", 1, true) ~= nil
		and string.find(saveService, "function withRetries", 1, true) ~= nil
)

print(string.format("ReleaseCompliance: %d checks passed", checks))
