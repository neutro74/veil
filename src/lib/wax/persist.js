// Keeps the executor's files between sessions. WaX's writefile/readfile live in the client's memory, so a
// script's saved settings (Veil Menu's config, keybinds, favourites and profiles) were gone on the next join.
// When a game's executor boots, this restores every saved file into it and wraps writefile, appendfile,
// delfile and delfolder so each change is reported on the log ring (WAXFSW / WAXFSD) and stored here, in
// IndexedDB. Files are shared by every game, as on a desktop executor's workspace folder.
import { waxRequest } from './exec.js';
import { putFile, getFile, deleteFile, listKeys } from '../db.js';

const PREFIX = 'waxfs:';
const MAX_FILE = 1024 * 1024;
const BATCH = 160 * 1024; // hex characters of file data per restore request

const toHex = (bytes) => Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
function fromHex(hex) {
  const out = new Uint8Array(hex.length >> 1);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
  return out;
}
const textOf = (hex) => new TextDecoder().decode(fromHex(hex));
// The executor normalises paths the same way (forward slashes, no "." segments).
const norm = (p) => String(p).replace(/\\/g, '/').split('/').filter((s) => s && s !== '.').join('/');

// Installed once per session, before anything is restored: keeps the real functions and wraps the globals.
// Writes are debounced per path (a burst of saves is one report) and read back whole, so appendfile works too.
const HOOK = `
local E = getgenv()
if rawget(E, '__WAXFS_RAW') then return 'hooked' end
local raw = { writefile = writefile, appendfile = appendfile, delfile = delfile, delfolder = delfolder, readfile = readfile }
rawset(E, '__WAXFS_RAW', raw)
local serial, pending = 0, {}
-- A lookup table, not a function per byte: a big config saved in one go used to stall the game for a moment.
local HEX = {}
for i = 0, 255 do HEX[string.char(i)] = string.format('%02x', i) end
local function hex(s) return (s:gsub('.', HEX)) end
local last = {}
local function report(path)
  pending[path] = nil
  local ok, data = pcall(raw.readfile, path)
  if not ok or type(data) ~= 'string' then return end
  -- Saved again with nothing changed: nothing to send.
  if last[path] == data then return end
  last[path] = data
  serial = serial + 1
  local h = hex(data)
  local n = math.max(1, math.ceil(#h / 1600))
  warn('WAXFSW', serial, n, hex(path))
  for i = 1, n do warn('WAXFSW', serial, i, '.' .. h:sub((i - 1) * 1600 + 1, i * 1600)) end
end
local function queue(path)
  path = tostring(path)
  if pending[path] then return end
  pending[path] = true
  task.delay(0.4, report, path)
end
rawset(E, 'writefile', function(p, d) raw.writefile(p, d); queue(p) end)
if type(raw.appendfile) == 'function' then rawset(E, 'appendfile', function(p, d) raw.appendfile(p, d); queue(p) end) end
if type(raw.delfile) == 'function' then rawset(E, 'delfile', function(p) raw.delfile(p); last[tostring(p)] = nil; warn('WAXFSD', hex(tostring(p))) end) end
if type(raw.delfolder) == 'function' then rawset(E, 'delfolder', function(p) raw.delfolder(p); warn('WAXFSD', hex(tostring(p) .. '/')) end) end
return 'hooked'
`;

function restoreLua(files) {
  const rows = files.map(([path, hex]) => `{${JSON.stringify(path)},'${hex}'}`).join(',\n');
  return `
local raw = rawget(getgenv(), '__WAXFS_RAW') or { writefile = writefile }
local function unhex(h) return (h:gsub('%x%x', function(c) return string.char(tonumber(c, 16)) end)) end
local n = 0
for _, f in ipairs({${rows}}) do if pcall(raw.writefile, f[1], unhex(f[2])) then n = n + 1 end end
return tostring(n)
`;
}

let session = 0;
async function install(mine) {
  await waxRequest(HOOK, 8000);
  const keys = await listKeys(PREFIX);
  let batch = [];
  let size = 0;
  const send = async () => {
    if (batch.length && mine === session) await waxRequest(restoreLua(batch), 15000);
    batch = [];
    size = 0;
  };
  for (const key of keys) {
    const bytes = await getFile(key);
    if (!(bytes instanceof Uint8Array) || bytes.length > MAX_FILE) continue;
    const hex = toHex(bytes);
    if (size + hex.length > BATCH) await send();
    batch.push([key.slice(PREFIX.length), hex]);
    size += hex.length;
  }
  await send();
}

// Call when a game's executor has booted (its WAXBOOT line). Retries while the executor is still coming up.
export function onBoot() {
  const mine = ++session;
  let tries = 0;
  const attempt = () => {
    if (mine !== session) return;
    install(mine).catch(() => {
      if (++tries < 8) setTimeout(attempt, 2000);
    });
  };
  setTimeout(attempt, 1200);
}

// WAXFSW <serial> <count> <path hex> opens a file; WAXFSW <serial> <i> .<hex> carries a piece.
// WAXFSD <path hex> deletes (a trailing "/" deletes a folder). Returns whether the line was one of these.
const incoming = new Map();
export function onLine(line) {
  const w = line.indexOf('WAXFSW ');
  if (w >= 0) {
    const parts = line.slice(w + 7).trim().split(/\s+/);
    const [id, a, b = ''] = parts;
    let entry = incoming.get(id);
    if (!entry || !b.startsWith('.')) {
      incoming.set(id, { n: Number(a) || 1, path: norm(textOf(b)), parts: {}, got: 0 });
      return true;
    }
    entry.parts[Number(a)] = b.slice(1);
    entry.got++;
    if (entry.got >= entry.n) {
      incoming.delete(id);
      const hex = Array.from({ length: entry.n }, (_, i) => entry.parts[i + 1] ?? '').join('');
      if (entry.path) putFile(PREFIX + entry.path, fromHex(hex)).catch(() => {});
    }
    return true;
  }
  const d = line.indexOf('WAXFSD ');
  if (d >= 0) {
    const raw = textOf(line.slice(d + 7).trim());
    const path = norm(raw);
    if (raw.endsWith('/')) {
      listKeys(PREFIX + path + '/').then((keys) => keys.forEach((k) => deleteFile(k).catch(() => {}))).catch(() => {});
    } else if (path) deleteFile(PREFIX + path).catch(() => {});
    return true;
  }
  return false;
}
