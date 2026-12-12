--!nonstrict
-- Mimic: copy what a player does: their animations play on you (everyone sees), and optionally you stick beside
-- them, moving as they move.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Mimic",
	category = "Players",
	group = "Interact",
	icon = "person-with-smaller-person",
	description = "Copy a player: their animations play on you, and you can shadow their every move.",
	settings = {
		{ id = "target", kind = "playerlist", label = "Copy", default = "", buttons = {} },
		{ id = "follow", kind = "toggle", label = "Shadow their movement", default = true },
		{ id = "side", kind = "slider", label = "Beside them by", default = 4, min = -10, max = 10, step = 0.5, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		local t = self:Get("target")
		return if t ~= "" then t else nil
	end,
	enable = function(self: any, maid: any)
		local copies: { [string]: AnimationTrack } = {}
		local function stopAll()
			for _, t in copies do
				pcall(t.Stop, t)
			end
			table.clear(copies)
		end
		maid:Give(stopAll)
		maid:Give(RunService.Heartbeat:Connect(function()
			local name = self:Get("target")
			local who = if name ~= "" then Players:FindFirstChild(name) else nil
			local theirs = who and util.humanoid(who)
			local mine = util.humanoid()
			local myAnimator = mine and mine:FindFirstChildOfClass("Animator")
			local theirAnimator = theirs and theirs:FindFirstChildOfClass("Animator")
			if not myAnimator or not theirAnimator then
				stopAll()
				return
			end
			local live = {}
			for _, track in theirAnimator:GetPlayingAnimationTracks() do
				local id = track.Animation and track.Animation.AnimationId
				if id and id ~= "" then
					live[id] = true
					local copy = copies[id]
					if not copy then
						local a = Instance.new("Animation")
						a.AnimationId = id
						local ok, loaded = pcall(myAnimator.LoadAnimation, myAnimator, a)
						if ok then
							copy = loaded
							copy.Priority = Enum.AnimationPriority.Action4
							copy:Play(0.1, track.WeightCurrent, track.Speed)
							copies[id] = copy
						end
					end
					if copy then
						copy.TimePosition = track.TimePosition
						copy:AdjustSpeed(track.Speed)
					end
				end
			end
			for id, t in copies do
				if not live[id] then
					t:Stop(0.15)
					copies[id] = nil
				end
			end
			if self:Get("follow") then
				local them, root = util.root(who), util.root()
				if them and root then
					root.CFrame = them.CFrame * CFrame.new(self:Get("side"), 0, 0)
					root.AssemblyLinearVelocity = them.AssemblyLinearVelocity
				end
			end
		end))
	end,
})
