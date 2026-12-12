--!strict
-- Combat Stats: kills, deaths, your ratio and streak in a small card. Kills count when someone dies tagged by you
-- (Roblox's "creator" tag), or right after you hurt them.
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Combat Stats",
	category = "Combat",
	group = "Info",
	icon = "trophy",
	persist = true,
	description = "Kills, deaths, your ratio and streak, live, in a small card.",
	settings = {
		{
			id = "reset",
			kind = "action",
			label = "Reset",
			icon = "arrow-rotate-right",
			default = false,
			run = function(self: any)
				if self.reset then
					self.reset()
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return if self.kills then `{self.kills}/{self.deaths}` else nil
	end,
	enable = function(self: any, maid: any)
		self.kills, self.deaths = 0, 0
		local streak = 0
		local layer = maid:Give(hud.layer("CombatStats", 3))
		local card = kit.new("Frame", { Position = UDim2.new(0, 16, 0.5, -30), Size = UDim2.fromOffset(150, 60), BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.1, Parent = layer }, { kit.corner(12), kit.stroke() })
		local top = kit.new("TextLabel", { Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 24), TextSize = 20, FontFace = Theme.fonts.bold, Parent = card })
		local sub = kit.new("TextLabel", { Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 16), TextSize = 11.5, TextColor3 = Theme.muted, FontFace = Theme.fonts.regular, Parent = card })
		local function render()
			top.Text = `{self.kills} / {self.deaths}`
			local ratio = if self.deaths > 0 then string.format("%.2f", self.kills / self.deaths) else tostring(self.kills)
			sub.Text = `ratio {ratio}  ·  streak {streak}`
		end
		self.reset = function()
			self.kills, self.deaths, streak = 0, 0, 0
			render()
		end
		render()
		local hurtAt: { [Player]: number } = {}
		util.eachCharacter(maid, function(target, character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			local last = humanoid.Health
			life:Give(humanoid.HealthChanged:Connect(function(health)
				if health < last then
					local tool = util.character() and (util.character() :: Model):FindFirstChildOfClass("Tool")
					local me, them = util.root(), util.root(target)
					if tool and me and them and (me.Position - them.Position).Magnitude < 30 then
						hurtAt[target] = os.clock()
					end
				end
				last = health
			end))
			life:Give(humanoid.Died:Connect(function()
				local tag = humanoid:FindFirstChild("creator")
				local byMe = (tag and tag:IsA("ObjectValue") and (tag :: ObjectValue).Value == util.player) or (hurtAt[target] and os.clock() - hurtAt[target] < 3)
				if byMe then
					self.kills += 1
					streak += 1
					render()
					Registry.notify("Kill", `{target.DisplayName}  ·  streak {streak}`, "good")
				end
			end))
		end)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character)
			if humanoid then
				life:Give(humanoid.Died:Connect(function()
					self.deaths += 1
					streak = 0
					render()
				end))
			end
		end)
		maid:Give(function()
			self.kills, self.deaths, self.reset = nil, nil, nil
		end)
		local _ = Players
	end,
})
