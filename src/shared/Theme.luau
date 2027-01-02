--!strict
--[[
	City-management design system.
	Harbor navy surfaces with sea-glass actions and warm status colors.
]]

local Theme = {}

----------------------------------------------------------------------
-- Colors
----------------------------------------------------------------------
Theme.Colors = {
	bg = Color3.fromRGB(9, 18, 32),
	bgElevated = Color3.fromRGB(15, 29, 48),
	bgPanel = Color3.fromRGB(22, 39, 61),
	bgAlt = Color3.fromRGB(31, 52, 76),
	bgHover = Color3.fromRGB(43, 70, 97),
	bgActive = Color3.fromRGB(19, 78, 91),
	bgDisabled = Color3.fromRGB(29, 42, 59),

	stroke = Color3.fromRGB(55, 79, 104),
	strokeStrong = Color3.fromRGB(82, 111, 137),

	accent = Color3.fromRGB(96, 232, 210),
	accentHover = Color3.fromRGB(157, 248, 229),
	accentSoft = Color3.fromRGB(25, 94, 106),
	accentMuted = Color3.fromRGB(137, 208, 219),

	text = Color3.fromRGB(242, 248, 255),
	textDim = Color3.fromRGB(188, 206, 224),
	textMuted = Color3.fromRGB(151, 175, 197),

	success = Color3.fromRGB(110, 228, 167),
	warning = Color3.fromRGB(255, 200, 106),
	danger = Color3.fromRGB(255, 135, 132),
	dangerHover = Color3.fromRGB(255, 168, 156),
	info = Color3.fromRGB(128, 194, 255),

	zoneRes = Color3.fromRGB(64, 168, 96),
	zoneCom = Color3.fromRGB(64, 120, 210),
	zoneInd = Color3.fromRGB(210, 168, 56),

	previewValid = Color3.fromRGB(86, 175, 242),
	previewInvalid = Color3.fromRGB(239, 139, 53),
	selection = Color3.fromRGB(255, 220, 90),
	railAccent = Color3.fromRGB(112, 208, 255),
	gold = Color3.fromRGB(246, 204, 96),
}

-- Semantic aliases keep UI code readable while preserving legacy token names.
Theme.Colors.surface = Theme.Colors.bgPanel
Theme.Colors.surfaceRaised = Theme.Colors.bgElevated
Theme.Colors.surfaceInset = Theme.Colors.bgAlt
Theme.Colors.accentPrimary = Theme.Colors.accent
Theme.Colors.positive = Theme.Colors.success
Theme.Colors.textPrimary = Theme.Colors.text
Theme.Colors.textSecondary = Theme.Colors.textDim
Theme.Colors.textDisabled = Color3.fromRGB(142, 149, 160)
Theme.Colors.focus = Color3.fromRGB(128, 195, 245)
Theme.Colors.scrim = Color3.fromRGB(12, 14, 18)

-- Colorblind-safe map overlay palette (Okabe-Ito / Viridis-inspired: avoids red/green-only pairs)
Theme.Colors.overlayResidential = Color3.fromRGB(72, 190, 132)
Theme.Colors.overlayCommercial = Color3.fromRGB(93, 158, 232)
Theme.Colors.overlayIndustrial = Color3.fromRGB(235, 186, 91)
Theme.Colors.overlayLow = Color3.fromRGB(68, 119, 170) -- blue (low / congested / deficit)
Theme.Colors.overlayMid = Color3.fromRGB(238, 204, 102) -- sand/amber (mid / transition)
Theme.Colors.overlayHigh = Color3.fromRGB(0, 158, 115) -- teal (high / good / clear)
Theme.Colors.overlayAlert = Color3.fromRGB(213, 94, 0) -- vermilion-orange (hazard / outage / unserved)

-- Tool swatches & preview accents
Theme.Colors.toolTrafficLight = Color3.fromRGB(68, 170, 153)
Theme.Colors.toolStopSign = Color3.fromRGB(213, 94, 0)
Theme.Colors.toolRegionalGate = Color3.fromRGB(80, 90, 110)
Theme.Colors.toolOfficeTower = Color3.fromRGB(80, 155, 205)
Theme.Colors.toolTree = Color3.fromRGB(50, 130, 60)
Theme.Colors.toolTerrainRaise = Color3.fromRGB(90, 140, 70)
Theme.Colors.toolTerrainLower = Color3.fromRGB(110, 90, 60)
Theme.Colors.toolTerrainFlatten = Color3.fromRGB(120, 120, 80)
Theme.Colors.toolTerrainSmooth = Color3.fromRGB(100, 120, 100)
Theme.Colors.zoneTint = Color3.fromRGB(75, 170, 220)

-- Panel transparency (BackgroundTransparency values)
Theme.Transparency = {
	panel = 0.08,
	elevated = 0.02,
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
	caption = 12,
	xs = 12,
	sm = 14,
	md = 16,
	lg = 18,
	xl = 22,
	title = 28,
	display = 34,
}

----------------------------------------------------------------------
-- Spacing / radii
----------------------------------------------------------------------
Theme.Space = {
	xs = 4,
	sm = 8,
	md = 12,
	lg = 16,
	xl = 24,
	xxl = 32,
}

Theme.Radius = {
	sm = 8,
	md = 12,
	lg = 18,
	pill = 999,
}

Theme.Stroke = {
	hairline = 1,
	strong = 1.5,
	focus = 2,
}

Theme.Elevation = {
	flat = { transparency = 0.18, thickness = 1 },
	low = { transparency = 0.08, thickness = 1 },
	medium = { transparency = 0.02, thickness = 1.5 },
	high = { transparency = 0, thickness = 2 },
}

Theme.Target = {
	minTouch = 44,
}

Theme.Tooltip = {
	width = 220,
	holdSeconds = 0.3,
	displaySeconds = 2.5,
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

local reducedMotion = false

function Theme.setReducedMotion(enabled: boolean)
	reducedMotion = enabled
end

function Theme.isReducedMotion(): boolean
	return reducedMotion
end

function Theme.getTween(name: string): TweenInfo
	local info = Theme.Tween[name] or Theme.Tween.normal
	if reducedMotion then
		return TweenInfo.new(0, info.EasingStyle, info.EasingDirection)
	end
	return info
end

----------------------------------------------------------------------
-- Layout constants (Phase 15 compact HUD)
----------------------------------------------------------------------
Theme.Layout = {
	topBarHeight = 64,
	toolbarHeight = 60, -- category dock — keep city view clear
	contextPanelHeight = 148,
	panelWidth = 300,
	notifyWidth = 300,
	inspectWidth = 280,
	dockBottomPad = 10,
	sidePad = 10,
	contentMaxWidth = 720,
	compactBreakpoint = 720,
	phoneBreakpoint = 480,
	safeAreaGutter = 12,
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
	local elevation = if elevated then Theme.Elevation.medium else Theme.Elevation.low
	local stroke = Theme.applyStroke(
		frame,
		if elevated then Theme.Colors.strokeStrong else Theme.Colors.stroke,
		elevation.thickness
	)
	stroke.Transparency = elevation.transparency
end

return Theme
