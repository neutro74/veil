--!strict
-- Uses your held tool over and over (or clicks the mouse, where the executor can).
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

return Registry.define({
	name = "Auto Clicker",
	category = "Combat",
	group = "Melee",
	icon = "mouse-button-left",
	description = "Use your tool, or click, automatically.",
	settings = {
		{ id = "mode", kind = "choice", label = "Clicks", default = "Tool", options = { "Tool", "Mouse" } },
		{ id = "rate", kind = "slider", label = "Speed", default = 8, min = 1, max = 30, step = 1, suffix = " per second" },
	} :: { any },
	info = function(self: any)
		return `{self:Get("rate")}/s`
	end,
	enable = function(self: any, maid: any)
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 1 / self:Get("rate") or util.typing() then
				return
			end
			elapsed = 0
			if self:Get("mode") == "Mouse" then
				local click = env.get("mouse1click")
				if type(click) == "function" then
					pcall(click)
				end
			else
				local character = util.character()
				local tool = if character then character:FindFirstChildOfClass("Tool") else nil
				if tool then
					pcall(function()
						(tool :: Tool):Activate()
					end)
				end
			end
		end))
	end,
})
