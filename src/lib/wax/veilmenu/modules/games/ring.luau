--!strict
-- Super Ring: the loose parts around you orbit you in rings (the classic Natural Disaster Survival part script).
-- With "Parts hit players" on, anyone who walks into the ring gets thrown.
local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

local settings: { any } = {
	{ id = "radius", kind = "slider", label = "Radius", default = 22, min = 6, max = 120, step = 1, suffix = " studs" },
	{ id = "height", kind = "slider", label = "Height", default = 2, min = -20, max = 60, step = 1, suffix = " studs" },
	{ id = "speed", kind = "slider", label = "Speed", default = 0.35, min = 0.05, max = 3, step = 0.05, suffix = " turns/s" },
	{ id = "rings", kind = "slider", label = "Rings", default = 1, min = 1, max = 6, step = 1 },
	{ id = "gap", kind = "slider", label = "Space between rings", default = 7, min = 2, max = 30, step = 1, suffix = " studs" },
	{ id = "direction", kind = "choice", label = "Direction", default = "Clockwise", options = { "Clockwise", "Anticlockwise", "Alternate" } },
	{ id = "wave", kind = "toggle", label = "Wave up and down", default = false },
}
for _, s in parts.settings({ limit = 80, pull = 10, collide = false }) do
	table.insert(settings, s)
end

return Registry.define({
	name = "Super Ring",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "circle-dashed",
	description = "Loose parts orbit you in rings. Turn on Parts hit players to throw anyone who walks in.",
	settings = settings,
	info = function(self: any): string?
		return if self.state then tostring(#self.state.parts) else nil
	end,
	enable = function(self: any, maid: any)
		self.state = parts.run(self, maid, {
			place = function(i: number, n: number, _part: BasePart, t: number): Vector3?
				local root = util.root()
				if not root then
					return nil
				end
				local rings = self:Get("rings")
				local per = math.max(1, math.ceil(n / rings))
				local ring = (i - 1) // per
				local j = (i - 1) % per
				local mode = self:Get("direction")
				local dir = if mode == "Anticlockwise" then -1 elseif mode == "Alternate" and ring % 2 == 1 then -1 else 1
				local angle = t * self:Get("speed") * math.pi * 2 * dir + j / per * math.pi * 2 + ring * 0.5
				local r = self:Get("radius") + ring * self:Get("gap")
				local y = self:Get("height") + (if self:Get("wave") then math.sin(t * 2 + j * 0.6) * 3 else 0)
				return root.Position + Vector3.new(math.cos(angle) * r, y, math.sin(angle) * r)
			end,
		})
		maid:Give(function()
			self.state = nil
		end)
	end,
})
