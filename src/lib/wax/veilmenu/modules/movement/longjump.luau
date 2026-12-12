--!strict
-- Long Jump: every jump carries you much further in the direction you're moving.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Long Jump",
	category = "Movement",
	group = "Moving",
	icon = "person-jumping",
	description = "Jumps carry you much further the way you're moving.",
	settings = {
		{ id = "boost", kind = "slider", label = "Forward boost", default = 60, min = 10, max = 250, step = 5, suffix = " studs/s" },
		{ id = "lift", kind = "slider", label = "Extra height", default = 10, min = 0, max = 80, step = 5, suffix = " studs/s" },
		{ id = "moving", kind = "toggle", label = "Only while moving", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			life:Give(humanoid.StateChanged:Connect(function(_, new)
				if new ~= Enum.HumanoidStateType.Jumping then
					return
				end
				local root = util.root()
				if not root then
					return
				end
				local direction = humanoid.MoveDirection
				if direction.Magnitude < 0.1 then
					if self:Get("moving") then
						return
					end
					local look = root.CFrame.LookVector
					direction = Vector3.new(look.X, 0, look.Z)
				end
				task.defer(function()
					root.AssemblyLinearVelocity += direction.Unit * self:Get("boost") + Vector3.new(0, self:Get("lift"), 0)
				end)
			end))
		end)
	end,
})
