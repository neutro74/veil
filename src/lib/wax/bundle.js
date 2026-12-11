// Multi-file projects: a script that requires other project files by path (require("lib/util"),
// require("./util"), require "../shared/net") runs as a bundle. Every file it reaches is compiled on its own and
// loaded in the game with its own require(), so errors keep the file's name and line ("lib/util:12: ...").
// Requires of Instances still go to Roblox's require. Paths are relative to the requiring file's folder first,
// then to the project root; ".lua"/".luau" may be left off, and a folder resolves to its "init" file.
import { lib } from './store.svelte.js';
import * as analyzer from './analyzer.js';

const strip = (p) => p.replace(/\.(luau|lua)$/i, '');
export const pathOf = (s) => (s.folder ? s.folder + '/' : '') + s.name;

// require("x"), require('x'), require "x", require [[x]] — string literals only.
const REQUIRE = /\brequire\s*(?:\(\s*)?(?:(["'])([^"'\n]+)\1|\[\[([^\]\n]+)\]\])/g;
export function requiresOf(code) {
  const out = new Set();
  for (const m of String(code).matchAll(REQUIRE)) out.add(m[2] ?? m[3]);
  return [...out];
}

function normalize(parts) {
  const out = [];
  for (const p of parts) {
    if (!p || p === '.') continue;
    if (p === '..') out.pop();
    else out.push(p);
  }
  return out.join('/');
}

// The project file a require spec names from `from` (a file path), or null.
export function resolve(spec, from, files = lib.data.scripts) {
  const index = new Map(files.map((f) => [strip(pathOf(f)).toLowerCase(), f]));
  const dir = from.includes('/') ? from.slice(0, from.lastIndexOf('/')) : '';
  const s = strip(spec.trim().replace(/\\/g, '/'));
  const tries = s.startsWith('./') || s.startsWith('../') ? [normalize([...dir.split('/'), ...s.split('/')])] : [normalize([...dir.split('/'), ...s.split('/')]), normalize(s.replace(/^\/+/, '').split('/'))];
  for (const t of tries) {
    const hit = index.get(t.toLowerCase()) ?? index.get((t + '/init').toLowerCase());
    if (hit) return hit;
  }
  return null;
}

// Every project file the entry reaches, with each one's resolved requires. Unresolvable specs are left to
// Roblox's require at run time only if they can't be project paths; otherwise they are reported.
export function graph(entry, files = lib.data.scripts) {
  const mods = new Map();
  const missing = [];
  const visit = (f) => {
    const path = pathOf(f);
    if (mods.has(path)) return;
    const deps = {};
    mods.set(path, { file: f, deps });
    for (const spec of requiresOf(f.code)) {
      const hit = resolve(spec, path, files);
      if (hit) {
        deps[spec] = pathOf(hit);
        visit(hit);
      } else missing.push({ from: path, spec });
    }
  };
  visit(entry);
  return { mods, missing };
}

// The project as the analyser takes it (scripts/wax/luau.cpp wax_project): every file, and what each require
// resolves to. `mainPath` is the file open in the editor, `mainCode` its live text: the checker checks that as
// "main", so its requires are linked from "main".
export function projectData(mainPath = '', mainCode = null, files = lib.data.scripts) {
  const records = [];
  const link = (from, path, code) => {
    for (const spec of requiresOf(code)) {
      const hit = resolve(spec, path, files);
      if (hit) records.push(['L', from, spec, pathOf(hit)].join('\x1f'));
    }
  };
  for (const f of files) {
    const path = pathOf(f);
    records.push(['F', path, f.code].join('\x1f'));
    link(path, path, f.code);
  }
  if (mainPath) link('main', mainPath, mainCode ?? files.find((f) => pathOf(f) === mainPath)?.code ?? '');
  return records.join('\x1e');
}

const luaStr = (s) => '"' + String(s).replace(/\\/g, '\\\\').replace(/"/g, '\\"').replace(/\n/g, '\\n') + '"';

// Lua that loads the bundle and returns the entry's results. With `capture`, print/warn go into a list that is
// returned as text (for the assistant) instead of the game's console.
export async function bundleSource(entry, { capture = false, files = lib.data.scripts } = {}) {
  const { mods, missing } = graph(entry, files);
  if (missing.length) {
    const m = missing[0];
    throw new Error(`${m.from}: require("${m.spec}") doesn't match a project file${missing.length > 1 ? ` (and ${missing.length - 1} more)` : ''}`);
  }
  const rows = [];
  for (const [path, { file, deps }] of mods) {
    let hex;
    try {
      hex = await analyzer.compile(file.code);
    } catch (e) {
      throw new Error(`${path}: ${e?.message || e}`);
    }
    const d = Object.entries(deps).map(([k, v]) => `[${luaStr(k)}] = ${luaStr(v)}`).join(', ');
    rows.push(`  [${luaStr(path)}] = { hex = ${luaStr(hex)}, deps = { ${d} } },`);
  }
  return `local MODS = {
${rows.join('\n')}
}
local ENTRY = ${luaStr(pathOf(entry))}
local out = {}
-- The chunk's own environment: a Run's (whose print and warn also reach the WaX console), not the thread's.
local base = getfenv(1)
${capture ? `local function fmt(...)
  local t = {}
  for i = 1, select("#", ...) do t[i] = tostring(select(i, ...)) end
  return table.concat(t, " ")
end
base = setmetatable({
  print = function(...) out[#out + 1] = fmt(...) end,
  warn = function(...) out[#out + 1] = "warn: " .. fmt(...) end,
}, { __index = base })` : ''}
local realRequire = require
local cache = {}
local function unhex(h) return (h:gsub("%x%x", function(c) return string.char(tonumber(c, 16)) end)) end
local load
local function requireFor(path)
  local deps = MODS[path].deps
  return function(x)
    if type(x) == "string" then
      local target = deps[x]
      if not target then error("require: \\"" .. x .. "\\" is not a project file", 2) end
      return load(target)
    end
    return realRequire(x)
  end
end
load = function(path)
  local c = cache[path]
  if c then
    if c.loading then error("require: " .. path .. " requires itself (through a cycle)", 0) end
    return c.value
  end
  c = { loading = true }
  cache[path] = c
  local f, err = loadstring(unhex(MODS[path].hex), "=" .. path)
  if type(f) ~= "function" then error(path .. ": " .. tostring(err), 0) end
  -- Globals a file sets go to the shared environment, as they would without the bundle.
  setfenv(f, setmetatable({ require = requireFor(path) }, { __index = base, __newindex = base }))
  c.value = f()
  c.loading = false
  return c.value
end
${capture
    ? `local ok, a, b = pcall(load, ENTRY)
if not ok then out[#out + 1] = "error: " .. tostring(a)
elseif a ~= nil then out[#out + 1] = "return: " .. tostring(a) .. (b ~= nil and (", " .. tostring(b)) or "") end
return table.concat(out, "\\n")`
    : 'return load(ENTRY)'}`;
}

// True when running this script needs the bundle (it requires another project file).
export const needsBundle = (s) => requiresOf(s?.code ?? '').some((spec) => resolve(spec, pathOf(s)));
