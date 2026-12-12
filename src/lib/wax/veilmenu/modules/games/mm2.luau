--!nonstrict
-- Murder Mystery 2: who has the knife and the gun (their roles), read from what's in their backpack or hands.
local Players = game:GetService("Players")

local util = require("../../core/util")

local mm2 = {
	PLACE = 142823291,
	GAME = "Murder Mystery 2",
	MURDERER = Color3.fromRGB(255, 90, 100),
	SHERIFF = Color3.fromRGB(100, 160, 255),
	INNOCENT = Color3.fromRGB(110, 224, 150),
}

local function holds(target: Player, name: string): boolean
	local character = target.Character
	local backpack = target:FindFirstChildOfClass("Backpack")
	return (character ~= nil and character:FindFirstChild(name) ~= nil) or (backpack ~= nil and backpack:FindFirstChild(name) ~= nil)
end

-- The round's roles straight from the server (Remotes.Gameplay.GetCurrentPlayerData), fetched at most every
-- two seconds; what people carry fills in when it can't be asked.
local roster: { [string]: any } = {}
local fetchedAt = 0
local function refresh()
	if os.clock() - fetchedAt < 2 then
		return
	end
	fetchedAt = os.clock()
	pcall(function()
		local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
		local gameplay = remotes and remotes:FindFirstChild("Gameplay")
		local data = gameplay and gameplay:FindFirstChild("GetCurrentPlayerData")
		if data and data:IsA("RemoteFunction") then
			local result = (data :: RemoteFunction):InvokeServer()
			if type(result) == "table" then
				roster = result
			end
		end
	end)
end

-- "Murderer", "Sheriff", "Hero", "Innocent" or "Dead".
function mm2.role(target: Player): string
	task.spawn(refresh)
	local entry = roster[target.Name]
	if type(entry) == "table" and not entry.Dead and type(entry.Role) == "string" then
		return entry.Role
	end
	if holds(target, "Knife") then
		return "Murderer"
	elseif holds(target, "Gun") then
		return "Sheriff"
	end
	return if type(entry) == "table" and entry.Dead then "Dead" else "Innocent"
end

-- The round's map (the model with the coins), or nil in the lobby.
function mm2.map(): Model?
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:FindFirstChild("CoinContainer") then
			return child :: Model
		end
	end
	return nil
end

-- Warp somewhere for a moment to do something, then come straight back.
function mm2.visit(at: CFrame, fn: () -> ())
	local root = util.root()
	if not root then
		return
	end
	local back = root.CFrame
	root.CFrame = at
	pcall(fn)
	if root.Parent then
		root.CFrame = back
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- A spot near `target` with a clear line to them (for shooting).
function mm2.clearStand(target: Player, them: BasePart): CFrame
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { util.character() :: any, target.Character :: any }
	for _, offset in { Vector3.new(0, 0, 6), Vector3.new(0, 0, -6), Vector3.new(6, 0, 0), Vector3.new(-6, 0, 0), Vector3.new(0, 6, 3) } do
		local at = (them.CFrame * CFrame.new(offset)).Position
		if not workspace:Raycast(at, them.Position - at, params) then
			return CFrame.lookAt(at, them.Position)
		end
	end
	return CFrame.lookAt((them.CFrame * CFrame.new(0, 0, 6)).Position, them.Position)
end

function mm2.tool(name: string): Tool?
	local character = util.character()
	local backpack = util.player:FindFirstChildOfClass("Backpack")
	local tool = (character and character:FindFirstChild(name)) or (backpack and backpack:FindFirstChild(name))
	return if tool and tool:IsA("Tool") then tool :: Tool else nil
end

function mm2.equip(tool: Tool)
	local humanoid = util.humanoid()
	if humanoid and (tool.Parent :: any) ~= util.character() then
		humanoid:EquipTool(tool)
		task.wait(0.1)
	end
end

-- Shoots `target` with the sheriff's gun: from a clear spot beside them, back in a blink.
function mm2.shoot(target: Player): boolean
	local gun, them = mm2.tool("Gun"), util.root(target)
	if not gun or not them then
		return false
	end
	mm2.equip(gun)
	local remote = gun:FindFirstChild("Shoot")
	if not remote or not remote:IsA("RemoteEvent") then
		return false
	end
	mm2.visit(mm2.clearStand(target, them), function()
		task.wait(0.2)
		local root = util.root() :: BasePart
		local attach = root:FindFirstChild("GunRaycastAttachment")
		local aim = util.root(target) or them
		;(remote :: RemoteEvent):FireServer(if attach and attach:IsA("Attachment") then attach.WorldCFrame else root.CFrame, aim.CFrame)
		task.wait(0.25)
	end)
	return true
end

-- Stabs `target` with the knife: right behind them, back in a blink.
function mm2.stab(target: Player): boolean
	local knife, them = mm2.tool("Knife"), util.root(target)
	if not knife or not them then
		return false
	end
	mm2.equip(knife)
	local events = knife:FindFirstChild("Events")
	local stabbed = events and events:FindFirstChild("KnifeStabbed")
	local touched = events and events:FindFirstChild("HandleTouched")
	mm2.visit(them.CFrame * CFrame.new(0, 0, 2), function()
		if stabbed and touched then
			(stabbed :: RemoteEvent):FireServer()
			task.wait()
			;(touched :: RemoteEvent):FireServer(util.root(target) or them)
		else
			knife:Activate()
		end
		task.wait(0.15)
	end)
	return true
end

function mm2.colour(role: string): Color3
	return if role == "Murderer" then mm2.MURDERER elseif role == "Sheriff" or role == "Hero" then mm2.SHERIFF else mm2.INNOCENT
end

function mm2.find(role: string): Player?
	for _, target in Players:GetPlayers() do
		if target ~= util.player and mm2.role(target) == role then
			return target
		end
	end
	return nil
end

-- The gun the sheriff dropped, if it's on the ground.
function mm2.droppedGun(): BasePart?
	local map = mm2.map()
	local found = (map and map:FindFirstChild("GunDrop", true)) or workspace:FindFirstChild("GunDrop", true)
	if found and found:IsA("BasePart") then
		return found :: BasePart
	end
	if found and found:IsA("Model") then
		return (found :: Model).PrimaryPart or found:FindFirstChildWhichIsA("BasePart")
	end
	return nil
end

-- Touch a part from where you stand if the executor can; otherwise go to it for a moment and come back.
function mm2.touch(part: BasePart, stay: number?)
	local root = util.root()
	if not root then
		return
	end
	local fire = (getfenv() :: any).firetouchinterest
	if type(fire) == "function" then
		pcall(fire, root, part, 0)
		task.wait()
		pcall(fire, root, part, 1)
		return
	end
	local back = root.CFrame
	util.teleport(part.Position + Vector3.new(0, 2, 0), true)
	task.wait(stay or 0.25)
	util.teleport(back, true)
end

return mm2
