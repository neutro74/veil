--!strict
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")

local PROPS = { "Ambient", "OutdoorAmbient", "Brightness", "GlobalShadows", "ExposureCompensation" }

return Registry.define({
	name = "Fullbright",
	category = "World",
	group = "Lighting",
	icon = "sun",
	persist = true,
	description = "Light everything evenly, even at night and indoors.",
	settings = {
		{ id = "brightness", kind = "slider", label = "Brightness", default = 2, min = 1, max = 5, step = 0.5 },
		{ id = "shadows", kind = "toggle", label = "Keep shadows", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local original: { [string]: any } = {}
		for _, prop in PROPS do
			original[prop] = (Lighting :: any)[prop]
		end
		local elapsed = 1
		-- Day/night scripts keep rewriting Lighting; hold the values.
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.5 then
				return
			end
			elapsed = 0
			Lighting.Ambient = Color3.fromRGB(178, 178, 186)
			Lighting.OutdoorAmbient = Color3.fromRGB(178, 178, 186)
			Lighting.Brightness = self:Get("brightness")
			Lighting.GlobalShadows = self:Get("shadows") and original.GlobalShadows
			Lighting.ExposureCompensation = math.max(original.ExposureCompensation, 0)
		end))
		maid:Give(function()
			for prop, value in original do
				pcall(function()
					(Lighting :: any)[prop] = value
				end)
			end
		end)
	end,
})
