--!strict
-- Inventory: see what everyone is carrying (their backpack and what's in their hands).
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local Panel = require("../../ui/panel")

return Registry.define({
	name = "Inventories",
	category = "Players",
	group = "Server",
	icon = "square-books",
	description = "A window of what everyone is carrying: their backpack and what's in their hands.",
	settings = {} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({
			name = "Inventories",
			title = "Inventories",
			icon = "square-books",
			width = 420,
			height = 420,
			onClose = function()
				self:SetEnabled(false)
			end,
		})
		maid:Give(panel.destroy)
		local list = kit.new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(14, 14, 10, 14), kit.list(6) })
		local function render()
			for _, c in list:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			for i, target in Players:GetPlayers() do
				local tools = {}
				local held = target.Character and target.Character:FindFirstChildOfClass("Tool")
				if held then
					table.insert(tools, `<b>{held.Name}</b>`)
				end
				local backpack = target:FindFirstChildOfClass("Backpack")
				if backpack then
					for _, t in backpack:GetChildren() do
						if t:IsA("Tool") then
							table.insert(tools, t.Name)
						end
					end
				end
				local row = kit.new("Frame", { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = Theme.surface, Parent = list }, { kit.corner(9), kit.pad(12, 12, 8, 8), kit.list(2) })
				kit.new("TextLabel", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 17), Text = target.DisplayName, TextSize = 13.5, FontFace = Theme.fonts.semibold, Parent = row })
				kit.new("TextLabel", {
					LayoutOrder = 2,
					Size = UDim2.new(1, 0, 0, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					RichText = true,
					Text = if #tools > 0 then table.concat(tools, ",  ") else "Nothing",
					TextSize = 12,
					TextWrapped = true,
					TextColor3 = if #tools > 0 then Theme.muted else Theme.faint,
					FontFace = Theme.fonts.regular,
					Parent = row,
				})
			end
		end
		render()
		task.spawn(function()
			while self.enabled and self.maid == maid do
				task.wait(2)
				if self.enabled then
					render()
				end
			end
		end)
	end,
})
