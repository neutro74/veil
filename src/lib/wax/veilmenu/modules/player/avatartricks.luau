--!strict
-- Avatar Tricks: headless, a Korblox leg, no accessories, a giant head or see-through limbs, on your screen.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Avatar Tricks",
	category = "Character",
	group = "Body",
	icon = "disguise-nose-glasses",
	persist = true,
	description = "Headless, a Korblox leg, no accessories, a big head or ghost limbs. Only you see it.",
	settings = {
		{ id = "headless", kind = "toggle", label = "Headless", default = true },
		{ id = "korblox", kind = "toggle", label = "Korblox leg", default = false },
		{ id = "accessories", kind = "toggle", label = "Hide accessories", default = false },
		{ id = "bighead", kind = "toggle", label = "Big head", default = false },
		{ id = "ghost", kind = "toggle", label = "See-through body", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local saved: { [Instance]: { [string]: any } } = {}
		local function set(obj: Instance, prop: string, value: any)
			local s = saved[obj]
			if not s then
				s = {}
				saved[obj] = s
			end
			if s[prop] == nil then
				s[prop] = (obj :: any)[prop]
			end
			if (obj :: any)[prop] ~= value then
				(obj :: any)[prop] = value
			end
		end
		local function restore(obj: Instance, prop: string)
			local s = saved[obj]
			if s and s[prop] ~= nil and obj.Parent then
				(obj :: any)[prop] = s[prop]
				s[prop] = nil
			end
		end
		maid:Give(function()
			for obj, props in saved do
				for prop, value in props do
					if obj.Parent then
						pcall(function()
							(obj :: any)[prop] = value
						end)
					end
				end
			end
		end)
		local elapsed = 0
		maid:Give(RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed < 0.2 then
				return
			end
			elapsed = 0
			local character = util.character()
			if not character then
				return
			end
			local head = character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				local face = head:FindFirstChildOfClass("Decal")
				if self:Get("headless") then
					set(head, "Transparency", 1)
					if face then
						set(face, "Transparency", 1)
					end
				else
					restore(head, "Transparency")
					if face then
						restore(face, "Transparency")
					end
				end
				local mesh = head:FindFirstChildOfClass("SpecialMesh")
				if self:Get("bighead") then
					if mesh then
						set(mesh, "Scale", Vector3.new(2.6, 2.6, 2.6))
					else
						set(head, "Size", Vector3.new(4, 4, 4))
					end
				else
					if mesh then
						restore(mesh, "Scale")
					end
					restore(head, "Size")
				end
			end
			for _, part in character:GetChildren() do
				if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Name ~= "Head" then
					local leg = part.Name == "RightUpperLeg" or part.Name == "RightLowerLeg" or part.Name == "RightFoot" or part.Name == "Right Leg"
					if self:Get("korblox") and leg then
						set(part, "Transparency", if part.Name == "RightUpperLeg" or part.Name == "Right Leg" then 0 else 1)
						set(part, "Color", Color3.fromRGB(30, 30, 36))
						set(part, "Material", Enum.Material.SmoothPlastic)
					elseif self:Get("ghost") then
						set(part, "Transparency", 0.75)
					else
						restore(part, "Transparency")
						restore(part, "Color")
						restore(part, "Material")
					end
				elseif part:IsA("Accessory") then
					local handle = part:FindFirstChild("Handle")
					if handle and handle:IsA("BasePart") then
						if self:Get("accessories") then
							set(handle, "Transparency", 1)
						else
							restore(handle, "Transparency")
						end
					end
				end
			end
		end))
	end,
})
