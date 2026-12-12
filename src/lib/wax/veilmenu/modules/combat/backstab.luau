--!strict
-- Backstab: press the key to appear right behind the enemy nearest your crosshair, facing their back.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local targeting = require("./targeting")

return Registry.define({
	name = "Backstab",
	category = "Combat",
	group = "Melee",
	icon = "sword",
	description = "A key that puts you right behind the enemy you're looking at.",
	settings = {
		{ id = "go", kind = "key", label = "Key", default = "X" },
		{ id = "distance", kind = "slider", label = "Behind by", default = 2.5, min = 1, max = 10, step = 0.5, suffix = " studs" },
		{ id = "attack", kind = "toggle", label = "Swing your tool on arrival", default = true },
		{ id = "range", kind = "slider", label = "Range", default = 150, min = 10, max = 1000, step = 10, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("go") then
				return
			end
			local p = targeting.aimed(500, self:Get("range")) or targeting.nearest(self:Get("range"))
			local them = if p then util.root(p) else nil
			if not them then
				return
			end
			util.teleport(them.CFrame * CFrame.new(0, 0, self:Get("distance")))
			if self:Get("attack") then
				local character = util.character()
				local tool = character and character:FindFirstChildOfClass("Tool")
				if tool then
					task.defer(function()
						tool:Activate()
					end)
				end
			end
		end))
	end,
})
