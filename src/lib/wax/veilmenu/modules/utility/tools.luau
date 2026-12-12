--!strict
-- Tools, from Infinite Yield 6.5 (MIT, (c) 2026 EdgeIY, see THIRD_PARTY): equip everything ("equiptools"), use
-- everything at once ("usetools"), and pick up dropped tools from across the map ("grabtools").
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")

local function backpack(): Instance?
	return util.player:FindFirstChildOfClass("Backpack")
end

return Registry.define({
	name = "Tools",
	category = "Utility",
	group = "Game",
	icon = "backpack",
	toggleable = false,
	description = "Equip or use every tool you have, and grab dropped ones.",
	settings = {
		{
			id = "equip",
			kind = "action",
			label = "Equip all",
			default = false,
			run = function()
				local character = util.character()
				local bag = backpack()
				if character and bag then
					for _, tool in bag:GetChildren() do
						if tool:IsA("Tool") then
							tool.Parent = character
						end
					end
				end
			end,
		},
		{
			id = "use",
			kind = "action",
			label = "Use all",
			default = false,
			run = function()
				local character = util.character()
				if character then
					for _, tool in character:GetChildren() do
						if tool:IsA("Tool") then
							pcall(function()
								(tool :: Tool):Activate()
							end)
						end
					end
				end
			end,
		},
		{
			id = "grab",
			kind = "action",
			label = "Grab dropped",
			default = false,
			run = function()
				local touch = env.get("firetouchinterest")
				local root = util.root()
				local humanoid = util.humanoid()
				if not root or not humanoid then
					return
				end
				local count = 0
				for _, object in workspace:GetChildren() do
					if object:IsA("Tool") then
						local handle = object:FindFirstChild("Handle")
						if handle and handle:IsA("BasePart") then
							count += 1
							if type(touch) == "function" then
								pcall(touch, root, handle, 0)
								pcall(touch, root, handle, 1)
							else
								pcall(function()
									humanoid:EquipTool(object :: Tool)
								end)
							end
						end
					end
				end
				Registry.notify("Tools", if count > 0 then `Tried to pick up {count} tool(s).` else "No dropped tools here.")
			end,
		},
		{
			id = "unequip",
			kind = "action",
			label = "Unequip",
			default = false,
			run = function()
				local humanoid = util.humanoid()
				if humanoid then
					humanoid:UnequipTools()
				end
			end,
		},
	} :: { any },
})
