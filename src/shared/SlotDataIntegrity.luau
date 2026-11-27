--!strict
-- Canonical encoding and checksum for deterministic slot-copy comparisons.

local SlotDataIntegrity = {}

local function quoteString(value: string): string
	local output = { '"' }
	for index = 1, #value do
		local byte = string.byte(value, index)
		if byte == 34 then
			table.insert(output, '\\"')
		elseif byte == 92 then
			table.insert(output, "\\\\")
		elseif byte == 8 then
			table.insert(output, "\\b")
		elseif byte == 9 then
			table.insert(output, "\\t")
		elseif byte == 10 then
			table.insert(output, "\\n")
		elseif byte == 12 then
			table.insert(output, "\\f")
		elseif byte == 13 then
			table.insert(output, "\\r")
		elseif byte < 32 then
			table.insert(output, string.format("\\u%04x", byte))
		else
			table.insert(output, string.char(byte))
		end
	end
	table.insert(output, '"')
	return table.concat(output)
end

local function encode(value: any, stack: { [any]: boolean }): string
	local valueType = typeof(value)
	if valueType == "nil" then
		return "null"
	elseif valueType == "boolean" then
		return if value then "true" else "false"
	elseif valueType == "number" then
		assert(value == value and math.abs(value) ~= math.huge, "Non-finite values cannot be checksummed")
		return string.format("%.17g", value)
	elseif valueType == "string" then
		return quoteString(value)
	elseif valueType ~= "table" then
		error("Unsupported value in slot save: " .. valueType)
	end

	assert(not stack[value], "Cyclic tables cannot be checksummed")
	stack[value] = true
	local count = #value
	local isArray = true
	for key in value do
		if typeof(key) ~= "number" or key % 1 ~= 0 or key < 1 or key > count then
			isArray = false
			break
		end
	end

	local result: string
	if isArray then
		local items = table.create(count)
		for index = 1, count do
			items[index] = encode(value[index], stack)
		end
		result = "[" .. table.concat(items, ",") .. "]"
	else
		local keys = {}
		for key in value do
			assert(typeof(key) == "string", "Slot save object keys must be strings")
			table.insert(keys, key)
		end
		table.sort(keys)
		local items = table.create(#keys)
		for index, key in keys do
			items[index] = quoteString(key) .. ":" .. encode(value[key], stack)
		end
		result = "{" .. table.concat(items, ",") .. "}"
	end
	stack[value] = nil
	return result
end

function SlotDataIntegrity.encode(value: any): string
	return encode(value, {})
end

function SlotDataIntegrity.checksum(encoded: string): string
	local a = 1
	local b = 0
	for index = 1, #encoded do
		a = (a + string.byte(encoded, index)) % 65521
		b = (b + a) % 65521
	end
	return string.format("%04x%04x", b, a)
end

function SlotDataIntegrity.fingerprint(value: any): { byteSize: number, checksum: string }
	local encoded = SlotDataIntegrity.encode(value)
	return { byteSize = #encoded, checksum = SlotDataIntegrity.checksum(encoded) }
end

function SlotDataIntegrity.matches(value: any, fingerprint: { byteSize: number, checksum: string }): boolean
	local ok, result = pcall(function()
		local current = SlotDataIntegrity.fingerprint(value)
		return current.byteSize == fingerprint.byteSize and current.checksum == fingerprint.checksum
	end)
	return ok and result == true
end

return SlotDataIntegrity
