--!strict
-- Stops other players knocking you around: their bodies don't collide with yours on your screen, and a sudden
-- launch you didn't cause is undone.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Anti Fling",
	category = "Character",
	group = "Protection",
	icon = "shield-lock",
	persist = true,
	description = "Other players can't fling you or push you around.",
	settings = {
		{ id = "collide", kind = "toggle", label = "Pass through other players", default = true },
		{ id = "undo", kind = "toggle", label = "Undo sudden launches", default = true },
		{ id = "limit", kind = "slider", label = "Launch speed", default = 180, min = 80, max = 600, step = 20, suffix = " studs/s" },
	} :: { any },
	enable = function(self: any, maid: any)
		local touched: { [BasePart]: boolean } = {}
		maid:Give(RunService.Stepped:Connect(function()
			if not self:Get("collide") then
				return
			end
			for _, target in Players:GetPlayers() do
				if target ~= util.player and target.Character then
					for _, part in target.Character:GetDescendants() do
						if part:IsA("BasePart") then
							local p = part :: BasePart
							if p.CanCollide then
								touched[p] = true
								p.CanCollide = false
							end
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
		local calm: CFrame? = nil
		maid:Give(RunService.Heartbeat:Connect(function()
			if not self:Get("undo") then
				return
			end
			local root = util.root()
			if not root then
				return
			end
			local speed = root.AssemblyLinearVelocity.Magnitude
			local spin = root.AssemblyAngularVelocity.Magnitude
			if speed > self:Get("limit") or spin > 40 then
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				if calm then
					root.CFrame = calm
				end
			else
				calm = root.CFrame
			end
		end))
	end,
})
