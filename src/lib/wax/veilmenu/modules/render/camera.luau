--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Camera",
	category = "Visuals",
	group = "Camera",
	icon = "photo-camera",
	persist = true,
	description = "Field of view, zoom distance, and third person in first-person games.",
	settings = {
		{ id = "fov", kind = "slider", label = "Field of view", default = 80, min = 50, max = 120, step = 1, suffix = "°" },
		{ id = "distance", kind = "slider", label = "Max zoom out", default = 128, min = 16, max = 2000, step = 16, suffix = " studs" },
		{ id = "third", kind = "toggle", label = "Allow third person", default = true },
		{ id = "shiftlock", kind = "toggle", label = "Allow shift lock", default = true },
		{ id = "walls", kind = "toggle", label = "See through walls", default = false, hint = "Walls between you and the camera turn see-through instead of pushing the camera in (Infinite Yield's noclipcam)." },
		{ id = "sensitivity", kind = "slider", label = "Mouse sensitivity", default = 0, min = 0, max = 4, step = 0.1, hint = "0 leaves your Roblox setting." },
	} :: { any },
	info = function(self: any)
		return `{self:Get("fov")}°`
	end,
	enable = function(self: any, maid: any)
		local player = util.player
		local camera = util.camera()
		local original = {
			fov = camera.FieldOfView,
			mode = player.CameraMode,
			lock = player.DevEnableMouseLock,
			occlusion = player.DevCameraOcclusionMode,
			sensitivity = (function()
				local ok, value = pcall(function()
					return (UserSettings():GetService("UserGameSettings") :: any).MouseSensitivity
				end)
				return if ok then value else nil
			end)(),
			max = player.CameraMaxZoomDistance,
			min = player.CameraMinZoomDistance,
		}
		local elapsed = 1
		-- Games reset these (respawns, cutscenes); hold them a few times a second.
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.25 then
				return
			end
			elapsed = 0
			local cam = util.camera()
			if not util.zooming and cam.CameraType ~= Enum.CameraType.Scriptable and math.abs(cam.FieldOfView - self:Get("fov")) > 0.1 then
				cam.FieldOfView = self:Get("fov")
			end
			if player.CameraMaxZoomDistance ~= self:Get("distance") then
				player.CameraMaxZoomDistance = self:Get("distance")
			end
			if self:Get("shiftlock") and not player.DevEnableMouseLock then
				pcall(function()
					player.DevEnableMouseLock = true
				end)
			end
			local occlusion = if self:Get("walls") then Enum.DevCameraOcclusionMode.Invisicam else original.occlusion
			if player.DevCameraOcclusionMode ~= occlusion then
				pcall(function()
					player.DevCameraOcclusionMode = occlusion
				end)
			end
			if self:Get("sensitivity") > 0 then
				pcall(function()
					(UserSettings():GetService("UserGameSettings") :: any).MouseSensitivity = self:Get("sensitivity")
				end)
			end
			if self:Get("third") then
				if player.CameraMode ~= Enum.CameraMode.Classic then
					player.CameraMode = Enum.CameraMode.Classic
				end
				if player.CameraMinZoomDistance > 0.5 then
					player.CameraMinZoomDistance = 0.5
				end
			end
		end))
		self.restoreView = function()
			player.CameraMode = original.mode
			pcall(function()
				player.DevEnableMouseLock = original.lock
				player.DevCameraOcclusionMode = original.occlusion
				if original.sensitivity then
					(UserSettings():GetService("UserGameSettings") :: any).MouseSensitivity = original.sensitivity
				end
			end)
			player.CameraMinZoomDistance = original.min
		end
		maid:Give(function()
			self.restoreView = nil
			util.camera().FieldOfView = original.fov
			player.CameraMode = original.mode
			pcall(function()
				player.DevEnableMouseLock = original.lock
				player.DevCameraOcclusionMode = original.occlusion
				if original.sensitivity then
					(UserSettings():GetService("UserGameSettings") :: any).MouseSensitivity = original.sensitivity
				end
			end)
			player.CameraMaxZoomDistance = original.max
			player.CameraMinZoomDistance = original.min
		end)
	end,
	changed = function(self: any, id: any, value: any)
		if id == "third" and not value and self.restoreView then
			self.restoreView()
		end
	end,
})
