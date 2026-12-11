--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Camera",
	category = "Render",
	icon = "photo-camera",
	persist = true,
	description = "Field of view, zoom distance, and third person in first-person games.",
	settings = {
		{ id = "fov", kind = "slider", label = "Field of view", default = 80, min = 50, max = 120, step = 1, suffix = "°" },
		{ id = "distance", kind = "slider", label = "Max zoom out", default = 128, min = 16, max = 2000, step = 16, suffix = " studs" },
		{ id = "third", kind = "toggle", label = "Allow third person", default = true },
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
			player.CameraMinZoomDistance = original.min
		end
		maid:Give(function()
			self.restoreView = nil
			util.camera().FieldOfView = original.fov
			player.CameraMode = original.mode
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
