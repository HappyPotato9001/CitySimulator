--!strict
--[[
	Phase 15 — restrained toast notifications with severity accent and dedupe.
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)

local Notify = {}

local host: Frame? = nil
local recent: { [string]: number } = {}
local viewportConnection: RBXScriptConnection? = nil
local cameraChangedConnection: RBXScriptConnection? = nil
local DEDUPE_SECONDS = 4
local MAX_VISIBLE = 4

local function updateHostWidth(frame: Frame)
	local camera = workspace.CurrentCamera
	if camera then
		local width = math.max(240, math.min(Theme.Layout.notifyWidth, camera.ViewportSize.X - Theme.Space.xxl))
		frame.Size = UDim2.fromOffset(width, 240)
		frame.Position = UDim2.new(0.5, -width / 2, 0, Theme.Layout.topBarHeight + Theme.Space.md)
	end
end

function Notify.mount(parent: Instance): Frame
	if viewportConnection then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	if cameraChangedConnection then
		cameraChangedConnection:Disconnect()
		cameraChangedConnection = nil
	end
	local frame = Instance.new("Frame")
	frame.Name = "Notifications"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(Theme.Layout.notifyWidth, 240)
	frame.Position = UDim2.new(0.5, -Theme.Layout.notifyWidth / 2, 0, Theme.Layout.topBarHeight + Theme.Space.md)
	frame.ZIndex = 50
	frame.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, Theme.Space.sm)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = frame

	host = frame
	local function bindCamera()
		if viewportConnection then
			viewportConnection:Disconnect()
			viewportConnection = nil
		end
		local camera = workspace.CurrentCamera
		if camera then
			updateHostWidth(frame)
			viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				if host == frame and frame.Parent then
					updateHostWidth(frame)
				end
			end)
		end
	end
	if not cameraChangedConnection then
		cameraChangedConnection = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			if host == frame then
				bindCamera()
			end
		end)
	end
	bindCamera()
	pcall(function()
		frame.Destroying:Connect(function()
			if host == frame then
				host = nil
				if viewportConnection then
					viewportConnection:Disconnect()
					viewportConnection = nil
				end
				if cameraChangedConnection then
					cameraChangedConnection:Disconnect()
					cameraChangedConnection = nil
				end
			end
		end)
	end)

	return frame
end

local function kindAccent(kind: string?): Color3
	if kind == "error" then
		return Theme.Colors.danger
	elseif kind == "success" then
		return Theme.Colors.success
	elseif kind == "warning" then
		return Theme.Colors.warning
	end
	return Theme.Colors.accent
end

local function kindMark(kind: string?): string
	if kind == "error" then
		return "✕"
	elseif kind == "success" then
		return "✓"
	elseif kind == "warning" then
		return "!"
	end
	return "i"
end

local function durationForKind(kind: string?): number
	if kind == "error" then
		return 5.0
	elseif kind == "warning" then
		return 4.0
	end
	return 3.2
end

