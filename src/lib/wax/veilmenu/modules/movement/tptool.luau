--!nonstrict
-- Teleport Tool: a tool in your backpack; equip it and click anywhere to go there (handy on touch screens).
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Teleport Tool",
	category = "Movement",
	group = "Getting around",
	icon = "cursor-stars",
	description = "A tool in your backpack: equip it and click anywhere to teleport there.",
	settings = {} :: { any },
	enable = function(_self: any, maid: any)
		util.onCharacter(maid, function(_character, life)
			local backpack = util.player:WaitForChild("Backpack", 5)
			if not backpack then
				return
			end
			local tool = Instance.new("Tool")
			tool.Name = "Teleport"
			tool.RequiresHandle = false
			tool.CanBeDropped = false
			tool.Parent = backpack
			life:Give(tool)
			life:Give(tool.Activated:Connect(function()
				local hit = util.mouseHit()
				if hit then
					util.teleport(hit.Position + Vector3.new(0, 3, 0))
				end
			end))
		end)
	end,
})
