--!strict
-- Anti-Aim: keeps your character turned away from where you really are, so their aim has to follow the spin.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Anti-Aim",
	category = "Combat",
	group = "Defence",
	icon = "arrow-rotate-right",
	description = "Spins or jitters your character so their aim has to chase you.",
	settings = {
		{ id = "mode", kind = "choice", label = "Style", default = "Spin", options = { "Spin", "Jitter", "Random" } },
		{ id = "speed", kind = "slider", label = "Speed", default = 720, min = 60, max = 2000, step = 20, suffix = " °/s" },
	} :: { any },
	info = function(self: any): string?
		return self:Get("mode")
	end,
	enable = function(self: any, maid: any)
		local angle = 0
		local randomAt = 0
		local randomAngle = 0
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 5)
			if not humanoid then
				return
			end
			local autoRotate = humanoid.AutoRotate
			humanoid.AutoRotate = false
			life:Give(function()
				if humanoid.Parent then
					humanoid.AutoRotate = autoRotate
				end
			end)
		end)

		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local root = util.root()
			if not root then
				return
			end
			local mode = self:Get("mode")
			local speed = self:Get("speed")
			if mode == "Spin" then
				angle = (angle + dt * math.rad(speed)) % (math.pi * 2)
			elseif mode == "Jitter" then
				angle = math.rad(90) * math.sin(os.clock() * math.rad(speed))
			else
				-- Random: a new heading a few times a second, kept between them so it reads as a snap, not noise.
				if os.clock() >= randomAt then
					randomAt = os.clock() + math.clamp(1 / (speed / 180), 0.02, 0.2)
					randomAngle = math.random() * math.pi * 2
				end
				angle = randomAngle
			end
			if not util.typing() then
				root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, angle, 0)
			end
		end))
	end,
})
