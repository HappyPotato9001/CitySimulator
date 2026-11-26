--!strict
--[[
	Phase 15 — reusable HUD building blocks (CS2-inspired chrome).
]]

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local IconConfig = require(ReplicatedStorage.Shared.IconConfig)

local Components = {}

export type IconButtonOpts = {
	name: string,
	glyph: string?,
	imageId: string?,
	caption: string?,
	size: UDim2?,
	tint: Color3?,
	onClick: (() -> ())?,
}

----------------------------------------------------------------------
-- Panels
----------------------------------------------------------------------
function Components.panel(parent: Instance, name: string, size: UDim2, pos: UDim2?, elevated: boolean?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos or UDim2.new()
	f.BorderSizePixel = 0
	Theme.applyPanelStyle(f, elevated == true)
	f.Parent = parent
	return f
end

function Components.segment(parent: Instance, name: string, height: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = UDim2.new(0, 0, 1, 0)
	f.AutomaticSize = Enum.AutomaticSize.X
	f.BackgroundColor3 = Theme.Colors.bgAlt
	f.BackgroundTransparency = 0.35
	f.BorderSizePixel = 0
	Theme.applyCorner(f, Theme.Radius.sm)
	Theme.applyPadding(f, Theme.Space.sm)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, Theme.Space.sm)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = f
	f.Parent = parent
	return f
end

function Components.separator(parent: Instance, layoutOrder: number?): Frame
	local s = Instance.new("Frame")
	s.Name = "Sep"
	s.Size = UDim2.fromOffset(1, 18)
	s.BackgroundColor3 = Theme.Colors.stroke
	s.BackgroundTransparency = 0.35
	s.BorderSizePixel = 0
	s.LayoutOrder = layoutOrder or 0
	s.Parent = parent
	return s
end

----------------------------------------------------------------------
-- Text
----------------------------------------------------------------------
function Components.label(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2?,
	pos: UDim2?
): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = size or UDim2.fromOffset(80, 22)
	l.Position = pos or UDim2.new()
	l.Font = Theme.Font.medium
	l.TextSize = Theme.TextSize.sm
	l.TextColor3 = Theme.Colors.text
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = parent
	return l
end

----------------------------------------------------------------------
-- Buttons
----------------------------------------------------------------------
function Components.button(parent: Instance, name: string, text: string, size: UDim2?): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size or UDim2.fromOffset(72, 28)
	b.BackgroundColor3 = Theme.Colors.bgAlt
	b.BackgroundTransparency = 0.15
	b.TextColor3 = Theme.Colors.text
	b.Font = Theme.Font.medium
	b.TextSize = Theme.TextSize.sm
	b.Text = text
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Active = true
	Theme.applyCorner(b, Theme.Radius.sm)
	Theme.applyStroke(b, Theme.Colors.stroke, 1)
	b.Parent = parent

	b.MouseEnter:Connect(function()
		if b:GetAttribute("Selected") then
			return
		end
		TweenService:Create(b, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgHover }):Play()
	end)
	b.MouseLeave:Connect(function()
		if b:GetAttribute("Selected") then
			return
		end
		TweenService:Create(b, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgAlt }):Play()
	end)
	return b
end

function Components.setSelected(btn: GuiObject, selected: boolean)
	btn:SetAttribute("Selected", selected)
	if btn:IsA("GuiButton") or btn:IsA("Frame") then
		local target = if selected then Theme.Colors.bgActive else Theme.Colors.bgAlt
		TweenService:Create(btn, Theme.Tween.fast, { BackgroundColor3 = target }):Play()
	end
end

