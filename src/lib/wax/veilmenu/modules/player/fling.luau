--!strict
-- Fling. The two methods are Infinite Yield 6.5's (MIT License, (c) 2026 EdgeIY, see THIRD_PARTY), which work because
-- the server trusts your own character's physics:
--   Spin: your character, massless and noclipped, spins with a huge angular velocity; whoever it touches is thrown.
--   Walk: each physics step your velocity is spiked and then put back before the frame is drawn, so you look still
--         while anyone you walk into is launched.
-- While the module is on, the method runs. The player list's button (and Fling everyone) is a teleport fling:
-- you're put on the target for a moment with an enormous velocity and spin, then settled back home.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local util = require("../../core/util")

return Registry.define({
	name = "Fling",
	category = "Players",
	group = "Interact",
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
			if not character or self.visiting then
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
				local spinning = self:Get("method") == "Spin" and not self.visiting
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
			if self:Get("method") ~= "Walk" or self.visiting then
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

		-- Going to someone: the teleport fling. For a moment you sit on top of them, cycling through spots around
		-- and ahead of where they're heading, with an enormous velocity and spin of your own every frame; the
		-- server sees your character hit theirs at that speed and throws them. Then you're settled back home.
		local serial = 0
		local SPOTS = {
			CFrame.new(0, 1.5, 0),
			CFrame.new(0, -1.5, 0),
			CFrame.new(2.25, 1.5, -2.25),
			CFrame.new(-2.25, -1.5, 2.25),
			CFrame.new(0, 1.5, 0),
			CFrame.new(0, -1.5, 0),
		}
		local function visit(name: string): boolean
			local who = Players:FindFirstChild(name) :: Player?
			local myRoot = util.root()
			local humanoid = util.humanoid()
			local character = util.character()
			if not who or not util.root(who) or not myRoot or not humanoid or not character then
				Registry.notify("Fling", "Pick someone who has spawned.", "bad")
				return false
			end
			local theirHumanoid = util.humanoid(who)
			if theirHumanoid and theirHumanoid.Sit then
				Registry.notify("Fling", `{who.DisplayName} is sitting; seated players can't be thrown.`, "bad")
			end
			serial += 1
			local mine = serial
			local home = myRoot.CFrame
			self.visiting = name
			-- Solid again for the hit (the passive methods noclip you).
			for part in touched do
				if part.Parent then
					part.CanCollide = true
				end
			end
			Registry.Changed:Fire(self, "setting", "target")

			local camera = util.camera()
			local subject = camera.CameraSubject
			if theirHumanoid then
				camera.CameraSubject = theirHumanoid
			end
			local destroyHeight = workspace.FallenPartsDestroyHeight
			workspace.FallenPartsDestroyHeight = 0 / 0
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
			local push = Instance.new("BodyVelocity")
			push.Name = "VeilFling"
			push.Velocity = Vector3.new(9e8, 9e8, 9e8)
			push.MaxForce = Vector3.new(math.huge, math.huge, math.huge)
			push.Parent = myRoot

			local started = os.clock()
			local step, angle = 0, 0
			local power = self:Get("power") / 100
			local follow: RBXScriptConnection
			local function finish()
				follow:Disconnect()
				push:Destroy()
				if humanoid.Parent then
					humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
				end
				if camera.CameraSubject ~= subject then
					camera.CameraSubject = subject
				end
				-- Settle back home: a few frames of putting you there with everything stopped, so the spin
				-- doesn't carry you off again.
				task.spawn(function()
					for _ = 1, 30 do
						local r = util.root()
						if not r or not self:Get("back") then
							break
						end
						r.CFrame = home * CFrame.new(0, 0.5, 0)
						for _, part in character:GetDescendants() do
							if part:IsA("BasePart") then
								local p = part :: BasePart
								p.AssemblyLinearVelocity = Vector3.zero
								p.AssemblyAngularVelocity = Vector3.zero
							end
						end
						if humanoid.Parent then
							humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
						end
						task.wait()
						if (r.Position - home.Position).Magnitude < 4 then
							break
						end
					end
					workspace.FallenPartsDestroyHeight = destroyHeight
				end)
				if mine == serial then
					self.visiting = nil
					Registry.Changed:Fire(self, "setting", "target")
				end
			end
			follow = RunService.Heartbeat:Connect(function()
				local theirs = util.root(who)
				local root = util.root()
				local th = util.humanoid(who)
				local done = mine ~= serial
					or not self.enabled
					or not theirs
					or not root
					or not th
					or humanoid.Health <= 0
					or os.clock() - started > self:Get("duration")
					or (theirs and theirs.AssemblyLinearVelocity.Magnitude > 500)
				if done or not theirs or not root or not th then
					finish()
					return
				end
				-- Aim where they'll be: moving players get the spot ahead of them.
				local speed = theirs.AssemblyLinearVelocity.Magnitude
				local lead = th.MoveDirection * speed / 1.25
				step = step % #SPOTS + 1
				angle += 100
				local spot = SPOTS[step] + lead
				local at = CFrame.new(theirs.Position) * spot * CFrame.Angles(math.rad(angle), 0, 0)
				root.CFrame = at
				root.AssemblyLinearVelocity = Vector3.new(9e7, 9e7 * 10, 9e7) * power
				root.AssemblyAngularVelocity = Vector3.new(9e8, 9e8, 9e8) * power
			end)
			maid:Give(function()
				if follow.Connected then
					finish()
				end
			end)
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
							task.wait(self:Get("duration") + 0.8)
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
