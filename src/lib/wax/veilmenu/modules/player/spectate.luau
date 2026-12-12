--!strict
-- Spectate: watch other players through their eyes, flicking between them with keys.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Spectate",
	category = "Players",
	group = "Interact",
	icon = "eye",
	description = "Watch other players, switching between them with the arrow keys.",
	settings = {
		{ id = "nextKey", kind = "key", label = "Next", default = "Right" },
		{ id = "prevKey", kind = "key", label = "Previous", default = "Left" },
	} :: { any },
	info = function(self: any): string?
		return if self.watching then self.watching.DisplayName else nil
	end,
	enable = function(self: any, maid: any)
		local index = 1
		local layer = maid:Give(hud.layer("Spectate", 4))
		local bar = kit.new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -40), Size = UDim2.fromOffset(280, 44), BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.1, Parent = layer }, { kit.corner(12), kit.stroke() })
		local label = kit.new("TextLabel", { Size = UDim2.fromScale(1, 1), TextSize = 14, FontFace = Theme.fonts.semibold, TextXAlignment = Enum.TextXAlignment.Center, Parent = bar })
		local function others(): { Player }
			local list = {}
			for _, p in Players:GetPlayers() do
				if p ~= util.player and util.humanoid(p) then
					table.insert(list, p)
				end
			end
			return list
		end
		local function show()
			local list = others()
			if #list == 0 then
				self.watching = nil
				label.Text = "No one to watch"
				return
			end
			index = (index - 1) % #list + 1
			local p = list[index]
			self.watching = p
			local h = util.humanoid(p)
			if h then
				util.camera().CameraSubject = h
			end
			label.Text = `←  {p.DisplayName}  ({index}/{#list})  →`
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() then
				return
			end
			if input.KeyCode.Name == self:Get("nextKey") then
				index += 1
				show()
			elseif input.KeyCode.Name == self:Get("prevKey") then
				index -= 1
				show()
			end
		end))
		-- Keep watching through their respawns.
		maid:Give(RunService.Heartbeat:Connect(function()
			local p = self.watching
			local h = if p then util.humanoid(p) else nil
			if h and util.camera().CameraSubject ~= h then
				util.camera().CameraSubject = h
			end
		end))
		show()
		maid:Give(function()
			self.watching = nil
			local mine = util.humanoid()
			if mine then
				util.camera().CameraSubject = mine
			end
		end)
	end,
})
