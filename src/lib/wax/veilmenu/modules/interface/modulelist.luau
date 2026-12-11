--!strict
-- The list of what's on, at the edge of the screen: longest first, sliding in and out as modules change.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

local ROW = 22

return Registry.define({
	name = "Module List",
	category = "Settings",
	icon = "list-bulleted",
	persist = true,
	default = true,
	description = "Show what's on at the edge of the screen.",
	settings = {
		{ id = "side", kind = "choice", label = "Side", default = "Right", options = { "Right", "Left" } },
		{ id = "info", kind = "toggle", label = "Show details", default = true },
		{ id = "background", kind = "toggle", label = "Background", default = true },
		{ id = "bar", kind = "toggle", label = "Accent bar", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local holder = maid:Give(kit.new("Frame", {
			Name = "ModuleList",
			BackgroundTransparency = 1,
			Size = UDim2.new(0, 400, 1, 0),
			Parent = hud.screen,
		}))
		local rows: { [any]: any } = {}

		local function place()
			local right = self:Get("side") == "Right"
			holder.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
			holder.Position = if right then UDim2.new(1, -12, 0, 12) else UDim2.new(0, 12, 0, 60)
		end

		local function textFor(m: any): (string, string?)
			local info = if self:Get("info") then m:Info() else nil
			return m.name, info
		end

		local function makeRow(m: any): any
			local right = self:Get("side") == "Right"
			local frame = kit.new("Frame", {
				Name = m.name,
				AnchorPoint = Vector2.new(if right then 1 else 0, 0),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, ROW),
				BackgroundColor3 = Theme.bg,
				BackgroundTransparency = if self:Get("background") then 0.3 else 1,
				Parent = holder,
			})
			-- The text sits in its own row so the accent bar can hug the outer edge.
			local content = kit.new("Frame", {
				Name = "Content",
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, ROW),
				BackgroundTransparency = 1,
				Parent = frame,
			}, { kit.pad(if right then 9 else 12, if right then 12 else 9, 0, 0), kit.list(5, true, nil, Enum.VerticalAlignment.Center) })
			local name = kit.new("TextLabel", {
				LayoutOrder = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, ROW),
				TextSize = 13,
				FontFace = Theme.fonts.medium,
				Parent = content,
			})
			local info = kit.new("TextLabel", {
				LayoutOrder = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, ROW),
				TextSize = 12,
				TextColor3 = Theme.muted,
				FontFace = Theme.fonts.regular,
				Parent = content,
			})
			local bar = kit.new("Frame", {
				Name = "Bar",
				AnchorPoint = Vector2.new(if right then 1 else 0, 0),
				Position = UDim2.fromScale(if right then 1 else 0, 0),
				Size = UDim2.new(0, 2, 1, 0),
				Accent = "BackgroundColor3",
				Visible = self:Get("bar"),
				Parent = frame,
			})
			bar:SetAttribute("Bar", true)
			local row = { module = m, frame = frame, name = name, info = info, bar = bar, leaving = false, width = 0 }
			local function render()
				local n, extra = textFor(m)
				name.Text = n
				info.Text = extra or ""
				info.Visible = extra ~= nil and extra ~= ""
				row.width = kit.textWidth(n, 13) + (if info.Visible then kit.textWidth(info.Text, 12) + 5 else 0)
			end
			row.render = render
			render()
			-- Slide in from the edge, at the bottom of the list.
			local count = 0
			for _ in rows do
				count += 1
			end
			frame.Position = UDim2.new(if right then 1 else 0, if right then 60 else -60, 0, count * ROW)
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
				if math.abs(a.width - b.width) > 0.5 then
					return a.width > b.width
				end
				return a.module.name < b.module.name
			end)
			local edge = if self:Get("side") == "Right" then 1 else 0
			for i, row in list do
				local goal = UDim2.new(edge, 0, 0, (i - 1) * ROW)
				anim.to(row.frame, { Position = goal }, anim.slow())
				anim.fade(row.frame, true, anim.ease())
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
					local right = self:Get("side") == "Right"
					anim.fade(row.frame, false, anim.fast())
					anim.to(row.frame, { Position = row.frame.Position + UDim2.fromOffset(if right then 60 else -60, 0) }, anim.ease())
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

		local function rebuild()
			for m, row in rows do
				row.frame:Destroy()
				rows[m] = nil
			end
			place()
			sync()
		end
		self.rebuild = rebuild
		place()
		sync()
		maid:Give(Registry.Changed:Connect(function(_m, what)
			if what == "enabled" or what == "setting" then
				sync()
			end
		end))
		maid:Give(Theme.Changed:Connect(sync))
		-- Details that change by themselves (player counts, freecam speed).
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed >= 1 then
				elapsed = 0
				local before = {}
				for m, row in rows do
					before[m] = row.info.Text
					if not row.leaving then
						row.render()
					end
				end
				for m, row in rows do
					if before[m] ~= row.info.Text then
						layout()
						break
					end
				end
			end
		end))
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.rebuild then
			self.rebuild()
		end
	end,
})
