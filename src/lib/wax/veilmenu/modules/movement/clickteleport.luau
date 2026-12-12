--!strict
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")

-- A ring that spreads out and fades where you land.
local function ripple(position: Vector3)
	local ring = Instance.new("Part")
	ring.Name = "VeilRipple"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Theme.text
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.15, 1, 1)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	local info = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = Vector3.new(0.05, 9, 9), Transparency = 1 }):Play()
	task.delay(0.65, function()
		ring:Destroy()
	end)
end

return Registry.define({
	name = "Click Teleport",
	category = "Movement",
	group = "Getting around",
	icon = "person-teleport",
	description = "Hold the modifier and click somewhere to go there.",
	settings = {
		{ id = "modifier", kind = "choice", label = "Hold", default = "Ctrl", options = { "Ctrl", "Alt", "Nothing" } },
		{ id = "method", kind = "choice", label = "Travel", default = "Glide", options = { "Glide", "Instant" } },
		{ id = "ripple", kind = "toggle", label = "Ripple where you land", default = true },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 or util.typing() then
				return
			end
			local modifier = self:Get("modifier")
			if modifier == "Ctrl" and not (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
				return
			elseif modifier == "Alt" and not (UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt) or UserInputService:IsKeyDown(Enum.KeyCode.RightAlt)) then
				return
			end
			local hit = util.mouseHit(3000)
			local root = util.root()
			if not hit or not root then
				return
			end
			local destination = hit.Position + hit.Normal * 0.5 + Vector3.new(0, 3, 0)
			local goal = CFrame.new(destination) * root.CFrame.Rotation
			if self:Get("ripple") then
				ripple(hit.Position)
			end
			if self:Get("method") == "Glide" then
				local distance = (destination - root.Position).Magnitude
				local tween = TweenService:Create(root, TweenInfo.new(math.clamp(distance / 400, 0.12, 0.5), Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { CFrame = goal })
				tween:Play()
				tween.Completed:Once(function()
					root.AssemblyLinearVelocity = Vector3.zero
				end)
			else
				util.teleport(goal)
			end
		end))
	end,
})
