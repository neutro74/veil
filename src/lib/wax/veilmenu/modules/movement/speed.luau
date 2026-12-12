--!strict
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Speed",
	category = "Movement",
	group = "Moving",
	icon = "speedometer",
	description = "Move faster. Boost and TP Walk work even where the game keeps resetting your walk speed.",
	settings = {
		{ id = "mode", kind = "choice", label = "Mode", default = "Boost", options = { "Boost", "WalkSpeed", "TP Walk" } },
		{ id = "speed", kind = "slider", label = "Speed", default = 40, min = 16, max = 200, step = 1, suffix = " studs/s" },
	} :: { any },
	info = function(self: any)
		return tostring(self:Get("speed"))
	end,
	enable = function(self: any, maid: any)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 5)
			if not humanoid then
				return
			end
			local original = humanoid.WalkSpeed
			local writing = false
			local function apply()
				if self:Get("mode") == "WalkSpeed" then
					writing = true
					humanoid.WalkSpeed = self:Get("speed")
					writing = false
				elseif humanoid.WalkSpeed ~= original and not writing then
					humanoid.WalkSpeed = original
				end
			end
			-- The game changing it (sprint, rounds) becomes the new "original" in Boost mode, and is undone
			-- in WalkSpeed mode.
			life:Give(humanoid:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
				if writing then
					return
				end
				if self:Get("mode") == "WalkSpeed" then
					task.defer(apply)
				else
					original = humanoid.WalkSpeed
				end
			end))
			life:Give(function()
				writing = true
				humanoid.WalkSpeed = original
			end)
			apply()
			self.apply = apply
			life:Give(RunService.Heartbeat:Connect(function(dt: number)
				local mode = self:Get("mode")
				if mode == "TP Walk" then
					-- Infinite Yield's tpwalk (MIT, (c) 2026 EdgeIY): move the whole character along your walk
					-- direction each frame, on top of the game's own movement.
					local move = humanoid.MoveDirection
					if move.Magnitude > 0 then
						character:TranslateBy(move * math.max(0, self:Get("speed") - humanoid.WalkSpeed) * dt)
					end
					return
				end
				if mode ~= "Boost" then
					return
				end
				local root = util.root()
				local move = humanoid.MoveDirection
				if root and move.Magnitude > 0.01 and humanoid:GetState() ~= Enum.HumanoidStateType.Seated then
					local extra = math.max(0, self:Get("speed") - humanoid.WalkSpeed)
					root.CFrame += move * extra * dt
				end
			end))
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
