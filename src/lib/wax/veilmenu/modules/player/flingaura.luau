--!nonstrict
-- Fling Aura: you look and move normally, but anyone who comes close gets thrown. Your velocity is spiked for
-- each physics step while someone's within range (Infinite Yield's walkfling, only when it counts).
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local targeting = require("../combat/targeting")

return Registry.define({
	name = "Fling Aura",
	category = "Players",
	group = "Interact",
	icon = "lightning-bolt",
	description = "Look normal; anyone who walks into you gets thrown.",
	settings = {
		{ id = "range", kind = "slider", label = "Range", default = 6, min = 2, max = 20, step = 0.5, suffix = " studs" },
		{ id = "teammates", kind = "toggle", label = "Teammates too", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local held: Vector3? = nil
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			if not root or not targeting.nearest(self:Get("range"), self:Get("teammates")) then
				return
			end
			local v = root.AssemblyLinearVelocity
			held = v
			root.AssemblyLinearVelocity = v * 10000 + Vector3.new(0, 10000, 0)
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			local root = util.root()
			if held and root then
				root.AssemblyLinearVelocity = held
			end
		end))
		maid:Give(RunService.Stepped:Connect(function()
			local root = util.root()
			if held and root then
				root.AssemblyLinearVelocity = held
			end
			held = nil
		end))
	end,
})
