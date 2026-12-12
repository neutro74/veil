--!nonstrict
-- Places: quick trips around the map: the spawn, the highest point, a random spot, or back where you were.
local Registry = require("../../core/registry")
local util = require("../../core/util")

local last: CFrame? = nil
local function go(to: Vector3?)
	local root = util.root()
	if not root or not to then
		return
	end
	last = root.CFrame
	util.teleport(to)
end

local function top(): Vector3?
	local best: Vector3? = nil
	for _, p in workspace:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and p.Size.X > 3 and p.Size.Z > 3 then
			local part = p :: BasePart
			local y = part.Position.Y + part.Size.Y / 2
			if y < 5000 and (not best or y > best.Y) then
				best = Vector3.new(part.Position.X, y + 4, part.Position.Z)
			end
		end
	end
	return best
end

return Registry.define({
	name = "Places",
	category = "World",
	group = "Map",
	icon = "location-pin-map",
	toggleable = false,
	description = "Trips around the map: spawn, the highest point, somewhere random, or back.",
	settings = {
		{
			id = "spawn",
			kind = "action",
			label = "Spawn",
			icon = "house",
			default = false,
			run = function()
				local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
				go(if spawn then (spawn :: SpawnLocation).Position + Vector3.new(0, 4, 0) else nil)
			end,
		},
		{
			id = "top",
			kind = "action",
			label = "Highest point",
			icon = "arrow-up-from-line",
			default = false,
			run = function()
				go(top())
			end,
		},
		{
			id = "random",
			kind = "action",
			label = "Somewhere random",
			icon = "two-arrows-switch-right",
			default = false,
			run = function()
				local parts = {}
				for _, p in workspace:GetDescendants() do
					if p:IsA("BasePart") and p.CanCollide and p.Size.X > 6 and p.Size.Z > 6 then
						table.insert(parts, p)
					end
				end
				local p = parts[math.random(1, math.max(#parts, 1))] :: BasePart?
				go(if p then p.Position + Vector3.new(0, p.Size.Y / 2 + 4, 0) else nil)
			end,
		},
		{
			id = "back",
			kind = "action",
			label = "Back",
			icon = "arrow-rotate-right",
			default = false,
			run = function()
				if last then
					util.teleport(last)
					last = nil
				end
			end,
		},
	} :: { any },
})
