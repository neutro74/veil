--!nonstrict
-- Tower of Hell: kill bricks can't touch you, and you can jump straight to the top (the finish).
local Registry = require("../../core/registry")
local util = require("../../core/util")

local PLACES = { 1962086868 }
local GAME = "Tower of Hell"

local function tower(): Instance?
	return workspace:FindFirstChild("tower") or workspace:FindFirstChild("Tower")
end

local god = Registry.define({
	name = "No Kill Bricks",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "shield-check",
	description = "The tower's kill bricks can't touch you.",
	settings = {} :: { any },
	info = function(self: any): string?
		return if self.count then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local changed: { [BasePart]: boolean } = {}
		self.count = 0
		local function consider(inst: any)
			if inst:IsA("BasePart") and inst.CanTouch then
				local name = inst.Name:lower()
				local killer = name:find("kill") or (inst:FindFirstChild("kill") ~= nil) or (inst:FindFirstChild("killPart") ~= nil)
				if killer or (inst.Material == Enum.Material.Neon and inst.Color.R > 0.6 and inst.Color.G < 0.3) then
					changed[inst] = true
					inst.CanTouch = false
					self.count += 1
				end
			end
		end
		for _, inst in workspace:GetDescendants() do
			consider(inst)
		end
		maid:Give(workspace.DescendantAdded:Connect(function(inst)
			task.defer(consider, inst)
		end))
		maid:Give(function()
			for p in changed do
				if p.Parent then
					p.CanTouch = true
				end
			end
			self.count = nil
		end)
	end,
})

local finish = Registry.define({
	name = "To the Top",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "flag",
	toggleable = false,
	description = "Jump straight to the finish at the top of the tower.",
	settings = {
		{
			id = "go",
			kind = "action",
			label = "Go to the top",
			icon = "arrow-up-from-line",
			default = false,
			run = function()
				local t = tower()
				local best: BasePart? = nil
				for _, p in (t or workspace):GetDescendants() do
					if p:IsA("BasePart") and p.CanCollide and (not best or p.Position.Y > best.Position.Y) then
						if p.Name:lower():find("finish") or t then
							best = p
						end
					end
				end
				if best then
					util.teleport(best.Position + Vector3.new(0, best.Size.Y / 2 + 4, 0))
				else
					Registry.notify(GAME, "Couldn't find the top.", "bad")
				end
			end,
		},
	} :: { any },
})

return { god, finish }
