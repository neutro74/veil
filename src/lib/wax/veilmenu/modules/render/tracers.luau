--!strict
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

return Registry.define({
	name = "Tracers",
	category = "Render",
	icon = "arrow-up-from-line",
	persist = true,
	description = "Lines from you to every player on screen.",
	settings = {
		{ id = "origin", kind = "choice", label = "From", default = "Bottom", options = { "Bottom", "Centre", "Mouse" } },
		{ id = "thickness", kind = "slider", label = "Thickness", default = 1.5, min = 1, max = 4, step = 0.5, suffix = " px" },
		{ id = "range", kind = "slider", label = "Range", default = 1500, min = 100, max = 5000, step = 100, suffix = " studs" },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "team", kind = "toggle", label = "Use team colours", default = true },
		{ id = "teammates", kind = "toggle", label = "Show teammates", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Tracers"))
		local lines: { [Player]: Frame } = {}
		maid:Give(Players.PlayerRemoving:Connect(function(target)
			local line = lines[target]
			if line then
				line:Destroy()
				lines[target] = nil
			end
		end))

		maid:Give(RunService.RenderStepped:Connect(function()
			local camera = util.camera()
			local size = camera.ViewportSize
			local origin = if self:Get("origin") == "Centre" then size / 2
				elseif self:Get("origin") == "Mouse" then UserInputService:GetMouseLocation()
				else Vector2.new(size.X / 2, size.Y - 8)
			local range = self:Get("range")
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				local line = lines[target]
				local character = util.character(target)
				local root = if character then util.head(character) else nil
				local show = root ~= nil and util.alive(target) and (self:Get("teammates") or not util.teammate(target))
				local point, onScreen = Vector3.zero, false
				if show and root then
					point, onScreen = camera:WorldToViewportPoint(root.Position)
					show = onScreen and (root.Position - camera.CFrame.Position).Magnitude <= range
				end
				if not show then
					if line then
						line.Visible = false
					end
					continue
				end
				if not line then
					line = kit.new("Frame", {
						Name = target.Name,
						AnchorPoint = Vector2.new(0.5, 0.5),
						BorderSizePixel = 0,
						Parent = layer,
					})
					lines[target] = line
				end
				local to = Vector2.new(point.X, point.Y)
				local delta = to - origin
				local l = line :: Frame
				l.Visible = true
				l.Position = UDim2.fromOffset((origin.X + to.X) / 2, (origin.Y + to.Y) / 2)
				l.Size = UDim2.fromOffset(delta.Magnitude, self:Get("thickness"))
				l.Rotation = math.deg(math.atan2(delta.Y, delta.X))
				l.BackgroundColor3 = (self:Get("team") and util.teamColor(target)) or controls.color(self:Get("color"))
				l.BackgroundTransparency = 0.25
			end
		end))
	end,
})
