--!nonstrict
-- Auto Equip: always have a weapon out: your best guess at a weapon, a tool by name, or the first one.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local WEAPONS = { "sword", "knife", "gun", "blade", "katana", "axe", "pistol", "rifle", "bat", "hammer", "bow", "spear", "scythe", "fist", "punch" }

return Registry.define({
	name = "Auto Equip",
	category = "Combat",
	group = "Melee",
	icon = "hand-grip",
	description = "Always holding a weapon: a tool by name, whatever looks like a weapon, or the first one.",
	settings = {
		{ id = "name", kind = "text", label = "Tool name (empty: pick for me)", default = "", placeholder = "Sword" },
		{ id = "respawn", kind = "toggle", label = "Again after respawning", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 0.3 then
				return
			end
			elapsed = 0
			local character, humanoid = util.character(), util.humanoid()
			local backpack = util.player:FindFirstChildOfClass("Backpack")
			if not character or not humanoid or not backpack or humanoid.Health <= 0 or character:FindFirstChildOfClass("Tool") then
				return
			end
			local want = self:Get("name"):lower()
			local pick: Tool? = nil
			for _, t in backpack:GetChildren() do
				if t:IsA("Tool") then
					local n = t.Name:lower()
					if want ~= "" then
						if n:find(want, 1, true) then
							pick = t
							break
						end
					else
						for _, w in WEAPONS do
							if n:find(w, 1, true) then
								pick = t
								break
							end
						end
						pick = pick or (if not pick then t else pick)
						if pick and pick.Name:lower():find("sword") then
							break
						end
					end
				end
			end
			if pick then
				humanoid:EquipTool(pick)
			end
		end))
	end,
})
