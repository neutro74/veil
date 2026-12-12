--!strict
-- Speedometer: how fast you're going, your height, and where you are, in a small card.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Speedometer",
	category = "Visuals",
	group = "Screen",
	icon = "two-rulers-cursor",
	persist = true,
	description = "Your speed, height and position in a small card.",
	settings = {
		{ id = "position", kind = "toggle", label = "Show position", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Speedometer", 3))
		local card = kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(200, 54),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.1,
			Parent = layer,
		}, { kit.corner(12), kit.stroke() })
		local speed = kit.new("TextLabel", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(0.5, -14, 0, 24), Text = "0", TextSize = 22, FontFace = Theme.fonts.bold, Parent = card })
		kit.new("TextLabel", { Position = UDim2.fromOffset(14, 32), Size = UDim2.new(0.5, -14, 0, 14), Text = "studs/s", TextSize = 11, TextColor3 = Theme.faint, FontFace = Theme.fonts.regular, Parent = card })
		local height = kit.new("TextLabel", { Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.new(0.5, -14, 0, 24), Text = "0", TextSize = 22, FontFace = Theme.fonts.bold, TextXAlignment = Enum.TextXAlignment.Right, Parent = card })
		local where = kit.new("TextLabel", { Position = UDim2.new(0.5, 0, 0, 32), Size = UDim2.new(0.5, -14, 0, 14), Text = "high", TextSize = 11, TextColor3 = Theme.faint, FontFace = Theme.fonts.mono, TextXAlignment = Enum.TextXAlignment.Right, Parent = card })
		local smooth = 0
		maid:Give(RunService.RenderStepped:Connect(function()
			local view = workspace.CurrentCamera.ViewportSize
			card.Position = UDim2.fromOffset(view.X / 2, view.Y - 96)
			local root = util.root()
			if not root then
				return
			end
			local v = root.AssemblyLinearVelocity
			smooth += (Vector3.new(v.X, 0, v.Z).Magnitude - smooth) * 0.2
			speed.Text = tostring(math.floor(smooth + 0.5))
			height.Text = tostring(math.floor(root.Position.Y + 0.5))
			local p = root.Position
			where.Text = if self:Get("position") then `{math.floor(p.X)}, {math.floor(p.Z)}` else "high"
		end))
	end,
})
