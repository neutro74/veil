--!nonstrict
-- Explorer: browse everything in the game like Studio's explorer: open folders, see a thing's class and main
-- properties, copy its path, go to it, or remove it on your screen.
local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local env = require("../../core/env")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local anim = require("../../ui/anim")
local controls = require("../../ui/controls")
local Panel = require("../../ui/panel")

local ROOTS = { "Workspace", "Players", "Lighting", "ReplicatedStorage", "ReplicatedFirst", "StarterGui", "StarterPack", "StarterPlayer", "SoundService", "Teams", "Chat", "TextChatService" }
local PROPS = { "ClassName", "Name", "Position", "Size", "Transparency", "Anchored", "CanCollide", "Material", "Color", "Value", "Text", "Health", "MaxHealth", "WalkSpeed", "JumpPower", "Enabled", "Visible", "SoundId", "AnimationId", "Texture", "MeshId" }

local function path(inst: Instance): string
	local parts = {}
	local node: any = inst
	while node and node ~= game do
		local name = node.Name
		table.insert(parts, 1, if name:match("^[%a_][%w_]*$") then "." .. name else `[{string.format("%q", name)}]`)
		node = node.Parent
	end
	local first = parts[1] or ""
	return if first == ".Workspace" then "workspace" .. table.concat(parts, "", 2) else `game:GetService("{first:sub(2)}")` .. table.concat(parts, "", 2)
end

