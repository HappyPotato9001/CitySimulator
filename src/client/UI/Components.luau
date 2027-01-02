--!strict
--[[
	Reusable city-management HUD building blocks.
]]

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local IconConfig = require(ReplicatedStorage.Shared.IconConfig)

local Feedback = require(script.Parent.Feedback)
local Components = {}

local function ensureTarget(size: UDim2): UDim2
	if not UserInputService.TouchEnabled then
		return size
	end
	return UDim2.new(
		size.X.Scale,
		if size.X.Scale == 0 then math.max(Theme.Target.minTouch, size.X.Offset) else size.X.Offset,
		size.Y.Scale,
		if size.Y.Scale == 0 then math.max(Theme.Target.minTouch, size.Y.Offset) else size.Y.Offset
	)
end

function Components.responsiveScale(target: GuiObject): UIScale
	local scale = Instance.new("UIScale")
	scale.Name = "ResponsiveScale"
	scale.Parent = target
	local viewportConnection: RBXScriptConnection? = nil
	local cameraChangedConnection: RBXScriptConnection? = nil
	local function updateScale()
		local camera = workspace.CurrentCamera
		if not camera then
			scale.Scale = 1
			return
		end
		if UserInputService.TouchEnabled then
			local fit = math.min(camera.ViewportSize.X / 840, camera.ViewportSize.Y / 480)
			scale.Scale = math.clamp(fit, 0.72, 1)
		else
			local fit = math.min(camera.ViewportSize.X / 960, camera.ViewportSize.Y / 600)
			scale.Scale = math.clamp(fit, 0.85, 1)
		end
	end
	local function bindCamera()
		if viewportConnection then
			viewportConnection:Disconnect()
			viewportConnection = nil
		end
		local camera = workspace.CurrentCamera
		updateScale()
		if camera then
			viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
		end
	end
	cameraChangedConnection = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	bindCamera()
	scale.Destroying:Connect(function()
		if viewportConnection then
			viewportConnection:Disconnect()
		end
		if cameraChangedConnection then
			cameraChangedConnection:Disconnect()
		end
	end)
	return scale
end

function Components.tooltip(target: GuiObject, text: string)
	target:SetAttribute("TooltipText", text)
	if target:GetAttribute("HasTooltip") then
		return
	end
	target:SetAttribute("HasTooltip", true)
	local tip = Instance.new("TextLabel")
	tip.Name = "Tooltip"
	tip.Size = UDim2.fromOffset(Theme.Tooltip.width, 0)
	tip.AutomaticSize = Enum.AutomaticSize.Y
	tip.BackgroundColor3 = Theme.Colors.surfaceRaised
	tip.TextColor3 = Theme.Colors.textPrimary
	tip.Font = Theme.Font.medium
	tip.TextSize = Theme.TextSize.caption
	tip.TextWrapped = true
	tip.Text = text
	tip.Visible = false
	tip.Active = false
	tip.ZIndex = 100
	Theme.applyPadding(tip, Theme.Space.sm)
	Theme.applyCorner(tip, Theme.Radius.sm)
	Theme.applyStroke(tip, Theme.Colors.strokeStrong, Theme.Stroke.hairline)
	-- Parent to the HUD on demand so scrolling shelves don't clip the reason.
	local function show()
		local hud = target:FindFirstAncestorOfClass("ScreenGui")
		local caption = target:GetAttribute("DisabledReason") or target:GetAttribute("TooltipText")
		if not hud or not caption or caption == "" then
			return
		end
		if hud.AbsoluteSize.X <= 0 or hud.AbsoluteSize.Y <= 0 then
			return
		end
		tip.Text = caption
		tip.Parent = hud
		local pos, size = target.AbsolutePosition, target.AbsoluteSize
		local x = math.clamp(pos.X, 8, math.max(8, hud.AbsoluteSize.X - Theme.Tooltip.width - 8))
		local above = pos.Y > hud.AbsoluteSize.Y * 0.5
		local y = math.clamp(pos.Y + (if above then -6 else size.Y + 6), 8, math.max(8, hud.AbsoluteSize.Y - 8))
		tip.AnchorPoint = Vector2.new(0, if above then 1 else 0)
		tip.Position = UDim2.fromOffset(x, y)
		tip.Visible = true
	end
	local function hide()
		tip.Visible = false
		tip.Parent = nil
	end
	target.Destroying:Connect(function()
		tip:Destroy()
	end)
	target.MouseEnter:Connect(show)
	target.MouseLeave:Connect(hide)
	target.SelectionGained:Connect(show)
	target.SelectionLost:Connect(hide)
	target:GetPropertyChangedSignal("AbsolutePosition"):Connect(hide)
	target.AncestryChanged:Connect(hide)
	if target:IsA("GuiButton") then
		target.Activated:Connect(hide)
	end
	-- Touch alternative: holding briefly on a control shows its tooltip for 2.5s without blocking taps.
	local touchSerial = 0
	target.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchSerial += 1
			local serial = touchSerial
			task.delay(Theme.Tooltip.holdSeconds, function()
				if touchSerial == serial and target.Parent then
					show()
					task.delay(Theme.Tooltip.displaySeconds, function()
						if touchSerial == serial and tip.Parent then
							hide()
						end
					end)
				end
			end)
		end
	end)
	target.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			touchSerial += 1
			hide()
		end
	end)
