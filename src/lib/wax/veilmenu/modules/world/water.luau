--!strict
-- Clear Water: see straight through lakes and the sea, with no waves or reflections in the way.
local Registry = require("../../core/registry")

return Registry.define({
	name = "Clear Water",
	category = "World",
	group = "Lighting",
	icon = "fish",
	persist = true,
	description = "See straight through water: no murk, waves or reflections.",
	settings = {
		{ id = "clarity", kind = "slider", label = "Clarity", default = 100, min = 0, max = 100, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local terrain = workspace.Terrain
		local saved = { terrain.WaterTransparency, terrain.WaterReflectance, terrain.WaterWaveSize, terrain.WaterWaveSpeed }
		local function apply()
			local k = self:Get("clarity") / 100
			terrain.WaterTransparency = saved[1] + (1 - saved[1]) * k
			terrain.WaterReflectance = saved[2] * (1 - k)
			terrain.WaterWaveSize = saved[3] * (1 - k)
			terrain.WaterWaveSpeed = saved[4] * (1 - k)
		end
		apply()
		self.apply = apply
		maid:Give(function()
			terrain.WaterTransparency, terrain.WaterReflectance, terrain.WaterWaveSize, terrain.WaterWaveSpeed = saved[1], saved[2], saved[3], saved[4]
		end)
	end,
	changed = function(self: any)
		if self.apply then
			self.apply()
		end
	end,
})
