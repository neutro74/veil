--!strict
-- Elevator: Page Up and Page Down move you straight up or down a set distance (through floors and ceilings).
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Elevator",
	category = "Movement",
	group = "Getting around",
	icon = "person-standing-dual-arrows-vertical",
	description = "Keys that move you straight up or down, through floors and ceilings.",
	settings = {
		{ id = "up", kind = "key", label = "Up", default = "PageUp" },
		{ id = "down", kind = "key", label = "Down", default = "PageDown" },
		{ id = "distance", kind = "slider", label = "Distance", default = 10, min = 2, max = 100, step = 1, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or util.typing() then
				return
			end
			local name = input.KeyCode.Name
			local root = util.root()
			if not root then
				return
			end
			if name == self:Get("up") then
				root.CFrame += Vector3.new(0, self:Get("distance"), 0)
			elseif name == self:Get("down") then
				root.CFrame -= Vector3.new(0, self:Get("distance"), 0)
			end
		end))
	end,
})
