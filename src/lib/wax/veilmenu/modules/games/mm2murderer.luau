--!nonstrict
-- MM2 Murderer: with the knife, take everyone out in turn or stab anyone who comes close (kill aura). Each stab
-- is the knife's own KnifeStabbed and HandleTouched, from right behind them, and you're back in a blink.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local mm2 = require("./mm2")

local function victims(): { Player }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p ~= util.player and util.alive(p) and mm2.role(p) ~= "Dead" then
			table.insert(list, p)
		end
	end
	return list
end

return Registry.define({
	name = "Murderer",
	category = "Games",
	game = mm2.GAME,
	games = { mm2.PLACE, 66654135 },
	icon = "sword",
	description = "With the knife: kill everyone in turn, auto kill all each round, or stab anyone who comes close.",
	settings = {
		{ id = "aura", kind = "toggle", label = "Kill aura", default = true },
		{ id = "range", kind = "slider", label = "Aura range", default = 14, min = 4, max = 40, step = 1, suffix = " studs" },
		{ id = "auto", kind = "toggle", label = "Kill everyone as soon as I'm murderer", default = false },
		{
			id = "all",
			kind = "action",
			label = "Kill everyone now",
			icon = "sword",
			default = false,
			run = function()
				if not mm2.tool("Knife") then
					Registry.notify("Murderer", "You don't have the knife.", "bad")
					return
				end
				task.spawn(function()
					for _, p in victims() do
						if mm2.tool("Knife") and util.alive(p) then
							mm2.stab(p)
							task.wait(0.2)
						end
					end
				end)
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local busy = false
		local last = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			if busy or os.clock() - last < 0.3 or not mm2.tool("Knife") then
				return
			end
			last = os.clock()
			local root = util.root()
			if not root then
				return
			end
			local targets = {}
			for _, p in victims() do
				local them = util.root(p)
				if self:Get("auto") or (self:Get("aura") and them and (them.Position - root.Position).Magnitude <= self:Get("range")) then
					table.insert(targets, p)
				end
			end
			if #targets == 0 then
				return
			end
			busy = true
			task.spawn(function()
				for _, p in targets do
					if util.alive(p) and mm2.tool("Knife") then
						mm2.stab(p)
						task.wait(0.2)
					end
				end
				busy = false
			end)
		end))
	end,
})
