--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Crosshair",
	category = "Visuals",
	group = "You",
	icon = "crosshairs",
	persist = true,
	description = "A clean crosshair in the middle of the screen.",
	settings = {
		{ id = "style", kind = "choice", label = "Style", default = "Cross", options = { "Cross", "Dot", "Circle" } },
		{ id = "size", kind = "slider", label = "Size", default = 8, min = 3, max = 24, step = 1, suffix = " px" },
		{ id = "gap", kind = "slider", label = "Gap", default = 4, min = 0, max = 16, step = 1, suffix = " px" },
		{ id = "thickness", kind = "slider", label = "Thickness", default = 2, min = 1, max = 5, step = 1, suffix = " px" },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "spin", kind = "toggle", label = "Spin", default = false },
		{ id = "outline", kind = "toggle", label = "Dark outline", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local centre = maid:Give(kit.new("Frame", {
			Name = "Crosshair",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(1, 1),
			BackgroundTransparency = 1,
			Parent = hud.screen,
		}))
		local function stroke(object: GuiObject)
			if self:Get("outline") then
				kit.stroke(0.4, Color3.new(0, 0, 0), 1).Parent = object
			end
		end
		local function draw()
			for _, child in centre:GetChildren() do
				child:Destroy()
			end
			local color = controls.color(self:Get("color"))
			local size, gap, thickness = self:Get("size"), self:Get("gap"), self:Get("thickness")
			local style = self:Get("style")
			if style == "Cross" then
				for i = 0, 3 do
					local horizontal = i % 2 == 0
					local sign = if i < 2 then 1 else -1
					local offset = gap + size / 2
					local bar = kit.new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = if horizontal then UDim2.fromOffset(sign * offset, 0) else UDim2.fromOffset(0, sign * offset),
						Size = if horizontal then UDim2.fromOffset(size, thickness) else UDim2.fromOffset(thickness, size),
						BackgroundColor3 = color,
						Parent = centre,
					})
					stroke(bar)
				end
			elseif style == "Dot" then
				local d = kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(thickness + 2, thickness + 2),
					BackgroundColor3 = color,
					Parent = centre,
				}, { kit.round() })
				stroke(d)
			else
				local diameter = (gap + size) * 2
				kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(diameter, diameter),
					BackgroundTransparency = 1,
					Parent = centre,
				}, { kit.round(), kit.stroke(0, color, thickness) })
				kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(2, 2),
					BackgroundColor3 = color,
					Parent = centre,
				}, { kit.round() })
			end
		end
		draw()
		self.draw = draw
		maid:Give(Theme.Changed:Connect(draw))
		maid:Give(RunService.RenderStepped:Connect(function(dt: number)
			centre.Rotation = if self:Get("spin") then (centre.Rotation + dt * 90) % 360 else 0
		end))
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.draw then
			self.draw()
		end
	end,
})
