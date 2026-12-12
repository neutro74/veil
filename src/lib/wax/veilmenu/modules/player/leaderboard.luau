--!nonstrict
-- Leaderboard: every player's stats (the game's leaderstats) in one sortable window: who's richest, who has the
-- most kills.
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local Panel = require("../../ui/panel")

return Registry.define({
	name = "Leaderboard",
	category = "Players",
	group = "Server",
	icon = "trophy",
	description = "Everyone's stats in one window, sorted by whichever stat you pick.",
	settings = {
		{ id = "stat", kind = "text", label = "Sort by (stat name)", default = "", placeholder = "Coins" },
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "Leaderboard", title = "Leaderboard", icon = "trophy", width = 460, height = 460, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(14, 14, 10, 14), kit.list(5) })
		local function statsOf(p: Player): { [string]: any }
			local out = {}
			local ls = p:FindFirstChild("leaderstats")
			if ls then
				for _, v in ls:GetChildren() do
					if v:IsA("ValueBase") then
						out[v.Name] = (v :: any).Value
					end
				end
			end
			return out
		end
		local function render()
			for _, c in list:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			local players = Players:GetPlayers()
			local key = self:Get("stat")
			if key == "" then
				local first = players[1] and players[1]:FindFirstChild("leaderstats")
				local v = first and first:FindFirstChildWhichIsA("ValueBase")
				key = if v then v.Name else ""
			end
			table.sort(players, function(a, b)
				local x, y = tonumber(statsOf(a)[key]) or 0, tonumber(statsOf(b)[key]) or 0
				return x > y
			end)
			for i, p in players do
				local parts = {}
				for name, value in statsOf(p) do
					table.insert(parts, `{name} {value}`)
				end
				local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.surface, Parent = list }, { kit.corner(9) })
				kit.new("TextLabel", { Position = UDim2.fromOffset(12, 0), Size = UDim2.fromOffset(28, 44), Text = tostring(i), TextSize = 14, FontFace = Theme.fonts.bold, TextColor3 = Theme.faint, Parent = row })
				kit.new("TextLabel", { Position = UDim2.fromOffset(40, 6), Size = UDim2.new(1, -50, 0, 17), Text = p.DisplayName, TextSize = 13.5, FontFace = Theme.fonts.semibold, Parent = row })
				kit.new("TextLabel", { Position = UDim2.fromOffset(40, 23), Size = UDim2.new(1, -50, 0, 15), Text = if #parts > 0 then table.concat(parts, "  ·  ") else "No stats", TextSize = 11.5, TextColor3 = Theme.muted, FontFace = Theme.fonts.mono, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
			end
		end
		render()
		task.spawn(function()
			while self.enabled and self.maid == maid do
				task.wait(3)
				if self.enabled then
					render()
				end
			end
		end)
	end,
})
