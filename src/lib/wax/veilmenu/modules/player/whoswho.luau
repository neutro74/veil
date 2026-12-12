--!strict
-- Who's Who: everyone in the server with how old their account is, whether they're Premium or verified, if
-- they're your friend, and how many of their friends are here (alts and groups stand out).
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local Panel = require("../../ui/panel")

local function age(days: number): string
	if days < 31 then
		return `{days} days`
	elseif days < 365 then
		return `{math.floor(days / 30)} months`
	end
	return string.format("%.1f years", days / 365)
end

return Registry.define({
	name = "Who's Who",
	category = "Players",
	group = "Server",
	icon = "person-magnifying-glass",
	description = "Everyone's account age, Premium, friends here and more, to spot alts and groups.",
	settings = {} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "WhosWho", title = "Who's Who", icon = "person-magnifying-glass", width = 460, height = 460, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(14, 14, 10, 14), kit.list(6) })
		local friendsCache: { [number]: boolean } = {}
		local function render()
			for _, c in list:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			local players = Players:GetPlayers()
			table.sort(players, function(a, b)
				return a.AccountAge < b.AccountAge
			end)
			for i, p in players do
				local facts = { `account {age(p.AccountAge)}` }
				if p.MembershipType == Enum.MembershipType.Premium then
					table.insert(facts, "Premium")
				end
				if (p :: any).HasVerifiedBadge then
					table.insert(facts, "verified")
				end
				if p ~= util.player then
					local f = friendsCache[p.UserId]
					if f == nil then
						local ok, yes = pcall((util.player :: any).IsFriendsWith, util.player, p.UserId)
						f = ok and yes == true
						friendsCache[p.UserId] = f
					end
					if f then
						table.insert(facts, "your friend")
					end
				end
				if p.AccountAge < 30 then
					table.insert(facts, "new account")
				end
				local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 52), BackgroundColor3 = Theme.surface, Parent = list }, { kit.corner(9) })
				kit.new("ImageLabel", { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Theme.raised, BackgroundTransparency = 0, Image = `rbxthumb://type=AvatarHeadShot&id={p.UserId}&w=48&h=48`, Parent = row }, { kit.round() })
				kit.new("TextLabel", { Position = UDim2.fromOffset(52, 8), Size = UDim2.new(1, -62, 0, 17), Text = `{p.DisplayName}  <font color="{Theme.hex(Theme.faint)}">@{p.Name}</font>`, RichText = true, TextSize = 13.5, FontFace = Theme.fonts.semibold, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
				kit.new("TextLabel", { Position = UDim2.fromOffset(52, 27), Size = UDim2.new(1, -62, 0, 15), Text = table.concat(facts, " · "), TextSize = 11.5, TextColor3 = if p.AccountAge < 30 then Theme.text else Theme.muted, FontFace = Theme.fonts.regular, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
			end
		end
		task.spawn(render)
		maid:Give(Players.PlayerAdded:Connect(function()
			task.wait(1)
			render()
		end))
		maid:Give(Players.PlayerRemoving:Connect(function()
			task.defer(render)
		end))
	end,
})
