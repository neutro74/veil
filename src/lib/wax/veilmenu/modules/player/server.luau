--!strict
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Server",
	category = "Player",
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
	} :: { any },
	info = function()
		return `{#Players:GetPlayers()}/{Players.MaxPlayers}`
	end,
})
