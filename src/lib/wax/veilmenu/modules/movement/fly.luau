--!strict
-- Fly, the way HD Admin does it: you face where you're flying and lean into it, then settle upright facing the
-- camera when you stop. W/A/S/D follow the camera, Space rises, Shift drops.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

local function key(code: EnumKeyCode): number
	return if UserInputService:IsKeyDown(code) then 1 else 0
end

return Registry.define({
	name = "Fly",
	category = "Movement",
	icon = "paper-airplane",
	key = "F",
	description = "Fly where you're heading, facing the way you move. Space rises, Shift drops.",
	settings = {
		{ id = "mode", kind = "choice", label = "Mode", default = "Velocity", options = { "Velocity", "Position" } },
		{ id = "speed", kind = "slider", label = "Speed", default = 60, min = 10, max = 300, step = 5, suffix = " studs/s" },
		{ id = "lean", kind = "slider", label = "Lean", default = 35, min = 0, max = 80, step = 5, suffix = "°" },
		{ id = "smooth", kind = "toggle", label = "Smooth acceleration", default = true },
	} :: { any },
	info = function(self: any)
		return tostring(self:Get("speed"))
	end,
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local root = util.waitRoot(character)
			local humanoid = util.waitHumanoid(character)
			if not root or not humanoid then
				return
			end
			local mover = life:Give(Instance.new("BodyVelocity"))
			mover.Name = "VeilFly"
			mover.MaxForce = Vector3.one * 1e9
			mover.Velocity = Vector3.zero
			mover.Parent = root
			local gyro = life:Give(Instance.new("BodyGyro"))
			gyro.Name = "VeilFlyGyro"
			gyro.MaxTorque = Vector3.one * 1e9
			gyro.P = 2e4
			gyro.D = 600
			gyro.CFrame = root.CFrame
			gyro.Parent = root
			humanoid.PlatformStand = true
			life:Give(function()
				humanoid.PlatformStand = false
				-- Land upright.
				local r = util.root()
				if r then
					local look = r.CFrame.LookVector
					local flat = Vector3.new(look.X, 0, look.Z)
					if flat.Magnitude > 0.01 then
						r.CFrame = CFrame.lookAlong(r.Position, flat)
					end
				end
			end)

			local velocity = Vector3.zero
			local facing = root.CFrame.Rotation
			life:Give(RunService.RenderStepped:Connect(function(dt: number)
				local camera = util.camera()
				local look = camera.CFrame.LookVector
				local right = camera.CFrame.RightVector
				local direction = Vector3.zero
				if not util.typing() then
					direction = look * (key(Enum.KeyCode.W) - key(Enum.KeyCode.S))
						+ right * (key(Enum.KeyCode.D) - key(Enum.KeyCode.A))
						+ Vector3.yAxis * (key(Enum.KeyCode.Space) - key(Enum.KeyCode.LeftShift))
					-- Touch and gamepad: the move stick, made camera-relative.
					local move = humanoid.MoveDirection
					if direction.Magnitude < 0.01 and move.Magnitude > 0.01 then
						local flatLook = Vector3.new(look.X, 0, look.Z).Unit
						local flatRight = Vector3.new(right.X, 0, right.Z).Unit
						direction = look * move:Dot(flatLook) + right * move:Dot(flatRight)
					end
				end
				local speed = self:Get("speed")
				local target = if direction.Magnitude > 0.01 then direction.Unit * speed else Vector3.zero
				velocity = if self:Get("smooth") then velocity:Lerp(target, 1 - math.exp(-dt * 6)) else target

				-- Facing: the way you're moving, leaning in by how fast; upright toward the camera when still.
				local goal: CFrame
				local flatVelocity = Vector3.new(velocity.X, 0, velocity.Z)
				if flatVelocity.Magnitude > 2 then
					local amount = math.clamp(velocity.Magnitude / speed, 0, 1)
					local climb = math.clamp(velocity.Y / speed, -1, 1)
					local pitch = -math.rad(self:Get("lean")) * amount + climb * math.rad(20)
					goal = CFrame.lookAlong(Vector3.zero, flatVelocity) * CFrame.Angles(pitch, 0, 0)
				else
					local flatLook = Vector3.new(look.X, 0, look.Z)
					goal = if flatLook.Magnitude > 0.01 then CFrame.lookAlong(Vector3.zero, flatLook) else facing
				end
				facing = facing:Lerp(goal, 1 - math.exp(-dt * 8))
				gyro.CFrame = facing

				if self:Get("mode") == "Position" then
					-- Moves the character itself each frame: for games that remove body movers or cap velocity.
					mover.MaxForce = Vector3.zero
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(root.Position + velocity * dt) * facing
				else
					mover.MaxForce = Vector3.one * 1e9
					mover.Velocity = velocity
				end
			end))
		end)
	end,
})
