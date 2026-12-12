--!strict
-- Stability: stay on your feet. No ragdolling, tripping or being knocked flat, and stuns that freeze you in place
-- (PlatformStand) are undone.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Stability",
	category = "Character",
	group = "Protection",
	icon = "person-standing",
	description = "No ragdolling, tripping or being knocked flat, and stuns don't freeze you.",
	settings = {
		{ id = "ragdoll", kind = "toggle", label = "No ragdoll or falling over", default = true },
		{ id = "stun", kind = "toggle", label = "Undo stuns", default = true },
		{ id = "heavy", kind = "toggle", label = "Heavy (hard to push or fling)", default = false },
		{ id = "slow", kind = "toggle", label = "Undo slowdowns", default = false, hint = "Keeps your walk speed at least what it was when you turned this on." },
	} :: { any },
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local states = { Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.FallingDown }
			local function apply()
				for _, state in states do
					humanoid:SetStateEnabled(state, not self:Get("ragdoll"))
				end
			end
			apply()
			life:Give(function()
				for _, state in states do
					if humanoid.Parent then
						humanoid:SetStateEnabled(state, true)
					end
				end
			end)
			local speed = humanoid.WalkSpeed
			local dense: { [BasePart]: any } = {}
			life:Give(function()
				for part, props in dense do
					if part.Parent then
						part.CustomPhysicalProperties = props
					end
				end
			end)
			life:Give(RunService.Heartbeat:Connect(function()
				apply()
				if self:Get("stun") and humanoid.PlatformStand then
					humanoid.PlatformStand = false
				end
				if self:Get("ragdoll") then
					local state = humanoid:GetState()
					if state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.FallingDown then
						humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
					end
				end
				if self:Get("heavy") then
					for _, part in character:GetChildren() do
						if part:IsA("BasePart") and dense[part :: BasePart] == nil then
							local p = part :: BasePart
							dense[p] = p.CustomPhysicalProperties
							p.CustomPhysicalProperties = PhysicalProperties.new(100, 2, 0, 100, 100)
						end
					end
				end
				if self:Get("slow") and humanoid.WalkSpeed < speed then
					humanoid.WalkSpeed = speed
				end
			end))
		end)
	end,
})
