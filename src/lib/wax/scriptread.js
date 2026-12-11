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

// The a18 client's native reader walks the object graph and returns the first script body it
// finds. That body is often another script's (a shared bytecode/cache entry), so a live read is
// only trusted when it does not collide with a different live script. We keep a per-session
// fingerprint map and refuse collisions instead of showing code that belongs to another script.
const ownersByHash = new Map(); // hash -> Set(path)
const badHashes = new Map(); // hash -> Set(path)
const hashByPath = new Map(); // path -> hash
let sentinelReady = null;
let sessionKey = null;
const SENTINELS = 8;

export class ScriptReadAmbiguousError extends Error {
  constructor(hash, paths) {
    const list = paths.slice(0, 4).join(', ');
    super(`The client returned the same bytecode for more than one script (${list}). Refusing to show code that may belong to another script.`);
    this.name = 'ScriptReadAmbiguousError';
    this.code = 'SCRIPT_READ_AMBIGUOUS';
    this.hash = hash;
    this.paths = paths;
  }
}

export function resetScriptReadCache() {
  ownersByHash.clear();
  badHashes.clear();
  hashByPath.clear();
  sentinelReady = null;
  sessionKey = null;
}

async function gameSessionKey() {
  try {
    const key = await run('return tostring(game.GameId) .. ":" .. tostring(game.PlaceId)', 5000);
    return typeof key === 'string' ? key : null;
  } catch {
    return null;
  }
}

async function digestHex(hex) {
  try {
    if (globalThis.crypto?.subtle) {
      const bytes = new Uint8Array(hex.length / 2);
      for (let i = 0; i < bytes.length; i++) bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
      const d = new Uint8Array(await crypto.subtle.digest('SHA-256', bytes));
      return Array.from(d, (x) => x.toString(16).padStart(2, '0')).join('');
    }
  } catch {}
  // FNV-1a fallback (FNV-1a 32 x2); only used when Web Crypto is unavailable.
  let a = 2166136261 >>> 0, b = 2166136261 >>> 0;
  for (let i = 0; i < hex.length; i++) {
    const c = hex.charCodeAt(i);
    a = Math.imul(a ^ c, 16777619) >>> 0;
    b = Math.imul(b ^ (c + i), 16777619) >>> 0;
  }
  return a.toString(16).padStart(8, '0') + b.toString(16).padStart(8, '0');
}

function noteRead(path, hash) {
  const owners = ownersByHash.get(hash) || new Set();
  owners.add(path);
  ownersByHash.set(hash, owners);
  if (owners.size > 1) badHashes.set(hash, new Set(owners));
  return owners;
}

function checkRead(path, hash) {
  const bad = badHashes.get(hash);
  if (bad) throw new ScriptReadAmbiguousError(hash, [...bad].sort());
  const owners = ownersByHash.get(hash);
  if (owners) {
    for (const p of owners) {
      if (p === path) continue;
      const all = new Set([...owners, path]);
      badHashes.set(hash, all);
      throw new ScriptReadAmbiguousError(hash, [...all].sort());
    }
  }
}

// A small, stable sample of other live scripts, read once per session. If the target's body is
// actually one of these (the usual "asked for X, got a CoreGui/React module" failure), the
// fingerprint check above catches it on the very first read.
const SENTINEL_LUA = `
local out, seen, n = {}, {}, 0
local function add(p)
  if n >= ${SENTINELS} or seen[p] then return end
  seen[p] = true; n = n + 1; out[#out + 1] = p
end
for _, s in ipairs(getscripts()) do
  if typeof(s) == 'Instance' and s:IsA('LuaSourceContainer') then
    local p = s:GetFullName()
    local lo = string.lower(p)
    if string.find(lo, 'react', 1, true) or string.find(lo, 'coregui.robloxgui.modules', 1, true) or string.find(lo, 'corepackages', 1, true) then add(p) end
  end
  if n >= ${SENTINELS} then break end
end
return table.concat(out, '\\n')`;

async function ensureSentinels(path) {
  if (!sentinelReady) {
    sentinelReady = (async () => {
      let text = '';
      try { text = await run(SENTINEL_LUA, 30000); } catch { return; }
      const paths = String(text || '').split('\n').filter(Boolean);
      for (const p of paths) {
        if (p === path) continue;
        try { await readScriptHex(p, { verify: false }); } catch {}
      }
    })();
  }
  await sentinelReady;
}

export async function readScriptHex(path, { verify = true } = {}) {
  // The native pk[8] reader targets the older 1ef Instance layout and traps on a18.
  // Use the bootstrap API (fail-closed) instead of calling pk[8] directly.
  const lua = `${resolvePath(path)}
local ok, b = pcall(getscriptbytecode, root)
if not ok then return "__ERR__ " .. tostring(b) end
if type(b) ~= "string" or #b == 0 then return "__ERR__ this script has no client bytecode" end
local hex = b:gsub(".", function(c) return string.format("%02x", string.byte(c)) end)
return hex`;
  if (verify) {
    const key = await gameSessionKey();
    if (key && key !== sessionKey) {
      resetScriptReadCache();
      sessionKey = key;
    }
    await ensureSentinels(path);
  }
  const out = await run(lua);
  if (typeof out !== 'string' || out.startsWith('__ERR__')) throw new Error(String(out).replace(/^__ERR__\s*/, '') || 'no bytecode');
  const hash = await digestHex(out);
  const previous = hashByPath.get(path);
  if (previous && previous !== hash) {
    throw new Error(`The client returned different bytecode for ${path} on two reads; refusing the unstable result.`);
  }
  hashByPath.set(path, hash);
  checkRead(path, hash);
  noteRead(path, hash);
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

// Kept for callers that still import the old name. Live reads are now checked, not merely
// caveated: a body shared by another live script is rejected by readScriptHex.
export const READ_CAVEAT = '';
