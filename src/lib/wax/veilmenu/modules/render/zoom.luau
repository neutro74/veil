--!strict
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local anim = require("../../ui/anim")

return Registry.define({
	name = "Zoom",
	category = "Visuals",
	group = "Camera",
	icon = "magnifying-glass-plus",
	persist = true,
	default = true,
	description = "Hold a key to zoom in smoothly, like a spyglass.",
	settings = {
		{ id = "hold", kind = "key", label = "Hold to zoom", default = "C" },
		{ id = "fov", kind = "slider", label = "Zoomed view", default = 20, min = 5, max = 50, step = 1, suffix = "°" },
	} :: { any },
	enable = function(self: any, maid: any)
		local before: number? = nil
		local function release()
			if before then
				anim.to(util.camera(), { FieldOfView = before }, anim.slow())
				before = nil
				util.zooming = false
			end
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
			if input.KeyCode.Name == self:Get("hold") and not util.typing() and not before then
				local camera = util.camera()
				before = camera.FieldOfView
				util.zooming = true
				anim.to(camera, { FieldOfView = self:Get("fov") }, anim.slow())
			end
		end))
		maid:Give(UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.KeyCode.Name == self:Get("hold") then
				release()
			end
		end))
		maid:Give(release)
	end,
})
