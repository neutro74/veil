--!strict
-- Chat Logs (Infinite Yield 6.5's "chatlogs", MIT, (c) 2026 EdgeIY): a panel of what's been said, kept even after the
-- game's chat window fades or is hidden.
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Chat Logs",
	category = "Players",
	group = "Server",
	icon = "list-bulleted",
	description = "A panel of everything said in chat, kept while you play.",
	settings = {
		{ id = "lines", kind = "slider", label = "Lines shown", default = 12, min = 4, max = 30, step = 1 },
		{ id = "side", kind = "choice", label = "Side", default = "Left", options = { "Left", "Right" } },
		{
			id = "clear",
			kind = "action",
			label = "Clear",
			icon = "trash-can",
			default = false,
			run = function(self: any)
				if self.clear then
					self.clear()
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = maid:Give(kit.new("Frame", {
			Name = "ChatLogs",
			Size = UDim2.fromOffset(300, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.15,
			Parent = hud.screen,
		}, { kit.corner(12), kit.stroke(), kit.pad(12, 12, 8, 10), kit.list(3) }))
		kit.new("TextLabel", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 16), Text = "Chat", TextSize = 12, TextColor3 = Theme.faint, FontFace = Theme.fonts.semibold, Parent = panel })
		local order = 0
		local rows: { TextLabel } = {}
		local function place()
			local left = self:Get("side") == "Left"
			panel.AnchorPoint = Vector2.new(if left then 0 else 1, 1)
			panel.Position = if left then UDim2.new(0, 16, 1, -90) else UDim2.new(1, -16, 1, -90)
		end
		place()
		local function trim()
			while #rows > self:Get("lines") do
				local oldest = table.remove(rows, 1)
				if oldest then
					oldest:Destroy()
				end
			end
		end
		self.place = function()
			place()
			trim()
		end
		self.clear = function()
			for _, row in rows do
				row:Destroy()
			end
			table.clear(rows)
		end
		local function add(name: string, text: string)
			order += 1
			local row = kit.new("TextLabel", {
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				RichText = true,
				TextWrapped = true,
				Text = `<font color="{Theme.hex(Theme.muted)}">{name}</font>  {text:gsub("[<>&]", { ["<"] = "&lt;", [">"] = "&gt;", ["&"] = "&amp;" })}`,
				TextSize = 12.5,
				Parent = panel,
			})
			anim.hide(row)
			anim.fade(row, true, anim.ease())
			table.insert(rows, row)
			trim()
		end
		if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
			maid:Give(TextChatService.MessageReceived:Connect(function(message: TextChatMessage)
				local source = message.TextSource
				local who = if source then Players:GetPlayerByUserId(source.UserId) else nil
				add(if who then who.DisplayName else "System", message.Text)
			end))
		else
			local function watch(target: Player)
				maid:Give(target.Chatted:Connect(function(text)
					add(target.DisplayName, text)
				end))
			end
			for _, target in Players:GetPlayers() do
				watch(target)
			end
			maid:Give(Players.PlayerAdded:Connect(watch))
		end
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.place then
			self.place()
		end
	end,
})
