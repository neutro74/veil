--!strict
-- What's on: one panel at the edge of the screen with a small header and a row per module (its icon, name and a
-- live detail). Rows slide in and out; the panel grows and shrinks around them, and hides when nothing is on.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

local ROW = 24
local HEAD = 26
local PAD = 10

return Registry.define({
	name = "Module List",
	category = "Settings",
	icon = "list-bulleted",
	persist = true,
	default = true,
	description = "A panel at the edge of the screen showing what's on.",
	settings = {
		{ id = "side", kind = "choice", label = "Side", default = "Right", options = { "Right", "Left" } },
		{ id = "info", kind = "toggle", label = "Show details", default = true },
		{ id = "icons", kind = "toggle", label = "Show icons", default = true },
		{ id = "header", kind = "toggle", label = "Header", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = maid:Give(kit.new("Frame", {
			Name = "ActiveModules",
			Size = UDim2.fromOffset(160, HEAD),
			BackgroundColor3 = Theme.bg,
			BackgroundTransparency = 0.12,
			ClipsDescendants = true,
			Visible = false,
			Parent = hud.screen,
		}, { kit.corner(12), kit.stroke() }))
		local header = kit.new("Frame", {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, HEAD),
			Parent = panel,
		})
		kit.new("TextLabel", {
			Position = UDim2.fromOffset(PAD + 2, 4),
			Size = UDim2.new(1, -PAD * 2, 0, HEAD - 4),
			Text = "On",
			TextSize = 12,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.semibold,
			Parent = header,
		})
		local count = kit.new("TextLabel", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -PAD - 2, 0, 4),
			Size = UDim2.new(0, 40, 0, HEAD - 4),
			Text = "0",
			TextSize = 10.5,
			TextColor3 = Theme.faint,
			FontFace = Theme.fonts.mono,
			TextXAlignment = Enum.TextXAlignment.Right,
			Parent = header,
		})

		local rows: { [any]: any } = {}
		local shown = false

		local function top(): number
			return if self:Get("header") then HEAD else PAD - 4
		end

		local function place()
			local right = self:Get("side") == "Right"
			panel.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
			-- Below the top strip where Roblox and most games put their own bars.
			panel.Position = if right then UDim2.new(1, -12, 0, 60) else UDim2.new(0, 16, 0, 64)
			header.Visible = self:Get("header")
		end

		local function makeRow(m: any): any
			local frame = kit.new("Frame", {
				Name = m.name,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, ROW),
				Position = UDim2.fromOffset(16, top() + 4),
				Parent = panel,
			})
			local icon = kit.icon(frame, m.icon or "cube", 15, Theme.muted)
			icon.AnchorPoint = Vector2.new(0, 0.5)
			icon.Position = UDim2.new(0, PAD, 0.5, 0)
			local name = kit.new("TextLabel", {
				Name = "Name",
				Size = UDim2.new(1, 0, 1, 0),
				Text = m.name,
				TextSize = 13,
				FontFace = Theme.fonts.medium,
				Parent = frame,
			})
			local info = kit.new("TextLabel", {
				Name = "Info",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -PAD, 0, 0),
				Size = UDim2.new(0, 80, 1, 0),
				TextSize = 11.5,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.mono,
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = frame,
			})
			local row = { module = m, frame = frame, icon = icon, name = name, info = info, leaving = false, width = 0 }
			function row.render()
				local detail = if self:Get("info") then m:Info() else nil
				info.Text = detail or ""
				info.Visible = detail ~= nil and detail ~= ""
				icon.Visible = self:Get("icons")
				local left = if self:Get("icons") then PAD + 22 else PAD + 2
				name.Position = UDim2.fromOffset(left, 0)
				local nameWidth = kit.textWidth(m.name, 13)
				local infoWidth = if info.Visible then kit.textWidth(info.Text, 11.5) + 14 else 0
				row.width = left + nameWidth + infoWidth + PAD + 2
			end
			row.render()
			anim.hide(frame)
			return row
		end

		local function layout()
			local list = {}
			for _, row in rows do
				if not row.leaving then
					table.insert(list, row)
				end
			end
			table.sort(list, function(a, b)
				return a.module.name < b.module.name
			end)
			count.Text = tostring(#list)
			if #list == 0 then
				if shown then
					shown = false
					anim.fade(panel, false, anim.ease())
					task.delay(0.26, function()
						if not shown then
							panel.Visible = false
						end
					end)
				end
				return
			end
			local width = 150
			for _, row in list do
				width = math.max(width, row.width)
			end
			local height = top() + #list * ROW + 6
			if not shown then
				shown = true
				panel.Visible = true
				panel.Size = UDim2.fromOffset(width, height)
				anim.hide(panel)
				anim.fade(panel, true, anim.ease())
				for _, row in list do
					row.faded = false
				end
			elseif panel.Size ~= UDim2.fromOffset(width, height) then
				anim.to(panel, { Size = UDim2.fromOffset(width, height) }, anim.slow())
			end
			for i, row in list do
				local goal = UDim2.fromOffset(0, top() + (i - 1) * ROW)
				if row.goal ~= goal then
					row.goal = goal
					anim.to(row.frame, { Position = goal }, anim.slow())
				end
				-- Only new rows fade in; the rest are already showing.
				if not row.faded then
					row.faded = true
					anim.fade(row.frame, true, anim.ease())
				end
			end
		end

		local function sync()
			for _, m in Registry.modules do
				local wanted = m.enabled and m.toggleable and m.category ~= "Settings"
				local row = rows[m]
				if wanted and (not row or row.leaving) then
					if row then
						row.frame:Destroy()
					end
					rows[m] = makeRow(m)
				elseif not wanted and row and not row.leaving then
					row.leaving = true
					anim.fade(row.frame, false, anim.fast())
					anim.to(row.frame, { Position = row.frame.Position + UDim2.fromOffset(16, 0) }, anim.ease())
					task.delay(0.25, function()
						if rows[m] == row then
							rows[m] = nil
						end
						row.frame:Destroy()
					end)
				elseif row and not row.leaving then
					row.render()
				end
			end
			layout()
		end

		self.refresh = function()
			place()
			for _, row in rows do
				row.render()
			end
			layout()
		end
		place()
		sync()
		-- Dragging a slider changes a setting every frame: sync once, a moment after the burst.
		local queued = false
		maid:Give(Registry.Changed:Connect(function(_m, what)
			if what == "enabled" then
				sync()
			elseif what == "setting" and not queued then
				queued = true
				task.delay(0.15, function()
					queued = false
					if self.enabled then
						sync()
					end
				end)
			end
		end))
		-- Details that change by themselves (player counts, freecam speed).
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 1 then
				return
			end
			elapsed = 0
			local changed = false
			for _, row in rows do
				if not row.leaving then
					local before = row.info.Text
					row.render()
					changed = changed or row.info.Text ~= before
				end
			end
			if changed then
				layout()
			end
		end))
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.refresh then
			self.refresh()
		end
	end,
})
