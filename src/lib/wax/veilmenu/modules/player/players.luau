--!strict
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

local function target(self: any): Player?
	local name = self:Get("target")
	return if name ~= "" then Players:FindFirstChild(name) :: Player? else nil
end

local function spectate(self: any)
	local camera = util.camera()
	local who = target(self)
	local humanoid = if self:Get("spectate") and who then util.humanoid(who) else nil
	camera.CameraSubject = humanoid or util.humanoid() or camera.CameraSubject
end

return Registry.define({
	name = "Players",
	category = "Player",
	icon = "two-people",
	toggleable = false,
	description = "Watch another player, or go to them.",
	settings = {
		{ id = "target", kind = "players", label = "Player", default = "" },
		{ id = "spectate", kind = "toggle", label = "Spectate", default = false },
		{
			id = "goto",
			kind = "action",
			label = "Go to them",
			default = false,
			run = function(self: any)
				local who = target(self)
				local root = if who then util.root(who) else nil
				if not root then
					Registry.notify("Players", "Pick a player who's in the game first.", "bad")
					return
				end
				util.teleport(root.CFrame * CFrame.new(0, 0, 4))
			end,
		},
		{
			id = "stop",
			kind = "action",
			label = "Stop watching",
			default = false,
			run = function(self: any)
				self:Set("spectate", false)
			end,
		},
	} :: { any },
	info = function(self: any)
		return if self:Get("spectate") and self:Get("target") ~= "" then self:Get("target") else nil
	end,
	enable = function(self: any, maid: any)
		-- The watched player respawning or leaving.
		util.eachCharacter(maid, function(who, _character, _life)
			if self:Get("spectate") and who.Name == self:Get("target") then
				task.wait(0.2)
				spectate(self)
			end
		end)
		maid:Give(Players.PlayerRemoving:Connect(function(who)
			if who.Name == self:Get("target") and self:Get("spectate") then
				self:Set("spectate", false)
				Registry.notify("Players", `{who.DisplayName} left.`)
			end
		end))
		maid:Give(function()
			self.values.spectate = false
			spectate(self)
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		spectate(self)
	end,
})
