--!strict
local Input = game:GetService("UserInputService")
local Bindings = {}
type Definition = { id: string, title: string, scope: string, key: string, alternate: string?, control: boolean? }

Bindings.definitions = {
	{ id = "forward", title = "Camera forward", scope = "Manager", key = "W", alternate = "Up" },
	{ id = "back", title = "Camera backward", scope = "Manager", key = "S", alternate = "Down" },
	{ id = "left", title = "Camera left", scope = "Manager", key = "A", alternate = "Left" },
	{ id = "right", title = "Camera right", scope = "Manager", key = "D", alternate = "Right" },
	{ id = "road", title = "Road tool", scope = "Manager", key = "One" },
	{ id = "homes", title = "Residential zoning", scope = "Manager", key = "Two" },
	{ id = "shops", title = "Commercial zoning", scope = "Manager", key = "Three" },
	{ id = "industry", title = "Industrial zoning", scope = "Manager", key = "Four" },
	{ id = "demolish", title = "Demolish tool", scope = "Manager", key = "Five" },
	{ id = "select", title = "Select tool", scope = "Manager", key = "Six" },
	{ id = "budget", title = "Budget", scope = "Manager", key = "B" },
	{ id = "economy", title = "Economy", scope = "Manager", key = "E" },
	{ id = "buildings", title = "Buildings", scope = "Manager", key = "Y", alternate = "G" },
	{ id = "events", title = "Alerts and goals", scope = "Manager", key = "J" },
	{ id = "stats", title = "City stats", scope = "Manager", key = "N" },
	{ id = "help", title = "Help", scope = "Manager", key = "H" },
	{ id = "infra", title = "Infrastructure", scope = "Manager", key = "I" },
	{ id = "views", title = "Map views", scope = "Manager", key = "V" },
	{ id = "photoMode", title = "Photo mode", scope = "Manager", key = "P" },
	{ id = "services", title = "Services", scope = "Manager", key = "" },
	{ id = "districts", title = "Districts", scope = "Manager", key = "" },
	{ id = "power", title = "Electricity", scope = "Manager", key = "U" },
	{ id = "transit", title = "Transit", scope = "Manager", key = "T" },
	{ id = "cancel", title = "Cancel build / close panel", scope = "Manager", key = "Escape" },
	{ id = "undo", title = "Undo construction", scope = "Manager", key = "Z", control = true },
	{ id = "redo", title = "Redo construction", scope = "Manager", key = "Y", control = true },
	{ id = "waypoint", title = "Hold to add road waypoints", scope = "Manager", key = "LeftShift" },
	{ id = "commit", title = "Build road waypoints", scope = "Manager", key = "Return", alternate = "KeypadEnter" },
	{ id = "rotateLeft", title = "Previous road / rotate left", scope = "Manager", key = "LeftBracket" },
	{ id = "rotateRight", title = "Next road / rotate right", scope = "Manager", key = "RightBracket" },
	{ id = "brushUp", title = "Increase terrain brush", scope = "Manager", key = "Equals", alternate = "Plus" },
	{ id = "brushDown", title = "Decrease terrain brush", scope = "Manager", key = "Minus" },
	{ id = "mode", title = "Switch Manager / Citizen", scope = "All", key = "M" },
	{ id = "interact", title = "Interact / enter / exit", scope = "Travel", key = "F" },
	{ id = "lift", title = "Use tower lift", scope = "Travel", key = "L" },
	{ id = "garage", title = "Garage", scope = "Travel", key = "G" },
	{ id = "citizen", title = "Inspect citizen", scope = "Travel", key = "C" },
	{ id = "perspective", title = "Switch camera perspective", scope = "Travel", key = "V" },
	{ id = "throttle", title = "Aircraft throttle", scope = "Fly", key = "W" },
	{ id = "slow", title = "Aircraft reverse input", scope = "Fly", key = "S" },
	{ id = "yawLeft", title = "Aircraft yaw left", scope = "Fly", key = "A" },
	{ id = "yawRight", title = "Aircraft yaw right", scope = "Fly", key = "D" },
	{ id = "rollLeft", title = "Aircraft roll left", scope = "Fly", key = "Q" },
	{ id = "rollRight", title = "Aircraft roll right", scope = "Fly", key = "E" },
	{ id = "ascend", title = "Aircraft ascend", scope = "Fly", key = "Space" },
	{ id = "descend", title = "Aircraft descend", scope = "Fly", key = "LeftShift" },
	{ id = "pitchUp", title = "Aircraft pitch up", scope = "Fly", key = "I" },
	{ id = "pitchDown", title = "Aircraft pitch down", scope = "Fly", key = "K" },
} :: { Definition }

