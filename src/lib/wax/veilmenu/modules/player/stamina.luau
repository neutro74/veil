--!nonstrict
-- Infinite Stamina: games that keep stamina, energy or sprint in a value on your character or player (most do)
-- never run out. Each one found is held at its highest.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local WORDS = { "stamina", "energy", "sprint", "endurance", "breath", "oxygen", "mana", "fuel" }

return Registry.define({
	name = "Infinite Stamina",
	category = "Character",
	group = "Body",
	icon = "lightning-bolt",
	description = "Stamina, energy, sprint and oxygen never run out, in games that keep them on your side.",
	settings = {} :: { any },
	info = function(self: any): string?
		return if self.found and self.found > 0 then tostring(self.found) else nil
	end,
	enable = function(self: any, maid: any)
		local maxes: { [Instance]: number } = {}
		local function scan(root: Instance?)
			if not root then
				return
			end
			for _, v in root:GetDescendants() do
				if (v:IsA("NumberValue") or v:IsA("IntValue")) and not maxes[v] then
					local name = v.Name:lower()
					for _, w in WORDS do
						if name:find(w, 1, true) and not name:find("max", 1, true) then
							local maxValue = v.Parent and (v.Parent:FindFirstChild("Max" .. v.Name) or v.Parent:FindFirstChild(v.Name .. "Max"))
							maxes[v] = if maxValue and maxValue:IsA("ValueBase") then (maxValue :: any).Value else math.max(v.Value, 100)
							break
						end
					end
				end
			end
		end
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed > 2 then
				elapsed = 0
				scan(util.character())
				scan(util.player)
			end
			local n = 0
			for v, top in maxes do
				if v.Parent then
					n += 1
					if v.Value < top then
						v.Value = top
					end
				else
					maxes[v] = nil
				end
			end
			-- Attributes too.
			local character = util.character()
			for _, holder in { character, util.player } do
				if holder then
					for name, value in holder:GetAttributes() do
						if type(value) == "number" then
							local lower = name:lower()
							for _, w in WORDS do
								if lower:find(w, 1, true) and not lower:find("max", 1, true) then
									local top = holder:GetAttribute("Max" .. name) or holder:GetAttribute(name .. "Max") or 100
									if value < top then
										holder:SetAttribute(name, top)
									end
									n += 1
								end
							end
						end
					end
				end
			end
			self.found = n
		end))
		scan(util.character())
		scan(util.player)
	end,
})