--- Icon tile: verified imageId or glyph fallback. Never uses invented asset IDs.
function Components.iconButton(parent: Instance, opts: IconButtonOpts): TextButton
	local size = opts.size or UDim2.fromOffset(48, 48)
	local btn = Instance.new("TextButton")
	btn.Name = opts.name
	btn.Size = size
	btn.BackgroundColor3 = Theme.Colors.bgAlt
	btn.BackgroundTransparency = 0.12
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	btn.Active = true
	Theme.applyCorner(btn, Theme.Radius.sm)
	Theme.applyStroke(btn, Theme.Colors.stroke, 1)
	btn.Parent = parent

	local imageId = if typeof(opts.imageId) == "string"
			and opts.imageId ~= ""
			and string.find(opts.imageId, "rbxasset") == 1
		then opts.imageId
		else nil

	if imageId then
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.Size = UDim2.new(1, -12, 1, if opts.caption then -20 else -12)
		img.Position = UDim2.new(0, 6, 0, 4)
		img.Image = imageId
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = btn
	else
		local glyph = Instance.new("TextLabel")
		glyph.Name = "Glyph"
		glyph.BackgroundTransparency = 1
		glyph.Size = UDim2.new(1, 0, 1, if opts.caption then -16 else 0)
		glyph.Font = Theme.Font.bold
		glyph.TextSize = if opts.caption then 16 else 18
		glyph.TextColor3 = opts.tint or Theme.Colors.text
		glyph.Text = opts.glyph or "·"
		glyph.Parent = btn
	end

	if opts.caption then
		local cap = Instance.new("TextLabel")
		cap.Name = "Caption"
		cap.BackgroundTransparency = 1
		cap.Size = UDim2.new(1, -4, 0, 14)
		cap.Position = UDim2.new(0, 2, 1, -15)
		cap.Font = Theme.Font.medium
		cap.TextSize = 10
		cap.TextColor3 = Theme.Colors.textDim
		cap.Text = opts.caption
		cap.TextTruncate = Enum.TextTruncate.AtEnd
		cap.Parent = btn
	end

	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Selected") then
			return
		end
		TweenService:Create(btn, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgHover }):Play()
	end)
	btn.MouseLeave:Connect(function()
		if btn:GetAttribute("Selected") then
			return
		end
		TweenService:Create(btn, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgAlt }):Play()
	end)
	if opts.onClick then
		btn.MouseButton1Click:Connect(opts.onClick)
	end
	return btn
end

function Components.iconFromDef(
	parent: Instance,
	name: string,
	def: IconConfig.IconDef,
	size: UDim2?,
	onClick: (() -> ())?
): TextButton
	return Components.iconButton(parent, {
		name = name,
		glyph = def.glyph,
		imageId = IconConfig.resolveImage(def),
		caption = def.label,
		size = size,
		tint = def.tint,
		onClick = onClick,
	})
end

----------------------------------------------------------------------
-- Tool tile (construction context grid)
----------------------------------------------------------------------
export type ToolTileOpts = {
	name: string,
	title: string,
	costText: string?,
	hint: string?,
	glyph: string?,
	swatch: Color3?,
	affordable: boolean?,
	onClick: (() -> ())?,
}

