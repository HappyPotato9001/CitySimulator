local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local env = table.clone(roblox)
local kit = luau.load(fs.readFile("src/server/Services/UtilityVisualKit.luau"), {
	environment = env,
	injectGlobals = true,
	debugName = "UtilityVisualKit",
})()

local function hasChildNamed(model, name)
	for _, d in model:GetDescendants() do
		if d.Name == name then
			return true
		end
	end
	return false
end

local function assertAllAnchoredParts(model, label)
	local count = 0
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			assert(d.Anchored == true, label .. " part must be anchored: " .. d.Name)
			count += 1
		end
	end
	assert(count >= 4, label .. " expected detailed multi-part model, got " .. count)
	return count
end

-- 1) Conduits: Power pylons/wires, Water pipes/valves, Sewage trunks/manholes
do
	local powerCorner = kit.buildConduitVisual("Power", roblox.Vector3.new(0, 0, 0), 16, {
		n = true,
		s = false,
		e = true,
		w = false,
	})
	assertAllAnchoredParts(powerCorner, "Power corner")
	assert(hasChildNamed(powerCorner, "PylonCrossarm"), "Power pylon builds crossarms")
	assert(hasChildNamed(powerCorner, "ConductorWire"), "Power pylon strings conductor wires")
	assert(hasChildNamed(powerCorner, "Insulator"), "Power pylon includes ceramic insulators")

	local waterTee = kit.buildConduitVisual("Water", roblox.Vector3.new(16, 0, 0), 16, {
		n = true,
		s = true,
		e = false,
		w = true,
	})
	assertAllAnchoredParts(waterTee, "Water tee")
	assert(hasChildNamed(waterTee, "WaterPipeMain"), "Water trunk hub present")
	assert(hasChildNamed(waterTee, "ValveHub"), "Water valve hub present")
	assert(hasChildNamed(waterTee, "WaterPipeBranch"), "Water directional branches present")

	local sewageIsolated = kit.buildConduitVisual("Sewage", roblox.Vector3.new(32, 0, 0), 16, {
		n = false,
		s = false,
		e = false,
		w = false,
	})
	assertAllAnchoredParts(sewageIsolated, "Sewage isolated")
	assert(hasChildNamed(sewageIsolated, "SewagePipeMain"), "Sewage manhole base present")
	assert(hasChildNamed(sewageIsolated, "ManholeCover"), "Sewage manhole cover present")
	assert(hasChildNamed(sewageIsolated, "SewagePipeBranch"), "Sewage branches present")
end

-- 2) All 7 utility facilities (multi-part counts, human-scaled entrances & architectural markers)
local expectedParts = {
	{
		kind = "SmallPowerPlant",
		size = 1,
		minParts = 14,
		markers = { "TurbineHall", "EntranceDoor", "PerimeterFence", "TransformerBank" },
	},
	{
		kind = "LargePowerPlant",
		size = 2,
		minParts = 28,
		markers = { "CoolingTower", "TurbineHall", "FuelConveyor", "SteamPipe", "EntranceDoor" },
	},
	{
		kind = "Substation",
		size = 1,
		minParts = 14,
		markers = { "TransformerBank", "BusbarConductor", "CircuitBreaker", "EntranceDoor", "PerimeterFence" },
	},
	{
		kind = "WaterTower",
		size = 1,
		minParts = 14,
		markers = { "WaterTank", "ValveShed", "AccessLadder", "EntranceDoor" },
	},
	{
		kind = "WaterPump",
		size = 1,
		minParts = 14,
		markers = { "PressureTank", "ValveWheel", "ControlCabinet", "EntranceDoor" },
	},
	{
		kind = "SewageOutlet",
		size = 1,
		minParts = 14,
		markers = { "OutfallHeadwall", "TrashGrate", "SafetyRail", "OutflowChannel" },
	},
	{
		kind = "SewagePlant",
		size = 2,
		minParts = 28,
		markers = { "ClarifierBasin", "DigesterDome", "FlareStack", "EntranceDoor", "PerimeterFence" },
	},
}

for _, spec in expectedParts do
	local m = kit.buildFacilityVisual(spec.kind, roblox.Vector3.new(0, 0, 0), spec.size, 16)
	local count = assertAllAnchoredParts(m, spec.kind)
	assert(hasChildNamed(m, "CompoundSlab"), spec.kind .. " builds CompoundSlab")
	assert(count >= spec.minParts, spec.kind .. " part count " .. count .. " < " .. spec.minParts)
	for _, marker in spec.markers do
		assert(hasChildNamed(m, marker), spec.kind .. " builds " .. marker)
	end
end

print("UtilityVisualKit: power pylons, water/sewage pipes, and all 7 upgraded utility facility models passed.")
