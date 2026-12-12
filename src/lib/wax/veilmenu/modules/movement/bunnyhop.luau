--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Bunny Hop",
	category = "Movement",
	group = "Moving",
	icon = "two-arrows-down-and-up",
	description = "Jump the moment you land while moving, and pick up speed in the air.",
	settings = {
		{ id = "strafe", kind = "slider", label = "Air speed gain", default = 20, min = 0, max = 80, step = 5, suffix = " studs/s" },
		{ id = "cap", kind = "slider", label = "Top speed", default = 60, min = 20, max = 200, step = 5, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local humanoid = util.humanoid()
			local root = util.root()
			if not humanoid or not root or util.typing() then
				return
			end
			local move = humanoid.MoveDirection
			if move.Magnitude < 0.1 then
				return
			end
			if humanoid.FloorMaterial ~= Enum.Material.Air then
				humanoid.Jump = true
			else
				-- In the air: push along the move direction, up to the cap.
				local v = root.AssemblyLinearVelocity
				local flat = Vector3.new(v.X, 0, v.Z)
				local boosted = flat + move.Unit * self:Get("strafe") * dt * 4
				if boosted.Magnitude > self:Get("cap") then
					boosted = boosted.Unit * self:Get("cap")
				end
				root.AssemblyLinearVelocity = Vector3.new(boosted.X, v.Y, boosted.Z)
			end
		end))
	end,
})
