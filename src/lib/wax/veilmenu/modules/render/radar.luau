--!strict
-- A round mini-map: up is where the camera looks, dots are players, and a sweep line turns around it.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local CORNERS: { [string]: { any } } = {
	["Bottom left"] = { Vector2.new(0, 1), UDim2.new(0, 16, 1, -16) },
	["Top left"] = { Vector2.new(0, 0), UDim2.new(0, 16, 0, 64) },
	["Bottom right"] = { Vector2.new(1, 1), UDim2.new(1, -16, 1, -16) },
}

return Registry.define({
	name = "Radar",
	category = "Visuals",
	group = "Players",
	icon = "compass",
	persist = true,
	description = "A mini-map of the players around you.",
	settings = {
		{ id = "size", kind = "slider", label = "Size", default = 150, min = 100, max = 240, step = 10, suffix = " px" },
		{ id = "range", kind = "slider", label = "Range", default = 200, min = 50, max = 1000, step = 25, suffix = " studs" },
		{ id = "corner", kind = "choice", label = "Corner", default = "Bottom left", options = { "Bottom left", "Top left", "Bottom right" } },
		{ id = "names", kind = "toggle", label = "Names", default = false },
		{ id = "sweep", kind = "toggle", label = "Sweep", default = true },
		{ id = "team", kind = "toggle", label = "Use team colours", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local disc = maid:Give(kit.new("Frame", {
			Name = "Radar",
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.15,
			ClipsDescendants = true,
			Parent = hud.screen,
		}, { kit.round(), kit.stroke() }))
		local function place()
			local spot = CORNERS[self:Get("corner")] or CORNERS["Bottom left"]
			local size = self:Get("size")
			disc.AnchorPoint = spot[1]
			disc.Position = spot[2]
			disc.Size = UDim2.fromOffset(size, size)
		end
		place()
		self.place = place

		-- Rings and cross hairs.
		for _, scale in { 0.5, 0.25 } do
			kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(1 - scale, 1 - scale),
				BackgroundTransparency = 1,
				Parent = disc,
			}, { kit.round(), kit.stroke(0.94) })
		end
		for _, vertical in { true, false } do
			kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = if vertical then UDim2.new(0, 1, 1, 0) else UDim2.new(1, 0, 0, 1),
				BackgroundColor3 = Theme.line,
				BackgroundTransparency = 0.95,
				Parent = disc,
			})
		end
		-- The sweep: a fading wedge made of a gradient bar rotating around the centre.
		local sweep = kit.new("Frame", {
			Name = "Sweep",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 2),
			BackgroundTransparency = 1,
			Parent = disc,
		})
		local beam = kit.new("Frame", {
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.new(0.5, 0, 1, 0),
			BackgroundColor3 = Theme.text,
			Parent = sweep,
		})
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		gradient.Parent = beam
		-- You: a small arrow pointing up.
		local me = kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(12, 12),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = disc,
		})
		local arrow = kit.icon(me, "arrow-large-up", 12, Theme.text)
		arrow.ZIndex = 3

		local dots: { [Player]: Frame } = {}
		local function dot(target: Player): Frame
			local d = dots[target]
			if d then
				return d
			end
			local made: Frame = kit.new("Frame", {
				Name = target.Name,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(6, 6),
				ZIndex = 2,
				Parent = disc,
			}, { kit.round() })
			kit.new("TextLabel", {
				Name = "Name",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 0, -2),
				Size = UDim2.fromOffset(80, 12),
				Text = target.DisplayName,
				TextSize = 10,
				TextColor3 = Theme.muted,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 2,
				Parent = made,
			})
			dots[target] = made
			return made
		end
		maid:Give(Players.PlayerRemoving:Connect(function(target)
			local d = dots[target]
			if d then
				d:Destroy()
				dots[target] = nil
			end
		end))

		local angle = 0
		local elapsed = 0
		maid:Give(RunService.RenderStepped:Connect(function(dt: number)
			angle = (angle + dt * 120) % 360
			sweep.Visible = self:Get("sweep")
			sweep.Rotation = angle
			elapsed += dt
			if elapsed < 1 / 30 then
				return
			end
			elapsed = 0
			local camera = util.camera()
			local me3 = util.root()
			local centre = if me3 then me3.Position else camera.CFrame.Position
			local look = camera.CFrame.LookVector
			-- The camera's heading without its pitch: in its space, x is right and -z is forward (up on the disc).
			local heading = CFrame.lookAlong(Vector3.zero, Vector3.new(look.X, 0, look.Z) + Vector3.new(0, 0, 1e-4))
			local range = self:Get("range")
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				local root = util.root(target)
				if not root or not util.alive(target) then
					local d = dots[target]
					if d then
						d.Visible = false
					end
					continue
				end
				local offset = root.Position - centre
				local relative = heading:VectorToObjectSpace(offset)
				local planar = Vector2.new(relative.X, relative.Z) / range
				local d = dot(target)
				local length = planar.Magnitude
				-- Off the edge: pinned just inside the rim, so the whole dot shows (the disc clips its corners).
				local inner = 1 - 10 / self:Get("size")
				if length > inner then
					planar = planar.Unit * inner
				end
				d.Visible = true
				d.Position = UDim2.fromScale(0.5 + planar.X * 0.5, 0.5 + planar.Y * 0.5)
				-- Faded when off the edge or far above/below you.
				d.BackgroundTransparency = if length > 1 then 0.6 elseif math.abs(offset.Y) > 30 then 0.35 else 0
				d.BackgroundColor3 = (self:Get("team") and util.teamColor(target)) or controls.color("White")
				local label = d:FindFirstChild("Name") :: TextLabel?
				if label then
					label.Visible = self:Get("names") and length <= 1
				end
			end
		end))
	end,
	changed = function(self: any, id: any, _value: any)
		if (id == "size" or id == "corner") and self.place then
			self.place()
		end
	end,
})
