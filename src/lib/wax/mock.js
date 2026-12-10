// Sample data for Veil WaX's Console, Workspace and Files panes. It is all made up and local: nothing here is
// read from, or sent to, a game.
import { parseAtlas } from './atlas.js';

// WaX Console: what the panel itself reports.
export const WAX_CONSOLE = [
  { time: '12:04:01', level: 'info', text: '[wax] ready' },
  { time: '12:04:01', level: 'info', text: '[wax] Luau checker loaded (strict)' },
  { time: '12:04:02', level: 'info', text: '[wax] library synced: 6 scripts, 2 folders' },
  { time: '12:04:05', level: 'print', text: '[wax] attached to sample place (prototype)' },
  { time: '12:04:18', level: 'warn', text: '[wax] Door.Script has unsaved changes' },
  { time: '12:04:22', level: 'print', text: '[wax] saved Workspace.Lobby.Door.Script' },
  { time: '12:04:40', level: 'error', text: '[wax] Rounds:12: Type Error: Unknown global \'roundLenght\'' },
];

// Roblox Console: sample game output, like the in-game developer console.
export const ROBLOX_CONSOLE = [
  { time: '12:04:09', level: 'print', text: 'Players online: 4' },
  { time: '12:04:09', level: 'print', text: 'builderman 156' },
  { time: '12:04:09', level: 'print', text: 'Guest_8812 2849102' },
  { time: '12:04:10', level: 'warn', text: 'Infinite yield possible on \'ReplicatedStorage:WaitForChild("Remotes")\'' },
  { time: '12:04:12', level: 'print', text: 'Leaderboard: tracking Coins for 4 players' },
  { time: '12:04:15', level: 'error', text: 'Workspace.Lobby.Door.Script:14: attempt to index nil with \'Humanoid\'' },
  { time: '12:04:15', level: 'info', text: 'Stack Begin' },
  { time: '12:04:15', level: 'info', text: "Script 'Workspace.Lobby.Door.Script', Line 14 - function onTouched" },
  { time: '12:04:15', level: 'info', text: 'Stack End' },
  { time: '12:04:21', level: 'print', text: 'Round 3 starting in 10s' },
  { time: '12:04:31', level: 'warn', text: 'Sound "rbxasset://sounds/bell.ogg" took 1.8s to load' },
  { time: '12:04:31', level: 'print', text: 'Round 3 started' },
];

const DOOR = `local door = script.Parent
local open = false

local function onTouched(hit: BasePart)
\tlocal character = hit.Parent
\tlocal humanoid = character:FindFirstChildOfClass("Humanoid")
\tif not humanoid or open then
\t\treturn
\tend
\topen = true
\tdoor.Transparency = 0.6
\tdoor.CanCollide = false
\ttask.wait(2)
\tdoor.Transparency = 0
\tdoor.CanCollide = true
\topen = false
end

door.Touched:Connect(onTouched)
`;

const ROUNDS = `--!strict
local Rounds = {}

export type Round = { number: number, startedAt: number }

local current: Round? = nil

function Rounds.start(n: number): Round
\tcurrent = { number = n, startedAt = os.clock() }
\tprint(\`Round {n} started\`)
\treturn current :: Round
end

function Rounds.current(): Round?
\treturn current
end

return Rounds
`;

const CAMERA = `local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local camera = workspace.CurrentCamera
local player = Players.LocalPlayer

RunService.RenderStepped:Connect(function(dt)
\tlocal root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
\tif root then
\t\tcamera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(root.Position + Vector3.new(0, 12, 18), root.Position), math.min(1, dt * 8))
\tend
end)
`;

const LEADERBOARD = `local Players = game:GetService("Players")

Players.PlayerAdded:Connect(function(player)
\tlocal stats = Instance.new("Folder")
\tstats.Name = "leaderstats"
\tstats.Parent = player

\tlocal coins = Instance.new("IntValue")
\tcoins.Name = "Coins"
\tcoins.Parent = stats
end)
`;

// The sample place: I(className, name, properties, children). Properties left out take the class defaults
// (lib/wax/classes.js); scripts carry their source.
const I = (className, name, props = {}, children = [], source) => ({ className, name, props, children, source });

