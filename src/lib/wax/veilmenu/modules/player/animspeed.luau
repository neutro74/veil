--!strict
-- Animation Speed: speed up or slow down your character's animations (walk, run, idle, emotes): turbo legs,
-- slow motion, or frozen.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Animation Speed",
	category = "Character",
	group = "Body",
	icon = "clock-spin-reverse",
	description = "Speed up or slow down your animations: turbo legs, slow motion, or frozen.",
	settings = {
		{ id = "speed", kind = "slider", label = "Speed", default = 2.5, min = 0, max = 8, step = 0.25, suffix = "×" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local humanoid = util.humanoid()
			local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
			if animator then
				for _, track in animator:GetPlayingAnimationTracks() do
					track:AdjustSpeed(self:Get("speed"))
				end
			end
		end))
		maid:Give(function()
			local humanoid = util.humanoid()
			local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
			if animator then
				for _, track in animator:GetPlayingAnimationTracks() do
					track:AdjustSpeed(1)
				end
			end
		end)
	end,
})
