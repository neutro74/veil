--!strict
-- Compass: a strip at the top of the screen with the directions and degrees, turning as you look around.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local MARKS = { [0] = "N", [45] = "NE", [90] = "E", [135] = "SE", [180] = "S", [225] = "SW", [270] = "W", [315] = "NW" }

return Registry.define({
	name = "Compass",
	category = "Visuals",
	group = "Screen",
	icon = "compass",
	persist = true,
	description = "A compass strip at the top of the screen that turns as you look around.",
	settings = {
		{ id = "width", kind = "slider", label = "Width", default = 420, min = 200, max = 900, step = 20, suffix = " px" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Compass", 3))
		local strip = kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.fromOffset(420, 34),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			Parent = layer,
		})
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.15, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) })
		local labels: { [number]: TextLabel } = {}
		for deg = 0, 345, 15 do
			local mark = MARKS[deg]
			labels[deg] = kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(40, 30),
				Text = mark or tostring(deg),
				TextSize = if mark then (if #mark == 1 then 15 else 12) else 10,
				FontFace = if mark then Theme.fonts.bold else Theme.fonts.mono,
				TextColor3 = if mark then Theme.text else Theme.faint,
				TextStrokeTransparency = 0.6,
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = strip,
			})
		end
		local caret = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 30), Size = UDim2.fromOffset(2, 6), BackgroundColor3 = Theme.text, Parent = strip })
		local _ = caret
		maid:Give(RunService.RenderStepped:Connect(function()
			local view = workspace.CurrentCamera.ViewportSize
			local width = self:Get("width")
			strip.Size = UDim2.fromOffset(width, 38)
			strip.Position = UDim2.fromOffset(view.X / 2, 58)
			local look = workspace.CurrentCamera.CFrame.LookVector
			local heading = (math.deg(math.atan2(look.X, -look.Z)) + 360) % 360
			local pxPerDeg = width / 150
			for deg, label in labels do
				local diff = ((deg - heading + 540) % 360) - 180
				label.Visible = math.abs(diff) < 75
				label.Position = UDim2.fromOffset(width / 2 + diff * pxPerDeg, 2)
				label.TextTransparency = math.clamp((math.abs(diff) - 45) / 30, 0, 1)
			end
		end))
	end,
})
