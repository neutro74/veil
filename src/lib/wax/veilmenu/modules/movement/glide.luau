--!strict
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Glide",
	category = "Movement",
	group = "Moving",
	icon = "butterfly-wings",
	description = "Fall slowly. Hold Space in the air to float down.",
	settings = {
		{ id = "fall", kind = "slider", label = "Fall speed", default = 8, min = 1, max = 40, step = 1, suffix = " studs/s" },
		{ id = "hold", kind = "toggle", label = "Only while holding Space", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			if not root then
				return
			end
			if self:Get("hold") and (util.typing() or not UserInputService:IsKeyDown(Enum.KeyCode.Space)) then
				return
			end
			local v = root.AssemblyLinearVelocity
			local limit = -self:Get("fall")
			if v.Y < limit then
				root.AssemblyLinearVelocity = Vector3.new(v.X, limit, v.Z)
			end
		end))
	end,
})
