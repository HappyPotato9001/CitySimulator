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

-- Standardized 4.8-stud gauge, flush Y stacking, and catenary clearance
local g = Rules.TRACK_GEOMETRY
check("standardized 4.8-stud gauge (+/-2.4)", g.GAUGE == 4.8 and g.GAUGE_HALF == 2.4)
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
	Config = { GRID_SIZE = 16 },
	EconomyConfig = {
		RESOURCES = {
			Raw = { color = roblox.Color3.fromRGB(168, 128, 72) },
			Materials = { color = roblox.Color3.fromRGB(92, 134, 178) },
			Goods = { color = roblox.Color3.fromRGB(72, 152, 98) },
			Food = { color = roblox.Color3.fromRGB(204, 146, 56) },
			Consumer = { color = roblox.Color3.fromRGB(186, 86, 98) },
		},
	},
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
check("twenty-four catalog designs", #Rules.TRAIN_MODELS == 24)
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
				local seatStyle = Rules.seatStyleForModel(design, nil)
				assert(entry[1]:GetAttribute("SeatStyle") == seatStyle, design.id .. " SeatStyle attribute mismatch")
				for _, child in entry[1]:GetDescendants() do
					if child:IsA("Seat") then
						if seatStyle == "ShinkansenRecliner" or seatStyle == "TransverseExpress" then
							local _, yaw, _ = child.CFrame:ToOrientation()
							assert(math.abs(yaw) < 1e-4, design.id .. " transverse seat should face forward")
						elseif seatStyle == "LongitudinalBench" then
							local _, yaw, _ = child.CFrame:ToOrientation()
							assert(
								math.abs(math.abs(yaw) - math.rad(90)) < 1e-3,
								design.id .. " bench seat should face aisle"
							)
						end
					end
				end
				if tier == "Medium" or tier == "High" then
					local floorPart: any = entry[1]:FindFirstChild("Floor")
					local roofCap: any = entry[1]:FindFirstChild("RoofCap")
					assert(floorPart ~= nil and roofCap ~= nil, design.id .. " trailer missing Floor or RoofCap")
					assert(
						floorPart:FindFirstChild("CabinLight") == nil,
						design.id .. " CabinLight must not be mounted on Floor"
					)
					local cabinLight: any = roofCap:FindFirstChild("CabinLight")
					assert(
						cabinLight ~= nil and cabinLight:IsA("PointLight") and cabinLight.Brightness <= 0.4,
						design.id .. " CabinLight must be mounted on RoofCap with softened brightness"
					)
					local ceilGui: any = roofCap:FindFirstChild("InteriorCeiling")
					assert(
						ceilGui ~= nil and ceilGui:IsA("SurfaceGui") and ceilGui.LightInfluence == 1,
						design.id .. " InteriorCeiling must use LightInfluence == 1"
					)
				end
			end
			if tier ~= "Far" then
				local bogiePart: any = entry[1]:FindFirstChild("Bogie")
				assert(bogiePart ~= nil, design.id .. " " .. tier .. " missing Bogie")
				local wheelCount = 0
				for _, child in entry[1]:GetDescendants() do
					if child:IsA("BasePart") and child.Name == "Wheelset" then
						wheelCount += 1
						assert(
							child:IsA("Part") and child.Shape == roblox.Enum.PartType.Cylinder,
							design.id .. " Wheelset must be a Cylinder"
						)
						assert(
							child.Size.X > bogiePart.Size.X,
							design.id .. " Wheelset must extend wider than Bogie bolster"
						)
						local by = child:GetAttribute("BaseY")
						assert(
							type(by) == "number" and math.abs((by - child.Size.Y * 0.5) - -5.05) < 1e-3,
							design.id .. " Wheelset bottom must sit flush at -5.05"
						)
						if entry[3] == "trailer" then
							local floorPart: any = entry[1]:FindFirstChild("Floor")
							assert(floorPart ~= nil, design.id .. " trailer missing Floor")
							local floorTop = floorPart.CFrame.Position.Y + floorPart.Size.Y * 0.5
							local wheelTop = by + child.Size.Y * 0.5
							assert(floorTop > wheelTop, design.id .. " Floor top must sit strictly above Wheelset top")
						end
						local faces = 0
						for _, sg in child:GetChildren() do
							if sg:IsA("SurfaceGui") and sg.Name == "WheelFace" then
								faces += 1
							end
						end
						assert(faces == 2, design.id .. " Wheelset must have 2 WheelFace decals")
					end
				end
				assert(
					wheelCount >= 4,
					string.format("%s %s %s expected >= 4 Wheelsets, got %d", design.id, tier, entry[3], wheelCount)
				)
			end
			if
				(design.id == "N700S_Supreme" or design.id == "E5_Hayabusa")
				and entry[3] == "powerCar"
				and tier ~= "Far"
			then
				assert(entry[1]:FindFirstChild("NoseTip") ~= nil, design.id .. " bullet NoseTip missing")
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
			if tier ~= "Far" then
				local doorwayPairs: { [string]: { { leafSign: number, slideDelta: number } } } = {}
				for _, part in entry[1]:GetDescendants() do
					if part:IsA("BasePart") and string.sub(part.Name, 1, 4) == "Door" then
						local dSide = part:GetAttribute("DoorSide")
						local centerZ = part:GetAttribute("DoorCenterZ")
						local leafSign = part:GetAttribute("DoorLeafSign")
						local slideDelta = part:GetAttribute("SlideDelta")
						if type(dSide) == "number" and type(centerZ) == "number" then
							assert(
								type(leafSign) == "number" and type(slideDelta) == "number",
								design.id .. " door leaf missing DoorLeafSign/SlideDelta"
							)
							local dKey = string.format("%d:%.2f", dSide, centerZ)
							doorwayPairs[dKey] = doorwayPairs[dKey] or {}
							table.insert(doorwayPairs[dKey], {
								leafSign = leafSign,
								slideDelta = slideDelta,
							})
						end
					end
				end
				local expectedDoorways = if entry[3] == "powerCar" and design.category ~= "Commuter" then 2 else 4
				local pairCount = 0
				for dKey, leaves in doorwayPairs do
					pairCount += 1
					assert(
						#leaves == 2,
						string.format("%s %s doorway %s expected 2 leaves, got %d", design.id, entry[3], dKey, #leaves)
					)
					assert(
						leaves[1].leafSign + leaves[2].leafSign == 0,
						design.id .. " bi-parting leaves must have opposite DoorLeafSign"
					)
					assert(
						leaves[1].slideDelta * leaves[2].slideDelta < 0
							and math.abs(leaves[1].slideDelta + leaves[2].slideDelta) < 1e-4,
						design.id .. " bi-parting leaves must slide symmetrically toward both sides"
					)
				end
				assert(
					pairCount == expectedDoorways,
					string.format(
						"%s %s %s expected %d doorways, got %d",
						design.id,
						tier,
						entry[3],
						expectedDoorways,
						pairCount
					)
				)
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

-- Verify freight locomotives and flatcars also expose 4 wheelsets on Low/Medium/High
for _, tier in { "Low", "Medium", "High" } do
	local loco, locoCount = kit.buildFreightLocomotive(1, tier)
	local flat, flatCount = kit.buildContainerFlatcar(1, tier)
	for _, item in { { loco, locoCount, "freightLoco" }, { flat, flatCount, "flatcar" } } do
		local bogiePart: any = item[1]:FindFirstChild("Bogie")
		assert(bogiePart ~= nil, item[3] .. " " .. tier .. " missing Bogie")
		local wheels = 0
		for _, child in item[1]:GetDescendants() do
			if child:IsA("BasePart") and child.Name == "Wheelset" then
				wheels += 1
				assert(child.Size.X > bogiePart.Size.X, item[3] .. " Wheelset wider than Bogie")
			end
		end
		check(
			item[3] .. " " .. tier .. " exposes 4 wheelsets within ceiling",
			wheels >= 4 and item[2] <= Rules.CEILINGS[item[3]][tier]
		)
		item[1]:Destroy()
	end
end

-- Verify fleet selection categories, resolution, and wraparound cycling
local expectedCategories = { "All", "Commuter", "Express", "Bullet", "Metro", "Freight" }
check("fleet categories count is 6", #Rules.FLEET_CATEGORIES == #expectedCategories)
for i, expected in expectedCategories do
	check("fleet category order " .. expected, Rules.FLEET_CATEGORIES[i].id == expected)
end

local allFleet = Rules.getFleetChoices("All")
local nilFleet = Rules.getFleetChoices(nil)
check(
	"fleet choices include all 14 models plus Subway and Freight",
	#allFleet == #Rules.TRAIN_MODELS + 2 and #nilFleet == #allFleet
)

local seenFleetIds: { [string]: boolean } = {}
local partitionCount = 0
for _, choice in allFleet do
	check(
		"fleet choice " .. choice.id .. " has unique id and names",
		not seenFleetIds[choice.id] and #choice.shortName > 0 and #choice.displayName > 0
	)
	seenFleetIds[choice.id] = true
end
for _, cat in { "Commuter", "Express", "Bullet", "Metro", "Freight" } do
	local sub = Rules.getFleetChoices(cat :: any)
	check("fleet category " .. cat .. " non-empty", #sub >= 1)
	for _, entry in sub do
		check("fleet category filter matches " .. entry.id, entry.category == cat)
		partitionCount += 1
	end
end
check("fleet category filters partition all 16 choices", partitionCount == #allFleet)

local hayabusa = Rules.getFleetChoice("E5_Hayabusa", "Express")
local metro = Rules.getFleetChoice(nil, "Subway")
local freight = Rules.getFleetChoice(nil, "Freight")
local fallback = Rules.getFleetChoice("nonexistent_id", "unknown")
check(
	"fleet choice resolution handles catalog, Subway, Freight, and fallback",
	hayabusa.id == "E5_Hayabusa"
		and hayabusa.category == "Bullet"
		and metro.id == "Subway"
		and metro.category == "Metro"
		and freight.id == "Freight"
		and freight.category == "Freight"
		and fallback.id == "E235_Yamanote"
)

local curChoice = Rules.getFleetChoice("E235_Yamanote", "Commuter")
local prevFromFirst = Rules.cycleFleetChoice(curChoice.modelId, curChoice.trainType, -1)
check("cycling backward from first wraps to Freight", prevFromFirst.id == "Freight")
local forwardIds: { [string]: boolean } = {}
local cursor = curChoice
for _ = 1, #allFleet do
	cursor = Rules.cycleFleetChoice(cursor.modelId, cursor.trainType, 1)
	forwardIds[cursor.id] = true
end
local countUnique = 0
for _ in forwardIds do
	countUnique += 1
end
check(
	"forward cycle visits all 16 choices and returns to start",
	countUnique == #allFleet and cursor.id == curChoice.id
)

-- Realism checks: TailLamp SpotLight starts disabled, SurfaceGui MaxDistance budgets, BogieDetail tier gating, style-aware window corners
do
	local yamPower = kit.buildPowerCar(1, "High", "Commuter", "E235_Yamanote")
	local expTrailer = kit.buildTrailerCar(1, "High", "Express", true, "N700S_Supreme")
	local comTrailer = kit.buildTrailerCar(1, "High", "Commuter", true, "E235_Yamanote")
	local frontEnabled, tailDisabled = 0, 0
	for _, desc in yamPower:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name == "Headlamp" then
			local beam = desc:FindFirstChild("HeadlightBeam")
			if beam and beam:IsA("SpotLight") and beam.Enabled and desc:GetAttribute("EndSign") == -1 then
				frontEnabled += 1
			end
		end
	end
	for _, desc in comTrailer:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name == "TailLamp" then
			local beam = desc:FindFirstChild("HeadlightBeam")
			if beam and beam:IsA("SpotLight") and not beam.Enabled and desc:GetAttribute("EndSign") == 1 then
				tailDisabled += 1
			end
		end
	end
	check(
		"powerCar enables front Headlamp SpotLights and rear cab trailer starts TailLamp SpotLights disabled",
		frontEnabled >= 2 and tailDisabled >= 2
	)

	local lowPower = kit.buildPowerCar(1, "Low", "Commuter", "E235_Yamanote")
	local lowBogieDetails, lowWheelMaxOk = 0, true
	for _, desc in lowPower:GetDescendants() do
		if desc:IsA("SurfaceGui") and desc.Name == "BogieDetail" then
			lowBogieDetails += 1
		elseif desc:IsA("SurfaceGui") and desc.Name == "WheelFace" and desc.MaxDistance ~= 110 then
			lowWheelMaxOk = false
		end
	end
	local highBogieDetails, highBogieMaxOk = 0, true
	for _, desc in yamPower:GetDescendants() do
		if desc:IsA("SurfaceGui") and desc.Name == "BogieDetail" then
			highBogieDetails += 1
			if desc.MaxDistance ~= 110 then
				highBogieMaxOk = false
			end
		end
	end
	check(
		"BogieDetail is omitted at Low tier and capped at MaxDistance 110 on Medium/High alongside WheelFace",
		lowBogieDetails == 0 and lowWheelMaxOk and highBogieDetails >= 4 and highBogieMaxOk
	)

	local halt = kit.buildSmallHalt(1, "Medium")
	local stopSignMaxOk = false
	for _, desc in halt:GetDescendants() do
		if desc:IsA("BasePart") and desc.Name == "StopMarkerSign" then
			local sg = desc:FindFirstChildOfClass("SurfaceGui")
			if sg and sg.MaxDistance == 120 then
				stopSignMaxOk = true
			end
		end
	end
	check("StopMarkerSign SurfaceGui caps MaxDistance at 120", stopSignMaxOk)

	local function firstWindowCornerScale(model: any): number?
		for _, desc in model:GetDescendants() do
			if desc:IsA("SurfaceGui") and desc.Name == "WindowMullions" then
				for _, child in desc:GetDescendants() do
					if child:IsA("UICorner") then
						return child.CornerRadius.Scale
					end
				end
			end
		end
		return nil
	end
	local expCorner = firstWindowCornerScale(expTrailer)
	local comCorner = firstWindowCornerScale(comTrailer)
	check(
		"paintWindowRow applies rounder corners to Express (0.28) than Commuter (0.10)",
		expCorner ~= nil
			and comCorner ~= nil
			and math.abs(expCorner - 0.28) < 1e-4
			and math.abs(comCorner - 0.10) < 1e-4
	)
	yamPower:Destroy()
	lowPower:Destroy()
	halt:Destroy()
	expTrailer:Destroy()
	comTrailer:Destroy()

	-- Flagship additions: Starlight 700 Night Sleeper & Apex 900 Mag-Aero
	local sleeper = Rules.getTrainModel("Metro_NightSleeper")
	local apex = Rules.getTrainModel("Shinkansen_Apex")
	check(
		"New flagship trains registered cleanly in TRAIN_MODELS (24 total)",
		Rules.isTrainModelId("Metro_NightSleeper")
			and Rules.isTrainModelId("Shinkansen_Apex")
			and #Rules.TRAIN_MODELS == 24
			and sleeper.destLabel == "SLEEPER"
			and apex.maxSpeed == 134
	)

	-- Freight cargo variety stays within flatcar ceiling across all 4 variants & tiers
	local seenCargo: { [string]: boolean } = {}
	for seed = 0, 3 do
		local variant = Rules.freightCargoVariant(seed)
		seenCargo[variant] = true
		for _, tier in Rules.TIERS do
			local fc, fcCount = kit.buildContainerFlatcar(seed, tier, true)
			check(
				string.format("flatcar %s (%s) within ceiling", variant, tier),
				fc:GetAttribute("FreightCargo") == variant and fcCount <= Rules.CEILINGS.flatcar[tier]
			)
			fc:Destroy()
		end
	end
	check(
		"freightCargoVariant produces all 4 distinct cargo variants",
		seenCargo.Intermodal and seenCargo.Tanker and seenCargo.Timber and seenCargo.SteelCoil
	)
	check("freightCargoVariant guards NaN safely", Rules.freightCargoVariant(0 / 0) == "Intermodal")

	-- Animated level crossing metadata stays within crossingKit ceiling
	local xing, xingCount = kit.buildLevelCrossing("High")
	local taggedArms = 0
	local taggedLamps = 0
	for _, desc in xing:GetDescendants() do
		if desc:IsA("BasePart") then
			if desc.Name == "GateArm" and typeof(desc:GetAttribute("CrossingSide")) == "number" then
				taggedArms += 1
				assert(typeof(desc:GetAttribute("BaseLocalPos")) == "Vector3", "GateArm missing BaseLocalPos")
			elseif desc.Name == "StopLamp" and typeof(desc:GetAttribute("CrossingSide")) == "number" then
				taggedLamps += 1
			end
		end
	end
	check(
		"level crossing tags CrossingSide on both gates and lamps within ceiling",
		taggedArms == 2 and taggedLamps == 2 and xingCount <= Rules.CEILINGS.crossingKit.High
	)
	xing:Destroy()

	-- Scharfenberg coupler drawbar for JR-style linked formations
	local couplerLink = kit.buildCouplerLink()
	check(
		"buildCouplerLink builds metallic drawbar with GangwayOffsetY and lock band SurfaceGui",
		couplerLink ~= nil
			and couplerLink.Name == "CouplerLink"
			and typeof(couplerLink:GetAttribute("GangwayOffsetY")) == "number"
			and couplerLink:FindFirstChildOfClass("SurfaceGui") ~= nil
	)
	couplerLink:Destroy()
end

print(string.format("RailModelRules: %d checks passed", checks))
