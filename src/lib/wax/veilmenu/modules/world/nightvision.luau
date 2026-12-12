--!strict
-- Night Vision: see in the dark, with a green tint like goggles (or none).
local Lighting = game:GetService("Lighting")
local Registry = require("../../core/registry")

return Registry.define({
	name = "Night Vision",
	category = "World",
	group = "Lighting",
	icon = "moon-with-stars",
	key = "None",
	description = "See in the dark, with a goggle-green tint or none.",
	settings = {
		{ id = "tint", kind = "choice", label = "Tint", default = "Green", options = { "Green", "None", "Blue" } },
		{ id = "strength", kind = "slider", label = "Strength", default = 70, min = 10, max = 100, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local grade = maid:Give(Instance.new("ColorCorrectionEffect"))
		grade.Name = "VeilNightVision"
		grade.Parent = Lighting
		local ambient, outdoor = Lighting.Ambient, Lighting.OutdoorAmbient
		maid:Give(function()
			Lighting.Ambient, Lighting.OutdoorAmbient = ambient, outdoor
		end)
		local function apply()
			local k = self:Get("strength") / 100
			local tint = self:Get("tint")
			grade.TintColor = if tint == "Green" then Color3.fromRGB(150, 255, 160) elseif tint == "Blue" then Color3.fromRGB(170, 210, 255) else Color3.new(1, 1, 1)
			grade.Brightness = 0.15 * k
			grade.Contrast = 0.1 * k
			grade.Saturation = if tint == "None" then 0 else -0.6 * k
			local lift = Color3.fromRGB(120, 120, 120):Lerp(Color3.new(1, 1, 1), k * 0.5)
			Lighting.Ambient = lift
			Lighting.OutdoorAmbient = lift
		end
		apply()
		self.apply = apply
	end,
	changed = function(self: any)
		if self.apply then
			self.apply()
		end
	end,
})