end

local function applyButtonState(button: GuiButton)
	local selected = button:GetAttribute("Selected") == true
	local disabled = not button.Active
	local variant = button:GetAttribute("Variant")
	local primary = variant == "primary"
	local danger = variant == "danger"
	local hover = button:GetAttribute("Hovered") == true
	local pressed = button:GetAttribute("Pressed") == true
	button.BackgroundColor3 = if disabled
		then Theme.Colors.bgDisabled
		elseif selected or pressed then Theme.Colors.bgActive
		elseif danger then (if hover then Theme.Colors.dangerHover else Theme.Colors.danger)
		elseif primary then (if hover then Theme.Colors.accentHover else Theme.Colors.accentPrimary)
		elseif hover then Theme.Colors.bgHover
		else Theme.Colors.bgAlt
	if button:IsA("TextButton") then
		local saved = button:GetAttribute("SavedTextColor")
		if disabled or primary or danger then
			if not saved then
				button:SetAttribute("SavedTextColor", button.TextColor3)
			end
			button.TextColor3 = if disabled
				then Theme.Colors.textDisabled
				elseif selected or pressed then Theme.Colors.textPrimary
				else Theme.Colors.bg
		elseif typeof(saved) == "Color3" then
			button.TextColor3 = saved
			button:SetAttribute("SavedTextColor", nil)
		end
	end
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then
		local focused = button:GetAttribute("Focused") == true
		stroke.Color = if focused
			then Theme.Colors.focus
			elseif selected then Theme.Colors.accent
			elseif hover and not disabled then Theme.Colors.strokeStrong
			else Theme.Colors.stroke
		stroke.Thickness = if focused
			then Theme.Stroke.focus
			elseif selected then Theme.Stroke.strong
			else Theme.Stroke.hairline
	end
end

local function bindButtonStates(button: GuiButton)
	button.Selectable = true
	button.Activated:Connect(function()
		if button.Active then
			Feedback.select()
		end
	end)
	button.MouseEnter:Connect(function()
		if button.Active and button:GetAttribute("Selected") ~= true then
			button:SetAttribute("Hovered", true)
			applyButtonState(button)
		end
	end)
	button.MouseLeave:Connect(function()
		button:SetAttribute("Hovered", false)
		button:SetAttribute("Pressed", false)
		applyButtonState(button)
	end)
	button.MouseButton1Down:Connect(function()
		if button.Active then
			button:SetAttribute("Pressed", true)
			applyButtonState(button)
		end
	end)
	button.MouseButton1Up:Connect(function()
		button:SetAttribute("Pressed", false)
		applyButtonState(button)
	end)
	button.SelectionGained:Connect(function()
		button:SetAttribute("Focused", true)
		applyButtonState(button)
	end)
	button.SelectionLost:Connect(function()
		button:SetAttribute("Focused", false)
		applyButtonState(button)
	end)
	button:GetPropertyChangedSignal("Active"):Connect(function()
		applyButtonState(button)
	end)
