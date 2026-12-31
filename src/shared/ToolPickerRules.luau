--!strict
--[[
	Pure Eyedropper / Quick-Pick Tool resolver
	for inspected world tiles. Zero Roblox APIs so Lune tests validate directly.
]]

local ToolPickerRules = {}

export type PickedTool = {
	tool: string,
	roadType: string?,
	label: string,
}

local ROAD_BY_DISPLAY_NAME: { [string]: string } = {
	["Local Road"] = "Local",
	["Two-Lane Road"] = "Standard",
	["Wide Avenue"] = "Avenue",
	["Four-Lane Arterial"] = "Arterial",
	["Highway"] = "Highway",
	["One-Way Road"] = "OneWay",
	["Pedestrian Path"] = "Pedestrian",
	["Bus Priority Road"] = "BusLane",
	["Elevated Road"] = "Elevated",
}

local CONDUIT_TOOLS: { [string]: { tool: string, label: string } } = {
	Power = { tool = "PowerLine", label = "Power Line" },
	Water = { tool = "WaterPipe", label = "Water Pipe" },
	Sewage = { tool = "SewagePipe", label = "Sewage Pipe" },
}

local function nonEmptyString(v: any): string?
	if typeof(v) == "string" and v ~= "" then
		return v
	end
	return nil
end

function ToolPickerRules.resolveFromSelection(info: any): PickedTool?
	if typeof(info) ~= "table" then
		return nil
	end
	local kind = info.kind
	if kind == "road" then
		local stats = info.roadStats
		local statsType = if typeof(stats) == "table" then nonEmptyString(stats.roadType) else nil
		local display = nonEmptyString(info.displayName)
		local mappedType = if display then ROAD_BY_DISPLAY_NAME[display] else nil
		local resolvedType: string = statsType or mappedType or "Standard"
		local resolvedLabel: string = display or resolvedType
		return {
			tool = "Road",
			roadType = resolvedType,
			label = resolvedLabel,
		}
	elseif kind == "zone" or kind == "building" then
		local zt = info.zoneType
		local bldg = info.building
		local density = if typeof(bldg) == "table" then nonEmptyString(bldg.density) else nil
		local display = nonEmptyString(info.displayName)
		if zt == "Residential" then
			if density == "Apartments" or display == "Neighborhood Apartments" then
				return { tool = "ZoneApartments", roadType = nil, label = "Apartments" }
			end
			return { tool = "ZoneResidential", roadType = nil, label = "Residential" }
		elseif zt == "Commercial" then
			return { tool = "ZoneCommercial", roadType = nil, label = "Commercial" }
		elseif zt == "Industrial" then
			return { tool = "ZoneIndustrial", roadType = nil, label = "Industrial" }
		end
		return nil
	elseif kind == "utility_facility" or kind == "utility" then
		local fk = nonEmptyString(info.facilityKind)
		if fk then
			return {
				tool = fk,
				roadType = nil,
				label = nonEmptyString(info.displayName) or fk,
			}
		end
		return nil
	elseif kind == "utility_conduit" then
		local uk = nonEmptyString(info.utilityKind)
		local mapped = if uk then CONDUIT_TOOLS[uk] else nil
		if mapped then
			return {
				tool = mapped.tool,
				roadType = nil,
				label = mapped.label,
			}
		end
		return nil
	elseif kind == "civic" then
		local ck = nonEmptyString(info.civicKind)
		if ck then
			return {
				tool = ck,
				roadType = nil,
				label = nonEmptyString(info.displayName) or ck,
			}
		end
		return nil
	elseif kind == "bus_stop" then
		return {
			tool = "BusStop",
			roadType = nil,
			label = "Bus Stop",
		}
	elseif kind == "parking" then
		return {
			tool = "ParkingLot",
			roadType = nil,
			label = "Parking Lot",
		}
	end
	return nil
end

return table.freeze(ToolPickerRules)
