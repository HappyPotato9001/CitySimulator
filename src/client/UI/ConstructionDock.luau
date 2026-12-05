--!strict
--[[
	Phase 15 — bottom category dock + contextual construction panel.
	Wires to PlacementController; does not invent economy or placement rules.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local IconConfig = require(ReplicatedStorage.Shared.IconConfig)
local Types = require(ReplicatedStorage.Shared.Types)
local FormatUtil = require(ReplicatedStorage.Shared.FormatUtil)
local Config = require(ReplicatedStorage.Shared.Config)
local UtilityConfig = require(ReplicatedStorage.Shared.UtilityConfig)
local TrafficConfig = require(ReplicatedStorage.Shared.TrafficConfig)
local ServiceConfig = require(ReplicatedStorage.Shared.ServiceConfig)
local EconomyConfig = require(ReplicatedStorage.Shared.EconomyConfig)
local RoadCatalog = require(ReplicatedStorage.Shared.RoadCatalog)
local MegaProjectConfig = require(ReplicatedStorage.Shared.MegaProjectConfig)
local ReleaseConfig = require(ReplicatedStorage.Shared.ReleaseConfig)

local Components = require(script.Parent.Components)
local Notify = require(script.Parent.Notify)

local ConstructionDock = {}

export type CategoryId =
	"Select"
	| "Roads"
	| "Zoning"
	| "Buildings"
	| "Electricity"
	| "Water"
	| "Services"
	| "Transit"
	| "Landscaping"
	| "Districts"
	| "Demolish"
	| "Terrain"

export type ToolEntry = {
	tool: Types.ToolId,
	title: string,
	cost: number?,
	hint: string?,
	swatch: Color3?,
	glyph: string?,
	roadType: string?, -- when set, also calls setRoadType
}

export type DockApi = {
	root: Frame,
	context: Frame,
	setMoney: (money: number) -> (),
	setActiveCategory: (CategoryId?) -> (),
	getActiveCategory: () -> CategoryId?,
	syncToolSelection: (tool: Types.ToolId) -> (),
	openCategoryForTool: (tool: Types.ToolId) -> (),
	closeContext: () -> (),
	setVisible: (visible: boolean) -> (),
	onCategoryChanged: (cb: (CategoryId?) -> ()) -> (),
}

local CATEGORY_ORDER: { CategoryId } = {
	"Select",
	"Roads",
	"Zoning",
	"Buildings",
	"Electricity",
	"Water",
	"Services",
	"Transit",
	"Landscaping",
	"Districts",
	"Demolish",
	"Terrain",
}

local QUICK_CATEGORIES: { [CategoryId]: boolean } = {
	Select = true,
	Roads = true,
	Zoning = true,
	Buildings = true,
}

local function buildCatalog(): { [CategoryId]: { ToolEntry } }
	local roads: { ToolEntry } = {}
	for _, id in RoadCatalog.ORDER do
		local def = RoadCatalog.get(id)
		if def then
			table.insert(roads, {
				tool = "Road",
				title = def.displayName,
				cost = def.costPerCell,
				hint = "Drag to place · $/cell",
				swatch = def.color,
				glyph = "═",
				roadType = id,
			})
		end
	end
	table.insert(roads, {
		tool = "RoadUpgrade",
		title = "Upgrade Road",
		cost = nil,
		hint = "Click existing road",
		swatch = Theme.Colors.accent,
		glyph = "↑",
	})
	table.insert(roads, {
		tool = "TrafficLight",
		title = "Traffic Light",
		cost = RoadCatalog.TRAFFIC_LIGHT_COST,
		hint = "Place at intersection",
		swatch = Theme.Colors.toolTrafficLight,
		glyph = "●",
	})
	table.insert(roads, {
		tool = "StopSign",
		title = "Stop Sign",
		cost = RoadCatalog.STOP_SIGN_COST,
		hint = "Place at intersection",
		swatch = Theme.Colors.toolStopSign,
		glyph = "■",
	})

	local buildings: { ToolEntry } = {}
	for _, kind in EconomyConfig.ATTRACTION_ORDER do
		local def = EconomyConfig.ATTRACTIONS[kind]
		if def then
			table.insert(buildings, {
				tool = kind :: Types.ToolId,
				title = def.displayName,
				cost = def.cost,
				hint = "Attraction",
				swatch = def.color,
				glyph = "⌂",
			})
		end
	end
	table.insert(buildings, {
		tool = "RegionalGate",
		title = "Regional Gate",
		cost = EconomyConfig.CONNECTION_COST,
		hint = "Trade connection",
		swatch = Theme.Colors.toolRegionalGate,
		glyph = "⇄",
	})
	local megaMap = {
		{ tool = "MegaCentralPark", kind = "CentralPark" },
		{ tool = "MegaLandmark", kind = "Landmark" },
		{ tool = "MegaConvention", kind = "ConventionCenter" },
		{ tool = "MegaStadium", kind = "Stadium" },
		{ tool = "MegaUniversity", kind = "UniversityCampus" },
	}
	for _, entry in megaMap do
		local def = MegaProjectConfig.PROJECTS[entry.kind]
		if def then
			table.insert(buildings, {
				tool = entry.tool :: Types.ToolId,
				title = def.displayName,
				cost = def.cost,
				hint = "Mega-project",
				swatch = def.color,
				glyph = "★",
			})
		end
	end
	if ReleaseConfig.ENABLE_LARGE_BUILDINGS then
		table.insert(buildings, {
			tool = "OfficeTower2x2",
			title = "Office Tower (2×2)",
			cost = Config.ZONE_COST_PER_CELL * 4,
			hint = "Commercial zoning · road frontage · [ ] rotate",
			swatch = Theme.Colors.toolOfficeTower,
			glyph = "▥",
		})
	end

	local transit: { ToolEntry } = {
		{
			tool = "BusStop",
			title = "Bus Stop",
			cost = TrafficConfig.BUS_STOP_COST,
			hint = "Place on road edge",
			swatch = TrafficConfig.BUS_STOP_COLOR,
			glyph = "B",
		},
		{
			tool = "BusRoute",
			title = "Bus Route",
			cost = TrafficConfig.ROUTE_CREATE_COST,
			hint = "Click stops, then Create",
			swatch = TrafficConfig.BUS_STOP_COLOR,
			glyph = "⇄",
		},
	}
	if ReleaseConfig.ENABLE_TRAINS then
		table.insert(transit, {
			tool = "RailStraight",
			title = "Rail Track",
			cost = 0,
			hint = "3-cell track · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "═",
		})
		table.insert(transit, {
			tool = "RailCurveLeft",
			title = "Rail Curve L",
			cost = 0,
			hint = "Left curve · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "╔",
		})
		table.insert(transit, {
			tool = "RailCurveRight",
			title = "Rail Curve R",
			cost = 0,
			hint = "Right curve · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "╗",
		})
		table.insert(transit, {
			tool = "RailStation",
			title = "Train Halt",
			cost = 0,
			hint = "5×14 station · [ ] rotate",
			swatch = Color3.fromRGB(245, 178, 56),
			glyph = "T",
		})
		table.insert(transit, {
			tool = "RailThroughStation",
			title = "Through Station",
			cost = 0,
			hint = "7×14 dual station · [ ] rotate",
			swatch = Color3.fromRGB(245, 178, 56),
			glyph = "TT",
		})
		table.insert(transit, {
			tool = "RailTerminal",
			title = "Train Terminal",
			cost = 0,
			hint = "7×14 terminus · [ ] rotate",
			swatch = Color3.fromRGB(215, 118, 42),
			glyph = "⛉",
		})
		table.insert(transit, {
			tool = "RailDepot",
			title = "Train Depot",
			cost = 0,
			hint = "7×14 yard & shed · [ ] rotate",
			swatch = Color3.fromRGB(168, 128, 72),
			glyph = "⛍",
		})
		table.insert(transit, {
			tool = "RailCrossing",
			title = "Level Crossing",
			cost = 0,
			hint = "Road-rail crossing · [ ] rotate",
			swatch = Color3.fromRGB(215, 48, 42),
			glyph = "✕",
		})
		table.insert(transit, {
			tool = "RailSpawnTrain",
			title = "Spawn Train",
			cost = 0,
			hint = "Click placed station or track",
			swatch = Theme.Colors.accent,
			glyph = "▶",
		})
	end

	local landscaping: { ToolEntry } = {
		{
			tool = "PlantTree",
			title = "Plant Tree",
			cost = 75,
			hint = "Decorative tree",
			swatch = Theme.Colors.toolTree,
			glyph = "♣",
		},
	}

	local services: { ToolEntry } = {}
	for _, kind in ServiceConfig.PLACEABLE_ORDER do
		local def = ServiceConfig.CIVIC[kind]
		if def then
			table.insert(services, {
				tool = kind :: Types.ToolId,
				title = def.displayName,
				cost = def.cost,
				hint = def.category,
				swatch = def.color,
				glyph = string.sub(def.displayName, 1, 1),
			})
		end
	end

	return {
		Select = {
			{
				tool = "None",
				title = "Inspect",
				cost = nil,
				hint = "Click tiles to inspect",
				swatch = Theme.Colors.accentMuted,
				glyph = "◇",
			},
		},
		Roads = roads,
		Zoning = {
			{
				tool = "ZoneResidential",
				title = "Residential",
				cost = Config.ZONE_COST_PER_CELL,
				hint = "Drag to zone · $/cell",
				swatch = Theme.Colors.zoneRes,
				glyph = "R",
			},
			{
				tool = "ZoneCommercial",
				title = "Commercial",
				cost = Config.ZONE_COST_PER_CELL,
				hint = "Drag to zone · $/cell",
				swatch = Theme.Colors.zoneCom,
				glyph = "C",
			},
			{
				tool = "ZoneIndustrial",
				title = "Industrial",
				cost = Config.ZONE_COST_PER_CELL,
				hint = "Drag to zone · $/cell",
				swatch = Theme.Colors.zoneInd,
				glyph = "I",
			},
		},
		Buildings = buildings,
		Transit = transit,
		Landscaping = landscaping,
		Electricity = {
			{
				tool = "PowerLine",
				title = "Power Line",
				cost = UtilityConfig.POWER_LINE_COST,
				hint = "Drag conduit · $/cell",
				swatch = UtilityConfig.POWER_LINE_COLOR,
				glyph = "⚡",
			},
			{
				tool = "SmallPowerPlant",
				title = UtilityConfig.FACILITIES.SmallPowerPlant.displayName,
				cost = UtilityConfig.FACILITIES.SmallPowerPlant.cost,
				hint = "Power plant",
				swatch = UtilityConfig.FACILITIES.SmallPowerPlant.color,
				glyph = "P",
			},
			{
				tool = "LargePowerPlant",
				title = UtilityConfig.FACILITIES.LargePowerPlant.displayName,
				cost = UtilityConfig.FACILITIES.LargePowerPlant.cost,
				hint = "Power plant",
				swatch = UtilityConfig.FACILITIES.LargePowerPlant.color,
				glyph = "P",
			},
			{
				tool = "Substation",
				title = UtilityConfig.FACILITIES.Substation.displayName,
				cost = UtilityConfig.FACILITIES.Substation.cost,
				hint = "Distribution",
				swatch = UtilityConfig.FACILITIES.Substation.color,
				glyph = "S",
			},
		},
		Water = {
			{
				tool = "WaterPipe",
				title = "Water Pipe",
				cost = UtilityConfig.WATER_PIPE_COST,
				hint = "Drag conduit · $/cell",
				swatch = UtilityConfig.WATER_PIPE_COLOR,
				glyph = "W",
			},
			{
				tool = "WaterTower",
				title = UtilityConfig.FACILITIES.WaterTower.displayName,
				cost = UtilityConfig.FACILITIES.WaterTower.cost,
				hint = "Water supply",
				swatch = UtilityConfig.FACILITIES.WaterTower.color,
				glyph = "T",
			},
			{
				tool = "WaterPump",
				title = UtilityConfig.FACILITIES.WaterPump.displayName,
				cost = UtilityConfig.FACILITIES.WaterPump.cost,
				hint = "Needs power",
				swatch = UtilityConfig.FACILITIES.WaterPump.color,
				glyph = "P",
			},
			{
				tool = "SewagePipe",
				title = "Sewage Pipe",
				cost = UtilityConfig.SEWAGE_PIPE_COST,
				hint = "Drag conduit · $/cell",
				swatch = UtilityConfig.SEWAGE_PIPE_COLOR,
				glyph = "S",
			},
			{
				tool = "SewageOutlet",
				title = UtilityConfig.FACILITIES.SewageOutlet.displayName,
				cost = UtilityConfig.FACILITIES.SewageOutlet.cost,
				hint = "Outlet",
				swatch = UtilityConfig.FACILITIES.SewageOutlet.color,
				glyph = "O",
			},
			{
				tool = "SewagePlant",
				title = UtilityConfig.FACILITIES.SewagePlant.displayName,
				cost = UtilityConfig.FACILITIES.SewagePlant.cost,
				hint = "Treatment",
				swatch = UtilityConfig.FACILITIES.SewagePlant.color,
				glyph = "P",
			},
		},
		Services = services,
		Districts = {
			{
				tool = "DistrictPaint",
				title = "Paint District",
				cost = nil,
				hint = "Paint cells",
				swatch = Theme.Colors.accent,
				glyph = "▣",
			},
			{
				tool = "DistrictErase",
				title = "Erase District",
				cost = nil,
				hint = "Remove paint",
				swatch = Theme.Colors.textMuted,
				glyph = "⌫",
			},
		},
		Demolish = {
			{
				tool = "Bulldozer",
				title = "Demolish",
				cost = nil,
				hint = "Click to remove",
				swatch = Theme.Colors.danger,
				glyph = "✕",
			},
		},
		Terrain = {
			{
				tool = "TerrainRaise",
				title = "Raise",
				cost = nil,
				hint = "Brush terrain",
				swatch = Theme.Colors.toolTerrainRaise,
				glyph = "▲",
			},
			{
				tool = "TerrainLower",
				title = "Lower",
				cost = nil,
				hint = "Brush terrain",
				swatch = Theme.Colors.toolTerrainLower,
				glyph = "▼",
			},
			{
				tool = "TerrainFlatten",
				title = "Flatten",
				cost = nil,
				hint = "Level brush",
				swatch = Theme.Colors.toolTerrainFlatten,
				glyph = "▬",
			},
			{
				tool = "TerrainSmooth",
				title = "Smooth",
				cost = nil,
				hint = "Average brush",
				swatch = Theme.Colors.toolTerrainSmooth,
				glyph = "~",
			},
		},
	}
end

local TOOL_TO_CATEGORY: { [Types.ToolId]: CategoryId } = {}

local function indexToolCategories(catalog: { [CategoryId]: { ToolEntry } })
	table.clear(TOOL_TO_CATEGORY)
	for cat, list in catalog do
		for _, entry in list do
			if not TOOL_TO_CATEGORY[entry.tool] then
				TOOL_TO_CATEGORY[entry.tool] = cat
			end
		end
	end
end

function ConstructionDock.mount(
	parent: Instance,
	PlacementController: any,
	opts: {
		onBusRouteCreate: (() -> ())?,
		onDistrictCreate: (() -> ())?,
		onRailLinesToggle: (() -> ())?,
	}?
): DockApi
	local catalog = buildCatalog()
	indexToolCategories(catalog)

	local lastMoney = Config.STARTING_MONEY
	local activeCategory: CategoryId? = nil
	local categoryButtons: { [CategoryId]: TextButton } = {}
	local toolTiles: { TextButton } = {}
	local categoryListeners: { (CategoryId?) -> () } = {}

	local root = Instance.new("Frame")
	root.Name = "ConstructionDock"
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -Theme.Space.lg)
	root.Size = UDim2.new(1, -Theme.Space.xl, 0, Theme.Layout.toolbarHeight)
	root.BackgroundTransparency = 1
	root.Parent = parent

	local dock = Components.panel(
		root,
		"CategoryBar",
		UDim2.new(1, 0, 0, Theme.Layout.toolbarHeight),
		UDim2.new(0, 0, 0, 0),
		true,
		true
	)
	dock.AnchorPoint = Vector2.new(0.5, 0)
	dock.Position = UDim2.fromScale(0.5, 0)
	local dockSize = dock:FindFirstChildOfClass("UISizeConstraint")
	if dockSize then
		dockSize.MaxSize = Vector2.new(420, Theme.Layout.toolbarHeight)
	end
	dock.ClipsDescendants = true
	local categoryScroll = Instance.new("ScrollingFrame")
	categoryScroll.Name = "CategoryScroll"
	categoryScroll.Size = UDim2.fromScale(1, 1)
	categoryScroll.BackgroundTransparency = 1
	categoryScroll.BorderSizePixel = 0
	categoryScroll.ScrollBarThickness = 3
	categoryScroll.ScrollBarImageColor3 = Theme.Colors.textMuted
	categoryScroll.ScrollingDirection = Enum.ScrollingDirection.X
	categoryScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	categoryScroll.CanvasSize = UDim2.new()
	categoryScroll.Parent = dock
	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Horizontal
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.Padding = UDim.new(0, Theme.Space.xs)
	dockLayout.Parent = categoryScroll

	local context = Components.panel(
		root,
		"ContextPanel",
		UDim2.new(1, 0, 0, Theme.Layout.contextPanelHeight),
		UDim2.fromOffset(0, -(Theme.Layout.contextPanelHeight + Theme.Space.sm)),
		true
	)
	context.Visible = false
	Theme.applyPadding(context, Theme.Space.sm)

	local contextHeader = Instance.new("Frame")
	contextHeader.Name = "Header"
	contextHeader.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	contextHeader.BackgroundTransparency = 1
	contextHeader.Parent = context

	local helpWidth = Theme.Target.minTouch + Theme.Space.lg
	local closeWidth = Theme.Target.minTouch + Theme.Space.xl
	local headerActionsWidth = helpWidth + closeWidth + Theme.Space.sm
	local contextTitle = Components.label(contextHeader, "Title", "Tools", UDim2.new(1, -headerActionsWidth, 1, 0))
	contextTitle.Font = Theme.Font.bold
	contextTitle.TextSize = Theme.TextSize.lg
	contextTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local cancelBtn =
		Components.button(contextHeader, "Cancel", "Close", UDim2.fromOffset(closeWidth, Theme.Target.minTouch))
	cancelBtn.Position = UDim2.new(1, -closeWidth, 0, 0)
	local help =
		Components.button(contextHeader, "ToolHelp", "Help", UDim2.fromOffset(helpWidth, Theme.Target.minTouch))
	help.Position = UDim2.new(1, -headerActionsWidth, 0, 0)
	help.Activated:Connect(function()
		local entries = activeCategory and catalog[activeCategory]
		if not entries then
			return
		end
		local tool, roadType = PlacementController.getTool(), PlacementController.getRoadType()
		for _, entry in entries do
			if entry.tool == tool and (not entry.roadType or entry.roadType == roadType) then
				local cost = if entry.cost then FormatUtil.money(entry.cost) else nil
				local details = { entry.title }
				if cost then
					table.insert(details, cost)
				end
				if entry.hint then
					table.insert(details, entry.hint)
				end
				Notify.push(table.concat(details, " · "))
				return
			end
		end
		Notify.push("Select a tool in this tray, then tap Help for its details.")
	end)

	local rowOffset = Theme.Target.minTouch + Theme.Space.xs
	local scroll = Components.scrollArea(context, "ToolRow", UDim2.new(1, 0, 1, -rowOffset))
	scroll.Position = UDim2.fromOffset(0, rowOffset)
	scroll.ScrollingDirection = Enum.ScrollingDirection.X
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	scroll.ScrollBarThickness = 3
	local toolLayout = Instance.new("UIListLayout")
	toolLayout.FillDirection = Enum.FillDirection.Horizontal
	toolLayout.SortOrder = Enum.SortOrder.LayoutOrder
	toolLayout.Padding = UDim.new(0, Theme.Space.sm)
	toolLayout.Parent = scroll

	local function syncToolSelection(tool: Types.ToolId)
		local roadType = PlacementController.getRoadType()
		for _, tile in toolTiles do
			local selected = tile:GetAttribute("Tool") == tool
			local tileRoadType = tile:GetAttribute("RoadType")
			if tileRoadType then
				selected = selected and tileRoadType == roadType
			end
			if (tile:GetAttribute("Selected") == true) ~= selected then
				Components.setSelected(tile, selected)
			end
		end
	end

	local function notifyCategory(cat: CategoryId?)
		for _, cb in categoryListeners do
			cb(cat)
		end
	end

	local function clearTiles()
		for _, t in toolTiles do
			t:Destroy()
		end
		table.clear(toolTiles)
	end

	local function refreshAffordability()
		for _, tile in toolTiles do
			local cost = tile:GetAttribute("CostAmount")
			if typeof(cost) == "number" then
				Components.setToolTileAffordable(tile, lastMoney >= (cost :: number))
			end
		end
	end

	local function populate(cat: CategoryId)
		clearTiles()
		scroll.CanvasPosition = Vector2.zero
		local list = catalog[cat]
		if not list then
			return
		end
		contextTitle.Text = IconConfig.getCategory(cat).label or cat
		local order = 0
		for _, entry in list do
			order += 1
			local costText = if entry.cost then FormatUtil.money(entry.cost) else "—"
			local affordable = if entry.cost then lastMoney >= entry.cost else true
			local tile = Components.toolTile(scroll, {
				name = entry.tool .. "_" .. tostring(order),
				title = entry.title,
				costText = costText,
				hint = entry.hint,
				glyph = entry.glyph,
				swatch = entry.swatch,
				affordable = affordable,
				onClick = function()
					if entry.roadType and PlacementController.setRoadType then
						PlacementController.setRoadType(entry.roadType)
					end
					PlacementController.setTool(entry.tool)
				end,
			})
			tile.LayoutOrder = order
			tile:SetAttribute("Tool", entry.tool)
			tile:SetAttribute("RoadType", entry.roadType)
			if entry.cost then
				tile:SetAttribute("CostAmount", entry.cost)
			end
			table.insert(toolTiles, tile)
		end

		if cat == "Transit" and opts and opts.onBusRouteCreate then
			order += 1
			local create = Components.button(scroll, "CreateRoute", "Create Route", UDim2.fromOffset(132, 76))
			create.LayoutOrder = order
			create.TextWrapped = true
			create.TextSize = Theme.TextSize.xs
			create.TextColor3 = Theme.Colors.success
			create.MouseButton1Click:Connect(opts.onBusRouteCreate)
			table.insert(toolTiles, create)
		end
		if cat == "Transit" and ReleaseConfig.ENABLE_TRAINS and opts and opts.onRailLinesToggle then
			order += 1
			local railBtn = Components.button(scroll, "RailLines", "Rail Lines", UDim2.fromOffset(124, 76))
			railBtn.LayoutOrder = order
			railBtn.TextWrapped = true
			railBtn.TextSize = Theme.TextSize.xs
			railBtn.TextColor3 = Theme.Colors.accent
			railBtn.MouseButton1Click:Connect(opts.onRailLinesToggle)
			table.insert(toolTiles, railBtn)
		end
		if cat == "Districts" and opts and opts.onDistrictCreate then
			order += 1
			local create = Components.button(scroll, "NewDistrict", "New District", UDim2.fromOffset(132, 76))
			create.LayoutOrder = order
			create.TextWrapped = true
			create.TextSize = Theme.TextSize.xs
			create.TextColor3 = Theme.Colors.accent
			create.MouseButton1Click:Connect(opts.onDistrictCreate)
			table.insert(toolTiles, create)
		end
		syncToolSelection(PlacementController.getTool())
	end

	local MORE_CATEGORY_HINTS: { [string]: string } = {
		Electricity = "Plants & power grid",
		Water = "Pumps & water pipes",
		Services = "Police, fire & health",
		Transit = "Rail, stations & bus",
		Landscaping = "Parks & greenery",
		Districts = "Zones & policies",
		Demolish = "Clear buildings & rail",
		Terrain = "Raise & lower ground",
	}
	local MORE_CATEGORY_ACCENTS: { [string]: Color3 } = {
		Electricity = Theme.Colors.warning,
		Water = Theme.Colors.info,
		Services = Theme.Colors.success,
		Transit = Theme.Colors.accent,
		Landscaping = Theme.Colors.zoneRes,
		Districts = Theme.Colors.zoneCom,
		Demolish = Theme.Colors.danger,
		Terrain = Theme.Colors.zoneInd,
	}

	local picker = Instance.new("Frame")
	picker.Name = "MoreCategories"
	picker.BackgroundTransparency = 1
	picker.Size = UDim2.fromScale(1, 1)
	picker.Visible = false
	picker.Parent = context
	local pickerTitle = Components.label(picker, "Title", "More tools", UDim2.new(1, -34, 0, 26))
	pickerTitle.Font = Theme.Font.bold
	pickerTitle.TextSize = Theme.TextSize.lg
	local closeMoreBtn = Components.button(picker, "CloseMore", "×", UDim2.fromOffset(26, 26))
	closeMoreBtn.Position = UDim2.new(1, -26, 0, 0)
	closeMoreBtn.TextSize = Theme.TextSize.md
	local choices = Instance.new("Frame")
	choices.BackgroundTransparency = 1
	choices.Position = UDim2.fromOffset(0, 30)
	choices.Size = UDim2.new(1, 0, 1, -30)
	choices.Parent = picker
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.25, -6, 0, 47)
	grid.CellPadding = UDim2.fromOffset(8, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = choices
	local more = Components.iconButton(categoryScroll, {
		name = "More",
		glyph = "•••",
		caption = "More tools",
		size = UDim2.fromOffset(76, 52),
	})
	more.LayoutOrder = 20

	local function setActiveCategory(cat: CategoryId?)
		picker.Visible = false
		scroll.Visible = true
		contextHeader.Visible = true
		Components.setSelected(more, cat ~= nil and not QUICK_CATEGORIES[cat])
		activeCategory = cat
		for id, btn in categoryButtons do
			Components.setSelected(btn, id == cat)
		end
		if cat then
			context.Visible = true
			populate(cat)
			-- Auto-select first sensible tool for Select/Demolish
			if cat == "Select" then
				PlacementController.setTool("None")
			elseif cat == "Demolish" then
				PlacementController.setTool("Bulldozer")
			end
		else
			context.Visible = false
			clearTiles()
		end
		notifyCategory(cat)
	end

	closeMoreBtn.Activated:Connect(function()
		setActiveCategory(nil)
	end)

	cancelBtn.Activated:Connect(function()
		setActiveCategory(nil)
	end)

	more.Activated:Connect(function()
		local opening = not (context.Visible and picker.Visible)
		setActiveCategory(nil)
		if opening then
			scroll.Visible = false
			contextHeader.Visible = false
			picker.Visible = true
			context.Visible = true
			Components.setSelected(more, true)
		end
	end)

	for order, catId in CATEGORY_ORDER do
		local def = IconConfig.getCategory(catId)
		local caption = def.label or catId
		local btn: TextButton
		if QUICK_CATEGORIES[catId] then
			btn = Components.iconButton(categoryScroll, {
				name = catId,
				glyph = def.glyph,
				imageId = IconConfig.resolveImage(def),
				caption = caption,
				size = UDim2.fromOffset(76, 52),
				tint = def.tint,
			})
		else
			local accentColor = def.tint or MORE_CATEGORY_ACCENTS[catId] or Theme.Colors.accent
			local card = Instance.new("TextButton")
			card.Name = catId
			card.Text = ""
			card.AutoButtonColor = false
			card.BackgroundColor3 = Theme.Colors.bgAlt
			card.BackgroundTransparency = 0.08
			card.BorderSizePixel = 0
			card.ClipsDescendants = true
			Theme.applyCorner(card, Theme.Radius.md)
			local stroke = Theme.applyStroke(card, Theme.Colors.stroke, Theme.Stroke.hairline)
			card.Parent = choices

			local strip = Instance.new("Frame")
			strip.Name = "Accent"
			strip.Size = UDim2.new(0, 3, 1, 0)
			strip.BackgroundColor3 = accentColor
			strip.BorderSizePixel = 0
			strip.Parent = card

			local badge = Instance.new("Frame")
			badge.Name = "Badge"
			badge.AnchorPoint = Vector2.new(0, 0.5)
			badge.Position = UDim2.new(0, 10, 0.5, 0)
			badge.Size = UDim2.fromOffset(30, 30)
			badge.BackgroundColor3 = accentColor
			badge.BackgroundTransparency = 0.82
			badge.BorderSizePixel = 0
			Theme.applyCorner(badge, Theme.Radius.sm)
			badge.Parent = card

			local imageId = IconConfig.resolveImage(def)
			if imageId then
				local img = Instance.new("ImageLabel")
				img.Name = "Icon"
				img.BackgroundTransparency = 1
				img.AnchorPoint = Vector2.new(0.5, 0.5)
				img.Position = UDim2.fromScale(0.5, 0.5)
				img.Size = UDim2.fromOffset(18, 18)
				img.Image = imageId
				img.ImageColor3 = accentColor
				img.Parent = badge
			else
				local glyph = Instance.new("TextLabel")
				glyph.Name = "Glyph"
				glyph.BackgroundTransparency = 1
				glyph.Size = UDim2.fromScale(1, 1)
				glyph.Font = Theme.Font.bold
				glyph.TextSize = Theme.TextSize.md
				glyph.TextColor3 = accentColor
				glyph.Text = def.glyph or "•"
				glyph.Parent = badge
			end

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Name = "Title"
			titleLbl.BackgroundTransparency = 1
			titleLbl.Position = UDim2.fromOffset(48, 6)
			titleLbl.Size = UDim2.new(1, -54, 0, 18)
			titleLbl.Font = Theme.Font.bold
			titleLbl.TextSize = Theme.TextSize.sm
			titleLbl.TextColor3 = Theme.Colors.textPrimary
			titleLbl.TextXAlignment = Enum.TextXAlignment.Left
			titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
			titleLbl.Text = caption
			titleLbl.Parent = card

			local hintLbl = Instance.new("TextLabel")
			hintLbl.Name = "Hint"
			hintLbl.BackgroundTransparency = 1
			hintLbl.Position = UDim2.fromOffset(48, 25)
			hintLbl.Size = UDim2.new(1, -54, 0, 16)
			hintLbl.Font = Theme.Font.regular
			hintLbl.TextSize = Theme.TextSize.xs
			hintLbl.TextColor3 = Theme.Colors.textMuted
			hintLbl.TextXAlignment = Enum.TextXAlignment.Left
			hintLbl.TextTruncate = Enum.TextTruncate.AtEnd
			hintLbl.Text = MORE_CATEGORY_HINTS[catId] or ""
			hintLbl.Parent = card

			card.MouseEnter:Connect(function()
				card.BackgroundColor3 = Theme.Colors.bgHover
				stroke.Color = accentColor
			end)
			card.MouseLeave:Connect(function()
				card.BackgroundColor3 = Theme.Colors.bgAlt
				stroke.Color = Theme.Colors.stroke
			end)

			btn = card
		end
		btn.Activated:Connect(function()
			setActiveCategory(if activeCategory == catId then nil else catId)
		end)
		btn.LayoutOrder = order
		categoryButtons[catId] = btn
	end

	local dockBounds = Instance.new("UISizeConstraint")
	dockBounds.MaxSize = Vector2.new(920, Theme.Layout.toolbarHeight)
	dockBounds.Parent = root
	local function updateResponsiveWidth()
		local width = categoryScroll.AbsoluteWindowSize.X
		if width > 0 then
			local cell = math.min(76, math.floor((width - 4 * Theme.Space.xs - 4) / 5))
			for cat, btn in categoryButtons do
				if QUICK_CATEGORIES[cat] then
					btn.Size = UDim2.fromOffset(math.max(56, cell), 52)
				end
			end
			more.Size = UDim2.fromOffset(math.max(66, cell), 52)
		end
		local fits = dockLayout.AbsoluteContentSize.X <= width
		dockLayout.HorizontalAlignment = if fits then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
	end
	categoryScroll:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(updateResponsiveWidth)
	dockLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(updateResponsiveWidth)
	updateResponsiveWidth()

	local api: DockApi = {
		root = root,
		context = context,
		setMoney = function(money: number)
			lastMoney = money
			refreshAffordability()
		end,
		setActiveCategory = setActiveCategory,
		getActiveCategory = function()
			return activeCategory
		end,
		syncToolSelection = syncToolSelection,
		openCategoryForTool = function(tool: Types.ToolId)
			local cat = TOOL_TO_CATEGORY[tool]
			if cat then
				setActiveCategory(cat)
			end
		end,
		closeContext = function()
			setActiveCategory(nil)
		end,
		setVisible = function(visible: boolean)
			root.Visible = visible
			if not visible then
				context.Visible = false
			end
		end,
		onCategoryChanged = function(cb: (CategoryId?) -> ())
			table.insert(categoryListeners, cb)
		end,
	}

	return api
end

return ConstructionDock
