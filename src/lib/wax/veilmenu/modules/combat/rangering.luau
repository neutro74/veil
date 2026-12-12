--!strict
-- Range Ring: a ring on the ground around you showing how far your melee reaches (or any distance you set).
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")
local targeting = require("./targeting")

return Registry.define({
	name = "Range Ring",
	category = "Combat",
	group = "Info",
	icon = "circle-dashed",
	persist = true,
	description = "A ring around you showing your reach; it lights up when an enemy is inside it.",
	settings = {
		{ id = "radius", kind = "slider", label = "Radius", default = 10, min = 2, max = 60, step = 0.5, suffix = " studs" },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
	} :: { any },
	enable = function(self: any, maid: any)
		local ring = Instance.new("CylinderHandleAdornment")
		ring.Height = 0.05
		ring.Adornee = workspace.Terrain
		ring.Parent = hud.world
		maid:Give(ring)
		pcall(function()
			(ring :: any).InnerRadius = 0
		end)
		maid:Give(RunService.RenderStepped:Connect(function()
			local root, humanoid = util.root(), util.humanoid()
			ring.Visible = root ~= nil
			if not root or not humanoid then
				return
			end
			local r = self:Get("radius")
			ring.Radius = r
			pcall(function()
				(ring :: any).InnerRadius = r - 0.25
			end)
			local feet = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 - 0.1, 0)
			ring.CFrame = CFrame.new(feet) * CFrame.Angles(math.rad(90), 0, 0)
			local hot = targeting.nearest(r) ~= nil
			ring.Color3 = if hot then Color3.fromRGB(255, 107, 120) else controls.color(self:Get("color"))
			ring.Transparency = if hot then 0.1 else 0.45
		end))
	end,
})
