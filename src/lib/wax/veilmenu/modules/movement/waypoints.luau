--!strict
-- Five places to come back to, per game, with markers in the world.
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local SLOTS = { "1", "2", "3", "4", "5" }
local place = tostring(game.PlaceId)

local markers: { [string]: Instance } = {}

local function saved(self: any): { [string]: { number } }
	local all = self.data
	all[place] = all[place] or {}
	return all[place]
end

local function drawMarkers(self: any)
	for _, marker in markers do
		marker:Destroy()
	end
	table.clear(markers)
	if not self:Get("markers") or not hud.world then
		return
	end
	for slot, p in saved(self) do
		local anchor = util.anchor(Vector3.new(p[1], p[2], p[3]))
		local tag = kit.new("BillboardGui", {
			Adornee = anchor,
			AlwaysOnTop = true,
			Size = UDim2.fromOffset(28, 28),
			LightInfluence = 0,
			Parent = hud.world,
		})
		kit.new("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.15,
			Text = slot,
			TextSize = 13,
			FontFace = Theme.fonts.bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Accent = "TextColor3",
			Parent = tag,
		}, { kit.round(), kit.stroke(0.4, Theme.accent, 1.5) })
		tag.Destroying:Connect(function()
			anchor:Destroy()
		end)
		markers[slot] = tag
	end
end

local Waypoints
Waypoints = Registry.define({
	name = "Waypoints",
	category = "Movement",
	group = "Getting around",
	icon = "location-pin-map",
	toggleable = false,
	description = "Save up to five spots in this game and jump back to them.",
	settings = {
		{ id = "slot", kind = "choice", label = "Slot", default = "1", options = SLOTS },
		{
			id = "save",
			kind = "action",
			label = "Save here",
			default = false,
			run = function(self: any)
				local root = util.root()
				if not root then
					return
				end
				local p = root.Position
				saved(self)[self:Get("slot")] = { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, math.floor(p.Z * 10) / 10 }
				Registry.Changed:Fire(self, "data")
				drawMarkers(self)
				Registry.notify("Waypoint " .. self:Get("slot"), "Saved where you're standing.", "good")
			end,
		},
		{
			id = "go",
			kind = "action",
			label = "Go",
			default = false,
			run = function(self: any)
				local p = saved(self)[self:Get("slot")]
				if not p then
					Registry.notify("Waypoint " .. self:Get("slot"), "Nothing saved in this slot yet.", "bad")
					return
				end
				util.teleport(Vector3.new(p[1], p[2], p[3]))
			end,
		},
		{
			id = "clear",
			kind = "action",
			label = "Clear",
			default = false,
			run = function(self: any)
				saved(self)[self:Get("slot")] = nil
				Registry.Changed:Fire(self, "data")
				drawMarkers(self)
			end,
		},
		{ id = "markers", kind = "toggle", label = "Show markers", default = true },
	} :: { any },
	info = function(self: any)
		local n = 0
		for _ in saved(self) do
			n += 1
		end
		return tostring(n)
	end,
	enable = function(self: any, maid: any)
		drawMarkers(self)
		maid:Give(function()
			for _, marker in markers do
				marker:Destroy()
			end
			table.clear(markers)
		end)
	end,
	changed = function(self: any, id: any, _value: any)
		if id == "markers" then
			drawMarkers(self)
		end
	end,
})

return Waypoints