export const TREE = [
  I('Workspace', 'Workspace', {}, [
    I('Camera', 'Camera', { FieldOfView: 70 }),
    I('Terrain', 'Terrain'),
    I('Baseplate', 'Baseplate', { Anchored: true, Size: [512, 20, 512], Position: [0, -10, 0], Color: [91, 93, 105], Locked: true }),
    I('SpawnLocation', 'SpawnLocation', { Anchored: true, Size: [12, 1, 12], Position: [0, 0.5, 0], Material: 'SmoothPlastic' }),
    I('Model', 'Lobby', {}, [
      I('Part', 'Floor', { Anchored: true, Size: [80, 1, 80], Position: [0, 0.5, -60], Material: 'WoodPlanks', Color: [124, 92, 70] }),
      I('Part', 'Door', { Anchored: true, Size: [6, 10, 1], Position: [0, 6, -20], Color: [105, 64, 40] }, [
        I('Script', 'Script', {}, [], DOOR),
        I('Sound', 'Creak', { SoundId: 'rbxasset://sounds/door.ogg', Volume: 0.5 }),
      ]),
      I('Part', 'Lamp', { Anchored: true, Size: [1, 1, 1], Position: [8, 9, -40], Material: 'Neon', Color: [255, 214, 140], Shape: 'Ball' }, [
        I('PointLight', 'PointLight', { Brightness: 2, Range: 16, Color: [255, 214, 140], Shadows: true }),
      ]),
      I('Model', 'Scoreboard', {}, [
        I('Part', 'Screen', { Anchored: true, Size: [12, 6, 0.4], Position: [0, 8, -99], Color: [17, 17, 17] }, [
          I('SurfaceGui', 'SurfaceGui', {}, [I('TextLabel', 'Title', { Text: 'Round 3', TextScaled: true, BackgroundTransparency: 1, TextColor3: [255, 255, 255], Font: 'Gotham', Size: '{1, 0},{1, 0}' })]),
        ]),
      ]),
    ]),
    I('Folder', 'Arena', {}, [
      I('Model', 'Ring', {}, [I('Part', 'Mat', { Anchored: true, Size: [40, 1, 40], Position: [0, 0.5, 80], Color: [196, 40, 28] })]),
      I('Sound', 'Bell', { SoundId: 'rbxasset://sounds/bell.ogg', Volume: 1 }),
    ]),
  ]),
  I('Players', 'Players', {}, [
    I('Player', 'builderman', { DisplayName: 'builderman', UserId: 156, AccountAge: 6503 }),
    I('Player', 'Guest_8812', { DisplayName: 'Guest_8812', UserId: 2849102, AccountAge: 12 }),
  ]),
  I('Lighting', 'Lighting', { ClockTime: 14.5 }, [I('Sky', 'Sky')]),
  I('ReplicatedStorage', 'ReplicatedStorage', {}, [I('Folder', 'Remotes', {}, [I('RemoteEvent', 'RoundChanged')]), I('ModuleScript', 'Rounds', {}, [], ROUNDS)]),
  I('ServerScriptService', 'ServerScriptService', {}, [I('Script', 'Leaderboard', {}, [], LEADERBOARD)]),
  I('StarterPlayer', 'StarterPlayer', {}, [I('StarterPlayerScripts', 'StarterPlayerScripts', {}, [I('LocalScript', 'FollowCamera', {}, [], CAMERA)])]),
];

export const FILES = [
  {
    name: 'autoexec.luau',
    modified: '12:02',
    content: `-- Runs first in the sample workspace.\nlocal started = os.clock()\nprint("[autoexec] hello from the sample files")\nprint(\`[autoexec] took {math.round((os.clock() - started) * 1000)} ms\`)\n`,
  },
  { name: 'leaderboard.luau', modified: 'Yesterday', content: LEADERBOARD },
  { name: 'rounds.luau', modified: 'Yesterday', content: ROUNDS },
  { name: 'follow-camera.luau', modified: 'Mon', content: CAMERA },
  {
    name: 'settings.json',
    modified: 'Mon',
    content: `{\n  "theme": "dark",\n  "fontSize": 13,\n  "strict": true,\n  "formatOnSave": false\n}\n`,
  },
  {
    name: 'notes.txt',
    modified: 'Dec 2',
    content: `Round timer feels long; try 90s.\nDoor script errors when an accessory touches it: check hit.Parent first.\nScoreboard text should scale.\n`,
  },
];

