--!strict
--[[
	Phase 13 — staged mega-projects. Cost charged at start; completes into
	real attractions/civics after N sim ticks. Progress persists in saves.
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
	local span = Config.GRID_SIZE * side * 0.92
	local pos = GridUtil.gridToWorld(cx, cz, y)
	local groundPos = GridUtil.gridToWorld(cx, cz, Config.MAP_HEIGHT)

	local function sitePart(
		name: string,
		pSize: Vector3,
		cf: CFrame,
		pCol: Color3,
		mat: Enum.Material,
		trans: number?
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.Material = mat
		p.Color = pCol
		p.Transparency = trans or 0
		p.Size = pSize
		p.CFrame = cf
		p.Parent = model
		return p
	end

	local body = sitePart("Scaffold", Vector3.new(span, height, span), CFrame.new(pos), color, Enum.Material.Wood, 0.25)
	sitePart(
		"SiteSlab",
		Vector3.new(span * 1.04, 0.35, span * 1.04),
		CFrame.new(groundPos + Vector3.new(0, 0.175, 0)),
		Color3.fromRGB(128, 132, 138),
		Enum.Material.Concrete
	)
	local safetyYellow = Color3.fromRGB(235, 188, 48)
	local darkSteel = Color3.fromRGB(68, 76, 86)
	for _, bSide in { -1, 1 } do
		sitePart(
			"SiteBarrier",
			Vector3.new(span, 0.85, 0.28),
			CFrame.new(groundPos + Vector3.new(0, 0.65, bSide * (span * 0.52))),
			safetyYellow,
			Enum.Material.Metal
		)
		sitePart(
			"SiteBarrier",
			Vector3.new(0.28, 0.85, span),
			CFrame.new(groundPos + Vector3.new(bSide * (span * 0.52), 0.65, 0)),
			safetyYellow,
			Enum.Material.Metal
		)
	end
	local towerH = math.max(height + 2.5, 4.5)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			sitePart(
				"ScaffoldTower",
				Vector3.new(0.45, towerH, 0.45),
				CFrame.new(groundPos + Vector3.new(sx * (span * 0.46), towerH * 0.5, sz * (span * 0.46))),
				darkSteel,
				Enum.Material.Metal
			)
		end
	end
	-- Tower crane rising above the active construction site
	local craneH = towerH + 7.5
	local cranePos = groundPos + Vector3.new(-span * 0.28, craneH * 0.5, -span * 0.28)
	sitePart("TowerCraneMast", Vector3.new(0.85, craneH, 0.85), CFrame.new(cranePos), safetyYellow, Enum.Material.Metal)
	local jibY = groundPos.Y + craneH
	sitePart(
		"TowerCraneJib",
		Vector3.new(span * 0.92, 0.65, 0.72),
		CFrame.new(groundPos.X + span * 0.04, jibY, groundPos.Z - span * 0.28),
		safetyYellow,
		Enum.Material.Metal
	)
	sitePart(
		"CraneCounterweight",
		Vector3.new(2.2, 1.4, 1.2),
		CFrame.new(groundPos.X - span * 0.36, jibY - 0.1, groundPos.Z - span * 0.28),
		Color3.fromRGB(108, 112, 118),
		Enum.Material.Concrete
	)
	sitePart(
		"CraneCable",
		Vector3.new(0.12, 4.2, 0.12),
		CFrame.new(groundPos.X + span * 0.24, jibY - 2.3, groundPos.Z - span * 0.28),
		darkSteel,
		Enum.Material.Metal
	)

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
	debugLog("[MegaProjectService] Staged mega-projects ready")
end

function MegaProjectService.place(_player: Player, kind: string, x: number, z: number): Types.ActionResult
	x, z = math.floor(x), math.floor(z)
	local def = MegaProjectConfig.PROJECTS[kind]
	if not def then
		return { ok = false, message = "Unknown mega-project" }
	end
	if def.civicKind then
		local lock = require(script.Parent.EconomicPolicyService).checkConstruction(def.civicKind)
		if lock then
			return { ok = false, message = lock }
		end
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
