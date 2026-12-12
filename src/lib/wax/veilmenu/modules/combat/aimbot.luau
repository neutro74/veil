--!strict
-- Aimbot: holds the camera on the closest player in a cone. Everything is a setting: aim bone, cone, smoothing,
-- line of sight, teams, prediction and target locking.
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Players = game:GetService("Players")

local Registry = require("../../core/registry")
local Theme = require("../../core/theme")
local util = require("../../core/util")
local kit = require("../../ui/kit")
local hud = require("../../ui/hud")

local BIND = "VeilAimbot"

local function down(key: string): boolean
	if key == "" or key == "None" then
		return false
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[key]
	end)
	return ok and code ~= nil and UserInputService:IsKeyDown(code)
end

-- The parts a target can be aimed at. "Closest" is resolved per target by the search below.
local function partsFor(character: Model, mode: string): { BasePart }
	local names: { string }
	if mode == "Head" then
		names = { "Head" }
	elseif mode == "Torso" then
		names = { "UpperTorso", "Torso", "LowerTorso" }
	else
		names = { "Head", "UpperTorso", "Torso", "LowerTorso" }
	end
	local parts: { BasePart } = {}
	for _, name in names do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			table.insert(parts, part :: BasePart)
		end
	end
	return parts
end

return Registry.define({
	name = "Aimbot",
	category = "Combat",
	group = "Aim",
	icon = "crosshairs",
	description = "Hold a key to keep the camera on the closest player in a cone.",
	settings = {
		{ id = "inputHeader", kind = "header", label = "Input", default = false },
		{ id = "key", kind = "key", label = "Aim key", default = "Q", hint = "Set it to None to aim whenever the module is on." },
		{ id = "mode", kind = "choice", label = "Activation", default = "Hold", options = { "Hold", "Toggle" } },
		{ id = "targetHeader", kind = "header", label = "Target", default = false },
		{ id = "part", kind = "choice", label = "Aim at", default = "Closest", options = { "Head", "Torso", "Closest" } },
		{ id = "fov", kind = "slider", label = "Field of view", default = 35, min = 1, max = 180, step = 1, suffix = "°" },
		{ id = "range", kind = "slider", label = "Range", default = 750, min = 25, max = 5000, step = 25, suffix = " studs" },
		{ id = "visible", kind = "toggle", label = "Only when in sight", default = true },
		{ id = "teammates", kind = "toggle", label = "Target teammates", default = false },
		{ id = "lock", kind = "toggle", label = "Keep the same target", default = true },
		{ id = "aimHeader", kind = "header", label = "Aim", default = false },
		{ id = "smooth", kind = "slider", label = "Smoothing", default = 0.2, min = 0, max = 0.95, step = 0.05 },
		{ id = "predict", kind = "toggle", label = "Lead moving targets", default = false },
		{ id = "lead", kind = "slider", label = "Lead", default = 0.12, min = 0, max = 0.5, step = 0.02, suffix = " s" },
		{ id = "drawHeader", kind = "header", label = "Display", default = false },
		{ id = "show", kind = "toggle", label = "Show the field of view", default = true },
	} :: { any },
	info = function(self: any): string?
		local target = self.locked
		if target and target.target then
			return target.target.Name
		end
		return nil
	end,
	enable = function(self: any, maid: any)
		local locked: any = nil
		local holding = false
		local toggled = false

		-- The named key, for the status line only.
		local function pressed(): boolean
			return down(self:Get("key"))
		end
		local function active(): boolean
			if util.typing() then
				return false
			end
			local key = self:Get("key")
			if key == "" or key == "None" then
				return true
			end
			if self:Get("mode") == "Toggle" then
				return toggled
			end
			return holding or pressed()
		end

		-- Closest part of one target to the camera's look.
		local function pick(character: Model, origin: Vector3, look: Vector3): (BasePart?, number)
			local best: BasePart? = nil
			local bestAngle = math.huge
			for _, part in partsFor(character, self:Get("part")) do
				local delta = part.Position - origin
				local length = delta.Magnitude
				if length > 0.01 then
					local angle = math.acos(math.clamp(look:Dot(delta / length), -1, 1))
					if angle < bestAngle then
						bestAngle = angle
						best = part
					end
				end
			end
			return best, bestAngle
		end

		local function acquire(): any
			local camera = util.camera()
			local origin = camera.CFrame.Position
			local look = camera.CFrame.LookVector
			local fov = math.rad(self:Get("fov"))
			local range = self:Get("range")
			local ignoreMine = util.character()
			local best = nil
			local bestAngle = fov
			for _, target in Players:GetPlayers() do
				if target == util.player then
					continue
				end
				if not self:Get("teammates") and util.teammate(target) then
					continue
				end
				local character = util.character(target)
				local humanoid = util.humanoid(target)
				local root = util.root(target)
				if not character or not humanoid or humanoid.Health <= 0 or not root then
					continue
				end
				if (root.Position - origin).Magnitude > range then
					continue
				end
				local part, angle = pick(character, origin, look)
				if not part or angle > bestAngle then
					continue
				end
				if self:Get("visible") then
					local ignore: { Instance } = { character }
					if ignoreMine then
						table.insert(ignore, ignoreMine)
					end
					if hud.world then
						table.insert(ignore, hud.world)
					end
					if not util.canSee(part, ignore) then
						continue
					end
				end
				bestAngle = angle
				best = { target = target, part = part }
			end
			return best
		end

		-- A locked target stays locked while it's alive, in range and (with "Only when in sight") visible.
		local function valid(target: any): boolean
			if not target then
				return false
			end
			local player = target.target
			local part = target.part
			if not (player ~= nil and player.Parent ~= nil and part ~= nil and part.Parent ~= nil and util.alive(player)) then
				return false
			end
			local origin = util.camera().CFrame.Position
			if (part.Position - origin).Magnitude > self:Get("range") then
				return false
			end
			if self:Get("visible") then
				local ignore: { Instance } = { player.Character }
				local mine = util.character()
				if mine then
					table.insert(ignore, mine)
				end
				if hud.world then
					table.insert(ignore, hud.world)
				end
				return util.canSee(part, ignore)
			end
			return true
		end

		local layer = maid:Give(hud.layer("Aimbot"))
		local circle = kit.new("Frame", {
			Name = "FOV",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = layer,
		}, { kit.round() })
		kit.stroke(0.6, Theme.text, 1).Parent = circle

		self.locked = nil

		local function step(dt: number)
			local show = self:Get("show")
			circle.Visible = show
			if show then
				local camera = util.camera()
				local view = camera.ViewportSize
				local fov = self:Get("fov")
				local radius = 0
				if fov >= 89 then
					radius = math.max(view.X, view.Y)
				else
					local half = math.tan(math.rad(camera.FieldOfView / 2))
					radius = if half > 0.001 then math.tan(math.rad(fov)) / half * (view.Y / 2) else 0
				end
				radius = math.clamp(radius, 2, math.max(view.X, view.Y))
				circle.Size = UDim2.fromOffset(radius * 2, radius * 2)
			end

			if not active() then
				locked = nil
				self.locked = nil
				return
			end

			local target = locked
			if not valid(target) then
				target = nil
			end
			if not target or not self:Get("lock") then
				target = acquire()
			end
			locked = target
			self.locked = target
			if not target then
				return
			end

			local part = target.part :: BasePart
			local point = part.Position
			if self:Get("predict") then
				point += part.AssemblyLinearVelocity * self:Get("lead")
			end
			local camera = util.camera()
			local goal = CFrame.lookAt(camera.CFrame.Position, point)
			local smooth = self:Get("smooth")
			local alpha = if smooth <= 0 then 1 else 1 - math.exp(-dt * (2 + (1 - smooth) * 30))
			camera.CFrame = camera.CFrame:Lerp(goal, math.clamp(alpha, 0, 1))
		end

		pcall(function()
			RunService:UnbindFromRenderStep(BIND)
		end)
		RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 1, step)
		maid:Give(function()
			pcall(function()
				RunService:UnbindFromRenderStep(BIND)
			end)
		end)

		maid:Give(UserInputService.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Keyboard or util.typing() then
				return
			end
			if self:Get("key") ~= "None" and input.KeyCode.Name == self:Get("key") then
				holding = true
				if self:Get("mode") == "Toggle" then
					toggled = not toggled
				end
			end
		end))
		maid:Give(UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end
			if input.KeyCode.Name == self:Get("key") then
				holding = false
			end
		end))
		maid:Give(function()
			holding = false
			toggled = false
			locked = nil
			self.locked = nil
		end)
	end,
})
