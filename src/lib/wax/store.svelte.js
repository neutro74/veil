// Veil WaX's state. The library (scripts, folders, open tabs) is synced with your Veil account like Notes and
// Code; the panel's preferences (where it sits, editor options, the shortcut) stay on this device.
import { untrack } from 'svelte';
import { syncedDoc } from '../account.svelte.js';
import { load as loadMenu, seed } from './veilmenu.js';

const uid = () => crypto.randomUUID().slice(0, 8);
const WELCOME = '--!strict\n-- Veil WaX\nlocal Players = game:GetService("Players")\n\nfor _, player in Players:GetPlayers() do\n\tprint(player.Name, player.UserId)\nend\n';

export const lib = syncedDoc('wax', { v: 2, scripts: [{ id: 'welcome', name: 'Welcome', folder: '', code: WELCOME, updated: Date.now(), starred: false }], folders: [], tabs: ['welcome'], current: 'welcome' });

// The first version kept only scripts and the current one: every script was a tab.
$effect.root(() => {
  $effect(() => {
    const d = lib.data;
    if (d.v === 2) return;
    d.scripts = (d.scripts || []).map((s) => ({ folder: '', updated: Date.now(), starred: false, ...s }));
    d.folders ??= [];
    d.tabs = d.scripts.map((s) => s.id);
    d.current ??= d.tabs[0] ?? null;
    d.v = 2;
  });
});

// Veil Menu, the project every library comes with (lib/wax/veilmenu.js): added once the account's copy has
// loaded (so it lands in the synced library, not a local one about to be replaced), updated with new versions.
// Its ~200 KB of Luau is a separate file (public/wax/veilmenu.json), fetched once WaX's library is in use.
$effect.root(() => {
  $effect(() => {
    if (!lib.ready || lib.data.v !== 2) return;
    const data = lib.data;
    const version = data.veilMenu?.version;
    untrack(() => {
      loadMenu()
        .then((menu) => {
          if (version !== menu.version && lib.data === data) seed(data, menu);
        })
        .catch(() => {});
    });
  });
});

// Tabs can also hold things that aren't library scripts (a script in the sample place, a sample file); their
// ids have a prefix ("inst:", "file:") and lib/wax/panes.svelte.js resolves them.
let resolve = () => undefined;
export const setResolver = (fn) => (resolve = fn);
export const byId = (id) => lib.data.scripts.find((s) => s.id === id) ?? (typeof id === 'string' && id.includes(':') ? resolve(id) : undefined);
export const current = () => byId(lib.data.current);

function uniqueName(base, folder = '') {
  const names = new Set(lib.data.scripts.filter((s) => s.folder === folder).map((s) => s.name));
  if (!names.has(base)) return base;
  for (let n = 2; ; n++) if (!names.has(`${base} ${n}`)) return `${base} ${n}`;
}

export function create({ name = 'Script', code = '', folder = '', open = true } = {}) {
  const s = { id: uid(), name: uniqueName(name, folder), folder, code, updated: Date.now(), starred: false };
  lib.data.scripts.push(s);
  if (open) openTab(s.id);
  return lib.data.scripts.at(-1);
}

export function openTab(id) {
  if (!lib.data.tabs.includes(id)) {
    const at = lib.data.tabs.indexOf(lib.data.current);
    lib.data.tabs.splice(at < 0 ? lib.data.tabs.length : at + 1, 0, id);
  }
  lib.data.current = id;
}

export function closeTab(id) {
  const i = lib.data.tabs.indexOf(id);
  if (i < 0) return;
  lib.data.tabs.splice(i, 1);
  if (lib.data.current === id) lib.data.current = lib.data.tabs[Math.min(i, lib.data.tabs.length - 1)] ?? null;
}

export function moveTab(id, to) {
  const from = lib.data.tabs.indexOf(id);
  if (from < 0 || from === to) return;
  lib.data.tabs.splice(from, 1);
  lib.data.tabs.splice(to > from ? to - 1 : to, 0, id);
}

export function remove(id) {
  closeTab(id);
  const i = lib.data.scripts.findIndex((s) => s.id === id);
  if (i >= 0) return lib.data.scripts.splice(i, 1)[0];
}

