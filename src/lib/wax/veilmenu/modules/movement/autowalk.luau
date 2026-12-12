--!strict
-- Auto Walk: keep walking forward (where the camera faces) without holding a key.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Auto Walk",
	category = "Movement",
	group = "Moving",
	icon = "person-walking-dual-chevrons-horizontal",
	description = "Keep walking forward the way the camera faces, hands free.",
	settings = {
		{ id = "jump", kind = "toggle", label = "Jump over things", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.Heartbeat:Connect(function()
			local humanoid = util.humanoid()
			if not humanoid then
				return
			end
			local look = util.camera().CFrame.LookVector
			humanoid:Move(Vector3.new(look.X, 0, look.Z).Unit, false)
			if self:Get("jump") and humanoid.FloorMaterial ~= Enum.Material.Air then
				local root = util.root()
				local character = util.character()
				if root and character then
					local params = RaycastParams.new()
					params.FilterDescendantsInstances = { character }
					local ahead = workspace:Raycast(root.Position - Vector3.new(0, 1.5, 0), Vector3.new(look.X, 0, look.Z).Unit * 3, params)
					if ahead then
						humanoid.Jump = true
					end
				end
			end
		end))
	end,
})
