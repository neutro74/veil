--!nonstrict
-- No Fall Damage: just before you hit the ground from a long fall, your speed is taken away, so the landing is
-- soft for the game too.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "No Fall Damage",
	category = "Character",
	group = "Protection",
	icon = "person-falling",
	description = "Long falls land softly: your speed is taken away just before the ground.",
	settings = {
		{ id = "above", kind = "slider", label = "When falling faster than", default = 60, min = 20, max = 200, step = 5, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			local root, character, humanoid = util.root(), util.character(), util.humanoid()
			if not root or not character or not humanoid then
				return
			end
			local v = root.AssemblyLinearVelocity
			if v.Y > -self:Get("above") then
				return
			end
			params.FilterDescendantsInstances = { character }
			local reach = -v.Y * dt * 3 + humanoid.HipHeight + root.Size.Y / 2 + 1
			if workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) then
				root.AssemblyLinearVelocity = Vector3.new(v.X, -2, v.Z)
			end
		end))
	end,
})
