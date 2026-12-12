--!nonstrict
-- Lantern: a light around you, for dark maps and horror games. Only you see it.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Lantern",
	category = "Character",
	group = "Body",
	icon = "lightning-bolt",
	persist = true,
	description = "A light that follows you around dark maps and horror games. Only you see it.",
	settings = {
		{ id = "range", kind = "slider", label = "Reach", default = 30, min = 8, max = 60, step = 2, suffix = " studs" },
		{ id = "brightness", kind = "slider", label = "Brightness", default = 2, min = 0.5, max = 6, step = 0.5 },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
	} :: { any },
	enable = function(self: any, maid: any)
		local light = maid:Give(Instance.new("PointLight"))
		light.Shadows = false
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			if root and light.Parent ~= root then
				light.Parent = root
			end
			light.Range = self:Get("range")
			light.Brightness = self:Get("brightness")
			light.Color = controls.color(self:Get("color"))
		end))
	end,
})
