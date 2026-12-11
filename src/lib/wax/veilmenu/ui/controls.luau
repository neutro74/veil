--!strict
-- The controls a module's settings are made of, in Veil's monochrome. Each returns { Instance, Set(value) }:
-- Set shows a value that changed somewhere else (a keybind, a profile) without calling back.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Theme = require("../core/theme")
local Input = require("../core/input")
local util = require("../core/util")
local kit = require("./kit")
local anim = require("./anim")

local controls = {}

-- Colours a module can draw in (ESP, tracers, trails). White first: the menu itself stays monochrome.
controls.colors = {
	{ name = "White", color = Color3.fromRGB(236, 236, 241) },
	{ name = "Grey", color = Color3.fromRGB(156, 158, 176) },
	{ name = "Red", color = Color3.fromRGB(255, 107, 120) },
	{ name = "Orange", color = Color3.fromRGB(255, 160, 90) },
	{ name = "Yellow", color = Color3.fromRGB(255, 214, 102) },
	{ name = "Green", color = Color3.fromRGB(110, 224, 150) },
	{ name = "Cyan", color = Color3.fromRGB(100, 220, 235) },
	{ name = "Blue", color = Color3.fromRGB(110, 160, 255) },
	{ name = "Purple", color = Color3.fromRGB(180, 140, 255) },
	{ name = "Pink", color = Color3.fromRGB(255, 140, 205) },
}

function controls.color(name: string?): Color3
	for _, entry in controls.colors do
		if entry.name == name then
			return entry.color
		end
	end
	return controls.colors[1].color
end

local function label(parent: Instance, text: string, props: { [string]: any }?): TextLabel
	local base = {
		Name = "Label",
		Text = text,
		TextSize = 13,
		TextColor3 = Theme.text,
		FontFace = Theme.fonts.regular,
		Size = UDim2.new(0.5, 0, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = parent,
	}
	if props then
		for k, v in props do
			base[k] = v
		end
	end
	return kit.new("TextLabel", base)
end

local function row(parent: Instance, height: number, order: number): Frame
	return kit.new("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = order,
		Parent = parent,
	})
end

-- Hover: a surface brightens while the pointer is over it.
function controls.hover(button: GuiObject, rest: Color3, over: Color3, restAlpha: number?, overAlpha: number?)
	button.MouseEnter:Connect(function()
		anim.to(button, { BackgroundColor3 = over, BackgroundTransparency = overAlpha or restAlpha or 0 }, anim.fast())
	end)
	button.MouseLeave:Connect(function()
		anim.to(button, { BackgroundColor3 = rest, BackgroundTransparency = restAlpha or 0 }, anim.fast())
	end)
end

-- Press: a small squeeze, no colour change.
function controls.press(button: GuiButton)
	local scale = Instance.new("UIScale")
	scale.Parent = button
	button.MouseButton1Down:Connect(function()
		anim.to(scale, { Scale = 0.96 }, anim.fast())
	end)
	local function release()
		anim.to(scale, { Scale = 1 }, anim.spring())
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
end

-- A pill switch: white track and dark knob when on, dark track and grey knob when off.
function controls.switch(parent: Instance, value: boolean, onChange: (boolean) -> ())
	local state = value
	local track = kit.new("TextButton", {
		Name = "Switch",
		Size = UDim2.fromOffset(34, 20),
		BackgroundColor3 = Theme.raised,
		Parent = parent,
	}, { kit.round() })
	local knob = kit.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
		Size = UDim2.fromOffset(14, 14),
		BackgroundColor3 = Theme.muted,
		Parent = track,
	}, { kit.round() })

	local function render(instant: boolean?)
		local trackGoal = { BackgroundColor3 = if state then Theme.text else Theme.raised }
		local knobGoal = {
			Position = if state then UDim2.new(1, -17, 0.5, 0) else UDim2.new(0, 3, 0.5, 0),
			BackgroundColor3 = if state then Theme.bg else Theme.muted,
		}
		if instant then
			anim.set(track, trackGoal)
			anim.set(knob, knobGoal)
		else
			anim.to(track, trackGoal, anim.ease())
			anim.to(knob, knobGoal, anim.ease())
		end
	end
	render(true)

	track.MouseButton1Click:Connect(function()
		state = not state
		render()
		onChange(state)
	end)
	track.MouseButton1Down:Connect(function()
		anim.to(knob, { Size = UDim2.fromOffset(17, 14) }, anim.fast())
	end)
	local function release()
		anim.to(knob, { Size = UDim2.fromOffset(14, 14) }, anim.fast())
	end
	track.MouseButton1Up:Connect(release)
	track.MouseLeave:Connect(release)

	return {
		Instance = track,
		Set = function(v: boolean)
			if v ~= state then
				state = v
				render()
			end
		end,
	}
