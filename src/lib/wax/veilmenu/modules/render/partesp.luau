--!strict
-- Part ESP (Infinite Yield 6.5's "partesp", MIT, (c) 2026 EdgeIY): outline every part whose name contains the
-- text, through walls, with its name and distance. Good for finding coins, chests, keys and exits.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")
local controls = require("../../ui/controls")

local LIMIT = 150

return Registry.define({
	name = "Part ESP",
	category = "Visuals",
	group = "World",
	icon = "cube",
	description = "Outline parts by name through walls: coins, chests, keys, exits.",
	settings = {
		{ id = "query", kind = "text", label = "Names containing", default = "", placeholder = "coin, chest, key" },
		{ id = "color", kind = "color", label = "Colour", default = "Yellow" },
		{ id = "labels", kind = "toggle", label = "Names and distance", default = true },
		{
			id = "next",
			kind = "action",
			label = "Go to the next one",
			icon = "person-teleport",
			default = false,
			run = function(self: any)
				-- Nearest first, then onwards each press (Infinite Yield's gotopart).
				local list = {}
				for part in self.found or {} do
					if part.Parent then
						table.insert(list, part)
					end
				end
				if #list == 0 then
					Registry.notify("Part ESP", "Nothing marked yet. Turn it on and type some names.", "bad")
					return
				end
				local util = require("../../core/util")
				local root = util.root()
				if root then
					table.sort(list, function(a, b)
						return (a.Position - root.Position).Magnitude < (b.Position - root.Position).Magnitude
					end)
				end
				self.nextIndex = ((self.nextIndex or 0) % #list) + 1
				local part = list[if self.nextIndex == 1 then 1 else math.min(self.nextIndex, #list)]
				util.teleport(part.Position + Vector3.new(0, part.Size.Y / 2 + 3, 0))
			end,
		},
		{ id = "range", kind = "slider", label = "Range", default = 1000, min = 50, max = 5000, step = 50, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		return if self.count and self.count > 0 then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local marks: { [BasePart]: any } = {}
		self.found = marks
		self.count = 0
		local function terms(): { string }
			local out = {}
			for word in string.gmatch(string.lower(self:Get("query")), "[^,]+") do
				word = word:gsub("^%s+", ""):gsub("%s+$", "")
				if word ~= "" then
					table.insert(out, word)
				end
			end
			return out
		end
		local wanted = terms()
		local function unmark(part: BasePart)
			local mark = marks[part]
			if mark then
				mark.box:Destroy()
				if mark.tag then
					mark.tag:Destroy()
				end
				marks[part] = nil
				self.count -= 1
			end
		end
		local function consider(object: Instance)
			if not object:IsA("BasePart") or marks[object :: BasePart] or self.count >= LIMIT or #wanted == 0 then
				return
			end
			local part = object :: BasePart
			local name = string.lower(part.Name)
			local parent = part.Parent
			local parentName = if parent and parent:IsA("Model") then string.lower(parent.Name) else ""
			for _, word in wanted do
				if name:find(word, 1, true) or parentName:find(word, 1, true) then
					local box = Instance.new("BoxHandleAdornment")
					box.Adornee = part
					box.AlwaysOnTop = true
					box.ZIndex = 4
					box.Size = part.Size
					box.Transparency = 0.6
					box.Parent = hud.world
					local tag = nil
					if self:Get("labels") then
						tag = kit.new("BillboardGui", { Adornee = part, AlwaysOnTop = true, LightInfluence = 0, Size = UDim2.fromOffset(160, 16), StudsOffset = Vector3.new(0, part.Size.Y / 2 + 1, 0), Parent = hud.world })
						kit.new("TextLabel", { Size = UDim2.fromScale(1, 1), TextSize = 11, FontFace = Theme.fonts.mono, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.4, Parent = tag })
					end
					marks[part] = { box = box, tag = tag }
					self.count += 1
					part.AncestryChanged:Once(function()
						if not part:IsDescendantOf(workspace) then
							unmark(part)
						end
					end)
					return
				end
			end
		end
		local function scan()
			for part in marks do
				unmark(part)
			end
			wanted = terms()
			if #wanted == 0 then
				return
			end
			task.spawn(function()
				for i, object in workspace:GetDescendants() do
					if not self.enabled then
						return
					end
					consider(object)
					if i % 4000 == 0 then
						task.wait()
					end
				end
			end)
		end
		self.scan = scan
		scan()
		maid:Give(workspace.DescendantAdded:Connect(consider))
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.2 then
				return
			end
			elapsed = 0
			local camera = util.camera().CFrame.Position
			local color = controls.color(self:Get("color"))
			for part, mark in marks do
				local d = (part.Position - camera).Magnitude
				local shown = d <= self:Get("range")
				mark.box.Visible = shown
				mark.box.Color3 = color
				if mark.tag then
					mark.tag.Enabled = shown
					local label = mark.tag:FindFirstChildOfClass("TextLabel")
					if label then
						label.Text = `{part.Name}  {math.floor(d)}m`
						label.TextColor3 = color
					end
				end
			end
		end))
		maid:Give(function()
			for part in marks do
				unmark(part)
			end
			self.scan = nil
		end)
	end,
	changed = function(self: any, id: any, _value: any)
		if (id == "query" or id == "labels") and self.scan then
			self.scan()
		end
	end,
})
