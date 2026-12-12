--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Spider",
	category = "Movement",
	group = "Moving",
	icon = "person-climbing",
	description = "Walk into a wall to climb it.",
	settings = {
		{ id = "speed", kind = "slider", label = "Climb speed", default = 24, min = 8, max = 80, step = 2, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		maid:Give(RunService.Heartbeat:Connect(function()
			local character = util.character()
			local root = util.root()
			local humanoid = util.humanoid()
			if not character or not root or not humanoid then
				return
			end
			local move = humanoid.MoveDirection
			if move.Magnitude < 0.1 then
				return
			end
			params.FilterDescendantsInstances = { character }
			local hit = workspace:Raycast(root.Position, move.Unit * 2.4, params)
			if hit and math.abs(hit.Normal.Y) < 0.5 then
				local v = root.AssemblyLinearVelocity
				root.AssemblyLinearVelocity = Vector3.new(v.X, self:Get("speed"), v.Z)
			end
		end))
	end,
})