end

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
function Components.panel(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2?,
	elevated: boolean?,
	customBounds: boolean?
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos or UDim2.new()
	f.BorderSizePixel = 0
	Theme.applyPanelStyle(f, elevated == true)
	f.Parent = parent
	Components.responsiveScale(f)
	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(0, 0)
	constraint.Parent = f
	if customBounds then
		return f
	end
	local viewportConnection: RBXScriptConnection? = nil
	local cameraChangedConnection: RBXScriptConnection? = nil
	local function updateMaxSize()
		if viewportConnection then
			viewportConnection:Disconnect()
			viewportConnection = nil
		end
		local camera = workspace.CurrentCamera
		if camera then
			constraint.MaxSize = Vector2.new(
				math.max(240, camera.ViewportSize.X - Theme.Space.xl),
				math.max(200, camera.ViewportSize.Y - Theme.Space.xl)
			)
			viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateMaxSize)
		end
	end
	updateMaxSize()
	cameraChangedConnection = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(updateMaxSize)
	f.Destroying:Connect(function()
		if viewportConnection then
			viewportConnection:Disconnect()
		end
		if cameraChangedConnection then
			cameraChangedConnection:Disconnect()
		end
	end)
	return f
end

function Components.segment(parent: Instance, name: string, height: number?): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = if height then UDim2.fromOffset(0, height) else UDim2.fromScale(0, 1)
	f.AutomaticSize = Enum.AutomaticSize.X
	f.BackgroundColor3 = Theme.Colors.bgAlt
	f.BackgroundTransparency = 0.35
	f.BorderSizePixel = 0
	Theme.applyCorner(f, Theme.Radius.sm)
	local padding = Theme.applyPadding(f, Theme.Space.sm)
	padding.PaddingTop = UDim.new()
	padding.PaddingBottom = UDim.new()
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
function Components.label(parent: Instance, name: string, text: string, size: UDim2?, pos: UDim2?): TextLabel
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
function Components.button(parent: Instance, name: string, text: string, size: UDim2?, variant: string?): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = ensureTarget(size or UDim2.fromOffset(88, Theme.Target.minTouch))
	b.BackgroundTransparency = 0
	b.TextColor3 = Theme.Colors.text
	b.Font = if variant == "primary" then Theme.Font.bold else Theme.Font.medium
	b.TextSize = Theme.TextSize.sm
	b.Text = text
	b.AutoButtonColor = false
	b.BorderSizePixel = 0
	b.Active = true
	b:SetAttribute("Variant", variant or "default")
	Theme.applyCorner(b, Theme.Radius.sm)
	Theme.applyStroke(b, Theme.Colors.stroke, Theme.Stroke.hairline)
	b.Parent = parent
	bindButtonStates(b)
	applyButtonState(b)
	return b
end

function Components.setSelected(btn: GuiObject, selected: boolean)
	btn:SetAttribute("Selected", selected)
	if btn:IsA("GuiButton") then
		applyButtonState(btn)
		local indicator = btn:FindFirstChild("SelectionMark")
		if indicator and indicator:IsA("Frame") then
			indicator.Visible = selected
		end
		local swatch = btn:FindFirstChild("Swatch")
		if swatch and swatch:IsA("Frame") then
			swatch.BackgroundTransparency = if selected then 0 else 0.05
		end
	elseif btn:IsA("Frame") then
		local target = if selected then Theme.Colors.bgActive else Theme.Colors.bgAlt
		TweenService:Create(btn, Theme.getTween("fast"), { BackgroundColor3 = target }):Play()
	end
end

function Components.setEnabled(btn: GuiButton, enabled: boolean, reason: string?)
	btn:SetAttribute("DisabledReason", if enabled then nil else reason or "Currently unavailable")
	if not enabled and not btn:GetAttribute("HasTooltip") then
		Components.tooltip(btn, "")
	end
	btn.Active = enabled
	btn.Selectable = enabled
	applyButtonState(btn)
end

function Components.toggle(
	parent: Instance,
	name: string,
	labelText: string,
	initialValue: boolean,
	onChanged: (boolean) -> ()
): TextButton
	local button = Components.button(
		parent,
		name,
		labelText .. (if initialValue then "  On" else "  Off"),
		UDim2.fromOffset(180, Theme.Target.minTouch)
	)
	button:SetAttribute("Value", initialValue)
	local function setValue(value: boolean)
		button:SetAttribute("Value", value)
		button.Text = labelText .. (if value then "  On" else "  Off")
		Components.setSelected(button, value)
	end
	button.Activated:Connect(function()
		local value = button:GetAttribute("Value") ~= true
		setValue(value)
		onChanged(value)
	end)
	setValue(initialValue)
	return button
end

