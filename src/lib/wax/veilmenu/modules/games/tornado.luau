--!strict
-- Tornado: the loose parts spiral up around you, tight at the bottom and wide at the top.
local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

local settings: { any } = {
	{ id = "height", kind = "slider", label = "Height", default = 70, min = 15, max = 250, step = 5, suffix = " studs" },
	{ id = "bottom", kind = "slider", label = "Width at the bottom", default = 5, min = 2, max = 40, step = 1, suffix = " studs" },
	{ id = "top", kind = "slider", label = "Width at the top", default = 34, min = 5, max = 120, step = 1, suffix = " studs" },
	{ id = "speed", kind = "slider", label = "Speed", default = 0.9, min = 0.1, max = 4, step = 0.1, suffix = " turns/s" },
	{ id = "where", kind = "choice", label = "Centre", default = "You", options = { "You", "In front of you" } },
}
for _, s in parts.settings({ limit = 120, pull = 9, collide = true }) do
	table.insert(settings, s)
end

return Registry.define({
	name = "Tornado",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "arrow-spin-clockwise",
	description = "A spinning column of loose parts around you that throws anyone it catches.",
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
				local base = root.Position - Vector3.new(0, 3, 0)
				if self:Get("where") == "In front of you" then
					local look = util.camera().CFrame.LookVector
					base += Vector3.new(look.X, 0, look.Z).Unit * (self:Get("top") + 10)
				end
				local f = i / math.max(n, 1)
				local h = f * self:Get("height")
				local r = self:Get("bottom") + (self:Get("top") - self:Get("bottom")) * f
				-- Lower parts turn faster, like a real funnel.
				local angle = t * self:Get("speed") * math.pi * 2 * (1.6 - f) + i * 2.39996
				return base + Vector3.new(math.cos(angle) * r, h, math.sin(angle) * r)
			end,
		})
		maid:Give(function()
			self.state = nil
		end)
	end,
})
