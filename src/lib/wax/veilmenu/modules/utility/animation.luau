--!strict
-- Animation: plays any Roblox animation on your character. A dropdown of known clips, or your own asset id.
local Registry = require("../../core/registry")
local util = require("../../core/util")

-- R15 animation assets. The first block is Roblox's own default set; the rest are catalog emotes that have been
-- checked to be public KeyframeSequences. R6 characters need R6 clips and ignore these.
local PRESETS = {
	{ "Wave", "507770239" },
	{ "Point", "507770453" },
	{ "Dance", "507771019" },
	{ "Dance 2", "507776043" },
	{ "Dance 3", "507777268" },
	{ "Laugh", "507770818" },
	{ "Cheer", "507770677" },
	{ "Sit", "2506281703" },
	{ "Floss", "5917459365" },
	{ "Monkey", "3333499508" },
	{ "Happy", "4841405708" },
	{ "High Wave", "5915690960" },
	{ "Godlike", "3337994105" },
	{ "Hero Landing", "5104344710" },
	{ "Tilt", "3334538554" },
	{ "Old Town Road", "5937560570" },
	{ "Samba", "6869766175" },
	{ "Hips Poppin'", "6797888062" },
	{ "Side to Side", "3333136415" },
	{ "Break Dance", "5915648917" },
	{ "Wake Up Call", "7199000883" },
	{ "Fashion", "3333331310" },
	{ "Baby Dance", "4265725525" },
	{ "Cha-Cha", "6862001787" },
	{ "Shuffle", "4349242221" },
	{ "Top Rock", "3361276673" },
	{ "Around Town", "3303391864" },
	{ "Fancy Feet", "3333432454" },
	{ "Hype Dance", "3695333486" },
	{ "Bodybuilder", "3333387824" },
	{ "Idol", "4101966434" },
	{ "Curtsy", "4555816777" },
	{ "Quiet Waves", "7465981288" },
	{ "Sleep", "4686925579" },
	{ "Shy", "3337978742" },
	{ "Cower", "4940563117" },
	{ "Bored", "5230599789" },
	{ "Celebrate", "3338097973" },
	{ "Beckon", "5230598276" },
	{ "Haha", "3337966527" },
	{ "Line Dance", "4049037604" },
	{ "Shrug", "3334392772" },
	{ "Confused", "4940561610" },
	{ "Hello", "3344650532" },
	{ "Dolphin Dance", "5918726674" },
	{ "Robot", "3338025566" },
	{ "Dorky Dance", "4212455378" },
	{ "Zombie", "4210116953" },
	{ "Swan Dance", "7465997989" },
	{ "Salute", "3333474484" },
	{ "Applaud", "5915693819" },
	{ "Chicken Dance", "4841399916" },
	{ "Cartwheel", "10370351535" },
}

local OPTIONS = { "None" }
local BY_NAME: { [string]: string } = {}
for _, entry in PRESETS do
	BY_NAME[entry[1]] = entry[2]
	table.insert(OPTIONS, entry[1])
end

-- "rbxassetid://123", "123", or a library URL: keep the last run of digits.
local function contentId(text: string?): string?
	if not text then
		return nil
	end
	local digits = tostring(text):match("(%d+)[^%d]*$")
	return if digits then "rbxassetid://" .. digits else nil
end

local function priority(name: string): EnumAnimationPriority
	local ok, value = pcall(function()
		return (Enum.AnimationPriority :: any)[name]
	end)
	return if ok and value then value else Enum.AnimationPriority.Action
end

