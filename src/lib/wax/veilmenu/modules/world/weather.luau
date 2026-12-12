--!strict
-- Weather: rain, snow or drifting dust around you, on your screen only.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Weather",
	category = "World",
	group = "Lighting",
	icon = "cloud",
	persist = true,
	description = "Rain, snow or drifting dust around you. Only you see it.",
	settings = {
		{ id = "kind", kind = "choice", label = "Weather", default = "Snow", options = { "Rain", "Snow", "Dust" } },
		{ id = "amount", kind = "slider", label = "How much", default = 50, min = 5, max = 100, step = 5, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local cloud = Instance.new("Part")
		cloud.Name = "VeilWeather"
		cloud.Anchored, cloud.CanCollide, cloud.CanQuery, cloud.CanTouch = true, false, false, false
		cloud.Transparency = 1
		cloud.Size = Vector3.new(120, 1, 120)
		cloud.Parent = workspace
		maid:Give(cloud)
		local emitter = Instance.new("ParticleEmitter")
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Parent = cloud
		local function apply()
			local kind = self:Get("kind")
			local k = self:Get("amount") / 100
			if kind == "Rain" then
				emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				emitter.Speed = NumberRange.new(90, 110)
				emitter.Lifetime = NumberRange.new(0.8, 1)
				emitter.Size = NumberSequence.new(0.12)
				emitter.Color = ColorSequence.new(Color3.fromRGB(180, 200, 230))
				emitter.Transparency = NumberSequence.new(0.4)
				emitter.Rate = 1500 * k
				emitter.SpreadAngle = Vector2.new(4, 4)
				emitter.Squash = NumberSequence.new(-4)
			elseif kind == "Snow" then
				emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
				emitter.Speed = NumberRange.new(8, 14)
				emitter.Lifetime = NumberRange.new(6, 9)
				emitter.Size = NumberSequence.new(0.25)
				emitter.Color = ColorSequence.new(Color3.new(1, 1, 1))
				emitter.Transparency = NumberSequence.new(0.2)
				emitter.Rate = 500 * k
				emitter.SpreadAngle = Vector2.new(25, 25)
				emitter.Squash = NumberSequence.new(0)
			else
				emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
				emitter.Speed = NumberRange.new(2, 5)
				emitter.Lifetime = NumberRange.new(5, 8)
				emitter.Size = NumberSequence.new(1.2)
				emitter.Color = ColorSequence.new(Color3.fromRGB(210, 190, 160))
				emitter.Transparency = NumberSequence.new(0.85)
				emitter.Rate = 120 * k
				emitter.SpreadAngle = Vector2.new(80, 80)
				emitter.Squash = NumberSequence.new(0)
			end
		end
		apply()
		self.apply = apply
		maid:Give(RunService.RenderStepped:Connect(function()
			local at = util.camera().CFrame.Position
			cloud.CFrame = CFrame.new(at + Vector3.new(0, if self:Get("kind") == "Rain" then 60 else 40, 0))
		end))
	end,
	changed = function(self: any)
		if self.apply then
			self.apply()
		end
	end,
})
