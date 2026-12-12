--!strict
-- Tracers: a line from a point on your screen to every player. Lines can fade out toward the player, carry a
-- dark outline so they read on bright maps, follow players off screen to the edge, and be coloured by team,
-- health, or the rainbow (each player at their own spot on the wheel).
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local LOW = Color3.fromRGB(255, 107, 120)
local HIGH = Color3.fromRGB(110, 224, 150)

return Registry.define({
	name = "Tracers",
	category = "Visuals",
	group = "Players",
	icon = "arrow-up-from-line",
	persist = true,
	description = "Lines from you to every player, solid or fading, on screen or off.",
	settings = {
		{ id = "origin", kind = "choice", label = "From", default = "Bottom", options = { "Bottom", "Centre", "Top", "Mouse", "You" } },
		{ id = "to", kind = "choice", label = "To", default = "Body", options = { "Head", "Body", "Feet" } },
		{ id = "style", kind = "choice", label = "Line", default = "Fade", options = { "Solid", "Fade" } },
		{ id = "outline", kind = "toggle", label = "Dark outline", default = true },
		{ id = "offscreen", kind = "toggle", label = "Players off screen too", default = false, hint = "Lines to players behind you end at the edge of the screen." },
		{ id = "thickness", kind = "slider", label = "Thickness", default = 1.5, min = 1, max = 4, step = 0.5, suffix = " px" },
		{ id = "range", kind = "slider", label = "Range", default = 1500, min = 100, max = 5000, step = 100, suffix = " studs" },
		{ id = "colourHeader", kind = "header", label = "Colour", default = false },
		{ id = "color", kind = "color", label = "Colour", default = "White" },
		{ id = "team", kind = "toggle", label = "Use team colours", default = true },
		{ id = "health", kind = "toggle", label = "Colour by health", default = false },
		{ id = "fadeFar", kind = "toggle", label = "Fade with distance", default = true },
		{ id = "teammates", kind = "toggle", label = "Show teammates", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Tracers"))
		type Line = { line: Frame, shadow: Frame, gradient: UIGradient }
		local lines: { [Player]: Line } = {}
		local function drop(target: Player)
			local l = lines[target]
			if l then
				l.line:Destroy()
				l.shadow:Destroy()
				lines[target] = nil
			end
		end
		maid:Give(Players.PlayerRemoving:Connect(drop))

		local function lineFor(target: Player): Line
			local l = lines[target]
			if l then
				return l
			end
			local shadow = kit.new("Frame", {
				Name = target.Name .. "Outline",
				AnchorPoint = Vector2.new(0.5, 0.5),
				BorderSizePixel = 0,
				BackgroundColor3 = Color3.new(0, 0, 0),
				Parent = layer,
			})
			local line = kit.new("Frame", {
				Name = target.Name,
				AnchorPoint = Vector2.new(0.5, 0.5),
				BorderSizePixel = 0,
				ZIndex = 2,
				Parent = layer,
			})
			local gradient = Instance.new("UIGradient")
			gradient.Parent = line
			local shadowGradient = Instance.new("UIGradient")
			shadowGradient.Parent = shadow
			local fresh: Line = { line = line, shadow = shadow, gradient = gradient }
			lines[target] = fresh
			return fresh
		end

		local SOLID = NumberSequence.new(0)
		-- From you (0) to them (1): strong at your end, fading toward theirs.
		local FADE = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.85) })

		maid:Give(RunService.RenderStepped:Connect(function()
			local camera = util.camera()
			local size = camera.ViewportSize
			local centre = size / 2
			local originMode = self:Get("origin")
			local origin: Vector2
			if originMode == "Centre" then
				origin = centre
			elseif originMode == "Top" then
				origin = Vector2.new(size.X / 2, 8)
			elseif originMode == "Mouse" then
				origin = UserInputService:GetMouseLocation()
			elseif originMode == "You" then
				local root = util.root()
				local point = if root then camera:WorldToViewportPoint(root.Position) else Vector3.new(size.X / 2, size.Y - 8, 1)
				origin = Vector2.new(point.X, point.Y)
			else
				origin = Vector2.new(size.X / 2, size.Y - 8)
			end
			local range = self:Get("range")
			local thickness = self:Get("thickness")
			local toMode = self:Get("to")
			local offscreen = self:Get("offscreen")
			local sequence = if self:Get("style") == "Fade" then FADE else SOLID
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				local character = util.character(target)
				local humanoid = util.humanoid(target)
				local root = util.root(target)
				local show = character ~= nil and root ~= nil and humanoid ~= nil and humanoid.Health > 0
					and (self:Get("teammates") or not util.teammate(target))
				if not show or not character or not root or not humanoid then
					local l = lines[target]
					if l then
						l.line.Visible = false
						l.shadow.Visible = false
					end
					continue
				end
				local position = root.Position
				if toMode == "Head" then
					local head = util.head(character)
					position = if head then head.Position else position
				elseif toMode == "Feet" then
					position -= Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
				end
				local distance = (position - camera.CFrame.Position).Magnitude
				local point, onScreen = camera:WorldToViewportPoint(position)
				local visible = distance <= range and (onScreen or offscreen)
				if not visible then
					local l = lines[target]
					if l then
						l.line.Visible = false
						l.shadow.Visible = false
					end
					continue
				end
				local to = Vector2.new(point.X, point.Y)
				if not onScreen then
					-- Behind or beside you: point the same way from the middle and stop at the edge.
					local direction = to - centre
					if point.Z < 0 then
						direction = -direction
					end
					if direction.Magnitude < 1 then
						direction = Vector2.new(0, 1)
					end
					local unit = direction.Unit
					local sx = if unit.X ~= 0 then (size.X / 2 - 6) / math.abs(unit.X) else math.huge
					local sy = if unit.Y ~= 0 then (size.Y / 2 - 6) / math.abs(unit.Y) else math.huge
					to = centre + unit * math.min(sx, sy)
				end
				local l = lineFor(target)
				local delta = to - origin
				local length = delta.Magnitude
				local angle = math.deg(math.atan2(delta.Y, delta.X))
				local middle = UDim2.fromOffset((origin.X + to.X) / 2, (origin.Y + to.Y) / 2)

				local color: Color3
				if self:Get("health") then
					color = LOW:Lerp(HIGH, math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1))
				else
					color = (self:Get("team") and util.teamColor(target)) or controls.color(self:Get("color"), (target.UserId % 97) / 97)
				end
				local alpha = if self:Get("fadeFar") then math.clamp(distance / range, 0, 0.6) else 0
				if not onScreen then
					alpha = math.max(alpha, 0.35)
				end

				l.line.Visible = true
				l.line.Position = middle
				l.line.Size = UDim2.fromOffset(length, thickness)
				l.line.Rotation = angle
				l.line.BackgroundColor3 = color
				l.line.BackgroundTransparency = alpha
				l.gradient.Transparency = sequence

				local outline = self:Get("outline")
				l.shadow.Visible = outline
				if outline then
					l.shadow.Position = middle
					l.shadow.Size = UDim2.fromOffset(length, thickness + 2)
					l.shadow.Rotation = angle
					l.shadow.BackgroundTransparency = 0.55 + alpha * 0.4
					local g = l.shadow:FindFirstChildOfClass("UIGradient")
					if g then
						g.Transparency = sequence
					end
				end
			end
		end))
		maid:Give(function()
			for target in lines do
				drop(target)
			end
		end)
	end,
})
