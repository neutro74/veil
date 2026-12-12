--!strict
-- Hover Names (Infinite Yield 6.5's "hovername", MIT, (c) 2026 EdgeIY): point at someone to see who they are.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Hover Names",
	category = "Visuals",
	group = "Players",
	icon = "cursor-stars",
	persist = true,
	description = "Point at a player to see their name, health and distance.",
	enable = function(_self: any, maid: any)
		local card = maid:Give(kit.new("Frame", {
			Name = "HoverName",
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.15,
			Visible = false,
			ZIndex = 20,
			Parent = hud.screen,
		}, { kit.corner(8), kit.stroke(), kit.pad(9, 9, 5, 6), kit.list(1) }))
		local name = kit.new("TextLabel", { LayoutOrder = 1, AutomaticSize = Enum.AutomaticSize.XY, TextSize = 13, FontFace = Theme.fonts.semibold, ZIndex = 20, Parent = card })
		local sub = kit.new("TextLabel", { LayoutOrder = 2, AutomaticSize = Enum.AutomaticSize.XY, TextSize = 11, TextColor3 = Theme.muted, FontFace = Theme.fonts.mono, ZIndex = 20, Parent = card })
		local box = maid:Give(Instance.new("SelectionBox"))
		box.LineThickness = 0.03
		box.Color3 = Theme.text
		box.Transparency = 0.4
		box.Parent = hud.world
		maid:Give(RunService.RenderStepped:Connect(function()
			local hit = util.mouseHit(1000)
			local model = if hit then hit.Instance:FindFirstAncestorOfClass("Model") else nil
			local target = if model then Players:GetPlayerFromCharacter(model) else nil
			if not target or target == util.player then
				card.Visible = false
				box.Adornee = nil
				return
			end
			local humanoid = util.humanoid(target)
			local root = util.root(target)
			name.Text = `{target.DisplayName}  <font color="{Theme.hex(Theme.faint)}">@{target.Name}</font>`
			name.RichText = true
			sub.Text = `{if humanoid then math.floor(humanoid.Health) else 0} hp · {if root then math.floor(util.distance(root.Position)) else 0}m`
			local mouse = UserInputService:GetMouseLocation()
			card.Position = UDim2.fromOffset(mouse.X + 16, mouse.Y + 8)
			card.Visible = true
			box.Adornee = model
		end))
	end,
})
