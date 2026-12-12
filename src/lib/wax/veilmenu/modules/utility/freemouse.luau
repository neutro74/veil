--!nonstrict
-- Free Mouse: unlocks and shows your cursor in games that trap it (first person, shift lock), while held or always.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")

return Registry.define({
	name = "Free Mouse",
	category = "Utility",
	group = "Client",
	icon = "cursor",
	description = "Unlock and show your cursor in games that trap it.",
	settings = {
		{ id = "hold", kind = "key", label = "Only while holding", default = "None" },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService:BindToRenderStep("VeilFreeMouse", Enum.RenderPriority.Last.Value, function()
			local key = self:Get("hold")
			if key ~= "None" and not UserInputService:IsKeyDown((Enum.KeyCode :: any)[key] or (Enum.KeyCode :: any).Unknown) then
				return
			end
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end) or function()
			RunService:UnbindFromRenderStep("VeilFreeMouse")
		end)
	end,
})
