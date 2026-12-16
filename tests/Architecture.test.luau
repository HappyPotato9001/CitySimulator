local roblox = require("@lune/roblox")
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local style = require("../src/shared/FacadeStyle")
local function exercise(enabled)
	local services = {
		ReplicatedStorage = {
			Shared = {
				GridUtil = {
					inBounds = function()
						return true
					end,
				},
				ReleaseConfig = { ENABLE_BUILDING_REMAKE = enabled },
				FacadeStyle = style,
				PlayerScaleRules = require("../src/shared/PlayerScaleRules"),
			},
		},
		RunService = {
			IsStudio = function()
				return true
			end,
		},
	}
	return luau.load(fs.readFile("src/server/Services/Architecture.luau"), {
		injectGlobals = true,
		environment = {
			game = {
				GetService = function(_, name)
					return services[name]
				end,
			},
			script = {
				Parent = {
					GridService = {
						hasRoad = function(x, z)
							return x == 4 and z == 5
						end,
					},
				},
			},
			require = function(module)
				return assert(module)
			end,
			Vector3 = roblox.Vector3,
			CFrame = roblox.CFrame,
			Color3 = roblox.Color3,
			Instance = roblox.Instance,
			Enum = roblox.Enum,
			UDim2 = roblox.UDim2,
		},
	})()
end

local on = exercise(true)
local off = exercise(false)
local count = 0
for _, category in
	{
		"Residential",
		"Commercial",
		"Office",
		"Industrial",
		"FireStation",
		"PoliceStation",
		"Clinic",
		"Hospital",
		"ElementarySchool",
		"HighSchool",
		"University",
		"WasteDepot",
		"RecyclingCenter",
		"WastePlant",
		"Park",
		"Museum",
		"Landmark",
		"Stadium",
		"ConventionCenter",
		"SmallHotel",
		"StandardHotel",
		"LuxuryHotel",
	}
do
	for level = 1, 5 do
		for tier = 1, 3 do
			local function build(kit)
				local model = roblox.Instance.new("Model")
				local body = roblox.Instance.new("Part")
				body.Size = roblox.Vector3.new(8, 5, 8)
				body.CFrame = roblox.CFrame.new(10, 5, 20)
				body.Color = roblox.Color3.fromRGB(74, 92, 102)
				body.CanCollide = true
				body.Parent = model
				kit.decorate(model, body, category, category, 4, 4, 1, level, 317, tier)
				assert(body.CanCollide and body.Size == roblox.Vector3.new(8, 5, 8))
				return model
			end
			local model = build(on)
			local repeatModel = build(on)
			local parts = model:FindFirstChild("ArchitecturalDetails"):GetChildren()
			local repeated = repeatModel:FindFirstChild("ArchitecturalDetails"):GetChildren()
			local budget = if category == "Industrial" then 8 elseif category == "Park" then 1 else 6
			assert(#parts <= budget and #parts == #repeated)
			for index, part in parts do
				assert(not part.CanCollide and not part.CanQuery and not part.CanTouch)
				assert(part.CFrame == repeated[index].CFrame and part.Color == repeated[index].Color)
			end
			assert(build(off):FindFirstChild("ArchitecturalDetails") == nil)
			count += 1
		end
	end
end
print(
	string.format(
		"Architecture: %d catalog/level/tier cases passed for determinism, detail caps, and flag-off behavior",
		count
	)
)
