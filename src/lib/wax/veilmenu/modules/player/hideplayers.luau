--!nonstrict
-- Hide Players: make everyone (or the people you pick) disappear from your screen. Handy for recording, or for
-- not seeing someone annoying.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Hide Players",
	category = "Players",
	group = "Interact",
	icon = "eye-slash",
	description = "Make everyone, or just the people you pick, invisible on your screen.",
	settings = {
		{ id = "everyone", kind = "toggle", label = "Everyone", default = true },
		{
			id = "who",
			kind = "playerlist",
			label = "Or just",
			default = "",
			buttons = {
				{
					icon = "eye-slash",
					hint = "Hide",
					active = function(self: any, name: string): boolean
						return self.data.hidden ~= nil and self.data.hidden[name] == true
					end,
					run = function(self: any, name: string)
						self.data.hidden = self.data.hidden or {}
						self.data.hidden[name] = if self.data.hidden[name] then nil else true
						Registry.Changed:Fire(self, "data", "hidden")
					end,
				},
			},
		},
	} :: { any },
	enable = function(self: any, maid: any)
		self.data.hidden = self.data.hidden or {}
		local touched: { [Instance]: boolean } = {}
		maid:Give(RunService.RenderStepped:Connect(function()
			for _, p in Players:GetPlayers() do
				if p == util.player or not p.Character then
					continue
				end
				local hide = self:Get("everyone") or self.data.hidden[p.Name] == true
				for _, d in p.Character:GetDescendants() do
					if d:IsA("BasePart") or d:IsA("Decal") then
						d.LocalTransparencyModifier = if hide then 1 else 0
						touched[d] = true
					end
				end
			end
		end))
		maid:Give(function()
			for d in touched do
				if d.Parent then
					d.LocalTransparencyModifier = 0
				end
			end
		end)
	end,
})
