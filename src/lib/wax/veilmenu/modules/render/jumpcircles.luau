--!strict
-- Jump Circles: a ring spreads out on the ground where you land. Only you see it.
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Jump Circles",
	category = "Visuals",
	group = "You",
	icon = "circle-dashed",
	persist = true,
	description = "A ring spreads across the ground wherever you land.",
	settings = {
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "size", kind = "slider", label = "Size", default = 5, min = 2, max = 15, step = 0.5, suffix = " studs" },
		{ id = "time", kind = "slider", label = "Lasts", default = 0.8, min = 0.3, max = 2, step = 0.1, suffix = " s" },
		{ id = "onJump", kind = "toggle", label = "When you jump, too", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local function ring(at: Vector3)
			local c = Instance.new("CylinderHandleAdornment")
			c.Adornee = workspace.Terrain
			c.CFrame = CFrame.new(at + Vector3.new(0, 0.08, 0)) * CFrame.Angles(math.rad(90), 0, 0)
			c.Height = 0.05
			c.Radius = 0.6
			pcall(function()
				(c :: any).InnerRadius = 0.4
			end)
			c.Color3 = controls.color(self:Get("color"), math.random())
			c.Transparency = 0.1
			c.Parent = hud.world
			local info = TweenInfo.new(self:Get("time"), Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			local size = self:Get("size")
			local goal: { [string]: any } = { Radius = size, Transparency = 1 }
			pcall(function()
				local _ = (c :: any).InnerRadius
				goal.InnerRadius = size - 0.35
			end)
			TweenService:Create(c, info, goal):Play()
			task.delay(self:Get("time") + 0.05, function()
				c:Destroy()
			end)
		end
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			life:Give(humanoid.StateChanged:Connect(function(_, new)
				local landed = new == Enum.HumanoidStateType.Landed
				local jumped = new == Enum.HumanoidStateType.Jumping and self:Get("onJump")
				if landed or jumped then
					local root = util.root()
					if root then
						ring(root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
					end
				end
			end))
		end)
	end,
})
