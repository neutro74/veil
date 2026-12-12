--!strict
local VirtualUser = game:GetService("VirtualUser")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

return Registry.define({
	name = "Anti AFK",
	category = "Character",
	group = "Protection",
	icon = "clock",
	persist = true,
	default = true,
	description = "Don't get kicked for being idle for 20 minutes.",
	enable = function(_self: any, maid: any)
		-- Switch off the game's idle handlers where the executor can; otherwise answer Idled with a click.
		local disabled = 0
		for _, connection in env.connections(util.player.Idled) do
			local ok = pcall(function()
				connection:Disable()
			end)
			if ok then
				disabled += 1
				maid:Give(function()
					pcall(function()
						connection:Enable()
					end)
				end)
			end
		end
		maid:Give(util.player.Idled:Connect(function()
			pcall(function()
				local user = VirtualUser :: any
				user:CaptureController()
				user:ClickButton2(Vector2.zero)
			end)
		end))
	end,
})
