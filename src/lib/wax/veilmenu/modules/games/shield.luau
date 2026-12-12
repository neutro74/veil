--!strict
-- Part Shield: loose parts spread evenly over a turning sphere around you.
local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

local settings: { any } = {
	{ id = "size", kind = "slider", label = "Size", default = 10, min = 5, max = 50, step = 1, suffix = " studs" },
	{ id = "speed", kind = "slider", label = "Turning", default = 0.25, min = 0, max = 3, step = 0.05, suffix = " turns/s" },
	{ id = "shape", kind = "choice", label = "Shape", default = "Sphere", options = { "Sphere", "Dome", "Wall" } },
}
for _, s in parts.settings({ limit = 90, pull = 12, collide = true }) do
	table.insert(settings, s)
end

return Registry.define({
	name = "Part Shield",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "shield-check",
	description = "Loose parts form a turning sphere, dome or wall around you that blocks and throws.",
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
				local size = self:Get("size")
				local shape = self:Get("shape")
				if shape == "Wall" then
					-- A flat grid between you and where you're looking.
					local cols = math.max(1, math.ceil(math.sqrt(n)))
					local x = ((i - 1) % cols) - (cols - 1) / 2
					local y = ((i - 1) // cols) - (cols - 1) / 2
					local look = util.camera().CFrame
					local flat = CFrame.lookAt(root.Position, root.Position + Vector3.new(look.LookVector.X, 0, look.LookVector.Z))
					return (flat * CFrame.new(x * size / cols * 2, y * size / cols * 2 + 2, -size)).Position
				end
				-- Fibonacci sphere: even spacing for any count.
				local k = (i - 0.5) / n
				local yy = 1 - 2 * k
				if shape == "Dome" then
					yy = 1 - k
				end
				local r = math.sqrt(math.max(0, 1 - yy * yy))
				local phi = i * 2.39996 + t * self:Get("speed") * math.pi * 2
				return root.Position + Vector3.new(math.cos(phi) * r, yy, math.sin(phi) * r) * size
			end,
		})
		maid:Give(function()
			self.state = nil
		end)
	end,
})
