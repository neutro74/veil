--!strict
-- MM2 Roles: see who the murderer and the sheriff are, through walls, and hear about it when the round starts.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("./marks")
local mm2 = require("./mm2")

return Registry.define({
	name = "Roles",
	category = "Games",
	game = mm2.GAME,
	games = { mm2.PLACE, 66654135 },
	icon = "eye",
	description = "The murderer in red, the sheriff in blue, everyone else in green, through walls.",
	settings = {
		{ id = "innocents", kind = "toggle", label = "Show innocents too", default = true },
		{ id = "announce", kind = "toggle", label = "Tell me the roles each round", default = true },
		{
			id = "fling",
			kind = "action",
			label = "Fling the murderer",
			icon = "double-chevron-large-right",
			default = false,
			run = function()
				local murderer = mm2.find("Murderer")
				local fling = Registry.byName.Fling
				if not murderer then
					Registry.notify("Roles", "No murderer yet.", "bad")
				elseif fling then
					if not fling.enabled then
						fling:SetEnabled(true)
					end
					if fling.visit then
						fling.visit(murderer.Name)
					end
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return self.murderer
	end,
	enable = function(self: any, maid: any)
		local live: { [Player]: any } = {}
		local announced = ""
		maid:Give(function()
			for _, m in live do
				m.mark.destroy()
			end
			table.clear(live)
			self.murderer = nil
		end)
		task.spawn(function()
			while self.enabled and self.maid == maid do
				local murderer, sheriff = "", ""
				for _, target in Players:GetPlayers() do
					if target == util.player then
						continue
					end
					local role = mm2.role(target)
					if role == "Murderer" then
						murderer = target.DisplayName
					elseif role == "Sheriff" then
						sheriff = target.DisplayName
					end
					local character = target.Character
					local show = character ~= nil and util.alive(target) and role ~= "Dead" and ((role ~= "Innocent" and role ~= "Hero") or self:Get("innocents") or role == "Hero")
					local entry = live[target]
					if entry and (not show or entry.character ~= character) then
						entry.mark.destroy()
						live[target] = nil
						entry = nil
					end
					if show and character then
						local text = if role == "Innocent" then target.DisplayName else `{target.DisplayName} · {role}`
						if not entry then
							live[target] = { character = character, mark = marks.add(character, text, mm2.colour(role), role ~= "Innocent" or #Players:GetPlayers() < 28) }
						else
							entry.mark.set(text, mm2.colour(role))
						end
					end
				end
				self.murderer = if murderer ~= "" then murderer else nil
				local key = murderer .. "|" .. sheriff
				if self:Get("announce") and murderer ~= "" and key ~= announced then
					announced = key
					Registry.notify("Roles", `Murderer: {murderer}{if sheriff ~= "" then `  ·  Sheriff: {sheriff}` else ""}`, "good")
				end
				task.wait(0.5)
			end
		end)
	end,
})
