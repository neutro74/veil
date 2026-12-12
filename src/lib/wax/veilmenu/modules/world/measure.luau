--!strict
-- Measure: click two points to see the distance between them (and the height difference), drawn in the world.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")
local kit = require("../../ui/kit")
local Theme = require("../../core/theme")

return Registry.define({
	name = "Measure",
	category = "World",
	group = "Map",
	icon = "ruler",
	description = "Alt-click two points to see how far apart (and how much higher) they are.",
	settings = {} :: { any },
	enable = function(_self: any, maid: any)
		local first: Vector3? = nil
		local drawn: { Instance } = {}
		local function clear()
			for _, d in drawn do
				d:Destroy()
			end
			table.clear(drawn)
		end
		maid:Give(clear)
		local function dot(at: Vector3)
			local s = Instance.new("SphereHandleAdornment")
			s.Adornee, s.CFrame, s.Radius, s.AlwaysOnTop = workspace.Terrain, CFrame.new(at), 0.35, true
			s.Color3 = Color3.fromRGB(236, 236, 241)
			s.Parent = hud.world
			table.insert(drawn, s)
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 or not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) then
				return
			end
			local hit = util.mouseHit()
			if not hit then
				return
			end
			if not first then
				clear()
				first = hit.Position
				dot(hit.Position)
				return
			end
			local a, b = first :: Vector3, hit.Position
			first = nil
			dot(b)
			local line = Instance.new("LineHandleAdornment")
			line.Adornee, line.AlwaysOnTop, line.Thickness = workspace.Terrain, true, 3
			line.CFrame = CFrame.lookAt(a, b)
			line.Length = (b - a).Magnitude
			line.Color3 = Color3.fromRGB(236, 236, 241)
			line.Parent = hud.world
			table.insert(drawn, line)
			local anchor = util.anchor((a + b) / 2)
			table.insert(drawn, anchor)
			local tag = kit.new("BillboardGui", { AlwaysOnTop = true, Size = UDim2.fromOffset(200, 34), Adornee = anchor, Parent = hud.world })
			kit.new("TextLabel", { Size = UDim2.fromScale(1, 1), Text = string.format("%.1f studs\n%+.1f high", (b - a).Magnitude, b.Y - a.Y), TextSize = 13, FontFace = Theme.fonts.semibold, TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Center, Parent = tag })
			table.insert(drawn, tag)
		end))
	end,
})
