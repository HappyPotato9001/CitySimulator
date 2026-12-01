--!strict
--[[
	Phase 13 — staged mega-projects. Cost charged at start; completes into
	real attractions/civics after N sim ticks. Progress persists in saves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MegaProjectConfig = require(ReplicatedStorage.Shared.MegaProjectConfig)
local GridUtil = require(ReplicatedStorage.Shared.GridUtil)
local Types = require(ReplicatedStorage.Shared.Types)

local MapService = require(script.Parent.MapService)
local GridService = require(script.Parent.GridService)
local EconomyService = require(script.Parent.EconomyService)
local TourismService = require(script.Parent.TourismService)
local PublicServiceService = require(script.Parent.PublicServiceService)

local MegaProjectService = {}

export type MegaProject = {
	id: string,
	kind: string,
	originX: number,
	originZ: number,
	stage: number,
	stages: number,
	costPaid: number,
	complete: boolean,
	model: Model?,
}

local projects: { [string]: MegaProject } = {}
local nextId = 1
local remotes: any = nil

local function folder(): Folder
	local city = MapService.getCityFolder()
	local existing = city:FindFirstChild(MegaProjectConfig.FOLDER)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = MegaProjectConfig.FOLDER
	f.Parent = city
	return f
end

local function footprintCells(ox: number, oz: number, side: number): { Types.GridCoord }
	local cells = {}
	for dx = 0, side - 1 do
		for dz = 0, side - 1 do
			table.insert(cells, { x = ox + dx, z = oz + dz })
		end
	end
	return cells
end

local function cellsFree(cells: { Types.GridCoord }): (boolean, string?)
	for _, c in cells do
		if not GridUtil.inBounds(c.x, c.z) then
			return false, "Out of bounds"
		end
		if GridService.hasRoad(c.x, c.z) or GridService.hasBuilding(c.x, c.z) then
			return false, "Site occupied"
		end
		if GridService.hasZone(c.x, c.z) then
			return false, "Clear zoning first"
		end
	end
	return true, nil
end

local function hasRoadAccess(cells: { Types.GridCoord }): boolean
	for _, c in cells do
		if GridService.hasRoadAccess(c.x, c.z) then
			return true
		end
	end
	return false
end

local function createSiteVisual(proj: MegaProject): Model
	local def = MegaProjectConfig.PROJECTS[proj.kind]
	local model = Instance.new("Model")
	model.Name = "Mega_" .. proj.kind .. "_" .. proj.id
	local side = if def then def.footprint else 1
	local progress = if proj.stages > 0 then proj.stage / proj.stages else 1
	local height = 1.5 + progress * 6
	local color = if def then def.color else Color3.fromRGB(120, 120, 120)
	local cx = proj.originX + (side - 1) * 0.5
	local cz = proj.originZ + (side - 1) * 0.5
	local y = Config.MAP_HEIGHT + height / 2
	local pos = GridUtil.gridToWorld(cx, cz, y)

	local body = Instance.new("Part")
	body.Name = "Scaffold"
	body.Anchored = true
	body.CanCollide = false
	body.Material = Enum.Material.Wood
	body.Color = color
	body.Transparency = 0.25
	body.Size = Vector3.new(Config.GRID_SIZE * side * 0.92, height, Config.GRID_SIZE * side * 0.92)
	body.Position = pos
	body.Parent = model

	local bb = Instance.new("BillboardGui")
	bb.Name = "Progress"
	bb.Size = UDim2.fromOffset(120, 36)
	bb.StudsOffset = Vector3.new(0, height / 2 + 1.5, 0)
	bb.AlwaysOnTop = true
	bb.Parent = body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 0.35
	label.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	label.TextColor3 = Color3.fromRGB(230, 230, 230)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.Text = string.format("%s\n%d/%d", if def then def.displayName else proj.kind, proj.stage, proj.stages)
	label.Parent = bb

	model.PrimaryPart = body
	model:SetAttribute("MegaId", proj.id)
	model:SetAttribute("MegaKind", proj.kind)
	model:SetAttribute("Stage", proj.stage)
	model:SetAttribute("Stages", proj.stages)
	model:SetAttribute("GridX", proj.originX)
	model:SetAttribute("GridZ", proj.originZ)
	model.Parent = folder()
	return model
end

local function refreshVisual(proj: MegaProject)
	if proj.model then
		proj.model:Destroy()
		proj.model = nil
	end
	if not proj.complete then
		proj.model = createSiteVisual(proj)
	end
end

local function occupyCells(proj: MegaProject, occupy: boolean)
	local def = MegaProjectConfig.PROJECTS[proj.kind]
	local side = if def then def.footprint else 1
	local marker = "mega:" .. proj.id
	for _, c in footprintCells(proj.originX, proj.originZ, side) do
		if occupy then
			GridService.setBuilding(c.x, c.z, marker)
		else
			local occ = GridService.get(c.x, c.z)
			if occ.buildingId == marker then
				GridService.setBuilding(c.x, c.z, nil)
			end
		end
	end
end

local function completeProject(proj: MegaProject)
	local def = MegaProjectConfig.PROJECTS[proj.kind]
	if not def then
		return
	end
	occupyCells(proj, false)
	if proj.model then
		proj.model:Destroy()
		proj.model = nil
	end
	proj.complete = true
	proj.stage = proj.stages

	local ox, oz = proj.originX, proj.originZ
	if def.completeAs == "Attraction" and def.attractionKind then
		TourismService.spawnCompleted(def.attractionKind, ox, oz)
		-- Mark remaining footprint cells so they stay blocked for footprint > 1
		if def.footprint > 1 then
			for _, c in footprintCells(ox, oz, def.footprint) do
				if not (c.x == ox and c.z == oz) then
					if not GridService.hasBuilding(c.x, c.z) and not GridService.hasRoad(c.x, c.z) then
						GridService.setBuilding(c.x, c.z, "mega_pad:" .. proj.id)
					end
				end
			end
		end
	elseif def.completeAs == "Civic" and def.civicKind then
		PublicServiceService.spawnCompleted(def.civicKind, ox, oz)
		if def.footprint > 1 then
			for _, c in footprintCells(ox, oz, def.footprint) do
				if not (c.x == ox and c.z == oz) then
					if not GridService.hasBuilding(c.x, c.z) and not GridService.hasRoad(c.x, c.z) then
						GridService.setBuilding(c.x, c.z, "mega_pad:" .. proj.id)
					end
				end
			end
		end
	end

	if remotes and remotes.Notify then
		remotes.Notify:FireAllClients((def.displayName or proj.kind) .. " is now operational!", "success")
	end
end

function MegaProjectService.init(remoteMap: any?)
	remotes = remoteMap
	folder()
	projects = {}
	nextId = 1
	print("[MegaProjectService] Staged mega-projects ready")
end

function MegaProjectService.place(player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	local def = MegaProjectConfig.PROJECTS[kind]
	if not def then
		return { ok = false, message = "Unknown mega-project" }
	end

	local active = 0
	local total = 0
	for _, p in projects do
		total += 1
		if not p.complete then
			active += 1
		end
	end
	if total >= 24 then
		return { ok = false, message = "Mega-project limit reached" }
	end
	if active >= MegaProjectConfig.MAX_ACTIVE then
		return { ok = false, message = "Too many active mega-projects" }
	end

	local cells = footprintCells(x, z, def.footprint)
	local free, reason = cellsFree(cells)
	if not free then
		return { ok = false, message = reason or "Invalid site" }
	end
	if not hasRoadAccess(cells) then
		return { ok = false, message = "Needs road access" }
	end
	if not EconomyService.canAfford(def.cost) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end
	if not EconomyService.trySpend(def.cost, def.displayName) then
		return { ok = false, message = "Insufficient funds", cost = def.cost }
	end

	local id = "mega" .. tostring(nextId)
	nextId += 1
	local proj: MegaProject = {
		id = id,
		kind = kind,
		originX = x,
		originZ = z,
		stage = 0,
		stages = def.stages,
		costPaid = def.cost,
		complete = false,
		model = nil,
	}
	occupyCells(proj, true)
	proj.model = createSiteVisual(proj)
	projects[id] = proj

	return {
		ok = true,
		message = string.format("%s started (0/%d stages)", def.displayName, def.stages),
		cost = def.cost,
		money = EconomyService.getMoney(),
	}
end

function MegaProjectService.simulationTick()
	for id, proj in projects do
		if not proj.complete then
			proj.stage += 1
			if proj.stage >= proj.stages then
				completeProject(proj)
				-- Keep completed record for save until site is fully replaced
				projects[id] = nil
			else
				refreshVisual(proj)
			end
		end
	end
end

function MegaProjectService.removeAt(x: number, z: number, doRefund: boolean): Types.ActionResult?
	for id, proj in projects do
		local def = MegaProjectConfig.PROJECTS[proj.kind]
		local side = if def then def.footprint else 1
		for _, c in footprintCells(proj.originX, proj.originZ, side) do
			if c.x == x and c.z == z and not proj.complete then
				occupyCells(proj, false)
				if proj.model then
					proj.model:Destroy()
				end
				projects[id] = nil
				if doRefund and proj.costPaid > 0 then
					local refund = math.floor(proj.costPaid * 0.4 * (1 - proj.stage / math.max(proj.stages, 1)))
					if refund > 0 then
						EconomyService.refund(refund, "Mega-project cancel")
					end
				end
				return { ok = true, message = "Mega-project cancelled", money = EconomyService.getMoney() }
			end
		end
	end
	return nil
end

function MegaProjectService.exportState(): {
	{
		id: string,
		kind: string,
		originX: number,
		originZ: number,
		stage: number,
		stages: number,
		costPaid: number,
	}
}
	local list = {}
	for _, p in projects do
		if not p.complete then
			table.insert(list, {
				id = p.id,
				kind = p.kind,
				originX = p.originX,
				originZ = p.originZ,
				stage = p.stage,
				stages = p.stages,
				costPaid = p.costPaid,
			})
		end
	end
	return list
end

function MegaProjectService.restoreState(list: { any }?, nextCounter: number?)
	MegaProjectService.clearAll()
	if typeof(nextCounter) == "number" then
		nextId = math.max(1, math.floor(nextCounter))
	end
	if typeof(list) ~= "table" then
		return
	end
	for _, raw in list do
		if typeof(raw) == "table" and MegaProjectConfig.PROJECTS[raw.kind] then
			local def = MegaProjectConfig.PROJECTS[raw.kind]
			local ox = math.floor(raw.originX or raw.x or 0)
			local oz = math.floor(raw.originZ or raw.z or 0)
			local cells = footprintCells(ox, oz, def.footprint)
			local free = true
			for _, c in cells do
				if not GridUtil.inBounds(c.x, c.z) or GridService.hasRoad(c.x, c.z) then
					free = false
					break
				end
			end
			if free then
				local id = if typeof(raw.id) == "string" then raw.id else ("mega" .. tostring(nextId))
				nextId += 1
				local stage = math.clamp(math.floor(raw.stage or 0), 0, def.stages)
				local proj: MegaProject = {
					id = id,
					kind = raw.kind,
					originX = ox,
					originZ = oz,
					stage = stage,
					stages = def.stages,
					costPaid = if typeof(raw.costPaid) == "number" then raw.costPaid else def.cost,
					complete = false,
					model = nil,
				}
				if stage >= def.stages then
					completeProject(proj)
				else
					occupyCells(proj, true)
					proj.model = createSiteVisual(proj)
					projects[id] = proj
				end
			end
		end
	end
end

function MegaProjectService.clearAll()
	for _, p in projects do
		occupyCells(p, false)
		if p.model then
			p.model:Destroy()
		end
	end
	projects = {}
end

function MegaProjectService.getNextId(): number
	return nextId
end

function MegaProjectService.getActiveCount(): number
	local n = 0
	for _ in projects do
		n += 1
	end
	return n
end

function MegaProjectService.getStatusList(): { { id: string, kind: string, stage: number, stages: number, name: string } }
	local list = {}
	for _, p in projects do
		local def = MegaProjectConfig.PROJECTS[p.kind]
		table.insert(list, {
			id = p.id,
			kind = p.kind,
			stage = p.stage,
			stages = p.stages,
			name = if def then def.displayName else p.kind,
		})
	end
	return list
end

return MegaProjectService
