--!nonstrict
-- Server Browser: this game's public servers, with how full they are and their ping, and join any of them.
-- Sort for the emptiest (quiet farming) or the fullest (more people to fling).
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local env = require("../../core/env")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local Panel = require("../../ui/panel")

local function fetch(url: string): any
	local ok, body = pcall(function()
		return (game :: any):HttpGet(url)
	end)
	if not ok or type(body) ~= "string" then
		local request = env.get("request")
		if type(request) == "function" then
			ok, body = pcall(function()
				return request({ Url = url, Method = "GET" }).Body
			end)
		end
	end
	if ok and type(body) == "string" then
		local decoded, data = pcall(HttpService.JSONDecode, HttpService, body)
		if decoded then
			return data
		end
	end
	return nil
end

return Registry.define({
	name = "Server Browser",
	category = "Utility",
	group = "Client",
	icon = "globe-detailed",
	description = "Every public server of this game with how full it is and its ping; join any of them.",
	settings = {
		{ id = "sort", kind = "choice", label = "Sort", default = "Emptiest", options = { "Emptiest", "Fullest", "Best ping" } },
	} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "Servers", title = "Servers", icon = "globe-detailed", width = 480, height = 480, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(14, 14, 10, 14), kit.list(5) })
		local function render()
			for _, c in list:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			panel.status("Loading…")
			local data = fetch(`https://games.roblox.com/v1/games/{game.PlaceId}/servers/Public?limit=100&sortOrder=Desc`)
			local servers = if data and type(data.data) == "table" then data.data else {}
			if #servers == 0 then
				panel.status("")
				kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Text = "Couldn't load the server list here.", TextColor3 = Theme.faint, TextSize = 12.5, Parent = list })
				return
			end
			local sort = self:Get("sort")
			table.sort(servers, function(a, b)
				if sort == "Fullest" then
					return (a.playing or 0) > (b.playing or 0)
				elseif sort == "Best ping" then
					return (a.ping or 9999) < (b.ping or 9999)
				end
				return (a.playing or 0) < (b.playing or 0)
			end)
			panel.status(`{#servers} servers`)
			for i, s in servers do
				local here = s.id == game.JobId
				local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Theme.surface, Parent = list }, { kit.corner(9) })
				local fill = math.clamp((s.playing or 0) / math.max(s.maxPlayers or 1, 1), 0, 1)
				local bar = kit.new("Frame", { Position = UDim2.fromOffset(12, 30), Size = UDim2.fromOffset(120, 4), BackgroundColor3 = Theme.raised, Parent = row }, { kit.round() })
				kit.new("Frame", { Size = UDim2.fromScale(fill, 1), BackgroundColor3 = Theme.text, Parent = bar }, { kit.round() })
				kit.new("TextLabel", { Position = UDim2.fromOffset(12, 7), Size = UDim2.new(1, -120, 0, 18), Text = `{s.playing or 0}/{s.maxPlayers or "?"} players{if here then "  ·  you're here" else ""}`, TextSize = 13, FontFace = Theme.fonts.semibold, Parent = row })
				kit.new("TextLabel", { Position = UDim2.fromOffset(144, 24), Size = UDim2.fromOffset(120, 14), Text = if s.ping then `{s.ping} ms` else "", TextSize = 11, TextColor3 = Theme.faint, FontFace = Theme.fonts.mono, Parent = row })
				if not here then
					local join = kit.new("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(66, 28), Text = "Join", TextSize = 12.5, FontFace = Theme.fonts.semibold, BackgroundColor3 = Theme.raised, Parent = row }, { kit.corner(8) })
					join.MouseEnter:Connect(function()
						anim.to(join, { BackgroundColor3 = Theme.surface2 }, anim.fast())
					end)
					join.MouseLeave:Connect(function()
						anim.to(join, { BackgroundColor3 = Theme.raised }, anim.fast())
					end)
					join.MouseButton1Click:Connect(function()
						pcall(function()
							TeleportService:TeleportToPlaceInstance(game.PlaceId, s.id, util.player)
						end)
					end)
				end
			end
		end
		task.spawn(render)
		panel.button("arrow-rotate-right", "Refresh", function()
			task.spawn(render)
		end)
		self.render = function()
			task.spawn(render)
		end
	end,
	changed = function(self: any)
		if self.render then
			self.render()
		end
	end,
})
