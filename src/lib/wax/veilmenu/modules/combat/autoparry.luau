--!strict
-- Auto Block: presses your block key the moment an enemy close to you starts an attack animation (any animation
-- named like an attack: swing, slash, punch, attack, hit...). Works in most sword and fighting games.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local env = require("../../core/env")

local WORDS = { "attack", "swing", "slash", "punch", "hit", "stab", "combo", "strike", "kick", "heavy", "light", "m1" }

return Registry.define({
	name = "Auto Block",
	category = "Combat",
	group = "Defence",
	icon = "shield-lock",
	description = "Blocks for you when an enemy near you starts an attack.",
	settings = {
		{ id = "block", kind = "key", label = "Your block key", default = "F" },
		{ id = "range", kind = "slider", label = "Within", default = 14, min = 4, max = 40, step = 1, suffix = " studs" },
		{ id = "hold", kind = "slider", label = "Hold block for", default = 0.35, min = 0.1, max = 1.5, step = 0.05, suffix = " s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local vim: any = nil
		pcall(function()
			vim = game:GetService("VirtualInputManager")
		end)
		local press = env.get("keypress")
		local release = env.get("keyrelease")
		local blocking = false
		local function block()
			if blocking then
				return
			end
			blocking = true
			local code = (Enum.KeyCode :: any)[self:Get("block")]
			if not code then
				blocking = false
				return
			end
			if vim then
				pcall(vim.SendKeyEvent, vim, true, code, false, game)
			elseif type(press) == "function" then
				pcall(press, code.Value)
			end
			task.delay(self:Get("hold"), function()
				if vim then
					pcall(vim.SendKeyEvent, vim, false, code, false, game)
				elseif type(release) == "function" then
					pcall(release, code.Value)
				end
				blocking = false
			end)
		end
		local seen: { [AnimationTrack]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		maid:Give(RunService.Heartbeat:Connect(function()
			local me = util.root()
			if not me then
				return
			end
			for _, p in game:GetService("Players"):GetPlayers() do
				local them = util.root(p)
				local humanoid = util.humanoid(p)
				if p == util.player or not them or not humanoid or (them.Position - me.Position).Magnitude > self:Get("range") then
					continue
				end
				local animator = humanoid:FindFirstChildOfClass("Animator")
				if not animator then
					continue
				end
				for _, track in animator:GetPlayingAnimationTracks() do
					if not seen[track] then
						seen[track] = true
						local name = (track.Name .. " " .. (if track.Animation then track.Animation.Name else "")):lower()
						for _, w in WORDS do
							if name:find(w, 1, true) then
								block()
								break
							end
						end
					end
				end
			end
		end))
	end,
})
