-- Pure unit tests for RailModelRules: deterministic liveries, Part ceilings,
-- monotonic tier scaling, and 2-car train ceilings.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local Rules = luau.load(fs.readFile("src/shared/RailModelRules.luau"), { debugName = "RailModelRules" })()

local checks = 0
local function check(label: string, condition: boolean)
	assert(condition, "FAIL " .. label)
	checks += 1
	print("PASS " .. label)
end

-- Deterministic livery tests
local a1 = Rules.liveryForSeed(101)
local a2 = Rules.liveryForSeed(101)
local b1 = Rules.liveryForSeed(102)
check("same seed yields identical livery", a1.name == a2.name and a1.stripe[1] == a2.stripe[1])
check("different seeds vary livery", a1.name ~= b1.name)
check("NaN/negative seeds stay valid", Rules.liveryForSeed(0 / 0).name ~= nil and Rules.liveryForSeed(-7).name ~= nil)
local expLiv0 = Rules.liveryForStyle("Express", 0)
local expLiv1 = Rules.liveryForStyle("Express", 1)
local frtLiv = Rules.liveryForStyle("Freight", 0)
check("N700S cars share a white and blue livery", expLiv0.name == "PorcelainBlue" and expLiv1.name == expLiv0.name)
check(
	"E235 and Marunouchi have distinct liveries",
	Rules.liveryForStyle("Commuter", 1).name == "LimeSilver"
		and Rules.liveryForStyle("Subway", 1).name == "MetroScarlet"
)
check("Freight livery selects MistAmber", frtLiv.name == "MistAmber")
check(
	"all 4 train styles have distinct display names",
	Rules.DISPLAY_NAMES.Commuter == "E235"
		and Rules.DISPLAY_NAMES.Express == "N700S"
		and Rules.DISPLAY_NAMES.Subway == "Marunouchi 2000"
		and Rules.DISPLAY_NAMES.Freight == "Freight"
)

-- Ceiling and monotonic scaling tests across all archetypes and 4 tiers
local kinds = {
	"powerCar",
	"trailer",
	"freightLoco",
	"flatcar",
	"smallHalt",
	"throughStation",
	"terminal",
	"depot",
	"trackSegment",
	"crossingKit",
}
for _, kind in kinds do
	local prev = 0
	for _, tier in Rules.TIERS do
		local count = Rules.partCounts(tier)[kind]
		local ceiling = Rules.CEILINGS[kind][tier]
		check(kind .. " " .. tier .. " within ceiling", count > 0 and count <= ceiling)
		check(kind .. " " .. tier .. " monotonic", count >= prev)
		prev = count
	end
end

-- Combined 2-car train ceilings (powerCar + trailer)
for _, tier in Rules.TIERS do
	local counts = Rules.partCounts(tier)
	local twoCar = counts.powerCar + counts.trailer
	check("2-car train within ceiling at " .. tier, twoCar <= Rules.TWO_CAR_TRAIN_CEILINGS[tier])
end
check("trailer seat count matches 4 longitudinal benches", Rules.TRAILER_SEAT_COUNT == 4)

-- Standardized 4-stud gauge, flush Y stacking, and catenary clearance
local g = Rules.TRACK_GEOMETRY
check("standardized 4-stud gauge (+/-2)", g.GAUGE == 4 and g.GAUGE_HALF == 2)
local ballastTop = g.BALLAST_Y + g.BALLAST_HEIGHT * 0.5
local sleeperBot = g.SLEEPER_Y - g.SLEEPER_HEIGHT * 0.5
local sleeperTop = g.SLEEPER_Y + g.SLEEPER_HEIGHT * 0.5
local railBot = g.RAIL_Y - g.RAIL_HEIGHT * 0.5
check(
	"flush non-clipping Y stacking (ballast -> sleeper -> rail)",
	math.abs(ballastTop - sleeperBot) < 1e-6 and math.abs(sleeperTop - railBot) < 1e-6
)
check(
	"catenary mast sits cleanly outside train clearance envelope",
	math.abs(g.CATENARY_MAST_X) > g.TRAIN_HALF_WIDTH and g.CATENARY_ARM_Y > g.TRAIN_TOP_Y
)

-- Construct the procedural models using Lune's Roblox instance implementation.
-- Counting descendants exercises the builders themselves, including optional tail cabs.
local roblox = require("@lune/roblox")
local shared = {
	PlayerScaleRules = require("../src/shared/PlayerScaleRules"),
	Config = {},
	EconomyConfig = {},
	RailModelRules = Rules,
}
local env = {
	game = {
		GetService = function()
			return { Shared = shared }
		end,
	},
	require = function(module)
		return module
	end,
}
for _, name in { "CFrame", "Color3", "Vector3", "Vector2", "Instance", "Enum", "UDim", "UDim2", "NumberSequence" } do
	env[name] = roblox[name]
end
local kit = luau.load(fs.readFile("src/shared/RailModelKit.luau"), {
	debugName = "RailModelKit",
	injectGlobals = true,
	environment = env,
})()

