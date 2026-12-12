--!strict
-- Barriers: walk through the map's barriers, borders and blocked-off areas (parts named like barrier, border,
-- wall, blocker or anti-cheat), on your screen. Your client decides what you collide with.
local Registry = require("../../core/registry")

return Registry.define({
	name = "Barriers",
	category = "World",
	group = "Map",
	icon = "square-dashed-person-standing",
	description = "Walk through barriers, map borders and blocked-off areas.",
	settings = {
		{ id = "names", kind = "text", label = "Parts named", default = "barrier, border, blocker, boundary, invisiblewall, invis, wall, block", placeholder = "barrier, border" },
		{ id = "invisibleOnly", kind = "toggle", label = "Only invisible ones", default = true, hint = "Visible walls named 'wall' are usually real walls; this leaves those alone." },
	} :: { any },
	info = function(self: any): string?
		return if self.count then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local words = {}
		for w in self:Get("names"):lower():gmatch("[^,%s]+") do
			table.insert(words, w)
		end
		local changed: { [BasePart]: boolean } = {}
		self.count = 0
		local function consider(inst: Instance)
			if not inst:IsA("BasePart") then
				return
			end
			local part = inst :: BasePart
			if not part.CanCollide or (self:Get("invisibleOnly") and part.Transparency < 0.9) then
				return
			end
			local name = part.Name:lower()
			for _, w in words do
				if name:find(w, 1, true) then
					changed[part] = true
					part.CanCollide = false
					self.count += 1
					return
				end
			end
		end
		for _, inst in workspace:GetDescendants() do
			consider(inst)
		end
		maid:Give(workspace.DescendantAdded:Connect(consider))
		maid:Give(function()
			for part in changed do
				if part.Parent then
					part.CanCollide = true
				end
			end
			self.count = nil
		end)
	end,
	changed = function(self: any)
		self:SetEnabled(false)
		self:SetEnabled(true)
	end,
})
