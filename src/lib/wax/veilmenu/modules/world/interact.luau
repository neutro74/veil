--!strict
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

return Registry.define({
	name = "Instant Interact",
	category = "World",
	group = "Map",
	icon = "cursor-stars",
	persist = true,
	description = "Skip the hold on prompts, and reach them from further away.",
	settings = {
		{ id = "reach", kind = "slider", label = "Reach", default = 1, min = 1, max = 4, step = 0.5, suffix = "×" },
		{ id = "range", kind = "slider", label = "Fire-all range", default = 30, min = 5, max = 500, step = 5, suffix = " studs" },
		{
			id = "prompts",
			kind = "action",
			label = "Fire prompts",
			icon = "cursor-stars",
			default = false,
			run = function(self: any)
				-- Infinite Yield's fireproximityprompts (MIT, (c) 2026 EdgeIY): every prompt in range, at once.
				local fire = env.get("fireproximityprompt")
				local root = util.root()
				if type(fire) ~= "function" or not root then
					Registry.notify("Instant Interact", "This executor can't fire prompts.", "bad")
					return
				end
				local n = 0
				for _, object in workspace:GetDescendants() do
					if object:IsA("ProximityPrompt") and (object :: ProximityPrompt).Enabled then
						local at = object.Parent
						local position = if at and at:IsA("BasePart") then (at :: BasePart).Position elseif at and at:IsA("Attachment") then (at :: Attachment).WorldPosition else nil
						if position and (position - root.Position).Magnitude <= self:Get("range") then
							n += 1
							pcall(fire, object)
						end
					end
				end
				Registry.notify("Instant Interact", `Fired {n} prompt(s).`)
			end,
		},
		{
			id = "clicks",
			kind = "action",
			label = "Fire click detectors",
			icon = "mouse-button-left",
			default = false,
			run = function(self: any)
				-- Infinite Yield's fireclickdetectors.
				local fire = env.get("fireclickdetector")
				local root = util.root()
				if type(fire) ~= "function" or not root then
					Registry.notify("Instant Interact", "This executor can't fire click detectors.", "bad")
					return
				end
				local n = 0
				for _, object in workspace:GetDescendants() do
					if object:IsA("ClickDetector") then
						local at = object.Parent
						if at and at:IsA("BasePart") and ((at :: BasePart).Position - root.Position).Magnitude <= self:Get("range") then
							n += 1
							pcall(fire, object)
						end
					end
				end
				Registry.notify("Instant Interact", `Fired {n} click detector(s).`)
			end,
		},
		{ id = "touchName", kind = "text", label = "Touch every part named", default = "coin", placeholder = "coin, chest, checkpoint" },
		{
			id = "touch",
			kind = "action",
			label = "Touch them all",
			icon = "hand-grip",
			default = false,
			run = function(self: any)
				-- Infinite Yield's firetouchinterests: collect every coin, claim every pad, from where you stand.
				local fire = env.get("firetouchinterest")
				local root = util.root()
				if type(fire) ~= "function" or not root then
					Registry.notify("Instant Interact", "This executor can't fire touches.", "bad")
					return
				end
				local words = {}
				for w in self:Get("touchName"):lower():gmatch("[^,]+") do
					table.insert(words, (w:gsub("^%s+", ""):gsub("%s+$", "")))
				end
				local n = 0
				for _, object in workspace:GetDescendants() do
					if object:IsA("TouchTransmitter") and object.Parent and object.Parent:IsA("BasePart") then
						local name = object.Parent.Name:lower()
						for _, w in words do
							if w ~= "" and name:find(w, 1, true) then
								n += 1
								pcall(fire, root, object.Parent, 0)
								pcall(fire, root, object.Parent, 1)
								break
							end
						end
					end
				end
				Registry.notify("Instant Interact", `Touched {n} part(s).`)
			end,
		},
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
