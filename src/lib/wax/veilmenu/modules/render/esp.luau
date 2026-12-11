--!strict
-- ESP on the HUD: boxes, skeletons, names, health, distance, held items and arrows to players off screen.
-- Every limb is checked for line of sight, so what you can see and what's behind a wall get different colours.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local LOW = Color3.fromRGB(255, 107, 120)
local HIGH = Color3.fromRGB(110, 224, 150)
local OUTLINE = Color3.new(0, 0, 0)

-- Bones as pairs of part names (R15, then R6).
local R15: { { string } } = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
}
local R6: { { string } } = {
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

-- A bone: a line drawn in the 3D world on top of everything (smooth, unlike rotated 2D frames).
local function bone(): LineHandleAdornment
	local l = Instance.new("LineHandleAdornment")
	l.Name = "Bone"
	l.Adornee = workspace.Terrain
	l.AlwaysOnTop = true
	l.ZIndex = 5
	l.Parent = hud.world
	return l
end

return Registry.define({
	name = "ESP",
	category = "Render",
	icon = "frame-corners",
	key = "G",
	persist = true,
	description = "Boxes, skeletons, names and health, coloured by what you can actually see.",
	settings = {
		{ id = "box", kind = "choice", label = "Box", default = "Corners", options = { "Corners", "Full", "Off" } },
		{ id = "fill", kind = "toggle", label = "Box fill", default = true },
		{ id = "skeleton", kind = "toggle", label = "Skeleton", default = false },
		{ id = "names", kind = "toggle", label = "Names", default = true },
		{ id = "health", kind = "choice", label = "Health", default = "Bar", options = { "Bar", "Bar + number", "Off" } },
		{ id = "distance", kind = "toggle", label = "Distance", default = true },
		{ id = "tool", kind = "toggle", label = "What they're holding", default = true },
		{ id = "arrows", kind = "toggle", label = "Arrows to players off screen", default = true },
		{ id = "sight", kind = "toggle", label = "Colour by line of sight", default = true, hint = "Each limb is checked: limbs you can see use the first colour, limbs behind walls the second." },
		{ id = "visible", kind = "color", label = "Visible", default = "White" },
		{ id = "hidden", kind = "color", label = "Behind walls", default = "Grey" },
		{ id = "team", kind = "toggle", label = "Use team colours", default = false },
		{ id = "teammates", kind = "toggle", label = "Show teammates", default = true },
		{ id = "thickness", kind = "slider", label = "Line thickness", default = 1.5, min = 1, max = 3, step = 0.5, suffix = " px" },
		{ id = "range", kind = "slider", label = "Range", default = 1500, min = 100, max = 5000, step = 100, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("ESP"))
		local entries: { [Player]: any } = {}

		local function entryFor(target: Player): any
			local e = entries[target]
			if e then
				return e
			end
			local holder = kit.new("Frame", { Name = target.Name, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = layer })
			e = { holder = holder, sight = {}, sightAt = 0, bones = {} }
			-- Box: a fill, a full outline, and eight corner bars.
			e.fill = kit.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.82, Parent = holder })
			local gradient = Instance.new("UIGradient")
			gradient.Rotation = 90
			gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
			gradient.Parent = e.fill
			e.box = kit.new("Frame", { Name = "Box", BackgroundTransparency = 1, Parent = holder })
			e.boxStroke = kit.stroke(0, Color3.new(1, 1, 1), 1)
			e.boxStroke.Parent = e.box
			e.boxShadow = kit.new("Frame", { Name = "BoxOutline", BackgroundTransparency = 1, Parent = holder }, { kit.stroke(0.6, OUTLINE, 3) })
			e.corners = {}
			for i = 1, 8 do
				e.corners[i] = kit.new("Frame", { Name = "Corner", BorderSizePixel = 0, Parent = holder }, { kit.stroke(0.65, OUTLINE, 1) })
			end
			-- Health: a track and a fill to the left of the box, and the number.
			e.healthBack = kit.new("Frame", { Name = "Health", BackgroundColor3 = OUTLINE, BackgroundTransparency = 0.35, Parent = holder })
			e.healthFill = kit.new("Frame", { Name = "HealthFill", AnchorPoint = Vector2.new(0, 1), BackgroundColor3 = HIGH, Parent = e.healthBack })
			e.healthText = kit.new("TextLabel", {
				AnchorPoint = Vector2.new(1, 0.5),
				Size = UDim2.fromOffset(40, 12),
				TextSize = 10,
				FontFace = Theme.fonts.mono,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextStrokeTransparency = 0.4,
				Parent = holder,
			})
			e.name = kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 1),
				Size = UDim2.fromOffset(200, 14),
				Text = target.DisplayName,
				TextSize = 12,
				FontFace = Theme.fonts.semibold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextStrokeTransparency = 0.45,
				Parent = holder,
			})
			e.info = kit.new("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0),
				Size = UDim2.fromOffset(200, 13),
				TextSize = 10.5,
				FontFace = Theme.fonts.mono,
				TextColor3 = Color3.fromRGB(220, 220, 230),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextStrokeTransparency = 0.45,
				Parent = holder,
			})
			-- Off-screen arrow: an arrow icon at the screen edge, turned toward them.
			e.arrow = kit.icon(holder, "arrow-large-right", 16, Theme.text)
			e.arrow.Name = "Arrow"
			e.arrow.AnchorPoint = Vector2.new(0.5, 0.5)
			e.arrow.TextStrokeTransparency = 0.5
			entries[target] = e
			return e
		end

		local function drop(target: Player)
			local e = entries[target]
			if e then
				e.holder:Destroy()
				for _, b in e.bones do
					b:Destroy()
				end
				entries[target] = nil
			end
		end
		local function hideBones(e: any)
			for _, b in e.bones do
				b.Visible = false
			end
		end
		maid:Give(Players.PlayerRemoving:Connect(drop))

		-- Which limbs can the camera see? Ten times a second per player is plenty.
		local function refreshSight(e: any, character: Model, now: number)
			if now - e.sightAt < 0.1 then
				return
			end
			e.sightAt = now
			local ignore: { Instance } = { character }
			local mine = util.character()
			if mine then
				table.insert(ignore, mine)
			end
			if hud.world then
				table.insert(ignore, hud.world)
			end
			for _, part in character:GetChildren() do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
					e.sight[part.Name] = util.canSee(part :: BasePart, ignore)
				end
			end
		end

		maid:Give(RunService.RenderStepped:Connect(function()
			local camera = util.camera()
			local view = camera.ViewportSize
			local centre = view / 2
			local now = os.clock()
			local thickness = self:Get("thickness")
			local style = self:Get("box")
			local visibleColor = controls.color(self:Get("visible"))
			local hiddenColor = controls.color(self:Get("hidden"))
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				local character = util.character(target)
				local humanoid = util.humanoid(target)
				local root = util.root(target)
				local head = if character then util.head(character) else nil
				local show = character ~= nil and humanoid ~= nil and root ~= nil and head ~= nil and humanoid.Health > 0
					and (self:Get("teammates") or not util.teammate(target))
				if not show or not character or not humanoid or not root or not head then
					local e = entries[target]
					if e then
						e.holder.Visible = false
						hideBones(e)
					end
					continue
				end
				local distance = (root.Position - camera.CFrame.Position).Magnitude
				if distance > self:Get("range") then
					local e = entries[target]
					if e then
						e.holder.Visible = false
						hideBones(e)
					end
					continue
				end
				local e = entryFor(target)
				e.holder.Visible = true
				local sight = self:Get("sight")
				if sight then
					refreshSight(e, character, now)
				end
				local seen = not sight or e.sight[head.Name] ~= false or e.sight.UpperTorso == true or e.sight.Torso == true
				local team = if self:Get("team") then util.teamColor(target) else nil
				local color = team or (if seen then visibleColor else hiddenColor)

				-- Screen box from the head's top to the feet.
				local top3 = head.Position + Vector3.new(0, head.Size.Y / 2 + 0.25, 0)
				local bottom3 = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 + 0.1, 0)
				local top, topOn = camera:WorldToViewportPoint(top3)
				local bottom, bottomOn = camera:WorldToViewportPoint(bottom3)
				local onScreen = (topOn or bottomOn) and top.Z > 0 and bottom.Z > 0

				-- Off screen: an arrow at the edge, pointing at them.
				local arrows = self:Get("arrows")
				e.arrow.Visible = arrows and not onScreen
				if not onScreen then
					for _, child in e.holder:GetChildren() do
						if child ~= e.arrow then
							(child :: GuiObject).Visible = false
						end
					end
					if arrows then
						local point = camera:WorldToViewportPoint(root.Position)
						local direction = Vector2.new(point.X, point.Y) - centre
						if point.Z < 0 then
							direction = -direction
						end
						if direction.Magnitude < 1 then
							direction = Vector2.new(0, 1)
						end
						-- A ring around the middle of the screen; nearer players' arrows are stronger.
						local radius = math.clamp(math.min(view.X, view.Y) * 0.2, 90, 160)
						local spot = centre + direction.Unit * radius
						e.arrow.Position = UDim2.fromOffset(spot.X, spot.Y)
						e.arrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))
						e.arrow.TextColor3 = color
						e.arrow.TextTransparency = math.clamp(distance / self:Get("range"), 0, 0.75)
					end
					hideBones(e)
					continue
				end

				local height = math.max(bottom.Y - top.Y, 6)
				local width = height * 0.58
				local x = (top.X + bottom.X) / 2 - width / 2
				local y = top.Y

				-- Box.
				local full = style == "Full"
				local corners = style == "Corners"
				e.box.Visible = full
				e.boxShadow.Visible = full
				if full then
					e.box.Position = UDim2.fromOffset(x, y)
					e.box.Size = UDim2.fromOffset(width, height)
					e.boxShadow.Position = e.box.Position
					e.boxShadow.Size = e.box.Size
					e.boxStroke.Color = color
					e.boxStroke.Thickness = thickness
				end
				local arm = math.max(4, math.min(width, height) * 0.25)
				for i, bar in e.corners do
					bar.Visible = corners
					if corners then
						local right = (i - 1) % 4 >= 2
						local lower = (i - 1) % 2 == 1
						local horizontal = i <= 4
						local cx = if right then x + width else x
						local cy = if lower then y + height else y
						bar.BackgroundColor3 = color
						if horizontal then
							bar.Size = UDim2.fromOffset(arm, thickness)
							bar.Position = UDim2.fromOffset(if right then cx - arm else cx, if lower then cy - thickness else cy)
						else
							bar.Size = UDim2.fromOffset(thickness, arm)
							bar.Position = UDim2.fromOffset(if right then cx - thickness else cx, if lower then cy - arm else cy)
						end
					end
				end
				e.fill.Visible = self:Get("fill") and style ~= "Off"
				if e.fill.Visible then
					e.fill.Position = UDim2.fromOffset(x, y)
					e.fill.Size = UDim2.fromOffset(width, height)
					e.fill.BackgroundColor3 = color
				end

				-- Health on the left.
				local healthMode = self:Get("health")
				local fraction = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
				e.healthBack.Visible = healthMode ~= "Off"
				if e.healthBack.Visible then
					e.healthBack.Position = UDim2.fromOffset(x - 6, y - 1)
					e.healthBack.Size = UDim2.fromOffset(3, height + 2)
					e.healthFill.Position = UDim2.new(0, 0, 1, 0)
					e.healthFill.Size = UDim2.new(1, 0, fraction, 0)
					e.healthFill.BackgroundColor3 = LOW:Lerp(HIGH, fraction)
				end
				e.healthText.Visible = healthMode == "Bar + number" and fraction < 1
				if e.healthText.Visible then
					e.healthText.Text = tostring(math.floor(humanoid.Health + 0.5))
					e.healthText.Position = UDim2.fromOffset(x - 9, y + height * (1 - fraction))
					e.healthText.TextColor3 = LOW:Lerp(HIGH, fraction)
				end

				-- Name above, details below.
				e.name.Visible = self:Get("names")
				e.name.Position = UDim2.fromOffset(x + width / 2, y - 3)
				e.name.TextColor3 = if seen then Theme.text else color:Lerp(Theme.text, 0.5)
				local parts = {}
				if self:Get("distance") then
					table.insert(parts, `{math.floor(distance)}m`)
				end
				if self:Get("tool") then
					local tool = character:FindFirstChildOfClass("Tool")
					if tool then
						table.insert(parts, tool.Name)
					end
				end
				e.info.Visible = #parts > 0
				e.info.Text = table.concat(parts, " · ")
				e.info.Position = UDim2.fromOffset(x + width / 2, y + height + 3)

				-- Skeleton: each bone coloured by whether its far end is in sight.
				local skeleton = self:Get("skeleton")
				local pairs_: { { string } } = if character:FindFirstChild("UpperTorso") then R15 else R6
				for i, pair in pairs_ do
					local line = e.bones[i]
					local a = character:FindFirstChild(pair[1])
					local b = character:FindFirstChild(pair[2])
					local ok = skeleton and a and b and a:IsA("BasePart") and b:IsA("BasePart")
					if not ok then
						if line then
							line.Visible = false
						end
						continue
					end
					if not line then
						line = bone()
						e.bones[i] = line
					end
					local from = (a :: BasePart).Position
					local to = (b :: BasePart).Position
					local length = (to - from).Magnitude
					line.Visible = length > 0.05
					if length > 0.05 then
						line.CFrame = CFrame.lookAt(from, to)
						line.Length = length
					end
					line.Thickness = thickness + 0.5
					local limbSeen = not sight or e.sight[pair[2]] ~= false
					line.Color3 = team or (if limbSeen then visibleColor else hiddenColor)
					line.Transparency = if limbSeen then 0 else 0.25
				end
				for i = #pairs_ + 1, #e.bones do
					e.bones[i].Visible = false
				end
			end
		end))
		maid:Give(function()
			for target in entries do
				drop(target)
			end
		end)
	end,
})
