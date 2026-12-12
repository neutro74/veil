--!nonstrict
-- Game Info: who made this game, when it was made and last updated, the server's age, version and size.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local Panel = require("../../ui/panel")

return Registry.define({
	name = "Game Info",
	category = "Utility",
	group = "Client",
	icon = "circle-i",
	description = "Who made the game, when it was made and updated, and this server's age, version and size.",
	settings = {} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "GameInfo", title = "Game info", icon = "circle-i", width = 420, height = 380, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(18, 18, 12, 14), kit.list(8) })
		local function line(order: number, label: string, value: string)
			local row = kit.new("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = list })
			kit.new("TextLabel", { Size = UDim2.new(0.42, 0, 1, 0), Text = label, TextSize = 12.5, TextColor3 = Theme.muted, FontFace = Theme.fonts.regular, Parent = row })
			kit.new("TextLabel", { Position = UDim2.fromScale(0.42, 0), Size = UDim2.new(0.58, 0, 1, 0), Text = value, TextSize = 12.5, FontFace = Theme.fonts.medium, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
		end
		task.spawn(function()
			local ok, info = pcall(function()
				return (MarketplaceService :: any):GetProductInfo(game.PlaceId)
			end)
			info = if ok and type(info) == "table" then info else {}
			local creator = if type(info.Creator) == "table" then info.Creator.Name else "?"
			local up = workspace.DistributedGameTime
			line(1, "Game", info.Name or "?")
			line(2, "Made by", tostring(creator))
			line(3, "Created", tostring(info.Created or "?"):sub(1, 10))
			line(4, "Updated", tostring(info.Updated or "?"):sub(1, 10))
			line(5, "Place id", tostring(game.PlaceId))
			line(6, "Place version", tostring(game.PlaceVersion))
			line(7, "Players", `{#Players:GetPlayers()} of {Players.MaxPlayers}`)
			line(8, "You've been here", string.format("%d min", up // 60))
			line(9, "Server id", game.JobId)
			line(10, "Gravity", tostring(workspace.Gravity))
		end)
	end,
})
