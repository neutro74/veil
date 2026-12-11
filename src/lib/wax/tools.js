// Tools the WaX assistant can call: Roblox's API docs, WaX's API docs, and the running game (its layout,
// scripts and files) through the executor.
import { docLookup, docSearch, waxDocs, setGameTree, game } from './context.js';
import { waxRequest, executorReady } from './exec.js';
import { readScriptHex, readScriptSource, listScripts } from './scriptread.js';
import { decompileHex, disassembleHex, diagnoseHex } from './decompile.js';
import * as analyzer from './analyzer.js';
import { lib, create as createScript, byId } from './store.svelte.js';
import { bundleSource } from './bundle.js';
import * as project from './project.js';
import { projectAware, lineOf } from './project.js';
import { projectData } from './bundle.js';

const fileOp = (f) => {
  try {
    return f();
  } catch (e) {
    return 'Failed: ' + (e?.message || e);
  }
};

const fn = (name, description, properties = {}, required = []) => ({
  type: 'function',
  function: { name, description, parameters: { type: 'object', properties, required } },
});

export const WAX_TOOLS = [
  fn('roblox_api_search', 'Search Roblox\'s Luau/Roblox API docs (classes, methods, properties, globals) by name.', { query: { type: 'string' } }, ['query']),
  fn('roblox_api_doc', 'Full documentation for one Roblox API symbol, e.g. "Instance.new" or "Players.GetPlayers".', { symbol: { type: 'string' } }, ['symbol']),
  fn('wax_api_search', 'Search the WaX executor API docs by name (getgenv, hookfunction, readfile, ...).', { query: { type: 'string' } }, ['query']),
  fn(
    'game_tree',
    'Read the running game\'s DataModel: the instances under a path (default "game"), down to a depth. Use it to learn the game\'s layout.',
    { path: { type: 'string' }, depth: { type: 'integer' } },
    [],
  ),
  fn('read_game_file', 'Read an instance (and a script\'s Source when the client exposes it) from the running game by DataModel path (e.g. "Workspace.Door.Script").', { path: { type: 'string' } }, ['path']),
  fn('read_instance', 'Read one instance in detail: class, full name, common properties, attributes, tags, children, and Source for scripts.', { path: { type: 'string' } }, ['path']),
  fn('search_instances', 'Find instances in the running game by name substring and/or exact ClassName. Returns up to 80 full names.', { query: { type: 'string' }, class: { type: 'string' } }, []),
  fn('game_info', 'Game identity and summary: PlaceId, GameId, player list, Workspace/game children counts.', {}, []),
  fn('list_game_files', 'List the children (names and classes) at a DataModel path, or the services at the top.', { path: { type: 'string' } }, []),
  fn('search_scripts', 'Find client-visible scripts by name or path substring. Returns DataModel full names with class names.', { query: { type: 'string' } }, ['query']),
  fn('get_script_bytecode', 'Read a script\'s client bytecode as hex. Use decompile_script for readable source.', { path: { type: 'string' } }, ['path']),
  fn('decompile_script', 'Decompile a script from the running game into Luau source. Handles Roblox v14 bytecode and returns readable Luau.', { path: { type: 'string' } }, ['path']),
  fn('disassemble_script', 'Disassemble a script from the running game into readable Roblox Luau opcodes.', { path: { type: 'string' } }, ['path']),
  fn('diagnose_script', 'Decompile a running script and report semantic defects/suspicious constructs found by the decompiler.', { path: { type: 'string' } }, ['path']),
  fn('remote_spy', 'RemoteSpy: start/stop/read/clear logs of RemoteEvent FireServer, RemoteFunction InvokeServer, OnClientEvent and OnClientInvoke calls.', { action: { type: 'string', enum: ['start', 'stop', 'get', 'clear'] } }, ['action']),
  fn('decompile_bytecode', 'Decompile raw Roblox Source-blob or Luau v14 bytecode, supplied as hex.', { hex: { type: 'string' } }, ['hex']),
  fn('run_luau', 'Run Luau in the running game and return print/warn output and the return value. mode "wax" (executor env) or "roblox" (game console env).', { source: { type: 'string' }, mode: { type: 'string' }, timeout: { type: 'integer' } }, ['source']),
  fn('typecheck_luau', 'Type-check Luau source with Roblox definitions and return diagnostics.', { source: { type: 'string' }, strict: { type: 'boolean' } }, ['source']),
  fn('inspect_gui', 'Measure a UI in the running game and report what looks broken: text that does not fit (TextFits false), things off screen or cut off by a clipping parent, overlapping siblings, low-contrast or tiny text, plus the layout in absolute pixels. Pass the ScreenGui or frame name (searched under gethui() and PlayerGui) or a full path; with no name it lists the GUIs. Use it after building or changing UI, and fix every problem it reports.', { name: { type: 'string' } }, []),
  fn('typecheck_project', 'Type-check every file in the user\'s WaX project library and return diagnostics grouped by file.', { strict: { type: 'boolean' } }, []),
  fn('run_project_file', 'Run a project file in the live game, together with every project file it require()s, and return its print/warn output, errors and return value.', { path: { type: 'string' }, mode: { type: 'string', enum: ['wax', 'roblox'] } }, ['path']),
  fn('list_project_files', 'List the user\'s WaX project (folders and files, with line counts).', {}, []),
  fn('read_project_file', 'Read a project file with line numbers. Always read a file before editing it.', { path: { type: 'string' } }, ['path']),
  fn('write_project_file', 'Create a project file, or replace a whole file. Paths use folders, e.g. "lib/signal". Prefer edit_project_file for changes to an existing file.', { path: { type: 'string' }, code: { type: 'string' } }, ['path', 'code']),
  fn(
    'edit_project_file',
    'Change an existing project file with exact find/replace edits, applied in order. Each "find" must match the current text exactly (whitespace included) and occur once, unless all is true.',
    { path: { type: 'string' }, edits: { type: 'array', items: { type: 'object', properties: { find: { type: 'string' }, replace: { type: 'string' }, all: { type: 'boolean' } }, required: ['find', 'replace'] } } },
    ['path', 'edits'],
  ),
  fn('delete_project_file', 'Delete a project file.', { path: { type: 'string' } }, ['path']),
  fn('move_project_file', 'Rename or move a project file to a new path (folders are created as needed). Update require() paths that pointed at it.', { path: { type: 'string' }, to: { type: 'string' } }, ['path', 'to']),
  fn('open_project_file', 'Open a project file in the editor so the user sees it.', { path: { type: 'string' } }, ['path']),
];

