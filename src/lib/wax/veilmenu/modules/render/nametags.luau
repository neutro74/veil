--!nonstrict
-- Nametags: clean tags over everyone's head (name, a health bar and distance), seen through walls.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local LOW = Color3.fromRGB(255, 107, 120)
local HIGH = Color3.fromRGB(110, 224, 150)

return Registry.define({
	name = "Nametags",
	category = "Visuals",
	group = "Players",
	icon = "tag-sparkle",
	persist = true,
	description = "Clean tags over everyone's head with a health bar and distance, through walls.",
	settings = {
		{ id = "health", kind = "toggle", label = "Health bar", default = true },
		{ id = "distance", kind = "toggle", label = "Distance", default = true },
		{ id = "color", kind = "color", label = "Name colour", default = "White" },
		{ id = "team", kind = "toggle", label = "Use team colours", default = false },
		{ id = "hideRoblox", kind = "toggle", label = "Hide Roblox's own name tags", default = true },
		{ id = "size", kind = "slider", label = "Size", default = 100, min = 60, max = 160, step = 10, suffix = "%" },
	} :: { any },
	enable = function(self: any, maid: any)
		local tags: { [Player]: any } = {}
		local function tagFor(target: Player): any
			local t = tags[target]
			if t then
				return t
			end
			local gui = kit.new("BillboardGui", { Name = target.Name, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(170, 40), StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0), Parent = hud.world })
			local scale = kit.new("UIScale", { Parent = gui })
			local name = kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Text = target.DisplayName, TextSize = 14, FontFace = Theme.fonts.bold, TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Center, Parent = gui })
			local track = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 21), Size = UDim2.fromOffset(70, 4), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Parent = gui }, { kit.round() })
			local fill = kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = HIGH, Parent = track }, { kit.round() })
			local info = kit.new("TextLabel", { Position = UDim2.fromOffset(0, 27), Size = UDim2.new(1, 0, 0, 12), TextSize = 10.5, FontFace = Theme.fonts.mono, TextColor3 = Color3.fromRGB(220, 220, 230), TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Center, Parent = gui })
			t = { gui = gui, scale = scale, name = name, track = track, fill = fill, info = info }
			tags[target] = t
			return t
		end
		local hidden: { [Humanoid]: EnumHumanoidDisplayDistanceType } = {}
		maid:Give(function()
			for _, t in tags do
				t.gui:Destroy()
			end
			table.clear(tags)
			for h, v in hidden do
				if h.Parent then
					h.DisplayDistanceType = v
				end
			end
		end)
		maid:Give(Players.PlayerRemoving:Connect(function(p)
			local t = tags[p]
			if t then
				t.gui:Destroy()
				tags[p] = nil
			end
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				local humanoid = util.humanoid(target)
				local head = util.character(target) and util.head(util.character(target) :: Model)
				if not humanoid or not head or humanoid.Health <= 0 then
					local t = tags[target]
					if t then
						t.gui.Enabled = false
					end
					continue
				end
				if self:Get("hideRoblox") and hidden[humanoid] == nil then
					hidden[humanoid] = humanoid.DisplayDistanceType
					humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
				local t = tagFor(target)
				t.gui.Enabled = true
				t.gui.Adornee = head
				t.scale.Scale = self:Get("size") / 100
				t.name.TextColor3 = (self:Get("team") and util.teamColor(target)) or controls.color(self:Get("color"), (target.UserId % 97) / 97)
				local fraction = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
				t.track.Visible = self:Get("health")
				t.fill.Size = UDim2.fromScale(fraction, 1)
				t.fill.BackgroundColor3 = LOW:Lerp(HIGH, fraction)
				t.info.Visible = self:Get("distance")
				t.info.Text = `{math.floor(util.distance(head.Position))}m`
			end
		end))
	end,
})
