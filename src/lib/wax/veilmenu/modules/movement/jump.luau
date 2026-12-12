--!strict
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Jump",
	category = "Movement",
	group = "Moving",
	icon = "person-jumping",
	description = "Jump higher, and again in mid-air.",
	settings = {
		{ id = "power", kind = "slider", label = "Jump power", default = 80, min = 50, max = 300, step = 5 },
		{ id = "infinite", kind = "toggle", label = "Jump in mid-air", default = true },
	} :: { any },
	info = function(self: any)
		return if self:Get("infinite") then "Air" else tostring(self:Get("power"))
	end,
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 5)
			if not humanoid then
				return
			end
			local usePower, power, height = humanoid.UseJumpPower, humanoid.JumpPower, humanoid.JumpHeight
			local function apply()
				humanoid.UseJumpPower = true
				humanoid.JumpPower = self:Get("power")
			end
			apply()
			self.apply = apply
			life:Give(humanoid:GetPropertyChangedSignal("JumpPower"):Connect(function()
				if humanoid.JumpPower ~= self:Get("power") then
					task.defer(apply)
				end
			end))
			life:Give(function()
				humanoid.UseJumpPower = usePower
				humanoid.JumpPower = power
				humanoid.JumpHeight = height
			end)
		end)
		local last = 0
		maid:Give(UserInputService.JumpRequest:Connect(function()
			if not self:Get("infinite") or util.typing() or os.clock() - last < 0.12 then
				return
			end
			local humanoid = util.humanoid()
			if humanoid and humanoid:GetState() ~= Enum.HumanoidStateType.Dead then
				last = os.clock()
				humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end))
	end,
	changed = function(self: any, id: any, _value: any)
		if id == "power" and self.apply then
			self.apply()
		end
	end,
})
