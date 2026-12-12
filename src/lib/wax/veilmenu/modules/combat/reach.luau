--!strict
-- Reach (Infinite Yield 6.5's "reach" and "boxreach", MIT, (c) 2026 EdgeIY): stretch your held tool's handle so it
-- touches players further away. Works in games that judge melee hits by touch on the client's side.
local Registry = require("../../core/registry")
local util = require("../../core/util")
local hud = require("../../ui/hud")

return Registry.define({
	name = "Reach",
	category = "Combat",
	group = "Melee",
	icon = "arrow-up-from-line",
	description = "Longer melee reach: your tool's handle stretches out in front of you.",
	settings = {
		{ id = "shape", kind = "choice", label = "Shape", default = "Line", options = { "Line", "Box" } },
		{ id = "length", kind = "slider", label = "Reach", default = 20, min = 4, max = 60, step = 1, suffix = " studs" },
		{ id = "show", kind = "toggle", label = "Show the reach", default = true },
	} :: { any },
	info = function(self: any): string?
		return `{self:Get("length")}`
	end,
	enable = function(self: any, maid: any)
		local saved: { [Tool]: { any } } = {}
		local outline: SelectionBox? = nil
		local function restore(tool: Tool)
			local s = saved[tool]
			local handle = tool:FindFirstChild("Handle")
			if s and handle and handle:IsA("BasePart") then
				local part = handle :: BasePart
				part.Size = s[1]
				part.Massless = s[2]
				tool.GripPos = s[3]
			end
			saved[tool] = nil
		end
		local function apply(tool: Tool)
			local handle = tool:FindFirstChild("Handle")
			if not handle or not handle:IsA("BasePart") then
				return
			end
			local part = handle :: BasePart
			if not saved[tool] then
				saved[tool] = { part.Size, part.Massless, tool.GripPos }
			end
			local n = self:Get("length")
			part.Massless = true
			if self:Get("shape") == "Box" then
				part.Size = Vector3.new(n, n, n)
			else
				part.Size = Vector3.new(0.5, 0.5, n)
				tool.GripPos = Vector3.new(0, 0, 0)
			end
			if self:Get("show") then
				if not outline then
					local box = Instance.new("SelectionBox")
					box.LineThickness = 0.02
					box.Transparency = 0.5
					box.Parent = hud.world
					outline = box
				end
				(outline :: SelectionBox).Adornee = part
			end
		end
		util.onCharacter(maid, function(character, life)
			for _, child in character:GetChildren() do
				if child:IsA("Tool") then
					apply(child :: Tool)
				end
			end
			life:Give(character.ChildAdded:Connect(function(child)
				if child:IsA("Tool") then
					task.defer(apply, child :: Tool)
				end
			end))
			life:Give(character.ChildRemoved:Connect(function(child)
				if child:IsA("Tool") then
					restore(child :: Tool)
					if outline then
						outline.Adornee = nil
					end
				end
			end))
		end)
		self.reapply = function()
			local character = util.character()
			if character then
				for _, child in character:GetChildren() do
					if child:IsA("Tool") then
						apply(child :: Tool)
					end
				end
			end
		end
		maid:Give(function()
			for tool in saved do
				restore(tool)
			end
			if outline then
				outline:Destroy()
			end
			self.reapply = nil
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.reapply then
			self.reapply()
		end
	end,
})