// Decompiler pane: one result that worked and one that didn't.
export const DECOMPILED_SAMPLE = {
  name: 'Workspace.Lobby.Door.Script',
  bytes: 1842,
  status: 'ok',
  source: `-- Decompiled by WaX (sample output)
local v1 = script.Parent
local v2 = false
local v3 = game:GetService("TweenService")

local function onTouched(p1)
	local v4 = p1.Parent:FindFirstChild("Humanoid")
	if not v4 or v2 then
		return
	end
	v2 = true
	local v5 = v3:Create(v1, TweenInfo.new(0.4), { Transparency = 0.8 })
	v5:Play()
	v1.CanCollide = false
	task.wait(--[[ unresolved: upvalue 3 ]] 2)
	v1.CanCollide = true
	v3:Create(v1, TweenInfo.new(0.4), { Transparency = 0 }):Play()
	v2 = --[[ unresolved: constant ]] false
end

v1.Touched:Connect(onTouched)
`,
  disassembly: `; proto 0 (main), 4 registers, 0 params
GETVARARGS    R0 0
GETIMPORT     R0 1          ; script
GETTABLEKS    R0 R0 K2      ; 'Parent'
LOADB         R1 0
GETIMPORT     R3 4          ; game
NAMECALL      R2 R3 K5      ; 'GetService'
LOADK         R4 K6         ; 'TweenService'
CALL          R2 3 2
NEWCLOSURE    R3 P0         ; onTouched
CAPTURE       REF R0
CAPTURE       REF R1
CAPTURE       VAL R2
GETTABLEKS    R5 R0 K7      ; 'Touched'
NAMECALL      R4 R5 K8      ; 'Connect'
MOVE          R6 R3
CALL          R4 3 1
RETURN        R0 1

; proto 1 (onTouched), 6 registers, 1 param
GETTABLEKS    R2 R0 K2      ; 'Parent'
NAMECALL      R1 R2 K9      ; 'FindFirstChild'
LOADK         R3 K10        ; 'Humanoid'
CALL          R1 3 2
JUMPIFNOT     R1 +2
GETUPVAL      R2 1
JUMPIFNOT     R2 +1
RETURN        R0 1
LOADB         R2 1
SETUPVAL      R2 1
GETUPVAL      R3 2
NAMECALL      R2 R3 K11     ; 'Create'
GETUPVAL      R4 0
GETIMPORT     R5 13         ; TweenInfo.new
LOADK         R6 K14        ; 0.4
CALL          R5 2 2
DUPTABLE      R6 15
LOADK         R7 K16        ; 0.8
SETTABLEKS    R7 R6 K17     ; 'Transparency'
CALL          R2 5 2
NAMECALL      R3 R2 K18     ; 'Play'
CALL          R3 2 1
RETURN        R0 1`,
  info: [
    { k: 'Source', v: 'Workspace.Lobby.Door.Script' },
    { k: 'Bytecode version', v: '6' },
    { k: 'Types version', v: '3' },
    { k: 'Protos', v: '2' },
    { k: 'Constants', v: '19' },
    { k: 'Upvalues', v: '3' },
    { k: 'Instructions', v: '40' },
    { k: 'Hash', v: '9f3c·a1e0·52bd·77c4' },
    { k: 'Decompiled in', v: '38 ms' },
  ],
};

export const DECOMPILED_FAILED_SAMPLE = {
  name: 'ReplicatedStorage.Rounds',
  bytes: 3310,
  status: 'failed',
  source: '',
  disassembly: `; proto 0 (main), 7 registers, 0 params
GETVARARGS    R0 0
DUPTABLE      R0 0
LOADN         R1 90
SETTABLEKS    R1 R0 K1      ; 'length'
; unknown opcode 0x5c at pc 4, stopping`,
  info: [
    { k: 'Source', v: 'ReplicatedStorage.Rounds' },
    { k: 'Bytecode version', v: '7' },
    { k: 'Error', v: 'Unknown opcode 0x5c at pc 4' },
  ],
};

// WaXSpy: remote calls in the sample place, made up.
export const SPY_SAMPLE = [
  { time: '12:05:01', dir: 'out', method: 'FireServer', remote: 'ReplicatedStorage.Remotes.Ready', class: 'RemoteEvent', args: [] },
  { time: '12:05:01', dir: 'in', method: 'OnClientEvent', remote: 'ReplicatedStorage.Remotes.RoundChanged', class: 'RemoteEvent', args: [3, 'Intermission', 10] },
  { time: '12:05:03', dir: 'out', method: 'InvokeServer', remote: 'ReplicatedStorage.Remotes.GetCoins', class: 'RemoteFunction', args: [] },
  { time: '12:05:03', dir: 'in', method: 'OnClientEvent', remote: 'ReplicatedStorage.Remotes.CoinsChanged', class: 'RemoteEvent', args: [156] },
  { time: '12:05:07', dir: 'out', method: 'FireServer', remote: 'ReplicatedStorage.Remotes.Emote', class: 'RemoteEvent', args: ['wave'] },
  { time: '12:05:11', dir: 'in', method: 'OnClientEvent', remote: 'ReplicatedStorage.Remotes.RoundChanged', class: 'RemoteEvent', args: [3, 'Started', 90] },
  { time: '12:05:12', dir: 'out', method: 'FireServer', remote: 'ReplicatedStorage.Remotes.DoorTouched', class: 'RemoteEvent', args: ['Workspace.Lobby.Door', true] },
  { time: '12:05:15', dir: 'out', method: 'FireServer', remote: 'ReplicatedStorage.Remotes.SetSetting', class: 'RemoteEvent', args: [{ music: false, volume: 0.4 }] },
  { time: '12:05:19', dir: 'in', method: 'OnClientEvent', remote: 'ReplicatedStorage.Remotes.Notify', class: 'RemoteEvent', args: ['Round 3 started', 'info'] },
  { time: '12:05:22', dir: 'out', method: 'InvokeServer', remote: 'ReplicatedStorage.Remotes.GetLeaderboard', class: 'RemoteFunction', args: [10] },
];