end

function controls.toggleRow(parent: Instance, order: number, text: string, value: boolean, onChange: (boolean) -> ())
	local r = row(parent, 28, order)
	label(r, text, { Size = UDim2.new(1, -50, 1, 0) })
	local switch = controls.switch(r, value, onChange)
	switch.Instance.AnchorPoint = Vector2.new(1, 0.5)
	switch.Instance.Position = UDim2.new(1, 0, 0.5, 0)
	return { Instance = r, Set = switch.Set }
end

function controls.slider(parent: Instance, order: number, setting: any, value: number, onChange: (number) -> ())
	local min, max = setting.min or 0, setting.max or 100
	local step = setting.step or 1
	local suffix = setting.suffix or ""
	local current = value

	local r = row(parent, 40, order)
	label(r, setting.label, { Size = UDim2.new(1, -90, 0, 18) })
	local readout = label(r, "", {
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		Size = UDim2.new(0, 90, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.muted,
		FontFace = Theme.fonts.mono,
		TextSize = 12,
	})
	local track = kit.new("Frame", {
		Name = "Track",
		Position = UDim2.new(0, 0, 0, 28),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = Theme.raised,
		Parent = r,
	}, { kit.round() })
	local fill = kit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.text,
		Parent = track,
	}, { kit.round() })
	local knob = kit.new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Theme.text,
		ZIndex = 2,
		Parent = track,
	}, { kit.round(), kit.stroke(0, Theme.bg, 2) })
	local hit = kit.new("TextButton", {
		Name = "Hit",
		BackgroundTransparency = 1,
		Position = UDim2.new(0, -6, 0, 18),
		Size = UDim2.new(1, 12, 0, 22),
		ZIndex = 3,
		Parent = r,
	})

	local function format(v: number): string
		if step >= 1 then
			return tostring(math.floor(v + 0.5)) .. suffix
		end
		return string.format(if step >= 0.1 then "%.1f" else "%.2f", v) .. suffix
	end

	local function render(instant: boolean?)
		local alpha = if max > min then (current - min) / (max - min) else 0
		readout.Text = format(current)
		if instant then
			fill.Size = UDim2.fromScale(alpha, 1)
			knob.Position = UDim2.fromScale(alpha, 0.5)
		else
			anim.to(fill, { Size = UDim2.fromScale(alpha, 1) }, anim.fast())
			anim.to(knob, { Position = UDim2.fromScale(alpha, 0.5) }, anim.fast())
		end
	end
	render(true)

	local dragging = false
	local function fromX(x: number)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local v = math.clamp(util.round(min + (max - min) * alpha - min, step) + min, min, max)
		v = tonumber(string.format("%.4f", v)) or v
		if v ~= current then
			current = v
			render()
			onChange(v)
		end
	end
	local function grow(big: boolean)
		anim.to(knob, { Size = if big then UDim2.fromOffset(15, 15) else UDim2.fromOffset(12, 12) }, anim.fast())
		anim.to(readout, { TextColor3 = if big then Theme.text else Theme.muted }, anim.fast())
	end
	hit.MouseEnter:Connect(function()
		grow(true)
	end)
	hit.MouseLeave:Connect(function()
		if not dragging then
			grow(false)
		end
	end)
	hit.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			grow(true)
			fromX(input.Position.X)
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			fromX(input.Position.X)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			grow(false)
		end
	end)
	r.Destroying:Connect(function()
		moved:Disconnect()
		ended:Disconnect()
	end)

	return {
		Instance = r,
		Set = function(v: number)
			if v ~= current then
				current = v
				render()
			end
		end,
	}
