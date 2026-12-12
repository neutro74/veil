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

-- Popovers: one open at a time, in the window's overlay (set by ui/window), above every card.
controls.overlay = nil :: Frame?
local openPopover: (() -> ())? = nil

function controls.closePopover()
	local close = openPopover
	openPopover = nil
	if close then
		close()
	end
end

-- The window's UIScale (absolute pixels are the overlay's own units times this).
local function overlayScale(overlay: Frame): number
	local holder = overlay:FindFirstAncestor("Holder")
	local uiScale = if holder then holder:FindFirstChildOfClass("UIScale") else nil
	return if uiScale then math.max(uiScale.Scale, 0.01) else 1
end

-- Where a GuiObject is in the overlay's own (unscaled) coordinates, and its size there.
local function inOverlay(overlay: Frame, object: GuiObject): (Vector2, Vector2)
	local s = overlayScale(overlay)
	return (object.AbsolutePosition - overlay.AbsolutePosition) / s, object.AbsoluteSize / s
end

-- Opens a list under `anchor`: items { value, label, sub? }, the chosen one ticked. Closes on a pick, a click
-- elsewhere, a page change or the window closing.
function controls.popover(anchor: GuiObject, items: { any }, chosen: any, onPick: (any) -> ())
	controls.closePopover()
	local overlay = controls.overlay
	if not overlay then
		return
	end
	local position, size = inOverlay(overlay, anchor)
	local rowHeight = 30
	local visible = math.min(#items, 7)
	local height = math.max(visible, 1) * rowHeight + 8
	-- Opens upwards when there isn't room below.
	local room = overlay.AbsoluteSize.Y / overlayScale(overlay)
	local up = position.Y + size.Y + 6 + height > room - 8 and position.Y - height - 6 > 8

	-- A click anywhere else closes it.
	local catcher = kit.new("TextButton", {
		Name = "PopoverCatcher",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = overlay,
	})
	local pop = kit.new("Frame", {
		Name = "Popover",
		Position = UDim2.fromOffset(position.X, if up then position.Y - height - 6 else position.Y + size.Y + 6),
		Size = UDim2.fromOffset(size.X, height),
		BackgroundColor3 = Theme.surface2,
		ZIndex = 52,
		Parent = overlay,
	}, { kit.corner(10), kit.stroke(0.86) })
	kit.shadow(pop, 10, 51)
	local scroller = kit.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		ZIndex = 52,
		ScrollBarThickness = 2,
		Parent = pop,
	}, { kit.pad(4, 4, 4, 4), kit.list(0) })
	for i, item in items do
		local selected = item.value == chosen
		local row = kit.new("TextButton", {
			Name = "Option",
			LayoutOrder = i,
			Size = UDim2.new(1, 0, 0, rowHeight),
			BackgroundColor3 = Theme.raised,
			BackgroundTransparency = 1,
			ZIndex = 53,
			Parent = scroller,
		}, { kit.corner(7) })
		kit.new("TextLabel", {
			Position = UDim2.fromOffset(10, 0),
			Size = UDim2.new(1, -40, 1, 0),
			RichText = true,
			Text = if item.sub then `{item.label}  <font color="#62647a">{item.sub}</font>` else item.label,
			TextSize = 12.5,
			TextColor3 = if selected then Theme.text else Theme.muted,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 53,
			Parent = row,
		})
		if selected then
			local tick = kit.icon(row, "check-small", 16, Theme.text)
			tick.AnchorPoint = Vector2.new(1, 0.5)
			tick.Position = UDim2.new(1, -8, 0.5, 0)
			tick.ZIndex = 53
		end
		row.MouseEnter:Connect(function()
			anim.to(row, { BackgroundTransparency = 0 }, anim.fast())
		end)
		row.MouseLeave:Connect(function()
			anim.to(row, { BackgroundTransparency = 1 }, anim.fast())
		end)
		row.MouseButton1Click:Connect(function()
			controls.closePopover()
			onPick(item.value)
		end)
	end
	if #items == 0 then
		kit.new("TextLabel", {
			Size = UDim2.new(1, 0, 0, rowHeight),
			Text = "Nothing here",
			TextSize = 12.5,
			TextColor3 = Theme.faint,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 53,
			Parent = scroller,
		})
	end

	-- Open: drop a few pixels and fade in.
	local rest = pop.Position
	pop.Position = rest + UDim2.fromOffset(0, if up then 6 else -6)
	anim.hide(pop)
	anim.fade(pop, true, anim.fast())
	anim.to(pop, { Position = rest }, anim.ease())

	local closed = false
	openPopover = function()
		if closed then
			return
		end
		closed = true
		catcher:Destroy()
		anim.fade(pop, false, anim.fast())
		anim.to(pop, { Position = rest + UDim2.fromOffset(0, if up then 6 else -6) }, anim.fast())
		task.delay(0.15, function()
			pop:Destroy()
		end)
	end
	catcher.MouseButton1Click:Connect(controls.closePopover)
	catcher.MouseButton2Click:Connect(controls.closePopover)
