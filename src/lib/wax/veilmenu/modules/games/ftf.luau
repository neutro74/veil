--!strict
-- Flee the Facility: the Beast, the computers (and how far each is hacked), the freeze pods and the exits,
-- through walls.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("./marks")

local PLACES = { 893973440 }
local GAME = "Flee the Facility"
local RED = Color3.fromRGB(255, 90, 100)
local GREEN = Color3.fromRGB(110, 224, 150)
local BLUE = Color3.fromRGB(110, 160, 255)
local GOLD = Color3.fromRGB(255, 214, 102)

local function isBeast(target: Player): boolean
	local character = target.Character
	if not character then
		return false
	end
	if character:FindFirstChild("BeastPowers") or character:FindFirstChild("Hammer") then
		return true
	end
	local backpack = target:FindFirstChildOfClass("Backpack")
	return backpack ~= nil and backpack:FindFirstChild("Hammer") ~= nil
end

local players = Registry.define({
	name = "Beast ESP",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "eye",
	description = "The Beast in red and the survivors in green, through walls, with a warning when the Beast is near.",
	settings = {
		{ id = "survivors", kind = "toggle", label = "Show survivors too", default = true },
		{ id = "warn", kind = "slider", label = "Warn me when the Beast is within", default = 40, min = 0, max = 150, step = 5, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		return self.beast
	end,
	enable = function(self: any, maid: any)
		local live: { [Player]: any } = {}
		local warned = 0
		maid:Give(function()
			for _, e in live do
				e.mark.destroy()
			end
			table.clear(live)
			self.beast = nil
		end)
		task.spawn(function()
			while self.enabled and self.maid == maid do
				self.beast = nil
				for _, target in Players:GetPlayers() do
					if target == util.player then
						continue
					end
					local beast = isBeast(target)
					if beast then
						self.beast = target.DisplayName
						local them, me = util.root(target), util.root()
						local range = self:Get("warn")
						if range > 0 and them and me and (them.Position - me.Position).Magnitude < range and os.clock() - warned > 6 then
							warned = os.clock()
							Registry.notify("The Beast is close", `{target.DisplayName} is {math.floor((them.Position - me.Position).Magnitude)} studs away.`, "bad")
						end
					end
					local character = target.Character
					local show = character ~= nil and (beast or self:Get("survivors"))
					local e = live[target]
					if e and (not show or e.character ~= character or e.beast ~= beast) then
						e.mark.destroy()
						live[target] = nil
						e = nil
					end
					if show and character and not e then
						live[target] = {
							character = character,
							beast = beast,
							mark = marks.add(character, if beast then `{target.DisplayName} · Beast` else target.DisplayName, if beast then RED else GREEN, true),
						}
					end
				end
				task.wait(0.5)
			end
		end)
	end,
})

local facility = Registry.define({
	name = "Facility ESP",
	category = "Games",
	game = GAME,
	games = PLACES,
	icon = "frame-corners",
	description = "Computers (green once hacked), freeze pods and exits, through walls.",
	settings = {
		{ id = "computers", kind = "toggle", label = "Computers", default = true },
		{ id = "pods", kind = "toggle", label = "Freeze pods", default = true },
		{ id = "exits", kind = "toggle", label = "Exits", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local live = marks.watch(maid, workspace, function(inst: Instance): (string?, Color3?)
			if not inst:IsA("Model") then
				return nil
			end
			local name = inst.Name
			if name:find("ComputerTable") and self:Get("computers") then
				return "Computer", BLUE
			elseif name:find("FreezePod") and self:Get("pods") then
				return "Pod", GOLD
			elseif name:find("ExitDoor") and self:Get("exits") then
				return "Exit", GREEN
			end
			return nil
		end, false)
		-- A computer's screen turns green when it's done.
		task.spawn(function()
			while self.enabled and self.maid == maid do
				for inst, m in live do
					if inst.Name:find("ComputerTable") then
						local screen = inst:FindFirstChild("Screen")
						if screen and screen:IsA("BasePart") then
							local c = (screen :: BasePart).Color
							local hacked = c.G > 0.5 and c.R < 0.4
							m.set(if hacked then "Hacked" else "Computer", if hacked then GREEN else BLUE)
						end
					end
				end
				task.wait(1)
			end
		end)
	end,
	changed = function(self: any)
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})

return { players, facility }
