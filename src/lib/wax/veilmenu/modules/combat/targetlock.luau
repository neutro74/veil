--!nonstrict
-- Target Lock: your character keeps facing the enemy you lock onto (and the camera too, if you like), for
-- melee fights and shooters where you aim with your body. Press the key to lock the one nearest your crosshair.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("../games/marks")
local targeting = require("./targeting")

return Registry.define({
	name = "Target Lock",
	category = "Combat",
	group = "Aim",
	icon = "crosshairs",
	description = "Lock onto an enemy: your character (and camera) keep facing them.",
	settings = {
		{ id = "lockKey", kind = "key", label = "Lock / unlock", default = "T" },
		{ id = "camera", kind = "toggle", label = "Camera follows too", default = true },
		{ id = "range", kind = "slider", label = "Range", default = 200, min = 20, max = 1000, step = 10, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		return if self.locked then self.locked.DisplayName else nil
	end,
	enable = function(self: any, maid: any)
		local mark: any = nil
		local function setLock(p: Player?)
			if mark then
				mark.destroy()
				mark = nil
			end
			self.locked = p
			if p and p.Character then
				mark = marks.add(p.Character, "Locked", Color3.fromRGB(255, 107, 120), true)
			end
		end
		maid:Give(function()
			setLock(nil)
			local h = util.humanoid()
			if h then
				h.AutoRotate = true
			end
		end)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("lockKey") then
				return
			end
			setLock(if self.locked then nil else targeting.aimed(400, self:Get("range")))
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			local p = self.locked
			local them = if p then util.root(p) else nil
			local root, humanoid = util.root(), util.humanoid()
			if p and (not them or not util.alive(p) or not root or (them.Position - root.Position).Magnitude > self:Get("range") * 1.5) then
				setLock(nil)
				return
			end
			if humanoid then
				humanoid.AutoRotate = them == nil
			end
			if them and root then
				local flat = Vector3.new(them.Position.X, root.Position.Y, them.Position.Z)
				root.CFrame = CFrame.lookAt(root.Position, flat)
				if self:Get("camera") then
					local camera = util.camera()
					local cf = camera.CFrame
					camera.CFrame = CFrame.lookAt(cf.Position, cf.Position + cf.LookVector:Lerp((them.Position - cf.Position).Unit, 0.25))
				end
			end
		end))
	end,
})
