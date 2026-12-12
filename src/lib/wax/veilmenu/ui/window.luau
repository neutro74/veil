--!strict
-- The menu window: a sidebar of sections (with search, and Settings at the bottom) and a list of module cards.
-- A card's switch turns its module on (right-click the card does too); clicking the card opens its settings.
-- Everything follows the registry, so keybinds and profiles show up here as they happen.
local Lighting = game:GetService("Lighting")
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
}

local WIDTH, HEIGHT = 700, 460
local SIDEBAR = 196
local HEADER = 60 -- a card's collapsed height
local TITLE_AT = UDim2.fromOffset(20, 15)
local SUBTITLE_AT = UDim2.fromOffset(20, 40)

-- Builder Icons for the sections.
local SECTION_ICONS = {
	Movement = "person-running",
	Combat = "crosshairs",
	Render = "eye",
	World = "globe-simplified",
	Player = "person",
	Utility = "three-sliders-horizontal",
	Settings = "gear",
	Search = "magnifying-glass",
}

local maid = Maid.new()
local screen: ScreenGui? = nil
local holder: Frame? = nil
local panel: Frame? = nil
local uiScale: UIScale? = nil
local blurEffect: BlurEffect? = nil
-- Where the window sits (the open and close animations move it from and to here; dragging changes it).
local resting = UDim2.fromScale(0.5, 0.5)

local pages: { [string]: any } = {}
local cards: { [any]: any } = {}
local navItems: { [string]: any } = {}
local indicator: Frame? = nil
local titleLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local searchBox: TextBox? = nil
local current = "Movement"
local searchPage: any = nil

local function countOn(category: string): number
	local n = 0
	for _, m in Registry.inCategory(category) do
		if m.enabled and m.toggleable then
			n += 1
		end
	end
	return n
end

local function refreshHeader()
	if not titleLabel or not subtitleLabel then
		return
	end
	if current == "Search" then
		local count = if searchPage then #searchPage.shown else 0
		titleLabel.Text = "Search"
		subtitleLabel.Text = if count == 1 then "1 module" else `{count} modules`
		return
	end
	local list = Registry.inCategory(current)
	local on = countOn(current)
	titleLabel.Text = current
	subtitleLabel.Text = `{Registry.descriptions[current] or ""}  ·  {#list} modules{if on > 0 then `, {on} on` else ""}`
end

local function refreshCounts()
	for category, item in navItems do
		local n = if category == Registry.settingsCategory then 0 else countOn(category)
		item.badge.Text = tostring(n)
		anim.to(item.badge, { TextTransparency = if n > 0 then 0 else 1 }, anim.fast())
	end
end

--------------------------------------------------------------------------------------------------------------
-- Module cards

