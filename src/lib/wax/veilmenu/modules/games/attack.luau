--!strict
-- Part Attack: send the loose parts at a player, swarming them, raining on them or slamming straight in.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

local settings: { any } = {
	{ id = "target", kind = "playerlist", label = "Target", default = "", buttons = {} },
	{ id = "mode", kind = "choice", label = "How", default = "Swarm", options = { "Swarm", "Rain", "Slam" } },
	{ id = "everyone", kind = "toggle", label = "Take turns on everyone", default = false, hint = "Moves to the next player every few seconds." },
}
for _, s in parts.settings({ limit = 60, pull = 20, collide = true }) do
	table.insert(settings, s)
end

return Registry.define({
	name = "Part Attack",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "lightning-bolt",
	description = "Throw the loose parts at someone: swarm them, rain on them or slam into them.",
	settings = settings,
	info = function(self: any): string?
		return if self.victim then self.victim else nil
	end,
	enable = function(self: any, maid: any)
		local turn, turnAt = 1, os.clock()
		local function victim(): Player?
			if self:Get("everyone") then
				local others = {}
				for _, p in Players:GetPlayers() do
					if p ~= util.player and util.alive(p) then
						table.insert(others, p)
					end
				end
				if #others == 0 then
					return nil
				end
				if os.clock() - turnAt > 4 then
					turn += 1
					turnAt = os.clock()
				end
				return others[(turn - 1) % #others + 1]
			end
			local name = self:Get("target")
			local p = if name ~= "" then Players:FindFirstChild(name) else nil
			return if p and p:IsA("Player") then p :: Player else nil
		end
		self.state = parts.run(self, maid, {
			place = function(i: number, _n: number, _part: BasePart, t: number): Vector3?
				local who = victim()
				local them = if who then util.root(who) else nil
				self.victim = if who then who.DisplayName else nil
				if not them then
					-- Nobody to hit: hover above you, ready.
					local root = util.root()
					if not root then
						return nil
					end
					local a = t + i * 2.39996
					return root.Position + Vector3.new(math.cos(a) * 8, 12 + (i % 5), math.sin(a) * 8)
				end
				local mode = self:Get("mode")
				local p = them.Position + them.AssemblyLinearVelocity * 0.12
				if mode == "Rain" then
					local seed = (i * 7.31) % 1
					local fall = 30 - ((t * 45 + i * 9) % 34)
					return p + Vector3.new(math.cos(i * 2.4) * 3 * seed, fall, math.sin(i * 2.4) * 3 * seed)
				elseif mode == "Slam" then
					local side = if (i + math.floor(t * 8)) % 2 == 0 then 1 else -1
					return p + Vector3.new(side * 0.8, 0, -side * 0.8)
				end
				local a = t * 6 + i * 2.39996
				local r = 2.5 + (i % 4) * 0.8
				return p + Vector3.new(math.cos(a) * r, math.sin(t * 3 + i) * 2, math.sin(a) * r)
			end,
		})
		maid:Give(function()
			self.state = nil
			self.victim = nil
		end)
	end,
})
