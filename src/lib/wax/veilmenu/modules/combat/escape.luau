--!strict
-- Escape: when your health drops low, you're whisked away to safety (high in the sky, your spawn, or a waypoint)
-- and brought back when you've healed, if you like.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Escape",
	category = "Combat",
	group = "Defence",
	icon = "person-running",
	description = "At low health you're pulled out of the fight to safety, and back once you've healed.",
	settings = {
		{ id = "at", kind = "slider", label = "Escape below", default = 30, min = 5, max = 90, step = 5, suffix = "% health" },
		{ id = "where", kind = "choice", label = "To", default = "The sky", options = { "The sky", "Spawn", "Far away" } },
		{ id = "back", kind = "toggle", label = "Come back when healed", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local platform: Part? = nil
		local home: CFrame? = nil
		local function clear()
			if platform then
				platform:Destroy()
				platform = nil
			end
		end
		maid:Give(clear)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			home = nil
			clear()
			life:Give(humanoid.HealthChanged:Connect(function(health)
				local root = util.root()
				if not root or health <= 0 then
					return
				end
				local fraction = health / math.max(humanoid.MaxHealth, 1)
				if not home and fraction * 100 < self:Get("at") then
					home = root.CFrame
					local where = self:Get("where")
					if where == "Spawn" then
						local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
						if spawn then
							util.teleport((spawn :: SpawnLocation).Position + Vector3.new(0, 4, 0))
							return
						end
					end
					local offset = if where == "Far away" then Vector3.new(2000, 50, 2000) else Vector3.new(0, 800, 0)
					local at = root.Position + offset
					local p = Instance.new("Part")
					p.Anchored, p.Size, p.Transparency = true, Vector3.new(16, 1, 16), 0.5
					p.CFrame = CFrame.new(at)
					p.Parent = workspace
					platform = p
					util.teleport(at + Vector3.new(0, 4, 0))
					Registry.notify("Escape", `Pulled out at {math.floor(fraction * 100)}% health.`)
				elseif home and fraction > 0.95 and self:Get("back") then
					util.teleport(home)
					home = nil
					clear()
				end
			end))
		end)
	end,
})