function Components.toolTile(parent: Instance, opts: ToolTileOpts): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = opts.name
	btn.Size = UDim2.fromOffset(100, 72)
	btn.BackgroundColor3 = Theme.Colors.bgAlt
	btn.BackgroundTransparency = 0.1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	Theme.applyCorner(btn, Theme.Radius.sm)
	Theme.applyStroke(btn, Theme.Colors.stroke, 1)
	btn.Parent = parent

	local swatch = Instance.new("Frame")
	swatch.Name = "Swatch"
	swatch.Size = UDim2.fromOffset(28, 28)
	swatch.Position = UDim2.new(0, 8, 0, 8)
	swatch.BackgroundColor3 = opts.swatch or Theme.Colors.bgHover
	swatch.BorderSizePixel = 0
	Theme.applyCorner(swatch, Theme.Radius.sm)
	swatch.Parent = btn

	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency = 1
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.Font = Theme.Font.bold
	glyph.TextSize = 14
	glyph.TextColor3 = Theme.Colors.text
	glyph.Text = opts.glyph or "·"
	glyph.Parent = swatch

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -44, 0, 16)
	title.Position = UDim2.new(0, 40, 0, 6)
	title.Font = Theme.Font.medium
	title.TextSize = Theme.TextSize.xs
	title.TextColor3 = Theme.Colors.text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = opts.title
	title.Parent = btn

	local cost = Instance.new("TextLabel")
	cost.Name = "Cost"
	cost.BackgroundTransparency = 1
	cost.Size = UDim2.new(1, -44, 0, 14)
	cost.Position = UDim2.new(0, 40, 0, 24)
	cost.Font = Theme.Font.mono
	cost.TextSize = 10
	cost.TextXAlignment = Enum.TextXAlignment.Left
	cost.Text = opts.costText or ""
	cost.Parent = btn

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.Size = UDim2.new(1, -12, 0, 14)
	hint.Position = UDim2.new(0, 8, 1, -18)
	hint.Font = Theme.Font.regular
	hint.TextSize = 10
	hint.TextColor3 = Theme.Colors.textMuted
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextTruncate = Enum.TextTruncate.AtEnd
	hint.Text = opts.hint or ""
	hint.Parent = btn

	local function applyAfford(ok: boolean?)
		local affordable = ok ~= false
		cost.TextColor3 = if affordable then Theme.Colors.success else Theme.Colors.danger
		btn.BackgroundTransparency = if affordable then 0.1 else 0.35
	end
	applyAfford(opts.affordable)
	btn:SetAttribute("Affordable", opts.affordable ~= false)

	btn.MouseEnter:Connect(function()
		if btn:GetAttribute("Selected") then
			return
		end
		TweenService:Create(btn, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgHover }):Play()
	end)
	btn.MouseLeave:Connect(function()
		if btn:GetAttribute("Selected") then
			return
		end
		TweenService:Create(btn, Theme.Tween.fast, { BackgroundColor3 = Theme.Colors.bgAlt }):Play()
	end)
	if opts.onClick then
		btn.MouseButton1Click:Connect(opts.onClick)
	end

	btn:SetAttribute("UpdateAfford", true)
	;(btn :: any)._applyAfford = applyAfford
	return btn
end

function Components.setToolTileAffordable(btn: TextButton, affordable: boolean)
	local cost = btn:FindFirstChild("Cost")
	if cost and cost:IsA("TextLabel") then
		cost.TextColor3 = if affordable then Theme.Colors.success else Theme.Colors.danger
	end
	btn.BackgroundTransparency = if affordable then 0.1 else 0.35
	btn:SetAttribute("Affordable", affordable)
end

----------------------------------------------------------------------
-- Window chrome
----------------------------------------------------------------------
function Components.windowTitle(parent: Frame, title: string, onClose: (() -> ())?): TextLabel
	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.Size = UDim2.new(1, 0, 0, 28)
	bar.BackgroundTransparency = 1
	bar.Parent = parent

	local t = Components.label(bar, "Title", title, UDim2.new(1, -36, 1, 0))
	t.Font = Theme.Font.bold
	t.TextSize = Theme.TextSize.md

	if onClose then
		local close = Components.button(bar, "Close", "✕", UDim2.fromOffset(28, 24))
		close.Position = UDim2.new(1, -28, 0.5, -12)
		close.TextSize = Theme.TextSize.sm
		close.MouseButton1Click:Connect(onClose)
	end
	return t
end

----------------------------------------------------------------------
-- Scroll grid host
----------------------------------------------------------------------
function Components.scrollGrid(parent: Instance, name: string, size: UDim2, cellSize: Vector2?): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.Size = size
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.strokeStrong
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = parent

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(cellSize and cellSize.X or 100, cellSize and cellSize.Y or 72)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll

	Theme.applyPadding(scroll, Theme.Space.sm)
	return scroll
end

return Components
