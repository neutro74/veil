// Reading a script's client bytecode from the running game. pk[8] of the native pack is the
// engine's raw script-byte reader (the Z4 client calls it `__Z4_RAW_SCRIPTBYTES`); it returns
// the Roblox Source blob (8-byte magic, op*227 encoded code, 24-byte trailer) or nil.
import { waxRequest, executorReady } from './exec.js';

const luaStr = (s) => '"' + String(s ?? '').replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';

const RESOLVE = `
local root = game
for seg in tostring(PATH):gmatch("[^.]+") do
  if not (root == game and (seg == "game" or seg == "Game")) then root = root:FindFirstChild(seg) end
  if not root then return nil, "not found: " .. PATH end
end`;

function resolvePath(path) {
  return `${RESOLVE.replace('PATH', luaStr(path))}
if not root:IsA("LuaSourceContainer") then return nil, "not a script: " .. PATH end`;
}

async function run(lua, timeout = 15000) {
  if (!executorReady()) throw new Error('No game is running. Start one in Veilblox first.');
  const text = await waxRequest(lua, timeout);
  if (typeof text === 'string' && text.startsWith('Failed:')) throw new Error(text.slice(8).trim() || text);
  return text;
}

export async function readScriptHex(path) {
  // The native pk[8] reader targets the older 1ef Instance layout and traps on a18.
  // Use the bootstrap API (fail-closed) instead of calling pk[8] directly.
  const lua = `${resolvePath(path)}
local ok, b = pcall(getscriptbytecode, root)
if not ok then return "__ERR__ " .. tostring(b) end
if type(b) ~= "string" or #b == 0 then return "__ERR__ this script has no client bytecode" end
local hex = b:gsub(".", function(c) return string.format("%02x", string.byte(c)) end)
return hex`;
  const out = await run(lua);
  if (typeof out !== 'string' || out.startsWith('__ERR__')) throw new Error(String(out).replace(/^__ERR__\s*/, '') || 'no bytecode');
  return out;
}

export async function readScriptSource(path) {
  const lua = `${resolvePath(path)}
local ok, src = pcall(function() return root.Source end)
if ok and type(src) == "string" and #src > 0 then return src end
return "__EMPTY__"`;
  const out = await run(lua);
  return out === '__EMPTY__' ? null : out;
}

export async function listScripts(filter = '') {
  const lua = `local q = string.lower(${luaStr(filter)})
local out, seen = {}, {}
local function add(s)
  if type(s) ~= "userdata" or not s:IsA("LuaSourceContainer") then return end
  local p = s:GetFullName()
  if seen[p] then return end
  seen[p] = true
  if q ~= "" and not string.find(string.lower(p), q, 1, true) then return end
  out[#out + 1] = p .. " [" .. s.ClassName .. "]"
end
for _, s in ipairs(getscripts and getscripts() or {}) do add(s) end
for _, s in ipairs(game:GetDescendants()) do add(s) end
table.sort(out)
return table.concat(out, "\\n")`;
  return run(lua, 20000);
}
