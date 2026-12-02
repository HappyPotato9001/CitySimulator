--!strict
-- Call from the Studio server command bar with a disposable R15 dummy as the argument.
local RunService = game:GetService("RunService")
local ReleaseConfig = require(game:GetService("ReplicatedStorage").Shared.ReleaseConfig)

return function(source: Model)
	assert(RunService:IsStudio() and ReleaseConfig.ENABLE_SCALE_PROBE, "Enable the scale probe in a Studio test copy")
	assert(source.Archivable, "Use an archivable R15 dummy")
	local rig = source:Clone()
	local ok, result = pcall(function()
		for _, item in rig:GetDescendants() do
			if item:IsA("BaseScript") then
				item:Destroy()
			end
		end
		local humanoid = assert(rig:FindFirstChildOfClass("Humanoid"), "Missing Humanoid")
		assert(
			humanoid.RigType == Enum.HumanoidRigType.R15 and humanoid.AutomaticScalingEnabled,
			"Requires automatically scaled R15"
		)
		local root = rig:FindFirstChild("HumanoidRootPart")
		assert(root and root:IsA("BasePart"), "Missing root")
		root.Anchored = true
		rig:PivotTo(CFrame.new(0, 2000, 0))
		rig.Parent = workspace
		local originals: { [NumberValue]: number } = {}
		for _, name in { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" } do
			local value = humanoid:FindFirstChild(name)
			assert(value and value:IsA("NumberValue"), "Missing " .. name)
			originals[value] = value.Value
		end
		task.wait(1)
		local baseline = rig:GetExtentsSize()
		for value, original in originals do
			value.Value = original * 0.12
		end
		task.wait(1)
		local scaled = rig:GetExtentsSize()
		for value, original in originals do
			value.Value = original
		end
		task.wait(1)
		local restored = rig:GetExtentsSize()
		return {
			baseline = baseline,
			scaled = scaled,
			restored = restored,
			restorationErrorStuds = (restored - baseline).Magnitude,
			fitsNominalOpening = scaled.X < 0.48 and scaled.Y < 0.84,
		}
	end)
	rig:Destroy()
	assert(ok, tostring(result))
	return result
end
