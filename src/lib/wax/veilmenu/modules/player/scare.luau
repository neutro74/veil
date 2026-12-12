--!nonstrict
-- Scare: pop up right in someone's face for half a second, then vanish back where you were.
local Players = game:GetService("Players")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local function scare(name: string, time: number)
	local p = Players:FindFirstChild(name)
	local them, root = p and util.root(p), util.root()
	if not them or not root then
		return
	end
	local home = root.CFrame
	root.CFrame = them.CFrame * CFrame.new(0, 0, -2.2) * CFrame.Angles(0, math.pi, 0)
	task.wait(time)
	root.CFrame = home
end

return Registry.define({
	name = "Scare",
	category = "Players",
	group = "Interact",
	icon = "square-face-emoji",
	toggleable = false,
	description = "Pop up right in someone's face for a moment, then vanish.",
	settings = {
		{
			id = "target",
			kind = "playerlist",
			label = "Scare",
			default = "",
			buttons = {
				{
					icon = "lightning-bolt",
					hint = "Scare",
					run = function(self: any, name: string)
						task.spawn(scare, name, self:Get("time"))
					end,
				},
			},
		},
		{ id = "time", kind = "slider", label = "Stay for", default = 0.5, min = 0.1, max = 3, step = 0.1, suffix = " s" },
	} :: { any },
})
