--!strict
local Registry = require("../../core/registry")
local Notify = require("../../ui/notify")

return Registry.define({
	name = "Notifications",
	category = "Settings",
	icon = "bell",
	persist = true,
	default = true,
	description = "Little cards in the corner when something happens.",
	settings = {
		{ id = "toggles", kind = "toggle", label = "When a module turns on or off", default = true },
		{ id = "duration", kind = "slider", label = "How long they stay", default = 2.5, min = 1, max = 8, step = 0.5, suffix = " s" },
	} :: { any },
	enable = function(self: any, maid: any)
		Notify.enabled = true
		Notify.duration = self:Get("duration")
		maid:Give(Registry.Changed:Connect(function(m, what)
			if what == "enabled" and Registry.ready and self:Get("toggles") and m.toggleable and m.category ~= "Settings" then
				Notify.push(m.name, if m.enabled then "On" else "Off", if m.enabled then "good" else nil, 1.6)
			end
		end))
		maid:Give(function()
			Notify.enabled = false
			Notify.clear()
		end)
	end,
	changed = function(_self: any, id: any, value: any)
		if id == "duration" then
			Notify.duration = value
		end
	end,
})