local function vectorPiece(
	parent: Instance,
	name: string,
	size: Vector2,
	position: Vector2,
	color: Color3,
	rotation: number?
): Frame
	local piece = Instance.new("Frame")
	piece.Name = name
	piece.Size = UDim2.fromOffset(size.X, size.Y)
	piece.Position = UDim2.fromOffset(position.X, position.Y)
	piece.BackgroundColor3 = color
	piece.BorderSizePixel = 0
	piece.Rotation = rotation or 0
	piece.Parent = parent
	return piece
end

function Components.vectorIcon(parent: Instance, kind: string, size: number, tint: Color3?): Frame?
	local iconKinds: { [string]: boolean } = {
		Select = true,
		Roads = true,
		Zoning = true,
		Buildings = true,
		Electricity = true,
		Water = true,
		Services = true,
		Transit = true,
		Landscaping = true,
		Districts = true,
		Demolish = true,
		Terrain = true,
	}
	if not iconKinds[kind] then
		return nil
	end
	local root = Instance.new("Frame")
	root.Name = "VectorIcon"
	root.Size = UDim2.fromOffset(size, size)
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.new(0.5, 0, 0, 6)
	root.BackgroundTransparency = 1
	root.Active = false
	root.Parent = parent
	local iconColor = tint or Theme.Colors.accentPrimary
	local muted = Theme.Colors.textSecondary
	if kind == "Roads" then
		vectorPiece(root, "Road", Vector2.new(24, 7), Vector2.new(0, 8), muted, nil)
		for x = 3, 19, 8 do
			vectorPiece(root, "Lane", Vector2.new(4, 1), Vector2.new(x, 11), Theme.Colors.bg, nil)
		end
	elseif kind == "Zoning" or kind == "Districts" then
		for row = 0, 1 do
			for column = 0, 1 do
				local cell =
					vectorPiece(root, "Cell", Vector2.new(9, 9), Vector2.new(2 + column * 11, 2 + row * 11), iconColor)
				Theme.applyCorner(cell, 2)
			end
		end
	elseif kind == "Buildings" then
		for index, height in { 10, 16, 22 } do
			vectorPiece(
				root,
				"Building",
				Vector2.new(5, height),
				Vector2.new(2 + (index - 1) * 8, 24 - height),
				iconColor,
				nil
			)
		end
	elseif kind == "Electricity" then
		vectorPiece(root, "BoltTop", Vector2.new(7, 12), Vector2.new(8, 0), iconColor, 20)
		vectorPiece(root, "BoltBottom", Vector2.new(7, 12), Vector2.new(7, 12), iconColor, 20)
	elseif kind == "Water" then
		local drop = vectorPiece(root, "Drop", Vector2.new(13, 13), Vector2.new(5, 2), iconColor, 45)
		Theme.applyCorner(drop, 6)
		local base = vectorPiece(root, "Base", Vector2.new(14, 12), Vector2.new(5, 10), iconColor)
		Theme.applyCorner(base, 6)
	elseif kind == "Services" then
		vectorPiece(root, "CrossVertical", Vector2.new(7, 23), Vector2.new(8, 0), iconColor)
		vectorPiece(root, "CrossHorizontal", Vector2.new(23, 7), Vector2.new(0, 8), iconColor)
	elseif kind == "Transit" then
		vectorPiece(root, "Route", Vector2.new(24, 3), Vector2.new(0, 10), muted)
		for _, x in { 1, 9, 17 } do
			local stop = vectorPiece(root, "Stop", Vector2.new(8, 8), Vector2.new(x, 7), iconColor)
			Theme.applyCorner(stop, Theme.Radius.pill)
		end
	elseif kind == "Landscaping" then
		vectorPiece(root, "Trunk", Vector2.new(4, 12), Vector2.new(10, 12), muted)
		for _, position in { Vector2.new(4, 4), Vector2.new(11, 0), Vector2.new(15, 7) } do
			local leaf = vectorPiece(root, "Leaf", Vector2.new(9, 9), position, iconColor)
			Theme.applyCorner(leaf, Theme.Radius.pill)
		end
	elseif kind == "Demolish" then
		vectorPiece(root, "CrossDown", Vector2.new(4, 26), Vector2.new(10, -1), iconColor, 45)
		vectorPiece(root, "CrossUp", Vector2.new(4, 26), Vector2.new(10, -1), iconColor, -45)
	elseif kind == "Terrain" then
		for index, width in { 9, 16, 23 } do
			vectorPiece(root, "Contour", Vector2.new(width, 3), Vector2.new((24 - width) / 2, index * 6), iconColor)
		end
	else
		local outline = vectorPiece(root, "Target", Vector2.new(18, 18), Vector2.new(3, 3), iconColor)
		outline.BackgroundTransparency = 1
		Theme.applyStroke(outline, iconColor, Theme.Stroke.strong)
		vectorPiece(root, "TargetCenter", Vector2.new(4, 4), Vector2.new(10, 10), iconColor)
	end
	return root