function Notify.push(message: string, kind: string?)
	if not host or message == "" then
		return
	end

	local key = (kind or "info") .. "|" .. message
	local now = os.clock()
	if recent[key] and (now - recent[key]) < DEDUPE_SECONDS then
		return
	end
	recent[key] = now
	task.delay(DEDUPE_SECONDS, function()
		if recent[key] == now then
			recent[key] = nil
		end
	end)

	local children = host:GetChildren()
	local toasts = {}
	for _, c in children do
		if c:IsA("Frame") and c.Name == "Toast" then
			table.insert(toasts, c)
		end
	end
	while #toasts >= MAX_VISIBLE do
		toasts[1]:Destroy()
		table.remove(toasts, 1)
	end

	local toast = Instance.new("Frame")
	toast.Name = "Toast"
	toast.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch + Theme.Space.xs)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.BackgroundColor3 = Theme.Colors.bgElevated
	toast.BackgroundTransparency = Theme.Transparency.panel
	toast.BorderSizePixel = 0
	toast.ZIndex = 51
	Theme.applyCorner(toast, Theme.Radius.md)
	Theme.applyStroke(toast, Theme.Colors.strokeStrong, Theme.Stroke.hairline)
	toast.Parent = host

	local stripe = Instance.new("Frame")
	stripe.Name = "Accent"
	stripe.Size = UDim2.new(0, 4, 1, -12)
	stripe.Position = UDim2.fromOffset(6, 6)
	stripe.BackgroundColor3 = kindAccent(kind)
	stripe.BorderSizePixel = 0
	Theme.applyCorner(stripe, 2)
	stripe.Parent = toast

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, 16, 0.5, 0)
	badge.Size = UDim2.fromOffset(22, 22)
	badge.BackgroundColor3 = kindAccent(kind)
	badge.BorderSizePixel = 0
	badge.ZIndex = 52
	Theme.applyCorner(badge, 11)
	badge.Parent = toast

	local badgeGlyph = Instance.new("TextLabel")
	badgeGlyph.Name = "Glyph"
	badgeGlyph.Size = UDim2.fromScale(1, 1)
	badgeGlyph.BackgroundTransparency = 1
	badgeGlyph.TextColor3 = Color3.new(1, 1, 1)
	badgeGlyph.Font = Theme.Font.bold
	badgeGlyph.TextSize = 13
	badgeGlyph.Text = kindMark(kind)
	badgeGlyph.ZIndex = 53
	badgeGlyph.Parent = badge

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, -56, 0, Theme.Space.xxl)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.Position = UDim2.fromOffset(46, 6)
	label.BackgroundTransparency = 1
	label.TextColor3 = Theme.Colors.text
	label.Font = Theme.Font.medium
	label.TextSize = Theme.TextSize.sm
	label.Text = message
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 52
	label.Parent = toast
	label.TextYAlignment = Enum.TextYAlignment.Center

	-- Tap anywhere on a toast to dismiss it immediately
	local dismissHit = Instance.new("TextButton")
	dismissHit.Name = "DismissHit"
	dismissHit.Size = UDim2.fromScale(1, 1)
	dismissHit.BackgroundTransparency = 1
	dismissHit.Text = ""
	dismissHit.AutoButtonColor = false
	dismissHit.ZIndex = 54
	dismissHit.Parent = toast
	pcall(function()
		dismissHit.Activated:Connect(function()
			if toast.Parent then
				toast:Destroy()
			end
		end)
	end)

	toast.BackgroundTransparency = 1
	stripe.BackgroundTransparency = 1
	badge.BackgroundTransparency = 1
	badgeGlyph.TextTransparency = 1
	label.TextTransparency = 1
	pcall(function()
		TweenService:Create(toast, Theme.getTween("normal"), { BackgroundTransparency = 0.08 }):Play()
		TweenService:Create(stripe, Theme.getTween("normal"), { BackgroundTransparency = 0 }):Play()
		TweenService:Create(badge, Theme.getTween("normal"), { BackgroundTransparency = 0 }):Play()
		TweenService:Create(badgeGlyph, Theme.getTween("normal"), { TextTransparency = 0 }):Play()
		TweenService:Create(label, Theme.getTween("normal"), { TextTransparency = 0 }):Play()
	end)

	task.delay(durationForKind(kind), function()
		if not toast.Parent then
			return
		end
		local okTw, tw = pcall(function()
			local t = TweenService:Create(toast, Theme.getTween("slow"), { BackgroundTransparency = 1 })
			TweenService:Create(stripe, Theme.getTween("slow"), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(badge, Theme.getTween("slow"), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(badgeGlyph, Theme.getTween("slow"), { TextTransparency = 1 }):Play()
			TweenService:Create(label, Theme.getTween("slow"), { TextTransparency = 1 }):Play()
			t:Play()
			return t
		end)
		if okTw and tw then
			tw.Completed:Wait()
		end
		if toast.Parent then
			toast:Destroy()
		end
	end)
end

function Notify.clear()
	if not host then
		return
	end
	for _, child in host:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

return Notify
