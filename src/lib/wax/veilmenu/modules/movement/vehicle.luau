--!strict
-- Vehicle: faster cars, boats and planes. While you're driving, the seat's top speed and power go up and a
-- push holds you at the speed you pick.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Vehicle",
	category = "Movement",
	group = "Moving",
	icon = "controller-with-cog",
	description = "Drive faster: more top speed and power in any car, boat or plane you sit in.",
	settings = {
		{ id = "speed", kind = "slider", label = "Top speed", default = 120, min = 20, max = 600, step = 10, suffix = " studs/s" },
		{ id = "boost", kind = "key", label = "Boost while held", default = "LeftShift" },
		{ id = "flip", kind = "key", label = "Put it back on its wheels", default = "R" },
	} :: { any },
	enable = function(self: any, maid: any)
		local saved: { [VehicleSeat]: { number } } = {}
		maid:Give(function()
			for seat, v in saved do
				if seat.Parent then
					seat.MaxSpeed, seat.Torque = v[1], v[2]
				end
			end
		end)
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or input.KeyCode.Name ~= self:Get("flip") then
				return
			end
			local humanoid = util.humanoid()
			local seat = humanoid and humanoid.SeatPart
			if seat then
				local model = seat:FindFirstAncestorWhichIsA("Model")
				if model then
					local pivot = model:GetPivot()
					local look = Vector3.new(pivot.LookVector.X, 0, pivot.LookVector.Z).Unit
					model:PivotTo(CFrame.lookAt(pivot.Position + Vector3.new(0, 4, 0), pivot.Position + Vector3.new(0, 4, 0) + look))
				end
			end
		end))
		maid:Give(RunService.Heartbeat:Connect(function()
			local humanoid = util.humanoid()
			local seat = humanoid and humanoid.SeatPart
			if not seat or not seat:IsA("VehicleSeat") then
				return
			end
			local v = seat :: VehicleSeat
			if not saved[v] then
				saved[v] = { v.MaxSpeed, v.Torque }
			end
			v.MaxSpeed = self:Get("speed")
			v.Torque = math.max(saved[v][2], 1) * 4
			local boosting = UserInputService:IsKeyDown((Enum.KeyCode :: any)[self:Get("boost")] or Enum.KeyCode.LeftShift)
			if boosting and v.Throttle ~= 0 then
				local look = v.CFrame.LookVector * v.Throttle
				local vel = v.AssemblyLinearVelocity
				local flat = Vector3.new(look.X, 0, look.Z).Unit * self:Get("speed")
				v.AssemblyLinearVelocity = Vector3.new(flat.X, vel.Y, flat.Z)
			end
		end))
	end,
})
