--!strict
-- See through the map: every part that isn't a character turns see-through on your screen only.
local Players = game:GetService("Players")

local Registry = require("../../core/registry")

local function isCharacterPart(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	while model do
		if Players:GetPlayerFromCharacter(model) or model:FindFirstChildOfClass("Humanoid") then
			return true
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return false
end

return Registry.define({
	name = "X-Ray",
	category = "Visuals",
	group = "World",
	icon = "eye",
	description = "Make the map see-through. Only you see it.",
	settings = {
		{ id = "amount", kind = "slider", label = "See-through", default = 60, min = 20, max = 95, step = 5, suffix = "%" },
	} :: { any },
	info = function(self: any)
		return `{self:Get("amount")}%`
	end,
	enable = function(self: any, maid: any)
		local parts: { [BasePart]: boolean } = {}
		local function apply(object: Instance)
			if not object:IsA("BasePart") then
				return
			end
			local part = object :: BasePart
			if part.Transparency < 1 and not isCharacterPart(part) then
				parts[part] = true
				part.LocalTransparencyModifier = self:Get("amount") / 100
			end
		end
		-- Big maps have tens of thousands of parts: spread the first pass over a few frames.
		task.spawn(function()
			local all = workspace:GetDescendants()
			for i, object in all do
				if not self.enabled then
					return
				end
				apply(object)
				if i % 3000 == 0 then
					task.wait()
				end
			end
		end)
		maid:Give(workspace.DescendantAdded:Connect(apply))
		self.reapply = function()
			for part in parts do
				part.LocalTransparencyModifier = self:Get("amount") / 100
			end
		end
		maid:Give(function()
			for part in parts do
				if part.Parent then
					part.LocalTransparencyModifier = 0
				end
			end
			table.clear(parts)
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.reapply then
			self.reapply()
		end
	end,
})
