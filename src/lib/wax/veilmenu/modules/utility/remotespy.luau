--!strict
-- Remote Spy: controls the executor's remotespy from the menu, with the count in its status line.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local env = require("../../core/env")

local function spy(): any
	local api = env.get("remotespy")
	return if type(api) == "table" then api else nil
end

local function call(api: any, name: string): boolean
	local fn = api[name]
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn))
end

return Registry.define({
	name = "Remote Spy",
	category = "Utility",
	icon = "magnifying-glass-plus",
	description = "Logs the game's remote calls, in the WaX console and here.",
	settings = {
		{ id = "auto", kind = "toggle", label = "Start with the module", default = true },
		{ id = "count", kind = "toggle", label = "Show the count", default = true },
		{
			id = "start",
			kind = "action",
			label = "Start",
			default = false,
			run = function()
				local api = spy()
				if not api then
					Registry.notify("Remote Spy", "This executor has no remotespy.", "bad")
					return
				end
				call(api, "start")
				Registry.notify("Remote Spy", "Logging remote calls.")
			end,
		},
		{
			id = "stop",
			kind = "action",
			label = "Stop",
			default = false,
			run = function()
				local api = spy()
				if api then
					call(api, "stop")
					Registry.notify("Remote Spy", "Stopped.")
				end
			end,
		},
		{
			id = "clear",
			kind = "action",
			label = "Clear",
			default = false,
			run = function()
				local api = spy()
				if api then
					call(api, "clear")
					Registry.notify("Remote Spy", "Cleared.")
				end
			end,
		},
		{
			id = "dump",
			kind = "action",
			label = "Print",
			default = false,
			run = function()
				local api = spy()
				if not api then
					Registry.notify("Remote Spy", "This executor has no remotespy.", "bad")
					return
				end
				local ok, text = pcall(api.dump)
				if ok and type(text) == "string" and text ~= "" then
					print(text)
					Registry.notify("Remote Spy", "Printed the log to the WaX console.")
				else
					Registry.notify("Remote Spy", "Nothing logged yet.")
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		if self.running == nil then
			return nil
		end
		if not self.running then
			return "off"
		end
		return if self:Get("count") then tostring(self.count or 0) else "on"
	end,
	enable = function(self: any, maid: any)
		local api = spy()
		if not api then
			return
		end
		local started: boolean = false
		local function start()
			if call(api, "start") then
				started = true
				self.running = true
			end
		end
		local function stop()
			call(api, "stop")
			started = false
			self.running = false
		end
		self.start = start
		self.stop = stop
		if self:Get("auto") then
			start()
		end
		local okRunning, running = pcall(api.is_running)
		self.running = okRunning and running == true
		self.count = 0
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 1 then
				return
			end
			elapsed = 0
			local ok, running = pcall(api.is_running)
			self.running = ok and running == true
			local got = api.get
			if type(got) == "function" then
				local okList, list = pcall(got)
				if okList and type(list) == "table" then
					self.count = #list
				end
			end
		end))
		maid:Give(function()
			-- Only stop it if this module started it; leave a spy the user started alone.
			if started then
				call(api, "stop")
			end
			self.running = nil
			self.count = nil
			self.start = nil
			self.stop = nil
		end)
	end,
})
