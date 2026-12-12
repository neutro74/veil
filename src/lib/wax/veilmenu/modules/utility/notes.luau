--!nonstrict
-- Notes: notes for this game (codes, routes, who to watch out for), kept between sessions.
local Registry = require("../../core/registry")

return Registry.define({
	name = "Notes",
	category = "Utility",
	group = "Client",
	icon = "clipboard-pencil",
	toggleable = false,
	description = "Notes for this game (codes, routes, names), kept for next time.",
	settings = {
		{ id = "note", kind = "text", label = "Notes for this game", default = "", placeholder = "Type anything" },
	} :: { any },
	enable = function(self: any, maid: any)
		-- Notes are kept per game: swap in this game's when the menu starts, save it back when it changes.
		local key = tostring(game.PlaceId)
		self.data.notes = self.data.notes or {}
		self:Set("note", self.data.notes[key] or "", true)
		maid:Give(Registry.Changed:Connect(function(m, what, id)
			if m == self and what == "setting" and id == "note" then
				self.data.notes[key] = self:Get("note")
			end
		end))
	end,
})
