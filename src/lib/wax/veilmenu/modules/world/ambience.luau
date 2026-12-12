--!strict
-- Colour-grade the world: time of day, tint, saturation, contrast, bloom and fog. All local to you.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Ambience",
	category = "World",
	group = "Lighting",
	icon = "moon-with-stars",
	persist = true,
	description = "Set the time of day and colour-grade the world.",
	settings = {
		{ id = "time", kind = "slider", label = "Time of day", default = 14, min = 0, max = 24, step = 0.25, suffix = " h" },
		{ id = "lockTime", kind = "toggle", label = "Hold the time", default = true },
		{ id = "tint", kind = "color", label = "Tint", default = "White" },
		{ id = "saturation", kind = "slider", label = "Saturation", default = 15, min = -100, max = 100, step = 5, suffix = "%" },
		{ id = "contrast", kind = "slider", label = "Contrast", default = 10, min = -50, max = 60, step = 5, suffix = "%" },
		{ id = "bloom", kind = "toggle", label = "Bloom", default = true },
		{ id = "fog", kind = "toggle", label = "Remove fog", default = true },
	} :: { any },
	info = function(self: any)
		local t = self:Get("time")
		return string.format("%02d:%02d", math.floor(t) % 24, math.floor((t % 1) * 60))
	end,
	enable = function(self: any, maid: any)
		local original = {
			clock = Lighting.ClockTime,
			fogStart = Lighting.FogStart,
			fogEnd = Lighting.FogEnd,
		}
		local atmospheres: { [Atmosphere]: number } = {}
		local grade = maid:Give(Instance.new("ColorCorrectionEffect"))
		grade.Name = "VeilAmbience"
		grade.Parent = Lighting
		local bloom = maid:Give(Instance.new("BloomEffect"))
		bloom.Name = "VeilBloom"
		bloom.Intensity = 0.6
		bloom.Size = 28
		bloom.Threshold = 1.6
		bloom.Parent = Lighting

		local function apply()
			grade.Saturation = self:Get("saturation") / 100
			grade.Contrast = self:Get("contrast") / 100
			local tint = self:Get("tint")
			grade.TintColor = if tint == "White" then Color3.new(1, 1, 1) else Color3.new(1, 1, 1):Lerp(controls.color(tint), 0.35)
			bloom.Enabled = self:Get("bloom")
			Lighting.ClockTime = self:Get("time")
			if self:Get("fog") then
				Lighting.FogStart = 1e5
				Lighting.FogEnd = 1e5
				for _, child in Lighting:GetChildren() do
					if child:IsA("Atmosphere") then
						local atmosphere = child :: Atmosphere
						if atmospheres[atmosphere] == nil then
							atmospheres[atmosphere] = atmosphere.Density
						end
						atmosphere.Density = 0
					end
				end
			else
				Lighting.FogStart = original.fogStart
				Lighting.FogEnd = original.fogEnd
				for atmosphere, density in atmospheres do
					atmosphere.Density = density
				end
				table.clear(atmospheres)
			end
		end
		apply()
		self.apply = apply
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 1 then
				return
			end
			elapsed = 0
			if self:Get("lockTime") then
				Lighting.ClockTime = self:Get("time")
			end
			if self:Get("fog") then
				Lighting.FogEnd = 1e5
			end
		end))
		maid:Give(function()
			Lighting.ClockTime = original.clock
			Lighting.FogStart = original.fogStart
			Lighting.FogEnd = original.fogEnd
			for atmosphere, density in atmospheres do
				atmosphere.Density = density
			end
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