// Handled by the agent loop itself (it updates the plan shown above the conversation).
export const PLAN_TOOL = fn(
  'update_plan',
  'Show or update your plan for a multi-step task: the whole list each time, each step with a status.',
  { steps: { type: 'array', items: { type: 'object', properties: { title: { type: 'string' }, status: { type: 'string', enum: ['pending', 'active', 'done'] } }, required: ['title', 'status'] } } },
  ['steps'],
);

const luaStr = (s) => '"' + String(s ?? '').replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';

const RESOLVE = `
local root = game
for seg in tostring(PATH):gmatch("[^.]+") do
  if not (root == game and (seg == "game" or seg == "Game")) then root = root:FindFirstChild(seg) end
  if not root then return "not found: " .. PATH end
end`;

function treeQuery(path, depth) {
  return `${RESOLVE.replace('PATH', luaStr(path || 'game'))}
local out = {}
local function walk(i, d)
  out[#out + 1] = i:GetFullName() .. " [" .. i.ClassName .. "]"
  if d < DEPTH then for _, c in ipairs(i:GetChildren()) do walk(c, d + 1) end end
end
walk(root, 0)
return table.concat(out, "\\n")`.replace('DEPTH', String(Math.max(1, Math.min(6, depth || 3))));
}

function instanceQuery(path) {
  return `${RESOLVE.replace('PATH', luaStr(path))}
local out = {}
out[#out + 1] = root:GetFullName() .. " [" .. root.ClassName .. "]"
if root.Parent then out[#out + 1] = "parent " .. root.Parent:GetFullName() end
local okAttrs, attrs = pcall(function() return root:GetAttributes() end)
if okAttrs and type(attrs) == "table" then for k, v in pairs(attrs) do out[#out + 1] = "attribute " .. tostring(k) .. " = " .. tostring(v) end end
local okTags, tags = pcall(function() return root:GetTags() end)
if okTags and type(tags) == "table" and #tags > 0 then out[#out + 1] = "tags " .. table.concat(tags, ",") end
local props = { "Name", "ClassName", "Position", "Size", "CFrame", "Color", "Material", "Transparency", "Anchored", "CanCollide", "Value", "Text", "Enabled", "Visible", "Health", "MaxHealth", "WalkSpeed", "JumpPower", "Source" }
for _, p in ipairs(props) do
  local ok, v = pcall(function() return root[p] end)
  if p == "Source" and root:IsA("LuaSourceContainer") and ok and tostring(v) == "" then
    out[#out + 1] = "Source = (empty on the client; the script is compiled bytecode)"
  elseif ok and v ~= nil then
    local tv = typeof(v)
    if tv == "string" or tv == "number" or tv == "boolean" or tv == "Vector3" or tv == "Color3" or tv == "CFrame" or tv == "UDim2" or tv == "EnumItem" then
      out[#out + 1] = p .. " = " .. tostring(v)
    end
  end
end
for _, c in ipairs(root:GetChildren()) do out[#out + 1] = "child " .. c.Name .. " [" .. c.ClassName .. "]" end
return table.concat(out, "\\n")`;
}

