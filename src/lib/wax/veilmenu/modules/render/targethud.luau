--!strict
-- Target HUD: a card for the player nearest your crosshair (or the aimbot's target): face, name, health bar,
-- distance and what they're holding.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

local LOW = Color3.fromRGB(255, 107, 120)
local HIGH = Color3.fromRGB(110, 224, 150)

return Registry.define({
	name = "Target HUD",
	category = "Visuals",
	group = "Players",
	icon = "person-magnifying-glass",
	persist = true,
	description = "A card for whoever is nearest your crosshair: health, distance and what they're holding.",
	settings = {
		{ id = "where", kind = "choice", label = "Where", default = "Under the crosshair", options = { "Under the crosshair", "Bottom", "Left" } },
		{ id = "pick", kind = "choice", label = "Who", default = "Crosshair", options = { "Crosshair", "Mouse", "Nearest" } },
		{ id = "range", kind = "slider", label = "Within", default = 300, min = 50, max = 2000, step = 50, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("TargetHUD", 5))
		local card = kit.new("Frame", {
			Name = "Card",
			AnchorPoint = Vector2.new(0.5, 0),
			Size = UDim2.fromOffset(230, 62),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.08,
			Visible = false,
			Parent = layer,
		}, { kit.corner(12), kit.stroke() })
		local face = kit.new("ImageLabel", {
			Position = UDim2.fromOffset(10, 10),
			Size = UDim2.fromOffset(42, 42),
			BackgroundColor3 = Theme.raised,
			BackgroundTransparency = 0,
			Parent = card,
		}, { kit.round() })
		local name = kit.new("TextLabel", {
			Position = UDim2.fromOffset(62, 9),
			Size = UDim2.new(1, -72, 0, 17),
			TextSize = 13.5,
			FontFace = Theme.fonts.semibold,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = card,
		})
		local sub = kit.new("TextLabel", {
			Position = UDim2.fromOffset(62, 26),
			Size = UDim2.new(1, -72, 0, 13),
			TextSize = 11,
			TextColor3 = Theme.muted,
			FontFace = Theme.fonts.mono,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = card,
		})
		local track = kit.new("Frame", {
			Position = UDim2.fromOffset(62, 44),
			Size = UDim2.new(1, -74, 0, 5),
			BackgroundColor3 = Theme.raised,
			Parent = card,
		}, { kit.round() })
		local fill = kit.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = HIGH, Parent = track }, { kit.round() })

		local current: Player? = nil
		local function pick(): Player?
			local camera = util.camera()
			local mode = self:Get("pick")
			local aim = if mode == "Mouse" then UserInputService:GetMouseLocation() else camera.ViewportSize / 2
			local me = util.root()
			local best, bestScore = nil, math.huge
			for _, target in Players:GetPlayers() do
				if target == util.player or not util.alive(target) then
					continue
				end
				local root = util.root(target)
				if not root then
					continue
				end
				local distance = if me then (root.Position - me.Position).Magnitude else 0
				if distance > self:Get("range") then
					continue
				end
				local score: number
				if mode == "Nearest" then
					score = distance
				else
					local point, onScreen = camera:WorldToViewportPoint(root.Position)
					if not onScreen then
						continue
					end
					score = (Vector2.new(point.X, point.Y) - aim).Magnitude
					if score > 260 then
						continue
					end
				end
				if score < bestScore then
					best, bestScore = target, score
				end
			end
			return best
		end

		maid:Give(RunService.RenderStepped:Connect(function()
			local target = pick()
			local view = util.camera().ViewportSize
			local where = self:Get("where")
			card.Position = if where == "Bottom" then UDim2.fromOffset(view.X / 2, view.Y - 150)
				elseif where == "Left" then UDim2.fromOffset(150, view.Y / 2)
				else UDim2.fromOffset(view.X / 2, view.Y / 2 + 60)
			if target ~= current then
				current = target
				if target then
					face.Image = `rbxthumb://type=AvatarHeadShot&id={target.UserId}&w=60&h=60`
					name.Text = target.DisplayName
					card.Visible = true
					anim.hide(card)
					anim.fade(card, true, anim.fast())
				else
					card.Visible = false
				end
			end
			if not target then
				return
			end
			local humanoid = util.humanoid(target)
			local root, me = util.root(target), util.root()
			if not humanoid then
				return
			end
			local fraction = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
			fill.Size = fill.Size:Lerp(UDim2.fromScale(fraction, 1), 0.2)
			fill.BackgroundColor3 = LOW:Lerp(HIGH, fraction)
			local character = util.character(target)
			local tool = if character then character:FindFirstChildOfClass("Tool") else nil
			local parts = { `{math.floor(humanoid.Health + 0.5)} hp` }
			if root and me then
				table.insert(parts, `{math.floor((root.Position - me.Position).Magnitude)}m`)
			end
			if tool then
				table.insert(parts, tool.Name)
			end
			sub.Text = table.concat(parts, " · ")
		end))
	end,
})
