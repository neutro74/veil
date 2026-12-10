// Tools the WaX assistant can call: Roblox's API docs, WaX's API docs, and the running game (its layout,
// scripts and files) through the executor.
import { docLookup, docSearch, waxDocs, setGameTree, game } from './context.js';
import { waxRequest, executorReady } from './exec.js';
import { readScriptHex, readScriptSource, listScripts } from './scriptread.js';
import { decompileHex, disassembleHex, diagnoseHex } from './decompile.js';
import * as analyzer from './analyzer.js';
import { lib, create as createScript, byId } from './store.svelte.js';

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
  fn('typecheck_project', 'Type-check every file in the user\'s WaX project library and return diagnostics grouped by file.', { strict: { type: 'boolean' } }, []),
  fn('run_project_file', 'Run a file from the WaX project library by path or name.', { path: { type: 'string' }, mode: { type: 'string' } }, ['path']),
  fn('list_project_files', 'List the user\'s WaX project library (folders and files).', {}, []),
  fn('read_project_file', 'Read a file from the WaX project library by path or name.', { path: { type: 'string' } }, ['path']),
  fn('write_project_file', 'Create or overwrite a file in the WaX project library. Use folder paths like "lib/util".', { path: { type: 'string' }, code: { type: 'string' } }, ['path', 'code']),
];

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

// Runs source with print/warn captured, so the assistant sees console output as well as the return value.
async function runLuau(source, mode = 'wax', timeout = 20000, name = 'assistant') {
  if (!executorReady()) return 'No game is running. Start a game in Veilblox first.';
  const src = String(source ?? '');
  if (!src.trim()) return 'Nothing to run.';
  const lua = `local src = ${luaStr(src)}
local out = {}
local env = setmetatable({}, { __index = getfenv(0) })
local function fmt(...)
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end
  return table.concat(t, "\\t")
end
env.print = function(...) out[#out + 1] = fmt(...) end
env.warn = function(...) out[#out + 1] = "warn: " .. fmt(...) end
local f, err = loadstring(src, ${luaStr(name)})
if type(f) ~= "function" then return "compile error: " .. tostring(err) end
if setfenv then pcall(setfenv, f, env) end
local ok, a, b, c = pcall(f)
if not ok then out[#out + 1] = "error: " .. tostring(a)
elseif a ~= nil then out[#out + 1] = "return: " .. tostring(a)
elseif b ~= nil then out[#out + 1] = "return: " .. tostring(a) .. ", " .. tostring(b) end
return table.concat(out, "\\n")`;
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
        return problems.map((p) => `line ${p.line}: ${p.severity || 'error'}: ${p.message}`).join('\n');
      } catch (e) {
        return 'Type checker unavailable: ' + (e?.message || e);
      }
    }
    case 'typecheck_project': {
      const strict = a.strict !== false;
      const out = [];
      for (const f of lib.data.scripts) {
        try {
          const problems = await analyzer.check(f.code, strict);
          if (!problems.length) continue;
          out.push(`${projectPath(f)}:`);
          for (const p of problems.slice(0, 50)) out.push(`  line ${p.line}: ${p.severity || 'error'}: ${p.message}`);
        } catch (e) {
          out.push(`${projectPath(f)}: checker failed: ${e?.message || e}`);
        }
      }
      return out.length ? out.join('\n') : 'No problems in the project.';
    }
    case 'run_project_file': {
      const f = findProjectFile(a.path);
      if (!f) return 'No project file named ' + a.path + '. Use list_project_files.';
      return runLuau(f.code, a.mode, 20000, f.name);
    }
    case 'list_project_files':
      return projectListing();
    case 'read_project_file': {
      const f = findProjectFile(a.path);
      return f ? `-- ${projectPath(f)}\n${f.code}` : 'No project file named ' + a.path + '.';
    }
    case 'write_project_file': {
      const path = String(a.path || '').trim().replace(/^\/+/, '');
      if (!path) return 'A path is required.';
      const parts = path.split('/');
      const name = parts.pop();
      const folder = parts.join('/');
      const existing = lib.data.scripts.find((s) => projectPath(s) === path || (!folder && s.name === name));
      if (existing) { existing.code = String(a.code ?? ''); existing.updated = Date.now(); }
      else createScript({ name, code: String(a.code ?? ''), folder, open: false });
      return `Wrote ${path} (${String(a.code ?? '').split('\n').length} lines).`;
    }
  }
  return 'Unknown tool: ' + name;
}
