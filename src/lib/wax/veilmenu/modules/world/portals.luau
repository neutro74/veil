--!strict
-- Portals: put down two portals; walk into one and you come out of the other.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Portals",
	category = "World",
	group = "Map",
	icon = "circle-dashed",
	description = "Place two portals; walk into one and come out of the other.",
	settings = {
		{
			id = "a",
			kind = "action",
			label = "Portal A here",
			icon = "location-pin",
			default = false,
			run = function(self: any)
				local root = util.root()
				if root then
					self.data.a = { root.Position.X, root.Position.Y, root.Position.Z }
					Registry.Changed:Fire(self, "data", "a")
				end
			end,
		},
		{
			id = "b",
			kind = "action",
			label = "Portal B here",
			icon = "location-pin",
			default = false,
			run = function(self: any)
				local root = util.root()
				if root then
					self.data.b = { root.Position.X, root.Position.Y, root.Position.Z }
					Registry.Changed:Fire(self, "data", "b")
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local rings: { [string]: CylinderHandleAdornment } = {}
		for _, k in { "a", "b" } do
			local r = Instance.new("CylinderHandleAdornment")
			r.Adornee, r.Height, r.Radius = workspace.Terrain, 0.1, 2.5
			r.Color3 = if k == "a" then Color3.fromRGB(110, 160, 255) else Color3.fromRGB(255, 160, 90)
			r.Transparency = 0.3
			r.Parent = hud.world
			rings[k] = r
			maid:Give(r)
		end
		local cooldown = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			local spots: { [string]: Vector3? } = {}
			for k, r in rings do
				local d = self.data[k]
				local at = if type(d) == "table" then Vector3.new(d[1], d[2], d[3]) else nil
				spots[k] = at
				r.Visible = at ~= nil
				if at then
					r.CFrame = CFrame.new(at - Vector3.new(0, 2.8, 0)) * CFrame.Angles(math.rad(90), os.clock() % (math.pi * 2), 0)
				end
			end
			if not root or os.clock() < cooldown or not spots.a or not spots.b then
				return
			end
			for k: string, other: string in { a = "b", b = "a" } :: { [string]: string } do
				local here, there = spots[k] :: Vector3, spots[other] :: Vector3
				if (root.Position - here).Magnitude < 3 then
					cooldown = os.clock() + 1.5
					util.teleport(there + Vector3.new(0, 0.5, 0))
					return
				end
			end
		end))
	end,
})
