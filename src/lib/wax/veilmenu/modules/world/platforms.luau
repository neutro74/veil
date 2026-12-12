--!strict
-- Platforms: press a key to put a platform under your feet: build bridges across gaps, stairs into the sky, or
-- a floor over lava. Only you see them, but you stand on them.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Platforms",
	category = "World",
	group = "Map",
	icon = "square-thick-line-bottom",
	description = "A key that puts a platform under your feet: bridges, stairs, floors over lava.",
	settings = {
		{ id = "place", kind = "key", label = "Place one", default = "C" },
		{ id = "size", kind = "slider", label = "Size", default = 8, min = 3, max = 30, step = 1, suffix = " studs" },
		{ id = "keep", kind = "slider", label = "Keep the last", default = 20, min = 1, max = 100, step = 1 },
		{
			id = "clear",
			kind = "action",
			label = "Remove them all",
			icon = "trash-can",
			default = false,
			run = function(self: any)
				if self.clear then
					self.clear()
				end
			end,
		},
	} :: { any },
	enable = function(self: any, maid: any)
		local placed: { Part } = {}
		local function clear()
			for _, p in placed do
				p:Destroy()
			end
			table.clear(placed)
		end
		self.clear = clear
		maid:Give(clear)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("place") then
				return
			end
			local root, humanoid = util.root(), util.humanoid()
			if not root or not humanoid then
				return
			end
			local size = self:Get("size")
			local p = Instance.new("Part")
			p.Name = "VeilPlatform"
			p.Anchored = true
			p.Size = Vector3.new(size, 0.6, size)
			p.Material = Enum.Material.SmoothPlastic
			p.Color = Color3.fromRGB(40, 42, 54)
			p.Transparency = 0.25
			p.CFrame = CFrame.new(root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2 + 0.3, 0)) * root.CFrame.Rotation
			p.Parent = workspace
			table.insert(placed, p)
			while #placed > self:Get("keep") do
				local oldest = table.remove(placed, 1)
				if oldest then
					oldest:Destroy()
				end
			end
		end))
	end,
})