local function isRgbTriplet(rgb: { number }): boolean
	if type(rgb) ~= "table" or #rgb ~= 3 then
		return false
	end
	for i = 1, 3 do
		if type(rgb[i]) ~= "number" or rgb[i] < 0 or rgb[i] > 255 then
			return false
		end
	end
	return true
end

local categoryMinMax: { [string]: { min: number, max: number } } = {}
local ids = {}
check("twelve catalog designs", #Rules.TRAIN_MODELS == 12)
check(
	"missing and unknown IDs default to E235",
	Rules.getTrainModel(nil).id == "E235_Yamanote" and Rules.getTrainModel("typo").id == "E235_Yamanote"
)
check(
	"allowlist rejects invalid types and unknown IDs",
	not Rules.isTrainModelId(false) and not Rules.isTrainModelId({}) and not Rules.isTrainModelId("typo")
)
for _, design in Rules.TRAIN_MODELS do
	check(
		design.id .. " resolves uniquely",
		not ids[design.id] and Rules.isTrainModelId(design.id) and Rules.getTrainModel(design.id) == design
	)
	check(
		design.id .. " has valid metadata and RGB colorways",
		type(design.displayName) == "string"
			and #design.displayName > 0
			and type(design.destLabel) == "string"
			and #design.destLabel > 0
			and isRgbTriplet(design.bodyColor)
			and isRgbTriplet(design.lowerColor)
			and isRgbTriplet(design.stripePrimary)
			and isRgbTriplet(design.stripeSecondary)
			and isRgbTriplet(design.maskColor)
	)
	local cat = categoryMinMax[design.category]
	if not cat then
		categoryMinMax[design.category] = { min = design.maxSpeed, max = design.maxSpeed }
	else
		cat.min = math.min(cat.min, design.maxSpeed)
		cat.max = math.max(cat.max, design.maxSpeed)
	end
	ids[design.id] = true
	local previousPower, previousTrailer = 0, 0
	for _, tier in Rules.TIERS do
		local power, powerCount = kit.buildPowerCar(1, tier, nil, design.id)
		local trailer, trailerCount = kit.buildTrailerCar(2, tier, nil, true, design.id)
		for _, entry in { { power, powerCount, "powerCar" }, { trailer, trailerCount, "trailer" } } do
			local parts, seats = 0, 0
			for _, part in entry[1]:GetDescendants() do
				if part:IsA("BasePart") then
					parts += 1
					assert(part.Anchored and not part.CanCollide)
					if part:IsA("Part") then
						assert(part.Shape ~= roblox.Enum.PartType.Ball, design.id .. " unexpectedly used Ball part")
					end
					if part:IsA("Seat") then
						seats += 1
					end
				end
			end
			assert(
				parts == entry[2] and parts <= Rules.CEILINGS[entry[3]][tier],
				string.format(
					"%s %s %s has %d parts (ceiling %d)",
					design.id,
					tier,
					entry[3],
					parts,
					Rules.CEILINGS[entry[3]][tier]
				)
			)
			if entry[3] == "trailer" and tier ~= "Far" then
				assert(seats == 4)
			end
			if design.id == "N700S_Supreme" and entry[3] == "powerCar" and tier == "High" then
				local shell = entry[1]:FindFirstChild("Shell")
				assert(shell ~= nil, "N700S Shell missing")
				local expected =
					roblox.Color3.fromRGB(design.stripePrimary[1], design.stripePrimary[2], design.stripePrimary[3])
				local sideCount = 0
				for _, child in shell:GetChildren() do
					if child:IsA("SurfaceGui") and child.Name == "BodyMarkings" then
						sideCount += 1
						local blueFrames = 0
						for _, f in child:GetChildren() do
							if f:IsA("Frame") then
								local col = f.BackgroundColor3
								if
									math.abs(col.R - expected.R) < 1e-3
									and math.abs(col.G - expected.G) < 1e-3
									and math.abs(col.B - expected.B) < 1e-3
								then
									blueFrames += 1
								end
							end
						end
						assert(blueFrames == 3, string.format("N700S expected 3 blue stripes, got %d", blueFrames))
					end
				end
				assert(sideCount == 2, "N700S Shell expected 2 BodyMarkings sides")
			end
			entry[1]:Destroy()
		end
		check(
			design.id .. " " .. tier .. " consist within limits",
			powerCount >= previousPower
				and trailerCount >= previousTrailer
				and powerCount + trailerCount <= Rules.TWO_CAR_TRAIN_CEILINGS[tier]
		)
		previousPower, previousTrailer = powerCount, trailerCount
	end
end
check(
	"category top-speed hierarchy Commuter < LimitedExpress < Shinkansen",
	categoryMinMax.Commuter.max < categoryMinMax.LimitedExpress.min
		and categoryMinMax.LimitedExpress.max < categoryMinMax.Shinkansen.min
)

print(string.format("RailModelRules: %d checks passed", checks))
