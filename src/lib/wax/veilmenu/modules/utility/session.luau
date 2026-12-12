--!nonstrict
-- Session: how long you've played this session, how far you've gone, your jumps, deaths and top speed.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Session Stats",
	category = "Utility",
	group = "Client",
	icon = "square-bar-graph",
	persist = true,
	description = "Time played, distance travelled, jumps, deaths and top speed this session.",
	settings = {} :: { any },
	enable = function(_self: any, maid: any)
		local layer = maid:Give(hud.layer("Session", 3))
		local card = kit.new("Frame", { Position = UDim2.new(0, 16, 1, -260), Size = UDim2.fromOffset(170, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.1, Parent = layer }, { kit.corner(12), kit.stroke(), kit.pad(14, 14, 10, 10), kit.list(2) })
		local lines = {}
		for i, name in { "Time", "Distance", "Jumps", "Deaths", "Top speed" } do
			local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Parent = card })
			kit.new("TextLabel", { Size = UDim2.fromScale(0.5, 1), Text = name, TextSize = 12, TextColor3 = Theme.muted, FontFace = Theme.fonts.regular, Parent = row })
			lines[name] = kit.new("TextLabel", { Position = UDim2.fromScale(0.5, 0), Size = UDim2.fromScale(0.5, 1), Text = "0", TextSize = 12, FontFace = Theme.fonts.mono, TextXAlignment = Enum.TextXAlignment.Right, Parent = row })
		end
		local started = os.clock()
		local distance, jumps, deaths, top = 0, 0, 0, 0
		local last: Vector3? = nil
		util.onCharacter(maid, function(character, life)
			local h = util.waitHumanoid(character)
			if not h then
				return
			end
			last = nil
			life:Give(h.StateChanged:Connect(function(_, new)
				if new == Enum.HumanoidStateType.Jumping then
					jumps += 1
				end
			end))
			life:Give(h.Died:Connect(function()
				deaths += 1
			end))
		end)
		maid:Give(RunService.Heartbeat:Connect(function()
			local root = util.root()
			if root then
				if last and (root.Position - last).Magnitude < 100 then
					distance += (root.Position - last).Magnitude
				end
				last = root.Position
				top = math.max(top, Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude)
			end
			local t = os.clock() - started
			lines.Time.Text = string.format("%d:%02d", t // 60, t % 60)
			lines.Distance.Text = if distance > 10000 then string.format("%.1fk", distance / 1000) else tostring(math.floor(distance))
			lines.Jumps.Text = tostring(jumps)
			lines.Deaths.Text = tostring(deaths)
			lines["Top speed"].Text = tostring(math.floor(top))
		end))
	end,
})
