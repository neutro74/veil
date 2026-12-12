--!nonstrict
-- Listen In: hear the game (and voice chat) as if you were standing where another player is.
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Listen In",
	category = "Players",
	group = "Interact",
	icon = "headphones",
	description = "Hear everything around another player, voice chat included, as if you stood there.",
	settings = {
		{ id = "target", kind = "playerlist", label = "Listen to", default = "", buttons = {} },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local name = self:Get("target")
			local p = if name ~= "" then Players:FindFirstChild(name) else nil
			local head = p and p.Character and p.Character:FindFirstChild("Head")
			if head then
				pcall(SoundService.SetListener, SoundService, Enum.ListenerType.ObjectPosition, head)
			else
				pcall(SoundService.SetListener, SoundService, Enum.ListenerType.Camera)
			end
		end))
		maid:Give(function()
			pcall(SoundService.SetListener, SoundService, Enum.ListenerType.Camera)
		end)
	end,
})
