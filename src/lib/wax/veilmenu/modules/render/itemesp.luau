--!strict
-- Labels on things you can pick up or use: dropped tools and interaction prompts.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local function inCharacter(object: Instance): boolean
	local model = object:FindFirstAncestorOfClass("Model")
	return model ~= nil and Players:GetPlayerFromCharacter(model) ~= nil
end

return Registry.define({
	name = "Item ESP",
	category = "Visuals",
	group = "World",
	icon = "backpack",
	persist = true,
	description = "See dropped tools and things you can interact with, through walls.",
	settings = {
		{ id = "tools", kind = "toggle", label = "Dropped tools", default = true },
		{ id = "prompts", kind = "toggle", label = "Interaction prompts", default = true },
		{ id = "range", kind = "slider", label = "Range", default = 300, min = 50, max = 2000, step = 50, suffix = " studs" },
	} :: { any },
	enable = function(self: any, maid: any)
		local tags: { [Instance]: any } = {}

		local function remove(object: Instance)
			local tag = tags[object]
			if tag then
				tag.gui:Destroy()
				tags[object] = nil
			end
		end

		local function add(object: Instance)
			if tags[object] then
				return
			end
			local kind: string? = nil
			local adornee: Instance? = nil
			local text = ""
			if object:IsA("Tool") and not inCharacter(object) then
				local handle = object:FindFirstChild("Handle") or object:FindFirstChildWhichIsA("BasePart")
				if handle then
					kind, adornee, text = "tools", handle, object.Name
				end
			elseif object:IsA("ProximityPrompt") then
				local prompt = object :: ProximityPrompt
				local parent = prompt.Parent
				if parent and (parent:IsA("BasePart") or parent:IsA("Attachment")) and not inCharacter(prompt) then
					local action = prompt.ActionText ~= "" and prompt.ActionText or "Interact"
					kind, adornee, text = "prompts", parent, if prompt.ObjectText ~= "" then `{action} · {prompt.ObjectText}` else action
				end
			end
			if not kind or not adornee then
				return
			end
			local gui = kit.new("BillboardGui", {
				Name = "VeilItem",
				Adornee = adornee,
				AlwaysOnTop = true,
				LightInfluence = 0,
				Size = UDim2.fromOffset(220, 22),
				StudsOffset = Vector3.new(0, 1.5, 0),
				Enabled = false,
				Parent = hud.world,
			})
			local pill = kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 22),
				BackgroundColor3 = Theme.bg,
				BackgroundTransparency = 0.2,
				Parent = gui,
			}, { kit.round(), kit.stroke(), kit.pad(8, 10, 0, 0), kit.list(6, true, nil, Enum.VerticalAlignment.Center) })
			kit.icon(pill, if kind == "tools" then "backpack" else "cursor-stars", 14, Theme.muted).LayoutOrder = 1
			local label = kit.new("TextLabel", {
				LayoutOrder = 2,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 22),
				Text = text,
				TextSize = 11.5,
				Parent = pill,
			})
			local distance = kit.new("TextLabel", {
				LayoutOrder = 3,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 22),
				TextSize = 10.5,
				TextColor3 = Theme.faint,
				FontFace = Theme.fonts.mono,
				Parent = pill,
			})
			tags[object] = { gui = gui, kind = kind, adornee = adornee, label = label, distance = distance }
		end

		task.spawn(function()
			for i, object in workspace:GetDescendants() do
				if not self.enabled then
					return
				end
				add(object)
				if i % 4000 == 0 then
					task.wait()
				end
			end
		end)
		maid:Give(workspace.DescendantAdded:Connect(function(object)
			task.defer(add, object)
		end))
		maid:Give(workspace.DescendantRemoving:Connect(remove))
		maid:Give(function()
			for object in tags do
				remove(object)
			end
		end)

		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < 0.25 then
				return
			end
			elapsed = 0
			local camera = util.camera().CFrame.Position
			for object, tag in tags do
				local position = if tag.adornee:IsA("Attachment") then (tag.adornee :: Attachment).WorldPosition else (tag.adornee :: BasePart).Position
				local d = (position - camera).Magnitude
				local wanted = self:Get(tag.kind) and d <= self:Get("range") and not (tag.kind == "tools" and inCharacter(object))
				tag.gui.Enabled = wanted
				if wanted then
					tag.distance.Text = `{math.floor(d)}m`
				end
			end
		end))
	end,
})
