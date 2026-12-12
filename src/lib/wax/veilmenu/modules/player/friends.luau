--!nonstrict
-- Friends Online: your friends who are playing right now and what, and a button to join their exact server.
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local Panel = require("../../ui/panel")
local TeleportService = game:GetService("TeleportService")

return Registry.define({
	name = "Friends Online",
	category = "Players",
	group = "Server",
	icon = "two-people",
	description = "Which friends are playing right now, and join their exact server in one click.",
	settings = {} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "Friends", title = "Friends online", icon = "two-people", width = 440, height = 460, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(14, 14, 10, 14), kit.list(6) })
		local function render()
			local ok, friends = pcall(function()
				return (util.player :: any):GetFriendsOnline(200)
			end)
			for _, c in list:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			if not ok or type(friends) ~= "table" then
				kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Text = "Couldn't get your friends list.", TextColor3 = Theme.faint, TextSize = 12.5, Parent = list })
				return
			end
			table.sort(friends, function(a, b)
				return (a.PlaceId and 1 or 0) > (b.PlaceId and 1 or 0)
			end)
			for i, f in friends do
				local playing = f.PlaceId ~= nil and f.GameId ~= nil
				local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 50), BackgroundColor3 = Theme.surface, Parent = list }, { kit.corner(9) })
				kit.new("ImageLabel", { Position = UDim2.fromOffset(10, 9), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = Theme.raised, BackgroundTransparency = 0, Image = `rbxthumb://type=AvatarHeadShot&id={f.VisitorId}&w=48&h=48`, Parent = row }, { kit.round() })
				kit.new("TextLabel", { Position = UDim2.fromOffset(52, 8), Size = UDim2.new(1, -140, 0, 17), Text = f.DisplayName or f.UserName, TextSize = 13.5, FontFace = Theme.fonts.semibold, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
				kit.new("TextLabel", { Position = UDim2.fromOffset(52, 26), Size = UDim2.new(1, -140, 0, 15), Text = f.LastLocation or (if playing then "Playing" else "Online"), TextSize = 11.5, TextColor3 = Theme.muted, FontFace = Theme.fonts.regular, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
				if playing then
					local join = kit.new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(70, 30), Text = "Join", TextSize = 12.5, FontFace = Theme.fonts.semibold, BackgroundColor3 = Theme.raised, Parent = row }, { kit.corner(8) })
					join.MouseEnter:Connect(function()
						anim.to(join, { BackgroundColor3 = Theme.surface2 }, anim.fast())
					end)
					join.MouseLeave:Connect(function()
						anim.to(join, { BackgroundColor3 = Theme.raised }, anim.fast())
					end)
					join.MouseButton1Click:Connect(function()
						local okJoin, err = pcall(function()
							TeleportService:TeleportToPlaceInstance(f.PlaceId, f.GameId, util.player)
						end)
						if not okJoin then
							Registry.notify("Join", tostring(err), "bad")
						end
					end)
				end
			end
		end
		task.spawn(render)
		panel.button("arrow-rotate-right", "Refresh", function()
			task.spawn(render)
		end)
	end,
})
