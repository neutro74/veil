--!strict
-- Staff Alert: tells you when someone who runs the game (a high rank in the group that owns it), a Roblox admin
-- or a friend of yours is in the server, and can hide the menu or leave for you.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

local ROBLOX_STAFF_GROUP = 1200769

return Registry.define({
	name = "Staff Alert",
	category = "Players",
	group = "Server",
	icon = "shield-lock",
	persist = true,
	description = "Warns you when the game's staff or a Roblox admin is in the server, and can leave for you.",
	settings = {
		{ id = "rank", kind = "slider", label = "Group rank that counts as staff", default = 100, min = 1, max = 255, step = 1, hint = "For games owned by a group. Owners are 255; moderators are usually 100 to 250." },
		{ id = "friends", kind = "toggle", label = "Tell me about friends too", default = true },
		{ id = "action", kind = "choice", label = "When staff join", default = "Warn me", options = { "Warn me", "Hide the menu", "Leave the game" } },
	} :: { any },
	info = function(self: any): string?
		return if self.found and self.found > 0 then `{self.found} staff` else nil
	end,
	enable = function(self: any, maid: any)
		self.found = 0
		local function check(target: Player, joined: boolean)
			if target == util.player then
				return
			end
			local who: any = target
			local me: any = util.player
			task.spawn(function()
				local what: string? = nil
				if game.CreatorType == Enum.CreatorType.Group then
					local ok, rank = pcall(who.GetRankInGroup, who, game.CreatorId)
					if ok and type(rank) == "number" and rank >= self:Get("rank") then
						local okRole, role = pcall(who.GetRoleInGroup, who, game.CreatorId)
						what = if okRole and type(role) == "string" then role else `rank {rank}`
					end
				elseif target.UserId == game.CreatorId then
					what = "the game's owner"
				end
				local okStaff, isStaff = pcall(who.IsInGroup, who, ROBLOX_STAFF_GROUP)
				if okStaff and isStaff then
					what = "Roblox staff"
				end
				if what then
					self.found += 1
					Registry.notify("Staff in the server", `{target.DisplayName} (@{target.Name}) is {what}.`, "bad")
					local action = self:Get("action")
					if action == "Hide the menu" then
						local shared = env.genv().VeilMenu
						local window = shared and shared.window
						if window then
							window.setVisible(false)
						end
					elseif action == "Leave the game" then
						util.player:Kick(`Left: {target.DisplayName} ({what}) joined.`)
					end
				elseif self:Get("friends") then
					local ok, friends = pcall(me.IsFriendsWith, me, target.UserId)
					if ok and friends then
						Registry.notify("Friend", `{target.DisplayName} {if joined then "joined" else "is here"}.`)
					end
				end
			end)
		end
		for _, target in Players:GetPlayers() do
			check(target, false)
		end
		maid:Give(Players.PlayerAdded:Connect(function(target)
			check(target, true)
		end))
		maid:Give(function()
			self.found = nil
		end)
	end,
})