// A UI's layout as measured in the game, with what usually looks broken: text that doesn't fit, things off
// screen or spilling out of a clipping parent, overlapping siblings, unreadable contrast, tiny text.
function guiQuery(name) {
  return `local NAME = ${luaStr(name || '')}
local players = game:GetService("Players")
local hui = (typeof(gethui) == "function") and gethui() or nil
local places = {}
if hui then places[#places + 1] = hui; if hui.Parent then places[#places + 1] = hui.Parent end end
local pg = players.LocalPlayer and players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
if pg then places[#places + 1] = pg end
local root
if NAME:find("%.") then
  root = game
  for seg in NAME:gmatch("[^.]+") do
    if not (root == game and (seg == "game" or seg == "Game")) then root = root and root:FindFirstChild(seg) end
  end
elseif NAME ~= "" then
  for _, place in ipairs(places) do root = root or place:FindFirstChild(NAME, true) end
end
if not root then
  local names = {}
  for _, place in ipairs(places) do
    for _, c in ipairs(place:GetChildren()) do
      if c:IsA("LayerCollector") and c ~= hui then names[#names + 1] = c:GetFullName() end
    end
  end
  return (NAME ~= "" and ("No GUI named " .. NAME .. ". ") or "") .. "GUIs you can inspect:\\n" .. table.concat(names, "\\n")
end
local view = workspace.CurrentCamera.ViewportSize
local out, findings = {}, {}
local function add(kind, text) if #findings < 40 then findings[#findings + 1] = "- " .. kind .. ": " .. text end end
local function rel(o) local s = o:GetFullName(); local r = root:GetFullName(); return (s:sub(1, #r) == r) and (root.Name .. s:sub(#r + 1)) or s end
local function hex(c) return string.format("#%02x%02x%02x", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255)) end
local function lum(c)
  local function ch(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
  return 0.2126 * ch(c.R) + 0.7152 * ch(c.G) + 0.0722 * ch(c.B)
end
local function shown(o)
  local p = o
  while p and p ~= root.Parent do
    if p:IsA("GuiObject") and not p.Visible then return false end
    if p:IsA("LayerCollector") and not p.Enabled then return false end
    p = p.Parent
  end
  return true
end
local function backdrop(o)
  local p = o
  while p and p:IsA("GuiObject") do
    if p.BackgroundTransparency < 0.5 and p ~= o then return p.BackgroundColor3 end
    p = p.Parent
  end
  return nil
end
local function laidOut(o) return o.Parent and (o.Parent:FindFirstChildOfClass("UIListLayout") or o.Parent:FindFirstChildOfClass("UIGridLayout")) ~= nil end
local count = 0
local function visit(o, depth)
  if o:IsA("GuiObject") and shown(o) then
    count += 1
    local p, s = o.AbsolutePosition, o.AbsoluteSize
    local line = string.rep("  ", depth) .. o.Name .. " [" .. o.ClassName .. "] at " .. math.floor(p.X) .. "," .. math.floor(p.Y) .. " size " .. math.floor(s.X) .. "x" .. math.floor(s.Y)
    if o.BackgroundTransparency < 1 then line ..= " bg " .. hex(o.BackgroundColor3) .. (o.BackgroundTransparency > 0 and (" a" .. string.format("%.2f", 1 - o.BackgroundTransparency)) or "") end
    if o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox") then
      local t = o.Text
      line ..= " text " .. string.format("%q", #t > 40 and (t:sub(1, 40) .. "…") or t) .. " " .. hex(o.TextColor3) .. " " .. tostring(o.TextSize) .. "px"
      if t ~= "" and not o.TextFits then add("TEXT DOESN'T FIT", rel(o) .. " " .. string.format("%q", t:sub(1, 60)) .. " in " .. math.floor(s.X) .. "x" .. math.floor(s.Y)) end
      if t ~= "" and o.TextSize < 11 and not o.TextScaled then add("TINY TEXT", rel(o) .. " is " .. o.TextSize .. "px") end
      local bg = backdrop(o) or (o.BackgroundTransparency < 0.5 and o.BackgroundColor3 or nil)
      if bg and t ~= "" and o.TextTransparency < 0.5 then
        local a, b = lum(o.TextColor3), lum(bg)
        local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
        if ratio < 3 then add("LOW CONTRAST", rel(o) .. " text " .. hex(o.TextColor3) .. " on " .. hex(bg) .. string.format(" (%.1f:1)", ratio)) end
      end
    end
    if count <= 160 then out[#out + 1] = line end
    if s.X < 1 or s.Y < 1 then add("ZERO SIZE", rel(o)) end
    if p.X + s.X < 0 or p.Y + s.Y < 0 or p.X > view.X or p.Y > view.Y then add("OFF SCREEN", rel(o) .. " at " .. math.floor(p.X) .. "," .. math.floor(p.Y))
    elseif (p.X < -1 or p.Y < -1 or p.X + s.X > view.X + 1 or p.Y + s.Y > view.Y + 1) and depth <= 2 then add("PARTLY OFF SCREEN", rel(o)) end
    local parent = o.Parent
    if parent and parent:IsA("GuiObject") and parent.ClipsDescendants and not parent:IsA("ScrollingFrame") then
      local pp, ps = parent.AbsolutePosition, parent.AbsoluteSize
      if p.X < pp.X - 1 or p.Y < pp.Y - 1 or p.X + s.X > pp.X + ps.X + 1 or p.Y + s.Y > pp.Y + ps.Y + 1 then add("CUT OFF BY PARENT", rel(o) .. " spills out of " .. parent.Name .. " (ClipsDescendants)") end
    end
  end
  local kids = {}
  for _, c in ipairs(o:GetChildren()) do if c:IsA("GuiObject") then kids[#kids + 1] = c end end
  -- Overlapping siblings that aren't in a layout.
  for i = 1, #kids do
    local a = kids[i]
    if a.Visible and not laidOut(a) and (a.BackgroundTransparency < 1 or a:IsA("TextLabel") or a:IsA("TextButton")) then
      for j = i + 1, #kids do
        local b = kids[j]
        if b.Visible and (b.BackgroundTransparency < 1 or b:IsA("TextLabel") or b:IsA("TextButton")) then
          local ap, as, bp, bs = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
          local w = math.min(ap.X + as.X, bp.X + bs.X) - math.max(ap.X, bp.X)
          local h = math.min(ap.Y + as.Y, bp.Y + bs.Y) - math.max(ap.Y, bp.Y)
          local small = math.min(as.X * as.Y, bs.X * bs.Y)
          if w > 0 and h > 0 and small > 0 and (w * h) / small > 0.3 then add("OVERLAP", rel(a) .. " and " .. b.Name) end
        end
      end
    end
  end
  for _, c in ipairs(o:GetChildren()) do visit(c, depth + (o:IsA("GuiObject") and 1 or 0)) end
end
visit(root, 0)
local head = root:GetFullName() .. " [" .. root.ClassName .. "], screen " .. math.floor(view.X) .. "x" .. math.floor(view.Y) .. ", " .. count .. " visible objects"
return head .. "\\n" .. (#findings > 0 and ("Problems:\\n" .. table.concat(findings, "\\n")) or "No layout problems found.") .. "\\nLayout (absolute pixels):\\n" .. table.concat(out, "\\n") .. (count > 160 and "\\n… (" .. (count - 160) .. " more)" or "")`;
}

