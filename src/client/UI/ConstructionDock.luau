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
local StreetPlanningRules = require(ReplicatedStorage.Shared.StreetPlanningRules)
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
	"Electricity",
	"Water",
	"Services",
	"Transit",
	"Landscaping",
	"Districts",
	"Buildings",
	"Terrain",
	"Demolish",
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
				glyph = "RD",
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
		glyph = "UP",
	})
	table.insert(roads, {
		tool = "TrafficLight",
		title = "Traffic Light",
		cost = RoadCatalog.TRAFFIC_LIGHT_COST,
		hint = "Place at intersection",
		swatch = Theme.Colors.toolTrafficLight,
		glyph = "TL",
	})
	table.insert(roads, {
		tool = "StopSign",
		title = "Stop Sign",
		cost = RoadCatalog.STOP_SIGN_COST,
		hint = "Place at intersection",
		swatch = Theme.Colors.toolStopSign,
		glyph = "SS",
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
				glyph = "AT",
			})
		end
	end
	table.insert(buildings, {
		tool = "RegionalGate",
		title = "Regional Gate",
		cost = EconomyConfig.CONNECTION_COST,
		hint = "Trade connection",
		swatch = Theme.Colors.toolRegionalGate,
		glyph = "GT",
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
				glyph = "MG",
			})
		end
	end
	if ReleaseConfig.ENABLE_LARGE_BUILDINGS then
		table.insert(buildings, {
			tool = "OfficeTower2x2",
			title = "Office Tower (2x2)",
			cost = Config.ZONE_COST_PER_CELL * 4,
			hint = "Commercial zoning · road frontage · [ ] rotate",
			swatch = Theme.Colors.toolOfficeTower,
			glyph = "TW",
		})
	end

	local transit: { ToolEntry } = {
		{
			tool = "BusStop",
			title = "Bus Stop",
			cost = TrafficConfig.BUS_STOP_COST,
			hint = "Place on road edge",
			swatch = TrafficConfig.BUS_STOP_COLOR,
			glyph = "BS",
		},
		{
			tool = "BusRoute",
			title = "Bus Route",
			cost = TrafficConfig.ROUTE_CREATE_COST,
			hint = "Click stops, then Create",
			swatch = TrafficConfig.BUS_STOP_COLOR,
			glyph = "BR",
		},
	}
	if ReleaseConfig.ENABLE_TRAINS then
		table.insert(transit, {
			tool = "RailStraight",
			title = "Rail Track",
			cost = 0,
			hint = "3-cell track · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "TK",
		})
		table.insert(transit, {
			tool = "RailCurveLeft",
			title = "Rail Curve L",
			cost = 0,
			hint = "Left curve · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "CL",
		})
		table.insert(transit, {
			tool = "RailCurveRight",
			title = "Rail Curve R",
			cost = 0,
			hint = "Right curve · [ ] rotate",
			swatch = Color3.fromRGB(17, 111, 113),
			glyph = "CR",
		})
		table.insert(transit, {
			tool = "RailStation",
			title = "Train Halt",
			cost = 0,
			hint = "5x14 station · [ ] rotate",
			swatch = Color3.fromRGB(245, 178, 56),
			glyph = "ST",
		})
		table.insert(transit, {
			tool = "RailThroughStation",
			title = "Through Station",
			cost = 0,
			hint = "7x14 dual station · [ ] rotate",
			swatch = Color3.fromRGB(245, 178, 56),
			glyph = "TT",
		})
		table.insert(transit, {
			tool = "RailTerminal",
			title = "Train Terminal",
			cost = 0,
			hint = "7x14 terminus · [ ] rotate",
			swatch = Color3.fromRGB(215, 118, 42),
			glyph = "TM",
		})
		table.insert(transit, {
			tool = "RailDepot",
			title = "Train Depot",
			cost = 0,
			hint = "7x14 yard & shed · [ ] rotate",
			swatch = Color3.fromRGB(168, 128, 72),
			glyph = "DP",
		})
		table.insert(transit, {
			tool = "RailCrossing",
			title = "Level Crossing",
			cost = 0,
			hint = "Road-rail crossing · [ ] rotate",
			swatch = Color3.fromRGB(215, 48, 42),
			glyph = "XN",
		})
		table.insert(transit, {
			tool = "RailSpawnTrain",
			title = "Spawn Train",
			cost = 0,
			hint = "Choose train & length, then click rail",
			swatch = Theme.Colors.accent,
			glyph = "GO",
		})
	end

	local landscaping: { ToolEntry } = {
		{
			tool = "PlantTree",
			title = "Plant Tree",
			cost = 75,
			hint = "Decorative tree",
			swatch = Theme.Colors.toolTree,
			glyph = "TR",
		},
	}

	if ReleaseConfig.ENABLE_STREETS_PILOT then
		table.insert(roads, {
			tool = "ParkingLot",
			title = "Parking Lot",
			cost = StreetPlanningRules.LOT_PRICE,
			hint = string.format("%d spaces · place beside a street", StreetPlanningRules.LOT_SPACES),
			swatch = Theme.Colors.accent,
			glyph = "P",
		})
	end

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

	local zoning: { ToolEntry } = {
		{
			tool = "ZoneResidential",
			title = if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then "Detached homes" else "Residential",
			cost = Config.ZONE_COST_PER_CELL,
			hint = "Grow faster near shops and away from factories",
			swatch = Theme.Colors.zoneRes,
			glyph = "R",
		},
		{
			tool = "ZoneCommercial",
			title = "Commercial",
			cost = Config.ZONE_COST_PER_CELL,
			hint = "Shops grow faster near occupied neighborhoods",
			swatch = Theme.Colors.zoneCom,
			glyph = "C",
		},
		{
			tool = "ZoneIndustrial",
			title = "Industrial",
			cost = Config.ZONE_COST_PER_CELL,
			hint = "Group factories together to boost growth",
			swatch = Theme.Colors.zoneInd,
			glyph = "I",
		},
	}

	if ReleaseConfig.ENABLE_NEIGHBORHOOD_PILOT then
		table.insert(zoning, 2, {
			tool = "ZoneApartments",
			title = "Apartments",
			cost = Config.ZONE_COST_PER_CELL,
			hint = "More residents per lot. Favor nearby shops.",
			swatch = Theme.Colors.zoneRes,
			glyph = "A",
		})
	end

	return {
		Select = {
			{
				tool = "None",
				title = "Inspect",
				cost = nil,
				hint = "Click tiles to inspect",
				swatch = Theme.Colors.accentMuted,
				glyph = "IN",
			},
		},
		Roads = roads,
		Zoning = zoning,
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
				glyph = "PW",
			},
			{
				tool = "SmallPowerPlant",
				title = UtilityConfig.FACILITIES.SmallPowerPlant.displayName,
				cost = UtilityConfig.FACILITIES.SmallPowerPlant.cost,
				hint = "Power plant",
				swatch = UtilityConfig.FACILITIES.SmallPowerPlant.color,
				glyph = "P1",
			},
			{
				tool = "LargePowerPlant",
				title = UtilityConfig.FACILITIES.LargePowerPlant.displayName,
				cost = UtilityConfig.FACILITIES.LargePowerPlant.cost,
				hint = "Power plant",
				swatch = UtilityConfig.FACILITIES.LargePowerPlant.color,
				glyph = "P2",
			},
			{
				tool = "Substation",
				title = UtilityConfig.FACILITIES.Substation.displayName,
				cost = UtilityConfig.FACILITIES.Substation.cost,
				hint = "Distribution",
				swatch = UtilityConfig.FACILITIES.Substation.color,
				glyph = "SB",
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
				glyph = "SP",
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
				glyph = "DS",
			},
			{
				tool = "DistrictErase",
				title = "Erase District",
				cost = nil,
				hint = "Remove paint",
				swatch = Theme.Colors.textMuted,
				glyph = "ER",
			},
		},
		Demolish = {
			{
				tool = "Bulldozer",
				title = "Demolish",
				cost = nil,
				hint = "Click or drag area",
				swatch = Theme.Colors.danger,
				glyph = "DM",
			},
		},
		Terrain = {
			{
				tool = "TerrainRaise",
				title = "Raise",
				cost = nil,
				hint = "Brush terrain",
				swatch = Theme.Colors.toolTerrainRaise,
				glyph = "UP",
			},
			{
				tool = "TerrainLower",
				title = "Lower",
				cost = nil,
				hint = "Brush terrain",
				swatch = Theme.Colors.toolTerrainLower,
				glyph = "DN",
			},
			{
				tool = "TerrainFlatten",
				title = "Flatten",
				cost = nil,
				hint = "Level brush",
				swatch = Theme.Colors.toolTerrainFlatten,
				glyph = "FL",
			},
			{
				tool = "TerrainSmooth",
				title = "Smooth",
				cost = nil,
				hint = "Average brush",
				swatch = Theme.Colors.toolTerrainSmooth,
				glyph = "SM",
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
		onDistrictOverview: (() -> ())?,
		onRailLinesToggle: (() -> ())?,
		onSpawnTrain: (() -> ())?,
		onUndo: (() -> ())?,
		onRedo: (() -> ())?,
		onCitizenMode: (() -> ())?,
	}?
): DockApi
	local catalog = buildCatalog()
	indexToolCategories(catalog)

	local lastMoney = Config.STARTING_MONEY
	local activeCategory: CategoryId? = nil
	local categoryButtons: { [CategoryId]: TextButton } = {}
	local toolTiles: { TextButton } = {}
	local frontageToggle: TextButton? = nil
	local roadGridToggle: TextButton? = nil
	local zoneFillToggle: TextButton? = nil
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
		dockSize.MaxSize = Vector2.new(1040, Theme.Layout.toolbarHeight)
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
	local scrollPad = Instance.new("UIPadding")
	scrollPad.PaddingLeft = UDim.new(0, 6)
	scrollPad.PaddingRight = UDim.new(0, 6)
	scrollPad.Parent = categoryScroll
	local dockLayout = Instance.new("UIListLayout")
	dockLayout.FillDirection = Enum.FillDirection.Horizontal
	dockLayout.SortOrder = Enum.SortOrder.LayoutOrder
	dockLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	dockLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	dockLayout.Padding = UDim.new(0, Theme.Space.xs)
	dockLayout.Parent = categoryScroll

	local context = Components.panel(
		root,
		"ContextPanel",
		UDim2.new(1, 0, 0, Theme.Layout.contextPanelHeight),
		UDim2.new(0.5, 0, 0, -Theme.Space.sm),
		true,
		true
	)
	context.AnchorPoint = Vector2.new(0.5, 1)
	local contextBounds = context:FindFirstChildOfClass("UISizeConstraint")
	if contextBounds then
		contextBounds.MaxSize = Vector2.new(880, Theme.Layout.contextPanelHeight)
	end
	context.Visible = false
	Theme.applyPadding(context, Theme.Space.sm)

	local contextHeader = Instance.new("Frame")
	contextHeader.Name = "Header"
	contextHeader.Size = UDim2.new(1, 0, 0, Theme.Target.minTouch)
	contextHeader.BackgroundTransparency = 1
	contextHeader.Parent = context

	local helpWidth = Theme.Target.minTouch + Theme.Space.lg
	local closeWidth = Theme.Target.minTouch + Theme.Space.xl
	local contextTitle = Components.label(contextHeader, "Title", "Tools", UDim2.fromScale(1, 1))
	contextTitle.Font = Theme.Font.bold
	contextTitle.TextSize = Theme.TextSize.lg
	contextTitle.TextTruncate = Enum.TextTruncate.AtEnd

	local cancelBtn =
		Components.button(contextHeader, "Cancel", "Close", UDim2.fromOffset(closeWidth, Theme.Target.minTouch))
	local help =
		Components.button(contextHeader, "ToolHelp", "Help", UDim2.fromOffset(helpWidth, Theme.Target.minTouch))
	local headerActions = { { button = cancelBtn, width = closeWidth }, { button = help, width = helpWidth } }
	if opts and opts.onCitizenMode then
		local walkBtn =
			Components.button(contextHeader, "CitizenModeBtn", "Walk (M)", UDim2.fromOffset(70, Theme.Target.minTouch))
		walkBtn.TextSize = Theme.TextSize.xs
		walkBtn.Activated:Connect(opts.onCitizenMode)
		table.insert(headerActions, { button = walkBtn, width = 70 })
	end
	if opts and opts.onRedo then
		local redoBtn = Components.button(contextHeader, "RedoBtn", "Redo", UDim2.fromOffset(52, Theme.Target.minTouch))
		redoBtn.TextSize = Theme.TextSize.xs
		redoBtn.Activated:Connect(opts.onRedo)
		table.insert(headerActions, { button = redoBtn, width = 52 })
	end
	if opts and opts.onUndo then
		local undoBtn = Components.button(contextHeader, "UndoBtn", "Undo", UDim2.fromOffset(52, Theme.Target.minTouch))
		undoBtn.TextSize = Theme.TextSize.xs
		undoBtn.Activated:Connect(opts.onUndo)
		table.insert(headerActions, { button = undoBtn, width = 52 })
	end
	local function fitContextHeader()
		local compact = contextHeader.AbsoluteSize.X < 430
		local used = 0
		for _, action in headerActions do
			local width = if compact then Theme.Target.minTouch else action.width
			action.button.Size = UDim2.fromOffset(width, Theme.Target.minTouch)
			action.button.Position = UDim2.new(1, -used - width, 0, 0)
			used += width + Theme.Space.xs
		end
		cancelBtn.Text = if compact then "×" else "Close"
		help.Text = if compact then "?" else "Help"
		local walk = contextHeader:FindFirstChild("CitizenModeBtn")
		if walk and walk:IsA("TextButton") then
			walk.Text = if compact then "Walk" else "Walk (M)"
		end
		contextTitle.TextSize = if compact then Theme.TextSize.sm else Theme.TextSize.lg
		contextTitle.Size = UDim2.new(1, -used - Theme.Space.xs, 1, 0)
	end
	contextHeader:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitContextHeader)
	fitContextHeader()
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
		local matchedTitle: string? = nil
		local matchedCost: number? = nil
		local matchedHint: string? = nil
		for _, tile in toolTiles do
			if not tile:GetAttribute("Tool") then
				continue
			end
			local selected = tile:GetAttribute("Tool") == tool
			local tileRoadType = tile:GetAttribute("RoadType")
			if tileRoadType then
				selected = selected and tileRoadType == roadType
			end
			if (tile:GetAttribute("Selected") == true) ~= selected then
				Components.setSelected(tile, selected)
			end
			if selected then
				local titleLbl = tile:FindFirstChild("Title")
				if titleLbl and titleLbl:IsA("TextLabel") then
					matchedTitle = titleLbl.Text
				end
				local costAmt = tile:GetAttribute("CostAmount")
				if typeof(costAmt) == "number" then
					matchedCost = costAmt
				end
			end
		end
		if activeCategory and catalog[activeCategory] then
			for _, entry in catalog[activeCategory] do
				if entry.tool == tool and (not entry.roadType or entry.roadType == roadType) then
					matchedTitle = entry.title
					matchedCost = entry.cost
					matchedHint = entry.hint
					break
				end
			end
		end
		if matchedTitle then
			local bits = { matchedTitle }
			if matchedCost then
				table.insert(bits, FormatUtil.money(matchedCost))
			end
			if matchedHint and #matchedHint <= 28 then
				table.insert(bits, matchedHint)
			end
			contextTitle.Text = table.concat(bits, " · ")
		elseif activeCategory then
			contextTitle.Text = IconConfig.getCategory(activeCategory).label or activeCategory
		end
	end

	local function notifyCategory(cat: CategoryId?)
		for _, cb in categoryListeners do
			cb(cat)
		end
	end

	local function clearTiles()
		if frontageToggle then
			frontageToggle:Destroy()
			frontageToggle = nil
		end
		if roadGridToggle then
			roadGridToggle:Destroy()
			roadGridToggle = nil
		end
		if zoneFillToggle then
			zoneFillToggle:Destroy()
			zoneFillToggle = nil
		end
		for _, t in toolTiles do
			t:Destroy()
		end
		table.clear(toolTiles)
	end

	local function refreshAffordability()
		for _, tile in toolTiles do
			local tool = tile:GetAttribute("Tool")
			if typeof(tool) == "string" then
				local required = PlacementController.lockReason(tool)
				local hint = tile:FindFirstChild("Hint")
				local costLabel = tile:FindFirstChild("Cost")
				local elevationLock = if tool == "RailStraight" then PlacementController.lockReason(tool, 1) else nil
				if hint and hint:IsA("TextLabel") and costLabel and costLabel:IsA("TextLabel") then
					hint.Text = required
						or (if elevationLock then "Elevated · " .. elevationLock else tile:GetAttribute("BaseHint"))
					hint.TextColor3 = if required or elevationLock
						then Theme.Colors.warning
						else Theme.Colors.textSecondary
					costLabel.Text = if required then "LOCKED · Dev tree" else tile:GetAttribute("BaseCost")
					if required then
						Components.setEnabled(tile, false, "Open Development to unlock " .. required)
					elseif not tile.Active then
						Components.setEnabled(tile, true)
					end
				end
			end
			local cost = tile:GetAttribute("CostAmount")
			if typeof(cost) == "number" then
				Components.setToolTileAffordable(tile, tile.Active and lastMoney >= (cost :: number))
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
		if cat == "Roads" then
			local gridToggle = Components.toggle(
				scroll,
				"RoadGridMode",
				"Grid Block\n",
				PlacementController.getRoadGridMode(),
				function(enabled)
					PlacementController.setRoadGridMode(enabled)
					Notify.push(
						if enabled
							then "Grid Block active: drag a rectangle to build a 4-sided city block of roads."
							else "Standard road drag active.",
						"info"
					)
				end
			)
			gridToggle.Size = UDim2.fromOffset(132, 76)
			gridToggle.LayoutOrder = 0
			gridToggle.TextWrapped = true
			gridToggle.Font = Theme.Font.bold
			roadGridToggle = gridToggle
			local snap = PlacementController.getRoadSnap()
			local function apply()
				PlacementController.setRoadSnap(snap.grid, snap.angle, snap.guidelines)
			end
			local grid = Components.toggle(scroll, "SnapGrid", "Grid · 4 cells\n", snap.grid, function(enabled)
				snap.grid = enabled
				apply()
			end)
			local angle = Components.button(scroll, "SnapAngle", "", UDim2.fromOffset(100, 76))
			local function updateAngle()
				angle.Text = "Angle\n" .. (if snap.angle == 0 then "Free" else tostring(snap.angle) .. "°")
				Components.setSelected(angle, snap.angle > 0)
				Components.setEnabled(angle, not PlacementController.getRoadGridMode(), "Grid blocks use right angles")
			end
			angle.Activated:Connect(function()
				snap.angle = if snap.angle == 90 then 45 elseif snap.angle == 45 then 0 else 90
				updateAngle()
				apply()
			end)
			gridToggle.Activated:Connect(updateAngle)
			updateAngle()
			local guides = Components.toggle(scroll, "SnapGuides", "Guidelines\n", snap.guidelines, function(enabled)
				snap.guidelines = enabled
				apply()
			end)
			Components.tooltip(grid, "Align roads to a four-cell grid")
			Components.tooltip(angle, "Cycle right angles, 45° and free angles")
			Components.tooltip(guides, "Snap to nearby intersections and road ends")
			for _, control in { grid, angle, guides } do
				order += 1
				control.LayoutOrder = order
				control.Size = UDim2.fromOffset(108, 76)
				table.insert(toolTiles, control)
			end
		end
		if cat == "Zoning" then
			local fillToggle = Components.toggle(
				scroll,
				"ZoneFillMode",
				"Fill Block\n",
				PlacementController.getZoneFillMode(),
				function(enabled)
					PlacementController.setZoneFillMode(enabled)
					Notify.push(
						if enabled
							then "Fill Block active: click once inside a road loop to zone the entire block."
							else "Rectangle drag zoning active.",
						"info"
					)
				end
			)
			fillToggle.Size = UDim2.fromOffset(132, 76)
			fillToggle.LayoutOrder = 0
			fillToggle.TextWrapped = true
			fillToggle.Font = Theme.Font.bold
			zoneFillToggle = fillToggle

			local toggle = Components.toggle(
				scroll,
				"RoadsideOnly",
				"Roadside only\n",
				PlacementController.getRoadsideOnly(),
				function(enabled)
					PlacementController.setRoadsideOnly(enabled)
					Notify.push(
						if enabled
							then "Only lots beside eligible streets will be zoned and charged."
							else "Zone all available lots, including those waiting for a road.",
						"info"
					)
				end
			)
			toggle.Size = UDim2.fromOffset(140, 76)
			toggle.TextWrapped = true
			toggle.Font = Theme.Font.bold
			frontageToggle = toggle
		end
		for _, entry in list do
			order += 1
			local costText = if entry.cost then FormatUtil.money(entry.cost) else "—"
			if cat == "Zoning" then
				costText ..= " / lot"
			end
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
					if entry.tool == "RailSpawnTrain" and opts and opts.onSpawnTrain then
						context.Visible = false
						notifyCategory(nil)
						opts.onSpawnTrain()
						return
					end
					if entry.roadType and PlacementController.setRoadType then
						PlacementController.setRoadType(entry.roadType)
					end
					PlacementController.setTool(entry.tool)
					syncToolSelection(entry.tool)
					if parent:IsA("ScreenGui") and parent.AbsoluteSize.Y < 460 then
						context.Visible = false
						notifyCategory(nil)
					end
				end,
			})
			if cat == "Zoning" then
				tile.Size = UDim2.fromOffset(170, 76)
			end
			tile.LayoutOrder = order
			tile:SetAttribute("Tool", entry.tool)
			tile:SetAttribute("BaseHint", entry.hint or "")
			tile:SetAttribute("BaseCost", costText)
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
			create.Activated:Connect(function()
				context.Visible = false
				notifyCategory(nil)
				opts.onBusRouteCreate()
			end)
			table.insert(toolTiles, create)
		end
		if cat == "Transit" and ReleaseConfig.ENABLE_TRAINS and opts and opts.onRailLinesToggle then
			order += 1
			local railBtn = Components.button(scroll, "RailLines", "Rail Lines", UDim2.fromOffset(124, 76))
			railBtn.LayoutOrder = order
			railBtn.TextWrapped = true
			railBtn.TextSize = Theme.TextSize.xs
			railBtn.TextColor3 = Theme.Colors.accent
			railBtn.Activated:Connect(function()
				context.Visible = false
				notifyCategory(nil)
				opts.onRailLinesToggle()
			end)
			table.insert(toolTiles, railBtn)
		end
		if cat == "Districts" and opts and opts.onDistrictCreate then
			order += 1
			local create = Components.button(scroll, "NewDistrict", "New District", UDim2.fromOffset(132, 76))
			create.LayoutOrder = order
			create.TextWrapped = true
			create.TextSize = Theme.TextSize.xs
			create.TextColor3 = Theme.Colors.accent
			create.Activated:Connect(function()
				context.Visible = false
				notifyCategory(nil)
				opts.onDistrictCreate()
			end)
			table.insert(toolTiles, create)
		end
		if cat == "Districts" and opts and opts.onDistrictOverview then
			order += 1
			local overview =
				Components.button(scroll, "DistrictOverview", "District Overview", UDim2.fromOffset(132, 76))
			overview.LayoutOrder = order
			overview.TextWrapped = true
			overview.Activated:Connect(function()
				context.Visible = false
				notifyCategory(nil)
				opts.onDistrictOverview()
			end)
			table.insert(toolTiles, overview)
		end
		refreshAffordability()
		syncToolSelection(PlacementController.getTool())
	end

	local function setActiveCategory(cat: CategoryId?)
		scroll.Visible = true
		contextHeader.Visible = true
		activeCategory = cat
		for id, btn in categoryButtons do
			Components.setSelected(btn, id == cat)
		end
		if cat then
			context.Visible = true
			populate(cat)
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

	cancelBtn.Activated:Connect(function()
		setActiveCategory(nil)
	end)

	for order, catId in CATEGORY_ORDER do
		local def = IconConfig.getCategory(catId)
		local caption = def.label or catId
		local btn = Components.iconButton(categoryScroll, {
			name = catId,
			glyph = def.glyph,
			imageId = IconConfig.resolveImage(def),
			caption = caption,
			size = UDim2.fromOffset(if catId == "Buildings" then 84 else 70, 52),
			tint = def.tint,
		})
		local mark = Instance.new("Frame")
		mark.Name = "SelectionMark"
		mark.Size = UDim2.fromOffset(28, 3)
		mark.Position = UDim2.new(0.5, -14, 1, -3)
		mark.BackgroundColor3 = Theme.Colors.accentPrimary
		mark.BorderSizePixel = 0
		mark.Visible = false
		Theme.applyCorner(mark, Theme.Radius.pill)
		mark.Parent = btn
		btn.Activated:Connect(function()
			setActiveCategory(if activeCategory == catId and context.Visible then nil else catId)
		end)
		btn.LayoutOrder = order
		categoryButtons[catId] = btn
	end

	local dockBounds = Instance.new("UISizeConstraint")
	dockBounds.MaxSize = Vector2.new(920, Theme.Layout.toolbarHeight)
	dockBounds.Parent = root
	local function updateResponsiveWidth()
		local width = categoryScroll.AbsoluteWindowSize.X
		local fits = dockLayout.AbsoluteContentSize.X + 12 <= width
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