local function buildSettings(m: any, body: Frame, controlsById: { [string]: any })
	local order = 0
	local pending: { any } = {}
	local function flushActions()
		if #pending > 0 then
			order += 1
			controls.buttons(body, order, pending, function(setting)
				if setting.run then
					local ok, err = pcall(setting.run, m)
					if not ok then
						Registry.notify(m.name, tostring(err), "bad")
					end
				end
			end)
			pending = {}
		end
	end
	for _, setting in m.settings do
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
			local text = kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 1, -2),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 14),
				Text = string.upper(setting.label),
				TextSize = 10.5,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.semibold,
				Parent = header,
			})
			kit.new("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, kit.textWidth(string.upper(setting.label), 10.5, true) + 10, 1, -9),
				Size = UDim2.new(1, -(kit.textWidth(string.upper(setting.label), 10.5, true) + 10), 0, 1),
				BackgroundColor3 = Theme.line,
				BackgroundTransparency = Theme.lineAlpha,
				Parent = header,
			})
			local _ = text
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
			-- A control that shows other settings too (the player list's spectate eye) hears their changes.
			for _, other in setting.watch or {} do
				controlsById[other] = control
			end
		end
		if setting.hint then
			order += 1
			kit.new("TextLabel", {
				Name = "Hint",
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Text = setting.hint,
				TextSize = 11.5,
				TextColor3 = Theme.faint,
				TextWrapped = true,
				FontFace = Theme.fonts.regular,
				Parent = body,
			})
		end
	end
	flushActions()
	if m.toggleable then
		order += 1
		controlsById["__key"] = controls.keyRow(body, order, "Keybind", m.key, function(key: string)
			m:SetKey(key)
		end)
	end
end

local function buildCard(m: any, parent: Instance, order: number): any
	local card = kit.new("Frame", {
		Name = m.name,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, HEADER),
		BackgroundColor3 = Theme.surface,
		ClipsDescendants = true,
		Parent = parent,
	}, { kit.corner(12) })
	local stroke = kit.stroke()
	stroke.Parent = card

	-- Everything slides inside this, for the staggered entrance.
	local inner = kit.new("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = card,
	})

	local hit = kit.new("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, HEADER),
		Parent = inner,
	})

	-- The module's icon: grey when off, white when on.
	local icon = kit.icon(inner, m.icon or "cube", 20, Theme.faint)
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0, 30, 0, HEADER / 2)

	kit.new("TextLabel", {
		Name = "Title",
		Position = UDim2.fromOffset(54, 12),
		Size = UDim2.new(1, -220, 0, 18),
		Text = m.name,
		TextSize = 14,
		FontFace = Theme.fonts.semibold,
		Parent = inner,
	})
	kit.new("TextLabel", {
		Name = "Description",
		Position = UDim2.fromOffset(54, 31),
		Size = UDim2.new(1, -220, 0, 16),
		Text = m.description,
		TextSize = 12,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = inner,
	})

	local right = kit.new("Frame", {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0, HEADER / 2),
		Size = UDim2.fromOffset(160, 24),
		BackgroundTransparency = 1,
		Parent = inner,
	}, { kit.list(10, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })

	-- The bound key, as quiet text.
	local keyLabel = kit.new("TextLabel", {
		Name = "Key",
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 20),
		FontFace = Theme.fonts.mono,
		TextSize = 11,
		TextColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = right,
	})

	local chevron = kit.icon(right, "chevron-small-down", 16, Theme.faint)
	chevron.LayoutOrder = 2

	local switch: any = nil
	if m.toggleable then
		switch = controls.switch(right, m.enabled, function(on: boolean)
			m:SetEnabled(on)
		end)
		switch.Instance.LayoutOrder = 3
	end

	local body = kit.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, HEADER),
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Parent = inner,
	}, { kit.pad(16, 16, 4, 16), kit.list(8) })
	kit.new("Frame", {
		Name = "Divider",
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = body,
	})

	local api = { module = m, Instance = card, open = false, built = false, order = order, controls = {} :: { [string]: any } }

	local function renderKey()
		keyLabel.Visible = m.toggleable and m.key ~= "None"
		keyLabel.Text = util.keyName(m.key)
	end

	local function renderState(instant: boolean?)
		local on = m.enabled and m.toggleable
		local info = if instant then anim.instant() else anim.ease()
		anim.to(stroke, { Transparency = if on then 0.8 else Theme.lineAlpha }, info)
		anim.to(icon, { TextColor3 = if on then Theme.text else Theme.faint }, info)
		anim.to(keyLabel, { TextColor3 = if on then Theme.muted else Theme.faint }, info)
		if switch then
			switch.Set(m.enabled)
		end
	end
	renderKey()
	renderState(true)

	local function fit()
		local height = if api.open then HEADER + body.AbsoluteSize.Y else HEADER
		anim.to(card, { Size = UDim2.new(1, 0, 0, height) }, anim.slow())
	end

	function api.setOpen(open: boolean)
		if open == api.open then
			return
		end
		if open and not api.built then
			api.built = true
			buildSettings(m, body, api.controls)
		end
		api.open = open
		anim.to(chevron, { Rotation = if open then 180 else 0, TextColor3 = if open then Theme.text else Theme.faint }, anim.ease())
		task.defer(fit)
	end

	body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if api.open then
			fit()
		end
	end)

	hit.MouseButton1Click:Connect(function()
		api.setOpen(not api.open)
	end)
	hit.MouseButton2Click:Connect(function()
		if m.toggleable then
			m:Toggle()
		end
	end)
	hit.MouseEnter:Connect(function()
		anim.to(card, { BackgroundColor3 = Theme.surface2 }, anim.fast())
	end)
	hit.MouseLeave:Connect(function()
		anim.to(card, { BackgroundColor3 = Theme.surface }, anim.fast())
	end)

	function api.sync(what: string, id: string?)
		if what == "enabled" then
			renderState()
		elseif what == "key" then
			renderKey()
			local control = api.controls["__key"]
			if control then
				control.Set(m.key)
			end
		elseif what == "setting" and id then
			local control = api.controls[id]
			if control then
				control.Set(m:Get(id))
			end
		end
	end

	-- Staggered settle: the card's contents ease up into place (the page or window does the fading).
	local entrance = 0
	function api.appear(delay: number, from: number?)
		entrance += 1
		local mine = entrance
		inner.Position = UDim2.fromOffset(0, from or 10)
		task.delay(delay, function()
			if mine == entrance and card.Parent then
				anim.to(inner, { Position = UDim2.fromOffset(0, 0) }, anim.slow())
			end
		end)
	end

	return api
