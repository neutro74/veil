--!strict
-- Alerts: little warnings for things you'd want to know: you're low on health, someone said your name, a player
-- is right next to you, or a player you're watching for joins.
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Alerts",
	category = "Utility",
	group = "Client",
	icon = "bell",
	persist = true,
	description = "Warns you at low health, when someone says your name, or gets right up close.",
	settings = {
		{ id = "health", kind = "slider", label = "Low health below", default = 30, min = 0, max = 90, step = 5, suffix = "%" },
		{ id = "mention", kind = "toggle", label = "Someone says my name", default = true },
		{ id = "close", kind = "slider", label = "Someone within", default = 0, min = 0, max = 40, step = 2, suffix = " studs", hint = "0 turns this off." },
		{ id = "watch", kind = "text", label = "Tell me when these join", default = "", placeholder = "name, another name" },
	} :: { any },
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local warned = false
			life:Give(humanoid.HealthChanged:Connect(function(h)
				local pct = h / math.max(humanoid.MaxHealth, 1) * 100
				if pct < self:Get("health") and h > 0 and not warned then
					warned = true
					Registry.notify("Low health", `{math.floor(pct)}% left.`, "bad")
				elseif pct > self:Get("health") + 10 then
					warned = false
				end
			end))
		end)
		local me = util.player
		local names = { me.Name:lower(), me.DisplayName:lower() }
		maid:Give(TextChatService.MessageReceived:Connect(function(message)
			if not self:Get("mention") then
				return
			end
			local source = message.TextSource
			if source and source.UserId == me.UserId then
				return
			end
			local text = message.Text:lower()
			for _, n in names do
				if #n >= 3 and text:find(n, 1, true) then
					local p = if source then Players:GetPlayerByUserId(source.UserId) else nil
					Registry.notify(if p then p.DisplayName else "Chat", message.Text)
					break
				end
			end
		end))
		maid:Give(Players.PlayerAdded:Connect(function(p)
			for n in self:Get("watch"):lower():gmatch("[^,%s]+") do
				if p.Name:lower() == n or p.DisplayName:lower() == n then
					Registry.notify("They're here", `{p.DisplayName} joined.`, "good")
				end
			end
		end))
		local nearAt: { [Player]: number } = {}
		task.spawn(function()
			while self.enabled and self.maid == maid do
				local range = self:Get("close")
				local root = util.root()
				if range > 0 and root then
					for _, p in Players:GetPlayers() do
						local them = util.root(p)
						if p ~= me and them and (them.Position - root.Position).Magnitude < range and os.clock() - (nearAt[p] or 0) > 15 then
							nearAt[p] = os.clock()
							Registry.notify("Close by", `{p.DisplayName} is right next to you.`)
						end
					end
				end
				task.wait(0.5)
			end
		end)
	end,
})
