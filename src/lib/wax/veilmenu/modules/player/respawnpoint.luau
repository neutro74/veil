--!nonstrict
-- Respawn Point: choose where you come back after dying: wherever you set it, instead of the game's spawn.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Respawn Point",
	category = "Character",
	group = "Life",
	icon = "flag",
	description = "Set your own respawn spot; after dying you're put back there.",
	settings = {
		{
			id = "set",
			kind = "action",
			label = "Set it here",
			icon = "location-pin",
			default = false,
			run = function(self: any)
				local root = util.root()
				if root then
					local p = root.Position
					self.data.spot = { p.X, p.Y, p.Z }
					Registry.Changed:Fire(self, "data", "spot")
					Registry.notify("Respawn Point", "You'll come back here.", "good")
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local first = true
		util.onCharacter(maid, function(character)
			if first then
				first = false
				return
			end
			local s = self.data.spot
			if type(s) ~= "table" then
				return
			end
			local root = util.waitRoot(character)
			if root then
				task.wait(0.3)
				util.teleport(Vector3.new(s[1], s[2] + 1, s[3]))
			end
		end)
	end,
})
