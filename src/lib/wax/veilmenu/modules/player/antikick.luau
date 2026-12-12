--!strict
-- Infinite Yield 6.5's "clientantikick" and "clientantiteleport" (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): kicks and
-- teleports asked for by the game's own LocalScripts are ignored. A kick from the server still lands.
local TeleportService = game:GetService("TeleportService")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

-- The hooks stay for the session (an executor can't always unhook); the module's switch decides if they act.
local state = { kick = false, teleport = false, installed = false }

local function install(): boolean
	if state.installed then
		return true
	end
	local hookmetamethod = env.get("hookmetamethod")
	local getnamecallmethod = env.get("getnamecallmethod")
	local newcclosure = env.get("newcclosure") or function(f: any)
		return f
	end
	local checkcaller = env.get("checkcaller") or function()
		return false
	end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false
	end
	local old: any
	old = hookmetamethod(game, "__namecall", newcclosure(function(...)
		local this = ...
		local method = getnamecallmethod()
		if not checkcaller() then
			if state.kick and this == util.player and (method == "Kick" or method == "kick") then
				Registry.notify("Anti Kick", "Blocked a kick from the game's scripts.")
				return nil
			end
			if state.teleport and this == TeleportService and type(method) == "string" and method:find("^Teleport") then
				local placeId = select(2, ...)
				if placeId ~= game.PlaceId then
					Registry.notify("Anti Kick", "Blocked a teleport to another place.")
					return nil
				end
			end
		end
		return old(...)
	end))
	state.installed = true
	return true
end

return Registry.define({
	name = "Anti Kick",
	category = "Character",
	group = "Protection",
	icon = "shield-lock",
	persist = true,
	description = "Ignore kicks and teleports from the game's own client scripts.",
	settings = {
		{ id = "kick", kind = "toggle", label = "Block client kicks", default = true },
		{ id = "teleport", kind = "toggle", label = "Block teleports to other places", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		if not install() then
			error("this executor can't hook calls (no hookmetamethod)")
		end
		state.kick = self:Get("kick")
		state.teleport = self:Get("teleport")
		maid:Give(function()
			state.kick = false
			state.teleport = false
		end)
	end,
	changed = function(self: any, id: any, value: any)
		if id == "kick" then
			state.kick = value == true
		elseif id == "teleport" then
			state.teleport = value == true
		end
	end,
})
