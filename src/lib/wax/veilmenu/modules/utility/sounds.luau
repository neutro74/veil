--!strict
-- Sounds, from Infinite Yield 6.5 (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): mute other players' boomboxes
-- ("muteboombox"), stop every sound ("stopsounds") and list what's playing with its id ("audiologger").
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local env = require("../../core/env")

local function playing(): { Sound }
	local out = {}
	for _, object in game:GetDescendants() do
		if object:IsA("Sound") and (object :: Sound).IsPlaying then
			table.insert(out, object :: Sound)
		end
	end
	return out
end

return Registry.define({
	name = "Sounds",
	category = "Utility",
	group = "Game",
	icon = "bell",
	description = "Mute boomboxes, stop every sound, and see what's playing.",
	settings = {
		{ id = "boombox", kind = "toggle", label = "Mute other players' boomboxes", default = true },
		{
			id = "stop",
			kind = "action",
			label = "Stop all sounds",
			icon = "stop-small",
			default = false,
			run = function()
				for _, sound in playing() do
					sound:Stop()
				end
			end,
		},
		{
			id = "log",
			kind = "action",
			label = "What's playing",
			icon = "list-bulleted",
			default = false,
			run = function()
				local found = playing()
				if #found == 0 then
					Registry.notify("Sounds", "Nothing is playing.")
					return
				end
				local lines = {}
				for i, sound in found do
					if i > 6 then
						break
					end
					table.insert(lines, `{sound.Name} {(sound.SoundId:match("%d+") or "?")}`)
				end
				local clip = env.get("setclipboard")
				if type(clip) == "function" then
					pcall(clip, table.concat(lines, "\n"))
				end
				Registry.notify(`{#found} playing`, table.concat(lines, " · "))
				print("[Veil Menu] sounds playing:\n" .. table.concat(lines, "\n"))
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local muted: { [Sound]: number } = {}
		local function consider(object: Instance)
			if not self:Get("boombox") or not object:IsA("Sound") then
				return
			end
			local tool = object:FindFirstAncestorOfClass("Tool")
			local model = object:FindFirstAncestorOfClass("Model")
			local owner = if model then Players:GetPlayerFromCharacter(model) else nil
			local backpackOwner = if tool and tool.Parent and tool.Parent:IsA("Backpack") then tool.Parent.Parent else nil
			if (tool or owner) and owner ~= Players.LocalPlayer and backpackOwner ~= Players.LocalPlayer then
				local sound = object :: Sound
				if muted[sound] == nil then
					muted[sound] = sound.Volume
				end
				sound.Volume = 0
			end
		end
		for _, object in game:GetService("Workspace"):GetDescendants() do
			consider(object)
		end
		maid:Give(workspace.DescendantAdded:Connect(consider))
		maid:Give(function()
			for sound, volume in muted do
				if sound.Parent then
					sound.Volume = volume
				end
			end
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		task.defer(function()
			if self.enabled then
				self:SetEnabled(false, true)
				self:SetEnabled(true, true)
			end
		end)
	end,
})