end

-- Up to three short options: a segmented control whose highlight slides.
function controls.segmented(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local options: { string } = setting.options or {}
	local r = row(parent, 30, order)
	label(r, setting.label, { Size = UDim2.new(0.4, 0, 1, 0) })
	local widths = {}
	local total = 6
	for i, option in options do
		widths[i] = math.ceil(kit.textWidth(option, 12)) + 22
		total += widths[i]
	end
	local bar = kit.new("Frame", {
		Name = "Segments",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(total, 28),
		BackgroundColor3 = Theme.bg,
		Parent = r,
	}, { kit.corner(8), kit.stroke() })
	local pill = kit.new("Frame", {
		Name = "Selected",
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.fromOffset(widths[1] or 40, 22),
		BackgroundColor3 = Theme.raised,
		Parent = bar,
	}, { kit.corner(6) })
	local buttons: { TextButton } = {}
	local x = 3
	local offsets = {}
	for i, option in options do
		offsets[i] = x
		buttons[i] = kit.new("TextButton", {
			Name = option,
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, 3),
			Size = UDim2.fromOffset(widths[i], 22),
			Text = option,
			TextSize = 12,
			ZIndex = 2,
			Parent = bar,
		})
		x += widths[i]
	end
	local current = value
	local function render(instant: boolean?)
		local index = table.find(options, current) or 1
		local goal = { Position = UDim2.fromOffset(offsets[index], 3), Size = UDim2.fromOffset(widths[index], 22) }
		if instant then
			anim.set(pill, goal)
		else
			anim.to(pill, goal, anim.ease())
		end
		for i, button in buttons do
			anim.to(button, { TextColor3 = if i == index then Theme.text else Theme.muted }, if instant then anim.instant() else anim.fast())
		end
	end
	render(true)
	for i, button in buttons do
		button.MouseButton1Click:Connect(function()
			if options[i] ~= current then
				current = options[i]
				render()
				onChange(current)
			end
		end)
	end
	return {
		Instance = r,
		Set = function(v: string)
			if v ~= current then
				current = v
				render()
			end
		end,
	}
end

