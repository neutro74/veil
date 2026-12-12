--!strict
-- Dash: a quick burst the way you're moving. Launch: fling yourself where the camera points.
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local anim = require("../../ui/anim")

return Registry.define({
	name = "Dash",
	category = "Movement",
	group = "Moving",
	icon = "double-chevron-large-right",
	description = "Burst forward with a key, or launch yourself where you're looking.",
	settings = {
		{ id = "trigger", kind = "key", label = "Dash key", default = "Z" },
		{ id = "mode", kind = "choice", label = "Mode", default = "Dash", options = { "Dash", "Launch" } },
		{ id = "power", kind = "slider", label = "Power", default = 90, min = 30, max = 400, step = 10, suffix = " studs/s" },
		{ id = "cooldown", kind = "slider", label = "Cooldown", default = 0.6, min = 0, max = 3, step = 0.1, suffix = " s" },
		{ id = "kick", kind = "toggle", label = "Camera kick", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local last = 0
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
			if input.KeyCode.Name ~= self:Get("trigger") or util.typing() then
				return
			end
			if os.clock() - last < self:Get("cooldown") then
				return
			end
			local root = util.root()
			local humanoid = util.humanoid()
			if not root or not humanoid then
				return
			end
			last = os.clock()
			local camera = util.camera()
			local power = self:Get("power")
			local v = root.AssemblyLinearVelocity
			if self:Get("mode") == "Launch" then
				root.AssemblyLinearVelocity = camera.CFrame.LookVector * power + Vector3.new(0, power * 0.25, 0)
				humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
			else
				local direction = humanoid.MoveDirection
				if direction.Magnitude < 0.1 then
					local look = camera.CFrame.LookVector
					direction = Vector3.new(look.X, 0, look.Z)
				end
				if direction.Magnitude > 0 then
					direction = direction.Unit
				end
				root.AssemblyLinearVelocity = Vector3.new(direction.X * power, math.max(v.Y, 8), direction.Z * power)
			end
			if self:Get("kick") then
				local fov = camera.FieldOfView
				camera.FieldOfView = fov + 8
				anim.to(camera, { FieldOfView = fov }, anim.slow())
			end
		end))
	end,
})
