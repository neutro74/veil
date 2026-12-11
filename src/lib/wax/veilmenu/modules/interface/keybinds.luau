--!strict
-- A small panel listing every bound module, lit when it's on.
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Keybinds",
	category = "Settings",
	icon = "keyboard",
	persist = true,
	description = "A panel of your keybinds and what's on.",
	settings = {
		{ id = "onlyOn", kind = "toggle", label = "Only show what's on", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = maid:Give(kit.new("Frame", {
			Name = "Keybinds",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 16, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromOffset(190, 0),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.35,
			Parent = hud.screen,
		}, { kit.corner(Theme.radiusMd), kit.pad(12, 12, 10, 10), kit.list(2) }))
		kit.new("TextLabel", {
			Name = "Title",
			LayoutOrder = 0,
			Size = UDim2.new(1, 0, 0, 20),
			Text = "KEYBINDS",
			TextSize = 10.5,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.semibold,
			Parent = panel,
		})
		local rows: { [any]: Frame } = {}
		local function render()
			for _, row in rows do
				row:Destroy()
			end
			table.clear(rows)
			local order = 0
			for _, m in Registry.modules do
				if m.toggleable and m.key ~= "None" and (m.enabled or not self:Get("onlyOn")) then
					order += 1
					local row = kit.new("Frame", {
						Name = m.name,
						LayoutOrder = order,
						Size = UDim2.new(1, 0, 0, 20),
						BackgroundTransparency = 1,
						Parent = panel,
					})
					local icon = kit.icon(row, m.icon or "cube", 14, if m.enabled then Theme.text else Theme.faint)
					icon.AnchorPoint = Vector2.new(0, 0.5)
					icon.Position = UDim2.new(0, 0, 0.5, 0)
					kit.new("TextLabel", {
						Position = UDim2.fromOffset(22, 0),
						Size = UDim2.new(1, -70, 1, 0),
						Text = m.name,
						TextSize = 12.5,
						TextColor3 = if m.enabled then Theme.text else Theme.faint,
						Parent = row,
					})
					kit.new("TextLabel", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.new(1, 0, 0, 0),
						Size = UDim2.new(0, 50, 1, 0),
						Text = util.keyName(m.key),
						TextSize = 11,
						TextColor3 = if m.enabled then Theme.muted else Theme.faint,
						FontFace = Theme.fonts.mono,
						TextXAlignment = Enum.TextXAlignment.Right,
						Parent = row,
					})
					rows[m] = row
				end
			end
			panel.Visible = order > 0
		end
		render()
		self.render = render
		anim.hide(panel)
		anim.fade(panel, true, anim.slow())
		maid:Give(Registry.Changed:Connect(function(_m, what)
			if what == "enabled" or what == "key" then
				render()
			end
		end))
		maid:Give(Theme.Changed:Connect(render))
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.render then
			self.render()
		end
	end,
})