-- A dropdown: the button shows the value; the list opens inline below it and the card grows to fit.
-- `options` may be a function, called each time the list opens (the player list).
function controls.dropdown(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local r = row(parent, 30, order)
	r.AutomaticSize = Enum.AutomaticSize.Y
	r.Size = UDim2.new(1, 0, 0, 0)
	label(r, setting.label, { Size = UDim2.new(0.4, 0, 0, 30) })

	local current = value
	local open = false
	local button = kit.new("TextButton", {
		Name = "Dropdown",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 1),
		Size = UDim2.new(0.6, -8, 0, 28),
		BackgroundColor3 = Theme.bg,
		Parent = r,
	}, { kit.corner(8), kit.stroke(), kit.pad(10, 28, 0, 0) })
	local text = label(button, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = 12.5,
		FontFace = Theme.fonts.medium,
	})
	local chevron = kit.icon(button, "chevron-small-down", 16, Theme.muted)
	chevron.AnchorPoint = Vector2.new(0.5, 0.5)
	chevron.Position = UDim2.new(1, 16, 0.5, 0)
	controls.hover(button, Theme.bg, Theme.surface2)

	local list = kit.new("Frame", {
		Name = "Options",
		Position = UDim2.new(0.4, 8, 0, 34),
		Size = UDim2.new(0.6, -8, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.bg,
		Visible = false,
		Parent = r,
	}, { kit.corner(8), kit.stroke(), kit.pad(4), kit.list(2) })
	local spacer = kit.new("Frame", {
		Name = "Spacer",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 30),
		Size = UDim2.fromOffset(1, 0),
		Parent = r,
	})

	local function show()
		text.Text = if current == "" then "None" else current
		text.TextColor3 = if current == "" then Theme.muted else Theme.text
	end
	show()

	local function close()
		open = false
		list.Visible = false
		spacer.Size = UDim2.fromOffset(1, 0)
		anim.to(chevron, { Rotation = 0 }, anim.fast())
	end

	local function build()
		for _, child in list:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		local options = setting.options
		if type(options) == "function" then
			options = options()
		end
		if #options == 0 then
			options = { "" }
		end
		for i, option in options do
			local chosen = option == current
			local item = kit.new("TextButton", {
				Name = "Option",
				LayoutOrder = i,
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundColor3 = Theme.surface2,
				BackgroundTransparency = if chosen then 0 else 1,
				Text = if option == "" then "None" else option,
				TextSize = 12.5,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if chosen then Theme.text else Theme.muted,
				Parent = list,
			}, { kit.corner(6), kit.pad(8, 8, 0, 0) })
			if chosen then
				local tick = kit.icon(item, "check-small", 16, Theme.text)
				tick.AnchorPoint = Vector2.new(1, 0.5)
				tick.Position = UDim2.new(1, 0, 0.5, 0)
			end
			item.MouseEnter:Connect(function()
				anim.to(item, { BackgroundTransparency = 0, TextColor3 = Theme.text }, anim.fast())
			end)
			item.MouseLeave:Connect(function()
				if not chosen then
					anim.to(item, { BackgroundTransparency = 1, TextColor3 = Theme.muted }, anim.fast())
				end
			end)
			item.MouseButton1Click:Connect(function()
				close()
				if option ~= current then
					current = option
					show()
					onChange(option)
				end
			end)
		end
	end

	button.MouseButton1Click:Connect(function()
		if open then
			close()
			return
		end
		build()
		open = true
		list.Visible = true
		spacer.Size = UDim2.fromOffset(1, list.AbsoluteSize.Y + 8)
		task.defer(function()
			spacer.Size = UDim2.fromOffset(1, list.AbsoluteSize.Y + 8)
		end)
		anim.to(chevron, { Rotation = 180 }, anim.fast())
	end)

	return {
		Instance = r,
		Set = function(v: string)
			current = v
			show()
		end,
	}
end

