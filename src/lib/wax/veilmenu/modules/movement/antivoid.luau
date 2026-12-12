--!strict
-- Catches you when you fall out of the map (or off it for too long) and puts you back where you last stood.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Anti Void",
	category = "Movement",
	group = "Safety",
	icon = "shield-check",
	persist = true,
	description = "Fall out of the map and you're put back where you last stood.",
	settings = {
		{ id = "fall", kind = "slider", label = "Catch after falling for", default = 3, min = 1, max = 10, step = 0.5, suffix = " s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local safe: CFrame? = nil
		local fallingSince: number? = nil
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local humanoid = util.humanoid()
			local root = util.root()
			if not humanoid or not root or humanoid.Health <= 0 then
				return
			end
			local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
			elapsed += dt
			if grounded then
				fallingSince = nil
				if elapsed > 0.25 then
					elapsed = 0
					safe = root.CFrame
				end
				return
			end
			fallingSince = fallingSince or os.clock()
			local voidLine = workspace.FallenPartsDestroyHeight + 40
			local tooLow = root.Position.Y < voidLine
			local tooLong = os.clock() - (fallingSince :: number) > self:Get("fall") and root.AssemblyLinearVelocity.Y < -60
			if (tooLow or tooLong) and safe then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = (safe :: CFrame) + Vector3.new(0, 3, 0)
				fallingSince = nil
				Registry.notify("Anti Void", "Caught you. Back where you were standing.")
			end
		end))
	end,
})
