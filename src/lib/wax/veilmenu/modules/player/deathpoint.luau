--!strict
-- Respawn where you died, with a marker on the spot.
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Death Point",
	category = "Character",
	group = "Life",
	icon = "flag",
	persist = true,
	description = "Come back where you died after respawning.",
	settings = {
		{ id = "auto", kind = "toggle", label = "Go back automatically", default = true },
		{ id = "marker", kind = "toggle", label = "Mark the spot", default = true },
		{
			id = "back",
			kind = "action",
			label = "Go back now",
			default = false,
			run = function(self: any)
				if self.lastDeath then
					util.teleport(self.lastDeath)
				else
					Registry.notify("Death Point", "You haven't died yet.", "bad")
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local marker: Instance? = nil
		local function mark(cframe: CFrame)
			if marker then
				marker:Destroy()
				marker = nil
			end
			if not self:Get("marker") then
				return
			end
			local anchor = util.anchor(cframe.Position)
			local tag = kit.new("BillboardGui", {
				Adornee = anchor,
				AlwaysOnTop = true,
				LightInfluence = 0,
				Size = UDim2.fromOffset(110, 24),
				Parent = hud.world,
			})
			kit.new("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundColor3 = Theme.bg,
				BackgroundTransparency = 0.2,
				Text = "Died here",
				TextSize = 12,
				FontFace = Theme.fonts.semibold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = Theme.text,
				Parent = tag,
			}, { kit.round(), kit.stroke(0.6, Theme.text) })
			tag.Destroying:Connect(function()
				anchor:Destroy()
			end)
			marker = tag
		end
		maid:Give(function()
			if marker then
				marker:Destroy()
			end
		end)
		util.onCharacter(maid, function(character, life)
			local humanoid = util.waitHumanoid(character, 10)
			local root = util.waitRoot(character, 10)
			if not humanoid or not root then
				return
			end
			local pending = self.pendingReturn
			if pending and self:Get("auto") then
				self.pendingReturn = nil
				task.wait(0.4)
				util.teleport(pending)
			end
			life:Give(humanoid.Died:Connect(function()
				self.lastDeath = root.CFrame
				self.pendingReturn = root.CFrame
				mark(root.CFrame)
			end))
		end)
	end,
})
