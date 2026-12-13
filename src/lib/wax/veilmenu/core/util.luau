--!strict
-- Character, player and world helpers shared by the modules.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Maid = require("./maid")

local util = {
	-- Zoom is holding the field of view (Camera leaves it alone meanwhile).
	zooming = false,
}

util.player = Players.LocalPlayer

function util.character(target: Player?): Model?
	local character = (target or util.player).Character
	return if character and character.Parent then character else nil
end

function util.humanoid(target: Player?): Humanoid?
	local character = util.character(target)
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

function util.root(target: Player?): BasePart?
	local character = util.character(target)
	if not character then
		return nil
	end
	local root: Instance? = character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
	return if root and root:IsA("BasePart") then root :: BasePart else nil
end

-- The character's Humanoid, waiting up to `timeout` seconds for it.
function util.waitHumanoid(character: Model, timeout: number?): Humanoid?
	local found = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", timeout or 5)
	return if found and found:IsA("Humanoid") then found :: Humanoid else nil
end

function util.waitRoot(character: Model, timeout: number?): BasePart?
	local found = character:WaitForChild("HumanoidRootPart", timeout or 5)
	return if found and found:IsA("BasePart") then found :: BasePart else nil
end

function util.head(character: Model): BasePart?
	local head = character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head :: BasePart
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root :: BasePart
	end
	return character:FindFirstChildWhichIsA("BasePart")
end

function util.alive(target: Player?): boolean
	local humanoid = util.humanoid(target)
	return humanoid ~= nil and humanoid.Health > 0
end

function util.camera(): Camera
	return workspace.CurrentCamera
end

function util.typing(): boolean
	return (UserInputService:GetFocusedTextBox() :: any) ~= nil
end

-- Same team, in a game that has teams.
function util.teammate(target: Player): boolean
	return target ~= util.player and target.Team ~= nil and target.Team == util.player.Team and not target.Neutral
end

function util.teamColor(target: Player): Color3?
	return if target.Team and not target.Neutral then target.TeamColor.Color else nil
end

function util.distance(position: Vector3): number
	local root = util.root()
	local origin = if root then root.Position else util.camera().CFrame.Position
	return (position - origin).Magnitude
end

