--!nonstrict
-- MM2 Sheriff: with the gun, shoot the murderer from a clear spot beside them (the gun's own Shoot remote) and
-- come straight back; or do it the moment you have the gun. Also keeps you away from the murderer.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local mm2 = require("./mm2")

return Registry.define({
	name = "Sheriff",
	category = "Games",
	game = mm2.GAME,
	games = { mm2.PLACE, 66654135 },
	icon = "crosshairs",
	description = "Shoot the murderer from anywhere, automatically when you get the gun; and dodge them.",
	settings = {
		{ id = "auto", kind = "toggle", label = "Shoot them as soon as I have the gun", default = true },
		{ id = "dodge", kind = "toggle", label = "Dodge the murderer", default = true, hint = "When the murderer gets within the distance below (and you're not them), you're moved away." },
		{ id = "dodgeRange", kind = "slider", label = "Dodge within", default = 14, min = 6, max = 40, step = 1, suffix = " studs" },
		{
			id = "shoot",
			kind = "action",
			label = "Shoot the murderer",
			icon = "crosshairs",
			default = false,
			run = function()
				local murderer = mm2.find("Murderer")
				if not murderer then
					Registry.notify("Sheriff", "No murderer found yet.", "bad")
				elseif not mm2.tool("Gun") then
					Registry.notify("Sheriff", "You don't have the gun.", "bad")
				else
					task.spawn(mm2.shoot, murderer)
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local busy, last, dodged = false, 0, 0
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			if not root then
				return
			end
			local murderer = mm2.find("Murderer")
			local them = murderer and util.root(murderer)
			if self:Get("dodge") and them and not mm2.tool("Knife") and os.clock() - dodged > 0.6 then
				local away = root.Position - them.Position
				if away.Magnitude < self:Get("dodgeRange") then
					dodged = os.clock()
					local flat = Vector3.new(away.X, 0, away.Z)
					local dir = if flat.Magnitude > 0.1 then flat.Unit else Vector3.new(1, 0, 0)
					root.CFrame += dir * (self:Get("dodgeRange") + 10)
				end
			end
			if self:Get("auto") and murderer and not busy and os.clock() - last > 1.2 and mm2.tool("Gun") then
				busy, last = true, os.clock()
				task.spawn(function()
					mm2.shoot(murderer)
					busy = false
				end)
			end
		end))
	end,
})
