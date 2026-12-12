--!strict
-- Floating numbers when anyone nearby loses (or gains) health.
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local HURT = Color3.fromRGB(255, 120, 130)
local HEAL = Color3.fromRGB(120, 230, 160)

return Registry.define({
	name = "Damage Numbers",
	category = "Visuals",
	group = "Players",
	icon = "rectangle-numbers-counting",
	persist = true,
	description = "Numbers pop up over players when they take damage.",
	settings = {
		{ id = "heal", kind = "toggle", label = "Show healing", default = false },
		{ id = "self", kind = "toggle", label = "Include yourself", default = true },
		{ id = "range", kind = "slider", label = "Range", default = 250, min = 50, max = 1000, step = 50, suffix = " studs" },
		{ id = "size", kind = "slider", label = "Text size", default = 20, min = 12, max = 36, step = 2, suffix = " px" },
	} :: { any },
	enable = function(self: any, maid: any)
		local function pop(head: BasePart, amount: number)
			local hurt = amount < 0
			local tag = kit.new("BillboardGui", {
				Adornee = head,
				AlwaysOnTop = true,
				LightInfluence = 0,
				Size = UDim2.fromOffset(120, 40),
				StudsOffset = Vector3.new(math.random(-14, 14) / 10, 2, 0),
				Parent = hud.world,
			})
			local label = kit.new("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				Text = (if hurt then "−" else "+") .. tostring(math.floor(math.abs(amount) + 0.5)),
				TextSize = self:Get("size"),
				TextColor3 = if hurt then HURT else HEAL,
				FontFace = Theme.fonts.bold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextStrokeTransparency = 0.55,
				TextStrokeColor3 = Theme.bg,
				Parent = tag,
			})
			local scale = Instance.new("UIScale")
			scale.Scale = 0.6
			scale.Parent = label
			local quick = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			TweenService:Create(scale, quick, { Scale = 1 }):Play()
			TweenService:Create(tag, TweenInfo.new(0.9, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				StudsOffset = tag.StudsOffset + Vector3.new(0, 2.2, 0),
			}):Play()
			task.delay(0.45, function()
				TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end)
			task.delay(0.9, function()
				tag:Destroy()
			end)
		end
		util.eachCharacter(maid, function(target, character, life)
			local humanoid = util.waitHumanoid(character, 10)
			if not humanoid then
				return
			end
			local last = humanoid.Health
			life:Give(humanoid.HealthChanged:Connect(function(health: number)
				local change = health - last
				last = health
				if math.abs(change) < 0.5 or (change > 0 and not self:Get("heal")) then
					return
				end
				if target == util.player and not self:Get("self") then
					return
				end
				local head = util.head(character)
				if head and util.distance(head.Position) <= self:Get("range") then
					pop(head, change)
				end
			end))
		end, true)
	end,
})
