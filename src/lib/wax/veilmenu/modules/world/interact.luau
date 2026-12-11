--!strict
local Registry = require("../../core/registry")

return Registry.define({
	name = "Instant Interact",
	category = "World",
	icon = "cursor-stars",
	persist = true,
	description = "Skip the hold on prompts, and reach them from further away.",
	settings = {
		{ id = "reach", kind = "slider", label = "Reach", default = 1, min = 1, max = 4, step = 0.5, suffix = "×" },
	} :: { any },
	enable = function(self: any, maid: any)
		local prompts: { [ProximityPrompt]: { number } } = {}
		local function apply(object: Instance)
			if not object:IsA("ProximityPrompt") then
				return
			end
			local prompt = object :: ProximityPrompt
			if not prompts[prompt] then
				prompts[prompt] = { prompt.HoldDuration, prompt.MaxActivationDistance }
			end
			local saved = prompts[prompt]
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = saved[2] * self:Get("reach")
		end
		for _, object in workspace:GetDescendants() do
			apply(object)
		end
		maid:Give(workspace.DescendantAdded:Connect(apply))
		self.reapply = function()
			for prompt in prompts do
				apply(prompt)
			end
		end
		maid:Give(function()
			for prompt, saved in prompts do
				if prompt.Parent then
					prompt.HoldDuration = saved[1]
					prompt.MaxActivationDistance = saved[2]
				end
			end
		end)
	end,
	changed = function(self: any, _id: any, _value: any)
		if self.reapply then
			self.reapply()
		end
	end,
})