// Hooks pane.
export const HOOKS_SAMPLE = [
  { id: 'h1', kind: 'function', target: 'print', hook: 'function(...)\n\tlog("print", ...)\n\treturn old(...)\nend', active: true, installedAt: '12:06:02' },
  { id: 'h2', kind: 'function', target: 'warn', hook: 'function(...)\n\tlog("warn", ...)\n\treturn old(...)\nend', active: true, installedAt: '12:06:02' },
  { id: 'h3', kind: 'proto', target: 'Workspace.Lobby.Door.Script › onTouched', hook: 'prepared: countTouches', active: true, installedAt: '12:06:14' },
  { id: 'h4', kind: 'function', target: 'ReplicatedStorage.Rounds.startRound', hook: 'function(n)\n\tlog("round", n)\n\treturn old(n)\nend', active: false, installedAt: '12:07:40' },
  { id: 'h5', kind: 'proto', target: 'ServerScriptService.Leaderboard › onPlayerAdded', hook: 'prepared: traceCalls', active: false, installedAt: '12:08:05' },
];

// Fonts pane: glyph atlases in the format lib/wax/atlas.js reads.
const PIXEL_5X7 = `# Pixel 5x7
height 7
advance 6
A 01110 10001 10001 11111 10001 10001 10001
B 11110 10001 10001 11110 10001 10001 11110
C 01110 10001 10000 10000 10000 10001 01110
D 11100 10010 10001 10001 10001 10010 11100
E 11111 10000 10000 11110 10000 10000 11111
F 11111 10000 10000 11110 10000 10000 10000
G 01110 10001 10000 10111 10001 10001 01111
H 10001 10001 10001 11111 10001 10001 10001
I 01110 00100 00100 00100 00100 00100 01110
J 00111 00010 00010 00010 00010 10010 01100
K 10001 10010 10100 11000 10100 10010 10001
L 10000 10000 10000 10000 10000 10000 11111
M 10001 11011 10101 10101 10001 10001 10001
N 10001 10001 11001 10101 10011 10001 10001
O 01110 10001 10001 10001 10001 10001 01110
P 11110 10001 10001 11110 10000 10000 10000
Q 01110 10001 10001 10001 10101 10010 01101
R 11110 10001 10001 11110 10100 10010 10001
S 01111 10000 10000 01110 00001 00001 11110
T 11111 00100 00100 00100 00100 00100 00100
U 10001 10001 10001 10001 10001 10001 01110
V 10001 10001 10001 10001 10001 01010 00100
W 10001 10001 10001 10101 10101 10101 01010
X 10001 10001 01010 00100 01010 10001 10001
Y 10001 10001 01010 00100 00100 00100 00100
Z 11111 00001 00010 00100 01000 10000 11111`;

const TINY_3X5 = `# Tiny 3x5 (no J, Q, X, Z yet)
height 5
advance 4
A 010 101 111 101 101
B 110 101 110 101 110
C 011 100 100 100 011
D 110 101 101 101 110
E 111 100 110 100 111
F 111 100 110 100 100
G 011 100 101 101 011
H 101 101 111 101 101
I 111 010 010 010 111
K 101 101 110 101 101
L 100 100 100 100 111
M 101 111 111 101 101
N 110 101 101 101 101
O 010 101 101 101 010
P 110 101 110 100 100
R 110 101 110 101 101
S 011 100 010 001 110
T 111 010 010 010 010
U 101 101 101 101 111
V 101 101 101 101 010
W 101 101 111 111 101
Y 101 101 010 010 010`;

const font = (name, data, active) => ({ name, data, ...parseAtlas(data), active });
export const FONTS_SAMPLE = [font('Pixel 5x7', PIXEL_5X7, true), font('Tiny 3x5', TINY_3X5, false)];

// Explorer's Actors view.
export const ACTORS_SAMPLE = [
  { name: 'NPCBrain', className: 'Actor', state: 'running' },
  { name: 'Pathfinding', className: 'Actor', state: 'running' },
  { name: 'TerrainStreamer', className: 'Actor', state: 'idle' },
  { name: 'Ambience', className: 'Actor', state: 'idle' },
];

// Files actions: what Check project finds in the sample files.
export const CHECK_SAMPLE = [
  { file: 'rounds.luau', line: 12, message: "Unknown global 'roundLenght'" },
  { file: 'leaderboard.luau', line: 8, message: 'Value of type Instance? could be nil' },
];

// The assistant's project context chip.
export const PROJECT_CONTEXT_SAMPLE = { scripts: 6, folders: 2, deps: 3 };
