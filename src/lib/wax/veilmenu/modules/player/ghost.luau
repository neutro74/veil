--!nonstrict
-- Pass Through Players: walk straight through other people instead of bumping into them (and they can't block
-- doorways on you).
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Pass Through Players",
	category = "Character",
	group = "Protection",
	icon = "person-circle-slash",
	description = "Walk through other people; nobody can body-block you.",
	settings = {} :: { any },
	enable = function(_self: any, maid: any)
		local touched: { [BasePart]: boolean } = {}
		maid:Give(RunService.Stepped:Connect(function()
			for _, p in Players:GetPlayers() do
				if p ~= util.player and p.Character then
					for _, part in p.Character:GetDescendants() do
						if part:IsA("BasePart") and part.CanCollide then
							touched[part :: BasePart] = true
							(part :: BasePart).CanCollide = false
						end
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
