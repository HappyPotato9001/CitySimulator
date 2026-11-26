--!strict
--[[
	Phase 15 — Premium city-management design system (CS2-inspired).
	Dark charcoal / slate, muted blue accent, restrained status colors.
]]

local Theme = {}

----------------------------------------------------------------------
-- Colors
----------------------------------------------------------------------
Theme.Colors = {
	bg = Color3.fromRGB(16, 18, 22),
	bgElevated = Color3.fromRGB(24, 27, 33),
	bgPanel = Color3.fromRGB(28, 31, 38),
	bgAlt = Color3.fromRGB(34, 38, 46),
	bgHover = Color3.fromRGB(42, 48, 58),
	bgActive = Color3.fromRGB(48, 92, 140),
	bgDisabled = Color3.fromRGB(36, 38, 44),

	stroke = Color3.fromRGB(55, 62, 74),
	strokeStrong = Color3.fromRGB(78, 88, 104),

	accent = Color3.fromRGB(70, 140, 200),
	accentSoft = Color3.fromRGB(50, 100, 150),
	accentMuted = Color3.fromRGB(90, 130, 170),

	text = Color3.fromRGB(236, 240, 246),
	textDim = Color3.fromRGB(152, 162, 176),
	textMuted = Color3.fromRGB(108, 116, 130),

	success = Color3.fromRGB(70, 180, 115),
	warning = Color3.fromRGB(210, 160, 60),
	danger = Color3.fromRGB(210, 72, 72),
	info = Color3.fromRGB(88, 155, 210),

	zoneRes = Color3.fromRGB(64, 168, 96),
	zoneCom = Color3.fromRGB(64, 120, 210),
	zoneInd = Color3.fromRGB(210, 168, 56),

	previewValid = Color3.fromRGB(70, 200, 120),
	previewInvalid = Color3.fromRGB(220, 70, 70),
	selection = Color3.fromRGB(255, 220, 90),
}

-- Panel transparency (BackgroundTransparency values)
Theme.Transparency = {
	panel = 0.12,
	elevated = 0.08,
	overlay = 0.18,
	ghost = 0.35,
}

----------------------------------------------------------------------
-- Typography
----------------------------------------------------------------------
Theme.Font = {
	regular = Enum.Font.Gotham,
	medium = Enum.Font.GothamMedium,
	bold = Enum.Font.GothamBold,
	mono = Enum.Font.RobotoMono,
}

Theme.TextSize = {
	xs = 11,
	sm = 12,
	md = 13,
	lg = 15,
	xl = 17,
	title = 18,
}

----------------------------------------------------------------------
-- Spacing / radii
----------------------------------------------------------------------
Theme.Space = {
	xs = 4,
	sm = 6,
	md = 10,
	lg = 14,
	xl = 20,
}

Theme.Radius = {
	sm = 4,
	md = 6,
	lg = 8,
}

----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------
Theme.Tween = {
	fast = TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	normal = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	slow = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	valueFlash = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
}

----------------------------------------------------------------------
-- Layout constants (Phase 15 compact HUD)
----------------------------------------------------------------------
Theme.Layout = {
	topBarHeight = 38,
	toolbarHeight = 54, -- category dock — keep city view clear
	contextPanelHeight = 140,
	panelWidth = 300,
	notifyWidth = 300,
	inspectWidth = 280,
	dockBottomPad = 10,
	sidePad = 10,
}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
function Theme.applyCorner(instance: Instance, radius: number?)
	local existing = instance:FindFirstChildOfClass("UICorner")
	if existing then
		existing.CornerRadius = UDim.new(0, radius or Theme.Radius.md)
		return existing
	end
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.Radius.md)
	c.Parent = instance
	return c
end

function Theme.applyStroke(instance: Instance, color: Color3?, thickness: number?)
	local existing = instance:FindFirstChildOfClass("UIStroke")
	if existing then
		existing.Color = color or Theme.Colors.stroke
		existing.Thickness = thickness or 1
		return existing
	end
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Colors.stroke
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = instance
	return s
end

function Theme.applyPadding(instance: Instance, pad: number?)
	local p = pad or Theme.Space.md
	local existing = instance:FindFirstChildOfClass("UIPadding")
	if existing then
		existing.PaddingTop = UDim.new(0, p)
		existing.PaddingBottom = UDim.new(0, p)
		existing.PaddingLeft = UDim.new(0, p)
		existing.PaddingRight = UDim.new(0, p)
		return existing
	end
	local ui = Instance.new("UIPadding")
	ui.PaddingTop = UDim.new(0, p)
	ui.PaddingBottom = UDim.new(0, p)
	ui.PaddingLeft = UDim.new(0, p)
	ui.PaddingRight = UDim.new(0, p)
	ui.Parent = instance
	return ui
end

function Theme.applyPanelStyle(frame: Frame, elevated: boolean?)
	frame.BackgroundColor3 = if elevated then Theme.Colors.bgElevated else Theme.Colors.bgPanel
	frame.BackgroundTransparency = if elevated then Theme.Transparency.elevated else Theme.Transparency.panel
	frame.BorderSizePixel = 0
	Theme.applyCorner(frame, Theme.Radius.md)
	Theme.applyStroke(frame, Theme.Colors.stroke, 1)
end

return Theme