end

function Components.slider(
	parent: Instance,
	name: string,
	labelText: string,
	minimum: number,
	maximum: number,
	initialValue: number,
	formatValue: ((number) -> string)?,
	onChanged: (number) -> ()
): (Frame, (number) -> ())
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = UDim2.new(1, 0, 0, 72)
	root.BackgroundTransparency = 1
	root.Parent = parent
	local readout = Components.label(root, "Readout", "", UDim2.new(1, 0, 0, 22))
	local track = Instance.new("TextButton")
	track.Name = "Track"
	track.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	track.Position = UDim2.fromOffset(0, 28)
	track.Text = ""
	track.AutoButtonColor = false
	track.BackgroundColor3 = Theme.Colors.surfaceInset
	track.BorderSizePixel = 0
	Theme.applyCorner(track, Theme.Radius.pill)
	track.Parent = root
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Theme.Colors.accentPrimary
	fill.BorderSizePixel = 0
	Theme.applyCorner(fill, Theme.Radius.pill)
	fill.Parent = track
	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Size = UDim2.fromOffset(20, 20)
	thumb.BackgroundColor3 = Theme.Colors.textPrimary
	thumb.BorderSizePixel = 0
	Theme.applyCorner(thumb, Theme.Radius.pill)
	Theme.applyStroke(thumb, Theme.Colors.accentPrimary, Theme.Stroke.strong)
	thumb.Parent = track
	local value = math.clamp(initialValue, minimum, maximum)
	local dragging = false
	local function render(nextValue: number, notify: boolean)
		value = math.clamp(nextValue, minimum, maximum)
		local alpha = math.clamp((value - minimum) / math.max(maximum - minimum, 1e-6), 0, 1)
		fill.Size = UDim2.fromScale(alpha, 1)
		thumb.Position = UDim2.fromScale(alpha, 0.5)
		readout.Text = labelText .. ": " .. (if formatValue then formatValue(value) else string.format("%.0f", value))
		if notify then
			onChanged(value)
		end
	end
	local function update(input: InputObject)
		local width = math.max(1, track.AbsoluteSize.X)
		local alpha = math.clamp((input.Position.X - track.AbsolutePosition.X) / width, 0, 1)
		render(minimum + (maximum - minimum) * alpha, true)
	end
	local pointer: InputObject? = nil
	track.MouseEnter:Connect(function()
		track.BackgroundColor3 = Theme.Colors.bgHover
	end)
	track.MouseLeave:Connect(function()
		track.BackgroundColor3 = Theme.Colors.surfaceInset
	end)
	track.InputBegan:Connect(function(input)
		if
			track.Active
			and not dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			dragging = true
			pointer = input
			thumb.Size = UDim2.fromOffset(24, 24)
			update(input)
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input)
		if
			pointer
			and (
				input == pointer
				or (
					pointer.UserInputType == Enum.UserInputType.MouseButton1
					and input.UserInputType == Enum.UserInputType.MouseMovement
				)
			)
		then
			update(input)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if input == pointer then
			dragging = false
			pointer = nil
			thumb.Size = UDim2.fromOffset(20, 20)
		end
	end)
	root.Destroying:Connect(function()
		moved:Disconnect()
		ended:Disconnect()
	end)
	render(value, false)
	return root, function(nextValue: number)
		if not dragging then
			render(nextValue, false)
		end
	end
end

