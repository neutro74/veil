--!strict
-- Tracker: always know where one player is: an arrow at the edge of the screen when they're off it, a marker
-- over them when they're on it, and how far away they are.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Tracker",
	category = "Players",
	group = "Interact",
	icon = "location-pin",
	description = "Keep track of one player: a marker over them, or an arrow pointing to them.",
	settings = {
		{ id = "target", kind = "playerlist", label = "Who", default = "", buttons = {} },
	} :: { any },
	info = function(self: any): string?
		local t = self:Get("target")
		return if t ~= "" then t else nil
	end,
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Tracker", 4))
		local pin = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(120, 34), BackgroundTransparency = 1, Parent = layer })
		local arrow = kit.icon(pin, "chevron-small-down", 18, Theme.text)
		arrow.AnchorPoint = Vector2.new(0.5, 1)
		arrow.Position = UDim2.fromScale(0.5, 1)
		arrow.TextStrokeTransparency = 0.4
		local label = kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 16), TextSize = 12, FontFace = Theme.fonts.semibold, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Center, Parent = pin })
		maid:Give(RunService.RenderStepped:Connect(function()
			local name = self:Get("target")
			local who = if name ~= "" then Players:FindFirstChild(name) else nil
			local root = if who and who:IsA("Player") then util.root(who :: Player) else nil
			pin.Visible = root ~= nil
			if not root or not who then
				return
			end
			local camera = util.camera()
			local view = camera.ViewportSize
			local point, on = camera:WorldToViewportPoint(root.Position + Vector3.new(0, 3.5, 0))
			label.Text = `{(who :: Player).DisplayName} · {math.floor(util.distance(root.Position))}m`
			if on then
				pin.Position = UDim2.fromOffset(point.X, point.Y)
				arrow.Rotation = 0
			else
				local dir = Vector2.new(point.X, point.Y) - view / 2
				if point.Z < 0 then
					dir = -dir
				end
				if dir.Magnitude < 1 then
					dir = Vector2.new(0, 1)
				end
				local unit = dir.Unit
				local sx = (view.X / 2 - 70) / math.max(math.abs(unit.X), 0.001)
				local sy = (view.Y / 2 - 50) / math.max(math.abs(unit.Y), 0.001)
				local at = view / 2 + unit * math.min(sx, sy)
				pin.Position = UDim2.fromOffset(at.X, at.Y)
				arrow.Rotation = math.deg(math.atan2(unit.Y, unit.X)) - 90
			end
		end))
	end,
})
