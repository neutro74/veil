--!strict
-- Leave your character and fly the camera. Hold the right mouse button to look around; scroll changes speed.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

local ACTION = "VeilFreecamSink"
local KEYS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.E, Enum.KeyCode.Q, Enum.KeyCode.Space, Enum.KeyCode.LeftShift }

local function down(code: EnumKeyCode): number
	return if UserInputService:IsKeyDown(code) then 1 else 0
end

return Registry.define({
	name = "Freecam",
	category = "Visuals",
	group = "Camera",
	icon = "video-camera",
	description = "Fly the camera freely. Right mouse to look, E and Q up and down, scroll for speed.",
	settings = {
		{ id = "speed", kind = "slider", label = "Speed", default = 40, min = 5, max = 300, step = 5, suffix = " studs/s" },
		{ id = "sensitivity", kind = "slider", label = "Look sensitivity", default = 0.3, min = 0.1, max = 1, step = 0.05 },
	} :: { any },
	info = function(self: any)
		return tostring(self:Get("speed"))
	end,
	enable = function(self: any, maid: any)
		local camera = util.camera()
		local previousType = camera.CameraType
		local previousBehavior = UserInputService.MouseBehavior
		local position = camera.CFrame.Position
		local pitch, yaw = camera.CFrame:ToOrientation()
		local velocity = Vector3.zero
		camera.CameraType = Enum.CameraType.Scriptable

		-- Keep the movement keys from walking the character while the camera flies.
		ContextActionService:BindActionAtPriority(ACTION, function()
			return if util.typing() then Enum.ContextActionResult.Pass else Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value + 100, table.unpack(KEYS))
		maid:Give(function()
			ContextActionService:UnbindAction(ACTION)
			local cam = util.camera()
			cam.CameraType = previousType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or previousType
			local humanoid = util.humanoid()
			if humanoid then
				cam.CameraSubject = humanoid
			end
			UserInputService.MouseBehavior = previousBehavior
		end)

		maid:Give(UserInputService.InputChanged:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				local speed = math.clamp(self:Get("speed") * (if input.Position.Z > 0 then 1.15 else 1 / 1.15), 5, 300)
				self:Set("speed", util.round(speed, 5))
			end
		end))

		maid:Give(RunService.RenderStepped:Connect(function(dt: number)
			local cam = util.camera()
			cam.CameraType = Enum.CameraType.Scriptable
			if UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2) then
				UserInputService.MouseBehavior = Enum.MouseBehavior.LockCurrentPosition
				local delta = UserInputService:GetMouseDelta()
				local s = math.rad(self:Get("sensitivity"))
				yaw -= delta.X * s
				pitch = math.clamp(pitch - delta.Y * s, math.rad(-89), math.rad(89))
			else
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end
			local rotation = CFrame.fromOrientation(pitch, yaw, 0)
			local direction = Vector3.zero
			if not util.typing() then
				direction = rotation.LookVector * (down(Enum.KeyCode.W) - down(Enum.KeyCode.S))
					+ rotation.RightVector * (down(Enum.KeyCode.D) - down(Enum.KeyCode.A))
					+ Vector3.yAxis * (down(Enum.KeyCode.E) + down(Enum.KeyCode.Space) - down(Enum.KeyCode.Q))
			end
			local boost = if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then 3 else 1
			local target = if direction.Magnitude > 0.01 then direction.Unit * self:Get("speed") * boost else Vector3.zero
			velocity = velocity:Lerp(target, 1 - math.exp(-dt * 6))
			position += velocity * dt
			cam.CFrame = CFrame.new(position) * rotation
		end))
	end,
})
