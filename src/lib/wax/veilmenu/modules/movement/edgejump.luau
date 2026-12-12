--!strict
-- Edge Jump: jump the moment you walk off a ledge (Infinite Yield 6.5's "edgejump", (c) 2026 EdgeIY, MIT, see
-- THIRD_PARTY), and optionally IY's "autojump": jump over anything in your way.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Edge Jump",
	category = "Movement",
	group = "Moving",
	icon = "person-jumping",
	description = "Jump automatically when you run off a ledge, or into a wall.",
	settings = {
		{ id = "edges", kind = "toggle", label = "Jump off ledges", default = true },
		{ id = "walls", kind = "toggle", label = "Jump over obstacles", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local state: EnumHumanoidStateType? = nil
			local last: CFrame? = nil
			life:Give(RunService.RenderStepped:Connect(function()
				local root = util.root()
				if not root then
					return
				end
				local previous = state
				state = humanoid:GetState()
				-- Walked off (falling without having jumped): go back to the edge and jump from it.
				if self:Get("edges") and previous ~= state and state == Enum.HumanoidStateType.Freefall and previous ~= Enum.HumanoidStateType.Jumping and last then
					root.CFrame = last
					local power = if humanoid.UseJumpPower then humanoid.JumpPower else math.sqrt(2 * workspace.Gravity * humanoid.JumpHeight)
					local v = root.AssemblyLinearVelocity
					root.AssemblyLinearVelocity = Vector3.new(v.X, power, v.Z)
				end
				last = root.CFrame
				if self:Get("walls") and humanoid.MoveDirection.Magnitude > 0.1 and humanoid.FloorMaterial ~= Enum.Material.Air then
					params.FilterDescendantsInstances = { character }
					local low = root.Position - Vector3.new(0, humanoid.HipHeight * 0.6, 0)
					if workspace:Raycast(low, humanoid.MoveDirection.Unit * 2.5, params) then
						humanoid.Jump = true
					end
				end
			end))
		end)
	end,
})