function Components.tabs(
	parent: Instance,
	name: string,
	items: { string },
	initialSelection: string,
	onSelected: (string) -> ()
): (Frame, (string) -> ())
	local root = Instance.new("Frame")
	root.Name = name
	root.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	root.BackgroundTransparency = 1
	root.Parent = parent
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, Theme.Space.xs)
	layout.Parent = root
	local buttons: { [string]: TextButton } = {}
	local function setSelected(value: string)
		for item, button in buttons do
			Components.setSelected(button, item == value)
		end
	end
	for index, item in items do
		local button = Components.button(root, item, item, UDim2.fromOffset(0, Theme.Target.minTouch))
		button.AutomaticSize = Enum.AutomaticSize.X
		button.LayoutOrder = index
		buttons[item] = button
		button.Activated:Connect(function()
			setSelected(item)
			onSelected(item)
		end)
	end
	setSelected(initialSelection)
	return root, setSelected
end

function Components.listRow(parent: Instance, name: string, text: string, onClick: (() -> ())?): TextButton
	local row = Components.button(parent, name, text, UDim2.new(1, 0, 0, Theme.Target.minTouch))
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextWrapped = true
	Theme.applyPadding(row, Theme.Space.md)
	if onClick then
		row.Activated:Connect(onClick)
	end
	return row
end

function Components.card(parent: Instance, name: string, size: UDim2, elevated: boolean?): Frame
	local root = Components.panel(parent, name, size, nil, elevated)
	Theme.applyPadding(root, Theme.Space.md)
	return root
end

function Components.progressBar(parent: Instance, name: string, value: number, tint: Color3?): Frame
	local track = Instance.new("Frame")
	track.Name = name
	track.Size = UDim2.new(1, 0, 0, Theme.Space.sm)
	track.BackgroundColor3 = Theme.Colors.surfaceInset
	track.BorderSizePixel = 0
	Theme.applyCorner(track, Theme.Radius.pill)
	track.Parent = parent
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(math.clamp(value, 0, 1), 1)
	fill.BackgroundColor3 = tint or Theme.Colors.accentPrimary
	fill.BorderSizePixel = 0
	Theme.applyCorner(fill, Theme.Radius.pill)
	fill.Parent = track
	return track
end

function Components.modal(parent: Instance, name: string, size: UDim2): (Frame, Frame)
	local scrim = Instance.new("Frame")
	scrim.Name = name .. "Scrim"
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = Theme.Colors.bg
	scrim.BackgroundTransparency = Theme.Transparency.overlay
	scrim.BorderSizePixel = 0
	scrim.ZIndex = 80
	scrim.Parent = parent
	local body = Components.panel(scrim, name, size, UDim2.fromScale(0.5, 0.5), true)
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.ZIndex = 81
	return scrim, body
end

function Components.scrollArea(parent: Instance, name: string, size: UDim2): ScrollingFrame
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = name
	scroll.Size = size
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.Colors.strokeStrong
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = parent
	return scroll
end

