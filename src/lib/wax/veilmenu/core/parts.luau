--!strict
-- Loose parts under your control: the "network" trick part scripts use (Super Ring, tornadoes, black holes).
-- Roblox lets each client simulate the unanchored parts nearest its character, and what a client does to parts
-- it simulates replicates to everyone. So: ask for the largest simulation radius the executor allows, keep the
-- parts awake, and every frame push each one toward where it should be. Debris from a disaster (Natural Disaster
-- Survival) is the classic, but any loose part works.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local env = require("./env")
local util = require("./util")

local parts = {}

-- Which module holds which part, so two part modules don't fight over the same ones.
local claimed: { [BasePart]: any } = {}
local users = 0
local network: RBXScriptConnection? = nil

local function boost()
	local set = env.get("sethiddenproperty")
	local player: any = util.player
	pcall(function()
		player.MaximumSimulationRadius = 1e9
	end)
	if type(set) == "function" then
		pcall(set, player, "SimulationRadius", 1e9)
		pcall(set, player, "MaximumSimulationRadius", 1e9)
	end
	-- Everyone else's radius to nothing, as far as this client is concerned (Null-Fire's network trick).
	for _, other in Players:GetPlayers() do
		if other ~= util.player then
			pcall(function()
				(other :: any).MaximumSimulationRadius = 0
			end)
			if type(set) == "function" then
				pcall(set, other, "SimulationRadius", 0)
			end
		end
	end
	local setRadius = env.get("setsimulationradius")
	if type(setRadius) == "function" then
		pcall(setRadius, 1e9, 1e9)
	end
end

-- Start (or join) part control.
function parts.acquire()
	users += 1
	if users > 1 then
		return
	end
	pcall(function()
		(util.player :: any).ReplicationFocus = workspace
	end)
	pcall(function()
		(settings() :: any).Physics.AllowSleep = false
	end)
	network = RunService.RenderStepped:Connect(boost)
end

function parts.release()
	users = math.max(0, users - 1)
	if users == 0 and network then
		network:Disconnect()
		network = nil
		pcall(function()
			(settings() :: any).Physics.AllowSleep = true
		end)
	end
end

local function inCharacter(part: BasePart): boolean
	for _, target in Players:GetPlayers() do
		local character = target.Character
		if character and part:IsDescendantOf(character) then
			return true
		end
	end
	local model = part:FindFirstAncestorOfClass("Model")
	return model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
end

