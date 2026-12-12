--!strict
local Registry = require("../../core/registry")

return Registry.define({
	name = "Gravity",
	category = "World",
	group = "Physics",
	icon = "arrow-large-down",
	description = "Change how strongly you fall. Moon jumps at low values.",
	settings = {
		{ id = "gravity", kind = "slider", label = "Gravity", default = 60, min = 5, max = 400, step = 5, suffix = " studs/s²" },
	} :: { any },
	info = function(self: any)
		return tostring(self:Get("gravity"))
	end,
	enable = function(self: any, maid: any)
		local original = workspace.Gravity
		workspace.Gravity = self:Get("gravity")
		maid:Give(workspace:GetPropertyChangedSignal("Gravity"):Connect(function()
			if workspace.Gravity ~= self:Get("gravity") then
				original = workspace.Gravity
				task.defer(function()
					if self.enabled then
						workspace.Gravity = self:Get("gravity")
					end
				end)
			end
		end))
		maid:Give(function()
			workspace.Gravity = original
		end)
	end,
	changed = function(self: any, _id: any, value: any)
		workspace.Gravity = value
	end,
})
