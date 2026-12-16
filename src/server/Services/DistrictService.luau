--!strict
--[[
	Phase 7 — named districts with policies affecting tax / waste / energy / transit.
]]

local okLog, Log = pcall(function()
	return require(game:GetService("ReplicatedStorage").Shared.Log)
end)
local function debugLog(...: any)
	if okLog and Log and Log.debug then
		Log.debug(...)
	end
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)

local DistrictService = {}

local districts: { [string]: Types.DistrictData } = {}
local cellToDistrict: { [Types.CellKey]: string } = {}
local nextId = 1
local activePaintId: string? = nil -- current district being painted (session)
local activePaintByUser: { [number]: string } = {}

local function defaultPolicies(): Types.DistrictPolicies
	return {
		ResTaxAdj = 0,
		ComTaxAdj = 0,
		IndTaxAdj = 0,
		EnergyConservation = false,
		RecyclingPriority = false,
		TransitPriority = false,
		ArchTheme = "Traditional",
	}
end

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(ServiceConfig.FOLDER_DISTRICTS)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = ServiceConfig.FOLDER_DISTRICTS
	f.Parent = city
	return f
end

local function rebuildBoundaries()
	local f = folder()
	f:ClearAllChildren()
	for _, d in districts do
		local color = ServiceConfig.DISTRICT_COLORS[((d.colorIndex - 1) % #ServiceConfig.DISTRICT_COLORS) + 1]
		for _, cell in d.cells do
			local plate = Instance.new("Part")
			plate.Name = d.id
			plate.Anchored = true
			plate.CanCollide = false
			plate.CanQuery = false
			plate.CastShadow = false
			plate.Material = Enum.Material.SmoothPlastic
			plate.Color = color
			plate.Transparency = 0.55
			plate.Size = Vector3.new(Config.GRID_SIZE * 0.95, 0.12, Config.GRID_SIZE * 0.95)
			plate.Position = GridUtil.gridToWorld(cell.x, cell.z, Config.MAP_HEIGHT + 0.35)
			plate:SetAttribute("DistrictId", d.id)
			plate:SetAttribute("GridX", cell.x)
			plate:SetAttribute("GridZ", cell.z)
			plate.Parent = f
			local edge = Instance.new("SelectionBox")
			edge.Name = "DistrictEdge"
			edge.Adornee = plate
			edge.Color3 = color
			edge.LineThickness = 0.04
			edge.SurfaceTransparency = 1
			edge.Parent = plate
		end
	end
end

local initialized = false
function DistrictService.init()
	if initialized then
		return
	end
	initialized = true
	folder()
	debugLog("[DistrictService] Ready")
end

function DistrictService.getDistricts(): { Types.DistrictData }
	local list = {}
	for _, d in districts do
		table.insert(list, d)
	end
	return list
end

function DistrictService.getDistrictAt(x: number, z: number): Types.DistrictData?
	local id = cellToDistrict[GridUtil.cellKey(x, z)]
	return if id then districts[id] else nil
end

function DistrictService.getDistrictIdAtKey(key: Types.CellKey): string?
	return cellToDistrict[key]
end

function DistrictService.getDistrict(id: string): Types.DistrictData?
	return districts[id]
end

function DistrictService.getActivePaintId(userId: number?): string?
	return if userId then activePaintByUser[userId] else activePaintId
end

function DistrictService.createDistrict(name: string?, userId: number?): Types.ActionResult
	local n = 0
	for _ in districts do
		n += 1
	end
	if n >= ServiceConfig.MAX_DISTRICTS then
		return { ok = false, message = "District limit reached" }
	end
	local id = string.format("dist%d", nextId)
	nextId += 1
	local data: Types.DistrictData = {
		id = id,
		name = if name and name ~= "" then name else ("District " .. tostring(n + 1)),
		colorIndex = n + 1,
		cells = {},
		policies = defaultPolicies(),
	}
	districts[id] = data
	DistrictService.setActiveDistrict(id, userId)
	return { ok = true, message = "Created " .. data.name }
end

function DistrictService.setActiveDistrict(id: string?, userId: number?): Types.ActionResult
	if id == nil or id == "" then
		if userId then
			activePaintByUser[userId] = nil
		else
			activePaintId = nil
		end
		return { ok = true, message = "Paint cleared" }
	end
	if not districts[id] then
		return { ok = false, message = "Unknown district" }
	end
	if userId then
		activePaintByUser[userId] = id
	else
		activePaintId = id
	end
	return { ok = true, message = "Painting " .. districts[id].name }
end

function DistrictService.renameDistrict(id: string, name: string): Types.ActionResult
	local d = districts[id]
	if not d then
		return { ok = false, message = "Unknown district" }
	end
	local nameLength = if typeof(name) == "string" then utf8.len(name) else nil
	if typeof(name) ~= "string" or not nameLength or nameLength < 1 or nameLength > 32 then
		return { ok = false, message = "Invalid name" }
	end
	d.name = name
	return { ok = true, message = "Renamed" }
end

function DistrictService.setPolicies(id: string, policies: any): Types.ActionResult
	local d = districts[id]
	if not d then
		return { ok = false, message = "Unknown district" }
	end
	if typeof(policies) ~= "table" then
		return { ok = false, message = "Invalid policies" }
	end
	if policies.ClearCurbParking ~= nil or policies.DaytimeDeliveries ~= nil then
		if not ReleaseConfig.ENABLE_LOCAL_ECONOMY then
			return { ok = false, message = "Local district policies are disabled" }
		end
		if
			(policies.ClearCurbParking ~= nil and typeof(policies.ClearCurbParking) ~= "boolean")
			or (policies.DaytimeDeliveries ~= nil and typeof(policies.DaytimeDeliveries) ~= "boolean")
		then
			return { ok = false, message = "Invalid local district policy" }
		end
		if policies.ClearCurbParking ~= nil then
			d.policies.ClearCurbParking = if policies.ClearCurbParking then true else nil
		end
		if policies.DaytimeDeliveries ~= nil then
			d.policies.DaytimeDeliveries = if policies.DaytimeDeliveries then true else nil
		end
	end
	d.policies.ResTaxAdj = math.clamp(
		if typeof(policies.ResTaxAdj) == "number" then math.floor(policies.ResTaxAdj) else d.policies.ResTaxAdj,
		ServiceConfig.TAX_POLICY_MIN,
		ServiceConfig.TAX_POLICY_MAX
	)
	d.policies.ComTaxAdj = math.clamp(
		if typeof(policies.ComTaxAdj) == "number" then math.floor(policies.ComTaxAdj) else d.policies.ComTaxAdj,
		ServiceConfig.TAX_POLICY_MIN,
		ServiceConfig.TAX_POLICY_MAX
	)
	d.policies.IndTaxAdj = math.clamp(
		if typeof(policies.IndTaxAdj) == "number" then math.floor(policies.IndTaxAdj) else d.policies.IndTaxAdj,
		ServiceConfig.TAX_POLICY_MIN,
		ServiceConfig.TAX_POLICY_MAX
	)
	if typeof(policies.EnergyConservation) == "boolean" then
		d.policies.EnergyConservation = policies.EnergyConservation
	end
	if typeof(policies.RecyclingPriority) == "boolean" then
		d.policies.RecyclingPriority = policies.RecyclingPriority
	end
	if typeof(policies.TransitPriority) == "boolean" then
		d.policies.TransitPriority = policies.TransitPriority
	end
	if typeof(policies.ArchTheme) == "string" then
		local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
		if VisualConfig.ARCH_THEMES[policies.ArchTheme] then
			d.policies.ArchTheme = policies.ArchTheme
		end
	end
	return { ok = true, message = "Policies updated", policies = d.policies }
end

function DistrictService.getArchThemeAt(x: number, z: number): string
	local VisualConfig = require(ReplicatedStorage.Shared.VisualConfig)
	local id = cellToDistrict[GridUtil.cellKey(x, z)]
	if id and districts[id] and districts[id].policies.ArchTheme then
		local t = districts[id].policies.ArchTheme
		if t and VisualConfig.ARCH_THEMES[t] then
			return t
		end
	end
	return VisualConfig.DEFAULT_ARCH_THEME
end

--- Paint or erase cells for the active district (or erase any).
function DistrictService.paintCells(
	cells: { { x: number, z: number } },
	erase: boolean?,
	userId: number?
): Types.ActionResult
	if typeof(cells) ~= "table" or #cells == 0 then
		return { ok = false, message = "No cells" }
	end
	if #cells > ServiceConfig.DISTRICT_PAINT_MAX then
		return { ok = false, message = "Paint stroke too large" }
	end

	if erase then
		for _, c in cells do
			if typeof(c) ~= "table" or typeof(c.x) ~= "number" or typeof(c.z) ~= "number" then
				continue
			end
			local x, z = math.floor(c.x), math.floor(c.z)
			if not GridUtil.inBounds(x, z) then
				continue
			end
			local key = GridUtil.cellKey(x, z)
			local id = cellToDistrict[key]
			if id and districts[id] then
				local d = districts[id]
				for i = #d.cells, 1, -1 do
					if d.cells[i].x == x and d.cells[i].z == z then
						table.remove(d.cells, i)
					end
				end
				cellToDistrict[key] = nil
			end
		end
		rebuildBoundaries()
		return { ok = true, message = "Cells cleared" }
	end

	local id = DistrictService.getActivePaintId(userId)
	if not id or not districts[id] then
		return { ok = false, message = "Create or select a district first" }
	end
	local d = districts[id]
	local added = 0
	for _, c in cells do
		if typeof(c) ~= "table" or typeof(c.x) ~= "number" or typeof(c.z) ~= "number" then
			continue
		end
		local x, z = math.floor(c.x), math.floor(c.z)
		if not GridUtil.inBounds(x, z) then
			continue
		end
		if #d.cells >= ServiceConfig.MAX_DISTRICT_CELLS then
			break
		end
		local key = GridUtil.cellKey(x, z)
		-- Remove from previous district
		local prev = cellToDistrict[key]
		if prev and prev ~= id and districts[prev] then
			local pd = districts[prev]
			for i = #pd.cells, 1, -1 do
				if pd.cells[i].x == x and pd.cells[i].z == z then
					table.remove(pd.cells, i)
				end
			end
		end
		if cellToDistrict[key] ~= id then
			cellToDistrict[key] = id
			table.insert(d.cells, { x = x, z = z })
			added += 1
		end
	end
	rebuildBoundaries()
	return { ok = true, message = string.format("Painted %d cells", added), cellsPlaced = added }
end

function DistrictService.deleteDistrict(id: string): Types.ActionResult
	local d = districts[id]
	if not d then
		return { ok = false, message = "Unknown district" }
	end
	for _, cell in d.cells do
		cellToDistrict[GridUtil.cellKey(cell.x, cell.z)] = nil
	end
	districts[id] = nil
	if activePaintId == id then
		activePaintId = nil
	end
	for userId, target in activePaintByUser do
		if target == id then
			activePaintByUser[userId] = nil
		end
	end
	rebuildBoundaries()
	return { ok = true, message = "District deleted" }
end

--- Effective tax rate adjustment for a building cell (percentage points).
function DistrictService.getTaxAdj(x: number, z: number, zoneType: Types.ZoneType): number
	local d = DistrictService.getDistrictAt(x, z)
	if not d then
		return 0
	end
	if zoneType == "Residential" then
		return d.policies.ResTaxAdj
	elseif zoneType == "Commercial" then
		return d.policies.ComTaxAdj
	end
	return d.policies.IndTaxAdj
end

function DistrictService.getEnergyConservationShare(buildings: { [string]: Types.BuildingData }): number
	local total = 0
	local flagged = 0
	for _, b in buildings do
		total += 1
		local d = DistrictService.getDistrictAt(b.x, b.z)
		if d and d.policies.EnergyConservation then
			flagged += 1
		end
	end
	if total == 0 then
		return 0
	end
	return flagged / total
end

function DistrictService.getRecyclingPriorityBonus(): number
	local bonus = 0
	for _, d in districts do
		if d.policies.RecyclingPriority and #d.cells > 0 then
			bonus += 0.08
		end
	end
	return math.min(0.35, bonus)
end

function DistrictService.getTransitPriorityRoutesBonus(): number
	local n = 0
	for _, d in districts do
		if d.policies.TransitPriority then
			n += 1
		end
	end
	return n
end

function DistrictService.exportState(): { Types.DistrictData }
	return DistrictService.getDistricts()
end

function DistrictService.restoreDistricts(list: { Types.DistrictData }?)
	districts = {}
	cellToDistrict = {}
	nextId = 1
	activePaintId = nil
	table.clear(activePaintByUser)
	if not list then
		rebuildBoundaries()
		return
	end
	for _, raw in list do
		if typeof(raw) ~= "table" or typeof(raw.id) ~= "string" then
			continue
		end
		local cells = {}
		if typeof(raw.cells) == "table" then
			for _, c in raw.cells do
				if typeof(c) == "table" and typeof(c.x) == "number" and typeof(c.z) == "number" then
					local x, z = math.floor(c.x), math.floor(c.z)
					if GridUtil.inBounds(x, z) then
						table.insert(cells, { x = x, z = z })
						cellToDistrict[GridUtil.cellKey(x, z)] = raw.id
					end
				end
			end
		end
		local pol = defaultPolicies()
		if typeof(raw.policies) == "table" then
			pol.ResTaxAdj = math.clamp(
				tonumber(raw.policies.ResTaxAdj) or 0,
				ServiceConfig.TAX_POLICY_MIN,
				ServiceConfig.TAX_POLICY_MAX
			)
			pol.ComTaxAdj = math.clamp(
				tonumber(raw.policies.ComTaxAdj) or 0,
				ServiceConfig.TAX_POLICY_MIN,
				ServiceConfig.TAX_POLICY_MAX
			)
			pol.IndTaxAdj = math.clamp(
				tonumber(raw.policies.IndTaxAdj) or 0,
				ServiceConfig.TAX_POLICY_MIN,
				ServiceConfig.TAX_POLICY_MAX
			)
			pol.EnergyConservation = raw.policies.EnergyConservation == true
			pol.RecyclingPriority = raw.policies.RecyclingPriority == true
			pol.TransitPriority = raw.policies.TransitPriority == true
			pol.ClearCurbParking = if raw.policies.ClearCurbParking == true then true else nil
			pol.DaytimeDeliveries = if raw.policies.DaytimeDeliveries == true then true else nil
			if typeof(raw.policies.ArchTheme) == "string" then
				pol.ArchTheme = raw.policies.ArchTheme
			end
		end
		districts[raw.id] = {
			id = raw.id,
			name = if typeof(raw.name) == "string" then raw.name else raw.id,
			colorIndex = tonumber(raw.colorIndex) or 1,
			cells = cells,
			policies = pol,
		}
		local num = tonumber(string.match(raw.id, "%d+"))
		if num and num >= nextId then
			nextId = num + 1
		end
	end
	rebuildBoundaries()
end

function DistrictService.clearAll()
	districts = {}
	cellToDistrict = {}
	nextId = 1
	activePaintId = nil
	table.clear(activePaintByUser)
	rebuildBoundaries()
end

function DistrictService.setBoundariesVisible(visible: boolean)
	for _, p in folder():GetChildren() do
		if p:IsA("BasePart") then
			p.Transparency = if visible then 0.72 else 1
		end
	end
end

return DistrictService
