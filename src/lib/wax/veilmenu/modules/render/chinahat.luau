--!strict
-- China Hat: a cone over your head, in any colour or the rainbow. Only you see it.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "China Hat",
	category = "Visuals",
	group = "You",
	icon = "hat-toque",
	persist = true,
	description = "A cone hat over your head, in any colour or the rainbow. Only you see it.",
	settings = {
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "size", kind = "slider", label = "Size", default = 2.2, min = 1, max = 5, step = 0.1, suffix = " studs" },
		{ id = "height", kind = "slider", label = "Height", default = 0.7, min = 0.2, max = 2.5, step = 0.1, suffix = " studs" },
		{ id = "alpha", kind = "slider", label = "See-through", default = 35, min = 0, max = 90, step = 5, suffix = "%" },
		{ id = "spin", kind = "toggle", label = "Spin the colours", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local cone = Instance.new("ConeHandleAdornment")
		cone.Name = "VeilChinaHat"
		cone.ZIndex = 1
		cone.Parent = hud.world
		local rim = Instance.new("CylinderHandleAdornment")
		rim.Name = "VeilChinaHatRim"
		rim.Height = 0.04
		rim.Parent = hud.world
		maid:Give(cone)
		maid:Give(rim)
		maid:Give(RunService.RenderStepped:Connect(function()
			local character = util.character()
			local head = if character then character:FindFirstChild("Head") else nil
			local show = head ~= nil and head:IsA("BasePart") and (head :: BasePart).LocalTransparencyModifier < 0.9
			cone.Visible = show
			rim.Visible = show
			if not show or not head then
				return
			end
			local h = head :: BasePart
			local size = self:Get("size")
			local base = CFrame.new(0, h.Size.Y / 2 + 0.05, 0)
			cone.Adornee = h
			cone.Radius = size
			cone.Height = self:Get("height")
			-- The cone's tip points along its CFrame's look: turn it to point up.
			cone.CFrame = base * CFrame.Angles(math.rad(-90), 0, 0)
			rim.Adornee = h
			rim.Radius = size
			rim.CFrame = base * CFrame.Angles(math.rad(90), 0, 0)
			local offset = if self:Get("spin") then 0 else 0.5
			cone.Color3 = controls.color(self:Get("color"), offset)
			rim.Color3 = controls.color(self:Get("color"), offset + 0.15)
			local alpha = self:Get("alpha") / 100
			cone.Transparency = alpha
			rim.Transparency = math.min(alpha * 0.6, 0.9)
		end))
	end,
})
