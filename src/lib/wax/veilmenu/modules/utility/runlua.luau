--!strict
-- Run Lua: a box to run a line or a snippet of Lua right from the menu, with the result shown.
local Registry = require("../../core/registry")
local env = require("../../core/env")

return Registry.define({
	name = "Run Lua",
	category = "Utility",
	group = "Scripting",
	icon = "code",
	toggleable = false,
	description = "Run a quick line of Lua from the menu and see what it returns.",
	settings = {
		{ id = "code", kind = "text", label = "Lua", default = "", placeholder = "workspace.Gravity = 50" },
		{
			id = "run",
			kind = "action",
			label = "Run",
			icon = "play-small",
			default = false,
			run = function(self: any)
				local code = self:Get("code")
				local loader = env.get("loadstring")
				local fn, err = loader("return " .. code, "=Run Lua")
				if not fn then
					fn, err = loader(code, "=Run Lua")
				end
				if not fn then
					Registry.notify("Run Lua", tostring(err), "bad")
					return
				end
				local results = table.pack(pcall(fn))
				if not results[1] then
					Registry.notify("Run Lua", tostring(results[2]), "bad")
					return
				end
				local parts = {}
				for i = 2, results.n do
					table.insert(parts, tostring(results[i]))
				end
				Registry.notify("Run Lua", if #parts > 0 then table.concat(parts, ", ") else "Done.", "good")
			end,
		},
	} :: { any },
})
