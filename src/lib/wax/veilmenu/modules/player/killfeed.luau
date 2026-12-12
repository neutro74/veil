--!strict
-- Kill Feed: a running list in the corner of who died, and who got them when the game says (its "creator" tags).
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Kill Feed",
	category = "Players",
	group = "Server",
	icon = "flame",
	persist = true,
	description = "A feed in the corner of who died and who got them.",
	settings = {
		{ id = "lines", kind = "slider", label = "Lines", default = 5, min = 2, max = 10, step = 1 },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("KillFeed", 3))
		local feed = kit.new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 240), Size = UDim2.fromOffset(300, 260), BackgroundTransparency = 1, Parent = layer }, { kit.list(4, false, Enum.HorizontalAlignment.Right) })
		local order = 0
		local function push(text: string)
			order -= 1
			local line = kit.new("TextLabel", { LayoutOrder = order, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 26), BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.15, RichText = true, Text = text, TextSize = 12.5, FontFace = Theme.fonts.medium, Parent = feed }, { kit.corner(8), kit.pad(10, 10, 0, 0) })
			anim.hide(line)
			anim.fade(line, true, anim.ease())
			local lines = {}
			for _, c in feed:GetChildren() do
				if c:IsA("TextLabel") then
					table.insert(lines, c)
				end
			end
			table.sort(lines, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			for i = self:Get("lines") + 1, #lines do
				lines[i]:Destroy()
			end
			task.delay(12, function()
				if line.Parent then
					anim.fade(line, false, anim.slow())
					task.delay(0.45, function()
						line:Destroy()
					end)
				end
			end)
		end
		util.eachCharacter(maid, function(target, character, life)
			local humanoid = util.waitHumanoid(character)
			if not humanoid then
				return
			end
			life:Give(humanoid.Died:Connect(function()
				local tag = humanoid:FindFirstChild("creator")
				local killer = if tag and tag:IsA("ObjectValue") then (tag :: ObjectValue).Value else nil
				local faint = Theme.hex(Theme.faint)
				if killer and killer:IsA("Player") then
					push(`{(killer :: Player).DisplayName}  <font color="{faint}">got</font>  {target.DisplayName}`)
				else
					push(`{target.DisplayName}  <font color="{faint}">died</font>`)
				end
			end))
		end, true)
		local _ = Players
	end,
})
