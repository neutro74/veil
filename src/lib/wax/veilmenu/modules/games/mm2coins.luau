--!nonstrict
-- MM2 Coins: see the coins on the map, and collect them by gliding from one to the next (slowly enough that it
-- looks like running), optionally under the floor where nobody sees you.
local RunService = game:GetService("RunService")

local Registry = require("../../core/registry")
local util = require("../../core/util")
local marks = require("./marks")
local mm2 = require("./mm2")

local GOLD = Color3.fromRGB(255, 214, 102)

local function isCoin(inst: Instance): boolean
	return inst:IsA("BasePart") and inst.Name:find("Coin") ~= nil and inst:FindFirstChildOfClass("TouchTransmitter") ~= nil
end

return Registry.define({
	name = "Coins",
	category = "Games",
	game = mm2.GAME,
	games = { mm2.PLACE, 66654135 },
	icon = "circle-dollar-sign",
	description = "See every coin, and collect them for you.",
	settings = {
		{ id = "show", kind = "toggle", label = "Show coins", default = true },
		{ id = "farm", kind = "toggle", label = "Collect them", default = false },
		{ id = "speed", kind = "slider", label = "Speed", default = 24, min = 10, max = 80, step = 2, suffix = " studs/s", hint = "Much faster than running looks like teleporting, which games notice." },
		{ id = "under", kind = "toggle", label = "Travel under the floor", default = true },
		{ id = "resetFull", kind = "toggle", label = "Reset when my bag is full", default = false, hint = "Coins stop counting once the bag is full; resetting ends your round early so you're ready for the next." },
	} :: { any },
	info = function(self: any): string?
		if self.bag and self.bag[2] > 0 then
			return `{self.bag[1]}/{self.bag[2]}`
		end
		return if self.count then tostring(self.count) else nil
	end,
	enable = function(self: any, maid: any)
		local coins: { [BasePart]: any } = {}
		local function add(inst: Instance)
			if coins[inst :: BasePart] or not isCoin(inst) then
				return
			end
			local part = inst :: BasePart
			coins[part] = if self:Get("show") then marks.add(part, "", GOLD, false) else true
			local gone: RBXScriptConnection
			gone = part.AncestryChanged:Connect(function(_, parent)
				if not parent then
					gone:Disconnect()
					local m = coins[part]
					if type(m) == "table" then
						m.destroy()
					end
					coins[part] = nil
				end
			end)
			maid:Give(gone)
		end
		for _, inst in workspace:GetDescendants() do
			add(inst)
		end
		maid:Give(workspace.DescendantAdded:Connect(function(inst)
			task.defer(add, inst)
		end))
		-- The game reports the bag as coins come in (Remotes.Gameplay.CoinCollected: current, max).
		self.bag = { 0, 0 }
		pcall(function()
			local gameplay = (game:GetService("ReplicatedStorage") :: any).Remotes.Gameplay
			maid:Give(gameplay.CoinCollected.OnClientEvent:Connect(function(_, current, maximum)
				self.bag = { tonumber(current) or 0, tonumber(maximum) or 0 }
				if self:Get("resetFull") and self.bag[2] > 0 and self.bag[1] >= self.bag[2] then
					local h = util.humanoid()
					if h then
						h.Health = 0
					end
				end
			end))
			maid:Give(gameplay.CoinsStarted.OnClientEvent:Connect(function()
				self.bag = { 0, 0 }
			end))
		end)
		maid:Give(function()
			for _, m in coins do
				if type(m) == "table" then
					m.destroy()
				end
			end
			table.clear(coins)
			self.count = nil
		end)

		-- Farming: glide to the nearest coin with collisions off.
		maid:Give(RunService.Stepped:Connect(function()
			if not self:Get("farm") then
				return
			end
			local character = util.character()
			if character then
				for _, p in character:GetDescendants() do
					if p:IsA("BasePart") then
						(p :: BasePart).CanCollide = false
					end
				end
			end
		end))
		maid:Give(RunService.Heartbeat:Connect(function(dt: number)
			local n = 0
			for part in coins do
				if part.Transparency < 1 then
					n += 1
				end
			end
			self.count = n
			if not self:Get("farm") or (self.bag and self.bag[2] > 0 and self.bag[1] >= self.bag[2]) then
				return
			end
			local root = util.root()
			if not root then
				return
			end
			local best: BasePart? = nil
			local bestDistance = math.huge
			for part in coins do
				if part.Parent and part.Transparency < 1 then
					local d = (part.Position - root.Position).Magnitude
					if d < bestDistance then
						best, bestDistance = part, d
					end
				end
			end
			if not best then
				return
			end
			local goal = best.Position
			if self:Get("under") and bestDistance > 6 then
				goal -= Vector3.new(0, 6, 0)
			end
			local step = math.min(self:Get("speed") * dt, (goal - root.Position).Magnitude)
			local direction = goal - root.Position
			if direction.Magnitude > 0.01 then
				root.CFrame = CFrame.new(root.Position + direction.Unit * step) * root.CFrame.Rotation
			end
			root.AssemblyLinearVelocity = Vector3.zero
		end))
	end,
})
