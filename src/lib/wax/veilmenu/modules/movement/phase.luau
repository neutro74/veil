--!strict
-- Phase: press a key to blink a few studs forward, straight through walls.
local UserInputService = game:GetService("UserInputService")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Phase",
	category = "Movement",
	group = "Getting around",
	icon = "person-teleport",
	description = "Press a key to blink forward through walls.",
	settings = {
		{ id = "blink", kind = "key", label = "Blink key", default = "V" },
		{ id = "distance", kind = "slider", label = "Distance", default = 8, min = 2, max = 40, step = 1, suffix = " studs" },
		{ id = "aim", kind = "choice", label = "Direction", default = "Where you face", options = { "Where you face", "Where the camera looks" } },
	} :: { any },
	enable = function(self: any, maid: any)
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("blink") then
				return
			end
			local root = util.root()
			local character = util.character()
			if not root or not character then
				return
			end
			local look = if self:Get("aim") == "Where you face" then root.CFrame.LookVector else util.camera().CFrame.LookVector
			if self:Get("aim") == "Where you face" then
				look = Vector3.new(look.X, 0, look.Z).Unit
			end
			overlap.FilterDescendantsInstances = { character }
			-- The furthest spot up to the distance where you'd fit.
			local distance = self:Get("distance")
			for d = distance, 2, -1 do
				local spot = root.Position + look * d
				local inside = workspace:GetPartBoundsInBox(CFrame.new(spot), Vector3.new(2, 4.5, 1.5), overlap)
				local solid = false
				for _, part in inside do
					if part.CanCollide then
						solid = true
						break
					end
				end
				if not solid then
					root.CFrame = root.CFrame.Rotation + spot
					return
				end
			end
		end))
	end,
})
