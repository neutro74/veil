--!strict
-- Disco: the world's light cycles through the colours. Only you see it.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")

return Registry.define({
	name = "Disco",
	category = "World",
	group = "Lighting",
	icon = "music-note",
	description = "The whole world's light cycles through the colours. Only you see it.",
	settings = {
		{ id = "speed", kind = "slider", label = "Speed", default = 0.3, min = 0.05, max = 3, step = 0.05, suffix = " cycles/s" },
		{ id = "strength", kind = "slider", label = "Strength", default = 60, min = 10, max = 100, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local grade = maid:Give(Instance.new("ColorCorrectionEffect"))
		grade.Name = "VeilDisco"
		grade.Parent = Lighting
		local ambient, shiftTop = Lighting.Ambient, Lighting.ColorShift_Top
		maid:Give(function()
			Lighting.Ambient, Lighting.ColorShift_Top = ambient, shiftTop
		end)
		maid:Give(RunService.Heartbeat:Connect(function()
			local k = self:Get("strength") / 100
			local c = Color3.fromHSV((os.clock() * self:Get("speed")) % 1, 0.8, 1)
			grade.TintColor = Color3.new(1, 1, 1):Lerp(c, k * 0.6)
			Lighting.Ambient = ambient:Lerp(c, k * 0.5)
			Lighting.ColorShift_Top = c
		end))
	end,
})
