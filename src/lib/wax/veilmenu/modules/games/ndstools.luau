--!strict
-- NDS Map: trips to the map, the lobby and the tower; walk on top of the flood water; and keep your balloon or
-- gear floaty.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local function centreOf(name: string): Vector3?
	local thing = workspace:FindFirstChild(name)
	if thing and thing:IsA("Model") then
		local cf, size = (thing :: Model):GetBoundingBox()
		return cf.Position + Vector3.new(0, size.Y / 2 + 6, 0)
	elseif thing and thing:IsA("BasePart") then
		return (thing :: BasePart).Position + Vector3.new(0, (thing :: BasePart).Size.Y / 2 + 4, 0)
	end
	return nil
end

return Registry.define({
	name = "Map & Island",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	icon = "location-pin-map",
	description = "Go to the map, lobby, rocket or tower; walk on floods; and stop earthquakes shaking you.",
	settings = {
		{ id = "floodWalk", kind = "toggle", label = "Walk on flood water", default = true },
		{ id = "quake", kind = "toggle", label = "Anti earthquake", default = true, hint = "The island stops shaking under you." },
		{ id = "island", kind = "toggle", label = "Whole island is solid", default = false, hint = "The rocks around the island's edge become ground you can stand on." },
		{
			id = "map",
			kind = "action",
			label = "The map",
			icon = "location-pin",
			default = false,
			run = function()
				util.teleport(CFrame.new(-125, 50, 0))
			end,
		},
		{
			id = "lobby",
			kind = "action",
			label = "The lobby",
			icon = "house",
			default = false,
			run = function()
				util.teleport(CFrame.new(-250, 200, 300))
			end,
		},
		{
			id = "rocket",
			kind = "action",
			label = "The rocket",
			icon = "arrow-up-from-line",
			default = false,
			run = function()
				util.teleport(CFrame.new(-5, 115, 25))
			end,
		},
		{
			id = "tower",
			kind = "action",
			label = "Top of the tower",
			icon = "arrow-up-from-line",
			default = false,
			run = function()
				local at = centreOf("Tower")
				if at then
					util.teleport(at)
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		-- The flood is a big part ("WaterLevel") the game raises; a solid copy of its top, only on your screen,
		-- lets you stand on it.
		local floor = Instance.new("Part")
		floor.Name = "VeilFloodFloor"
		floor.Anchored, floor.Transparency, floor.CanCollide = true, 1, false
		floor.Size = Vector3.new(12, 1, 12)
		floor.Parent = workspace
		maid:Give(floor)
		-- The island: no shaking (Null-Fire's anti earthquake) and, if asked, solid rocks at its edge.
		local island = workspace:FindFirstChild("Island")
		local rocks: { [BasePart]: boolean } = {}
		maid:Give(function()
			for part, was in rocks do
				if part.Parent then
					part.CanCollide = was
				end
			end
		end)
		maid:Give(RunService.Heartbeat:Connect(function()
			if island then
				for _, part in island:GetChildren() do
					if part:IsA("BasePart") then
						local p = part :: BasePart
						if self:Get("quake") then
							p.AssemblyLinearVelocity = Vector3.zero
							p.AssemblyAngularVelocity = Vector3.zero
						end
						if p.Name == "LowerRocks" then
							if rocks[p] == nil then
								rocks[p] = p.CanCollide
							end
							p.CanCollide = self:Get("island") or rocks[p]
						end
					end
				end
			end
		end))
		maid:Give(RunService.Heartbeat:Connect(function()
			local water = workspace:FindFirstChild("WaterLevel")
			local root = util.root()
			if not self:Get("floodWalk") or not water or not water:IsA("BasePart") or not root then
				floor.CanCollide = false
				return
			end
			local w = water :: BasePart
			local surface = w.Position.Y + w.Size.Y / 2
			local feet = root.Position.Y - 3
			floor.CanCollide = feet > surface - 2 and w.Transparency < 1
			floor.CFrame = CFrame.new(root.Position.X, surface - 0.5, root.Position.Z)
		end))
	end,
})
