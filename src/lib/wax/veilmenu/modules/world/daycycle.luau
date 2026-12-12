--!strict
-- Day Cycle: time runs as fast as you like: sunrise to sunset in a minute, on your screen.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")

return Registry.define({
	name = "Day Cycle",
	category = "World",
	group = "Lighting",
	icon = "sun",
	persist = true,
	description = "Time runs fast: watch the sun rise and set over a minute or two.",
	settings = {
		{ id = "length", kind = "slider", label = "A whole day takes", default = 90, min = 10, max = 600, step = 10, suffix = " s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local start = Lighting.ClockTime
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			Lighting.ClockTime = (Lighting.ClockTime + dt * 24 / self:Get("length")) % 24
		end))
		maid:Give(function()
			Lighting.ClockTime = start
		end)
	end,
})