export function duplicate(id) {
  const s = byId(id);
  if (s) return create({ name: s.name + ' copy', code: s.code, folder: s.folder });
}

export function rename(id, name) {
  const s = byId(id);
  name = name.trim().slice(0, 80);
  if (s && name && name !== s.name) s.name = uniqueName(name, s.folder);
}

export function addFolder(name) {
  name = name.trim().slice(0, 120);
  if (name && !lib.data.folders.includes(name)) lib.data.folders.push(name);
  return name;
}

// Folders are paths ("Veil Menu/modules"): renaming one renames everything under it too.
const under = (path, folder) => path === folder || path.startsWith(folder + '/');
export function renameFolder(from, to) {
  to = to.trim().slice(0, 120);
  if (!to || to === from || lib.data.folders.includes(to)) return;
  lib.data.folders = lib.data.folders.map((f) => (under(f, from) ? to + f.slice(from.length) : f));
  for (const s of lib.data.scripts) if (under(s.folder, from)) s.folder = to + s.folder.slice(from.length);
}

// The folder and its subfolders go; their scripts move to the folder's parent (none are deleted).
export function removeFolder(name) {
  const parent = name.includes('/') ? name.slice(0, name.lastIndexOf('/')) : '';
  lib.data.folders = lib.data.folders.filter((f) => !under(f, name));
  for (const s of lib.data.scripts) if (under(s.folder, name)) s.folder = parent;
}

export function touch(s) {
  s.updated = Date.now();
}

// The assistant's conversations, per script, while Veil is open.
export const chats = $state({});

const PREFS_KEY = 'shroud:wax';
const DEFAULT_PREFS = {
  dock: 'right', // 'right' | 'left' | 'float'
  width: 760,
  float: { x: 80, y: 72, w: 820, h: 560 },
  opacity: 1,
  library: true,
  fontSize: 13,
  wrap: false,
  minimap: false, // a 60 px smear beside short scripts; on in Settings for long ones
  strict: true,
  checkBeforeRun: false, // type-check on Run; errors stop the script
  indent: 'tabs',
  suggestions: false,
  formatOnSave: false,
  output: false, // the Console is open
  outputHeight: 200,
  consoleTab: 'wax', // 'wax' | 'roblox'
  tools: null, // the inspector pane shown, or null
  lastTool: 'workspace',
  key: { ctrl: true, shift: true, alt: false, code: 'KeyX' },
  v: 2,
};

function loadPrefs() {
  try {
    const p = JSON.parse(localStorage.getItem(PREFS_KEY) || '{}');
    if (!['workspace', 'files', 'decompiler', 'hooks', 'fonts', 'actors', null].includes(p.tools ?? null)) delete p.tools;
    // v2: the minimap starts off (it was on by default and read as a glitch).
    if ((p.v ?? 1) < 2) delete p.minimap;
    if (!['wax', 'roblox', 'spy'].includes(p.consoleTab)) delete p.consoleTab;
    return { ...DEFAULT_PREFS, ...p, float: { ...DEFAULT_PREFS.float, ...p.float }, key: { ...DEFAULT_PREFS.key, ...p.key } };
  } catch {
    return structuredClone(DEFAULT_PREFS);
  }
}

export const prefs = $state(loadPrefs());
$effect.root(() => {
  $effect(() => {
    const json = JSON.stringify(prefs);
    try {
      localStorage.setItem(PREFS_KEY, json);
    } catch {}
  });
});
export const resetPrefs = () => Object.assign(prefs, structuredClone(DEFAULT_PREFS));

export const matchesKey = (e, k = prefs.key) => e.code === k.code && e.ctrlKey === !!k.ctrl && e.shiftKey === !!k.shift && e.altKey === !!k.alt && !e.metaKey;
export function keyLabel(k = prefs.key) {
  const key = k.code.replace(/^Key|^Digit/, '').replace(/^Arrow/, '');
  return [k.ctrl && 'Ctrl', k.alt && 'Alt', k.shift && 'Shift', key].filter(Boolean).join('+');
}
