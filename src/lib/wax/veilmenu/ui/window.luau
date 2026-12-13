--!strict
-- The menu window, in three panes: the sidebar (Home, the sections in groups, search, and you, which opens
-- Settings), the section's modules as a list, and the chosen module's page with its switch and settings.
-- Home is a dashboard in place of the two right panes. Everything follows the registry, so keybinds,
-- profiles and modules turned on elsewhere show up as they happen.
local Lighting = game:GetService("Lighting")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require("../core/theme")
local Registry = require("../core/registry")
local Input = require("../core/input")
local Maid = require("../core/maid")
local util = require("../core/util")
local kit = require("./kit")
local anim = require("./anim")
local controls = require("./controls")

local Window = {
	visible = false,
	blur = true,
	scale = 1,
	expandGames = function(_on: boolean) end,
	navTweenUntil = 0,
	navGoal = nil :: UDim2?,
}

local WIDTH, HEIGHT = 860, 560
local SIDEBAR = 196
local LIST = 270
local ROW = 40
local NAV_ROW = 32

local SECTION_ICONS = {
	Home = "house",
	Combat = "crosshairs",
	Movement = "person-running",
	Visuals = "eye",
	World = "globe-simplified",
	Players = "two-people",
	Character = "person",
	Utility = "three-sliders-horizontal",
	Games = "controller",
	Settings = "gear",
	Search = "magnifying-glass",
}

-- Shown on Home until you star your own.
local DEFAULT_FAVOURITES = { "Fly", "Speed", "Noclip", "ESP", "Tracers", "Fullbright", "Freecam", "Fling" }

local maid = Maid.new()
local screen: ScreenGui? = nil
local holder: Frame? = nil
local panel: Frame? = nil
local uiScale: UIScale? = nil
local blurEffect: BlurEffect? = nil
-- Where the window sits (the open and close animations move it from and to here; dragging changes it).
local resting = UDim2.fromScale(0.5, 0.5)

-- What's chosen: "Home", a category, "Settings" or "Search".
local current = "Home"
local searchBack = "Home"
local selected: { [string]: any } = {} -- category -> the module shown on the right
local shown: any = nil -- the module on the right now

local navItems: { [string]: any } = {}
local indicator: Frame? = nil
local searchBox: TextBox? = nil
local userChip: any = nil

-- Panes.
local homeView: Frame? = nil
local browseView: Frame? = nil
local listHolder: Frame? = nil
local listTitle: TextLabel? = nil
local listSubtitle: TextLabel? = nil
local pages: { [string]: any } = {}
local searchPage: any = nil
local rowsOf: { [any]: { any } } = {}
local detail: any = {}
local home: any = {}

--------------------------------------------------------------------------------------------------------------
-- Helpers

-- The page a module lives on: its section, or its game's page ("game:Doors").
local function pageKeyOf(m: any): string
	return if m.game then "game:" .. m.game else m.category
end

-- The modules on a page.
local function modulesOn(key: string): { any }
	if key:sub(1, 5) == "game:" then
		local name = key:sub(6)
		local list = {}
		for _, m in Registry.modules do
			if m.game == name then
				table.insert(list, m)
			end
		end
		return list
	end
	return Registry.inCategory(key)
end

-- Every game with modules, the one you're in first.
local function gameNames(): { string }
	local names, here = {}, nil
	for _, m in Registry.modules do
		if m.game and not table.find(names, m.game) then
			table.insert(names, m.game)
			if Registry.here(m.games) then
				here = m.game
			end
		end
	end
	if here then
		table.remove(names, table.find(names, here) :: number)
		table.insert(names, 1, here)
	end
	return names
end

local function isHere(name: string): boolean
	for _, m in Registry.modules do
		if m.game == name and Registry.here(m.games) then
			return true
		end
	end
	return false
end

local function countOn(category: string): number
	local n = 0
	for _, m in modulesOn(category) do
		if m.enabled and m.toggleable then
			n += 1
		end
	end
	return n
end

local function menuModule(): any
	return Registry.byName.Menu
end

function Window.favourites(): { string }
	local m = menuModule()
	local list = m and m.data.favourites
	if type(list) == "table" then
		return list
	end
	return DEFAULT_FAVOURITES
end

local function isFavourite(name: string): boolean
	return table.find(Window.favourites(), name) ~= nil
end

local function setFavourite(name: string, on: boolean)
	local m = menuModule()
	if not m then
		return
	end
	local list = table.clone(Window.favourites())
	local at = table.find(list, name)
	if on and not at then
		table.insert(list, name)
	elseif not on and at then
		table.remove(list, at)
	end
	m.data.favourites = list
	Registry.Changed:Fire(m, "data", "favourites")
end

-- A cover that fades in over a pane, lets `swap` change what's under it, then fades away. A newer call takes
-- over an older one; the last always finishes, so the cover can't be left up.
local function crossfade(state: any, swap: () -> (), after: (() -> ())?)
	state.serial = (state.serial or 0) + 1
	local serial = state.serial
	local cover: Frame = state.cover
	if anim.reduced then
		swap()
		cover.Visible = false
		cover.BackgroundTransparency = 1
		if after then
			after()
		end
		return
	end
	cover.Visible = true
	anim.to(cover, { BackgroundTransparency = 0 }, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	task.delay(0.08, function()
		if serial ~= state.serial then
			return
		end
		swap()
		if after then
			after()
		end
		anim.to(cover, { BackgroundTransparency = 1 }, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
		task.delay(0.25, function()
			if serial == state.serial then
				cover.Visible = false
			end
		end)
	end)
end

local function coverFor(parent: Instance, zindex: number?): Frame
	return kit.new("Frame", {
		Name = "Cover",
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zindex or 20,
		Visible = false,
		Active = false,
		Parent = parent,
	})
end

-- Rises a frame a few pixels into place (after a crossfade swapped it in).
local function rise(frame: GuiObject, by: number?)
	if anim.reduced then
		return
	end
	local home = frame:GetAttribute("VeilHome")
	if typeof(home) ~= "UDim2" then
		home = frame.Position
		frame:SetAttribute("VeilHome", home)
	end
	frame.Position = (home :: UDim2) + UDim2.fromOffset(0, by or 10)
	anim.to(frame, { Position = home }, anim.slow())
end

local function iconButton(parent: Instance, icon: string, size: number?, onClick: () -> ()): (TextButton, TextLabel)
	local button = kit.new("TextButton", {
		Size = UDim2.fromOffset(size or 30, size or 30),
		BackgroundColor3 = Theme.surface2,
		BackgroundTransparency = 1,
		Parent = parent,
	}, { kit.corner(8) })
	local glyph = kit.icon(button, icon, 18, Theme.muted)
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	button.MouseEnter:Connect(function()
		anim.to(button, { BackgroundTransparency = 0 }, anim.fast())
		if not button:GetAttribute("Lit") then
			anim.to(glyph, { TextColor3 = Theme.text }, anim.fast())
		end
	end)
	button.MouseLeave:Connect(function()
		anim.to(button, { BackgroundTransparency = 1 }, anim.fast())
		if not button:GetAttribute("Lit") then
			anim.to(glyph, { TextColor3 = Theme.muted }, anim.fast())
		end
	end)
	controls.press(button)
	button.MouseButton1Click:Connect(onClick)
	return button, glyph
end

local function makeDraggable(handle: GuiObject)
	local dragging = false
	local start = Vector2.zero
	local origin = UDim2.new()
	maid:Give(handle.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			start = Vector2.new(input.Position.X, input.Position.Y)
			origin = (holder :: Frame).Position
		end
	end))
	maid:Give(UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and holder and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - start
			holder.Position = UDim2.new(origin.X.Scale, origin.X.Offset + delta.X, origin.Y.Scale, origin.Y.Offset + delta.Y)
			resting = holder.Position
		end
	end))
	maid:Give(UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))
end

local function fitScale()
	if not uiScale then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local fit = math.min((viewport.X - 40) / WIDTH, (viewport.Y - 40) / HEIGHT, 1)
	uiScale.Scale = math.max(0.5, fit * Window.scale)
end