function searchQuery(query, className) {
  return `local q = string.lower(${luaStr(query || '')})
local cls = ${luaStr(className || '')}
local out, n = {}, 0
for _, i in ipairs(game:GetDescendants()) do
  if (cls == "" or i.ClassName == cls) and (q == "" or string.find(string.lower(i.Name), q, 1, true)) then
    out[#out + 1] = i:GetFullName() .. " [" .. i.ClassName .. "]"
    n = n + 1
    if n >= 80 then break end
  end
end
return table.concat(out, "\\n")`;
}

function infoQuery() {
  return `local p = game:GetService("Players")
local w = game:GetService("Workspace")
local names = {}
for _, pl in ipairs(p:GetPlayers()) do names[#names + 1] = pl.Name end
return "PlaceId " .. tostring(game.PlaceId) .. "\\nGameId " .. tostring(game.GameId) .. "\\nplayers " .. tostring(#names) .. ": " .. table.concat(names, ", ") .. "\\nlocalPlayer " .. tostring(p.LocalPlayer and p.LocalPlayer.Name) .. "\\nworkspaceChildren " .. tostring(#w:GetChildren()) .. "\\ngameChildren " .. tostring(#game:GetChildren())`;
}

function listQuery(path) {
  return `${RESOLVE.replace('PATH', luaStr(path || 'game'))}
local out = {}
for _, c in ipairs(root:GetChildren()) do out[#out + 1] = c.Name .. " [" .. c.ClassName .. "]" end
return table.concat(out, "\\n")`;
}

