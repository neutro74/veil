--!nonstrict
-- Void Trick: a moment in the void and straight back. Anyone stuck to you (sitting on your head, grabbing or
-- welded to you) is dragged under and dies; you don't.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Void Trick",
	category = "Character",
	group = "Protection",
	icon = "arrow-down-to-line",
	toggleable = false,
	description = "Dip into the void and back: anyone stuck to you falls out of the world, you don't.",
	settings = {
		{
			id = "go",
			kind = "action",
			label = "Do it",
			icon = "arrow-down-to-line",
			default = false,
			run = function()
				local root = util.root()
				if not root then
					return
				end
				local home = root.CFrame
				local height = workspace.FallenPartsDestroyHeight
				workspace.FallenPartsDestroyHeight = 0 / 0
				root.CFrame = CFrame.new(home.Position.X, height - 25, home.Position.Z)
				task.wait(1)
				root.CFrame = home
				root.AssemblyLinearVelocity = Vector3.zero
				workspace.FallenPartsDestroyHeight = height
			end,
		},
	} :: { any },
})
