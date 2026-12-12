--!strict
-- Macros: record your keyboard and mouse for a moment, then play it back. Slots live in the module's saved data,
-- so a macro survives restarts. Playback uses the executor's keypress/mouse functions.
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

local MAX_EVENTS = 3000

local function ensure(self: any)
	if not self.enabled then
		self:SetEnabled(true)
	end
end

-- The executor's key functions take either a key name or an Enum.KeyCode, depending on the build.
local function keyCall(name: string, key: string): boolean
	local fn = env.get(name)
	if type(fn) ~= "function" then
		return false
	end
	if pcall(fn, key) then
		return true
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[key]
	end)
	return ok and code ~= nil and (pcall(fn, code))
end

return Registry.define({
	name = "Macros",
	category = "Utility",
	group = "Scripting",
	icon = "keyboard",
	description = "Record your keys and mouse, then play them back.",
	settings = {
		{ id = "slot", kind = "choice", label = "Macro", default = "1", options = { "1", "2", "3" } },
		{ id = "speed", kind = "slider", label = "Playback speed", default = 1, min = 0.25, max = 3, step = 0.25, suffix = "×" },
		{ id = "recordKey", kind = "key", label = "Record key", default = "None" },
		{ id = "playKey", kind = "key", label = "Play key", default = "None" },
		{
			id = "record",
			kind = "action",
			label = "Record",
			default = false,
			run = function(self: any)
				ensure(self)
				if self.toggleRecord then
					self.toggleRecord()
				end
			end,
		},
		{
			id = "play",
			kind = "action",
			label = "Play",
			default = false,
			run = function(self: any)
				ensure(self)
				if self.play then
					self.play()
				end
			end,
		},
		{
			id = "clear",
			kind = "action",
			label = "Clear",
			default = false,
			run = function(self: any)
				if self.clear then
					self.clear()
				else
					local slots = self.data.slots
					if type(slots) == "table" then
						slots[self:Get("slot")] = nil
					end
					Registry.notify("Macros", "Cleared.")
					Registry.Changed:Fire(self, "setting", "macro")
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		if self.recording then
			return "REC"
		end
		if self.playing then
			return "PLAY"
		end
		local slots = self.data.slots
		local saved = if type(slots) == "table" then slots[self:Get("slot")] else nil
		if type(saved) == "table" and type(saved.events) == "table" then
			return tostring(#saved.events)
		end
		return nil
	end,
	enable = function(self: any, maid: any)
		self.data.slots = if type(self.data.slots) == "table" then self.data.slots else {}
		local slots = self.data.slots
		local recording: any = nil
		local playing: boolean = false
		local token = 0
		local held: { [string]: boolean } = {}

		local function eventsFor(slot: string): { any }
			local saved = slots[slot]
			if type(saved) ~= "table" or type(saved.events) ~= "table" then
				return {}
			end
			return saved.events
		end

		local function push(kind: string, a: string?, x: number?, y: number?, d: number?)
			if not recording or #recording.events >= MAX_EVENTS then
				return
			end
			table.insert(recording.events, {
				t = math.floor((os.clock() - recording.started) * 1000 + 0.5) / 1000,
				k = kind,
				a = a,
				x = x,
				y = y,
				d = d,
			})
		end

		self.toggleRecord = function()
			if playing then
				return
			end
			if recording then
				local events = recording.events
				slots[recording.slot] = { events = events, at = os.time() }
				recording = nil
				self.recording = false
				Registry.notify("Macros", `Recorded {#events} events into macro {self:Get("slot")}.`)
				Registry.Changed:Fire(self, "setting", "macro")
				return
			end
			recording = { slot = self:Get("slot"), started = os.clock(), events = {} }
			self.recording = true
			Registry.notify("Macros", `Recording macro {recording.slot}… press Record again to stop.`)
		end

		local function releaseHeld()
			for key in held do
				keyCall("keyrelease", key)
			end
			table.clear(held)
			local release1, release2 = env.get("mouse1release"), env.get("mouse2release")
			if type(release1) == "function" then
				pcall(release1)
			end
			if type(release2) == "function" then
				pcall(release2)
			end
		end

		self.play = function()
			local events = eventsFor(self:Get("slot"))
			if #events == 0 then
				Registry.notify("Macros", "That macro is empty.", "bad")
				return
			end
			if recording then
				return
			end
			if type(env.get("keypress")) ~= "function" then
				Registry.notify("Macros", "This executor can't send keys.", "bad")
				return
			end
			token += 1
			local mine = token
			playing = true
			self.playing = true
			local speed = math.max(self:Get("speed"), 0.05)
			table.clear(held)
			task.spawn(function()
				local last = 0
				for _, event in events do
					if mine ~= token or not self.enabled then
						break
					end
					local pause = math.max(0, ((event.t or last) - last) / speed)
					last = event.t or last
					if pause > 0 then
						task.wait(pause)
					end
					if mine ~= token or not self.enabled then
						break
					end
					local kind = event.k
					if kind == "kd" then
						keyCall("keypress", event.a)
						held[event.a] = true
					elseif kind == "ku" then
						keyCall("keyrelease", event.a)
						held[event.a] = nil
					elseif kind == "m1d" then
						local fn = env.get("mouse1press")
						if type(fn) == "function" then
							pcall(fn)
						end
					elseif kind == "m1u" then
						local fn = env.get("mouse1release")
						if type(fn) == "function" then
							pcall(fn)
						end
					elseif kind == "m2d" then
						local fn = env.get("mouse2press")
						if type(fn) == "function" then
							pcall(fn)
						end
					elseif kind == "m2u" then
						local fn = env.get("mouse2release")
						if type(fn) == "function" then
							pcall(fn)
						end
					elseif kind == "mm" then
						local fn = env.get("mousemoverel")
						if type(fn) == "function" then
							pcall(fn, event.x or 0, event.y or 0)
						end
					elseif kind == "mw" then
						local fn = env.get("mousescroll")
						if type(fn) == "function" then
							pcall(fn, event.d or 0)
						end
					end
				end
				if mine == token then
					playing = false
					self.playing = false
					releaseHeld()
				end
			end)
		end

		self.clear = function()
			slots[self:Get("slot")] = nil
			Registry.notify("Macros", `Cleared macro {self:Get("slot")}.`)
			Registry.Changed:Fire(self, "setting", "macro")
		end

		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
			local slotKey = self:Get("recordKey")
			local playKey = self:Get("playKey")
			if input.UserInputType == Enum.UserInputType.Keyboard then
				if playKey ~= "None" and input.KeyCode.Name == playKey then
					if playing then
						token += 1
						playing = false
						self.playing = false
						releaseHeld()
					else
						self.play()
					end
					return
				end
				if slotKey ~= "None" and input.KeyCode.Name == slotKey then
					self.toggleRecord()
					return
				end
			end
			if not recording or util.typing() then
				return
			end
			local kind = input.UserInputType
			if kind == Enum.UserInputType.Keyboard then
				push("kd", input.KeyCode.Name)
			elseif kind == Enum.UserInputType.MouseButton1 then
				push("m1d")
			elseif kind == Enum.UserInputType.MouseButton2 then
				push("m2d")
			end
		end))
		maid:Give(UserInputService.InputEnded:Connect(function(input: InputObject)
			if not recording or util.typing() then
				return
			end
			local kind = input.UserInputType
			if kind == Enum.UserInputType.Keyboard then
				push("ku", input.KeyCode.Name)
			elseif kind == Enum.UserInputType.MouseButton1 then
				push("m1u")
			elseif kind == Enum.UserInputType.MouseButton2 then
				push("m2u")
			end
		end))
		maid:Give(UserInputService.InputChanged:Connect(function(input: InputObject)
			if not recording or util.typing() then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				push("mm", nil, math.floor(input.Delta.X * 100 + 0.5) / 100, math.floor(input.Delta.Y * 100 + 0.5) / 100)
			elseif input.UserInputType == Enum.UserInputType.MouseWheel then
				push("mw", nil, nil, nil, input.Position.Z)
			end
		end))

		-- Keep info live: the panel reads it once a second.
		maid:Give(function()
			token += 1
			playing = false
			self.playing = false
			self.recording = false
			releaseHeld()
			if recording then
				slots[recording.slot] = { events = recording.events, at = os.time() }
			end
			recording = nil
			self.toggleRecord = nil
			self.play = nil
			self.clear = nil
		end)
	end,
})