local function sectionLabel(parent: Instance, text: string, order: number?, height: number?): Frame
	local frame = kit.new("Frame", {
		Name = "Section",
		LayoutOrder = order or 0,
		Size = UDim2.new(1, 0, 0, height or 26),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	kit.new("TextLabel", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -5),
		Size = UDim2.new(1, -24, 0, 15),
		Text = text,
		TextSize = 12,
		TextColor3 = Theme.faint,
		FontFace = Theme.fonts.medium,
		Parent = frame,
	})
	return frame
end

--------------------------------------------------------------------------------------------------------------
-- Module settings (the right pane's body)

local function buildSettings(m: any, body: Frame, controlsById: { [string]: any })
	local order = 0
	local pending: { any } = {}
	local function flushActions()
		if #pending > 0 then
			-- Two buttons a row at most, so labels have room.
			local i = 1
			while i <= #pending do
				local chunk = { pending[i], pending[i + 1] }
				order += 1
				controls.buttons(body, order, chunk, function(setting)
					if setting.run then
						local ok, err = pcall(setting.run, m)
						if not ok then
							Registry.notify(m.name, tostring(err):gsub("^.-:%d+: ", ""), "bad")
						end
					end
				end)
				i += 2
			end
			pending = {}
		end
	end
	if m.toggleable then
		order += 1
		controlsById["__key"] = controls.keyRow(body, order, "Keybind", m.key, function(key: string)
			m:SetKey(key)
		end)
	end
	for _, setting in m.settings do
		if setting.kind == "hidden" then
			continue
		end
		if setting.kind == "header" then
			flushActions()
			order += 1
			-- A section divider: small capitals, then a hairline to the edge.
			local header = kit.new("Frame", {
				Name = "Header",
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundTransparency = 1,
				Parent = body,
			})
			local caps = setting.label
			local width = kit.textWidth(caps, 13, true)
			kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 1, -2),
				Size = UDim2.fromOffset(width + 4, 17),
				Text = caps,
				TextSize = 13,
				TextColor3 = Theme.text,
				FontFace = Theme.fonts.semibold,
				Parent = header,
			})
			kit.new("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, width + 10, 1, -9),
				Size = UDim2.new(1, -(width + 10), 0, 1),
				BackgroundColor3 = Theme.line,
				BackgroundTransparency = Theme.lineAlpha,
				Parent = header,
			})
			continue
		end
		if setting.kind == "action" then
			table.insert(pending, setting)
			continue
		end
		flushActions()
		order += 1
		local value = m:Get(setting.id)
		local function set(v: any)
			m:Set(setting.id, v)
		end
		local control: any = nil
		if setting.kind == "toggle" then
			control = controls.toggleRow(body, order, setting.label, value, set)
		elseif setting.kind == "slider" then
			control = controls.slider(body, order, setting, value, set)
		elseif setting.kind == "choice" then
			control = controls.choice(body, order, setting, value, set)
		elseif setting.kind == "players" then
			control = controls.dropdown(body, order, { label = setting.label, options = controls.playerNames }, value, set)
		elseif setting.kind == "playerlist" then
			control = controls.playerList(body, order, m, setting, value, set)
		elseif setting.kind == "color" then
			control = controls.swatches(body, order, setting, value, set)
		elseif setting.kind == "key" then
			control = controls.keyRow(body, order, setting.label, value, set)
		elseif setting.kind == "text" then
			control = controls.textRow(body, order, setting, value, set)
		end
		if control then
			controlsById[setting.id] = control
			control.Instance:SetAttribute("SettingId", setting.id)
			-- A control that shows other settings too (the player list's spectate eye) hears their changes.
			for _, other in setting.watch or {} do
				controlsById[other] = control
			end
		end
		if setting.hint and control then
			controls.hint(control.Instance, setting.label, setting.hint)
		end
	end
	flushActions()

	-- Put this module's settings back to how they started.
	local resettable = false
	for _, setting in m.settings do
		if setting.kind ~= "action" and setting.kind ~= "header" and setting.kind ~= "playerlist" then
			resettable = true
		end
	end
	if resettable then
		order += 1
		local foot = kit.new("Frame", { Name = "Foot", LayoutOrder = order, Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Parent = body })
		local reset = kit.new("TextButton", {
			Name = "Reset",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 0, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 24),
			BackgroundTransparency = 1,
			Text = "Reset to defaults",
			TextSize = 12,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.medium,
			Parent = foot,
		})
		reset.MouseEnter:Connect(function()
			anim.to(reset, { TextColor3 = Theme.text }, anim.fast())
		end)
		reset.MouseLeave:Connect(function()
			anim.to(reset, { TextColor3 = Theme.faint }, anim.fast())
		end)
		reset.MouseButton1Click:Connect(function()
			for _, setting in m.settings do
				if setting.kind ~= "action" and setting.kind ~= "header" then
					m:Set(setting.id, setting.default)
				end
			end
			m:SetKey(m.defaultKey)
			Registry.notify(m.name, "Back to its defaults.")
		end)
	end
end

--------------------------------------------------------------------------------------------------------------
-- Module rows (the middle pane)

local showModule: (any, boolean?) -> ()
local staggerDetail: () -> ()
local pendingFocus: string? = nil

