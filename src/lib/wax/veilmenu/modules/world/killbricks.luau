--!strict
-- Safe Touch: lava, kill bricks and damage parts stop touching you (on obbies and the like). Your client reports
-- your character's touches, so a part it can't touch never hurts you.
local Registry = require("../../core/registry")

return Registry.define({
	name = "Safe Touch",
	category = "World",
	group = "Map",
	icon = "shield-check",
	description = "Lava, kill bricks and damage parts can't touch you. Great on obbies.",
	settings = {
		{ id = "names", kind = "text", label = "Parts named", default = "kill, lava, death, dead, damage, hurt, acid, spike, laser, void", placeholder = "kill, lava, ..." },
		{ id = "red", kind = "toggle", label = "Also bright red neon parts", default = true, hint = "Most obbies make their kill bricks red neon." },
	} :: { any },
	info = function(self: any): string?
		return if self.count then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local words = {}
		for word in self:Get("names"):lower():gmatch("[^,%s]+") do
			table.insert(words, word)
		end
		local touched: { [BasePart]: boolean } = {}
		self.count = 0
		local function deadly(part: BasePart): boolean
			if not part.CanTouch or not part:FindFirstChildOfClass("TouchTransmitter") then
				return false
			end
			local name = part.Name:lower()
			local parent = if part.Parent then part.Parent.Name:lower() else ""
			for _, word in words do
				if name:find(word, 1, true) or parent:find(word, 1, true) then
					return true
				end
			end
			if self:Get("red") and part.Material == Enum.Material.Neon then
				local c = part.Color
				return c.R > 0.6 and c.G < 0.3 and c.B < 0.3
			end
			return false
		end
		local function consider(inst: Instance)
			if inst:IsA("BasePart") and deadly(inst :: BasePart) then
				local part = inst :: BasePart
				touched[part] = true
				part.CanTouch = false
				self.count += 1
			elseif inst:IsA("TouchTransmitter") and inst.Parent and inst.Parent:IsA("BasePart") then
				consider(inst.Parent)
			end
		end
		for _, inst in workspace:GetDescendants() do
			consider(inst)
		end
		maid:Give(workspace.DescendantAdded:Connect(function(inst)
			task.defer(consider, inst)
		end))
		maid:Give(function()
			for part in touched do
				if part.Parent then
					part.CanTouch = true
				end
			end
			table.clear(touched)
			self.count = nil
		end)
	end,
	changed = function(self: any)
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})
