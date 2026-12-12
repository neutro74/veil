--!strict
-- Graphics: shader-style looks for the game on your screen: bloom, sun rays, depth of field and colour grades.
local Lighting = game:GetService("Lighting")

local Registry = require("../../core/registry")

-- Colour grades: brightness, contrast, saturation, tint.
local LOOKS: { [string]: { number | Color3 } } = {
	Cinematic = { 0.02, 0.18, -0.05, Color3.fromRGB(255, 244, 230) },
	Vibrant = { 0.03, 0.12, 0.45, Color3.fromRGB(255, 255, 255) },
	Noir = { 0, 0.35, -1, Color3.fromRGB(255, 255, 255) },
	Warm = { 0.03, 0.08, 0.1, Color3.fromRGB(255, 226, 196) },
	Cold = { 0, 0.1, -0.05, Color3.fromRGB(205, 225, 255) },
	Dreamy = { 0.08, -0.08, 0.15, Color3.fromRGB(255, 225, 245) },
	Retro = { 0, 0.2, -0.35, Color3.fromRGB(255, 236, 200) },
	None = { 0, 0, 0, Color3.fromRGB(255, 255, 255) },
}

return Registry.define({
	name = "Graphics",
	category = "World",
	group = "Lighting",
	icon = "sun",
	persist = true,
	description = "Bloom, sun rays, depth of field and colour grades, like shaders. Only you see it.",
	settings = {
		{ id = "look", kind = "choice", label = "Look", default = "Cinematic", options = { "Cinematic", "Vibrant", "Noir", "Warm", "Cold", "Dreamy", "Retro", "None" } },
		{ id = "bloom", kind = "slider", label = "Bloom", default = 40, min = 0, max = 100, step = 5, suffix = "%" },
		{ id = "rays", kind = "slider", label = "Sun rays", default = 30, min = 0, max = 100, step = 5, suffix = "%" },
		{ id = "dof", kind = "toggle", label = "Blur the distance", default = false },
		{ id = "focus", kind = "slider", label = "In focus up to", default = 60, min = 10, max = 300, step = 10, suffix = " studs" },
		{ id = "shadows", kind = "toggle", label = "Softer shadows", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local grade = maid:Give(Instance.new("ColorCorrectionEffect"))
		grade.Name = "VeilGraphicsGrade"
		grade.Parent = Lighting
		local bloom = maid:Give(Instance.new("BloomEffect"))
		bloom.Name = "VeilGraphicsBloom"
		bloom.Parent = Lighting
		local rays = maid:Give(Instance.new("SunRaysEffect"))
		rays.Name = "VeilGraphicsRays"
		rays.Parent = Lighting
		local dof = maid:Give(Instance.new("DepthOfFieldEffect"))
		dof.Name = "VeilGraphicsFocus"
		dof.Parent = Lighting
		local softness = Lighting.ShadowSoftness
		maid:Give(function()
			Lighting.ShadowSoftness = softness
		end)
		local function apply()
			local look = LOOKS[self:Get("look")] or LOOKS.None
			grade.Brightness = look[1] :: number
			grade.Contrast = look[2] :: number
			grade.Saturation = look[3] :: number
			grade.TintColor = look[4] :: Color3
			local b = self:Get("bloom") / 100
			bloom.Enabled = b > 0
			bloom.Intensity = b * 1.2
			bloom.Size = 24 + b * 32
			bloom.Threshold = 1.6 - b * 0.7
			local r = self:Get("rays") / 100
			rays.Enabled = r > 0
			rays.Intensity = r * 0.18
			rays.Spread = 0.6 + r * 0.4
			dof.Enabled = self:Get("dof")
			dof.FocusDistance = self:Get("focus") * 0.5
			dof.InFocusRadius = self:Get("focus")
			dof.FarIntensity = 0.55
			dof.NearIntensity = 0
			Lighting.ShadowSoftness = if self:Get("shadows") then 0.6 else softness
		end
		apply()
		self.apply = apply
	end,
	changed = function(self: any)
		if self.apply then
			self.apply()
		end
	end,
})