local function moduleRow(m: any, parent: Instance, order: number, sub: string?, focus: string?): any
	local row = kit.new("TextButton", {
		Name = m.name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, if sub then ROW + 6 else ROW),
		BackgroundColor3 = Theme.surface2,
		BackgroundTransparency = 1,
		Parent = parent,
	}, { kit.corner(9) })
	local stroke = kit.stroke(1)
	stroke.Parent = row
	local bar = kit.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 0),
		Parent = row,
	}, { kit.round() })
	Theme.bindAccent(bar, "BackgroundColor3")
	-- Everything but the background and the bar: slides in when the list appears.
	local inner = kit.new("Frame", { Name = "Inner", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = row })

	local icon = kit.icon(inner, m.icon or "cube", 18, Theme.faint)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 13, 0.5, 0)
	local title = kit.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(41, if sub then 6 else 0),
		Size = UDim2.new(1, -120, if sub then 0 else 1, if sub then 18 else 0),
		Text = m.name,
		TextSize = 13.5,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.medium,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = inner,
	})
	if sub then
		kit.new("TextLabel", {
			Name = "Sub",
			Position = UDim2.fromOffset(41, 24),
			Size = UDim2.new(1, -120, 0, 14),
			Text = sub,
			TextSize = 11,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.regular,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = inner,
		})
	end

	local right = kit.new("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(100, 22),
		BackgroundTransparency = 1,
		Parent = inner,
	}, { kit.list(8, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	local keyLabel = kit.new("TextLabel", {
		Name = "Key",
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 18),
		FontFace = Theme.fonts.mono,
		TextSize = 10.5,
		TextColor3 = Theme.faint,
		Parent = right,
	})
	local switch: any = nil
	if m.toggleable then
		switch = controls.switch(right, m.enabled, function(on: boolean)
			m:SetEnabled(on)
		end)
		switch.Instance.LayoutOrder = 2
	end

	local api = { module = m, Instance = row, selected = false, hovering = false }

	-- Entrance: slide in from the right and fade, `delay` seconds from now.
	local entrance = 0
	function api.appear(delay: number)
		if anim.reduced then
			return
		end
		entrance += 1
		local mine = entrance
		anim.hide(inner)
		inner.Position = UDim2.fromOffset(16, 0)
		task.delay(delay, function()
			if mine == entrance and row.Parent then
				anim.fade(inner, true, anim.ease())
				anim.to(inner, { Position = UDim2.new() }, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out))
			end
		end)
	end

	function api.paint(instant: boolean?)
		local info = if instant then anim.instant() else anim.fast()
		local on = m.enabled and m.toggleable
		anim.to(row, { BackgroundTransparency = if api.selected then 0 elseif api.hovering then 0.55 else 1 }, info)
		anim.to(stroke, { Transparency = if api.selected then Theme.lineAlpha else 1 }, info)
		anim.to(bar, { Size = UDim2.fromOffset(3, if api.selected then 16 else 0) }, if instant then info else anim.ease())
		anim.to(icon, { TextColor3 = if on then Theme.accent elseif api.selected then Theme.muted else Theme.faint }, info)
		anim.to(title, { TextColor3 = if on or api.selected then Theme.text else Theme.muted }, info)
		keyLabel.Text = if m.key ~= "None" then util.keyName(m.key) else ""
		keyLabel.Visible = m.toggleable and m.key ~= "None"
		if switch then
			switch.Set(m.enabled, instant)
		end
	end
	-- A quick pulse of the row when the module is switched.
	function api.pulse()
		local flash = kit.new("Frame", {
			Name = "Pulse",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.accent,
			BackgroundTransparency = 0.88,
			ZIndex = 0,
			Parent = row,
		}, { kit.corner(9) })
		anim.to(flash, { BackgroundTransparency = 1 }, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
		task.delay(0.62, function()
			flash:Destroy()
		end)
	end
	function api.setSelected(on: boolean, instant: boolean?)
		if api.selected ~= on then
			api.selected = on
			api.paint(instant)
		end
	end
	api.paint(true)

	row.MouseButton1Click:Connect(function()
		pendingFocus = focus
		showModule(m, true)
	end)
	row.MouseButton2Click:Connect(function()
		if m.toggleable then
			m:Toggle()
		end
	end)
	row.MouseEnter:Connect(function()
		api.hovering = true
		api.paint()
		anim.to(icon, { Position = UDim2.new(0, 16, 0.5, 0) }, anim.ease())
	end)
	row.MouseLeave:Connect(function()
		api.hovering = false
		api.paint()
		anim.to(icon, { Position = UDim2.new(0, 13, 0.5, 0) }, anim.ease())
	end)

	local list = rowsOf[m]
	if not list then
		list = {}
		rowsOf[m] = list
	end
	table.insert(list, api)
	row.Destroying:Connect(function()
		local at = table.find(list, api)
		if at then
			table.remove(list, at)
		end
	end)
	return api
end

local function eachRow(m: any, fn: (any) -> ())
	local list: { any } = rowsOf[m] or {}
	for _, r in list do
		fn(r)
	end
end

local function groupOf(m: any): string?
	return if m.game then nil else m.group
end

-- A page's modules in menu order, each group kept together (in the order groups first appear).
local function modulesOf(key: string): { any }
	local groups: { string } = {}
	local members: { [string]: { any } } = {}
	for _, m in modulesOn(key) do
		local g = groupOf(m) or ""
		if not members[g] then
			members[g] = {}
			table.insert(groups, g)
		end
		table.insert(members[g], m)
	end
	local out = {}
	for _, g in groups do
		for _, m in members[g] do
			table.insert(out, m)
		end
	end
	return out
end

local function buildListPage(category: string): any
	local frame = kit.new("ScrollingFrame", {
		Name = if category:sub(1, 5) == "game:" then category:sub(6) else category,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ScrollBarThickness = 2,
		Parent = listHolder,
	}, { kit.pad(10, 10, 2, 14), kit.list(2) })
	local page = { frame = frame, rows = {}, modules = {} }
	local lastGroup: string? = nil
	local order = 0
	for _, m in modulesOf(category) do
		local group = groupOf(m)
		if group and group ~= lastGroup then
			order += 1
			sectionLabel(frame, group, order, if lastGroup == nil then 22 else 30)
			lastGroup = group
		end
		order += 1
		table.insert(page.rows, moduleRow(m, frame, order))
		table.insert(page.modules, m)
	end
	if #page.modules == 0 then
		kit.new("TextLabel", {
			Size = UDim2.new(1, 0, 0, 80),
			Text = "Nothing here yet.",
			TextColor3 = Theme.faint,
			TextSize = 12.5,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = frame,
		})
	end
	return page
end

--------------------------------------------------------------------------------------------------------------
-- The module page (the right pane)

local function refreshDetailHeader()
	local m = shown
	if not m or not detail.title then
		return
	end
	detail.icon.Text = m.icon or "cube"
	detail.icon.TextColor3 = if m.enabled and m.toggleable then Theme.accent else Theme.muted
	detail.title.Text = m.name
	detail.description.Text = m.description or ""
	detail.switch.Instance.Visible = m.toggleable
	detail.switch.Set(m.enabled, true)
	local fav = isFavourite(m.name)
	detail.star:SetAttribute("Lit", fav)
	detail.starGlyph.TextColor3 = if fav then Theme.accent else Theme.muted
	detail.star.Visible = m.toggleable
end

local function bodyFor(m: any): any
	local b = detail.bodies[m]
	if b then
		return b
	end
	local frame = kit.new("Frame", {
		Name = m.name,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Parent = detail.scroll,
	}, { kit.pad(20, 20, 14, 20), kit.list(9) })
	b = { frame = frame, controls = {} :: { [string]: any } }
	buildSettings(m, frame, b.controls)
	if #m.settings == 0 and not m.toggleable then
		kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Text = "Nothing to set up.", TextColor3 = Theme.faint, TextSize = 12.5, Parent = frame })
	end
	detail.bodies[m] = b
	return b
end

