--!strict
-- Copy Chat: repeat everything a player says, as you, a moment later. Very annoying.
local TextChatService = game:GetService("TextChatService")
local Players = game:GetService("Players")
local Registry = require("../../core/registry")

local function say(text: string)
	pcall(function()
		local channels = TextChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		if general then
			(general :: any):SendAsync(text)
		else
			local events = game:GetService("ReplicatedStorage"):FindFirstChild("DefaultChatSystemChatEvents")
			local request = events and events:FindFirstChild("SayMessageRequest")
			if request then
				(request :: any):FireServer(text, "All")
			end
		end
	end)
end

return Registry.define({
	name = "Copy Chat",
	category = "Players",
	group = "Chat",
	icon = "two-speech-bubbles",
	description = "Repeat everything someone says, as you. Annoying on purpose.",
	settings = {
		{ id = "target", kind = "playerlist", label = "Copy", default = "", buttons = {} },
		{ id = "delay", kind = "slider", label = "After", default = 0.6, min = 0, max = 5, step = 0.1, suffix = " s" },
		{ id = "style", kind = "choice", label = "Style", default = "Same", options = { "Same", "Mocking", "Backwards" } },
	} :: { any },
	enable = function(self: any, maid: any)
		local function transform(text: string): string
			local style = self:Get("style")
			if style == "Backwards" then
				return text:reverse()
			elseif style == "Mocking" then
				local out, up = {}, false
				for c in text:gmatch(".") do
					if c:match("%a") then
						up = not up
						table.insert(out, if up then c:upper() else c:lower())
					else
						table.insert(out, c)
					end
				end
				return table.concat(out)
			end
			return text
		end
		local function heard(p: Player?, text: string)
			if p and p.Name == self:Get("target") and p ~= Players.LocalPlayer then
				task.delay(self:Get("delay"), say, transform(text))
			end
		end
		maid:Give(TextChatService.MessageReceived:Connect(function(message: TextChatMessage)
			local source = message.TextSource
			heard(if source then Players:GetPlayerByUserId(source.UserId) else nil, message.Text)
		end))
		for _, p in Players:GetPlayers() do
			maid:Give(p.Chatted:Connect(function(text)
				if TextChatService.ChatVersion == Enum.ChatVersion.LegacyChatService then
					heard(p, text)
				end
			end))
		end
	end,
})
