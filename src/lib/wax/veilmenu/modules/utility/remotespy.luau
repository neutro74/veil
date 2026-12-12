--!strict
-- Remote Spy: a window of every remote the game calls. Calls to the server (FireServer, InvokeServer) and from it
-- (OnClientEvent) are grouped by remote, newest first, with their arguments and a script that makes the same
-- call, ready to copy. On WaX the calls come from the executor's own spy (remotespy); elsewhere from a
-- __namecall hook and listeners on every RemoteEvent.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local env = require("../../core/env")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local controls = require("../../ui/controls")
local Panel = require("../../ui/panel")

local MAX_CALLS = 40 -- kept per remote
local MAX_REMOTES = 300

--------------------------------------------------------------------------------------------------------------
-- Turning values into Lua

local IDENT = "^[%a_][%w_]*$"

-- "ReplicatedStorage.Remotes.Buy" -> game:GetService("ReplicatedStorage").Remotes.Buy
local function pathExpr(path: string): string
	local parts = string.split(path, ".")
	local first = parts[1] or ""
	local expr: string
	local start = 2
	local me = util.player
	if first == "Workspace" and parts[2] == me.Name then
		expr = 'game:GetService("Players").LocalPlayer.Character'
		start = 3
	elseif first == "Players" and parts[2] == me.Name then
		expr = 'game:GetService("Players").LocalPlayer'
		start = 3
	elseif first == "Workspace" then
		expr = "workspace"
	else
		expr = `game:GetService("{first}")`
	end
	for i = start, #parts do
		local part = parts[i]
		expr ..= if part:match(IDENT) then "." .. part else `[{string.format("%q", part)}]`
	end
	return expr
end

local function num(n: number): string
	if n ~= n then
		return "0/0"
	elseif n == math.huge then
		return "math.huge"
	elseif n == -math.huge then
		return "-math.huge"
	elseif n == math.floor(n) and math.abs(n) < 1e15 then
		return string.format("%d", n)
	end
	return string.format("%.6g", n)
end

local function serialize(value: any, depth: number?): string
	local d = depth or 0
	local t = typeof(value)
	if t == "nil" then
		return "nil"
	elseif t == "string" then
		return string.format("%q", value)
	elseif t == "number" then
		return num(value)
	elseif t == "boolean" then
		return tostring(value)
	elseif t == "Instance" then
		if value == util.player then
			return 'game:GetService("Players").LocalPlayer'
		end
		return pathExpr(value:GetFullName())
	elseif t == "Vector3" then
		return `Vector3.new({num(value.X)}, {num(value.Y)}, {num(value.Z)})`
	elseif t == "Vector2" then
		return `Vector2.new({num(value.X)}, {num(value.Y)})`
	elseif t == "CFrame" then
		local c = { value:GetComponents() }
		local list = {}
		for _, v in c do
			table.insert(list, num(v))
		end
		return `CFrame.new({table.concat(list, ", ")})`
	elseif t == "Color3" then
		return `Color3.fromRGB({math.floor(value.R * 255 + 0.5)}, {math.floor(value.G * 255 + 0.5)}, {math.floor(value.B * 255 + 0.5)})`
	elseif t == "UDim2" then
		return `UDim2.new({num(value.X.Scale)}, {num(value.X.Offset)}, {num(value.Y.Scale)}, {num(value.Y.Offset)})`
	elseif t == "EnumItem" then
		return tostring(value)
	elseif t == "table" then
		if d >= 4 then
			return "{ --[[ deeper ]] }"
		end
		local pad = string.rep("\t", d + 1)
		local parts = {}
		local n = #value
		for i = 1, n do
			table.insert(parts, pad .. serialize(value[i], d + 1))
		end
		for k, v in value do
			if type(k) == "number" and k >= 1 and k <= n and k == math.floor(k) then
				continue
			end
			local key = if type(k) == "string" and k:match(IDENT) then k else `[{serialize(k, d + 1)}]`
			table.insert(parts, `{pad}{key} = {serialize(v, d + 1)}`)
			if #parts > 60 then
				table.insert(parts, pad .. "-- ...")
				break
			end
		end
		if #parts == 0 then
			return "{}"
		end
		return "{\n" .. table.concat(parts, ",\n") .. "\n" .. string.rep("\t", d) .. "}"
	end
	return `nil --[[ {t}: {tostring(value)} ]]`
end

