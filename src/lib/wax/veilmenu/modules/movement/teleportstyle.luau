--!strict
-- Teleport Style: how every teleport in the menu travels (Go To, waypoints, places, checkpoints, the command
-- bar...): instantly, or gliding there at a set speed, which gets past anti-cheats that only catch sudden jumps.
local Registry = require("../../core/registry")
local util = require("../../core/util")

local function apply(self: any)
	util.teleportStyle.mode = self:Get("mode")
	util.teleportStyle.speed = self:Get("speed")
end

return Registry.define({
	name = "Teleport Style",
	category = "Movement",
	group = "Getting around",
	icon = "person-teleport",
	toggleable = false,
	description = "How every teleport travels: instantly, or gliding there (gets past simple anti-cheats).",
	settings = {
		{ id = "mode", kind = "choice", label = "Teleports", default = "Instant", options = { "Instant", "Tween" } },
		{ id = "speed", kind = "slider", label = "Glide speed", default = 150, min = 20, max = 1000, step = 10, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, _maid: any)
		apply(self)
	end,
	changed = function(self: any)
		apply(self)
	end,
})