-- Shows a module on the right. `focus` scrolls to one of its settings (a search hit).
local function present(m: any, focus: string?)
	for other, b in detail.bodies do
		b.frame.Visible = other == m
	end
	local b = bodyFor(m)
	b.frame.Visible = true
	refreshDetailHeader()
	detail.scroll.CanvasPosition = Vector2.zero
	if focus then
		task.defer(function()
			for _, child in b.frame:GetChildren() do
				if child:IsA("GuiObject") and child:GetAttribute("SettingId") == focus then
					local y = child.AbsolutePosition.Y - b.frame.AbsolutePosition.Y
					local scale = if uiScale then uiScale.Scale else 1
					detail.scroll.CanvasPosition = Vector2.new(0, math.max(0, y / scale - 20))
					-- A brief glow on the row you searched for.
					local glow = kit.new("Frame", {
						Name = "Glow",
						Position = UDim2.fromOffset(-8, -4),
						Size = UDim2.new(1, 16, 1, 8),
						BackgroundColor3 = Theme.text,
						BackgroundTransparency = 0.9,
						ZIndex = 0,
						Parent = child,
					}, { kit.corner(8) })
					anim.to(glow, { BackgroundTransparency = 1 }, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
					task.delay(1.5, function()
						glow:Destroy()
					end)
				end
			end
		end)
	end
end

showModule = function(m: any, animate: boolean?)
	if not m then
		return
	end
	local focus = pendingFocus
	pendingFocus = nil
	if current ~= "Search" then
		selected[pageKeyOf(m)] = m
	end
	local before = shown
	shown = m
	for mod, list in rowsOf do
		for _, r in list do
			r.setSelected(mod == m)
		end
	end
	if before == m and not focus then
		return
	end
	if not animate or before == nil then
		present(m, focus)
		return
	end
	crossfade(detail.fade, function()
		present(m, focus)
	end, function()
		rise(detail.content, 8)
		staggerDetail()
	end)
end

--------------------------------------------------------------------------------------------------------------
-- Pages: Home, a section, Settings, Search

local function refreshListHeader()
	if not listTitle or not listSubtitle then
		return
	end
	listSubtitle.Text = ""
	if current == "Search" then
		listTitle.Text = "Search"
		return
	end
	listTitle.Text = if current:sub(1, 5) == "game:" then current:sub(6) else current
end

local function refreshCounts()
	for category, item in navItems do
		if item.badge then
			local n = countOn(category)
			item.badge.Text = tostring(n)
			anim.to(item.badge, { TextTransparency = if n > 0 then 0 else 1 }, anim.fast())
		end
	end
end

local function paintNav()
	-- The highlight springs to the new row (the sidebar's RenderStepped follows it there).
	Window.navTweenUntil = os.clock() + 0.45
	Window.navGoal = nil
	for category, it in navItems do
		local chosen = category == current
		anim.to(it.label, { TextColor3 = if chosen then Theme.text else Theme.muted }, anim.fast())
		anim.to(it.icon, { TextColor3 = if chosen then Theme.text else Theme.faint }, anim.fast())
	end
	if userChip then
		local chosen = current == "Settings"
		anim.to(userChip.frame, { BackgroundTransparency = if chosen then 0 else 1 }, anim.fast())
		anim.to(userChip.stroke, { Transparency = if chosen then Theme.lineAlpha else 1 }, anim.fast())
		anim.to(userChip.gear, { TextColor3 = if chosen then Theme.text else Theme.faint }, anim.fast())
	end
end

local viewFade: any = {}
local listFade: any = {}

-- The list's rows cascade in, one after another.
local function staggerList()
	local page = if current == "Search" then searchPage else pages[current]
	if not page or not page.rows then
		return
	end
	for i, r in page.rows do
		if i > 16 then
			break
		end
		r.appear(0.018 * i)
	end
end

-- A module page's settings cascade in too.
staggerDetail = function()
	if anim.reduced or not shown then
		return
	end
	local b = detail.bodies[shown]
	if not b then
		return
	end
	local list = {}
	for _, child in b.frame:GetChildren() do
		if child:IsA("GuiObject") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(x, y)
		return x.LayoutOrder < y.LayoutOrder
	end)
	for i, child in list do
		if i > 14 then
			break
		end
		anim.hide(child)
		task.delay(0.02 * i, function()
			if child.Parent then
				anim.fade(child, true, anim.ease())
			end
		end)
	end
end

-- Applies `current` to the panes (what a crossfade swaps in).
local function applyPage()
	local isHome = current == "Home"
	if homeView then
		homeView.Visible = isHome
	end
	if browseView then
		browseView.Visible = not isHome
	end
	if isHome then
		if home.refresh then
			home.refresh()
		end
		return
	end
	for key, page in pages do
		page.frame.Visible = key == current
	end
	if searchPage then
		searchPage.frame.Visible = current == "Search"
	end
	refreshListHeader()
	local page = if current == "Search" then searchPage else pages[current]
	if page then
		page.frame.CanvasPosition = Vector2.zero
	end
	if current ~= "Search" then
		local m = selected[current]
		if not m and page then
			m = page.modules[1]
		end
		if m then
			showModule(m, false)
		end
	end
end

local function go(name: string, animate: boolean?)
	controls.closePopover()
	local before = current
	if name == before then
		return
	end
	current = name
	paintNav()
	if not animate then
		viewFade.serial = (viewFade.serial or 0) + 1
		listFade.serial = (listFade.serial or 0) + 1
		for _, state in { viewFade, listFade } do
			if state.cover then
				state.cover.Visible = false
				state.cover.BackgroundTransparency = 1
			end
		end
		applyPage()
		return
	end
	-- Home and the sections swap the whole content; section to section swaps the two panes.
	local whole = before == "Home" or name == "Home"
	crossfade(if whole then viewFade else listFade, applyPage, function()
		if name == "Home" then
			if homeView then
				rise(homeView, 10)
			end
		elseif listHolder then
			rise(listHolder, 10)
			rise(detail.content, 10)
			staggerList()
			staggerDetail()
		end
	end)
end

function Window.openModule(m: any)
	if not m then
		return
	end
	if searchBox and searchBox.Text ~= "" then
		searchBox.Text = ""
	end
	local key = pageKeyOf(m)
	selected[key] = m
	if m.game and Window.expandGames then
		Window.expandGames(true)
	end
	if current ~= key then
		go(key, true)
	else
		showModule(m, true)
	end
	if not Window.visible then
		Window.setVisible(true)
	end
end

--------------------------------------------------------------------------------------------------------------
-- Search: every module, by name, section, settings and description.

local function words(text: string): { string }
	local list = {}
	for word in text:gmatch("%S+") do
		table.insert(list, word)
	end
	return list
end

local function score(m: any, q: string): (number, string?)
	local name = m.name:lower()
	if name == q then
		return 200
	end
	if name:sub(1, #q) == q then
		return 120
	end
	for _, word in words(name) do
		if word:sub(1, #q) == q then
			return 100
		end
	end
	if name:find(q, 1, true) then
		return 90
	end
	if m.game and m.game:lower():find(q, 1, true) then
		return 80
	end
	if (m.group or ""):lower():find(q, 1, true) or m.category:lower():find(q, 1, true) then
		return 60
	end
	for _, setting in m.settings do
		if setting.label and setting.kind ~= "header" and setting.label:lower():find(q, 1, true) then
			return 55, setting.id
		end
	end
	for _, setting in m.settings do
		if setting.kind == "color" then
			for _, entry in controls.colors do
				if entry.name:lower():sub(1, #q) == q then
					return 50, setting.id
				end
			end
		end
		if type(setting.options) == "table" then
			for _, option in setting.options do
				if type(option) == "string" and option:lower():find(q, 1, true) then
					return 50, setting.id
				end
			end
		end
	end
	if (m.description or ""):lower():find(q, 1, true) then
		return 40
	end
	-- Several words: each has to appear somewhere.
	local hay = (m.name .. " " .. (m.description or "") .. " " .. m.category .. " " .. (m.group or "") .. " " .. (m.game or "")):lower()
	for _, setting in m.settings do
		hay ..= " " .. string.lower(setting.label or "")
	end
	local all = #words(q) > 1
	for _, word in words(q) do
		if not hay:find(word, 1, true) then
			all = false
		end
	end
	return if all then 30 else 0
end

local function labelOf(m: any, id: string?): string
	local where = m.game or m.category
	if id then
		for _, setting in m.settings do
			if setting.id == id then
				return `{where} · {setting.label}`
			end
		end
	end
	return if m.group and not m.game then `{where} · {m.group}` else where
end

local function runSearch(raw: string)
	local query = raw:lower():gsub("^%s+", ""):gsub("%s+$", "")
	if query == "" then
		if current == "Search" then
			go(searchBack, true)
		end
		return
	end
	-- Fresh rows each time (at most MAX_HITS of them).
	for _, child in searchPage.frame:GetChildren() do
		if child:IsA("GuiObject") and child ~= searchPage.empty then
			child:Destroy()
		end
	end
	local hits = {}
	for i, m in Registry.modules do
		local s, focus = score(m, query)
		if s > 0 then
			table.insert(hits, { m = m, score = s, order = i, focus = focus })
		end
	end
	table.sort(hits, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.order < b.order
	end)
	-- Building a row is a few dozen instances: a one-letter search matched nearly everything and built them all.
	local MAX_HITS = 40
	for i = #hits, MAX_HITS + 1, -1 do
		hits[i] = nil
	end
	searchPage.results = hits
	for i, hit in hits do
		local r = moduleRow(hit.m, searchPage.frame, i, labelOf(hit.m, hit.focus), hit.focus)
		r.setSelected(hit.m == shown, true)
	end
	searchPage.empty.Visible = #hits == 0
	if current ~= "Search" then
		searchBack = current
		go("Search", true)
	else
		refreshListHeader()
	end
	-- The best match goes on the right straight away.
	if hits[1] then
		pendingFocus = hits[1].focus
		showModule(hits[1].m, true)
	end
end

--------------------------------------------------------------------------------------------------------------
-- Building: the sidebar

local navOrder = 0
-- One row of the sidebar. `child` rows (a game under Games) are a little smaller and use a dot for an icon.
local function navItem(nav: Instance, key: string, label: string, onClick: () -> (), child: boolean?): any
	navOrder += 1
	local item = kit.new("TextButton", {
		Name = label,
		LayoutOrder = navOrder,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if child then NAV_ROW - 2 else NAV_ROW),
		ZIndex = 2,
		Parent = nav,
	})
	local icon: TextLabel
	if child then
		icon = kit.new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 20, 0.5, 0),
			Size = UDim2.fromOffset(18, 18),
			Text = "●",
			TextSize = if isHere(label) then 9 else 6,
			TextColor3 = Theme.faint,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 2,
			Parent = item,
		})
	else
		icon = kit.icon(item, SECTION_ICONS[key] or "cube", 18, Theme.faint)
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 11, 0.5, 0)
		icon.ZIndex = 2
	end
	local text = kit.new("TextLabel", {
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -70, 1, 0),
		Text = label,
		TextSize = if child then 13 else 13.5,
		TextColor3 = Theme.muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 2,
		Parent = item,
	})
	local badge = kit.new("TextLabel", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(20, 18),
		Text = "0",
		TextSize = 11,
		FontFace = Theme.fonts.mono,
		TextColor3 = Theme.muted,
		TextTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = 2,
		Parent = item,
	})
	local entry = { frame = item, label = text, icon = icon, badge = if key == "Home" or key == "Games" then nil else badge, key = key }
	if key == "Home" or key == "Games" then
		badge.Visible = false
	end
	navItems[key] = entry
	item.MouseEnter:Connect(function()
		if current ~= key then
			anim.to(text, { TextColor3 = Theme.text }, anim.fast())
			anim.to(icon, { Position = icon.Position + UDim2.fromOffset(2, 0) }, anim.ease())
		end
	end)
	item.MouseLeave:Connect(function()
		if current ~= key then
			anim.to(text, { TextColor3 = Theme.muted }, anim.fast())
		end
		anim.to(icon, { Position = if child then UDim2.new(0, 20, 0.5, 0) else UDim2.new(0, 11, 0.5, 0) }, anim.ease())
	end)
	item.MouseButton1Click:Connect(onClick)
	return entry
