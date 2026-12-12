--!strict
-- Join: copy this server's join code to send a friend into your exact server, or join any game (or server) by
-- its numbers.
local TeleportService = game:GetService("TeleportService")
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

local function copy(text: string, what: string)
	local fn = env.get("setclipboard") or env.get("toclipboard")
	if type(fn) == "function" and pcall(fn, text) then
		Registry.notify("Copied", what, "good")
	else
		Registry.notify("Couldn't copy", text)
	end
end

return Registry.define({
	name = "Join",
	category = "Utility",
	group = "Client",
	icon = "paper-airplane",
	toggleable = false,
	description = "Copy a script that joins your exact server, or join any game and server by id.",
	settings = {
		{
			id = "copyJoin",
			kind = "action",
			label = "Copy join script",
			icon = "two-stacked-squares",
			default = false,
			run = function()
				copy(`game:GetService("TeleportService"):TeleportToPlaceInstance({game.PlaceId}, "{game.JobId}")`, "Anyone who runs it joins this server.")
			end,
		},
		{
			id = "copyIds",
			kind = "action",
			label = "Copy server id",
			icon = "two-stacked-squares",
			default = false,
			run = function()
				copy(game.JobId, `Place {game.PlaceId}`)
			end,
		},
		{ id = "place", kind = "text", label = "Game (place id)", default = "", placeholder = "189707" },
		{ id = "job", kind = "text", label = "Server id (optional)", default = "", placeholder = "a server's job id" },
		{
			id = "go",
			kind = "action",
			label = "Join",
			icon = "paper-airplane",
			default = false,
			run = function(self: any)
				local place = tonumber(self:Get("place"))
				if not place then
					Registry.notify("Join", "Put in a place id first.", "bad")
					return
				end
				local job = self:Get("job")
				local ok, err = pcall(function()
					if job ~= "" then
						TeleportService:TeleportToPlaceInstance(place, job, util.player)
					else
						TeleportService:Teleport(place, util.player)
					end
				end)
				if not ok then
					Registry.notify("Join", tostring(err), "bad")
				end
			end,
		},
	} :: { any },
})
