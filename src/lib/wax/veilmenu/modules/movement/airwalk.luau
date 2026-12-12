--!strict
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")

return Registry.define({
	name = "Air Walk",
	category = "Movement",
	group = "Moving",
	icon = "person-walking",
	description = "Walk on air at the height you turned it on. E rises, Q sinks.",
	settings = {
		{ id = "show", kind = "toggle", label = "Show the floor", default = true },
		{ id = "speed", kind = "slider", label = "Rise and sink speed", default = 16, min = 4, max = 60, step = 2, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local root = util.root()
		local humanoid = util.humanoid()
		if not root or not humanoid then
			error("no character")
		end
		local floorY = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2 - 0.5
		local floor = maid:Give(Instance.new("Part"))
		floor.Name = "VeilAirWalk"
		floor.Anchored = true
		floor.CanQuery = false
		floor.CastShadow = false
		floor.Size = Vector3.new(8, 1, 8)
		floor.Material = Enum.Material.ForceField
		floor.Color = Theme.accent
		floor.Parent = workspace
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local r = util.root()
			if not r then
				return
			end
			if not util.typing() then
				if UserInputService:IsKeyDown(Enum.KeyCode.E) then
					floorY += self:Get("speed") * dt
				elseif UserInputService:IsKeyDown(Enum.KeyCode.Q) then
					floorY -= self:Get("speed") * dt
				end
			end
			floor.Transparency = if self:Get("show") then 0 else 1
			floor.CFrame = CFrame.new(r.Position.X, floorY - 0.5, r.Position.Z)
		end))
	end,
})