end

-- A little space between groups of sections, with a hairline.
local function navGap(nav: Instance)
	navOrder += 1
	local gap = kit.new("Frame", { Name = "Gap", LayoutOrder = navOrder, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 13), Parent = nav })
	kit.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 11, 0.5, 0),
		Size = UDim2.new(1, -22, 0, 1),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = gap,
	})
end

local function buildSidebar(parent: Instance)
	local side = kit.new("Frame", {
		Name = "Sidebar",
		BackgroundColor3 = Theme.bg2,
		Size = UDim2.new(0, SIDEBAR, 1, 0),
		Parent = parent,
	}, { kit.corner(Theme.radius) })
	-- Square off the sidebar's right side (only the window's outer corners are round).
	kit.new("Frame", {
		Name = "Square",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, Theme.radius, 1, 0),
		BackgroundColor3 = Theme.bg2,
		Parent = side,
	})
	kit.new("Frame", {
		Name = "Divider",
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = side,
	})

	-- Brand: Veil's logo and the name.
	local brand = kit.new("Frame", {
		Name = "Brand",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 58),
		Parent = side,
	})
	local logo = kit.logo(brand, 20)
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.new(0, 18, 0.5, 0)
	kit.new("TextLabel", {
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -46, 1, 0),
		RichText = true,
		Text = `Veil <font color="{Theme.hex(Theme.faint)}" weight="500">Menu</font>`,
		TextSize = 16,
		FontFace = Theme.fonts.bold,
		Parent = brand,
	})
	makeDraggable(brand)

	-- Search, with a clear button once there's text. Enter opens the best match; Escape clears.
	local search = kit.new("Frame", {
		Name = "Search",
		Position = UDim2.fromOffset(12, 58),
		Size = UDim2.new(1, -24, 0, 34),
		BackgroundColor3 = Theme.bg,
		Parent = side,
	}, { kit.corner(9) })
	local searchStroke = kit.stroke()
	searchStroke.Parent = search
	local glass = kit.icon(search, "magnifying-glass", 16, Theme.faint)
	glass.AnchorPoint = Vector2.new(0, 0.5)
	glass.Position = UDim2.new(0, 10, 0.5, 0)
	local box = kit.new("TextBox", {
		Name = "Box",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(34, 0),
		Size = UDim2.new(1, -62, 1, 0),
		PlaceholderText = "Search",
		Text = "",
		TextSize = 13,
		FontFace = Theme.fonts.regular,
		ClearTextOnFocus = false,
		Parent = search,
	})
	searchBox = box
	local clear, _ = iconButton(search, "x", 22, function()
		box.Text = ""
	end)
	clear.AnchorPoint = Vector2.new(1, 0.5)
	clear.Position = UDim2.new(1, -6, 0.5, 0)
	clear.Visible = false
	box.Focused:Connect(function()
		anim.to(searchStroke, { Transparency = 0.7 }, anim.fast())
		anim.to(glass, { TextColor3 = Theme.text }, anim.fast())
	end)
	box.FocusLost:Connect(function(enter: boolean)
		anim.to(searchStroke, { Transparency = Theme.lineAlpha }, anim.fast())
		anim.to(glass, { TextColor3 = Theme.faint }, anim.fast())
		if enter and searchPage and searchPage.results[1] then
			Window.openModule(searchPage.results[1].m)
		end
	end)
	maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.Escape and box:IsFocused() then
			box.Text = ""
			box:ReleaseFocus()
		end
	end))
	-- Debounced a touch: typing fast doesn't rebuild the results for every letter.
	local typed = 0
	box:GetPropertyChangedSignal("Text"):Connect(function()
		clear.Visible = box.Text ~= ""
		typed += 1
		local mine = typed
		if box.Text == "" then
			runSearch("")
			return
		end
		task.delay(0.12, function()
			if mine == typed then
				runSearch(box.Text)
			end
		end)
	end)

	-- Sections in their groups, with a highlight that slides between them. Games opens into its games.
	local track = kit.new("Frame", {
		Name = "Track",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 102),
		Size = UDim2.new(1, -20, 1, -102 - 64),
		ClipsDescendants = true,
		ZIndex = 1,
		Parent = side,
	})
	local nav = kit.new("ScrollingFrame", {
		Name = "Nav",
		Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 0,
		ZIndex = 2,
		Parent = track,
	}, { kit.list(2) })
	local highlight = kit.new("Frame", {
		Name = "Indicator",
		Size = UDim2.new(1, 0, 0, NAV_ROW),
		BackgroundColor3 = Theme.surface2,
		Visible = false,
		ZIndex = 1,
		Parent = track,
	}, { kit.corner(9), kit.stroke() })
	local tick = kit.new("Frame", {
		Name = "Tick",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.fromOffset(3, 14),
		Parent = highlight,
	}, { kit.round() })
	Theme.bindAccent(tick, "BackgroundColor3")
	indicator = highlight

	local function open(key: string)
		return function()
			if box.Text ~= "" then
				searchBack = key
				box.Text = ""
			end
			go(key, true)
		end
	end
	for g, group in Registry.sidebar do
		if g > 1 then
			navGap(nav)
		end
		for _, category in group.items do
			if category == "Games" then
				continue
			end
			navItem(nav, category, category, open(category))
		end
	end

	-- Games: a row that opens a list of the games underneath it.
	local gamesOpen = false
	local games = gameNames()
	local gamesEntry: any = nil
	local chevron: TextLabel? = nil
	navOrder += 1
	local holderOrder = navOrder + 1
	local children = kit.new("Frame", {
		Name = "GamesList",
		LayoutOrder = holderOrder + 1,
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, 0, 0, 0),
		Parent = nav,
	}, { kit.list(2) })
	local function setGames(on: boolean)
		gamesOpen = on
		local height = if on then #games * NAV_ROW else 0
		anim.to(children, { Size = UDim2.new(1, 0, 0, height) }, TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out))
		if chevron then
			anim.to(chevron, { Rotation = if on then 180 else 0 }, anim.ease())
		end
		-- The games ease in one after another.
		if on then
			for i, child in children:GetChildren() do
				if child:IsA("GuiObject") then
					anim.hide(child)
					task.delay(0.03 * i, function()
						anim.fade(child, true, anim.ease())
					end)
				end
			end
		end
	end
	Window.expandGames = function(on: boolean)
		if on ~= gamesOpen then
			setGames(on)
		end
	end
	gamesEntry = navItem(nav, "Games", "Games", function()
		setGames(not gamesOpen)
	end)
	gamesEntry.frame.LayoutOrder = holderOrder
	local arrow = kit.icon(gamesEntry.frame, "chevron-small-down", 16, Theme.faint)
	arrow.AnchorPoint = Vector2.new(1, 0.5)
	arrow.Position = UDim2.new(1, -8, 0.5, 0)
	arrow.ZIndex = 2
	chevron = arrow
	for _, name in games do
		local entry = navItem(children, "game:" .. name, name, open("game:" .. name), true)
		local _ = entry
	end

	-- Where the highlight goes: over the chosen row, wherever the list has scrolled or opened to.
	local lastHeight = -1
	maid:Give(RunService.RenderStepped:Connect(function()
		if not Window.visible then
			return
		end
		local item = navItems[current]
		local visible = item ~= nil and current ~= "Settings" and item.frame.AbsoluteSize.Y > 0
		if item and visible then
			-- Hidden inside the closed Games list: no highlight.
			local top = item.frame.AbsolutePosition.Y
			local box = track.AbsolutePosition.Y
			local scale = if uiScale then uiScale.Scale else 1
			local y = (top - box) / scale
			local clipped = item.key:sub(1, 5) == "game:" and (children.AbsoluteSize.Y < (item.frame.AbsolutePosition.Y - children.AbsolutePosition.Y + item.frame.AbsoluteSize.Y * 0.6))
			visible = not clipped
			local goal = UDim2.fromOffset(0, y)
			local height = item.frame.AbsoluteSize.Y / scale
			if height ~= lastHeight then
				lastHeight = height
				highlight.Size = UDim2.new(1, 0, 0, height)
			end
			if os.clock() > (Window.navTweenUntil or 0) then
				if highlight.Position ~= goal then
					highlight.Position = goal
				end
			elseif Window.navGoal ~= goal then
				Window.navGoal = goal
				anim.to(highlight, { Position = goal }, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0))
			end
		end
		if visible ~= highlight.Visible then
			highlight.Visible = visible
		end
	end))

	-- You, at the bottom: opens Settings.
	local chip = kit.new("TextButton", {
		Name = "You",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Size = UDim2.new(1, -20, 0, 46),
		BackgroundColor3 = Theme.surface2,
		BackgroundTransparency = 1,
		Parent = side,
	}, { kit.corner(10) })
	local chipStroke = kit.stroke(1)
	chipStroke.Parent = chip
	kit.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.raised,
		BackgroundTransparency = 0,
		Image = `rbxthumb://type=AvatarHeadShot&id={util.player.UserId}&w=48&h=48`,
		Parent = chip,
	}, { kit.round() })
	kit.new("TextLabel", {
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -80, 1, 0),
		Text = util.player.DisplayName,
		TextSize = 13,
		FontFace = Theme.fonts.semibold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = chip,
	})
	local gear = kit.icon(chip, "gear", 18, Theme.faint)
	gear.AnchorPoint = Vector2.new(1, 0.5)
	gear.Position = UDim2.new(1, -10, 0.5, 0)
	userChip = { frame = chip, stroke = chipStroke, gear = gear }
	chip.MouseEnter:Connect(function()
		if current ~= "Settings" then
			anim.to(chip, { BackgroundTransparency = 0.5 }, anim.fast())
		end
	end)
	chip.MouseLeave:Connect(function()
		if current ~= "Settings" then
			anim.to(chip, { BackgroundTransparency = 1 }, anim.fast())
		end
	end)
	chip.MouseButton1Click:Connect(function()
		if box.Text ~= "" then
			searchBack = Registry.settingsCategory
			box.Text = ""
		end
		go(Registry.settingsCategory, true)
	end)
