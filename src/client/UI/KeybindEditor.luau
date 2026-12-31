--!strict
local Input = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(ReplicatedStorage.Shared.Theme)
local Components = require(script.Parent.Components)
local Keybinds = require(script.Parent.Parent.Controllers.Keybinds)

local KeybindEditor = {}

function KeybindEditor.mount(parent: Frame): (boolean) -> ()
	local panel = Instance.new("Frame")
	panel.Name = "KeybindEditor"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Theme.Colors.surfaceRaised
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.ZIndex = 8
	panel.Visible = false
	panel.Parent = parent
	Theme.applyCorner(panel, Theme.Radius.md)
	local heading = Components.label(panel, "Title", "Keyboard shortcuts", UDim2.new(1, -74, 0, 44))
	heading.Font = Theme.Font.bold
	local close = Components.button(panel, "Back", "Back", UDim2.fromOffset(68, 44))
	close.Position = UDim2.new(1, -68, 0, 0)
	local status = Components.label(panel, "Instructions", "", UDim2.new(1, 0, 0, 42), UDim2.fromOffset(0, 48))
	status.TextSize = Theme.TextSize.caption
	status.TextWrapped = true
	local rows = Components.scrollArea(panel, "Actions", UDim2.new(1, 0, 1, -148))
	rows.Position = UDim2.fromOffset(0, 92)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, Theme.Space.xs)
	layout.Parent = rows
	local reset = Components.button(panel, "Reset", "Reset defaults", UDim2.new(0.5, -4, 0, 44))
	reset.Position = UDim2.new(0, 0, 1, -44)
	local unbind = Components.button(panel, "Unbind", "Unbind selected", UDim2.new(0.5, -4, 0, 44))
	unbind.Position = UDim2.new(0.5, 4, 1, -44)
	local selected: string? = nil
	local buttons: { [string]: TextButton } = {}
	local idle = "Choose an action to change its key. Changes apply for this session."
	local function refresh(message: string?)
		status.Text = message or idle
		for id, btn in buttons do
			btn.Text = if selected == id then "Press a key…" else Keybinds.label(id)
		end
		Components.setEnabled(unbind, selected ~= nil)
	end

	local function setOpen(visible: boolean)
		selected = nil
		Keybinds.setCapturing(false)
		panel.Visible = visible
		refresh(nil)
	end
	for index, def in Keybinds.definitions do
		local row = Instance.new("Frame")
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -8, 0, 52)
		row.BackgroundColor3 = Theme.Colors.surfaceInset
		row.BorderSizePixel = 0
		row.Parent = rows
		Theme.applyCorner(row, Theme.Radius.sm)
		local title = Components.label(row, "Action", def.title, UDim2.new(1, -126, 0, 26), UDim2.fromOffset(8, 0))
		title.TextSize = Theme.TextSize.sm
		title.TextTruncate = Enum.TextTruncate.AtEnd
		local scope = Components.label(row, "Mode", def.scope, UDim2.new(1, -126, 0, 20), UDim2.fromOffset(8, 26))
		scope.TextColor3 = Theme.Colors.textSecondary
		scope.TextSize = Theme.TextSize.caption
		local rebind = Components.button(row, def.id, Keybinds.label(def.id), UDim2.fromOffset(112, 44))
		rebind.Position = UDim2.new(1, -116, 0, 4)
		rebind.TextSize = Theme.TextSize.caption
		buttons[def.id] = rebind
		rebind.Activated:Connect(function()
			selected = def.id
			Keybinds.setCapturing(true)
			refresh("Press a new key for " .. def.title .. ". Hold Ctrl to bind a combination.")
		end)
	end
	local native = Components.label(
		rows,
		"RobloxControls",
		"Roblox controls · WASD moves your avatar or vehicle. Space jumps on foot or climbs in aircraft. F enters or exits vehicles.",
		UDim2.new(1, -12, 0, 54)
	)
	native.LayoutOrder = #Keybinds.definitions + 1
	native.TextWrapped = true
	native.TextSize = Theme.TextSize.caption

	close.Activated:Connect(function()
		setOpen(false)
	end)
	reset.Activated:Connect(function()
		Keybinds.reset()
		setOpen(true)
		refresh("Default shortcuts restored.")
	end)
	unbind.Activated:Connect(function()
		local id = selected
		if id then
			Keybinds.set(id, nil, false)
			setOpen(true)
			refresh("Shortcut removed.")
		end
	end)
	local connection = Input.InputBegan:Connect(function(input)
		local id = selected
		if not panel.Visible or not id or input.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.None or key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.RightControl then
			return
		end
		if key == Enum.KeyCode.Escape then
			setOpen(true)
			refresh("Rebind cancelled.")
			return
		end
		local ok, reason = Keybinds.set(id, key, Keybinds.controlDown())
		if not ok then
			refresh(reason)
			return
		end
		selected = nil
		-- Keep the capture active for the rest of this input dispatch.
		task.defer(function()
			if not selected then
				Keybinds.setCapturing(false)
			end
		end)
		refresh("Shortcut updated.")
	end)
	parent:GetPropertyChangedSignal("Visible"):Connect(function()
		if not parent.Visible then
			setOpen(false)
		end
	end)
	panel.Destroying:Connect(function()
		connection:Disconnect()
		Keybinds.setCapturing(false)
	end)
	refresh(nil)
	return setOpen
end

return KeybindEditor
