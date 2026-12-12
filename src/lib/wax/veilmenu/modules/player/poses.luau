--!strict
-- Poses: sit on the ground, lie down, play dead or stand frozen like a statue, anywhere. Everyone sees it.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Poses",
	category = "Character",
	group = "Body",
	icon = "person-crouching",
	description = "Sit, lie down, play dead or freeze like a statue. Everyone sees it.",
	settings = {
		{ id = "pose", kind = "choice", label = "Pose", default = "Sit", options = { "Sit", "Lie down", "Play dead", "Statue" } },
	} :: { any },
	info = function(self: any): string?
		return self:Get("pose")
	end,
	enable = function(self: any, maid: any)
		local humanoid, root = util.humanoid(), util.root()
		if not humanoid or not root then
			error("you need to have spawned")
		end
		local pose = self:Get("pose")
		local tracks = {}
		if pose == "Sit" then
			humanoid.Sit = true
			maid:Give(function()
				humanoid.Sit = false
				humanoid.Jump = true
			end)
		elseif pose == "Lie down" or pose == "Play dead" then
			humanoid.PlatformStand = true
			root.CFrame = root.CFrame * CFrame.new(0, -1.5, 0) * CFrame.Angles(math.rad(if pose == "Lie down" then -90 else 90), 0, 0)
			maid:Give(function()
				humanoid.PlatformStand = false
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		else
			local animator = humanoid:FindFirstChildOfClass("Animator")
			if animator then
				for _, track in animator:GetPlayingAnimationTracks() do
					track:AdjustSpeed(0)
					table.insert(tracks, track)
				end
			end
			root.Anchored = true
			maid:Give(function()
				root.Anchored = false
				for _, t in tracks do
					t:AdjustSpeed(1)
				end
			end)
		end
	end,
	changed = function(self: any)
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})