end

--------------------------------------------------------------------------------------------------------------
-- Building: the two browse panes

local function buildBrowse(content: Instance)
	local view = kit.new("Frame", {
		Name = "Browse",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = content,
	})
	browseView = view

	-- The list.
	local listPane = kit.new("Frame", {
		Name = "ListPane",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, LIST, 1, 0),
		ClipsDescendants = true,
		Parent = view,
	})
	local header = kit.new("Frame", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), Parent = listPane })
	makeDraggable(header)
	listTitle = kit.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(20, 21),
		Size = UDim2.new(1, -40, 0, 24),
		TextSize = 19,
		FontFace = Theme.fonts.bold,
		Parent = header,
	})
	listSubtitle = kit.new("TextLabel", {
		Name = "Subtitle",
		Position = UDim2.fromOffset(20, 38),
		Size = UDim2.new(1, -40, 0, 16),
		TextSize = 12,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		Parent = header,
	})
	local holderFrame = kit.new("Frame", {
		Name = "Lists",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 62),
		Size = UDim2.new(1, 0, 1, -62),
		Parent = listPane,
	})
	listHolder = holderFrame
	kit.new("Frame", {
		Name = "Divider",
		Position = UDim2.fromOffset(LIST, 0),
		Size = UDim2.new(0, 1, 1, 0),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = view,
	})

	-- The module page.
	local detailPane = kit.new("Frame", {
		Name = "Detail",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(LIST + 1, 0),
		Size = UDim2.new(1, -LIST - 1, 1, 0),
		ClipsDescendants = true,
		Parent = view,
	})
	local detailContent = kit.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = detailPane,
	})
	detail.content = detailContent
	local top = kit.new("Frame", { Name = "Top", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 96), Parent = detailContent })
	makeDraggable(top)
	detail.icon = kit.icon(top, "cube", 22, Theme.muted)
	detail.icon.Position = UDim2.fromOffset(19, 23)
	detail.title = kit.new("TextLabel", {
		Position = UDim2.fromOffset(50, 22),
		Size = UDim2.new(1, -190, 0, 24),
		TextSize = 20,
		FontFace = Theme.fonts.bold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = top,
	})
	detail.description = kit.new("TextLabel", {
		Position = UDim2.fromOffset(20, 56),
		Size = UDim2.new(1, -40, 0, 32),
		TextSize = 12.5,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = top,
	})
	local actions = kit.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -54, 0, 20),
		Size = UDim2.fromOffset(90, 28),
		BackgroundTransparency = 1,
		Parent = top,
	}, { kit.list(10, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	local star, starGlyph = iconButton(actions, "star", 28, function()
		if shown then
			setFavourite(shown.name, not isFavourite(shown.name))
			refreshDetailHeader()
		end
	end)
	star.LayoutOrder = 1
	detail.star, detail.starGlyph = star, starGlyph
	detail.switch = controls.switch(actions, false, function(on: boolean)
		if shown then
			shown:SetEnabled(on)
		end
	end)
	detail.switch.Instance.LayoutOrder = 2
	kit.new("Frame", {
		Name = "Rule",
		Position = UDim2.new(0, 20, 0, 95),
		Size = UDim2.new(1, -40, 0, 1),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = detailContent,
	})
	detail.scroll = kit.new("ScrollingFrame", {
		Name = "Settings",
		Position = UDim2.fromOffset(0, 96),
		Size = UDim2.new(1, 0, 1, -96),
		ScrollBarThickness = 2,
		Parent = detailContent,
	})
	detail.bodies = {}
	detail.fade = { cover = coverFor(detailPane) }

	listFade.cover = coverFor(view, 30)

	for _, category in Registry.categories do
		if category ~= "Games" then
			pages[category] = buildListPage(category)
		end
	end
	pages[Registry.settingsCategory] = buildListPage(Registry.settingsCategory)
	for _, name in gameNames() do
		pages["game:" .. name] = buildListPage("game:" .. name)
	end
	local searchFrame = kit.new("ScrollingFrame", {
		Name = "Search",
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ScrollBarThickness = 2,
		Parent = holderFrame,
	}, { kit.pad(10, 10, 2, 14), kit.list(2) })
	searchPage = { frame = searchFrame, results = {} }
	searchPage.empty = kit.new("TextLabel", {
		Name = "Empty",
		LayoutOrder = 9999,
		Size = UDim2.new(1, 0, 0, 80),
		Text = "Nothing matches that.",
		TextColor3 = Theme.faint,
		TextSize = 12.5,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = searchFrame,
	})
end

--------------------------------------------------------------------------------------------------------------
-- Building: Home

local function tile(parent: Instance, props: { [string]: any }): Frame
	local frame = kit.new("Frame", {
		BackgroundColor3 = Theme.surface,
		Parent = parent,
	}, { kit.corner(12), kit.stroke() })
	for k, v in props do
		(frame :: any)[k] = v
	end
	return frame
end

local function greeting(): string
	local hour = tonumber(os.date("%H")) or 12
	return if hour < 5 then "Up late" elseif hour < 12 then "Good morning" elseif hour < 18 then "Good afternoon" else "Good evening"
end

local function buildHome(content: Instance)
	local view = kit.new("Frame", {
		Name = "Home",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = content,
	}, { kit.pad(22, 22, 20, 20) })
	homeView = view

	-- You, and where you are.
	local top = kit.new("Frame", { Name = "Top", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), Parent = view })
	makeDraggable(top)
	kit.new("ImageLabel", {
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Theme.raised,
		BackgroundTransparency = 0,
		Image = `rbxthumb://type=AvatarHeadShot&id={util.player.UserId}&w=150&h=150`,
		Parent = top,
	}, { kit.round() })
	local hello = kit.new("TextLabel", {
		Position = UDim2.fromOffset(62, 3),
		Size = UDim2.new(1, -120, 0, 24),
		Text = `{greeting()}, {util.player.DisplayName}`,
		TextSize = 20,
		FontFace = Theme.fonts.bold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = top,
	})
	local place = kit.new("TextLabel", {
		Position = UDim2.fromOffset(62, 28),
		Size = UDim2.new(1, -120, 0, 16),
		Text = "",
		TextSize = 12.5,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = top,
	})
	local gameName = "This game"
	local joinedAt = os.clock() - workspace.DistributedGameTime
	task.spawn(function()
		local ok, info = pcall(function()
			return (MarketplaceService :: any):GetProductInfo(game.PlaceId)
		end)
		if ok and type(info) == "table" and type(info.Name) == "string" then
			gameName = info.Name
		end
	end)

	-- Four numbers.
	local stats = kit.new("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, 0, 0, 64),
		Parent = view,
	}, { kit.list(10, true) })
	local function stat(order: number, label: string): TextLabel
		local t = tile(stats, { LayoutOrder = order, Size = UDim2.new(0.25, -8, 1, 0) })
		local value = kit.new("TextLabel", {
			Position = UDim2.fromOffset(14, 10),
			Size = UDim2.new(1, -28, 0, 26),
			Text = "–",
			TextSize = 21,
			FontFace = Theme.fonts.bold,
			Parent = t,
		})
		kit.new("TextLabel", {
			Position = UDim2.fromOffset(14, 38),
			Size = UDim2.new(1, -28, 0, 14),
			Text = label,
			TextSize = 11.5,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.regular,
			Parent = t,
		})
		return value
	end
	local onValue = stat(1, "Modules on")
	local fpsValue = stat(2, "Frames per second")
	local pingValue = stat(3, "Ping (ms)")
	local playersValue = stat(4, "Players")

	-- Favourites on the left; this game and what's on, on the right.
	local columns = kit.new("Frame", {
		Name = "Columns",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 150),
		Size = UDim2.new(1, 0, 1, -150),
		Parent = view,
	})
	local left = kit.new("Frame", { Name = "Favourites", BackgroundTransparency = 1, Size = UDim2.new(0.6, -8, 1, 0), Parent = columns })
	local right = kit.new("Frame", {
		Name = "Side",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, -8, 1, 0),
		Parent = columns,
	})
	local favHeader = kit.new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 14),
		Text = "Favourites",
		TextSize = 12.5,
		TextColor3 = Theme.faint,
		FontFace = Theme.fonts.semibold,
		Parent = left,
	})
	local _ = favHeader
	-- Padded by a few pixels so the tiles' outlines (drawn just outside them) aren't clipped at the edges.
	local grid = kit.new("ScrollingFrame", {
		Position = UDim2.fromOffset(-3, 19),
		Size = UDim2.new(1, 6, 1, -19),
		ScrollBarThickness = 2,
		Parent = left,
	}, { kit.pad(3, 3, 3, 3) })
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.CellSize = UDim2.new(0.5, -4, 0, 54)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	local gameCard = tile(right, { Name = "Game", Size = UDim2.new(1, 0, 0, 96) })
	local gameTitle = kit.new("TextLabel", {
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -28, 0, 18),
		TextSize = 14,
		FontFace = Theme.fonts.semibold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = gameCard,
	})
	local gameText = kit.new("TextLabel", {
		Position = UDim2.fromOffset(14, 32),
		Size = UDim2.new(1, -28, 0, 30),
		TextSize = 11.5,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = gameCard,
	})
	local gameButton = kit.new("TextButton", {
		Position = UDim2.new(0, 14, 1, -32),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Text = "",
		TextSize = 12,
		FontFace = Theme.fonts.semibold,
		Parent = gameCard,
	})
	Theme.bindAccent(gameButton, "TextColor3")
	local pack = Registry.gamePack()
	gameButton.MouseButton1Click:Connect(function()
		if pack then
			Window.openModule(pack)
		else
			Window.expandGames(true)
		end
	end)

	kit.new("TextLabel", {
		Position = UDim2.fromOffset(0, 112),
		Size = UDim2.new(1, 0, 0, 14),
		Text = "On now",
		TextSize = 12.5,
		TextColor3 = Theme.faint,
		FontFace = Theme.fonts.semibold,
		Parent = right,
	})
	local active = kit.new("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 132),
		Size = UDim2.new(1, 0, 1, -132),
		ScrollBarThickness = 2,
		Parent = right,
	}, { kit.list(2) })

	local favTiles: { [string]: any } = {}
	local function buildFavourites()
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		table.clear(favTiles)
		for i, name in Window.favourites() do
			local m = Registry.byName[name]
			if not m or not m.toggleable then
				continue
			end
			local button = kit.new("TextButton", {
				Name = name,
				LayoutOrder = i,
				BackgroundColor3 = Theme.surface,
				Parent = grid,
			}, { kit.corner(12) })
			local stroke = kit.stroke()
			stroke.Parent = button
			-- Pop in, one after another.
			if not anim.reduced then
				local pop = Instance.new("UIScale")
				pop.Scale = 0.9
				pop.Parent = button
				task.delay(0.03 * i, function()
					anim.to(pop, { Scale = 1 }, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
				end)
			end
			local icon = kit.icon(button, m.icon or "cube", 20, Theme.faint)
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, 14, 0.5, 0)
			kit.new("TextLabel", {
				Position = UDim2.fromOffset(44, 10),
				Size = UDim2.new(1, -54, 0, 18),
				Text = m.name,
				TextSize = 13.5,
				FontFace = Theme.fonts.semibold,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = button,
			})
			local state = kit.new("TextLabel", {
				Position = UDim2.fromOffset(44, 28),
				Size = UDim2.new(1, -54, 0, 14),
				TextSize = 11,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.regular,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = button,
			})
			local function paint()
				local on = m.enabled
				local info = if on then m:Info() else nil
				state.Text = if on then (if info then `On · {info}` else "On") else (if m.key ~= "None" then `Off · {util.keyName(m.key)}` else "Off")
				anim.to(icon, { TextColor3 = if on then Theme.accent else Theme.faint }, anim.fast())
				anim.to(stroke, { Transparency = if on then 0.75 else Theme.lineAlpha }, anim.fast())
				anim.to(state, { TextColor3 = if on then Theme.muted else Theme.faint }, anim.fast())
			end
			paint()
			favTiles[name] = { paint = paint }
			button.MouseEnter:Connect(function()
				anim.to(button, { BackgroundColor3 = Theme.surface2 }, anim.fast())
			end)
			button.MouseLeave:Connect(function()
				anim.to(button, { BackgroundColor3 = Theme.surface }, anim.fast())
			end)
			controls.press(button)
			button.MouseButton1Click:Connect(function()
				m:Toggle()
			end)
			button.MouseButton2Click:Connect(function()
				Window.openModule(m)
			end)
		end
		if next(favTiles) == nil then
			kit.new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 40),
				Text = "Star a module to pin it here.",
				TextSize = 12.5,
				TextColor3 = Theme.faint,
				Parent = grid,
			})
		end
	end

	local function buildActive()
		for _, child in active:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local n = 0
		for _, m in Registry.modules do
			if m.enabled and m.toggleable and m.category ~= Registry.settingsCategory then
				n += 1
				local row = kit.new("TextButton", {
					LayoutOrder = n,
					Size = UDim2.new(1, 0, 0, 28),
					BackgroundColor3 = Theme.surface2,
					BackgroundTransparency = 1,
					Parent = active,
				}, { kit.corner(7) })
				local icon = kit.icon(row, m.icon or "cube", 15, Theme.muted)
				icon.AnchorPoint = Vector2.new(0, 0.5)
				icon.Position = UDim2.new(0, 6, 0.5, 0)
				kit.new("TextLabel", {
					Position = UDim2.fromOffset(28, 0),
					Size = UDim2.new(1, -36, 1, 0),
					Text = m.name,
					TextSize = 12.5,
					TextTruncate = Enum.TextTruncate.AtEnd,
					Parent = row,
				})
				row.MouseEnter:Connect(function()
					anim.to(row, { BackgroundTransparency = 0 }, anim.fast())
				end)
				row.MouseLeave:Connect(function()
					anim.to(row, { BackgroundTransparency = 1 }, anim.fast())
				end)
				row.MouseButton1Click:Connect(function()
					Window.openModule(m)
				end)
			end
		end
		if n == 0 then
			kit.new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 28),
				Text = "Nothing yet.",
				TextSize = 12.5,
				TextColor3 = Theme.faint,
				Parent = active,
			})
		end
	end

	local function refreshGame()
		place.Text = `{gameName}  ·  {#Players:GetPlayers()} players  ·  here for {math.floor(os.clock() / 60 - joinedAt / 60)} min`
		if pack then
			local count = 0
			for _, m in Registry.modules do
				if Registry.here(m.games) then
					count += 1
				end
			end
			gameTitle.Text = pack.game or pack.name
			gameText.Text = if count == 1 then "1 module made for this game." else `{count} modules made for this game.`
			gameButton.Text = "Open them  →"
		else
			gameTitle.Text = gameName
			gameText.Text = "Nothing made for this game yet. Everything else works anywhere."
			gameButton.Text = "See the game modules  →"
		end
	end

	-- Live numbers while Home is showing.
	local frames, clock = 0, os.clock()
	maid:Give(RunService.RenderStepped:Connect(function()
		frames += 1
	end))
	local function refreshNumbers()
		local now = os.clock()
		local fps = frames / math.max(now - clock, 0.001)
		frames, clock = 0, now
		local on = 0
		for _, m in Registry.modules do
			if m.enabled and m.toggleable and m.category ~= Registry.settingsCategory then
				on += 1
			end
		end
		onValue.Text = tostring(on)
		fpsValue.Text = tostring(math.floor(fps + 0.5))
		local ping = util.ping()
		pingValue.Text = if ping then tostring(ping) else "–"
		playersValue.Text = `{#Players:GetPlayers()}/{Players.MaxPlayers}`
		hello.Text = `{greeting()}, {util.player.DisplayName}`
	end
	task.spawn(function()
		while screen and screen.Parent do
			if Window.visible and current == "Home" then
				refreshNumbers()
				refreshGame()
			end
			task.wait(0.5)
		end
	end)

	home.refresh = function()
		buildFavourites()
		buildActive()
		refreshNumbers()
		refreshGame()
	end
	home.favourites = buildFavourites
	home.active = buildActive
	home.paint = function(m: any)
		local t = favTiles[m.name]
		if t then
			t.paint()
		end
	end