local byId: { [string]: Definition } = {}
for _, def in Bindings.definitions do
	byId[def.id] = def
end
type Choice = { key: string, control: boolean }
local custom: { [string]: Choice } = {}
local capturing = false
local changed = Instance.new("BindableEvent")
Bindings.changed = changed.Event

function Bindings.setCapturing(value: boolean)
	capturing = value
end

function Bindings.isCapturing(): boolean
	return capturing
end

local function choice(id: string): (string, boolean, string?)
	local value = custom[id]
	local def = byId[id]
	if value then
		return value.key, value.control, nil
	end
	return def.key, def.control == true, def.alternate
end

function Bindings.key(id: string): Enum.KeyCode
	local key = choice(id)
	return if key == "" then Enum.KeyCode.None else Enum.KeyCode[key]
end

function Bindings.controlDown(): boolean
	return Input:IsKeyDown(Enum.KeyCode.LeftControl) or Input:IsKeyDown(Enum.KeyCode.RightControl)
end

function Bindings.matches(id: string, key: Enum.KeyCode): boolean
	local name, control, alternate = choice(id)
	return not capturing and (name == key.Name or alternate == key.Name) and control == Bindings.controlDown()
end

function Bindings.held(id: string, keys: { [Enum.KeyCode]: boolean }?): boolean
	local name, control, alternate = choice(id)
	if capturing or name == "" or control ~= Bindings.controlDown() then
		return false
	end
	if keys then
		return keys[Enum.KeyCode[name]] == true or (alternate ~= nil and keys[Enum.KeyCode[alternate]] == true)
	end
	return Input:IsKeyDown(Enum.KeyCode[name]) or (alternate ~= nil and Input:IsKeyDown(Enum.KeyCode[alternate]))
end

local function display(name: string): string
	local aliases = {
		One = "1",
		Two = "2",
		Three = "3",
		Four = "4",
		Five = "5",
		Six = "6",
		LeftBracket = "[",
		RightBracket = "]",
		Equals = "=",
		Minus = "-",
		Return = "Enter",
	}
	return aliases[name] or name
end

function Bindings.label(id: string): string
	local key, control, alternate = choice(id)
	if key == "" then
		return "Unbound"
	end
	return (if control then "Ctrl+" else "") .. display(key) .. (if alternate then " / " .. display(alternate) else "")
end

function Bindings.set(id: string, key: Enum.KeyCode?, control: boolean): (boolean, string?)
	local def = byId[id]
	if key and key ~= Enum.KeyCode.None then
		if (id == "interact" or id == "lift") and control then
			return false, "Choose a single key for interaction prompts."
		end
		local movementKey = key == Enum.KeyCode.W
			or key == Enum.KeyCode.A
			or key == Enum.KeyCode.S
			or key == Enum.KeyCode.D
		if movementKey and not control and (def.scope == "All" or def.scope == "Travel") then
			return false, "Roblox uses WASD to move on foot and in cars."
		end
		for _, other in Bindings.definitions do
			local overlaps = def.scope == other.scope
				or def.scope == "All"
				or other.scope == "All"
				or (def.scope == "Travel" and other.scope == "Fly")
				or (def.scope == "Fly" and other.scope == "Travel")
			local current, ctrl, alternate = choice(other.id)
			if overlaps and other.id ~= id and ctrl == control and (current == key.Name or alternate == key.Name) then
				return false, "Already used by " .. other.title
			end
		end
	end
	custom[id] = { key = if key and key ~= Enum.KeyCode.None then key.Name else "", control = control }
	changed:Fire()
	return true, nil
end

function Bindings.reset()
	table.clear(custom)
	changed:Fire()
end

return Bindings