end

-- A dropdown: the button shows the value; its list opens as a popover above everything.
-- `options` may be a function, called each time it opens (the player list).
function controls.dropdown(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local r = row(parent, 32, order)
	label(r, setting.label, { Size = UDim2.new(0.4, 0, 1, 0) })

	local current = value
	local button = kit.new("TextButton", {
		Name = "Dropdown",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
		Size = UDim2.new(0.6, -8, 0, 30),
		BackgroundColor3 = Theme.bg,
		Parent = r,
	}, { kit.corner(8), kit.stroke(), kit.pad(10, 30, 0, 0) })
	local text = label(button, "", {
		Size = UDim2.fromScale(1, 1),
		TextSize = 12.5,
		FontFace = Theme.fonts.medium,
	})
	local chevron = kit.icon(button, "chevron-small-down", 16, Theme.muted)
	chevron.AnchorPoint = Vector2.new(0.5, 0.5)
	chevron.Position = UDim2.new(1, 18, 0.5, 0)
	controls.hover(button, Theme.bg, Theme.surface2)

	local function show()
		text.Text = if current == "" then "None" else current
		text.TextColor3 = if current == "" then Theme.faint else Theme.text
	end
	show()

	button.MouseButton1Click:Connect(function()
		local options = setting.options
		if type(options) == "function" then
			options = options()
		end
		local items = {}
		for _, option in options do
			table.insert(items, { value = option, label = if option == "" then "None" else option })
		end
		anim.to(chevron, { Rotation = 180 }, anim.fast())
		controls.popover(button, items, current, function(picked)
			if picked ~= current then
				current = picked
				show()
				onChange(picked)
			end
		end)
		-- Turn the chevron back when it closes, however it closes.
		local close = openPopover
		openPopover = function()
			anim.to(chevron, { Rotation = 0 }, anim.fast())
			if close then
				close()
			end
		end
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

-- A text field under its label. The value applies on Enter or when the field loses focus.
function controls.textRow(parent: Instance, order: number, setting: any, value: string, onChange: (string) -> ())
	local r = row(parent, 54, order)
	label(r, setting.label, { Size = UDim2.new(1, 0, 0, 18) })
	local field = kit.new("Frame", {
		Name = "Field",
		Position = UDim2.fromOffset(0, 22),
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundColor3 = Theme.bg,
		Parent = r,
	}, { kit.corner(8) })
	field.MouseEnter:Connect(function()
		anim.to(field, { BackgroundColor3 = Theme.surface2 }, anim.fast())
	end)
	field.MouseLeave:Connect(function()
		anim.to(field, { BackgroundColor3 = Theme.bg }, anim.fast())
	end)
	local stroke = kit.stroke()
	stroke.Parent = field
	local current = value
	local box = kit.new("TextBox", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
		PlaceholderText = setting.placeholder or "",
		Text = current,
		TextSize = 12.5,
		FontFace = Theme.fonts.mono,
		ClearTextOnFocus = false,
		Parent = field,
	})
	box.Focused:Connect(function()
		anim.to(stroke, { Transparency = 0.7 }, anim.fast())
	end)
	box.FocusLost:Connect(function()
		anim.to(stroke, { Transparency = Theme.lineAlpha }, anim.fast())
		if box.Text ~= current then
			current = box.Text
			onChange(current)
		end
	end)
	return {
		Instance = r,
		Set = function(v: string)
			current = v
			if not box:IsFocused() then
				box.Text = v
			end
		end,
	}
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

-- The players in the server as a list: headshot, display name, @username and distance, with buttons per row
-- (setting.buttons = { { icon, hint, run(m, name), active?(m, name) } }). Clicking a row picks that player.
function controls.playerList(parent: Instance, order: number, m: any, setting: any, value: string, onChange: (string) -> ())
	local ROW_H = 46
	local r = kit.new("Frame", {
		Name = "PlayerList",
		LayoutOrder = order,
		BackgroundColor3 = Theme.bg,
		Size = UDim2.new(1, 0, 0, ROW_H + 8),
		Parent = parent,
	}, { kit.corner(10), kit.stroke() })
	local scroller = kit.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		ScrollBarThickness = 2,
		Parent = r,
	}, { kit.pad(4, 4, 4, 4), kit.list(2) })
	local empty = kit.new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		Text = "No one else is here yet",
		TextSize = 12.5,
		TextColor3 = Theme.faint,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
		Parent = r,
	})
	local current = value
	local rows: { [Player]: any } = {}

	local function paint(entry: any)
		local name = entry.player.Name
		local picked = name == current
		anim.to(entry.row, { BackgroundTransparency = if picked then 0 else 1 }, anim.fast())
		entry.display.TextColor3 = if picked then Theme.text else Theme.muted
		for _, b in entry.buttons do
			local on = b.spec.active and b.spec.active(m, name)
			anim.to(b.glyph, { TextColor3 = if on then Theme.bg else Theme.muted }, anim.fast())
			anim.to(b.button, { BackgroundColor3 = if on then Theme.text else Theme.raised, BackgroundTransparency = if on then 0 else 1 }, anim.fast())
		end
	end

	local function fit()
		local count = 0
		for _ in rows do
			count += 1
		end
		empty.Visible = count == 0
		r.Size = UDim2.new(1, 0, 0, math.clamp(count, 1, 5) * (ROW_H + 2) + 6)
	end

	local function add(target: Player)
		if target == Players.LocalPlayer or rows[target] then
			return
		end
		local row = kit.new("TextButton", {
			Name = target.Name,
			Size = UDim2.new(1, 0, 0, ROW_H),
			BackgroundColor3 = Theme.surface2,
			BackgroundTransparency = 1,
			Parent = scroller,
		}, { kit.corner(8) })
		local avatar = kit.new("ImageLabel", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(32, 32),
			BackgroundColor3 = Theme.raised,
			BackgroundTransparency = 0,
			Image = `rbxthumb://type=AvatarHeadShot&id={target.UserId}&w=48&h=48`,
			Parent = row,
		}, { kit.round() })
		local _ = avatar
		local display = kit.new("TextLabel", {
			Position = UDim2.fromOffset(50, 7),
			Size = UDim2.new(1, -140, 0, 17),
			Text = target.DisplayName,
			TextSize = 13,
			FontFace = Theme.fonts.medium,
			TextColor3 = Theme.muted,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		local sub = kit.new("TextLabel", {
			Position = UDim2.fromOffset(50, 24),
			Size = UDim2.new(1, -140, 0, 14),
			Text = "@" .. target.Name,
			TextSize = 11,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.regular,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = row,
		})
		local actions = kit.new("Frame", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(80, 30),
			BackgroundTransparency = 1,
			Parent = row,
		}, { kit.list(4, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
		local entry = { player = target, row = row, display = display, sub = sub, buttons = {} }
		for i, spec in setting.buttons or {} do
			local button = kit.new("TextButton", {
				Name = spec.hint or "Action",
				LayoutOrder = i,
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = Theme.raised,
				BackgroundTransparency = 1,
				Parent = actions,
			}, { kit.corner(8) })
			local glyph = kit.icon(button, spec.icon, 17, Theme.muted)
			glyph.AnchorPoint = Vector2.new(0.5, 0.5)
			glyph.Position = UDim2.fromScale(0.5, 0.5)
			button.MouseEnter:Connect(function()
				if not (spec.active and spec.active(m, target.Name)) then
					anim.to(button, { BackgroundTransparency = 0 }, anim.fast())
					anim.to(glyph, { TextColor3 = Theme.text }, anim.fast())
				end
			end)
			button.MouseLeave:Connect(function()
				paint(entry)
			end)
			controls.press(button)
			button.MouseButton1Click:Connect(function()
				spec.run(m, target.Name)
				paint(entry)
			end)
			table.insert(entry.buttons, { spec = spec, button = button, glyph = glyph })
		end
		row.MouseEnter:Connect(function()
			if target.Name ~= current then
				anim.to(row, { BackgroundTransparency = 0.5 }, anim.fast())
			end
		end)
		row.MouseLeave:Connect(function()
			paint(entry)
		end)
		row.MouseButton1Click:Connect(function()
			if target.Name ~= current then
				current = target.Name
				onChange(current)
				for _, other in rows do
					paint(other)
				end
			end
		end)
		rows[target] = entry
		paint(entry)
		fit()
	end

	local function remove(target: Player)
		local entry = rows[target]
		if entry then
			entry.row:Destroy()
			rows[target] = nil
			fit()
		end
	end

	for _, target in Players:GetPlayers() do
		add(target)
	end
	local joined = Players.PlayerAdded:Connect(add)
	local left = Players.PlayerRemoving:Connect(remove)
	-- Distances, once a second.
	local alive = true
	task.spawn(function()
		while alive do
			local me = util.root()
			for target, entry in rows do
				local them = util.root(target)
				local distance = if me and them then ` · {math.floor((them.Position - me.Position).Magnitude)}m` else ""
				entry.sub.Text = "@" .. target.Name .. distance
			end
			task.wait(1)
		end
	end)
	r.Destroying:Connect(function()
		alive = false
		joined:Disconnect()
		left:Disconnect()
	end)
	fit()

	return {
		Instance = r,
		Set = function(v: any)
			if type(v) == "string" then
				current = v
			end
			for _, entry in rows do
				paint(entry)
			end
		end,
	}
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
