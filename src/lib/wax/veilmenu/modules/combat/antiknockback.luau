--!strict
-- Anti Knockback: hits, explosions and pushes don't throw you around: any sudden kick to your speed that you
-- didn't make is taken back.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Anti Knockback",
	category = "Combat",
	group = "Defence",
	icon = "shield-check",
	description = "Hits, explosions and pushes don't knock you back.",
	settings = {
		{ id = "keep", kind = "slider", label = "Knockback kept", default = 0, min = 0, max = 80, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local last = Vector3.zero
		maid:Give(RunService.Heartbeat:Connect(function()
			local root, humanoid = util.root(), util.humanoid()
			if not root or not humanoid then
				return
			end
			local v = root.AssemblyLinearVelocity
			local walk = humanoid.MoveDirection * humanoid.WalkSpeed
			local flat = Vector3.new(v.X, 0, v.Z)
			-- Faster than walking, and a sudden change: someone else did that.
			if flat.Magnitude > humanoid.WalkSpeed * 1.6 and (v - last).Magnitude > 25 then
				local k = self:Get("keep") / 100
				local kept = walk:Lerp(flat, k)
				root.AssemblyLinearVelocity = Vector3.new(kept.X, math.min(v.Y, 50 * k + 1), kept.Z)
			end
			last = root.AssemblyLinearVelocity
		end))
	end,
})
