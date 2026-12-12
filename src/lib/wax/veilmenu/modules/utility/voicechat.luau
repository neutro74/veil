--!strict
-- Voice Chat: the parts of spatial voice a client can change — hearing range, volume, and muting people.
-- Voice chat has to be enabled by the experience; the "Turn on" button only tries the client-side switch.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")

-- The service can be absent on clients built without voice chat; the rest of the module still works.
local okVoice, voice = pcall(function()
	return game:GetService("VoiceChatService")
end)
local VoiceChatService: any = if okVoice then voice else nil

local GLOBAL_CURVE = { [0] = 1, [100000] = 1 }
local LONG_CURVE = { [0] = 1, [3000] = 1, [3200] = 0 }

local function findInput(target: Player): AudioDeviceInput?
	local direct = target:FindFirstChildWhichIsA("AudioDeviceInput")
	if direct then
		return direct :: AudioDeviceInput
	end
	for _, child in target:GetDescendants() do
		if child:IsA("AudioDeviceInput") then
			return child :: AudioDeviceInput
		end
	end
	return nil
end

return Registry.define({
	name = "Voice Chat",
	category = "Utility",
	group = "Game",
	icon = "bell",
	description = "Hear voice chat from further away, change its volume, and mute people.",
	settings = {
		{ id = "statusHeader", kind = "header", label = "Status", default = false },
		{
			id = "check",
			kind = "action",
			label = "Check",
			default = false,
			run = function(self: any)
				if not VoiceChatService then
					Registry.notify("Voice Chat", "This client has no VoiceChatService.", "bad")
					return
				end
				task.spawn(function()
					local ok, enabled = pcall(function()
						return VoiceChatService:IsVoiceEnabledForUserIdAsync(Players.LocalPlayer.UserId)
					end)
					if ok then
						self.eligible = enabled == true
						Registry.notify("Voice Chat", if enabled then "Voice chat is on for you." else "Voice chat isn't enabled for this place or account.")
					else
						Registry.notify("Voice Chat", "This client can't check voice chat.", "bad")
					end
				end)
			end,
		},
		{
			id = "force",
			kind = "action",
			label = "Turn on",
			default = false,
			run = function(self: any)
				if not VoiceChatService then
					Registry.notify("Voice Chat", "This client has no VoiceChatService.", "bad")
					return
				end
				if not self.enabled then
					self:SetEnabled(true)
				end
				local ok, on = pcall(function()
					VoiceChatService.EnableDefaultVoice = true
					return VoiceChatService.EnableDefaultVoice == true
				end)
				if ok and on then
					Registry.notify("Voice Chat", "Voice chat enabled. It may need a rejoin.")
					self.eligible = true
				else
					Registry.notify("Voice Chat", "The game doesn't allow enabling voice chat from a script.", "bad")
				end
			end,
		},
		{ id = "everyoneHeader", kind = "header", label = "Everyone", default = false },
		{ id = "range", kind = "choice", label = "Hearing range", default = "Game", options = { "Game", "Long", "Global" }, hint = "Only affects games using the Audio API emitters. Global hears the whole server." },
		{ id = "volume", kind = "slider", label = "Voice volume", default = 1, min = 0, max = 3, step = 0.1, suffix = "×" },
		{ id = "mute", kind = "toggle", label = "Mute everyone", default = false },
		{
			id = "target",
			kind = "playerlist",
			label = "Mute one",
			default = "",
			buttons = ({
				{
					icon = "bell",
					hint = "Mute",
					active = function(self: any, name: string): boolean
						return self.muted ~= nil and self.muted[name] == true
					end,
					run = function(self: any, name: string)
						if not self.enabled then
							self:SetEnabled(true)
						end
						if self.toggleMute then
							self.toggleMute(name)
						end
					end,
				},
			} :: { any }),
		},
	} :: { any },
	info = function(self: any): string?
		if self.eligible ~= nil then
			return if self.eligible then "on" else "off"
		end
		if self.muted then
			local count = 0
			for _ in self.muted do
				count += 1
			end
			if count > 0 then
				return tostring(count)
			end
		end
		return nil
	end,
	enable = function(self: any, maid: any)
		local muted: { [string]: boolean } = {}
		self.muted = muted
		local savedInputs: { [AudioDeviceInput]: { muted: boolean, volume: number } } = {}
		local savedEmitters: { [AudioEmitter]: { mode: EnumDistanceAttenuationMode, curve: { [number]: number } } } = {}

		local function saveInput(input: AudioDeviceInput)
			if not savedInputs[input] then
				savedInputs[input] = { muted = input.Muted, volume = input.Volume }
			end
		end

		local function saveEmitter(emitter: AudioEmitter)
			if savedEmitters[emitter] then
				return
			end
			local ok, curve = pcall(function()
				return emitter:GetDistanceAttenuation()
			end)
			savedEmitters[emitter] = {
				mode = emitter.DistanceAttenuationMode,
				curve = if ok and type(curve) == "table" then curve else {},
			}
		end

		local function apply()
			local everyone = self:Get("mute")
			local volume = self:Get("volume")
			for _, target in Players:GetPlayers() do
				if target == Players.LocalPlayer then
					continue
				end
				local input = findInput(target)
				if input then
					saveInput(input)
					pcall(function()
						input.Volume = volume
						input.Muted = everyone or muted[target.Name] == true
					end)
				end
			end
			local range = self:Get("range")
			for _, target in Players:GetPlayers() do
				local character = target.Character
				if not character then
					continue
				end
				for _, child in character:GetDescendants() do
					-- AudioInteractionGroup is newer than the type definitions; read it untyped.
					local group = if child:IsA("AudioEmitter") then (child :: any).AudioInteractionGroup else nil
					if group == "VoiceChat" or group == "" then
						local emitter = child :: AudioEmitter
						saveEmitter(emitter)
						local saved = savedEmitters[emitter]
						pcall(function()
							if range == "Game" then
								emitter.DistanceAttenuationMode = saved.mode
								emitter:SetDistanceAttenuation(saved.curve)
							else
								emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Custom
								emitter:SetDistanceAttenuation(if range == "Global" then GLOBAL_CURVE else LONG_CURVE)
							end
						end)
					end
				end
			end
		end
		self.apply = apply

		self.toggleMute = function(name: string)
			if muted[name] then
				muted[name] = nil
				Registry.notify("Voice Chat", `Unmuted {name}.`)
			else
				muted[name] = true
				Registry.notify("Voice Chat", `Muted {name}.`)
			end
			apply()
		end

		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.5 then
				return
			end
			elapsed = 0
			apply()
		end))

		maid:Give(function()
			for input, saved in savedInputs do
				if input.Parent then
					pcall(function()
						input.Muted = saved.muted
						input.Volume = saved.volume
					end)
				end
			end
			for emitter, saved in savedEmitters do
				if emitter.Parent then
					pcall(function()
						emitter.DistanceAttenuationMode = saved.mode
						emitter:SetDistanceAttenuation(saved.curve)
					end)
				end
			end
			self.muted = nil
			self.toggleMute = nil
			self.apply = nil
			self.eligible = nil
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.apply then
			self.apply()
		end
	end,
})