-- A part that can be taken: unanchored, not held by anything anchored, not part of a character, a tool or an
-- accessory, and not too big.
function parts.loose(part: BasePart, maxSize: number?): boolean
	if part.Anchored or part:IsA("Terrain") then
		return false
	end
	if part.Size.Magnitude > (maxSize or 45) then
		return false
	end
	local ok, grounded = pcall(function()
		return part:IsGrounded()
	end)
	if ok and grounded then
		return false
	end
	-- On its own: not a piece of a bigger assembly (a building that hasn't broken apart yet). Moving one part of
	-- an assembly drags the whole thing, and parts of the same one fight each other.
	if part.AssemblyRootPart ~= part or math.abs(part.AssemblyMass - part:GetMass()) > 0.01 then
		return false
	end
	if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then
		return false
	end
	return not inCharacter(part)
end

-- Whether this client is simulating `part` (so moving it shows for everyone). A part this client simulates
-- has never been received from the server: its ReceiveAge stays 0.
function parts.owned(part: BasePart): boolean?
	local ok, age = pcall(function()
		return part.ReceiveAge
	end)
	if ok and type(age) == "number" then
		return age == 0
	end
	local check = env.get("isnetworkowner")
	if type(check) ~= "function" then
		return nil
	end
	local okCheck, result = pcall(check, part)
	return if okCheck then result == true else nil
end

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.MaxParts = 3000

-- Loose parts within `radius` of `centre` that no other module holds, nearest first.
function parts.scan(centre: Vector3, radius: number, owner: any, maxSize: number?): { BasePart }
	local ignore: { Instance } = {}
	for _, target in Players:GetPlayers() do
		if target.Character then
			table.insert(ignore, target.Character)
		end
	end
	overlap.FilterDescendantsInstances = ignore
	local found = workspace:GetPartBoundsInRadius(centre, radius, overlap)
	local list = {}
	for _, part in found do
		local holder = claimed[part]
		if (holder == nil or holder == owner) and parts.loose(part, maxSize) then
			table.insert(list, part)
		end
	end
	table.sort(list, function(a, b)
		return (a.Position - centre).Magnitude < (b.Position - centre).Magnitude
	end)
	return list
end

export type Options = {
	-- Where part i of n goes this frame (or nil to leave it be). `t` is seconds since the module started.
	place: (i: number, n: number, part: BasePart, t: number) -> Vector3?,
	-- Where to look for parts (defaults to your character).
	centre: (() -> Vector3?)?,
}

-- Runs a part module: collects loose parts near you up to the module's "limit" within its "range", and each
-- frame steers part i toward place(i, n, part, t) with the module's "pull". Settings read from `self`:
-- limit, range, pull, collide (parts knock players over), spin. Returns a table whose `parts` is the live list.
function parts.run(self: any, maid: any, options: Options): any
	parts.acquire()
	maid:Give(parts.release)
	local state = { parts = {} :: { BasePart }, owned = 0 }
	local saved: { [BasePart]: { any } } = {}
	-- When each part was taken, and parts that never became ours (someone else is nearer them): skipped for a while.
	local takenAt: { [BasePart]: number } = {}
	local refused: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any

	local function take(part: BasePart)
		claimed[part] = self
		saved[part] = { part.CanCollide, part.CustomPhysicalProperties, part.Massless }
		-- Movers and constraints from the game would fight the steering.
		for _, child in part:GetChildren() do
			if child:IsA("BodyMover") or child:IsA("AlignPosition") or child:IsA("AlignOrientation") or child:IsA("VectorForce") or child:IsA("LinearVelocity") then
				child:Destroy()
			end
		end
		part.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0, 0, 0, 0)
		takenAt[part] = os.clock()
		table.insert(state.parts, part)
	end
	local function drop(part: BasePart)
		local values = saved[part]
		saved[part] = nil
		if claimed[part] == self then
			claimed[part] = nil
		end
		if values and part.Parent then
			part.CanCollide = values[1]
			part.CustomPhysicalProperties = values[2]
			part.Massless = values[3]
		end
	end
	maid:Give(function()
		for _, part in state.parts do
			drop(part)
		end
		table.clear(state.parts)
	end)

	-- Collect: twice a second, top the list up to the limit.
	local started = os.clock()
	local function centre(): Vector3?
		if options.centre then
			return options.centre()
		end
		local root = util.root()
		return if root then root.Position else nil
	end
	task.spawn(function()
		while self.enabled and self.maid == maid do
			local at = centre()
			if at then
				-- Drop the ones that fell out of the world, got anchored or welded down.
				local now = os.clock()
				for i = #state.parts, 1, -1 do
					local part = state.parts[i]
					local notOurs = parts.owned(part) == false and now - (takenAt[part] or now) > 3
					if not part.Parent or part.Anchored or notOurs or (part.Position - at).Magnitude > self:Get("range") * 2.5 then
						if notOurs then
							refused[part] = now
						end
						takenAt[part] = nil
						drop(part)
						table.remove(state.parts, i)
					end
				end
				local limit = self:Get("limit")
				if #state.parts < limit then
					for _, part in parts.scan(at, self:Get("range"), self) do
						if #state.parts >= limit then
							break
						end
						if not saved[part] and now - (refused[part] or -math.huge) > 10 then
							take(part)
						end
					end
				end
				local owned = 0
				for _, part in state.parts do
					if parts.owned(part) ~= false then
						owned += 1
					end
				end
				state.owned = owned
			end
			task.wait(0.5)
		end
	end)

	maid:Give(RunService.Heartbeat:Connect(function()
		local t = os.clock() - started
		local list = state.parts
		local n = #list
		local pull = self:Get("pull")
		local collide = self:Get("collide")
		local spin = self.values.spin
		for i, part in list do
			if not part.Parent then
				continue
			end
			local goal = options.place(i, n, part, t)
			if not goal then
				continue
			end
			part.CanCollide = collide == true
			local offset = goal - part.Position
			local velocity = offset * pull
			local speed = velocity.Magnitude
			if speed > 900 then
				velocity = velocity.Unit * 900
			end
			part.AssemblyLinearVelocity = velocity
			if spin then
				part.AssemblyAngularVelocity = Vector3.new(spin, spin * 0.7, spin * 0.4)
			end
		end
	end))
	return state
end

-- The settings every part module shares.
function parts.settings(defaults: { limit: number?, range: number?, pull: number?, collide: boolean? }): { any }
	return {
		{ id = "partsHeader", kind = "header", label = "Parts", default = false },
		{ id = "limit", kind = "slider", label = "How many", default = defaults.limit or 60, min = 5, max = 300, step = 5 },
		{ id = "range", kind = "slider", label = "Grab from", default = defaults.range or 250, min = 30, max = 1000, step = 10, suffix = " studs" },
		{ id = "pull", kind = "slider", label = "Pull", default = defaults.pull or 10, min = 2, max = 40, step = 1, hint = "How hard parts are pulled into place. Higher is snappier and more violent." },
		{ id = "collide", kind = "toggle", label = "Parts hit players", default = defaults.collide == true, hint = "Lets the parts knock people over (and fling them). Off, they pass through everyone." },
	}
end

return parts