return Registry.define({
	name = "Animation",
	category = "Character",
	group = "Body",
	icon = "person-jumping",
	description = "Play any animation on your character: a preset, or your own asset id.",
	settings = {
		{ id = "animation", kind = "choice", label = "Clip", default = "None", options = OPTIONS, hint = "R15 clips. R6 characters ignore R15 animations." },
		{ id = "custom", kind = "text", label = "Custom asset id", default = "", placeholder = "123456789 or rbxassetid://…" },
		{ id = "playbackHeader", kind = "header", label = "Playback", default = false },
		{ id = "speed", kind = "slider", label = "Speed", default = 1, min = 0.25, max = 3, step = 0.05, suffix = "×" },
		{ id = "loop", kind = "toggle", label = "Loop", default = true },
		{ id = "priority", kind = "choice", label = "Priority", default = "Action", options = { "Action", "Movement", "Idle", "Core" } },
		{
			id = "play",
			kind = "action",
			label = "Play",
			default = false,
			run = function(self: any)
				if not self.enabled then
					self:SetEnabled(true)
				end
				if self.play then
					self.play()
				end
			end,
		},
		{
			id = "stop",
			kind = "action",
			label = "Stop",
			default = false,
			run = function(self: any)
				if self.stop then
					self.stop()
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		if self.track then
			local ok, playing = pcall(function()
				return self.track.IsPlaying
			end)
			if ok and playing then
				local custom = contentId(self:Get("custom"))
				return if custom then "Custom" else self:Get("animation")
			end
		end
		return nil
	end,
	enable = function(self: any, maid: any)
		local function resolve(): (string?, string)
			local custom = contentId(self:Get("custom"))
			if custom then
				return custom, "Custom"
			end
			local name = self:Get("animation")
			if name == "None" then
				return nil, "None"
			end
			local id = BY_NAME[name]
			if not id then
				return nil, name
			end
			return "rbxassetid://" .. id, name
		end

		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 5)
			if not humanoid then
				return
			end
			local found = humanoid:FindFirstChildOfClass("Animator")
			local animator: Animator
			if found then
				animator = found
			else
				animator = Instance.new("Animator")
				animator.Parent = humanoid
				life:Give(animator)
			end
			self.animator = animator

			local function stop(fade: number?)
				if self.track then
					pcall(function()
						(self.track :: AnimationTrack):Stop(fade or 0.15)
					end)
					self.track = nil
				end
				if self.anim then
					self.anim:Destroy()
					self.anim = nil
				end
			end

			local function play()
				stop()
				local id, label = resolve()
				if not id then
					return
				end
				local animation = Instance.new("Animation")
				animation.Name = "VeilAnimation"
				animation.AnimationId = id
				animation.Parent = character
				local ok, track = pcall(function()
					return animator:LoadAnimation(animation)
				end)
				if not ok or not track then
					animation:Destroy()
					Registry.notify("Animation", `Couldn't load {label}.`, "bad")
					return
				end
				self.anim = animation
				self.track = track
				track.Looped = self:Get("loop")
				track.Priority = priority(self:Get("priority"))
				local played = pcall(function()
					track:Play(0.15)
					track:AdjustSpeed(self:Get("speed"))
				end)
				if not played then
					stop(0)
					Registry.notify("Animation", `{label} didn't play here.`, "bad")
				end
			end

			self.play = play
			self.stop = function()
				stop()
			end
			life:Give(function()
				stop(0)
				self.track = nil
				self.anim = nil
				self.animator = nil
			end)
			if resolve() then
				task.defer(play)
			end
		end)

		maid:Give(function()
			-- The character maid cleans up first, using self.track/self.anim; leave those for its Stop.
			self.play = nil
			self.stop = nil
			self.animator = nil
		end)
	end,
	changed = function(self: any, id: any, value: any)
		if id == "animation" or id == "custom" then
			-- Picking a clip from the list clears the custom id (it wins otherwise, and the pick did nothing).
			if id == "animation" and value ~= "None" and self:Get("custom") ~= "" then
				self.values.custom = ""
				Registry.Changed:Fire(self, "setting", "custom")
			end
			if self.play then
				self.play()
			end
		elseif id == "speed" and self.track then
			pcall(function()
				(self.track :: AnimationTrack):AdjustSpeed(value)
			end)
		elseif id == "loop" and self.track then
			(self.track :: AnimationTrack).Looped = value == true
		elseif id == "priority" and self.track then
			(self.track :: AnimationTrack).Priority = priority(value)
		end
	end,
})