async function gameTool(lua) {
  if (!executorReady()) return 'No game is running. Start a game in Veilblox first.';
  try {
    return String(await waxRequest(lua));
  } catch (e) {
    return 'Failed: ' + (e?.message || e);
  }
}

// Runs source with print/warn captured, so the assistant sees console output as well as the return value. The page
// compiles it (the client has no compiler), so a syntax error comes straight back without a trip to the game.
async function runLuau(source, mode = 'wax', timeout = 20000, name = 'assistant') {
  if (!executorReady()) return 'No game is running. Start a game in Veilblox first.';
  const src = String(source ?? '');
  if (!src.trim()) return 'Nothing to run.';
  let hex;
  try {
    hex = await analyzer.compile(src);
  } catch (e) {
    return 'compile error: ' + (e?.message || e);
  }
  const lua = `local out = {}
local env = setmetatable({}, { __index = getfenv(0) })
local function fmt(...)
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end
  return table.concat(t, "\\t")
end
env.print = function(...) out[#out + 1] = fmt(...) end
env.warn = function(...) out[#out + 1] = "warn: " .. fmt(...) end
local blob = (${luaStr(hex)}):gsub("%x%x", function(c) return string.char(tonumber(c, 16)) end)
local f, err = loadstring(blob, ${luaStr('=' + name)})
if type(f) ~= "function" then return "load error: " .. tostring(err) end
if setfenv then pcall(setfenv, f, env) end
local ok, a, b = pcall(f)
if not ok then out[#out + 1] = "error: " .. tostring(a)
elseif a ~= nil then out[#out + 1] = "return: " .. tostring(a) .. (b ~= nil and (", " .. tostring(b)) or "") end
return table.concat(out, "\\n")`;
  try {
    const text = await waxRequest(lua, timeout, mode === 'roblox' ? 'roblox' : 'wax');
    return String(text ?? '').slice(0, 60000) || '(no output)';
  } catch (e) {
    return 'Failed: ' + (e?.message || e);
  }
}