end

--------------------------------------------------------------------------------------------------------------
-- Pages

local function newPage(parent: Instance, name: string): ScrollingFrame
	return kit.new("ScrollingFrame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = parent,
	}, { kit.pad(18, 14, 2, 18), kit.list(8) })
end

-- Where a section sits in the sidebar, for the direction pages move in.
local function rankOf(name: string): number
	if name == "Search" then
		return 0
	end
	return table.find(Registry.categories, name) or (#Registry.categories + 1)
end

local pageSerial = 0
local pageCover: Frame? = nil
local function showPage(name: string, animate: boolean?)
	controls.closePopover()
	local before = current
	current = name
	local page = pages[name]
	local old = pages[before]
	pageSerial += 1
	local serial = pageSerial
	if not animate or not page or old == page then
		for key, p in pages do
			p.frame.Visible = key == name
			p.frame.Position = UDim2.new()
		end
	else
		-- The old page dissolves into the background (a cover fades in over it), the pages swap underneath, and
		-- the new one rises a few pixels as the cover fades away. A dozen tweens, not one per element.
		local dir = if rankOf(name) >= rankOf(before) then 1 else -1
		local cover = pageCover
		local swap = if anim.reduced then 0 else 0.09
		if cover then
			cover.Visible = true
			anim.to(cover, { BackgroundTransparency = 0 }, TweenInfo.new(swap, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
		end
		task.delay(swap, function()
			if serial ~= pageSerial then
				return
			end
			for key, p in pages do
				p.frame.Visible = key == name
				if key ~= name then
					p.frame.Position = UDim2.new()
				end
			end
			local entering = page.frame
			entering.CanvasPosition = Vector2.zero
			entering.Position = UDim2.fromOffset(0, dir * 14)
			anim.to(entering, { Position = UDim2.new() }, anim.slow())
			if cover then
				anim.to(cover, { BackgroundTransparency = 1 }, TweenInfo.new(if anim.reduced then 0.04 else 0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
				task.delay(0.27, function()
					if serial == pageSerial then
						cover.Visible = false
					end
				end)
			end
			local list = if name == "Search" then page.shown else page.cards
			for i, card in list do
				if i <= 7 then
					card.appear((i - 1) * 0.025, dir * 8)
				end
			end
		end)
		-- The header crossfades with a small slide too.
		for _, label in { titleLabel, subtitleLabel } do
			if label then
				local home = if label == titleLabel then TITLE_AT else SUBTITLE_AT
				label.TextTransparency = 1
				label.Position = home + UDim2.fromOffset(0, dir * 6)
				anim.to(label, { TextTransparency = 0, Position = home }, anim.slow())
			end
		end
	end
	local item = navItems[name]
	if indicator then
		indicator.Visible = item ~= nil
		if item then
			anim.to(indicator, { Position = item.frame.Position }, anim.slow())
		end
	end
	for category, it in navItems do
		local selected = category == name
		anim.to(it.label, { TextColor3 = if selected then Theme.text else Theme.muted }, anim.fast())
		anim.to(it.icon, { TextColor3 = if selected then Theme.text else Theme.faint }, anim.fast())
	end
	refreshHeader()
end

local function runSearch(query: string)
	query = query:lower():gsub("^%s+", ""):gsub("%s+$", "")
	for _, card in searchPage.shown do
		local home = pages[card.module.category]
		card.Instance.Parent = home.frame
		card.Instance.LayoutOrder = card.order
	end
	if query == "" then
		searchPage.shown = {}
		if current == "Search" then
			showPage(searchPage.back or "Movement", true)
		end
		return
	end
	if current ~= "Search" then
		searchPage.back = current
	end
	local shown = {}
	for i, m in Registry.modules do
		local hay = (m.name .. " " .. m.description .. " " .. m.category):lower()
		if hay:find(query, 1, true) then
			local card = cards[m]
			card.Instance.Parent = searchPage.frame
			card.Instance.LayoutOrder = i
			table.insert(shown, card)
		end
	end
	searchPage.shown = shown
	searchPage.empty.Visible = #shown == 0
	showPage("Search", current ~= "Search")
end

--------------------------------------------------------------------------------------------------------------
-- Building

local function iconButton(parent: Instance, icon: string, onClick: () -> ()): TextButton
	local button = kit.new("TextButton", {
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.surface2,
		BackgroundTransparency = 1,
		Parent = parent,
	}, { kit.corner(8) })
	local glyph = kit.icon(button, icon, 18, Theme.muted)
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	button.MouseEnter:Connect(function()
		anim.to(button, { BackgroundTransparency = 0 }, anim.fast())
		anim.to(glyph, { TextColor3 = Theme.text }, anim.fast())
	end)
	button.MouseLeave:Connect(function()
		anim.to(button, { BackgroundTransparency = 1 }, anim.fast())
		anim.to(glyph, { TextColor3 = Theme.muted }, anim.fast())
	end)
	controls.press(button)
	button.MouseButton1Click:Connect(onClick)
	return button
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

local function navItem(nav: Instance, category: string, position: UDim2, box: TextBox)
	local item = kit.new("TextButton", {
		Name = category,
		BackgroundTransparency = 1,
		Position = position,
		Size = UDim2.new(1, 0, 0, 34),
		ZIndex = 2,
		Parent = nav,
	})
	local icon = kit.icon(item, SECTION_ICONS[category] or "cube", 18, Theme.faint)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	icon.ZIndex = 2
	local label = kit.new("TextLabel", {
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(1, -72, 1, 0),
		Text = category,
		TextSize = 13.5,
		TextColor3 = Theme.muted,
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
	navItems[category] = { frame = item, label = label, icon = icon, badge = badge }
	item.MouseEnter:Connect(function()
		if current ~= category then
			anim.to(label, { TextColor3 = Theme.text }, anim.fast())
		end
	end)
	item.MouseLeave:Connect(function()
		if current ~= category then
			anim.to(label, { TextColor3 = Theme.muted }, anim.fast())
		end
	end)
	item.MouseButton1Click:Connect(function()
		if box.Text ~= "" then
			box.Text = ""
		end
		if current ~= category then
			showPage(category, true)
		end
	end)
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
		Size = UDim2.new(1, 0, 0, 60),
		Parent = side,
	})
	local logo = kit.logo(brand, 20)
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.new(0, 18, 0.5, 0)
	kit.new("TextLabel", {
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -46, 1, 0),
		RichText = true,
		Text = `Veil <font color="#62647a" weight="500">Menu</font>`,
		TextSize = 16,
		FontFace = Theme.fonts.bold,
		Parent = brand,
	})
	makeDraggable(brand)

	-- Search.
	local search = kit.new("Frame", {
		Name = "Search",
		Position = UDim2.fromOffset(12, 60),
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
		Size = UDim2.new(1, -42, 1, 0),
		PlaceholderText = "Search",
		Text = "",
		TextSize = 13,
		FontFace = Theme.fonts.regular,
		Parent = search,
	})
	searchBox = box
	box.Focused:Connect(function()
		anim.to(searchStroke, { Transparency = 0.7 }, anim.fast())
		anim.to(glass, { TextColor3 = Theme.text }, anim.fast())
	end)
	box.FocusLost:Connect(function()
		anim.to(searchStroke, { Transparency = Theme.lineAlpha }, anim.fast())
		anim.to(glass, { TextColor3 = Theme.faint }, anim.fast())
	end)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		runSearch(box.Text)
	end)

	-- Sections, with a highlight that slides between them; Settings at the bottom.
	local nav = kit.new("Frame", {
		Name = "Nav",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 106),
		Size = UDim2.new(1, -20, 1, -106 - 12),
		Parent = side,
	})
	local highlight = kit.new("Frame", {
		Name = "Indicator",
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = Theme.surface2,
		Parent = nav,
	}, { kit.corner(9), kit.stroke() })
	indicator = highlight

	for i, category in Registry.categories do
		navItem(nav, category, UDim2.fromOffset(0, (i - 1) * 38), box)
	end
	kit.new("Frame", {
		Name = "Rule",
		Position = UDim2.new(0, 6, 1, -42),
		Size = UDim2.new(1, -12, 0, 1),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = nav,
	})
	navItem(nav, Registry.settingsCategory, UDim2.new(0, 0, 1, -34), box)

end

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

	-- Popovers (dropdowns) float here, above the cards, so a card's clipping doesn't cut them off.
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
		Parent = root,
	})
	local header = kit.new("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 68),
		Parent = content,
	})
	makeDraggable(header)
	titleLabel = kit.new("TextLabel", {
		Name = "Title",
		Position = TITLE_AT,
		Size = UDim2.new(1, -80, 0, 24),
		TextSize = 20,
		FontFace = Theme.fonts.bold,
		Parent = header,
	})
	subtitleLabel = kit.new("TextLabel", {
		Name = "Subtitle",
		Position = SUBTITLE_AT,
		Size = UDim2.new(1, -80, 0, 16),
		TextSize = 12,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.regular,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = header,
	})
	-- Close hides the menu; the menu key brings it back. Unload is in Settings.
	local close = iconButton(header, "x", function()
		Window.setVisible(false)
		Registry.notify("Veil Menu", `{util.keyName(Input.menuKey)} opens it again.`)
	end)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -16, 0, 16)

	local list = kit.new("Frame", {
		Name = "List",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 68),
		Size = UDim2.new(1, 0, 1, -68),
		ClipsDescendants = true,
		Parent = content,
	})
	-- Covers the list while pages swap (showPage).
	pageCover = kit.new("Frame", {
		Name = "Cover",
		BackgroundColor3 = Theme.bg,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Visible = false,
		Parent = list,
	})

	local sections = table.clone(Registry.categories)
	table.insert(sections, Registry.settingsCategory)
	for _, category in sections do
		local frame = newPage(list, category)
		local page = { frame = frame, cards = {} }
		pages[category] = page
		for i, m in Registry.inCategory(category) do
			local card = buildCard(m, frame, i)
			cards[m] = card
			table.insert(page.cards, card)
			if not m.toggleable and category == Registry.settingsCategory and i == 1 then
				card.setOpen(true)
			end
		end
	end
	local searchFrame = newPage(list, "Search")
	searchPage = { frame = searchFrame, cards = {}, shown = {}, back = "Movement" }
	searchPage.empty = kit.new("TextLabel", {
		Name = "Empty",
		LayoutOrder = 9999,
		Size = UDim2.new(1, 0, 0, 80),
		Text = "Nothing matches that.",
		TextColor3 = Theme.muted,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = searchFrame,
	})
	pages.Search = searchPage

	maid:Give(Registry.Changed:Connect(function(m: any, what: string, id: string?)
		local card = cards[m]
		if card then
			card.sync(what, id)
		end
		if what == "enabled" then
			refreshCounts()
			refreshHeader()
		end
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
	showPage(current, false)
end

-- Opens or closes with a scale-and-fade, and the blur behind.
local animSerial = 0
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
		box.Visible = true
		anim.hide(box)
		scale.Scale = target * 0.94
		local home = resting
		box.Position = home + UDim2.fromOffset(0, 12)
		anim.fade(box, true, anim.ease())
		anim.to(scale, { Scale = target }, anim.slow())
		anim.to(box, { Position = home }, anim.slow())
		local page = pages[current]
		if page then
			local list = if current == "Search" then page.shown else page.cards
			for i, card in list do
				if i <= 8 then
					card.appear(0.05 + (i - 1) * 0.03)
				end
			end
		end
	else
		if searchBox and searchBox:IsFocused() then
			searchBox:ReleaseFocus()
		end
		Input.cancelCapture()
		controls.closePopover()
		-- Leave the way it came: fade, shrink a little and sink a few pixels, then put everything back for next time.
		local home = resting
		local out = TweenInfo.new(if anim.reduced then 0.04 else 0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		anim.fade(box, false, out)
		anim.to(scale, { Scale = target * 0.93 }, out)
		anim.to(box, { Position = home + UDim2.fromOffset(0, 12) }, out)
		task.delay(0.28, function()
			if serial == animSerial and not Window.visible then
				box.Visible = false
				box.Position = home
				scale.Scale = target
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
	table.clear(pages)
	table.clear(cards)
	table.clear(navItems)
end

return Window
