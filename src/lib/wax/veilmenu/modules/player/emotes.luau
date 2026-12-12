--!strict
-- Emotes: play Roblox's emotes and dances anywhere (everyone sees them), with keys for your favourites.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local EMOTES = { "wave", "point", "cheer", "laugh", "dance", "dance2", "dance3" }

local function play(name: string)
	local character = util.character()
	local animate = character and character:FindFirstChild("Animate")
	local fn = animate and animate:FindFirstChild("PlayEmote")
	if fn and fn:IsA("BindableFunction") then
		local ok = pcall(function()
			(fn :: BindableFunction):Invoke(name)
		end)
		if ok then
			return
		end
	end
	local humanoid = util.humanoid()
	if humanoid then
		pcall(function()
			(humanoid :: any):PlayEmote(name)
		end)
	end
end

local settings: { any } = {
	{ id = "emote", kind = "choice", label = "Emote", default = "dance", options = EMOTES },
	{
		id = "play",
		kind = "action",
		label = "Play it",
		icon = "play-small",
		default = false,
		run = function(self: any)
			play(self:Get("emote"))
		end,
	},
	{ id = "loop", kind = "toggle", label = "Keep playing", default = false },
	{ id = "keysHeader", kind = "header", label = "Keys", default = false },
	{ id = "k1", kind = "key", label = "Dance", default = "None" },
	{ id = "k2", kind = "key", label = "Wave", default = "None" },
	{ id = "k3", kind = "key", label = "Laugh", default = "None" },
}

return Registry.define({
	name = "Emotes",
	category = "Character",
	group = "Body",
	icon = "square-face-waving-hand",
	toggleable = true,
	description = "Dance, wave, laugh and cheer anywhere; everyone sees it. Keys for your favourites.",
	settings = settings,
	enable = function(self: any, maid: any)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() then
				return
			end
			local n = input.KeyCode.Name
			if n == self:Get("k1") then
				play("dance")
			elseif n == self:Get("k2") then
				play("wave")
			elseif n == self:Get("k3") then
				play("laugh")
			end
		end))
		task.spawn(function()
			while self.enabled and self.maid == maid do
				if self:Get("loop") then
					local h = util.humanoid()
					if h and h.MoveDirection.Magnitude < 0.1 then
						play(self:Get("emote"))
					end
				end
				task.wait(4)
			end
		end)
	end,
})
