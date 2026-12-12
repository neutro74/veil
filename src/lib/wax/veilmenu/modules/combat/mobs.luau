--!nonstrict
-- Mobs: the PvE side of combat. NPC Aim keeps the camera on the nearest monster's head while you hold a key; Mob
-- Aura swings your tool at any monster in reach; Mob Farm goes to the nearest monster, fights it until it's
-- dead, then the next.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Registry = require("../../core/registry")
local util = require("../../core/util")

local mobs = {}

-- Every living NPC (a Humanoid model that isn't a player), nearest first, within `range`.
function mobs.list(range: number, name: string?): { Model }
	local me = util.root()
	if not me then
		return {}
	end
	local found = {}
	for _, h in workspace:GetDescendants() do
		if h:IsA("Humanoid") and h.Health > 0 then
			local model = h.Parent
			if model and model:IsA("Model") and not Players:GetPlayerFromCharacter(model) then
				local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
				if root and (root.Position - me.Position).Magnitude <= range and (not name or name == "" or model.Name:lower():find(name:lower(), 1, true)) then
					table.insert(found, { model = model, d = (root.Position - me.Position).Magnitude })
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return a.d < b.d
	end)
	local out = {}
	for _, e in found do
		table.insert(out, e.model)
	end
	return out
end

local function rootOf(model: Model): any
	return model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
end

local function swing()
	local character = util.character()
	local tool = character and character:FindFirstChildOfClass("Tool")
	if not tool then
		local backpack = util.player:FindFirstChildOfClass("Backpack")
		local first = backpack and backpack:FindFirstChildOfClass("Tool")
		local h = util.humanoid()
		if first and h then
			h:EquipTool(first)
			tool = first
		end
	end
	if tool then
		tool:Activate()
	end
end

local aim = Registry.define({
	name = "NPC Aim",
	category = "Combat",
	group = "Mobs",
	icon = "circle-line-target-cursor",
	description = "Hold a key to keep your camera on the nearest monster's head.",
	settings = {
		{ id = "hold", kind = "key", label = "Hold", default = "MouseButton2" },
		{ id = "range", kind = "slider", label = "Range", default = 300, min = 20, max = 2000, step = 10, suffix = " studs" },
		{ id = "smooth", kind = "slider", label = "Smoothing", default = 0.25, min = 0, max = 0.9, step = 0.05 },
	} :: { any },
	enable = function(self: any, maid: any)
		maid:Give(RunService.RenderStepped:Connect(function()
			local key = self:Get("hold")
			local held = if key == "MouseButton2" then UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
				elseif key == "None" then true
				else UserInputService:IsKeyDown((Enum.KeyCode :: any)[key] or Enum.KeyCode.Q)
			if not held then
				return
			end
			local target = mobs.list(self:Get("range"))[1]
			local head = target and (target:FindFirstChild("Head") or rootOf(target))
			if head then
				local camera = util.camera()
				local goal = CFrame.lookAt(camera.CFrame.Position, head.Position)
				camera.CFrame = camera.CFrame:Lerp(goal, 1 - self:Get("smooth"))
			end
		end))
	end,
})

local aura = Registry.define({
	name = "Mob Aura",
	category = "Combat",
	group = "Mobs",
	icon = "sword",
	description = "Swings your tool at any monster that comes within reach, facing it.",
	settings = {
		{ id = "range", kind = "slider", label = "Reach", default = 14, min = 4, max = 40, step = 1, suffix = " studs" },
		{ id = "rate", kind = "slider", label = "Swings per second", default = 6, min = 1, max = 20, step = 1 },
	} :: { any },
	enable = function(self: any, maid: any)
		local last = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			if os.clock() - last < 1 / self:Get("rate") then
				return
			end
			local target = mobs.list(self:Get("range"))[1]
			local them, root = target and rootOf(target), util.root()
			if them and root then
				last = os.clock()
				root.CFrame = CFrame.lookAt(root.Position, Vector3.new(them.Position.X, root.Position.Y, them.Position.Z))
				swing()
			end
		end))
	end,
})

local farm = Registry.define({
	name = "Mob Farm",
	category = "Combat",
	group = "Mobs",
	icon = "trophy",
	description = "Goes to the nearest monster, fights it until it drops, then the next. For grinding.",
	settings = {
		{ id = "name", kind = "text", label = "Only monsters named (empty: any)", default = "", placeholder = "Zombie" },
		{ id = "range", kind = "slider", label = "Search within", default = 500, min = 50, max = 5000, step = 50, suffix = " studs" },
		{ id = "offset", kind = "choice", label = "Stand", default = "Behind", options = { "Behind", "Above", "Below" } },
		{ id = "distance", kind = "slider", label = "Distance", default = 4, min = 1, max = 20, step = 0.5, suffix = " studs" },
	} :: { any },
	info = function(self: any): string?
		return self.current
	end,
	enable = function(self: any, maid: any)
		local last = 0
		maid:Give(RunService.Heartbeat:Connect(function()
			local target = mobs.list(self:Get("range"), self:Get("name"))[1]
			local them, root = target and rootOf(target), util.root()
			self.current = target and target.Name
			if not them or not root then
				return
			end
			local d = self:Get("distance")
			local mode = self:Get("offset")
			local spot = if mode == "Above" then them.CFrame * CFrame.new(0, d, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
				elseif mode == "Below" then them.CFrame * CFrame.new(0, -d, 0) * CFrame.Angles(math.pi / 2, 0, 0)
				else them.CFrame * CFrame.new(0, 0, d)
			root.CFrame = spot
			root.AssemblyLinearVelocity = Vector3.zero
			if os.clock() - last > 0.12 then
				last = os.clock()
				swing()
			end
		end))
		maid:Give(function()
			self.current = nil
		end)
	end,
})

return { aim, aura, farm }
