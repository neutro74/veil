--!strict
-- Fake Lag: to everyone else you stutter and teleport around like you're on terrible internet, which makes you
-- very hard to hit. Your position is held still for a moment, then let go, over and over.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Fake Lag",
	category = "Character",
	group = "Protection",
	icon = "wifi-signal-poor",
	description = "Others see you stutter and teleport like you're lagging, so you're hard to hit.",
	settings = {
		{ id = "hold", kind = "slider", label = "Freeze for", default = 0.35, min = 0.1, max = 1.5, step = 0.05, suffix = " s" },
		{ id = "free", kind = "slider", label = "Then move for", default = 0.25, min = 0.05, max = 1.5, step = 0.05, suffix = " s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local held = false
		local clock = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			clock += dt
			local root = util.root()
			if not root then
				return
			end
			local limit = if held then self:Get("hold") else self:Get("free")
			if clock >= limit then
				clock = 0
				held = not held
				-- Anchored, your client stops sending your position; everyone sees you stuck, then jump ahead.
				root.Anchored = held
			end
		end))
		maid:Give(function()
			local root = util.root()
			if root then
				root.Anchored = false
			end
		end)
	end,
})
