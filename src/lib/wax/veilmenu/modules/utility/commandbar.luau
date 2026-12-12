--!nonstrict
-- Command Bar: press ; and type, like Infinite Yield. Any module by name toggles it ("fly", "esp"); a module and
-- a number sets its main slider and turns it on ("speed 80"); plus goto, fling, view, unview, tp, ws, jp,
-- rejoin, reset. Suggestions appear as you type; Tab completes.
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

local function findPlayer(text: string): Player?
	text = text:lower()
	if text == "me" then
		return util.player
	end
	for _, p in Players:GetPlayers() do
		if p.Name:lower():sub(1, #text) == text or p.DisplayName:lower():sub(1, #text) == text then
			return p
		end
	end
	return nil
end

-- Several at once: all, others, random, nearest, farthest; otherwise one by name.
local function findPlayers(text: string): { Player }
	text = text:lower()
	local others = {}
	for _, p in Players:GetPlayers() do
		if p ~= util.player then
			table.insert(others, p)
		end
	end
	local me = util.root()
	local function byDistance(far: boolean): { Player }
		local best, bestD = nil, if far then -1 else math.huge
		for _, p in others do
			local r = util.root(p)
			if r and me then
				local d = (r.Position - me.Position).Magnitude
				if (far and d > bestD) or (not far and d < bestD) then
					best, bestD = p, d
				end
			end
		end
		return if best then { best } else {}
	end
	if text == "all" or text == "others" then
		return others
	elseif text == "random" then
		return if #others > 0 then { others[math.random(1, #others)] } else {}
	elseif text == "nearest" or text == "closest" then
		return byDistance(false)
	elseif text == "farthest" then
		return byDistance(true)
	end
	local one = findPlayer(text)
	return if one then { one } else {}
end

local function findModule(text: string): any
	text = text:lower()
	local exact, prefix = nil, nil
	for _, m in Registry.modules do
		local n = m.name:lower()
		local squashed = n:gsub("%s+", "")
		if n == text or squashed == text then
			exact = m
		elseif not prefix and (n:sub(1, #text) == text or squashed:sub(1, #text) == text) then
			prefix = m
		end
	end
	return exact or prefix
end

local BUILTIN = {
	goto = "goto <player | random | nearest>  ·  go to them",
	fling = "fling <player | all | nearest>  ·  throw them",
	view = "view <player>  ·  watch them",
	unview = "unview  ·  back to you",
	tp = "tp <x> <y> <z>  ·  teleport there",
	ws = "ws <speed>  ·  walk speed",
	jp = "jp <power>  ·  jump power",
	rejoin = "rejoin  ·  this server again",
	reset = "reset  ·  respawn",
}

local function run(line: string): string?
	local words = {}
	for w in line:gmatch("%S+") do
		table.insert(words, w)
	end
	local cmd = (words[1] or ""):lower()
	local arg = words[2] or ""
	if cmd == "" then
		return nil
	end
	if cmd == "goto" or cmd == "to" then
		local p = findPlayers(arg)[1]
		local them = p and util.root(p)
		if them then
			util.teleport(them.CFrame * CFrame.new(0, 0, 3))
		end
		return if them then nil else "No one by that name"
	elseif cmd == "fling" then
		local list = findPlayers(arg)
		local fling = Registry.byName.Fling
		if #list > 0 and fling then
			if not fling.enabled then
				fling:SetEnabled(true)
			end
			if #list > 1 and fling.visitAll then
				fling.visitAll()
			elseif fling.visit then
				fling.visit(list[1].Name)
			end
		end
		return if #list > 0 then nil else "No one by that name"
	elseif cmd == "view" or cmd == "spectate" then
		local p = findPlayers(arg)[1]
		local h = p and util.humanoid(p)
		if h then
			util.camera().CameraSubject = h
		end
		return if h then nil else "No one by that name"
	elseif cmd == "unview" then
		local h = util.humanoid()
		if h then
			util.camera().CameraSubject = h
		end
		return nil
	elseif cmd == "tp" then
		local x, y, z = tonumber(words[2]), tonumber(words[3]), tonumber(words[4])
		if x and y and z then
			util.teleport(Vector3.new(x, y, z))
			return nil
		end
		return "tp <x> <y> <z>"
	elseif cmd == "ws" or cmd == "jp" then
		local h, n = util.humanoid(), tonumber(arg)
		if h and n then
			if cmd == "ws" then
				h.WalkSpeed = n
			else
				h.UseJumpPower = true
				h.JumpPower = n
			end
		end
		return nil
	elseif cmd == "rejoin" then
		pcall(TeleportService.TeleportToPlaceInstance, TeleportService, game.PlaceId, game.JobId, util.player)
		return nil
	elseif cmd == "reset" then
		local h = util.humanoid()
		if h then
			h.Health = 0
		end
		return nil
	end
	-- A module: "speed" toggles, "speed 80" sets its first slider and turns it on.
	local name = line:match("^(.-)%s+[%d%.%-]+%s*$") or line
	local number = tonumber(line:match("([%d%.%-]+)%s*$") or "")
	local m = findModule(name)
	if not m then
		return `Nothing called "{name}"`
	end
	if number then
		for _, s in m.settings do
			if s.kind == "slider" then
				m:Set(s.id, math.clamp(number, s.min or -math.huge, s.max or math.huge))
				break
			end
		end
		if m.toggleable then
			m:SetEnabled(true)
		end
	elseif m.toggleable then
		m:Toggle()
	else
		Registry.open(m)
	end
	return nil
end

return Registry.define({
	name = "Command Bar",
	category = "Utility",
	group = "Scripting",
	icon = "key-period",
	persist = true,
	default = true,
	description = "Press ; and type: fly, speed 80, goto name, fling name, view name… Tab completes.",
	settings = {
		{ id = "open", kind = "key", label = "Open with", default = "Semicolon" },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("CommandBar", 20))
		local holder = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 120), Size = UDim2.fromOffset(440, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, Parent = layer }, { kit.list(6) })
		local bar = kit.new("Frame", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.bg, Parent = holder }, { kit.corner(12), kit.stroke(0.85) })
		local glyph = kit.icon(bar, "chevron-small-right", 18, Theme.muted)
		glyph.AnchorPoint = Vector2.new(0, 0.5)
		glyph.Position = UDim2.new(0, 12, 0.5, 0)
		local box = kit.new("TextBox", { BackgroundTransparency = 1, Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -48, 1, 0), PlaceholderText = "fly, speed 80, goto name…", Text = "", TextSize = 15, FontFace = Theme.fonts.medium, ClearTextOnFocus = true, Parent = bar })
		local hints = kit.new("Frame", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.05, Parent = holder }, { kit.corner(12), kit.stroke(), kit.pad(6, 6, 6, 6), kit.list(0) })
		local best: string? = nil
		local function suggest()
			for _, c in hints:GetChildren() do
				if c:IsA("TextLabel") then
					c:Destroy()
				end
			end
			local q = box.Text:lower():match("^%s*(%S*)") or ""
			best = nil
			local shown = 0
			if q ~= "" then
				for cmd, text in BUILTIN do
					if cmd:sub(1, #q) == q and shown < 6 then
						shown += 1
						best = best or cmd
						kit.new("TextLabel", { LayoutOrder = shown, Size = UDim2.new(1, 0, 0, 26), Text = "   " .. text, TextSize = 12.5, TextColor3 = Theme.muted, Parent = hints })
					end
				end
				for _, m in Registry.modules do
					local n = m.name:lower()
					if (n:sub(1, #q) == q or n:gsub("%s+", ""):sub(1, #q) == q) and shown < 6 then
						shown += 1
						best = best or n:gsub("%s+", "")
						kit.new("TextLabel", { LayoutOrder = shown, Size = UDim2.new(1, 0, 0, 26), RichText = true, Text = `   {m.name}  <font color="{Theme.hex(Theme.faint)}">{if m.enabled then "on" else "off"}</font>`, TextSize = 12.5, Parent = hints })
					end
				end
			end
			hints.Visible = shown > 0
		end
		box:GetPropertyChangedSignal("Text"):Connect(suggest)
		local function close()
			anim.fade(holder, false, anim.fast())
			task.delay(0.15, function()
				holder.Visible = false
			end)
		end
		box.FocusLost:Connect(function(enter)
			if enter then
				local problem = run(box.Text)
				if problem then
					Registry.notify("Command Bar", problem, "bad")
				end
			end
			close()
		end)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if input.KeyCode == Enum.KeyCode.Tab and box:IsFocused() and best then
				task.defer(function()
					box.Text = best .. " "
					box.CursorPosition = #box.Text + 1
				end)
				return
			end
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("open") then
				return
			end
			holder.Visible = true
			hints.Visible = false
			anim.hide(holder)
			anim.fade(holder, true, anim.fast())
			holder.Position = UDim2.new(0.5, 0, 0, 110)
			anim.to(holder, { Position = UDim2.new(0.5, 0, 0, 120) }, anim.ease())
			task.defer(function()
				box:CaptureFocus()
				box.Text = ""
			end)
		end))
	end,
})
