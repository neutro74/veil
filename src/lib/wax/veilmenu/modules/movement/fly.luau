--!strict
-- Fly, in two styles:
--   Veil: eases in and out, and you face the way you're flying, leaning into it (settling upright when you stop).
--   Infinite Yield: Infinite Yield 6.5's fly (MIT License, (c) 2026 EdgeIY, see THIRD_PARTY): instant starts and
--     stops, you face the camera, and forward/back tilt you up and down a little, exactly as IY moves.
-- Both read movement from Roblox's ControlModule (keyboard, gamepad and touch), rise and sink with E/Q (or
-- Space/Shift), and have Vehicle mode: stay seated so a car, boat or plane flies with you.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

-- The game's ControlModule (PlayerModule), for GetMoveVector. Some games replace it; then keys are read directly.
local function controlModule(): any
	local ok, module = pcall(function()
		local scripts = util.player:WaitForChild("PlayerScripts", 2)
		local playerModule = scripts and scripts:FindFirstChild("PlayerModule")
		local control = playerModule and playerModule:FindFirstChild("ControlModule")
		-- A game ModuleScript, not a project file: the checker can't type it, so call require untyped.
		local load: any = require
		return if control and control:IsA("ModuleScript") then load(control) else nil
	end)
	return if ok then module else nil
end

local function key(code: EnumKeyCode): number
	return if UserInputService:IsKeyDown(code) then 1 else 0
end

return Registry.define({
	name = "Fly",
	category = "Movement",
	group = "Moving",
	icon = "paper-airplane",
	key = "F",
	description = "Fly where the camera points. E and Q (or Space and Shift) rise and sink.",
	settings = {
		{ id = "style", kind = "choice", label = "Style", default = "Veil", options = { "Veil", "Infinite Yield" } },
		{ id = "speed", kind = "slider", label = "Speed", default = 50, min = 10, max = 300, step = 5, suffix = " studs/s" },
		{ id = "vehicle", kind = "toggle", label = "Vehicle mode", default = false, hint = "Stay seated: sit in a car, boat or plane and it flies with you." },
		{ id = "mode", kind = "choice", label = "Mover", default = "Velocity", options = { "Velocity", "Position" }, hint = "Position moves you directly each frame, for games that remove body movers or cap velocity." },
	} :: { any },
	info = function(self: any): string?
		return if self:Get("style") == "Infinite Yield" then `IY {self:Get("speed")}` else tostring(self:Get("speed"))
	end,
	enable = function(self: any, maid: any)
		local controls = controlModule()
		util.onCharacter(maid, function(character, life)
			local root = util.waitRoot(character)
			local humanoid = util.waitHumanoid(character)
			if not root or not humanoid then
				return
			end
			local mover = life:Give(Instance.new("BodyVelocity"))
			mover.Name = "VeilFly"
			mover.MaxForce = Vector3.one * 9e9
			mover.Velocity = Vector3.zero
			mover.Parent = root
			local gyro = life:Give(Instance.new("BodyGyro"))
			gyro.Name = "VeilFlyGyro"
			gyro.MaxTorque = Vector3.one * 9e9
			gyro.P = 9e4
			gyro.CFrame = root.CFrame
			gyro.Parent = root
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
				local view = camera.CFrame
				if not self:Get("vehicle") then
					humanoid.PlatformStand = true
				elseif humanoid.PlatformStand then
					humanoid.PlatformStand = false
				end

				-- Which way: the ControlModule's move vector (x right, z back), else W/A/S/D.
				local x, z = 0, 0
				if not util.typing() then
					local ok, move = pcall(function()
						return controls and controls:GetMoveVector() or nil
					end)
					if ok and typeof(move) == "Vector3" then
						x, z = move.X, move.Z
					else
						x = key(Enum.KeyCode.D) - key(Enum.KeyCode.A)
						z = key(Enum.KeyCode.S) - key(Enum.KeyCode.W)
					end
				end
				local vertical = if util.typing() then 0 else key(Enum.KeyCode.E) + key(Enum.KeyCode.Space) - key(Enum.KeyCode.Q) - key(Enum.KeyCode.LeftShift)
				vertical = math.clamp(vertical, -1, 1)
				local speed = self:Get("speed")
				local iy = self:Get("style") == "Infinite Yield"
				local target: Vector3
				if iy then
					-- IY: look * (F+B) + the camera-space offset (L+R, (F+B+Q+E) * 0.2), times 50 per flyspeed.
					local forward, side, lift = -z, x, vertical * 2
					target = (view.LookVector * forward + (view * CFrame.new(side, (forward + lift) * 0.2, 0)).Position - view.Position) * speed
				else
					local direction = view.RightVector * x - view.LookVector * z + Vector3.yAxis * vertical
					target = if direction.Magnitude > 0.01 then direction.Unit * speed else Vector3.zero
				end
				velocity = if iy then target else velocity:Lerp(target, 1 - math.exp(-dt * 7))

				-- Facing: the camera (Infinite Yield), or the way you're going, leaning in (Veil).
				local goal: CFrame
				if iy then
					goal = view.Rotation
				else
					local flat = Vector3.new(velocity.X, 0, velocity.Z)
					if flat.Magnitude > 2 then
						local lean = -math.rad(35) * math.clamp(velocity.Magnitude / speed, 0, 1)
						goal = CFrame.lookAlong(Vector3.zero, flat) * CFrame.Angles(lean, 0, 0)
					else
						local look = Vector3.new(view.LookVector.X, 0, view.LookVector.Z)
						goal = if look.Magnitude > 0.01 then CFrame.lookAlong(Vector3.zero, look) else facing
					end
				end
				facing = if iy then goal else facing:Lerp(goal, 1 - math.exp(-dt * 10))
				gyro.CFrame = facing

				if self:Get("mode") == "Position" then
					mover.MaxForce = Vector3.zero
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(root.Position + velocity * dt) * facing
				else
					mover.MaxForce = Vector3.one * 9e9
					mover.Velocity = velocity
				end
			end))
		end)
	end,
})
