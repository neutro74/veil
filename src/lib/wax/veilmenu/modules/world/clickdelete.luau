--!strict
-- Click Delete (Infinite Yield 6.5's "clickdelete", MIT, (c) 2026 EdgeIY): hold the key and click a part to remove it
-- on your screen. Ctrl+Z brings back the last one.
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Click Delete",
	category = "World",
	group = "Map",
	icon = "trash-can",
	description = "Hold Ctrl and click a part to remove it on your screen. Ctrl+Z undoes.",
	settings = {
		{ id = "modifier", kind = "choice", label = "Hold", default = "Ctrl", options = { "Ctrl", "Alt", "Nothing" } },
		{
			id = "restore",
			kind = "action",
			label = "Put everything back",
			icon = "arrow-rotate-right",
			default = false,
			run = function(self: any)
				if self.restoreAll then
					self.restoreAll()
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return if self.removed and #self.removed > 0 then tostring(#self.removed) else nil
	end,
	enable = function(self: any, maid: any)
		-- { part, parent } in order, so they can come back.
		local removed: { { any } } = {}
		self.removed = removed
		local function held(): boolean
			local m = self:Get("modifier")
			if m == "Ctrl" then
				return UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			elseif m == "Alt" then
				return UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt)
			end
			return true
		end
		local function undo()
			local last = table.remove(removed)
			if last and last[2] and last[2].Parent then
				last[1].Parent = last[2]
			end
		end
		self.restoreAll = function()
			while #removed > 0 do
				undo()
			end
		end
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or util.typing() then
				return
			end
			if input.KeyCode == Enum.KeyCode.Z and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
				undo()
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not held() then
				return
			end
			local hit = util.mouseHit(5000)
			local part = if hit then hit.Instance else nil
			local mine = util.character()
			if part and part:IsA("BasePart") and not part:IsA("Terrain") and not (mine and part:IsDescendantOf(mine)) then
				local target = part :: Instance
				table.insert(removed, { target :: any, target.Parent })
				target.Parent = nil
			end
		end))
		maid:Give(function()
			self.restoreAll()
			self.restoreAll = nil
		end)
	end,
})
