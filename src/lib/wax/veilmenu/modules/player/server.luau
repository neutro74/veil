--!strict
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local GuiService = game:GetService("GuiService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local env = require("../../core/env")

return Registry.define({
	name = "Server",
	category = "Utility",
	group = "Client",
	icon = "two-arrows-loop-clockwise",
	toggleable = false,
	description = "Rejoin this server, or hop to a fresh one.",
	settings = {
		{
			id = "rejoin",
			kind = "action",
			label = "Rejoin",
			default = false,
			run = function()
				Registry.notify("Server", "Rejoining this server…")
				local ok = pcall(function()
					if #Players:GetPlayers() <= 1 then
						TeleportService:Teleport(game.PlaceId, util.player)
					else
						TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, util.player)
					end
				end)
				if not ok then
					Registry.notify("Server", "The game blocked the rejoin.", "bad")
				end
			end,
		},
		{
			id = "hop",
			kind = "action",
			label = "Server hop",
			default = false,
			run = function()
				-- Infinite Yield's serverhop (MIT, (c) 2026 EdgeIY): a random public server with room, not this one.
				Registry.notify("Server", "Looking for another server…")
				task.spawn(function()
					local url = `https://games.roblox.com/v1/games/{game.PlaceId}/servers/Public?sortOrder=Desc&limit=100&excludeFullGames=true`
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
					local servers = {}
					if ok and type(body) == "string" then
						local decoded, data = pcall(HttpService.JSONDecode, HttpService, body)
						if decoded and type(data) == "table" and type(data.data) == "table" then
							for _, server in data.data do
								if type(server) == "table" and server.id ~= game.JobId and tonumber(server.playing) and tonumber(server.maxPlayers) and server.playing < server.maxPlayers then
									table.insert(servers, server.id)
								end
							end
						end
					end
					local went = pcall(function()
						if #servers > 0 then
							TeleportService:TeleportToPlaceInstance(game.PlaceId, servers[math.random(1, #servers)], util.player)
						else
							TeleportService:Teleport(game.PlaceId, util.player)
						end
					end)
					if not went then
						Registry.notify("Server", "The game blocked the teleport.", "bad")
					end
				end)
			end,
		},
		{
			id = "new",
			kind = "action",
			label = "New server",
			default = false,
			run = function()
				Registry.notify("Server", "Finding another server…")
				local ok = pcall(function()
					TeleportService:Teleport(game.PlaceId, util.player)
				end)
				if not ok then
					Registry.notify("Server", "The game blocked the teleport.", "bad")
				end
			end,
		},
		{ id = "autorejoin", kind = "toggle", label = "Rejoin when kicked", default = false, hint = "Infinite Yield's autorejoin: when the game shows a disconnect or kick error, join again." },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give((GuiService :: any).ErrorMessageChanged:Connect(function()
			if self:Get("autorejoin") then
				task.wait(1)
				pcall(function()
					TeleportService:Teleport(game.PlaceId, util.player)
				end)
			end
		end))
	end,
	info = function(): string?
		return `{#Players:GetPlayers()}/{Players.MaxPlayers}`
	end,
})
