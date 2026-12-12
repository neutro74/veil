--!strict
-- Disasters (Natural Disaster Survival): the game tags every character with the round's disaster (a
-- "SurvivalTag" value) as the round starts, before anything happens on screen. This reads it to warn you, and
-- can win the round for you by waiting it out on a platform high above the map. It also clears the weather.
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

-- What usually helps.
local ADVICE = {
	["Flash Flood"] = "Get high up.",
	Avalanche = "Get high up, on the side away from the slope.",
	Tsunami = "Get to the top of the tallest building.",
	Earthquake = "Get out of buildings.",
	Tornado = "Stay low and away from it.",
	Sandstorm = "Get inside; it pushes you around.",
	Blizzard = "Get inside.",
	Fire = "Keep away from anything burning.",
	["Acid Rain"] = "Get under a roof.",
	["Deadly Virus"] = "Keep away from everyone.",
	Meteor = "Keep moving; stay out of the open.",
	["Meteor Shower"] = "Keep moving; stay out of the open.",
	Volcano = "Get high up and away from the lava.",
	Thunderstorm = "Stay inside and away from tall things.",
}

return Registry.define({
	name = "Disasters",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	icon = "cloud",
	description = "Know the disaster before it starts, win rounds from a platform above the map, and clear the weather.",
	settings = {
		{ id = "alert", kind = "toggle", label = "Warn me what's coming", default = true, hint = "As soon as the round starts, with what usually helps." },
		{ id = "sky", kind = "toggle", label = "Auto win: wait above the map", default = false, hint = "When a round starts you're put on a platform high above the map (only you see it), and back down when it ends." },
		{ id = "height", kind = "slider", label = "Platform height", default = 220, min = 80, max = 600, step = 20, suffix = " studs" },
		{ id = "weather", kind = "toggle", label = "Clear the weather", default = true, hint = "No fog, haze, blizzard whiteout or sandstorm on your screen." },
		{ id = "chat", kind = "toggle", label = "Tell the server in chat", default = false },
		{ id = "heal", kind = "toggle", label = "Respawn to heal after a round", default = false, hint = "If you finished a round hurt, you respawn at full health before the next one." },
		{
			id = "up",
			kind = "action",
			label = "Go up now",
			icon = "arrow-up-from-line",
			default = false,
			run = function(self: any)
				if self.lift then
					self.lift(true)
				end
			end,
		},
		{
			id = "down",
			kind = "action",
			label = "Come down",
			icon = "arrow-down-to-line",
			default = false,
			run = function(self: any)
				if self.lift then
					self.lift(false)
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return self.disaster
	end,
	enable = function(self: any, maid: any)
		-- The platform: a part only you have (the server never sees it, but you stand on it).
		local platform: Part? = nil
		local back: CFrame? = nil
		local function lift(up: boolean)
			local root = util.root()
			if not root then
				return
			end
			if up then
				back = back or root.CFrame
				if not platform then
					local p = Instance.new("Part")
					p.Name = "VeilSkyPlatform"
					p.Anchored = true
					p.Size = Vector3.new(24, 1, 24)
					p.Material = Enum.Material.SmoothPlastic
					p.Color = Color3.fromRGB(40, 42, 54)
					p.Transparency = 0.35
					p.Parent = workspace
					platform = p
				end
				local at = root.Position + Vector3.new(0, self:Get("height"), 0)
				;(platform :: Part).CFrame = CFrame.new(at)
				util.teleport(at + Vector3.new(0, 4, 0))
			else
				if back then
					util.teleport(back)
					back = nil
				end
				if platform then
					platform:Destroy()
					platform = nil
				end
			end
		end
		self.lift = lift
		maid:Give(function()
			lift(false)
			self.lift = nil
			self.disaster = nil
		end)

		util.onCharacter(maid, function(character, life)
			local function seen(child: Instance)
				if child.Name ~= "SurvivalTag" or not child:IsA("StringValue") then
					return
				end
				local value = (child :: StringValue).Value
				self.disaster = value
				if self:Get("alert") then
					Registry.notify(value, ADVICE[value] or "Survive it.", "good")
				end
				if self:Get("chat") then
					pcall(function()
						(game:GetService("TextChatService") :: any).TextChannels.RBXGeneral:SendAsync(`{value}! {ADVICE[value] or ""}`)
					end)
				end
				if self:Get("sky") then
					task.delay(0.5, lift, true)
				end
				life:Give(child.AncestryChanged:Connect(function(_, parent)
					if not parent then
						self.disaster = nil
						if self:Get("sky") then
							lift(false)
						end
						local h = util.humanoid()
						if self:Get("heal") and h and h.Health > 0 and h.Health < h.MaxHealth - 1 then
							h.Health = 0
						end
					end
				end))
			end
			for _, child in character:GetChildren() do
				seen(child)
			end
			life:Give(character.ChildAdded:Connect(seen))
		end)

		local fogEnd = Lighting.FogEnd
		local atmospheres: { [Atmosphere]: number } = {}
		maid:Give(RunService.Heartbeat:Connect(function()
			if not self:Get("weather") then
				return
			end
			if Lighting.FogEnd < 100000 then
				Lighting.FogEnd = 100000
			end
			-- The blizzard and sandstorm effects are screens over your view.
			local gui = util.player:FindFirstChildOfClass("PlayerGui")
			for _, name in { "BlizzardGui", "SandStormGui" } do
				local screen = gui and gui:FindFirstChild(name)
				if screen and screen:IsA("ScreenGui") then
					(screen :: ScreenGui).Enabled = false
				end
			end
			for _, child in Lighting:GetChildren() do
				if child:IsA("Atmosphere") then
					local a = child :: Atmosphere
					if atmospheres[a] == nil then
						atmospheres[a] = a.Density
					end
					a.Density = 0
				end
			end
		end))
		maid:Give(function()
			Lighting.FogEnd = fogEnd
			for a, density in atmospheres do
				if a.Parent then
					a.Density = density
				end
			end
		end)
	end,
})
