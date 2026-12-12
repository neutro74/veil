--!strict
-- Keystrokes: W A S D, Space and the mouse buttons on screen, lighting up as you press them (for clips).
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Keystrokes",
	category = "Visuals",
	group = "Screen",
	icon = "keyboard",
	persist = true,
	description = "Your keys and mouse buttons on screen, lighting up as you press them.",
	settings = {
		{ id = "where", kind = "choice", label = "Where", default = "Bottom left", options = { "Bottom left", "Bottom right", "Top left" } },
		{ id = "cps", kind = "toggle", label = "Clicks per second", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		local layer = maid:Give(hud.layer("Keystrokes", 3))
		local box = kit.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(152, 150), Parent = layer })
		local keys: { [string]: { frame: Frame, label: TextLabel } } = {}
		local function key(id: string, text: string, x: number, y: number, w: number)
			local f = kit.new("Frame", {
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(w, 44),
				BackgroundColor3 = Theme.bg,
				BackgroundTransparency = 0.25,
				Parent = box,
			}, { kit.corner(10), kit.stroke() })
			local l = kit.new("TextLabel", {
				Size = UDim2.fromScale(1, 1),
				Text = text,
				TextSize = 14,
				FontFace = Theme.fonts.semibold,
				TextColor3 = Theme.muted,
				TextXAlignment = Enum.TextXAlignment.Center,
				Parent = f,
			})
			keys[id] = { frame = f, label = l }
		end
		key("W", "W", 52, 0, 48)
		key("A", "A", 0, 50, 48)
		key("S", "S", 52, 50, 48)
		key("D", "D", 104, 50, 48)
		key("Space", "Space", 0, 100, 152)
		local mouse = kit.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 150), Size = UDim2.fromOffset(152, 44), Parent = box })
		local function button(id: string, x: number)
			local f = kit.new("Frame", { Position = UDim2.fromOffset(x, 6), Size = UDim2.fromOffset(74, 38), BackgroundColor3 = Theme.bg, BackgroundTransparency = 0.25, Parent = mouse }, { kit.corner(10), kit.stroke() })
			local l = kit.new("TextLabel", { Size = UDim2.fromScale(1, 1), Text = if id == "LMB" then "LMB" else "RMB", TextSize = 12.5, FontFace = Theme.fonts.semibold, TextColor3 = Theme.muted, TextXAlignment = Enum.TextXAlignment.Center, Parent = f })
			keys[id] = { frame = f, label = l }
		end
		button("LMB", 0)
		button("RMB", 78)
		box.Size = UDim2.fromOffset(152, 196)
		local clicks: { number } = {}
		local function light(id: string, on: boolean)
			local k = keys[id]
			if k then
				anim.to(k.frame, { BackgroundColor3 = if on then Theme.text else Theme.bg, BackgroundTransparency = if on then 0 else 0.25 }, anim.fast())
				anim.to(k.label, { TextColor3 = if on then Theme.bg else Theme.muted }, anim.fast())
			end
		end
		local function idOf(input: InputObject): string?
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				return "LMB"
			elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
				return "RMB"
			end
			local n = input.KeyCode.Name
			return if keys[n] then n else nil
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input)
			local id = idOf(input)
			if id then
				light(id, true)
				if id == "LMB" then
					table.insert(clicks, os.clock())
				end
			end
		end))
		maid:Give(UserInputService.InputEnded:Connect(function(input)
			local id = idOf(input)
			if id then
				light(id, false)
			end
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			local view = workspace.CurrentCamera.ViewportSize
			local where = self:Get("where")
			box.Position = if where == "Bottom right" then UDim2.fromOffset(view.X - 172, view.Y - 216)
				elseif where == "Top left" then UDim2.fromOffset(20, 90)
				else UDim2.fromOffset(20, view.Y - 216)
			local now = os.clock()
			while clicks[1] and now - clicks[1] > 1 do
				table.remove(clicks, 1)
			end
			keys.LMB.label.Text = if self:Get("cps") and #clicks > 0 then `{#clicks} cps` else "LMB"
		end))
	end,
})
