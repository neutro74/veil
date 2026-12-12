--!strict
-- Go To: a key that takes you to the player you're looking at (or the nearest one), and back again.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local targeting = require("../combat/targeting")

return Registry.define({
	name = "Go To",
	category = "Players",
	group = "Interact",
	icon = "person-teleport",
	description = "A key to teleport to the player you're looking at; press again to go back.",
	settings = {
		{ id = "go", kind = "key", label = "Key", default = "H" },
		{ id = "behind", kind = "toggle", label = "Land behind them", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local back: CFrame? = nil
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("go") then
				return
			end
			local root = util.root()
			if not root then
				return
			end
			if back then
				util.teleport(back)
				back = nil
				return
			end
			local p = targeting.aimed(500, 1e6, true) or targeting.nearest(1e6, true)
			local them = if p then util.root(p) else nil
			if them then
				back = root.CFrame
				util.teleport(them.CFrame * CFrame.new(0, 0, if self:Get("behind") then 3 else -3))
			end
		end))
	end,
})
