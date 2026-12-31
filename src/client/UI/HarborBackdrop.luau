--!strict
-- Layered harbor illustration for the city picker. All geometry is relative to the viewport.
local Theme = require(game:GetService("ReplicatedStorage").Shared.Theme)

local HarborBackdrop = {}

local sky = Color3.fromRGB(23, 42, 83)
local twilight = Color3.fromRGB(108, 122, 184)
local peach = Color3.fromRGB(255, 159, 126)
local light = Color3.fromRGB(255, 229, 168)
local distant = Color3.fromRGB(129, 99, 139)
local mid = Color3.fromRGB(65, 73, 119)
local near = Color3.fromRGB(27, 45, 77)
local ink = Color3.fromRGB(12, 27, 52)

local function shape(parent: Instance, name: string, color: Color3, x: number, y: number, w: number, h: number): Frame
	local item = Instance.new("Frame")
	item.Name = name
	item.BorderSizePixel = 0
	item.BackgroundColor3 = color
	item.Position = UDim2.fromScale(x, y)
	item.Size = UDim2.fromScale(w, h)
	item.Parent = parent
	return item
end

local function gradient(frame: Frame, colors: ColorSequence)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	local shade = Instance.new("UIGradient")
	shade.Color = colors
	shade.Rotation = 90
	shade.Parent = frame
end

local function drawTower(parent: Frame, x: number, width: number, height: number, index: number)
	local tower = shape(parent, "Tower", near, x, 1 - height, width, height)
	shape(tower, "Facade", mid, 0, 0, 0.23, 1)
	if height > 0.58 then
		shape(tower, "Crown", near, 0.12, -0.07, 0.76, 0.07)
		shape(tower, "Aerial", near, 0.57, -0.22, 0.04, 0.16)
		shape(tower, "Beacon", light, 0.55, -0.22, 0.08, 0.02)
	end
	local floors = math.max(2, math.floor(height * 10))
	for floor = 1, floors - 1 do
		local lit = (floor + index) % 3 == 0
		local band = shape(tower, "Windows", if lit then light else twilight, 0.34, floor / floors, 0.52, 0.26 / floors)
		band.BackgroundTransparency = if lit then 0.12 else 0.52
	end
end

function HarborBackdrop.mount(gui: ScreenGui)
	local canvas = shape(gui, "Harbor", sky, 0, 0, 1, 1)
	canvas.Active = true
	gradient(
		canvas,
		ColorSequence.new({
			ColorSequenceKeypoint.new(0, sky),
			ColorSequenceKeypoint.new(0.33, twilight),
			ColorSequenceKeypoint.new(0.61, peach),
			ColorSequenceKeypoint.new(0.73, light),
			ColorSequenceKeypoint.new(1, mid),
		})
	)

	local sun = shape(canvas, "Sun", light, 0.36, 0.57, 0.2, 0.2)
	sun.AnchorPoint = Vector2.new(0.5, 0.5)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.Parent = sun
	Theme.applyCorner(sun, Theme.Radius.pill)
	for i, y in { 0.42, 0.47, 0.535, 0.59 } do
		local cloud = shape(canvas, "Cloud", light, 0.07 + (i * 0.13) % 0.36, y, 0.06 + 0.025 * i, 0.006)
		cloud.BackgroundTransparency = 0.56
		Theme.applyCorner(cloud, Theme.Radius.pill)
	end

	local horizon = shape(canvas, "Skyline", near, 0, 0.42, 1, 0.32)
	horizon.BackgroundTransparency = 1
	for i = 0, 28 do
		local h = 0.21 + ((i * 17) % 11) / 42
		shape(horizon, "Distant", distant, i / 29, 1 - h, 0.037, h)
	end
	for i = 0, 18 do
		local h = 0.12 + ((i * 7) % 13) / 33
		shape(horizon, "Midtown", mid, i / 19, 1 - h, 0.055, h)
	end
	for i, spec in
		{
			{ 0, 0.05, 0.54 },
			{ 0.047, 0.052, 0.33 },
			{ 0.102, 0.038, 0.66 },
			{ 0.15, 0.056, 0.93 },
			{ 0.205, 0.034, 0.51 },
			{ 0.244, 0.045, 0.69 },
			{ 0.294, 0.052, 0.29 },
			{ 0.35, 0.043, 0.18 },
			{ 0.407, 0.032, 0.38 },
			{ 0.44, 0.049, 0.56 },
			{ 0.496, 0.065, 0.77 },
			{ 0.91, 0.055, 0.62 },
			{ 0.959, 0.041, 0.38 },
		}
	do
		drawTower(horizon, spec[1], spec[2], spec[3], i)
	end
	shape(canvas, "Shore", ink, 0, 0.726, 1, 0.018)
	local water = shape(canvas, "Bay", ink, 0, 0.744, 1, 0.256)
	gradient(water, ColorSequence.new(mid, ink))
	for i = 1, 17 do
		local x = 0.36 + math.sin(i * 7) * 0.028
		local ripple = shape(water, "Sunlight", light, x, i / 20, 0.018 + (i % 5) * 0.013, 0.012)
		ripple.AnchorPoint = Vector2.new(0.5, 0)
		ripple.BackgroundTransparency = 0.32 + i / 30
	end
	local viaduct = shape(water, "Viaduct", ink, 0, 0.26, 1, 0.072)
	for i = 0, 12 do
		shape(viaduct, "Pier", ink, 0.018 + i / 13, 1, 0.009, 6)
	end
	local train = shape(viaduct, "Train", light, 0.09, -1.26, 0.144, 1.26)
	Theme.applyCorner(train, 4)
	for i = 0, 6 do
		shape(train, "Window", near, 0.045 + i * 0.136, 0.17, 0.095, 0.41)
	end
	shape(train, "Livery", peach, 0, 0.68, 1, 0.18)
end

return HarborBackdrop
