--!strict
-- Camera Feel: the camera leans into turns and strafes, and a touch of motion blur when you spin it fast.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Camera Feel",
	category = "Visuals",
	group = "Camera",
	icon = "video-camera",
	persist = true,
	description = "The camera leans as you strafe, and blurs a little when you whip it around.",
	settings = {
		{ id = "tilt", kind = "slider", label = "Lean", default = 4, min = 0, max = 12, step = 0.5, suffix = "°" },
		{ id = "blur", kind = "slider", label = "Motion blur", default = 40, min = 0, max = 100, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local blur = maid:Give(Instance.new("BlurEffect"))
		blur.Name = "VeilMotionBlur"
		blur.Size = 0
		blur.Parent = Lighting
		local roll = 0
		local lastLook = util.camera().CFrame.LookVector
		maid:Give(RunService:BindToRenderStep("VeilCameraFeel", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
			local camera = util.camera()
			local humanoid = util.humanoid()
			local side = 0
			if humanoid then
				side = camera.CFrame.RightVector:Dot(humanoid.MoveDirection)
			end
			roll += (-side * self:Get("tilt") - roll) * math.min(1, dt * 8)
			camera.CFrame *= CFrame.Angles(0, 0, math.rad(roll))
			local look = camera.CFrame.LookVector
			local turn = math.deg(math.acos(math.clamp(look:Dot(lastLook), -1, 1))) / math.max(dt, 1 / 240)
			lastLook = look
			local target = math.clamp((turn - 120) / 40, 0, 14) * self:Get("blur") / 100
			blur.Size += (target - blur.Size) * math.min(1, dt * 12)
		end) or function()
			RunService:UnbindFromRenderStep("VeilCameraFeel")
		end)
		maid:Give(function()
			pcall(RunService.UnbindFromRenderStep, RunService, "VeilCameraFeel")
		end)
	end,
})
