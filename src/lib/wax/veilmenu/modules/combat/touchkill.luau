--!nonstrict
-- Touch Kill: your held weapon "touches" every enemy in range from where you stand, so swords and other touch
-- weapons hit them without you going near (Infinite Yield's handlekill). Needs firetouchinterest.
local RunService = game:GetService("RunService")
local Registry = require("../../core/registry")
local env = require("../../core/env")
local util = require("../../core/util")
local targeting = require("./targeting")

return Registry.define({
	name = "Touch Kill",
	category = "Combat",
	group = "Melee",
	icon = "sword",
	description = "Your sword hits every enemy in range without you moving. Needs a touch weapon in hand.",
	settings = {
		{ id = "range", kind = "slider", label = "Range", default = 25, min = 5, max = 1000, step = 5, suffix = " studs" },
		{ id = "swing", kind = "toggle", label = "Swing while it does", default = true },
		{ id = "teammates", kind = "toggle", label = "Teammates too", default = false },
	} :: { any },
	enable = function(self: any, maid: any)
		local touch = env.get("firetouchinterest")
		if type(touch) ~= "function" then
			error("this executor has no firetouchinterest")
		end
		local last = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			if os.clock() - last < 0.1 then
				return
			end
			last = os.clock()
			local character = util.character()
			local tool = character and character:FindFirstChildOfClass("Tool")
			local handle = tool and tool:FindFirstChild("Handle")
			if not handle then
				return
			end
			local me = util.root()
			for _, p in targeting.enemies(self:Get("teammates")) do
				local them = util.root(p)
				if me and them and (them.Position - me.Position).Magnitude <= self:Get("range") then
					if self:Get("swing") then
						tool:Activate()
					end
					for _, part in p.Character:GetChildren() do
						if part:IsA("BasePart") then
							pcall(touch, handle, part, 0)
							pcall(touch, handle, part, 1)
						end
					end
				end
			end
		end))
	end,
})
