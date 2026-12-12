--!strict
-- Chat Mute: hide chat messages from people you pick, or messages with words you don't want to see. Only your
-- chat changes.
local TextChatService = game:GetService("TextChatService")
local Players = game:GetService("Players")
local Registry = require("../../core/registry")

return Registry.define({
	name = "Chat Mute",
	category = "Players",
	group = "Chat",
	icon = "speaker-slash",
	description = "Hide chat from players you pick, or any message containing words you list.",
	settings = {
		{
			id = "who",
			kind = "playerlist",
			label = "Players",
			default = "",
			buttons = {
				{
					icon = "speaker-slash",
					hint = "Mute",
					active = function(self: any, name: string): boolean
						return self.data.muted ~= nil and self.data.muted[name] == true
					end,
					run = function(self: any, name: string)
						self.data.muted = self.data.muted or {}
						self.data.muted[name] = if self.data.muted[name] then nil else true
						Registry.Changed:Fire(self, "data", "muted")
					end,
				},
			},
		},
		{ id = "words", kind = "text", label = "Hide messages with", default = "", placeholder = "word, another word" },
	} :: { any },
	enable = function(self: any, maid: any)
		self.data.muted = self.data.muted or {}
		local function hidden(name: string?, text: string): boolean
			if name and self.data.muted[name] then
				return true
			end
			local lower = text:lower()
			for word in self:Get("words"):lower():gmatch("[^,]+") do
				local w = word:gsub("^%s+", ""):gsub("%s+$", "")
				if w ~= "" and lower:find(w, 1, true) then
					return true
				end
			end
			return false
		end
		local previous = TextChatService.OnIncomingMessage
		TextChatService.OnIncomingMessage = function(message: TextChatMessage): any
			local source = message.TextSource
			local p = if source then Players:GetPlayerByUserId(source.UserId) else nil
			if hidden(if p then p.Name else nil, message.Text) then
				local props = Instance.new("TextChatMessageProperties")
				props.Text = " "
				props.PrefixText = ""
				return props
			end
			if previous then
				return previous(message)
			end
			return nil
		end
		maid:Give(function()
			TextChatService.OnIncomingMessage = previous
		end)
	end,
})
