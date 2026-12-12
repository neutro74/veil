--!strict
-- MM2 Dropped Gun: see the sheriff's gun when it drops, and pick it up from anywhere (or the moment it drops).
local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("./marks")
local mm2 = require("./mm2")

return Registry.define({
	name = "Dropped Gun",
	category = "Games",
	game = mm2.GAME,
	games = { mm2.PLACE, 66654135 },
	icon = "location-pin",
	description = "Shows the gun when the sheriff drops it, and grabs it for you.",
	settings = {
		{ id = "auto", kind = "toggle", label = "Grab it as soon as it drops", default = false, hint = "Not while you're the murderer." },
		{
			id = "grab",
			kind = "action",
			label = "Grab it now",
			icon = "hand-grip",
			default = false,
			run = function()
				local gun = mm2.droppedGun()
				if gun then
					mm2.touch(gun)
				else
					Registry.notify("Dropped Gun", "The gun isn't on the ground.", "bad")
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local current: BasePart? = nil
		local mark: any = nil
		maid:Give(function()
			if mark then
				mark.destroy()
			end
		end)
		task.spawn(function()
			while self.enabled and self.maid == maid do
				local gun = mm2.droppedGun()
				if gun ~= current then
					if mark then
						mark.destroy()
						mark = nil
					end
					current = gun
					if gun then
						mark = marks.add(gun, "Gun", mm2.SHERIFF, true)
						Registry.notify("Dropped Gun", "The sheriff's gun is on the ground.")
						if self:Get("auto") and mm2.role(util.player) ~= "Murderer" then
							task.wait(0.2)
							mm2.touch(gun)
						end
					end
				end
				task.wait(0.25)
			end
		end)
	end,
})
