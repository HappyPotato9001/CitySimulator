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
local DEDUPE_SECONDS = 4
local MAX_VISIBLE = 4

function Notify.mount(parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = "Notifications"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(0, Theme.Layout.notifyWidth, 0, 240)
	frame.Position = UDim2.new(0.5, -Theme.Layout.notifyWidth / 2, 0, Theme.Layout.topBarHeight + 14)
	frame.ZIndex = 50
	frame.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, Theme.Space.sm)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = frame

	host = frame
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
	toast.Size = UDim2.new(1, 0, 0, 40)
	toast.BackgroundColor3 = Theme.Colors.bgElevated
	toast.BackgroundTransparency = 0.08
	toast.BorderSizePixel = 0
	toast.ZIndex = 51
	Theme.applyCorner(toast, Theme.Radius.sm)
	Theme.applyStroke(toast, Theme.Colors.stroke, 1)
	toast.Parent = host

	local stripe = Instance.new("Frame")
	stripe.Name = "Accent"
	stripe.Size = UDim2.new(0, 3, 1, -8)
	stripe.Position = UDim2.new(0, 4, 0, 4)
	stripe.BackgroundColor3 = kindAccent(kind)
	stripe.BorderSizePixel = 0
	Theme.applyCorner(stripe, 2)
	stripe.Parent = toast

	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.new(1, -18, 1, -8)
	label.Position = UDim2.new(0, 14, 0, 4)
	label.BackgroundTransparency = 1
	label.TextColor3 = Theme.Colors.text
	label.Font = Theme.Font.medium
	label.TextSize = Theme.TextSize.sm
	label.Text = message
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.ZIndex = 52
	label.Parent = toast

	toast.BackgroundTransparency = 1
	label.TextTransparency = 1
	TweenService:Create(toast, Theme.Tween.normal, { BackgroundTransparency = 0.08 }):Play()
	TweenService:Create(label, Theme.Tween.normal, { TextTransparency = 0 }):Play()

	task.delay(3.2, function()
		if not toast.Parent then
			return
		end
		local tw = TweenService:Create(toast, Theme.Tween.slow, { BackgroundTransparency = 1 })
		local tw2 = TweenService:Create(label, Theme.Tween.slow, { TextTransparency = 1 })
		tw:Play()
		tw2:Play()
		tw.Completed:Wait()
		toast:Destroy()
	end)
end

return Notify
