--!strict
-- Water Walk: walk on water (terrain water) as if it were ground. Hold Ctrl to sink in.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Water Walk",
	category = "Movement",
	group = "Moving",
	icon = "person-walking",
	description = "Walk on water like it's ground. Hold Ctrl to go in.",
	settings = {} :: { any },
	enable = function(_self: any, maid: any)
		local floor = Instance.new("Part")
		floor.Name = "VeilWaterFloor"
		floor.Anchored = true
		floor.CanCollide = false
		floor.Transparency = 1
		floor.Size = Vector3.new(10, 1, 10)
		floor.Parent = workspace
		maid:Give(floor)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = false
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			local character = util.character()
			if not root or not character then
				floor.CanCollide = false
				return
			end
			params.FilterDescendantsInstances = { character, floor }
			local hit = workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), params)
			local sinking = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			if hit and hit.Material == Enum.Material.Water and not sinking then
				floor.CanCollide = true
				floor.CFrame = CFrame.new(root.Position.X, hit.Position.Y - 0.5, root.Position.Z)
			else
				floor.CanCollide = false
			end
		end))
	end,
})