end

--------------------------------------------------------------------------------------------------------------
-- The window

function Window.build(parent: Instance)
	local gui = kit.new("ScreenGui", {
		Name = "VeilMenu",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 1000,
		Parent = parent,
	})
	screen = gui
	Theme.root(gui)
	maid:Give(gui)

	local box = kit.new("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	holder = box
	uiScale = kit.new("UIScale", { Parent = box })
	kit.shadow(box, Theme.radius, 0)

	local root = kit.new("Frame", {
		Name = "Panel",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.bg,
		ZIndex = 1,
		Parent = box,
	}, { kit.corner(Theme.radius), kit.stroke() })
	panel = root

	buildSidebar(root)

	-- Popovers (dropdowns) float here, above the panes, so nothing clips them.
	controls.overlay = kit.new("Frame", {
		Name = "Overlay",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = root,
	})

	local content = kit.new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIDEBAR + 1, 0),
		Size = UDim2.new(1, -SIDEBAR - 1, 1, 0),
		ClipsDescendants = true,
		Parent = root,
	})
	buildHome(content)
	buildBrowse(content)
	viewFade.cover = coverFor(content, 40)

	-- Close hides the menu; the menu key brings it back. Unload is in Settings.
	local close = iconButton(content, "x", 30, function()
		Window.setVisible(false)
		Registry.notify("Veil Menu", `{util.keyName(Input.menuKey)} opens it again.`)
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 45

	maid:Give(Registry.Changed:Connect(function(m: any, what: string, id: string?)
		if what == "enabled" or what == "key" then
			eachRow(m, function(r)
				r.paint()
				if what == "enabled" then
					r.pulse()
				end
			end)
			if what == "enabled" then
				refreshCounts()
				refreshListHeader()
				if home.paint then
					home.paint(m)
				end
				if current == "Home" and home.active then
					home.active()
				end
			end
			if m == shown then
				refreshDetailHeader()
			end
		end
		local b = detail.bodies and detail.bodies[m]
		if b then
			if what == "key" then
				local control = b.controls["__key"]
				if control then
					control.Set(m.key)
				end
			elseif what == "setting" and id then
				local control = b.controls[id]
				if control then
					control.Set(m:Get(id))
				end
			end
		end
		if what == "data" and id == "favourites" and home.favourites then
			home.favourites()
		end
	end))
	maid:Give(Theme.Changed:Connect(function()
		for _, list in rowsOf do
			for _, r in list do
				r.paint(true)
			end
		end
		paintNav()
		refreshDetailHeader()
	end))

	-- Some games replace the camera; follow whichever is current.
	local cameraConnection: RBXScriptConnection? = nil
	local function watchCamera()
		if cameraConnection then
			cameraConnection:Disconnect()
		end
		local camera = Workspace.CurrentCamera
		if camera then
			cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScale)
		end
		fitScale()
	end
	maid:Give(Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera))
	maid:Give(function()
		if cameraConnection then
			cameraConnection:Disconnect()
		end
	end)
	watchCamera()
	refreshCounts()
	current = ""
	go("Home", false)
	Registry.open = Window.openModule
