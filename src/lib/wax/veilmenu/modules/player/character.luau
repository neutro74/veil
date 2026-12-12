--!strict
-- Your character's tuning, from Infinite Yield 6.5's commands (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): hip height,
-- max slope angle, never sitting, frozen animations, and reset / refresh (respawn where you stand).
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Character",
	category = "Character",
	group = "Body",
	icon = "person-standing",
	description = "Hip height, steep slopes, never sitting, frozen animations, and respawning in place.",
	settings = {
		{ id = "hip", kind = "slider", label = "Hip height", default = 0, min = 0, max = 30, step = 0.5, suffix = " studs", hint = "0 leaves the game's own." },
		{ id = "slope", kind = "slider", label = "Max slope", default = 46, min = 0, max = 89, step = 1, suffix = "°" },
		{ id = "nosit", kind = "toggle", label = "Never sit", default = false },
		{ id = "freeze", kind = "toggle", label = "Freeze animations", default = false },
		{
			id = "refresh",
			kind = "action",
			label = "Refresh",
			icon = "arrow-rotate-right",
			default = false,
			run = function()
				-- Respawn and come back to the same spot (IY "refresh").
				local root = util.root()
				local humanoid = util.humanoid()
				if not root or not humanoid then
					return
				end
				local spot = root.CFrame
				local camera = util.camera().CFrame
				humanoid.Health = 0
				task.spawn(function()
					local character = util.player.CharacterAdded:Wait()
					local newRoot = util.waitRoot(character, 10)
					if newRoot then
						task.wait(0.1)
						newRoot.CFrame = spot
						util.camera().CFrame = camera
					end
				end)
			end,
		},
		{
			id = "reset",
			kind = "action",
			label = "Reset",
			icon = "trash-can",
			default = false,
			run = function()
				local humanoid = util.humanoid()
				if humanoid then
					humanoid.Health = 0
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local original = { hip = humanoid.HipHeight, slope = humanoid.MaxSlopeAngle }
			local animator = humanoid:FindFirstChildOfClass("Animator")
			local function apply()
				humanoid.HipHeight = if self:Get("hip") > 0 then self:Get("hip") else original.hip
				humanoid.MaxSlopeAngle = self:Get("slope")
				humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, not self:Get("nosit"))
				if self:Get("nosit") and humanoid.Sit then
					humanoid.Sit = false
				end
				if animator then
					for _, track in animator:GetPlayingAnimationTracks() do
						track:AdjustSpeed(if self:Get("freeze") then 0 else 1)
					end
				end
			end
			apply()
			self.apply = apply
			life:Give(humanoid:GetPropertyChangedSignal("Sit"):Connect(function()
				if self:Get("nosit") and humanoid.Sit then
					humanoid.Sit = false
				end
			end))
			if animator then
				life:Give(animator.AnimationPlayed:Connect(function(track)
					if self:Get("freeze") then
						track:AdjustSpeed(0)
					end
				end))
			end
			life:Give(function()
				self.apply = nil
				if humanoid.Parent then
					humanoid.HipHeight = original.hip
					humanoid.MaxSlopeAngle = original.slope
					humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
					if animator then
						for _, track in animator:GetPlayingAnimationTracks() do
							track:AdjustSpeed(1)
						end
					end
				end
			end)
		end)
		local _ = Players
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
