--!strict
-- Invisible walls, kill bricks and triggers made visible (Infinite Yield 6.5's "invisibleparts", MIT, (c) 2026
-- EdgeIY), or removed on your screen ("deleteinvisparts").
local Registry = require("../../core/registry")
local Players = game:GetService("Players")

local function isCharacter(part: Instance): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	return model ~= nil and Players:GetPlayerFromCharacter(model) ~= nil
end

return Registry.define({
	name = "Invisible Parts",
	category = "World",
	group = "Map",
	icon = "eye",
	description = "Show the map's invisible walls and triggers, or take them away.",
	settings = {
		{ id = "mode", kind = "choice", label = "Do", default = "Show", options = { "Show", "Remove" } },
		{ id = "solid", kind = "toggle", label = "Only solid ones", default = false, hint = "Only parts you'd bump into (invisible walls), not touch triggers." },
	} :: { any },
	info = function(self: any): string?
		return if self.count and self.count > 0 then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local touched: { [BasePart]: { any } } = {}
		self.count = 0
		local function apply(object: Instance)
			if not object:IsA("BasePart") then
				return
			end
			local part = object :: BasePart
			if part.Transparency < 0.95 or touched[part] or isCharacter(part) then
				return
			end
			if self:Get("solid") and not part.CanCollide then
				return
			end
			touched[part] = { part.Transparency, part.Parent }
			self.count += 1
			if self:Get("mode") == "Remove" then
				part.Parent = nil
			else
				part.LocalTransparencyModifier = 0
				part.Transparency = 0.6
			end
		end
		task.spawn(function()
			for i, object in workspace:GetDescendants() do
				if not self.enabled then
					return
				end
				apply(object)
				if i % 4000 == 0 then
					task.wait()
				end
			end
		end)
		maid:Give(workspace.DescendantAdded:Connect(apply))
		maid:Give(function()
			for part, saved in touched do
				part.Transparency = saved[1]
				if part.Parent == nil and saved[2] and saved[2].Parent then
					part.Parent = saved[2]
				end
			end
			table.clear(touched)
			self.count = 0
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		task.defer(function()
			if self.enabled then
				self:SetEnabled(false, true)
				self:SetEnabled(true, true)
			end
		end)
	end,
})
