--!nonstrict
-- Auto Sprint: holds your game's sprint key for you whenever you're moving.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Auto Sprint",
	category = "Character",
	group = "Body",
	icon = "person-racing",
	description = "Holds the game's sprint key for you whenever you move.",
	settings = {
		{ id = "sprint", kind = "key", label = "The game's sprint key", default = "LeftShift" },
	} :: { any },
	enable = function(self: any, maid: any)
		local vim = nil
		pcall(function()
			vim = game:GetService("VirtualInputManager")
		end)
		if not vim then
			error("this client can't press keys for you")
		end
		local down = false
		local function set(on: boolean)
			if on == down then
				return
			end
			down = on
			local code = (Enum.KeyCode :: any)[self:Get("sprint")]
			if code then
				pcall(vim.SendKeyEvent, vim, on, code, false, game)
			end
		end
		maid:Give(RunService.Heartbeat:Connect(function()
			local h = util.humanoid()
			set(h ~= nil and h.MoveDirection.Magnitude > 0.1 and not util.typing())
		end))
		maid:Give(function()
			set(false)
		end)
	end,
})
