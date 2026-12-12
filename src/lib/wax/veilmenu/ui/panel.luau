--!strict
-- Floating tool windows (Remote Spy, Chat Logs): a titled, draggable panel in its own ScreenGui, above the HUD
-- and below the menu, with icon buttons in the title bar. It opens and closes with the menu's motion.
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Theme = require("../core/theme")
local env = require("../core/env")
local kit = require("./kit")
local anim = require("./anim")
local controls = require("./controls")

local Panel = {}

export type Options = {
	name: string,
	title: string,
	icon: string?,
	width: number,
	height: number,
	onClose: (() -> ())?,
}

function Panel.new(options: Options): any
	local gui = kit.new("ScreenGui", {
		Name = "VeilMenu" .. options.name,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 999,
		Parent = env.guiParent(),
	})
	Theme.root(gui)
	local camera = Workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1366, 768)
	local holder = kit.new("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(view.X / 2, view.Y / 2),
		Size = UDim2.fromOffset(options.width, options.height),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	local scale = kit.new("UIScale", { Parent = holder })
	scale.Scale = math.min(1, (view.X - 40) / options.width, (view.Y - 40) / options.height)
	kit.shadow(holder, Theme.radius, 0)
	local frame = kit.new("Frame", {
		Name = "Panel",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.bg,
		ZIndex = 1,
		Parent = holder,
	}, { kit.corner(Theme.radius), kit.stroke() })

	local bar = kit.new("Frame", { Name = "Bar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), Parent = frame })
	local icon = kit.icon(bar, options.icon or "cube", 18, Theme.text)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 16, 0.5, 0)
	local title = kit.new("TextLabel", {
		Position = UDim2.fromOffset(44, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 48),
		Text = options.title,
		TextSize = 15,
		FontFace = Theme.fonts.bold,
		Parent = bar,
	})
	local status = kit.new("TextLabel", {
		Name = "Status",
		Position = UDim2.fromOffset(44 + kit.textWidth(options.title, 15, true) + 14, 0),
		Size = UDim2.new(0, 220, 0, 48),
		Text = "",
		TextSize = 12,
		TextColor3 = Theme.faint,
		FontFace = Theme.fonts.regular,
		RichText = true,
		Parent = bar,
	})
	local _ = title
	local tools = kit.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(240, 30),
		BackgroundTransparency = 1,
		Parent = bar,
	}, { kit.list(2, true, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center) })
	kit.new("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 1),
		BackgroundColor3 = Theme.line,
		BackgroundTransparency = Theme.lineAlpha,
		Parent = frame,
	})
	local body = kit.new("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 49),
		Size = UDim2.new(1, 0, 1, -49),
		ClipsDescendants = true,
		Parent = frame,
	})

	-- Dragging by the title bar.
	local connections: { RBXScriptConnection } = {}
	local dragging, start, origin = false, Vector2.zero, UDim2.new()
	table.insert(connections, bar.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			start = Vector2.new(input.Position.X, input.Position.Y)
			origin = holder.Position
		end
	end))
	table.insert(connections, UserInputService.InputChanged:Connect(function(input: InputObject)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - start
			holder.Position = UDim2.new(origin.X.Scale, origin.X.Offset + delta.X, origin.Y.Scale, origin.Y.Offset + delta.Y)
		end
	end))
	table.insert(connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))

	local api = { gui = gui, holder = holder, frame = frame, body = body, tools = tools }
	local order = 0

	-- An icon button in the title bar; returns the button and its glyph.
	function api.button(glyph: string, hint: string, onClick: () -> ()): (TextButton, TextLabel)
		order += 1
		local button = kit.new("TextButton", {
			Name = hint,
			LayoutOrder = order,
			Size = UDim2.fromOffset(30, 30),
			BackgroundColor3 = Theme.surface2,
			BackgroundTransparency = 1,
			Parent = tools,
		}, { kit.corner(8) })
		local g = kit.icon(button, glyph, 17, Theme.muted)
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Position = UDim2.fromScale(0.5, 0.5)
		button.MouseEnter:Connect(function()
			anim.to(button, { BackgroundTransparency = 0 }, anim.fast())
			anim.to(g, { TextColor3 = Theme.text }, anim.fast())
		end)
		button.MouseLeave:Connect(function()
			anim.to(button, { BackgroundTransparency = 1 }, anim.fast())
			anim.to(g, { TextColor3 = Theme.muted }, anim.fast())
		end)
		controls.press(button)
		button.MouseButton1Click:Connect(onClick)
		return button, g
	end

	function api.status(text: string)
		status.Text = text
	end

	local closed = false
	function api.destroy()
		if closed then
			return
		end
		closed = true
		for _, c in connections do
			c:Disconnect()
		end
		anim.fade(holder, false, anim.fast())
		anim.to(scale, { Scale = scale.Scale * 0.95 }, anim.fast())
		task.delay(0.16, function()
			gui:Destroy()
		end)
	end

	local closeButton = api.button("x", "Close", function()
		if options.onClose then
			options.onClose()
		else
			api.destroy()
		end
	end)
	-- Always the rightmost.
	closeButton.LayoutOrder = 10000

	-- Open: rise and fade in.
	anim.hide(holder)
	local rest = holder.Position
	holder.Position = rest + UDim2.fromOffset(0, 12)
	local full = scale.Scale
	scale.Scale = full * 0.95
	anim.fade(holder, true, anim.ease())
	anim.to(holder, { Position = rest }, anim.slow())
	anim.to(scale, { Scale = full }, anim.slow())
	return api
end

return Panel
