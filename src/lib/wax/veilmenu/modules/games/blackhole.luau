--!strict
-- Black Hole: loose parts swirl around a point in tight, tilted orbits. Put it at your mouse (click to move it),
-- in front of you or above you.
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local parts = require("../../core/parts")
local util = require("../../core/util")

local settings: { any } = {
	{ id = "where", kind = "choice", label = "Where", default = "Click to place", options = { "Click to place", "Follow the mouse", "In front of you", "Above you" } },
	{ id = "size", kind = "slider", label = "Size", default = 8, min = 2, max = 40, step = 1, suffix = " studs" },
	{ id = "speed", kind = "slider", label = "Spin", default = 1.2, min = 0.1, max = 5, step = 0.1, suffix = " turns/s" },
}
for _, s in parts.settings({ limit = 120, pull = 14, collide = true }) do
	table.insert(settings, s)
end

return Registry.define({
	name = "Black Hole",
	category = "Games",
	game = "Natural Disaster Survival",
	games = { 189707 },
	anywhere = true,
	icon = "circle-line-target-cursor",
	description = "Loose parts swirl around one point: at your mouse, in front of you or overhead.",
	settings = settings,
	info = function(self: any): string?
		return if self.state then tostring(#self.state.parts) else nil
	end,
	enable = function(self: any, maid: any)
		local placed: Vector3? = nil
		local hit = util.mouseHit()
		if hit then
			placed = hit.Position + Vector3.new(0, self:Get("size") + 2, 0)
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 or self:Get("where") ~= "Click to place" then
				return
			end
			local at = util.mouseHit()
			if at then
				placed = at.Position + Vector3.new(0, self:Get("size") + 2, 0)
			end
		end))
		local function centre(): Vector3?
			local root = util.root()
			if not root then
				return nil
			end
			local where = self:Get("where")
			if where == "Follow the mouse" then
				local at = util.mouseHit()
				return if at then at.Position + Vector3.new(0, self:Get("size") + 2, 0) else placed
			elseif where == "In front of you" then
				local look = util.camera().CFrame.LookVector
				return root.Position + look * (self:Get("size") * 2 + 12)
			elseif where == "Above you" then
				return root.Position + Vector3.new(0, self:Get("size") * 2 + 14, 0)
			end
			return placed or root.Position + Vector3.new(0, 20, 0)
		end
		self.state = parts.run(self, maid, {
			place = function(i: number, _n: number, _part: BasePart, t: number): Vector3?
				local c = centre()
				if not c then
					return nil
				end
				local r = self:Get("size") * (0.35 + 0.65 * ((i * 0.618034) % 1))
				local tilt = CFrame.Angles((i % 9) / 9 * math.pi, i * 2.39996, 0)
				local angle = t * self:Get("speed") * math.pi * 2 * (1 + (i % 3) * 0.25) + i
				return c + (tilt * Vector3.new(math.cos(angle) * r, 0, math.sin(angle) * r))
			end,
		})
		maid:Give(function()
			self.state = nil
		end)
	end,
})
