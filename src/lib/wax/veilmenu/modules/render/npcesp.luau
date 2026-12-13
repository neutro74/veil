--!strict
-- NPC ESP: monsters, bots and NPCs (anything with a Humanoid that isn't a player) outlined through walls.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local npcs = require("../../core/npcs")
local hud = require("../../ui/hud")
local kit = require("../../ui/kit")
local Theme = require("../../core/theme")
local controls = require("../../ui/controls")

return Registry.define({
	name = "NPC ESP",
	category = "Visuals",
	group = "World",
	icon = "square-dashed-person-standing",
	persist = true,
	description = "Monsters, bots and NPCs outlined through walls, with their names and health.",
	settings = {
		{ id = "color", kind = "color", label = "Colour", default = "Red" },
		{ id = "names", kind = "toggle", label = "Names and health", default = true },
		{ id = "range", kind = "slider", label = "Range", default = 600, min = 50, max = 3000, step = 50, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		return if self.count then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		maid:Give(npcs.use())
		local live: { [Model]: { Instance } } = {}
		local function isPlayer(model: Model): boolean
			return Players:GetPlayerFromCharacter(model) ~= nil
		end
		maid:Give(function()
			for _, list in live do
				for _, i in list do
					i:Destroy()
				end
			end
			table.clear(live)
			self.count = nil
		end)
		task.spawn(function()
			while self.enabled and self.maid == maid do
				local seen: { [Model]: boolean } = {}
				local n = 0
				for _, humanoid in npcs.humanoids() do
					if not humanoid:IsA("Humanoid") then
						continue
					end
					local model = humanoid.Parent
					if not model or not model:IsA("Model") or isPlayer(model :: Model) then
						continue
					end
					local m = model :: Model
					local root = m.PrimaryPart or m:FindFirstChild("HumanoidRootPart") or m:FindFirstChildWhichIsA("BasePart")
					if not root or (humanoid :: Humanoid).Health <= 0 or util.distance((root :: BasePart).Position) > self:Get("range") then
						continue
					end
					seen[m] = true
					n += 1
					local color = controls.color(self:Get("color"))
					if not live[m] then
						local h = Instance.new("Highlight")
						h.Adornee = m
						h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
						h.FillTransparency = 0.8
						h.Parent = hud.world
						local tag = kit.new("BillboardGui", { AlwaysOnTop = true, Size = UDim2.fromOffset(160, 20), StudsOffsetWorldSpace = Vector3.new(0, 3, 0), Adornee = root, Parent = hud.world })
						kit.new("TextLabel", { Name = "Text", Size = UDim2.fromScale(1, 1), TextSize = 12, FontFace = Theme.fonts.semibold, TextStrokeTransparency = 0.5, TextXAlignment = Enum.TextXAlignment.Center, Parent = tag })
						live[m] = { h, tag }
					end
					local h = live[m][1] :: Highlight
					h.FillColor, h.OutlineColor = color, color
					local tag = live[m][2] :: BillboardGui
					tag.Enabled = self:Get("names")
					local label = tag:FindFirstChild("Text") :: TextLabel
					label.Text = `{m.Name}  {math.floor((humanoid :: Humanoid).Health)}`
					label.TextColor3 = color
				end
				for m, list in live do
					if not seen[m] then
						for _, i in list do
							i:Destroy()
						end
						live[m] = nil
					end
				end
				self.count = n
				task.wait(0.5)
			end
		end)
	end,
})
