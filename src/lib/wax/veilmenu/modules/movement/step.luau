--!strict
-- Step: walk straight up ledges and boxes up to a height, the way stairs work, without jumping.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Step",
	category = "Movement",
	group = "Moving",
	icon = "two-bars-y-aligned-bottom-to-line",
	description = "Walk straight up ledges and boxes, like stairs, without jumping.",
	settings = {
		{ id = "height", kind = "slider", label = "Step up to", default = 4, min = 1, max = 12, step = 0.5, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		maid:Give(RunService.Heartbeat:Connect(function()
			local character = util.character()
			local humanoid = util.humanoid()
			local root = util.root()
			if not character or not humanoid or not root then
				return
			end
			local move = humanoid.MoveDirection
			if move.Magnitude < 0.1 or humanoid.FloorMaterial == Enum.Material.Air then
				return
			end
			params.FilterDescendantsInstances = { character }
			local dir = Vector3.new(move.X, 0, move.Z).Unit
			local feet = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
			local origin = Vector3.new(root.Position.X, feet + 0.4, root.Position.Z)
			local blocked = workspace:Raycast(origin, dir * 2.4, params)
			if not blocked or blocked.Normal.Y > 0.6 then
				return
			end
			local maxStep = self:Get("height")
			-- Find the top of what's in the way.
			local above = blocked.Position + dir * 0.7 + Vector3.new(0, maxStep + 0.2, 0)
			local down = workspace:Raycast(above, Vector3.new(0, -(maxStep + 0.4), 0), params)
			if not down or down.Normal.Y < 0.6 then
				return
			end
			local rise = down.Position.Y - feet
			if rise < 0.5 or rise > maxStep then
				return
			end
			-- Room for you on top?
			local head = workspace:Raycast(down.Position + Vector3.new(0, 0.1, 0), Vector3.new(0, humanoid.HipHeight + root.Size.Y + 1.5, 0), params)
			if head then
				return
			end
			root.CFrame += Vector3.new(0, rise + 0.05, 0) + dir * 0.35
		end))
	end,
})
