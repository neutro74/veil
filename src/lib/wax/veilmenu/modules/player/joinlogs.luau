--!strict
-- A notification when someone joins or leaves (Infinite Yield 6.5's "joinlogs", (c) 2026 EdgeIY, MIT).
local Players = game:GetService("Players")

local Registry = require("../../core/registry")

return Registry.define({
	name = "Join Logs",
	category = "Players",
	group = "Server",
	icon = "bell",
	persist = true,
	description = "Tells you when someone joins or leaves the server.",
	settings = {
		{ id = "joins", kind = "toggle", label = "Joins", default = true },
		{ id = "leaves", kind = "toggle", label = "Leaves", default = true },
		{ id = "friends", kind = "toggle", label = "Only friends", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local function wanted(target: Player): boolean
			if not self:Get("friends") then
				return true
			end
			local ok, friend = pcall(function()
				return target:IsFriendsWithAsync(Players.LocalPlayer.UserId)
			end)
			return ok and friend == true
		end
		maid:Give(Players.PlayerAdded:Connect(function(target)
			if self:Get("joins") and wanted(target) then
				Registry.notify(target.DisplayName, `@{target.Name} joined`)
			end
		end))
		maid:Give(Players.PlayerRemoving:Connect(function(target)
			if self:Get("leaves") and wanted(target) then
				Registry.notify(target.DisplayName, `@{target.Name} left`)
			end
		end))
	end,
})