return Registry.define({
	name = "Explorer",
	category = "Utility",
	group = "Scripting",
	icon = "two-folders",
	description = "Browse everything in the game like Studio's explorer: properties, paths, go to it, remove it.",
	settings = {} :: { any },
	enable = function(self: any, maid: any)
		local panel = Panel.new({ name = "Explorer", title = "Explorer", icon = "two-folders", width = 720, height = 480, onClose = function()
			self:SetEnabled(false)
		end })
		maid:Give(panel.destroy)
		local tree = kit.new("ScrollingFrame", { Size = UDim2.new(0, 330, 1, 0), ScrollBarThickness = 3, Parent = panel.body }, { kit.pad(8, 8, 6, 10), kit.list(0) })
		kit.new("Frame", { Position = UDim2.fromOffset(330, 0), Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = Theme.line, BackgroundTransparency = Theme.lineAlpha, Parent = panel.body })
		local side = kit.new("ScrollingFrame", { Position = UDim2.fromOffset(331, 0), Size = UDim2.new(1, -331, 1, 0), ScrollBarThickness = 2, Parent = panel.body }, { kit.pad(16, 16, 12, 14), kit.list(6) })
		local open: { [Instance]: boolean } = {}
		local chosen: Instance? = nil
		local render: () -> ()

		local function showProps()
			for _, c in side:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			local inst = chosen
			if not inst then
				kit.new("TextLabel", { Size = UDim2.new(1, 0, 0, 40), Text = "Pick something on the left.", TextColor3 = Theme.faint, TextSize = 12.5, Parent = side })
				return
			end
			kit.new("TextLabel", { LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), Text = inst.Name, TextSize = 16, FontFace = Theme.fonts.bold, TextTruncate = Enum.TextTruncate.AtEnd, Parent = side })
			kit.new("TextLabel", { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Text = path(inst), TextSize = 11, TextWrapped = true, TextColor3 = Theme.faint, FontFace = Theme.fonts.mono, Parent = side })
			local order = 3
			for _, prop in PROPS do
				local ok, value = pcall(function()
					return (inst :: any)[prop]
				end)
				if ok and value ~= nil and typeof(value) ~= "Instance" and typeof(value) ~= "RBXScriptSignal" and type(value) ~= "function" then
					order += 1
					local row = kit.new("Frame", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 20), BackgroundTransparency = 1, Parent = side })
					kit.new("TextLabel", { Size = UDim2.new(0.4, 0, 1, 0), Text = prop, TextSize = 12, TextColor3 = Theme.muted, FontFace = Theme.fonts.regular, Parent = row })
					local text = if typeof(value) == "Vector3" then string.format("%.1f, %.1f, %.1f", value.X, value.Y, value.Z) else tostring(value)
					kit.new("TextLabel", { Position = UDim2.fromScale(0.4, 0), Size = UDim2.new(0.6, 0, 1, 0), Text = text, TextSize = 12, FontFace = Theme.fonts.mono, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row })
				end
			end
			order += 1
			controls.buttons(side, order, {
				{ label = "Copy path", icon = "two-stacked-squares", id = "copy" },
				{ label = "Go to it", icon = "person-teleport", id = "go" },
			}, function(s)
				if s.id == "copy" then
					local fn = env.get("setclipboard")
					if type(fn) == "function" then
						pcall(fn, path(inst))
						Registry.notify("Explorer", "Copied the path.", "good")
					end
				else
					local ok, at = pcall(function()
						return if inst:IsA("Model") then (inst :: Model):GetPivot().Position else (inst :: any).Position
					end)
					if ok and typeof(at) == "Vector3" then
						util.teleport(at + Vector3.new(0, 4, 0))
					end
				end
			end)
			order += 1
			controls.buttons(side, order, {
				{ label = "Remove (your screen)", icon = "trash-can", id = "remove" },
			}, function()
				pcall(function()
					inst:Destroy()
				end)
				chosen = nil
				render()
				showProps()
			end)
		end

		render = function()
			for _, c in tree:GetChildren() do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			local order = 0
			local function row(inst: Instance, depth: number)
				order += 1
				local hasKids = #inst:GetChildren() > 0
				local r = kit.new("TextButton", { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 24), BackgroundColor3 = Theme.surface2, BackgroundTransparency = if inst == chosen then 0 else 1, Parent = tree }, { kit.corner(6) })
				if hasKids then
					local chev = kit.icon(r, "chevron-small-right", 14, Theme.faint)
					chev.Position = UDim2.fromOffset(4 + depth * 14, 5)
					chev.Rotation = if open[inst] then 90 else 0
				end
				kit.new("TextLabel", { Position = UDim2.fromOffset(22 + depth * 14, 0), Size = UDim2.new(1, -30 - depth * 14, 1, 0), RichText = true, Text = `{inst.Name}  <font color="{Theme.hex(Theme.faint)}" size="11">{inst.ClassName}</font>`, TextSize = 12.5, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r })
				r.MouseEnter:Connect(function()
					if inst ~= chosen then
						anim.to(r, { BackgroundTransparency = 0.5 }, anim.fast())
					end
				end)
				r.MouseLeave:Connect(function()
					if inst ~= chosen then
						anim.to(r, { BackgroundTransparency = 1 }, anim.fast())
					end
				end)
				r.MouseButton1Click:Connect(function()
					chosen = inst
					if hasKids then
						open[inst] = not open[inst]
					end
					render()
					showProps()
				end)
				if open[inst] and order < 1500 then
					local kids = inst:GetChildren()
					table.sort(kids, function(a, b)
						return a.Name:lower() < b.Name:lower()
					end)
					for i, kid in kids do
						if i > 300 then
							break
						end
						row(kid, depth + 1)
					end
				end
			end
			for _, name in ROOTS do
				local ok, service = pcall(game.GetService, game, name)
				if ok and service then
					row(service, 0)
				end
			end
		end
		render()
		showProps()
		panel.button("arrow-rotate-right", "Refresh", render)
		-- Pick: the next thing you click in the world opens in the tree.
		local picking = false
		panel.button("cursor", "Pick from the world", function()
			picking = true
			Registry.notify("Explorer", "Click something in the world.")
		end)
		maid:Give(game:GetService("UserInputService").InputBegan:Connect(function(input, processed)
			if not picking or processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			picking = false
			local hit = util.mouseHit(3000)
			if hit then
				chosen = hit.Instance
				local node = hit.Instance.Parent
				while node and node ~= game do
					open[node] = true
					node = node.Parent
				end
				render()
				showProps()
			end
		end))
	end,
})
