--!strict
-- Call from the Studio server command bar with a disposable R15 dummy as the argument.
local RunService = game:GetService("RunService")
local ReleaseConfig = require(game:GetService("ReplicatedStorage").Shared.ReleaseConfig)

local clearance = require(script.Parent.ScaleProbeClearance)
local names = { "BodyHeightScale", "BodyWidthScale", "BodyDepthScale", "HeadScale" }
return function(source: Model, observe: boolean?)
	assert(RunService:IsStudio() and ReleaseConfig.ENABLE_SCALE_PROBE, "Enable the scale probe in a Studio test copy")
	assert(not game:GetService("Players"):GetPlayerFromCharacter(source), "Use a dummy, not a player")
	assert(source.Archivable, "Use an archivable R15 dummy")
	local rig = source:Clone()
	local ok, result = pcall(function()
		for _, item in rig:GetDescendants() do
			if item:IsA("BasePart") then
				item.CanCollide = false
				item.CanTouch = false
			elseif item:IsA("BaseScript") then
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
		rig.Name = "ScaleProbePreview"
		rig:PivotTo(source:GetPivot() * CFrame.new(8, 0, 0))
		rig.Parent = workspace
		local values = {}
		local originals = {}
		for i, name in names do
			local value = humanoid:FindFirstChild(name)
			assert(value and value:IsA("NumberValue") and value.Value > 0, "Missing or invalid " .. name)
			values[i] = value
			originals[i] = value.Value
		end
		task.wait(1)
		local baseline = rig:GetExtentsSize()
		local hip = humanoid.HipHeight
		local starter = game:GetService("StarterPlayer")
		local camera = workspace.CurrentCamera
		local rows = {
			"BEGIN SCALE PROBE " .. source.Name,
			string.format(
				"WalkSpeed %.3f  UseJumpPower %s  JumpPower %.3f  JumpHeight %.3f  Starter zoom %.2f..%.2f  server camera FOV %s",
				humanoid.WalkSpeed,
				tostring(humanoid.UseJumpPower),
				humanoid.JumpPower,
				humanoid.JumpHeight,
				starter.CameraMinZoomDistance,
				starter.CameraMaxZoomDistance,
				if camera then tostring(camera.FieldOfView) else "unavailable"
			),
			"Movement and Citizen zoom need separate tuning; probe only reads them. Client camera/clipping not measured.",
			"requested | value ratios height/width/depth/head | before W/D/H | after W/D/H | geometry ratios W/D/H | hip before/after | left/right/top clearance | opening | restore error studs",
		}
		local worst = 0
		local function dimensions(v: Vector3): string
			return string.format("%.5f/%.5f/%.5f", v.X, v.Z, v.Y)
		end
		for _, scale in { 0.12, 0.20, 0.30, 0.50, 1.00, 0.05 } do
			for i, value in values do
				value.Value = originals[i] * scale
			end
			task.wait(if observe and scale == 0.12 then 10 else 1)
			local size = rig:GetExtentsSize()
			local scaledHip = humanoid.HipHeight
			local side, top, fits = clearance(size.X, size.Y)
			local ratios = {}
			for i, value in values do
				ratios[i] = string.format("%.5f", value.Value / originals[i])
				value.Value = originals[i]
			end
			task.wait(1)
			local err = (rig:GetExtentsSize() - baseline).Magnitude
			worst = math.max(worst, err)
			table.insert(
				rows,
				string.format(
					"%.2f | %s | %s | %s | %s | %.5f/%.5f | %.5f/%.5f/%.5f | %s | %.7f",
					scale,
					table.concat(ratios, "/"),
					dimensions(baseline),
					dimensions(size),
					dimensions(size / baseline),
					hip,
					scaledHip,
					side,
					side,
					top,
					if fits then "PASS" else "FAIL",
					err
				)
			)
		end
		table.insert(rows, "restoration error within 0.001 studs: " .. (if worst <= 0.001 then "yes" else "no"))
		return table.concat(rows, "\n")
	end)
	rig:Destroy()
	assert(ok, tostring(result))
	print(result)
end
