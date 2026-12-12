--!strict
-- Swim through the air, as Infinite Yield 6.5's "swim" does (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): gravity off for
-- you, every other humanoid state disabled so you stay swimming, and you drift to a stop when you let go.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Swim",
	category = "Movement",
	group = "Moving",
	icon = "butterfly-wings",
	description = "Swim through the air like it's water. Space rises.",
	settings = {
		{ id = "speed", kind = "slider", label = "Swim speed", default = 16, min = 8, max = 120, step = 2, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local gravity = workspace.Gravity
		workspace.Gravity = 0
		maid:Give(function()
			workspace.Gravity = gravity
		end)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			local root = util.waitRoot(character)
			if not humanoid or not root then
				return
			end
			local walk = humanoid.WalkSpeed
			local states = Enum.HumanoidStateType:GetEnumItems()
			local disabled = {}
			for _, state in states do
				if state ~= Enum.HumanoidStateType.None and state ~= Enum.HumanoidStateType.Swimming and state ~= Enum.HumanoidStateType.Dead and humanoid:GetStateEnabled(state) then
					humanoid:SetStateEnabled(state, false)
					table.insert(disabled, state)
				end
			end
			humanoid:ChangeState(Enum.HumanoidStateType.Swimming)
			life:Give(function()
				for _, state in disabled do
					humanoid:SetStateEnabled(state, true)
				end
				humanoid.WalkSpeed = walk
				if humanoid.Health > 0 then
					humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
				end
			end)
			life:Give(RunService.Heartbeat:Connect(function()
				humanoid.WalkSpeed = self:Get("speed")
				local moving = humanoid.MoveDirection.Magnitude > 0 or (not util.typing() and UserInputService:IsKeyDown(Enum.KeyCode.Space))
				-- Let go and you drift to a stop instead of floating off.
				if not moving then
					root.AssemblyLinearVelocity = Vector3.zero
				end
			end))
		end)
	end,
})
