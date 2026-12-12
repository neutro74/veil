--!strict
-- Kill Aura: keeps using your held tool on the nearest player in range.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Kill Aura",
	category = "Combat",
	group = "Melee",
	icon = "circle-dashed-person",
	description = "Uses your held tool on the nearest player in range.",
	settings = {
		{ id = "range", kind = "slider", label = "Range", default = 12, min = 3, max = 50, step = 1, suffix = " studs" },
		{ id = "rate", kind = "slider", label = "Attacks", default = 8, min = 1, max = 20, step = 1, suffix = " per second" },
		{ id = "face", kind = "toggle", label = "Face the target", default = true },
		{ id = "visible", kind = "toggle", label = "Only when in sight", default = false },
		{ id = "teammates", kind = "toggle", label = "Target teammates", default = false },
	} :: { any },
	info = function(self: any): string?
		return `{self:Get("rate")}/s`
	end,
	enable = function(self: any, maid: any)
		local elapsed = 0

		local function nearest(): (Player?, BasePart?)
			local root = util.root()
			if not root then
				return nil, nil
			end
			local mine = util.character()
			local best: Player? = nil
			local bestRoot: BasePart? = nil
			local bestDistance = self:Get("range")
			for _, target in Players:GetPlayers() do
				if target == util.player or not util.alive(target) then
					continue
				end
				if not self:Get("teammates") and util.teammate(target) then
					continue
				end
				local character = util.character(target)
				local theirRoot = util.root(target)
				if not character or not theirRoot then
					continue
				end
				local distance = (theirRoot.Position - root.Position).Magnitude
				if distance > bestDistance then
					continue
				end
				if self:Get("visible") then
					local ignore: { Instance } = { character }
					if mine then
						table.insert(ignore, mine)
					end
					if hud.world then
						table.insert(ignore, hud.world)
					end
					if not util.canSee(theirRoot, ignore) then
						continue
					end
				end
				bestDistance = distance
				best = target
				bestRoot = theirRoot
			end
			return best, bestRoot
		end

		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 1 / self:Get("rate") or util.typing() then
				return
			end
			local character = util.character()
			local tool = if character then character:FindFirstChildOfClass("Tool") else nil
			if not character or not tool then
				return
			end
			local target, theirRoot = nearest()
			if not target or not theirRoot then
				return
			end
			elapsed = 0
			if self:Get("face") then
				local root = util.root()
				if root then
					local flat = Vector3.new(theirRoot.Position.X, root.Position.Y, theirRoot.Position.Z)
					if (flat - root.Position).Magnitude > 0.1 then
						root.CFrame = CFrame.lookAt(root.Position, flat)
					end
				end
			end
			pcall(function()
				(tool :: Tool):Activate()
			end)
		end))
	end,
})
