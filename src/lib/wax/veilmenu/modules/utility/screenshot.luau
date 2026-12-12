--!nonstrict
-- Screenshot Mode: hide every bit of UI (Roblox's, the game's and this menu's HUD) for a clean shot or clip.
local StarterGui = game:GetService("StarterGui")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Screenshot Mode",
	category = "Utility",
	group = "Client",
	icon = "photo-camera",
	key = "None",
	description = "Hide all UI (Roblox's, the game's and Veil's HUD) for clean screenshots and clips.",
	settings = {
		{ id = "names", kind = "toggle", label = "Hide name tags too", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, false)
		maid:Give(function()
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.All, true)
		end)
		local disabled: { ScreenGui } = {}
		local playerGui = util.player:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			for _, gui in playerGui:GetChildren() do
				if gui:IsA("ScreenGui") and gui.Enabled then
					gui.Enabled = false
					table.insert(disabled, gui)
				end
			end
		end
		if hud.screen then
			hud.screen.Enabled = false
		end
		local tags: { [Humanoid]: EnumHumanoidDisplayDistanceType } = {}
		if self:Get("names") then
			for _, h in workspace:GetDescendants() do
				if h:IsA("Humanoid") then
					tags[h] = h.DisplayDistanceType
					h.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
			end
		end
		maid:Give(function()
			for _, gui in disabled do
				if gui.Parent then
					gui.Enabled = true
				end
			end
			if hud.screen then
				hud.screen.Enabled = true
			end
			for h, v in tags do
				if h.Parent then
					h.DisplayDistanceType = v
				end
			end
		end)
		Registry.notify("Screenshot Mode", "Press its key or open the menu to bring the UI back.")
	end,
})
