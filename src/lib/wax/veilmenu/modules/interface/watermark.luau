--!strict
-- A pill at the top of the screen: the ghost, "Veil Menu", and live FPS, ping and time.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Watermark",
	category = "Settings",
	icon = "tag",
	persist = true,
	default = true,
	description = "Veil Menu with your FPS, ping and the time.",
	settings = {
		{ id = "fps", kind = "toggle", label = "FPS", default = true },
		{ id = "ping", kind = "toggle", label = "Ping", default = true },
		{ id = "time", kind = "toggle", label = "Time", default = true },
		{ id = "where", kind = "choice", label = "Position", default = "Top", options = { "Top", "Bottom" } },
	} :: { any },
	enable = function(self: any, maid: any)
		local pill = maid:Give(kit.new("Frame", {
			Name = "Watermark",
			AnchorPoint = Vector2.new(0.5, 0),
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.12,
			Parent = hud.screen,
		}, { kit.round(), kit.stroke(), kit.pad(12, 14, 0, 0), kit.list(8, true, nil, Enum.VerticalAlignment.Center) }))
		kit.logo(pill, 14).LayoutOrder = 1
		kit.new("TextLabel", {
			LayoutOrder = 2,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			RichText = true,
			Text = `Veil <font color="#62647a">Menu</font>`,
			TextSize = 13,
			FontFace = Theme.fonts.bold,
			Parent = pill,
		})
		local stats = kit.new("TextLabel", {
			LayoutOrder = 3,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 30),
			RichText = true,
			Text = "",
			TextSize = 12,
			TextColor3 = Theme.muted,
			FontFace = Theme.fonts.mono,
			Parent = pill,
		})

		local function place(animate: boolean?)
			local top = self:Get("where") == "Top"
			local goal = if top then UDim2.new(0.5, 0, 0, 12) else UDim2.new(0.5, 0, 1, -42)
			if animate then
				anim.to(pill, { Position = goal }, anim.slow())
			else
				pill.Position = goal
			end
		end
		place()
		self.place = place
		-- Drop in from above.
		pill.Position -= UDim2.fromOffset(0, 40)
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
			local fps = math.floor(frames / elapsed + 0.5)
			frames, elapsed = 0, 0
			local parts = {}
			local dot = `<font color="#62647a">·</font>`
			if self:Get("fps") then
				table.insert(parts, `<font color="#e9e9f1">{fps}</font> fps`)
			end
			if self:Get("ping") then
				-- The server's ping stat, else the player's round trip; the web client reports -1 for the latter.
				local ok, ping = pcall(function()
					local stats = game:GetService("Stats") :: any
					return stats.Network.ServerStatsItem["Data Ping"]:GetValue()
				end)
				if not ok or type(ping) ~= "number" or ping <= 0 then
					ok, ping = pcall(function()
						return util.player:GetNetworkPing() * 2000
					end)
				end
				if ok and type(ping) == "number" and ping > 0 then
					table.insert(parts, `{math.floor(ping + 0.5)} ms`)
				end
			end
			if self:Get("time") then
				table.insert(parts, os.date("%H:%M") :: string)
			end
			stats.Text = if #parts > 0 then dot .. "  " .. table.concat(parts, "  " .. dot .. "  ") else ""
			stats.Visible = #parts > 0
		end))
	end,
	changed = function(self: any, id: any, _value: any)
		if id == "where" and self.place then
			self.place(true)
		end
	end,
})
