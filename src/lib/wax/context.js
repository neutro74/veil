// Context the WaX assistant gets: Roblox's Luau/Roblox API, WaX's own API (public/wax/wax-api.md), and the
// running game's layout. Roblox's full API is looked up on demand (tools.js) from the same docs the editor
// uses; this keeps the always-on prompt small.
import { asset } from '../engines.js';
import { waxRequest, executorReady } from './exec.js';
import { lib } from './store.svelte.js';

const url = (p) => new URL(p, asset(''));
const fetchText = (p) => fetch(url(p)).then((r) => (r.ok ? r.text() : '')).catch(() => '');
const fetchJson = (p) => fetch(url(p)).then((r) => (r.ok ? r.json() : null)).catch(() => null);

const PRIMER = `Luau (Roblox's Lua): use task.wait / task.spawn / task.defer (not wait/spawn/delay); compound
assignment (+=, -=), \`continue\`, string interpolation \`hello {name}\`, and type annotations (--!strict) are
supported. Common: game:GetService("Players"), Instance.new("Part"), :FindFirstChild, :WaitForChild,
:GetDescendants, :Connect, :Destroy, Vector3/CFrame/Color3/UDim2/TweenInfo/Enum.

Luau standard library (also searchable with roblox_api_search / @luau/global/...): string.* (byte, char,
find, format, gmatch, gsub, len, lower, match, rep, reverse, split, sub, upper, pack, unpack), table.*
(clear, clone, concat, create, find, freeze, insert, isfrozen, move, pack, remove, sort, unpack), math.*,
bit32.*, utf8.*, buffer.*, vector.*, coroutine.*, os.*, debug.*, task.* (spawn, defer, delay, wait, cancel,
synchronize, desynchronize), and the globals print, warn, error, assert, pcall, xpcall, type, typeof,
tostring, tonumber, pairs, ipairs, next, select, rawget, rawset, rawequal, getmetatable, setmetatable,
getfenv, setfenv, unpack, require, tick, time, os.clock, os.date, os.time.`;

let roblox = '';
let wax = '';
let docs = null;
let loading = null;

function metadata(defs) {
  const i = defs.indexOf('{');
  const j = defs.indexOf('\n', i);
  try {
    return JSON.parse(defs.slice(i, j));
  } catch {
    return {};
  }
}

// Loads the docs once (about 2 s). Safe to call repeatedly.
export function preload() {
  loading ??= (async () => {
    // roblox.json is the definitions file as a JSON string; parse it to get the text.
    const [defs, md, d] = await Promise.all([fetchJson('wax/roblox.json'), fetchText('wax/wax-api.md'), fetchJson('wax/docs.json')]);
    const meta = metadata(String(defs || ''));
    roblox = `Services (game:GetService):\n${(meta.SERVICES || []).join(', ')}\n\nInstance.new classes:\n${(meta.CREATABLE_INSTANCES || []).join(', ')}`;
    wax = md;
    docs = d || {};
  })().catch(() => {});
  return loading;
}

const plain = (s) => String(s || '').replace(/<[^>]+>/g, '').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();

export function docLookup(symbol) {
  if (!docs || !symbol) return null;
  const d = docs[symbol] ?? docs['@luau/global/' + symbol] ?? docs['@roblox/global/' + symbol];
  if (!d) return null;
  return { text: plain(d.d), link: d.l || '', params: (d.p || []).map(([n, t]) => [n, plain(t)]), returns: (d.r || []).map(plain) };
}

export function docSearch(query, limit = 12) {
  if (!docs || !query) return [];
  const q = query.toLowerCase();
  const out = [];
  for (const k of Object.keys(docs)) {
    if (k.includes('/param/') || k.includes('/return/')) continue;
    if (k.toLowerCase().includes(q)) out.push(k);
    if (out.length >= limit) break;
  }
  return out;
}

// The running game, filled by the executor (exec.js). tree is a compact summary; files are paths read so far.
// A compact live DataModel summary for the assistant: place, players, services and two levels.
// The game's layout for the assistant's system prompt. Read at most every 30 s, and given 3 s: a question must not
// wait on a game that is busy or gone (the assistant can still read the tree itself with its tools).
let lastRefresh = 0;
export async function refreshGameContext({ force = false } = {}) {
  if (!executorReady()) return false;
  if (!force && Date.now() - lastRefresh < 30000) return game.connected;
  lastRefresh = Date.now();
  const lua = `local out = {}
local p = game:GetService("Players")
out[#out + 1] = "PlaceId " .. tostring(game.PlaceId) .. " | GameId " .. tostring(game.GameId) .. " | players " .. tostring(#p:GetPlayers())
local function walk(i, d)
  if #out > 700 then return end
  out[#out + 1] = string.rep("  ", d) .. i.Name .. " [" .. i.ClassName .. "]"
  if d < 2 then for _, c in ipairs(i:GetChildren()) do walk(c, d + 1) end end
end
for _, s in ipairs(game:GetChildren()) do walk(s, 0) end
return table.concat(out, "\\n")`;
  try {
    const s = await waxRequest(lua, 3000);
    if (typeof s === 'string' && !s.startsWith('Failed:') && s !== 'nil') {
      setGameTree(s);
      return true;
    }
  } catch {}
  return false;
}

export const waxDocs = () => wax;

export const game = { connected: false, tree: '', files: new Set() };
export const setGameTree = (s) => ((game.tree = s || ''), (game.connected = !!s));

// The user's multi-file project: folders, open tabs, a script index and simple require() dependencies.
// This is what makes the assistant aware of the project, not just the one script it is editing.
export function projectSummary() {
  const d = lib?.data;
  if (!d) return '';
  const scripts = d.scripts ?? [];
  if (!scripts.length) return '\n\n[User project]\n(empty)';
  const folders = d.folders ?? [];
  const open = (d.tabs ?? []).map((id) => scripts.find((s) => s.id === id)).filter(Boolean);
  const label = (s) => `${s.folder ? s.folder + '/' : ''}${s.name}`;
  const deps = new Map();
  for (const s of scripts) {
    const found = [];
    for (const m of String(s.code || '').matchAll(/require\s*\(\s*(['"])([^'"]+)\1\s*\)/g)) found.push(m[2]);
    if (found.length) deps.set(label(s), [...new Set(found)]);
  }
  let out = `\n\n[User project — ${scripts.length} script(s), ${folders.length} folder(s)]`;
  out += `\nOpen tabs: ${open.map(label).join(', ') || '(none)'}`;
  if (folders.length) out += `\nFolders: ${folders.join(', ')}`;
  out += '\nScripts:';
  for (const s of scripts.slice(0, 120)) out += `\n- ${label(s)} (${String(s.code || '').split('\n').length} lines)`;
  if (scripts.length > 120) out += `\n- … ${scripts.length - 120} more`;
  if (deps.size) {
    out += '\nrequire() dependencies:';
    for (const [name, list] of [...deps].slice(0, 120)) out += `\n- ${name} → ${list.join(', ')}`;
  }
  return out;
}

export function contextText() {
  let s = '';
  s += `\n\n[Luau and the standard library]\n${PRIMER}`;
  if (roblox) s += `\n\n[Roblox API]\n${roblox}`;
  if (wax) s += `\n\n[WaX API — functions the executor exposes to scripts]\n${wax}`;
  if (game.tree) s += `\n\n[Game layout — live DataModel summary]\n${game.tree}`;
  if (game.files.size) s += `\n\n[Game files read this session]\n${[...game.files].slice(0, 200).join('\n')}`;
  s += projectSummary();
  return s;
}
