--!nonstrict
-- Timer: a stopwatch on screen for speedruns and obbies: starts when you move, a key for splits and one to stop.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local function fmt(t: number): string
	return string.format("%d:%05.2f", t // 60, t % 60)
end

return Registry.define({
	name = "Timer",
	category = "Utility",
	group = "Client",
	icon = "clock",
	description = "A speedrun stopwatch: starts when you move, with splits and a stop key.",
	settings = {
		{ id = "split", kind = "key", label = "Split", default = "Period" },
		{ id = "reset", kind = "key", label = "Stop / reset", default = "Comma" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Timer", 3))
		local card = kit.new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 220), Size = UDim2.fromOffset(170, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.1, Parent = layer }, { kit.corner(12), kit.stroke(), kit.pad(14, 14, 10, 10), kit.list(2) })
		local big = kit.new("TextLabel", { LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 28), Text = "0:00.00", TextSize = 24, FontFace = Theme.fonts.mono, Parent = card })
		local splits: { TextLabel } = {}
		local start: number? = nil
		local stopped: number? = nil
		local function reset()
			start, stopped = nil, nil
			for _, s in splits do
				s:Destroy()
			end
			table.clear(splits)
			big.Text = "0:00.00"
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() then
				return
			end
			local n = input.KeyCode.Name
			if n == self:Get("split") and start and not stopped then
				local s = kit.new("TextLabel", { LayoutOrder = #splits + 1, Size = UDim2.new(1, 0, 0, 16), Text = `{#splits + 1}.  {fmt(os.clock() - start)}`, TextSize = 12, TextColor3 = Theme.muted, FontFace = Theme.fonts.mono, Parent = card })
				table.insert(splits, s)
			elseif n == self:Get("reset") then
				if start and not stopped then
					stopped = os.clock()
				else
					reset()
				end
			end
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			if not start then
				local h = util.humanoid()
				if h and h.MoveDirection.Magnitude > 0.1 then
					start = os.clock()
				end
				return
			end
			big.Text = fmt((stopped or os.clock()) - start)
		end))
	end,
})
