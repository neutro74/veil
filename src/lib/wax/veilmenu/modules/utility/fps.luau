--!strict
-- FPS Cap: sets the client frame cap through the executor, and puts it back when turned off.
local Registry = require("../../core/registry")
local env = require("../../core/env")

return Registry.define({
	name = "FPS Cap",
	category = "Utility",
	group = "Client",
	icon = "speedometer",
	description = "Caps the client's frame rate. Lower is cooler; higher is smoother.",
	settings = {
		{ id = "fps", kind = "slider", label = "Frames per second", default = 144, min = 30, max = 360, step = 10 },
	} :: { any },
	info = function(self: any): string?
		return tostring(self:Get("fps"))
	end,
	enable = function(self: any, maid: any)
		local setter = env.get("setfpscap")
		if type(setter) ~= "function" then
			Registry.notify("FPS Cap", "This executor can't set the frame cap.", "bad")
			return
		end
		local getter = env.get("getfpscap")
		local original = nil
		if type(getter) == "function" then
			local ok, value = pcall(getter)
			if ok and type(value) == "number" then
				original = value
			end
		end
		local function apply()
			pcall(setter, self:Get("fps"))
		end
		apply()
		self.apply = apply
		maid:Give(function()
			if original then
				pcall(setter, original)
			end
			self.apply = nil
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