--- Icon tile: verified imageId or glyph fallback. Never uses invented asset IDs.
function Components.iconButton(parent: Instance, opts: IconButtonOpts): TextButton
	local size = ensureTarget(opts.size or UDim2.fromOffset(48, 48))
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
	Theme.applyStroke(btn, Theme.Colors.stroke, Theme.Stroke.hairline)
	btn.Parent = parent
	bindButtonStates(btn)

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
		img.Position = UDim2.fromOffset(6, 4)
		img.Image = imageId
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = btn
	elseif not Components.vectorIcon(btn, opts.name, 24, opts.tint) then
		local glyph = Instance.new("TextLabel")
		glyph.Name = "Glyph"
		glyph.BackgroundTransparency = 1
		glyph.Size = UDim2.new(1, 0, 1, if opts.caption then -16 else 0)
		glyph.Font = Theme.Font.bold
		glyph.TextSize = if opts.caption then Theme.TextSize.md else Theme.TextSize.lg
		glyph.TextColor3 = opts.tint or Theme.Colors.text
		glyph.Text = opts.glyph or "·"
		glyph.Parent = btn
	end

	if opts.caption then
		local cap = Instance.new("TextLabel")
		cap.Name = "Caption"
		cap.BackgroundTransparency = 1
		cap.Size = UDim2.new(1, -4, 0, 14)
		cap.Position = UDim2.new(0, 2, 1, -19)
		cap.Font = Theme.Font.medium
		cap.TextSize = Theme.TextSize.caption
		cap.TextColor3 = Theme.Colors.textPrimary
		cap.Text = opts.caption
		cap.TextTruncate = Enum.TextTruncate.AtEnd
		cap.Parent = btn
	end

	if not opts.caption then
		Components.tooltip(btn, opts.name)
	end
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
	btn.Size = ensureTarget(UDim2.fromOffset(184, 76))
	btn.BackgroundColor3 = Theme.Colors.bgAlt
	btn.BackgroundTransparency = 0.1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.BorderSizePixel = 0
	Theme.applyCorner(btn, Theme.Radius.sm)
	Theme.applyStroke(btn, Theme.Colors.stroke, Theme.Stroke.hairline)
	btn.Parent = parent
	bindButtonStates(btn)

	local swatch = Instance.new("Frame")
	swatch.Name = "Swatch"
	swatch.Size = UDim2.fromOffset(28, 28)
	swatch.Position = UDim2.fromOffset(8, 8)
	swatch.BackgroundColor3 = opts.swatch or Theme.Colors.bgHover
	swatch.BorderSizePixel = 0
	Theme.applyCorner(swatch, Theme.Radius.sm)
	swatch.Parent = btn

	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency = 1
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.Font = Theme.Font.bold
	glyph.TextSize = Theme.TextSize.md
	local tint = swatch.BackgroundColor3
	local brightness = 0.213 * tint.R + 0.715 * tint.G + 0.072 * tint.B
	glyph.TextColor3 = if brightness > 0.48 then Theme.Colors.bg else Theme.Colors.textPrimary
	glyph.Text = opts.glyph or "·"
	glyph.Parent = swatch

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, -44, 0, 16)
	title.Position = UDim2.fromOffset(40, 6)
	title.Font = Theme.Font.medium
	title.TextSize = Theme.TextSize.sm
	title.TextColor3 = Theme.Colors.text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = opts.title
	title.Parent = btn

	local cost = Instance.new("TextLabel")
	cost.Name = "Cost"
	cost.BackgroundTransparency = 1
	cost.Size = UDim2.new(1, -44, 0, 14)
	cost.Position = UDim2.fromOffset(40, 24)
	cost.Font = Theme.Font.mono
	cost.TextSize = Theme.TextSize.caption
	cost.TextXAlignment = Enum.TextXAlignment.Left
	cost.Text = opts.costText or ""
	cost.Parent = btn

	local hint = Instance.new("TextLabel")
	hint.Name = "Hint"
	hint.BackgroundTransparency = 1
	hint.Size = UDim2.new(1, -16, 0, 30)
	hint.Position = UDim2.fromOffset(8, 41)
	hint.TextWrapped = true
	hint.TextYAlignment = Enum.TextYAlignment.Top
	hint.Font = Theme.Font.regular
	hint.TextSize = Theme.TextSize.caption
	hint.TextColor3 = Theme.Colors.textSecondary
	hint.TextXAlignment = Enum.TextXAlignment.Left
	hint.TextTruncate = Enum.TextTruncate.AtEnd
	hint.Text = opts.hint or ""
	hint.Parent = btn

	local function applyAfford(ok: boolean?)
		local affordable = ok ~= false
		cost.TextColor3 = if affordable then Theme.Colors.positive else Theme.Colors.warning
		btn:SetAttribute("Affordable", affordable)
	end
	applyAfford(opts.affordable)
	Components.tooltip(btn, table.concat({ opts.title, opts.costText or "", opts.hint or "" }, " · "))
	if opts.onClick then
		btn.Activated:Connect(opts.onClick)
	end

	btn:SetAttribute("UpdateAfford", true)
	return btn
end

function Components.setToolTileAffordable(btn: TextButton, affordable: boolean)
	local cost = btn:FindFirstChild("Cost")
	if cost and cost:IsA("TextLabel") then
		cost.TextColor3 = if affordable then Theme.Colors.positive else Theme.Colors.warning
	end
	btn:SetAttribute("Affordable", affordable)
end

----------------------------------------------------------------------
-- Window chrome
----------------------------------------------------------------------
function Components.windowTitle(parent: Frame, title: string, onClose: (() -> ())?): TextLabel
	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	bar.BackgroundTransparency = 1
	bar.Parent = parent

	local t = Components.label(bar, "Title", title, UDim2.new(1, -52, 1, 0))
	t.Font = Theme.Font.bold
	t.TextSize = Theme.TextSize.md

	if onClose then
		local close =
			Components.button(bar, "Close", "X", UDim2.fromOffset(Theme.Target.minTouch, Theme.Target.minTouch))
		close.Position = UDim2.new(1, -Theme.Target.minTouch, 0, 0)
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
	scroll.CanvasSize = UDim2.new()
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