-- The executor's spy gives each argument as text already ('"Sword"', '5', 'Workspace.Part', '{1=2}'). Make it
-- Lua: instance paths become expressions and table keys get brackets.
local function fromSpyText(arg: string): string
	if arg == "" then
		return "nil"
	end
	local first = arg:sub(1, 1)
	if first == '"' or arg == "nil" or arg == "true" or arg == "false" or tonumber(arg) then
		return arg
	end
	if first == "{" then
		return (arg:gsub("([{,]%s*)(%d+)=", "%1[%2] = "):gsub("([{,]%s*)([%a_][%w_]*)=", "%1%2 = "))
	end
	-- An instance path: the first part is a service.
	local service = arg:match("^([%a_][%w_]*)%.") or arg
	local ok = pcall(function()
		return game:GetService(service)
	end)
	if ok or service == "Workspace" then
		return pathExpr(arg)
	end
	return string.format("%q", arg)
end

--------------------------------------------------------------------------------------------------------------
-- The log

type Call = { at: number, args: { string }, raw: { any }?, n: number }
type Remote = {
	key: string,
	path: string,
	name: string,
	class: string,
	method: string,
	dir: string,
	calls: { Call },
	count: number,
	last: number,
}

local function code(remote: Remote, call: Call?): string
	local lines = { `local remote = {pathExpr(remote.path)}` }
	if remote.dir == "in" then
		table.insert(lines, "")
		table.insert(lines, "-- The server sent this. To watch it yourself:")
		if remote.method == "OnClientInvoke" then
			table.insert(lines, "remote.OnClientInvoke = function(...)")
			table.insert(lines, "\tprint(...)")
			table.insert(lines, "end")
		else
			table.insert(lines, "remote.OnClientEvent:Connect(function(...)")
			table.insert(lines, "\tprint(...)")
			table.insert(lines, "end)")
		end
		return table.concat(lines, "\n")
	end
	local args = {}
	if call then
		if call.raw then
			for i = 1, call.n do
				table.insert(args, serialize(call.raw[i]))
			end
		else
			for _, a in call.args do
				table.insert(args, fromSpyText(a))
			end
		end
	end
	if #args == 0 then
		table.insert(lines, if remote.method == "InvokeServer" then "local result = remote:InvokeServer()" else "remote:FireServer()")
	elseif #args == 1 and not args[1]:find("\n") then
		table.insert(lines, if remote.method == "InvokeServer" then `local result = remote:InvokeServer({args[1]})` else `remote:FireServer({args[1]})`)
	else
		table.insert(lines, "local args = {")
		for _, a in args do
			table.insert(lines, "\t" .. a:gsub("\n", "\n\t") .. ",")
		end
		table.insert(lines, "}")
		table.insert(lines, if remote.method == "InvokeServer" then "local result = remote:InvokeServer(table.unpack(args))" else "remote:FireServer(table.unpack(args))")
	end
	return table.concat(lines, "\n")
end

local function preview(call: Call): string
	local list = {}
	if call.raw then
		for i = 1, call.n do
			local v = call.raw[i]
			table.insert(list, if typeof(v) == "Instance" then v.Name elseif type(v) == "table" then "{…}" else serialize(v):sub(1, 40))
		end
	else
		for _, a in call.args do
			table.insert(list, a:sub(1, 40))
		end
	end
	return if #list == 0 then "no arguments" else table.concat(list, ", ")
end

local function copy(text: string): boolean
	local fn = env.get("setclipboard") or env.get("toclipboard") or env.get("set_clipboard")
	if type(fn) ~= "function" then
		return false
	end
	return (pcall(fn, text))
end

--------------------------------------------------------------------------------------------------------------

