--!strict
-- Follow a player, in Infinite Yield 6.5's ways (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): walk to them, orbit them,
-- sit on their head, stay behind them, or just turn to stare at them. Only your own character moves.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Follow",
	category = "Players",
	group = "Interact",
	icon = "person-walking",
	description = "Walk to, orbit, ride on, trail, be the carpet under, or stare at another player.",
	settings = {
		{ id = "target", kind = "players", label = "Player", default = "" },
		{ id = "mode", kind = "choice", label = "How", default = "Walk to", options = { "Walk to", "Orbit", "Behind", "Head sit", "Carpet", "Stare" } },
		{ id = "distance", kind = "slider", label = "Distance", default = 6, min = 2, max = 30, step = 1, suffix = " studs" },
		{ id = "speed", kind = "slider", label = "Orbit speed", default = 120, min = 20, max = 720, step = 20, suffix = " °/s" },
	} :: { any },
	info = function(self: any): string?
		local name = self:Get("target")
		return if name ~= "" then `{self:Get("mode")} {name}` else nil
	end,
	enable = function(self: any, maid: any)
		local angle = 0
		local seated = false
		maid:Give(function()
			local humanoid = util.humanoid()
			if seated and humanoid then
				humanoid.Sit = false
			end
		end)
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local who = Players:FindFirstChild(self:Get("target")) :: Player?
			local theirs = if who then util.root(who) else nil
			local root = util.root()
			local humanoid = util.humanoid()
			if not theirs or not root or not humanoid or humanoid.Health <= 0 then
				return
			end
			local mode = self:Get("mode")
			local distance = self:Get("distance")
			if mode ~= "Head sit" and mode ~= "Carpet" and seated then
				seated = false
				humanoid.Sit = false
				humanoid.PlatformStand = false
			end
			if mode == "Walk to" then
				if (theirs.Position - root.Position).Magnitude > distance then
					humanoid:MoveTo(theirs.Position)
				else
					humanoid:MoveTo(root.Position)
				end
			elseif mode == "Orbit" then
				angle = (angle + math.rad(self:Get("speed")) * dt) % (math.pi * 2)
				local at = (CFrame.new(theirs.Position) * CFrame.Angles(0, angle, 0) * CFrame.new(distance, 0, 0)).Position
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = CFrame.lookAt(at, Vector3.new(theirs.Position.X, at.Y, theirs.Position.Z))
			elseif mode == "Behind" then
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = theirs.CFrame * CFrame.new(0, 0, distance)
			elseif mode == "Carpet" then
				-- Lying flat under their feet, going wherever they go.
				if not seated then
					seated = true
					humanoid.PlatformStand = true
				end
				root.AssemblyLinearVelocity = Vector3.zero
				root.CFrame = theirs.CFrame * CFrame.new(0, -2.6, 0) * CFrame.Angles(math.rad(-90), 0, 0)
			elseif mode == "Head sit" then
				if not seated then
					seated = true
					humanoid.Sit = true
				end
				root.CFrame = theirs.CFrame * CFrame.new(0, 1.6, 0.4)
			else
				local flat = Vector3.new(theirs.Position.X, root.Position.Y, theirs.Position.Z)
				if (flat - root.Position).Magnitude > 0.1 then
					root.CFrame = CFrame.lookAt(root.Position, flat)
				end
			end
		end))
	end,
})
