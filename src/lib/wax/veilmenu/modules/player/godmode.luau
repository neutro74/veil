--!nonstrict
-- God Mode: Infinite Yield's trick. Your Humanoid is swapped for a copy the game's scripts don't know about, which
-- makes you very hard to kill in most games (damage scripts lose track of you). Respawn to undo it.
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "God Mode",
	category = "Character",
	group = "Protection",
	icon = "shield-check",
	description = "Very hard to kill in most games: your Humanoid is swapped for one damage scripts lose track of.",
	settings = {
		{ id = "again", kind = "toggle", label = "Again after every respawn", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local function god(character: Model)
			local camera = util.camera()
			local view = camera.CFrame
			local human = character:FindFirstChildWhichIsA("Humanoid") or character:WaitForChild("Humanoid", 5)
			if not human then
				return
			end
			local copy = human:Clone()
			copy.Parent = character
			util.player.Character = nil
			copy:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
			copy:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
			copy:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
			copy.BreakJointsOnDeath = true
			human:Destroy()
			util.player.Character = character
			camera.CameraSubject = copy
			task.wait()
			camera.CFrame = view
			copy.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			local animate = character:FindFirstChild("Animate")
			if animate and animate:IsA("LocalScript") then
				animate.Disabled = true
				task.wait()
				animate.Disabled = false
			end
			copy.Health = copy.MaxHealth
		end
		local first = true
		util.onCharacter(maid, function(character)
			if first or self:Get("again") then
				first = false
				task.wait(0.5)
				god(character)
			end
		end)
		Registry.notify("God Mode", "On. Respawn to go back to normal.")
	end,
})
