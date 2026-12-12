--!nonstrict
-- Wall TP: run into a wall and you're put on top of it (or over it), Infinite Yield style.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Wall TP",
	category = "Movement",
	group = "Moving",
	icon = "person-climbing",
	description = "Run into a wall and you pop up on top of it.",
	settings = {
		{ id = "max", kind = "slider", label = "Walls up to", default = 60, min = 5, max = 300, step = 5, suffix = " studs tall" },
	} :: { any },
	enable = function(self: any, maid: any)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local cooldown = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			local root, humanoid, character = util.root(), util.humanoid(), util.character()
			if not root or not humanoid or not character or os.clock() < cooldown or humanoid.MoveDirection.Magnitude < 0.1 then
				return
			end
			params.FilterDescendantsInstances = { character }
			local dir = Vector3.new(humanoid.MoveDirection.X, 0, humanoid.MoveDirection.Z).Unit
			local hit = workspace:Raycast(root.Position, dir * 2.5, params)
			if not hit or math.abs(hit.Normal.Y) > 0.3 then
				return
			end
			local from = hit.Position + dir * 1 + Vector3.new(0, self:Get("max"), 0)
			local down = workspace:Raycast(from, Vector3.new(0, -self:Get("max") - 2, 0), params)
			if down and down.Position.Y > root.Position.Y + 2 then
				cooldown = os.clock() + 0.6
				root.CFrame = CFrame.new(down.Position + Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 + 0.5, 0)) * root.CFrame.Rotation
			end
		end))
	end,
})