function controls.choice(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local options = setting.options
	if type(options) == "table" and #options <= 3 then
		local width = 0
		for _, option in options do
			width += kit.textWidth(option, 12) + 22
		end
		if width < 230 then
			return controls.segmented(parent, order, setting, value, onChange)
		end
	end
	return controls.dropdown(parent, order, setting, value, onChange)
end

-- Colour swatches; the chosen one gets a ring.
function controls.swatches(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local list = controls.colors
	local r = row(parent, 30, order)
	label(r, setting.label, { Size = UDim2.new(1, -(#list * 22), 1, 0) })
	local holder = kit.new("Frame", {
		Name = "Swatches",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.fromOffset(#list * 22, 22),
		BackgroundTransparency = 1,
		Parent = r,
	}, { kit.list(4, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	local current = value
	local rings: { [string]: UIStroke } = {}
	local dots: { [string]: TextButton } = {}
	local function render(instant: boolean?)
		for name, ring in rings do
			local chosen = name == current
			local info = if instant then anim.instant() else anim.fast()
			anim.to(ring, { Transparency = if chosen then 0 else 1 }, info)
			anim.to(dots[name], { Size = if chosen then UDim2.fromOffset(12, 12) else UDim2.fromOffset(16, 16) }, info)
		end
	end
	for i, entry in list do
		local cell = kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(18, 18), LayoutOrder = i, Parent = holder })
		local ring = kit.stroke(1, Theme.text, 1.5)
		kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = cell }, { kit.round(), ring })
		local dot = kit.new("TextButton", {
			Name = entry.name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = entry.color,
			Parent = cell,
		}, { kit.round() })
		rings[entry.name] = ring
		dots[entry.name] = dot
		dot.MouseButton1Click:Connect(function()
			if entry.name ~= current then
				current = entry.name
				render()
				onChange(entry.name)
			end
		end)
	end
	render(true)
	return {
		Instance = r,
		Set = function(v: string)
			if v ~= current then
				current = v
				render()
			end
		end,
	}
end

-- A key chip: click it, press a key (Esc cancels, Backspace clears).
function controls.keyChip(parent: Instance, value: string, onChange: (string) -> ()): any
	local current = value
	-- Plain text; a soft background on hover and while it waits for a key.
	local chip = kit.new("TextButton", {
		Name = "Key",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 24),
		BackgroundColor3 = Theme.surface2,
		BackgroundTransparency = 1,
		FontFace = Theme.fonts.mono,
		TextSize = 11.5,
		TextColor3 = Theme.muted,
		Parent = parent,
	}, { kit.corner(6), kit.pad(8, 8, 0, 0) })
	local listening = false
	local hovering = false
	local function show()
		chip.Text = if listening then "Press a key…" elseif current == "None" then "Not set" else util.keyName(current)
		anim.to(chip, {
			TextColor3 = if listening or hovering then Theme.text elseif current == "None" then Theme.faint else Theme.muted,
			BackgroundTransparency = if listening or hovering then 0 else 1,
		}, anim.fast())
	end
	show()
	chip.MouseButton1Click:Connect(function()
		if listening then
			Input.cancelCapture()
			return
		end
		listening = true
		show()
		Input.capture(function(key: string?)
			listening = false
			if key and key ~= current then
				current = key
				onChange(key)
			end
			show()
		end)
	end)
	chip.MouseEnter:Connect(function()
		hovering = true
		show()
	end)
	chip.MouseLeave:Connect(function()
		hovering = false
		show()
	end)
	return {
		Instance = chip,
		Set = function(v: string)
			current = v
			show()
		end,
	}
end

function controls.keyRow(parent: Instance, order: number, text: string, value: string, onChange: (string) -> ())
	local r = row(parent, 28, order)
	label(r, text, { Size = UDim2.new(1, -110, 1, 0) })
	local chip = controls.keyChip(r, value, onChange)
	chip.Instance.AnchorPoint = Vector2.new(1, 0.5)
	chip.Instance.Position = UDim2.new(1, 0, 0.5, 0)
	return { Instance = r, Set = chip.Set }
end

-- A row of buttons (consecutive "action" settings share one). `icon` on an action shows before its label.
function controls.buttons(parent: Instance, order: number, actions: { any }, run: (any) -> ())
	local r = row(parent, 32, order)
	kit.list(6, true).Parent = r
	local count = #actions
	for i, setting in actions do
		local button = kit.new("TextButton", {
			Name = setting.label,
			LayoutOrder = i,
			Size = UDim2.new(1 / count, -6 * (count - 1) / count, 1, 0),
			BackgroundColor3 = Theme.surface2,
			Parent = r,
		}, { kit.corner(8), kit.stroke() })
		local inner = kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 32),
			BackgroundTransparency = 1,
			Parent = button,
		}, { kit.list(6, true, nil, Enum.VerticalAlignment.Center) })
		if setting.icon then
			kit.icon(inner, setting.icon, 16, Theme.muted).LayoutOrder = 1
		end
		kit.new("TextLabel", {
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 32),
			Text = setting.label,
			TextSize = 12.5,
			Parent = inner,
		})
		controls.hover(button, Theme.surface2, Theme.raised)
		controls.press(button)
		button.MouseButton1Click:Connect(function()
			run(setting)
		end)
	end
	return { Instance = r, Set = function(_v: any) end }
end

-- Names of the other players, for "players" settings.
function controls.playerNames(): { string }
	local names = {}
	for _, target in Players:GetPlayers() do
		if target ~= Players.LocalPlayer then
			table.insert(names, target.Name)
		end
	end
	table.sort(names, function(a, b)
		return a:lower() < b:lower()
	end)
	return names
end

return controls