// Runs a project file with the files it requires (lib/wax/bundle.js), output captured.
async function runProject(f, mode = 'wax', timeout = 30000) {
  if (!executorReady()) return 'No game is running. Start a game in Veilblox first.';
  let lua;
  try {
    lua = await bundleSource(f, { capture: true });
  } catch (e) {
    return 'error: ' + (e?.message || e);
  }
  try {
    const text = await waxRequest(lua, timeout, mode === 'roblox' ? 'roblox' : 'wax');
    return String(text ?? '').slice(0, 60000) || '(no output)';
  } catch (e) {
    return 'Failed: ' + (e?.message || e);
  }
}

const projectPath = (s) => (s.folder ? s.folder + '/' : '') + s.name;
function findProjectFile(path) {
  const p = String(path || '').replace(/^\/+/, '');
  return lib.data.scripts.find((s) => projectPath(s) === p) ?? lib.data.scripts.find((s) => s.name === p || s.id === p);
}
function projectListing() {
  const byFolder = new Map();
  for (const s of lib.data.scripts) {
    const f = s.folder || '';
    if (!byFolder.has(f)) byFolder.set(f, []);
    byFolder.get(f).push(s);
  }
  const lines = [];
  for (const f of [...lib.data.folders, ...[...byFolder.keys()].filter((x) => x && !lib.data.folders.includes(x))]) {
    lines.push(f + '/');
    for (const s of byFolder.get(f) || []) lines.push('  ' + s.name + ' (' + s.code.split('\n').length + ' lines)');
  }
  for (const s of byFolder.get('') || []) lines.push(s.name + ' (' + s.code.split('\n').length + ' lines)');
  return lines.join('\n') || 'The project library is empty.';
}

