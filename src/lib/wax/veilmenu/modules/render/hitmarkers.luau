--!strict
-- Hit Markers: a cross flashes on your crosshair (with a tick sound) when someone you're aiming near loses health.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Hit Markers",
	category = "Visuals",
	group = "Screen",
	icon = "crosshairs",
	persist = true,
	description = "A cross flashes on your crosshair, with a tick, when someone you're aiming near gets hurt.",
	settings = {
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "sound", kind = "toggle", label = "Sound", default = true },
		{ id = "near", kind = "slider", label = "Counts within", default = 220, min = 40, max = 600, step = 20, suffix = " px of the crosshair" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("HitMarkers", 6))
		local cross = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundTransparency = 1, Parent = layer })
		local bars = {}
		for i, angle in { 45, -45, 135, -135 } do
			local r = math.rad(angle)
			bars[i] = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, math.cos(r) * 7, 0.5, math.sin(r) * 7), Size = UDim2.fromOffset(7, 2), Rotation = angle, BackgroundTransparency = 1, Parent = cross })
		end
		local tick = Instance.new("Sound")
		tick.SoundId = "rbxasset://sounds/electronicpingshort.wav"
		tick.Volume = 0.5
		tick.Parent = SoundService
		maid:Give(tick)
		local function flash(big: boolean)
			local color = controls.color(self:Get("color"))
			for _, b in bars do
				b.BackgroundColor3 = color
				b.BackgroundTransparency = 0
				anim.to(b, { BackgroundTransparency = 1 }, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
			end
			cross.Size = UDim2.fromOffset(if big then 30 else 26, if big then 30 else 26)
			anim.to(cross, { Size = UDim2.fromOffset(22, 22) }, anim.ease())
			if self:Get("sound") then
				tick:Play()
			end
		end
		util.eachCharacter(maid, function(_target, character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local last = humanoid.Health
			life:Give(humanoid.HealthChanged:Connect(function(health)
				local dropped = health < last
				last = health
				if not dropped then
					return
				end
				local root = util.root(_target)
				if not root then
					return
				end
				local camera = util.camera()
				local point, on = camera:WorldToViewportPoint(root.Position)
				if on and (Vector2.new(point.X, point.Y) - camera.ViewportSize / 2).Magnitude < self:Get("near") then
					flash(health <= 0)
				end
			end))
		end)
		local _ = Players
	end,
})