return Registry.define({
	name = "Remote Spy",
	category = "Utility",
	group = "Scripting",
	icon = "magnifying-glass-plus",
	description = "A window of every remote the game calls, with the arguments and a script to make the same call.",
	settings = {
		{ id = "out", kind = "toggle", label = "Calls to the server", default = true },
		{ id = "incoming", kind = "toggle", label = "Calls from the server", default = true },
		{ id = "hideRoblox", kind = "toggle", label = "Hide Roblox's own remotes", default = true, hint = "The ones Roblox's menus and chat use (RobloxReplicatedStorage), not the game's." },
		{ id = "ignoreSpam", kind = "toggle", label = "Hide remotes that fire every frame", default = true, hint = "Anything called more than 30 times a second (mouse and camera updates) is hidden after a moment." },
		{
			id = "show",
			kind = "action",
			label = "Show the window",
			icon = "arrow-up-right-from-square",
			default = false,
			run = function(self: any)
				if not self.enabled then
					self:SetEnabled(true)
				elseif self.showWindow then
					self.showWindow()
				end
			end,
		},
		{
			id = "unignore",
			kind = "action",
			label = "Show ignored again",
			icon = "eye",
			default = false,
			run = function(self: any)
				self.data.ignored = {}
				Registry.Changed:Fire(self, "data", "ignored")
				Registry.notify("Remote Spy", "Every remote shows again.")
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return if self.total then tostring(self.total) else nil
	end,
	enable = function(self: any, maid: any)
		local remotes: { [string]: Remote } = {}
		local order: { Remote } = {}
		local paused = false
		local dirty = true
		self.total = 0
		self.data.ignored = self.data.ignored or {}
		local rates: { [string]: { number } } = {}
		local spam: { [string]: boolean } = {}

		local function record(dir: string, path: string, class: string, method: string, args: { string }, raw: { any }?, n: number?)
			if paused then
				return
			end
			if dir == "out" and not self:Get("out") or dir == "in" and not self:Get("incoming") then
				return
			end
			local key = dir .. "|" .. path .. "|" .. method
			if self:Get("hideRoblox") and (path:sub(1, 24) == "RobloxReplicatedStorage." or path:sub(1, 8) == "CoreGui.") then
				return
			end
			if self.data.ignored[key] then
				return
			end
			-- Spam: more than 30 calls in the last second.
			local now = os.clock()
			local times = rates[key]
			if not times then
				times = {}
				rates[key] = times
			end
			table.insert(times, now)
			while times[1] and now - times[1] > 1 do
				table.remove(times, 1)
			end
			if #times > 30 then
				spam[key] = true
			end
			local remote: Remote? = remotes[key]
			if not remote then
				if #order >= MAX_REMOTES then
					return
				end
				local parts = string.split(path, ".")
				local fresh: Remote = {
					key = key,
					path = path,
					name = parts[#parts] or path,
					class = class,
					method = method,
					dir = dir,
					calls = {},
					count = 0,
					last = now,
				}
				remote = fresh
				remotes[key] = fresh
				table.insert(order, fresh)
			end
			local r = remote :: Remote
			r.count += 1
			r.last = now
			table.insert(r.calls, 1, { at = os.time(), args = args, raw = raw, n = n or #args })
			if #r.calls > MAX_CALLS then
				table.remove(r.calls)
			end
			self.total += 1
			dirty = true
		end

		------------------------------------------------------------------------------------------------------
		-- Sources

		local wax = env.get("remotespy")
		local source = "none"
		if type(wax) == "table" and type(wax.start) == "function" then
			source = "wax"
			local wasRunning = type(wax.is_running) == "function" and wax.is_running() == true
			pcall(wax.start)
			local seen: { [any]: boolean } = setmetatable({}, { __mode = "k" }) :: any
			-- Only calls from now on.
			for _, entry in (wax.log or {}) :: { any } do
				seen[entry] = true
			end
			maid:Give(RunService.Heartbeat:Connect(function()
				local log = wax.log
				if type(log) ~= "table" then
					return
				end
				for _, entry in log do
					if not seen[entry] then
						seen[entry] = true
						if type(entry) == "table" then
							record(
								entry.dir == "in" and "in" or "out",
								tostring(entry.remote),
								tostring(entry.class or "?"),
								tostring(entry.method or "?"),
								if type(entry.args) == "table" then entry.args else {}
							)
						end
					end
				end
			end))
			maid:Give(function()
				if not wasRunning then
					pcall(wax.stop)
				end
			end)
		else
			local hook = env.get("hookmetamethod")
			local getMethod = env.get("getnamecallmethod")
			local checkcaller = env.get("checkcaller")
			local wrap = env.get("newcclosure") or function(f)
				return f
			end
			if type(hook) == "function" and type(getMethod) == "function" then
				source = "hook"
				local active = true
				local old: any
				old = hook(
					game,
					"__namecall",
					wrap(function(selfArg: any, ...: any)
						if active then
							local method = getMethod()
							if (method == "FireServer" or method == "InvokeServer") and typeof(selfArg) == "Instance" then
								if not (type(checkcaller) == "function" and checkcaller()) then
									local packed = table.pack(...)
									local path = selfArg:GetFullName()
									local class = selfArg.ClassName
									task.defer(record, "out", path, class, method, {}, packed, packed.n)
								end
							end
						end
						return old(selfArg, ...)
					end)
				)
				maid:Give(function()
					active = false
				end)
			end
			-- Incoming: a listener on every RemoteEvent.
			local function watch(inst: Instance)
				if inst:IsA("RemoteEvent") or inst:IsA("UnreliableRemoteEvent") then
					maid:Give((inst :: any).OnClientEvent:Connect(function(...)
						local packed = table.pack(...)
						record("in", inst:GetFullName(), inst.ClassName, "OnClientEvent", {}, packed, packed.n)
					end))
				end
			end
			for _, inst in game:GetDescendants() do
				pcall(watch, inst)
			end
			maid:Give(game.DescendantAdded:Connect(function(inst)
				pcall(watch, inst)
			end))
			if source == "none" then
				source = "incoming"
			end
		end

		------------------------------------------------------------------------------------------------------
		-- The window

		local panel: any = nil
		local function buildWindow()
			local chosen: Remote? = nil
			local chosenCall = 1
			local filter = ""
			local direction = "All"

			panel = Panel.new({
				name = "RemoteSpy",
				title = "Remote Spy",
				icon = "magnifying-glass-plus",
				width = 760,
				height = 470,
				onClose = function()
					self:SetEnabled(false)
				end,
			})
			local body = panel.body

			-- Toolbar: filter, direction.
			local bar = kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 48), Parent = body })
			local field = kit.new("Frame", {
				Position = UDim2.fromOffset(14, 8),
				Size = UDim2.fromOffset(266, 32),
				BackgroundColor3 = Theme.surface,
				Parent = bar,
			}, { kit.corner(8), kit.stroke() })
			local glass = kit.icon(field, "magnifying-glass", 15, Theme.faint)
			glass.AnchorPoint = Vector2.new(0, 0.5)
			glass.Position = UDim2.new(0, 10, 0.5, 0)
			local box = kit.new("TextBox", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(32, 0),
				Size = UDim2.new(1, -40, 1, 0),
				PlaceholderText = "Filter remotes and arguments",
				Text = "",
				TextSize = 12.5,
				FontFace = Theme.fonts.regular,
				Parent = field,
			})
			local seg = controls.segmented(bar, 1, { label = "", options = { "All", "Out", "In" } }, "All", function(v: string)
				direction = v
				dirty = true
			end)
			seg.Instance.AnchorPoint = Vector2.new(0, 0)
			seg.Instance.Position = UDim2.fromOffset(292, 10)
			seg.Instance.Size = UDim2.fromOffset(160, 28)
			local segLabel = seg.Instance:FindFirstChild("Label")
			if segLabel then
				segLabel:Destroy()
			end
			local segBar = seg.Instance:FindFirstChild("Segments") :: Frame?
			if segBar then
				segBar.AnchorPoint = Vector2.new(0, 0.5)
				segBar.Position = UDim2.new(0, 0, 0.5, 0)
			end

			-- Left: the remotes.
			local list = kit.new("ScrollingFrame", {
				Position = UDim2.fromOffset(0, 48),
				Size = UDim2.new(0, 292, 1, -48),
				ScrollBarThickness = 2,
				Parent = body,
			}, { kit.pad(10, 8, 2, 10), kit.list(2) })
			kit.new("Frame", {
				Position = UDim2.fromOffset(292, 48),
				Size = UDim2.new(0, 1, 1, -48),
				BackgroundColor3 = Theme.line,
				BackgroundTransparency = Theme.lineAlpha,
				Parent = body,
			})
			local empty = kit.new("TextLabel", {
				Position = UDim2.fromOffset(0, 120),
				Size = UDim2.new(0, 292, 0, 60),
				Text = "Waiting for the game to call a remote…",
				TextSize = 12.5,
				TextColor3 = Theme.faint,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextWrapped = true,
				Parent = body,
			})

			-- Right: the chosen remote.
			local right = kit.new("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(293, 48),
				Size = UDim2.new(1, -293, 1, -48),
				Parent = body,
			}, { kit.pad(16, 16, 4, 14) })
			local name = kit.new("TextLabel", {
				Size = UDim2.new(1, 0, 0, 22),
				TextSize = 16,
				FontFace = Theme.fonts.bold,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = right,
			})
			local path = kit.new("TextLabel", {
				Position = UDim2.fromOffset(0, 22),
				Size = UDim2.new(1, 0, 0, 16),
				TextSize = 11,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.mono,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = right,
			})
			local callsLabel = kit.new("TextLabel", {
				Position = UDim2.fromOffset(0, 46),
				Size = UDim2.new(1, 0, 0, 14),
				Text = "Calls",
				TextSize = 12,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.semibold,
				Parent = right,
			})
			local calls = kit.new("ScrollingFrame", {
				Position = UDim2.fromOffset(0, 64),
				Size = UDim2.new(1, 0, 0, 104),
				BackgroundColor3 = Theme.surface,
				BackgroundTransparency = 0,
				ScrollBarThickness = 2,
				Parent = right,
			}, { kit.corner(8), kit.pad(4, 4, 4, 4), kit.list(1) })
			kit.new("TextLabel", {
				Position = UDim2.fromOffset(0, 178),
				Size = UDim2.new(1, 0, 0, 14),
				Text = "Script",
				TextSize = 12,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.semibold,
				Parent = right,
			})
			local codeFrame = kit.new("ScrollingFrame", {
				Position = UDim2.fromOffset(0, 196),
				Size = UDim2.new(1, 0, 1, -196 - 42),
				BackgroundColor3 = Theme.bg2,
				BackgroundTransparency = 0,
				ScrollBarThickness = 2,
				ScrollingDirection = Enum.ScrollingDirection.XY,
				AutomaticCanvasSize = Enum.AutomaticSize.XY,
				Parent = right,
			}, { kit.corner(8), kit.stroke(), kit.pad(10, 10, 8, 8) })
			local codeBox = kit.new("TextBox", {
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.XY,
				Size = UDim2.fromOffset(0, 0),
				Text = "",
				TextSize = 12,
				FontFace = Theme.fonts.mono,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextYAlignment = Enum.TextYAlignment.Top,
				MultiLine = true,
				TextEditable = false,
				ClearTextOnFocus = false,
				Parent = codeFrame,
			})
			local actions = kit.new("Frame", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 0, 1, 0),
				Size = UDim2.new(1, 0, 0, 32),
				BackgroundTransparency = 1,
				Parent = right,
			})
			local nothing = kit.new("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 0,
				BackgroundColor3 = Theme.bg,
				Text = "Pick a remote on the left.",
				TextSize = 12.5,
				TextColor3 = Theme.faint,
				TextXAlignment = Enum.TextXAlignment.Center,
				ZIndex = 5,
				Parent = right,
			})

			local renderDetail: () -> ()
			local function act(chosenAction: string)
				local r = chosen
				if not r then
					return
				end
				local call = r.calls[chosenCall]
				if chosenAction == "copy" then
					if copy(code(r, call)) then
						Registry.notify("Remote Spy", "Copied the script.", "good")
					else
						Registry.notify("Remote Spy", "This executor can't copy; select the script and press Ctrl+C.", "bad")
					end
				elseif chosenAction == "path" then
					if copy(pathExpr(r.path)) then
						Registry.notify("Remote Spy", "Copied the path.", "good")
					end
				elseif chosenAction == "fire" then
					local inst: any = nil
					local ok = pcall(function()
						local loader = env.get("loadstring")
						inst = loader("return " .. pathExpr(r.path))()
					end)
					if not ok or typeof(inst) ~= "Instance" then
						Registry.notify("Remote Spy", "That remote isn't in the game any more.", "bad")
						return
					end
					local args: { any } = {}
					local n = 0
					if call and call.raw then
						args, n = call.raw, call.n
					elseif call then
						local parts = {}
						for _, a in call.args do
							table.insert(parts, fromSpyText(a))
						end
						local loader = env.get("loadstring")
						local fn = if type(loader) == "function" then loader("return " .. table.concat(parts, ", ")) else nil
						if not fn then
							Registry.notify("Remote Spy", "Couldn't rebuild those arguments.", "bad")
							return
						end
						local packed = table.pack(fn())
						args, n = packed, packed.n
					end
					local fired, err = pcall(function()
						if r.method == "InvokeServer" then
							task.spawn(function()
								local result = inst:InvokeServer(table.unpack(args, 1, n))
								Registry.notify("Remote Spy", "Returned " .. serialize(result):sub(1, 80))
							end)
						else
							inst:FireServer(table.unpack(args, 1, n))
						end
					end)
					Registry.notify("Remote Spy", if fired then "Fired it again." else tostring(err), if fired then "good" else "bad")
				elseif chosenAction == "ignore" then
					self.data.ignored[r.key] = true
					Registry.Changed:Fire(self, "data", "ignored")
					remotes[r.key] = nil
					local at = table.find(order, r)
					if at then
						table.remove(order, at)
					end
					chosen = nil
					dirty = true
					renderDetail()
				end
			end
			local buttonsRow = controls.buttons(actions, 1, {
				{ label = "Copy script", icon = "two-stacked-squares", id = "copy" },
				{ label = "Copy path", icon = "code", id = "path" },
				{ label = "Fire again", icon = "play-small", id = "fire" },
				{ label = "Ignore", icon = "eye-slash", id = "ignore" },
			}, function(setting: any)
				act(setting.id)
			end)
			buttonsRow.Instance.Size = UDim2.new(1, 0, 1, 0)
			local fireButton = buttonsRow.Instance:FindFirstChild("Fire again") :: TextButton?

			renderDetail = function()
				local r = chosen
				nothing.Visible = r == nil
				for _, part in { name, path, callsLabel, calls, codeFrame, actions } do
					(part :: GuiObject).Visible = r ~= nil
				end
				for _, child in right:GetChildren() do
					if child:IsA("TextLabel") and child.Text == "Script" then
						child.Visible = r ~= nil
					end
				end
				if not r then
					return
				end
				name.Text = `{r.name}  <font color="{Theme.hex(Theme.faint)}" size="12">{r.method}</font>`
				name.RichText = true
				path.Text = r.path
				if fireButton then
					fireButton.Visible = r.dir == "out"
				end
				for _, child in calls:GetChildren() do
					if child:IsA("GuiObject") then
						child:Destroy()
					end
				end
				chosenCall = math.clamp(chosenCall, 1, math.max(#r.calls, 1))
				for i, call in r.calls do
					local row = kit.new("TextButton", {
						LayoutOrder = i,
						Size = UDim2.new(1, 0, 0, 22),
						BackgroundColor3 = Theme.surface2,
						BackgroundTransparency = if i == chosenCall then 0 else 1,
						Parent = calls,
					}, { kit.corner(5) })
					kit.new("TextLabel", {
						Position = UDim2.fromOffset(8, 0),
						Size = UDim2.new(0, 58, 1, 0),
						Text = os.date("%H:%M:%S", call.at) :: string,
						TextSize = 11,
						TextColor3 = Theme.faint,
						FontFace = Theme.fonts.mono,
						Parent = row,
					})
					kit.new("TextLabel", {
						Position = UDim2.fromOffset(70, 0),
						Size = UDim2.new(1, -78, 1, 0),
						Text = preview(call),
						TextSize = 11.5,
						TextColor3 = if i == chosenCall then Theme.text else Theme.muted,
						FontFace = Theme.fonts.mono,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Parent = row,
					})
					row.MouseButton1Click:Connect(function()
						chosenCall = i
						renderDetail()
					end)
				end
				codeBox.Text = code(r, r.calls[chosenCall])
			end

			local rows: { [string]: any } = {}
			local function renderList()
				local q = filter:lower()
				local visible = 0
				local sorted = table.clone(order)
				table.sort(sorted, function(a, b)
					return a.last > b.last
				end)
				local keep: { [string]: boolean } = {}
				for i, r in sorted do
					local show = (direction == "All" or (direction == "Out") == (r.dir == "out"))
						and not (self:Get("ignoreSpam") and spam[r.key])
					if show and q ~= "" then
						local hay = (r.path .. " " .. r.method):lower()
						local first = r.calls[1]
						if first then
							hay ..= " " .. preview(first):lower()
						end
						show = hay:find(q, 1, true) ~= nil
					end
					if not show then
						continue
					end
					visible += 1
					keep[r.key] = true
					local entry = rows[r.key]
					if not entry then
						local row = kit.new("TextButton", {
							Name = r.name,
							Size = UDim2.new(1, 0, 0, 40),
							BackgroundColor3 = Theme.surface2,
							BackgroundTransparency = 1,
							Parent = list,
						}, { kit.corner(8) })
						local glyph = kit.icon(row, if r.dir == "out" then "arrow-up-from-line" else "arrow-down-to-line", 15, if r.dir == "out" then Theme.text else Theme.faint)
						glyph.AnchorPoint = Vector2.new(0, 0.5)
						glyph.Position = UDim2.new(0, 10, 0.5, 0)
						local title = kit.new("TextLabel", {
							Position = UDim2.fromOffset(34, 4),
							Size = UDim2.new(1, -80, 0, 17),
							Text = r.name,
							TextSize = 13,
							FontFace = Theme.fonts.medium,
							TextTruncate = Enum.TextTruncate.AtEnd,
							Parent = row,
						})
						local sub = kit.new("TextLabel", {
							Position = UDim2.fromOffset(34, 21),
							Size = UDim2.new(1, -80, 0, 14),
							TextSize = 10.5,
							TextColor3 = Theme.faint,
							FontFace = Theme.fonts.mono,
							TextTruncate = Enum.TextTruncate.AtEnd,
							Parent = row,
						})
						local count = kit.new("TextLabel", {
							AnchorPoint = Vector2.new(1, 0.5),
							Position = UDim2.new(1, -10, 0.5, 0),
							Size = UDim2.fromOffset(44, 16),
							TextSize = 11,
							TextColor3 = Theme.muted,
							FontFace = Theme.fonts.mono,
							TextXAlignment = Enum.TextXAlignment.Right,
							Parent = row,
						})
						entry = { row = row, sub = sub, count = count, title = title }
						rows[r.key] = entry
						row.MouseEnter:Connect(function()
							if chosen ~= r then
								anim.to(row, { BackgroundTransparency = 0.5 }, anim.fast())
							end
						end)
						row.MouseLeave:Connect(function()
							anim.to(row, { BackgroundTransparency = if chosen == r then 0 else 1 }, anim.fast())
						end)
						row.MouseButton1Click:Connect(function()
							chosen = r
							chosenCall = 1
							for key, e in rows do
								e.row.BackgroundTransparency = if key == r.key then 0 else 1
							end
							renderDetail()
						end)
					end
					local e = entry :: any
					e.row.LayoutOrder = i
					e.row.Visible = true
					e.count.Text = if r.count > 999 then "999+" else tostring(r.count)
					local first = r.calls[1]
					e.sub.Text = if first then preview(first) else r.method
				end
				for key, e in rows do
					if not keep[key] then
						if remotes[key] then
							e.row.Visible = false
						else
							e.row:Destroy()
							rows[key] = nil
						end
					end
				end
				empty.Visible = visible == 0
				empty.Text = if #order == 0 then (if source == "incoming" then "Waiting for the server… (this executor can't see calls to the server, only from it)" else "Waiting for the game to call a remote…") else "Nothing matches the filter."
				local state = if paused then "Paused" else "Recording"
				panel.status(`<font color="{Theme.hex(if paused then Theme.faint else Theme.text)}">●</font>  {state}  ·  {self.total} calls · {#order} remotes`)
			end

			box:GetPropertyChangedSignal("Text"):Connect(function()
				filter = box.Text
				dirty = true
			end)
			local pauseButton, pauseGlyph
			pauseButton, pauseGlyph = panel.button("pause-small", "Pause", function()
				paused = not paused
				pauseGlyph.Text = if paused then "play-small" else "pause-small"
				dirty = true
			end)
			local _ = pauseButton
			panel.button("trash-can", "Clear", function()
				table.clear(remotes)
				table.clear(order)
				table.clear(spam)
				table.clear(rates)
				self.total = 0
				chosen = nil
				renderDetail()
				dirty = true
			end)

			renderDetail()
			-- Redraw a few times a second when something changed.
			local elapsed = 0
			panel.tick = RunService.Heartbeat:Connect(function(dt)
				elapsed += dt
				if elapsed < 0.25 or not dirty then
					return
				end
				elapsed = 0
				dirty = false
				renderList()
				if chosen and chosen.calls[1] and chosenCall == 1 then
					renderDetail()
				end
			end)
		end

		local function closeWindow()
			if panel then
				if panel.tick then
					panel.tick:Disconnect()
				end
				panel.destroy()
				panel = nil
			end
		end
		self.showWindow = function()
			if not panel then
				buildWindow()
			end
		end
		buildWindow()
		if source == "incoming" then
			Registry.notify("Remote Spy", "This executor can't hook calls to the server; showing calls from it.")
		end
		maid:Give(closeWindow)
		maid:Give(function()
			self.showWindow = nil
			self.total = nil
		end)
		local _ = Players
	end,
})