export async function runWaxTool(name, a = {}) {
  switch (name) {
    case 'roblox_api_search': {
      const keys = docSearch(a.query);
      if (!keys.length) return 'No matches.';
      return keys
        .map((k) => {
          const d = docLookup(k);
          return d ? `${k}: ${d.text.slice(0, 240)}` : k;
        })
        .join('\n');
    }
    case 'roblox_api_doc': {
      const d = docLookup(a.symbol);
      if (!d) {
        const keys = docSearch(a.symbol);
        return keys.length ? 'Did you mean:\n' + keys.join('\n') : 'Not found.';
      }
      let out = `${a.symbol}: ${d.text}`;
      if (d.params.length) out += '\nParams: ' + d.params.map(([n, t]) => `${n} (${t})`).join('; ');
      if (d.returns.length) out += '\nReturns: ' + d.returns.join('; ');
      if (d.link) out += '\n' + d.link;
      return out;
    }
    case 'wax_api_search': {
      const lines = waxDocs().split('\n');
      const q = String(a.query || '').toLowerCase();
      const hits = lines.filter((l) => l.toLowerCase().includes(q)).slice(0, 20);
      return hits.length ? hits.join('\n') : 'No matches in the WaX API docs.';
    }
    case 'game_tree': {
      const s = await gameTool(treeQuery(a.path, a.depth));
      if (a.path === undefined || a.path === '' || a.path === 'game') setGameTree(s);
      return s;
    }
    case 'read_game_file': {
      const s = await gameTool(instanceQuery(a.path));
      game.files.add(`${a.path} (${s.split('\n')[0]}, ${Math.max(0, s.length - s.indexOf('\n') - 1)} chars)`);
      return s;
    }
    case 'read_instance':
      return gameTool(instanceQuery(a.path));
    case 'inspect_gui':
      return gameTool(guiQuery(a.name));
    case 'search_instances':
      return gameTool(searchQuery(a.query, a.class));
    case 'game_info':
      return gameTool(infoQuery());
    case 'list_game_files':
      return gameTool(listQuery(a.path));
    case 'search_scripts': {
      if (!executorReady()) return 'No game is running. Start a game in Veilblox first.';
      try {
        const s = await listScripts(a.query || '');
        return s || 'No scripts matched.';
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    }
    case 'get_script_bytecode':
      try {
        const hex = await readScriptHex(a.path);
        return `hex ${hex.length / 2} bytes:\n${hex}`;
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    case 'decompile_script':
      try {
        const hex = await readScriptHex(a.path);
        const src = await decompileHex(hex);
        game.files.add(`${a.path} (decompiled, ${src.split('\n').length} lines)`);
        return src;
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    case 'disassemble_script':
      try {
        const hex = await readScriptHex(a.path);
        return await disassembleHex(hex, { opmap: true });
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    case 'diagnose_script':
      try {
        const hex = await readScriptHex(a.path);
        return await diagnoseHex(hex);
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    case 'remote_spy': {
      const action = String(a.action || 'get').toLowerCase();
      if (action === 'start') return gameTool('remotespy.start(); return "RemoteSpy on"');
      if (action === 'stop') return gameTool('remotespy.stop(); return "RemoteSpy off"');
      if (action === 'clear') return gameTool('remotespy.clear(); return "RemoteSpy cleared"');
      return gameTool('local s = remotespy.dump(); if s == "" then return "No remote calls logged." end return s');
    }
    case 'decompile_bytecode':
      try {
        return await decompileHex(String(a.hex || '').replace(/\s+/g, ''));
      } catch (e) {
        return 'Failed: ' + (e?.message || e);
      }
    case 'run_luau':
      return runLuau(a.source, a.mode, a.timeout);
    case 'typecheck_luau': {
      try {
        const problems = await analyzer.check(String(a.source ?? ''), a.strict !== false);
        if (!problems.length) return 'No problems.';
        return problems.map((p) => `line ${lineOf(p)}: ${p.severity || 'error'}: ${p.message}`).join('\n');
      } catch (e) {
        return 'Type checker unavailable: ' + (e?.message || e);
      }
    }
    case 'typecheck_project': {
      // Every file, with requires between project files resolved: calling a function another module doesn't
      // have, or passing it the wrong types, is an error here.
      const strict = a.strict !== false;
      const out = [];
      const paths = lib.data.scripts.map(projectPath);
      let results = null;
      try {
        results = await analyzer.checkProject(projectData(), paths, strict);
      } catch (e) {
        return 'Type checker unavailable: ' + (e?.message || e);
      }
      for (const f of lib.data.scripts) {
        const problems = projectAware(results[projectPath(f)] ?? [], f.code, projectPath(f));
        if (!problems.length) continue;
        out.push(`${projectPath(f)}:`);
        for (const p of problems.slice(0, 50)) out.push(`  line ${lineOf(p)}: ${p.severity || 'error'}: ${p.message}`);
      }
      return out.length ? out.join('\n') : 'No problems in the project.';
    }
    case 'run_project_file': {
      const f = findProjectFile(a.path);
      if (!f) return 'No project file named ' + a.path + '. Use list_project_files.';
      return runProject(f, a.mode);
    }
    case 'list_project_files':
      return projectListing();
    case 'read_project_file': {
      const f = findProjectFile(a.path);
      if (!f) return 'No project file named ' + a.path + '. Use list_project_files.';
      const lines = f.code.split('\n');
      const w = String(lines.length).length;
      return `-- ${projectPath(f)} (${lines.length} lines)\n` + lines.map((l, i) => `${String(i + 1).padStart(w)}| ${l}`).join('\n');
    }
    case 'write_project_file':
      return fileOp(() => project.write(a.path, a.code));
    case 'edit_project_file':
      return fileOp(() => project.edit(a.path, Array.isArray(a.edits) ? a.edits : []));
    case 'delete_project_file':
      return fileOp(() => project.del(a.path));
    case 'move_project_file':
      return fileOp(() => project.move(a.path, a.to));
    case 'open_project_file':
      return fileOp(() => project.open(a.path));
  }
  return 'Unknown tool: ' + name;
}
