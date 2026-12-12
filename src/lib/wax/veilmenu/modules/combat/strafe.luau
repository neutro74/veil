--!strict
-- Target Strafe: while held, you circle the nearest enemy at a set distance, so you're hard to hit while you keep
-- hitting them.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local targeting = require("./targeting")

return Registry.define({
	name = "Target Strafe",
	category = "Combat",
	group = "Melee",
	icon = "two-arrows-loop-clockwise",
	description = "Hold a key to circle the nearest enemy, dodging while you fight.",
	settings = {
		{ id = "hold", kind = "key", label = "Hold", default = "LeftAlt" },
		{ id = "radius", kind = "slider", label = "Distance", default = 7, min = 2, max = 30, step = 0.5, suffix = " studs" },
		{ id = "speed", kind = "slider", label = "Speed", default = 1.4, min = 0.2, max = 5, step = 0.1, suffix = " turns/s" },
		{ id = "range", kind = "slider", label = "Range", default = 40, min = 5, max = 200, step = 5, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local angle = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			local held = self:Get("hold") == "None" or UserInputService:IsKeyDown((Enum.KeyCode :: any)[self:Get("hold")] or Enum.KeyCode.LeftAlt)
			if not held then
				return
			end
			local p = targeting.nearest(self:Get("range"))
			local them, root = if p then util.root(p) else nil, util.root()
			if not them or not root then
				return
			end
			angle += dt * self:Get("speed") * math.pi * 2
			local r = self:Get("radius")
			local spot = them.Position + Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r)
			spot = Vector3.new(spot.X, root.Position.Y, spot.Z)
			root.CFrame = CFrame.lookAt(spot, Vector3.new(them.Position.X, spot.Y, them.Position.Z))
		end))
	end,
})