-- How teleports travel (set by Movement's Teleport Style): "Instant", or "Tween" at `speed` studs a second, which
-- glides you there and gets past anti-cheats that only catch sudden jumps.
util.teleportStyle = { mode = "Instant", speed = 150 }
local tweening: Tween? = nil

-- Moves the local character, keeping its rotation unless one is given. `instant` skips the tween (for quick
-- there-and-back moves).
function util.teleport(target: Vector3 | CFrame, instant: boolean?): boolean
	local root = util.root()
	if not root then
		return false
	end
	local goal = if typeof(target) == "CFrame" then target else CFrame.new(target) * root.CFrame.Rotation
	if tweening then
		tweening:Cancel()
		tweening = nil
	end
	if not instant and util.teleportStyle.mode == "Tween" then
		local distance = (goal.Position - root.Position).Magnitude
		local tween = game:GetService("TweenService"):Create(root, TweenInfo.new(math.max(distance / util.teleportStyle.speed, 0.05), Enum.EasingStyle.Linear), { CFrame = goal })
		tweening = tween
		tween:Play()
		local hold = game:GetService("RunService").Heartbeat:Connect(function()
			root.AssemblyLinearVelocity = Vector3.zero
		end)
		tween.Completed:Once(function()
			hold:Disconnect()
			if tweening == tween then
				tweening = nil
			end
		end)
		return true
	end
	root.CFrame = goal
	root.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- What the mouse points at in the world (ignoring the local character).
function util.mouseHit(distance: number?): RaycastResult?
	local camera = util.camera()
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	local character = util.character()
	if character then
		table.insert(ignore, character)
	end
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(ray.Origin, ray.Direction * (distance or 2000), params)
end

-- Calls fn(character, characterMaid) for the local character now and after every respawn. The character's
-- maid is cleaned when it is removed and when `maid` is.
function util.onCharacter(maid: Maid.Maid, fn: (Model, Maid.Maid) -> ())
	local current: Maid.Maid? = nil
	local function attach(character: Model)
		if current then
			current:Clean()
		end
		local charMaid = Maid.new()
		current = charMaid
		task.spawn(fn, character, charMaid)
	end
	maid:Give(util.player.CharacterAdded:Connect(attach))
	maid:Give(util.player.CharacterRemoving:Connect(function()
		if current then
			current:Clean()
			current = nil
		end
	end))
	maid:Give(function()
		if current then
			current:Clean()
			current = nil
		end
	end)
	local character = util.character()
	if character then
		attach(character)
	end
end

-- Calls fn(player, character, characterMaid) for every other player's character, now and as they join,
-- respawn and leave. Every character maid is cleaned with `maid`.
function util.eachCharacter(maid: Maid.Maid, fn: (Player, Model, Maid.Maid) -> (), includeSelf: boolean?)
	local maids: { [Player]: Maid.Maid } = {}
	local function drop(target: Player)
		local m = maids[target]
		if m then
			maids[target] = nil
			m:Clean()
		end
	end
	local function attach(target: Player, character: Model)
		drop(target)
		local m = Maid.new()
		maids[target] = m
		task.spawn(fn, target, character, m)
	end
	local function watch(target: Player)
		if target == util.player and not includeSelf then
			return
		end
		maid:Give(target.CharacterAdded:Connect(function(character)
			attach(target, character)
		end))
		maid:Give(target.CharacterRemoving:Connect(function()
			drop(target)
		end))
		if target.Character then
			attach(target, target.Character)
		end
	end
	for _, target in Players:GetPlayers() do
		watch(target)
	end
	maid:Give(Players.PlayerAdded:Connect(watch))
	maid:Give(Players.PlayerRemoving:Connect(drop))
	maid:Give(function()
		for target in maids do
			drop(target)
		end
	end)
end

-- Whether the camera can see `part` (nothing solid in between). `ignore` is what rays pass through (the local
-- character, the target's own character, the menu's own parts). Glass and invisible walls don't block.
local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
local sightIgnore: { Instance } = {}
function util.canSee(part: BasePart, ignore: { Instance }): boolean
	local origin = util.camera().CFrame.Position
	local target = part.Position
	-- Handing Roblox a new filter list is the slow part of a ray: only do it when the list changed.
	local same = #ignore == #sightIgnore
	if same then
		for i, v in ignore do
			if sightIgnore[i] ~= v then
				same = false
				break
			end
		end
	end
	if not same then
		table.clear(sightIgnore)
		table.move(ignore, 1, #ignore, 1, sightIgnore)
		sight.FilterDescendantsInstances = ignore
	end
	for _ = 1, 4 do
		local hit = workspace:Raycast(origin, target - origin, sight)
		if not hit then
			return true
		end
		local blocker = hit.Instance
		if blocker:IsA("BasePart") and (blocker.Transparency > 0.7 or blocker.Material == Enum.Material.Glass and blocker.Transparency > 0.2) then
			-- Look past it.
			origin = hit.Position + (target - hit.Position).Unit * 0.05
		else
			return false
		end
	end
	return true
end

-- An invisible point in the world for markers to hang on (an Attachment in Terrain: nothing physical).
function util.anchor(position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "VeilAnchor"
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	return attachment
end

-- Short names for keys, as chips show them.
local SHORT = {
	LeftShift = "LShift",
	RightShift = "RShift",
	LeftControl = "LCtrl",
	RightControl = "RCtrl",
	LeftAlt = "LAlt",
	RightAlt = "RAlt",
	LeftSuper = "LMeta",
	RightSuper = "RMeta",
	Backquote = "`",
	Minus = "-",
	Equals = "=",
	LeftBracket = "[",
	RightBracket = "]",
	Semicolon = ";",
	Quote = "'",
	Comma = ",",
	Period = ".",
	Slash = "/",
	BackSlash = "\\",
	Zero = "0",
	One = "1",
	Two = "2",
	Three = "3",
	Four = "4",
	Five = "5",
	Six = "6",
	Seven = "7",
	Eight = "8",
	Nine = "9",
}

function util.keyName(key: string?): string
	if not key or key == "" or key == "None" then
		return "None"
	end
	return SHORT[key] or key
end

-- Round-trip ping in ms, or nil when the client can't tell.
function util.ping(): number?
	local ok, ms = pcall(function()
		local stats = game:GetService("Stats") :: any
		return stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if not ok or type(ms) ~= "number" or ms <= 0 then
		ok, ms = pcall(function()
			return util.player:GetNetworkPing() * 2000
		end)
	end
	return if ok and type(ms) == "number" and ms > 0 then math.min(math.floor(ms + 0.5), 9999) else nil
end

function util.round(value: number, step: number): number
	return math.floor(value / step + 0.5) * step
end

return util
