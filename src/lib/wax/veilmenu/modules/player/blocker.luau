--!nonstrict
-- Blocker: stand right in front of a player and stay there, facing them, wherever they go. Mean.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Blocker",
	category = "Players",
	group = "Interact",
	icon = "person-circle-slash",
	description = "Stay right in front of someone, facing them, wherever they go. Mean.",
	settings = {
		{ id = "target", kind = "playerlist", label = "Block", default = "", buttons = {} },
		{ id = "distance", kind = "slider", label = "In front by", default = 2.5, min = 1, max = 10, step = 0.5, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local name = self:Get("target")
			local who = if name ~= "" then Players:FindFirstChild(name) else nil
			local them, root = who and util.root(who), util.root()
			if not them or not root then
				return
			end
			local h = util.humanoid(who)
			local ahead = if h and h.MoveDirection.Magnitude > 0.1 then h.MoveDirection else them.CFrame.LookVector
			local spot = them.Position + Vector3.new(ahead.X, 0, ahead.Z).Unit * self:Get("distance")
			root.CFrame = CFrame.lookAt(spot, Vector3.new(them.Position.X, spot.Y, them.Position.Z))
			root.AssemblyLinearVelocity = them.AssemblyLinearVelocity
		end))
	end,
})
