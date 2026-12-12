--!strict
-- Fling. The two methods are Infinite Yield 6.5's (MIT License, (c) 2026 EdgeIY, see THIRD_PARTY), which work because
-- the server trusts your own character's physics:
--   Spin: your character, massless and noclipped, spins with a huge angular velocity; whoever it touches is thrown.
--   Walk: each physics step your velocity is spiked and then put back before the frame is drawn, so you look still
--         while anyone you walk into is launched.
-- While the module is on, the method runs; the player list's button takes you to someone for a moment.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Fling",
	category = "Player",
	icon = "double-chevron-large-right",
	description = "Throw whoever you touch. Pick someone to go to them, or fling everyone in turn.",
	settings = {
		{
			id = "target",
			kind = "playerlist",
			label = "Players",
			default = "",
			buttons = ({
				{
					icon = "arrow-up-from-line",
					hint = "Fling",
					active = function(self: any, name: string): boolean
						return self.visiting == name
					end,
					run = function(self: any, name: string)
						if not self.enabled then
							self:SetEnabled(true)
						end
						if self.visit then
							self.visit(name)
						end
					end,
				},
			} :: { any }),
		},
		{ id = "method", kind = "choice", label = "Method", default = "Spin", options = { "Spin", "Walk" } },
		{ id = "power", kind = "slider", label = "Power", default = 100, min = 10, max = 100, step = 5, suffix = "%" },
		{ id = "visitHeader", kind = "header", label = "Going to someone", default = false },
		{ id = "duration", kind = "slider", label = "Stay for", default = 2, min = 0.5, max = 6, step = 0.5, suffix = " s" },
		{ id = "back", kind = "toggle", label = "Come back afterwards", default = true },
		{
			id = "all",
			kind = "action",
			label = "Fling everyone",
			icon = "two-people",
			default = false,
			run = function(self: any)
				if not self.enabled then
					self:SetEnabled(true)
				end
				if self.visitAll then
					self.visitAll()
				end
			end,
		},
	} :: { any },
	info = function(self: any): string?
		return if self.visiting then self.visiting else self:Get("method")
	end,
	enable = function(self: any, maid: any)
		-- Noclip while flinging, so the spin or the spikes don't catch on your own surroundings.
		local touched: { [BasePart]: boolean } = {}
		maid:Give(RunService.Stepped:Connect(function()
			local character = util.character()
			if not character then
				return
			end
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					local p = part :: BasePart
					if p.CanCollide then
						touched[p] = true
						p.CanCollide = false
					end
				end
			end
		end))
		maid:Give(function()
			for part in touched do
				if part.Parent then
					part.CanCollide = true
				end
			end
		end)

		-- Spin: heavy, massless parts and a pulsing angular velocity (Infinite Yield's "fling").
		util.onCharacter(maid, function(character, life)
			local root = util.waitRoot(character)
			if not root then
				return
			end
			local saved: { [BasePart]: { any } } = {}
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					local p = part :: BasePart
					saved[p] = { p.CustomPhysicalProperties, p.Massless }
				end
			end
			local spinner: BodyAngularVelocity? = nil
			local function setSpin(on: boolean)
				if on and not spinner then
					for p in saved do
						if p.Parent then
							p.CustomPhysicalProperties = PhysicalProperties.new(100, 0.3, 0.5)
							p.Massless = true
							p.AssemblyLinearVelocity = Vector3.zero
						end
					end
					local s = Instance.new("BodyAngularVelocity")
					s.Name = "VeilSpin"
					s.MaxTorque = Vector3.new(0, math.huge, 0)
					s.P = math.huge
					s.Parent = root
					spinner = s
				elseif not on and spinner then
					spinner:Destroy()
					spinner = nil
					for p, values in saved do
						if p.Parent then
							p.CustomPhysicalProperties = values[1]
							p.Massless = values[2]
							p.AssemblyLinearVelocity = Vector3.zero
							p.AssemblyAngularVelocity = Vector3.zero
						end
					end
				end
			end
			life:Give(function()
				setSpin(false)
			end)
			local pulse = 0
			life:Give(RunService.Heartbeat:Connect(function(dt: number)
				local spinning = self:Get("method") == "Spin"
				setSpin(spinning)
				local s = spinner
				if s then
					-- On for 0.2 s, off for 0.1 s, as Infinite Yield does: steady spin is easier for games to catch.
					pulse = (pulse + dt) % 0.3
					s.AngularVelocity = if pulse < 0.2 then Vector3.new(0, 99999 * self:Get("power") / 100, 0) else Vector3.zero
				end
			end))
		end)

		-- Walk: spike the velocity for the physics step, restore it before drawing (Infinite Yield's "walkfling").
		local held: Vector3? = nil
		local wobble = 0.1
		maid:Give(RunService.Heartbeat:Connect(function()
			if self:Get("method") ~= "Walk" then
				return
			end
			local root = util.root()
			if root then
				local v = root.AssemblyLinearVelocity
				held = v
				local power = self:Get("power") / 100
				root.AssemblyLinearVelocity = v * 10000 * power + Vector3.new(0, 10000 * power, 0)
			end
		end))
		maid:Give(RunService.RenderStepped:Connect(function()
			local root = util.root()
			if held and root then
				root.AssemblyLinearVelocity = held
			end
		end))
		maid:Give(RunService.Stepped:Connect(function()
			local root = util.root()
			if held and root then
				root.AssemblyLinearVelocity = held + Vector3.new(0, wobble, 0)
				wobble = -wobble
			end
			held = nil
		end))

		-- Going to someone: stand inside them for a moment, then (optionally) come back.
		local serial = 0
		local function visit(name: string): boolean
			local who = Players:FindFirstChild(name) :: Player?
			local myRoot = util.root()
			if not who or not util.root(who) or not myRoot then
				Registry.notify("Fling", "Pick someone who has spawned.", "bad")
				return false
			end
			serial += 1
			local mine = serial
			local home = myRoot.CFrame
			self.visiting = name
			Registry.Changed:Fire(self, "setting", "target")
			local started = os.clock()
			local flip = false
			local follow: RBXScriptConnection
			follow = RunService.Heartbeat:Connect(function()
				local theirs = util.root(who)
				local root = util.root()
				if mine ~= serial or not self.enabled or not theirs or not root or os.clock() - started > self:Get("duration") then
					follow:Disconnect()
					if mine == serial then
						self.visiting = nil
						Registry.Changed:Fire(self, "setting", "target")
						if self:Get("back") and root then
							root.AssemblyLinearVelocity = Vector3.zero
							root.CFrame = home
						end
					end
					return
				end
				-- Inside them, nudged back and forth so the contact keeps happening.
				flip = not flip
				root.CFrame = theirs.CFrame * CFrame.new(0, 0, if flip then 0.6 else -0.6)
			end)
			maid:Give(follow)
			return true
		end
		self.visit = visit

		-- Everyone, one after another (you can only be in one place).
		self.visitAll = function()
			serial += 1
			local run = serial
			task.spawn(function()
				for _, target in Players:GetPlayers() do
					if target ~= util.player and util.alive(target) then
						if not self.enabled or serial ~= run then
							return
						end
						if visit(target.Name) then
							run = serial
							task.wait(self:Get("duration") + 0.2)
						end
					end
				end
			end)
		end

		maid:Give(function()
			serial += 1
			self.visiting = nil
			self.visit = nil
			self.visitAll = nil
		end)
	end,
})