end

-- Opens or closes with a scale-and-fade, and the blur behind.
local animSerial = 0
local closing: { Instance }? = nil
function Window.setVisible(visible: boolean)
	local box, scale = holder, uiScale
	if not box or not scale or not panel or visible == Window.visible then
		return
	end
	Window.visible = visible
	animSerial += 1
	local serial = animSerial
	fitScale()
	local target = scale.Scale
	if visible then
		-- A close still finishing: put what it faded back first, so nothing it touched stays clear.
		if closing then
			anim.restoreList(closing)
			closing = nil
		end
		box.Visible = true
		local seen = anim.visible(box)
		anim.hideList(seen)
		scale.Scale = target * 0.94
		local home_ = resting
		box.Position = home_ + UDim2.fromOffset(0, 12)
		anim.fadeList(seen, true, anim.ease())
		anim.to(scale, { Scale = target }, anim.slow())
		anim.to(box, { Position = home_ }, anim.slow())
		if current == "Home" then
			if home.refresh then
				home.refresh()
			end
			if homeView then
				rise(homeView, 12)
			end
		elseif listHolder then
			rise(listHolder, 12)
			task.delay(0.05, staggerList)
		end
	else
		if searchBox and searchBox:IsFocused() then
			searchBox:ReleaseFocus()
		end
		Input.cancelCapture()
		controls.closePopover()
		-- Leave the way it came: fade, shrink a little and sink a few pixels, then put everything back for next time.
		local home_ = resting
		local out = TweenInfo.new(if anim.reduced then 0.04 else 0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local seen = anim.visible(box)
		closing = seen
		anim.fadeList(seen, false, out)
		anim.to(scale, { Scale = target * 0.93 }, out)
		anim.to(box, { Position = home_ + UDim2.fromOffset(0, 12) }, out)
		task.delay(0.28, function()
			if serial == animSerial and not Window.visible then
				box.Visible = false
				box.Position = home_
				scale.Scale = target
				if closing == seen then
					anim.restoreList(seen)
					closing = nil
				end
			end
		end)
	end
	Window.applyBlur()
end

function Window.toggle()
	Window.setVisible(not Window.visible)
end

function Window.applyBlur()
	local wanted = Window.visible and Window.blur
	if wanted and (not blurEffect or not blurEffect.Parent) then
		local effect = Instance.new("BlurEffect")
		effect.Name = "VeilMenuBlur"
		effect.Size = 0
		effect.Parent = Lighting
		blurEffect = effect
	end
	local effect = blurEffect
	if effect then
		anim.to(effect, { Size = if wanted then 12 else 0 }, if wanted then anim.slow() else anim.fast())
	end
end

function Window.setScale(scale: number)
	Window.scale = scale
	fitScale()
end

Window.onClose = nil :: (() -> ())?
Window.refreshFooter = function() end

function Window.destroy()
	maid:Clean()
	if blurEffect then
		blurEffect:Destroy()
		blurEffect = nil
	end
	screen, holder, panel, uiScale, indicator = nil, nil, nil, nil, nil
	homeView, browseView, listHolder = nil, nil, nil
	table.clear(pages)
	table.clear(navItems)
	table.clear(rowsOf)
	table.clear(selected)
	detail = {}
	home = {}
	shown = nil
end

return Window
