--!strict
-- The stats bar: Veil's logo, then FPS (with a small live graph), ping, players and the time, each with its icon,
-- in one pill split by hairlines.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

local SPOTS: { [string]: { any } } = {
	Top = { Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 12) },
	["Top left"] = { Vector2.new(0, 0), UDim2.new(0, 16, 0, 64) },
	Bottom = { Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -14) },
}
local BARS = 16

return Registry.define({
	name = "Watermark",
	category = "Settings",
	icon = "tag",
	persist = true,
	default = true,
	description = "A bar with your FPS, ping, players and the time.",
	settings = {
		{ id = "where", kind = "choice", label = "Position", default = "Top", options = { "Top", "Top left", "Bottom" } },
		{ id = "fps", kind = "toggle", label = "FPS", default = true },
		{ id = "graph", kind = "toggle", label = "FPS graph", default = true },
		{ id = "ping", kind = "toggle", label = "Ping", default = true },
		{ id = "players", kind = "toggle", label = "Players", default = false },
		{ id = "time", kind = "toggle", label = "Time", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local pill = maid:Give(kit.new("Frame", {
			Name = "StatsBar",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.12,
			Parent = hud.screen,
		}, { kit.corner(12), kit.stroke(), kit.pad(12, 4, 0, 0), kit.list(0, true, nil, Enum.VerticalAlignment.Center) }))

		-- Brand.
		local brand = kit.new("Frame", {
			LayoutOrder = 0,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			BackgroundTransparency = 1,
			Parent = pill,
		}, { kit.pad(0, 12, 0, 0), kit.list(7, true, nil, Enum.VerticalAlignment.Center) })
		kit.logo(brand, 16).LayoutOrder = 1
		kit.new("TextLabel", {
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 34),
			Text = "Veil",
			TextSize = 13,
			FontFace = Theme.fonts.bold,
			Parent = brand,
		})

		-- A segment: hairline, icon, value, unit.
		-- `chars`: the most characters the value shows; its slot is that wide (monospace), so the bar never
		-- changes size as numbers tick over.
		local function segment(order: number, icon: string, unit: string, chars: number): any
			local holder = kit.new("Frame", {
				LayoutOrder = order,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 34),
				BackgroundTransparency = 1,
				Parent = pill,
			}, { kit.list(0, true, nil, Enum.VerticalAlignment.Center) })
			kit.new("Frame", {
				LayoutOrder = 0,
				Size = UDim2.fromOffset(1, 14),
				BackgroundColor3 = Theme.line,
				BackgroundTransparency = 0.88,
				Parent = holder,
			})
			local body = kit.new("Frame", {
				LayoutOrder = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 34),
				BackgroundTransparency = 1,
				Parent = holder,
			}, { kit.pad(11, 11, 0, 0), kit.list(5, true, nil, Enum.VerticalAlignment.Center) })
			kit.icon(body, icon, 15, Theme.faint).LayoutOrder = 1
			local value = kit.new("TextLabel", {
				LayoutOrder = 2,
				Size = UDim2.fromOffset(math.ceil(chars * 7.6), 34),
				Text = "",
				TextSize = 12.5,
				FontFace = Theme.fonts.mono,
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = body,
			})
			local unitLabel = kit.new("TextLabel", {
				LayoutOrder = 3,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 34),
				Text = unit,
				TextSize = 11,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.regular,
				Parent = body,
			})
			return { holder = holder, body = body, value = value, unit = unitLabel }
		end

		local fps = segment(1, "speedometer", "fps", 3)
		-- The graph: the last few seconds of FPS as thin bars.
		local graph = kit.new("Frame", {
			LayoutOrder = 4,
			Size = UDim2.fromOffset(BARS * 3, 14),
			BackgroundTransparency = 1,
			Parent = fps.body,
		})
		local bars: { Frame } = {}
		for i = 1, BARS do
			bars[i] = kit.new("Frame", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, (i - 1) * 3, 1, 0),
				Size = UDim2.new(0, 2, 0, 1),
				BackgroundColor3 = Theme.text,
				BackgroundTransparency = 0.5,
				Parent = graph,
			}, { kit.corner(1) })
		end
		local history: { number } = {}
		local ping = segment(2, "wifi-signal-good", "ms", 4)
		local players = segment(3, "two-people", "", 5)
		local clock = segment(4, "clock", "", 5)

		local function place(animate: boolean?)
			local spot = SPOTS[self:Get("where")] or SPOTS.Top
			pill.AnchorPoint = spot[1]
			if animate then
				anim.to(pill, { Position = spot[2] }, anim.slow())
			else
				pill.Position = spot[2]
			end
		end
		local function shown()
			fps.holder.Visible = self:Get("fps")
			graph.Visible = self:Get("graph")
			ping.holder.Visible = self:Get("ping")
			players.holder.Visible = self:Get("players")
			clock.holder.Visible = self:Get("time")
		end
		self.place = place
		self.shown = shown
		place()
		shown()

		-- Drop in from above.
		pill.Position -= UDim2.fromOffset(0, 30)
		anim.hide(pill)
		anim.fade(pill, true, anim.slow())
		place(true)

		local frames, elapsed = 0, 0
		maid:Give(RunService.RenderStepped:Connect(function(dt: number)
			frames += 1
			elapsed += dt
			if elapsed < 0.5 then
				return
			end
			local rate = math.floor(frames / elapsed + 0.5)
			frames, elapsed = 0, 0
			fps.value.Text = tostring(math.min(rate, 999))
			-- Low frame rates read dimmer, so a drop catches the eye without colour.
			fps.value.TextColor3 = if rate >= 45 then Theme.text elseif rate >= 25 then Theme.muted else Theme.faint
			table.insert(history, rate)
			if #history > BARS then
				table.remove(history, 1)
			end
			local top = 60
			for _, v in history do
				top = math.max(top, v)
			end
			for i, bar in bars do
				local v = history[i - (BARS - #history)]
				local h = if v then math.max(1, math.floor(v / top * 14 + 0.5)) else 1
				anim.to(bar, { Size = UDim2.new(0, 2, 0, h), BackgroundTransparency = if v then 0.15 + (1 - i / BARS) * 0.6 else 0.85 }, anim.fast())
			end
			local ok, ms = pcall(function()
				local stats = game:GetService("Stats") :: any
				return stats.Network.ServerStatsItem["Data Ping"]:GetValue()
			end)
			if not ok or type(ms) ~= "number" or ms <= 0 then
				ok, ms = pcall(function()
					return util.player:GetNetworkPing() * 2000
				end)
			end
			ping.value.Text = if ok and type(ms) == "number" and ms > 0 then tostring(math.min(math.floor(ms + 0.5), 9999)) else "–"
			players.value.Text = `{#Players:GetPlayers()}/{Players.MaxPlayers}`
			clock.value.Text = os.date("%H:%M") :: string
		end))
	end,
	changed = function(self: any, id: any, _value: any)
		if id == "where" and self.place then
			self.place(true)
		elseif self.shown then
			self.shown()
		end
	end,
})
