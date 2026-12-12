--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Noclip",
	category = "Movement",
	group = "Moving",
	icon = "square-dashed-person-standing",
	key = "N",
	description = "Walk through walls.",
	enable = function(_self: any, maid: any)
		local touched: { [BasePart]: boolean } = {}
		maid:Give(RunService.Stepped:Connect(function()
			local character = util.character()
			if not character then
				return
			end
			for _, object in character:GetDescendants() do
				if object:IsA("BasePart") then
					local part = object :: BasePart
					if part.CanCollide then
						touched[part] = true
						part.CanCollide = false
					end
				end
			end
		end))
		maid:Give(function()
			for part in touched do
				if part.Parent then
					part.CanCollide = true
				end
			end
		end)
	end,
})
