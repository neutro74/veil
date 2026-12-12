--!nonstrict
-- Ragdoll: press a key to go limp and tumble like a ragdoll (everyone sees it); press again to get back up.
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Ragdoll",
	category = "Character",
	group = "Body",
	icon = "person-falling",
	description = "A key to go limp and tumble like a ragdoll; again to get up.",
	settings = {
		{ id = "flop", kind = "key", label = "Key", default = "J" },
	} :: { any },
	enable = function(self: any, maid: any)
		local limp: { { any } } = {}
		local function getUp()
			for _, e in limp do
				if e[1].Parent then
					e[1].Enabled = true
				end
				e[2]:Destroy()
				e[3]:Destroy()
				e[4]:Destroy()
			end
			table.clear(limp)
			local h = util.humanoid()
			if h then
				h.PlatformStand = false
				h:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end
		maid:Give(getUp)
		maid:Give(UserInputService.InputBegan:Connect(function(input, processed)
			if processed or util.typing() or input.KeyCode.Name ~= self:Get("flop") then
				return
			end
			if #limp > 0 then
				getUp()
				return
			end
			local character, h = util.character(), util.humanoid()
			if not character or not h then
				return
			end
			h.PlatformStand = true
			for _, m in character:GetDescendants() do
				if m:IsA("Motor6D") and m.Part0 and m.Part1 and m.Name ~= "RootJoint" and m.Name ~= "Root" then
					local a0 = Instance.new("Attachment")
					a0.CFrame = m.C0
					a0.Parent = m.Part0
					local a1 = Instance.new("Attachment")
					a1.CFrame = m.C1
					a1.Parent = m.Part1
					local socket = Instance.new("BallSocketConstraint")
					socket.Attachment0, socket.Attachment1 = a0, a1
					socket.LimitsEnabled, socket.UpperAngle = true, 70
					socket.Parent = m.Part0
					m.Enabled = false
					table.insert(limp, { m, socket, a0, a1 })
				end
			end
			local root = util.root()
			if root then
				root.AssemblyLinearVelocity += root.CFrame.LookVector * 18 + Vector3.new(0, 10, 0)
			end
		end))
	end,
})
