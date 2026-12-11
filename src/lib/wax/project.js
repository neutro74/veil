// File operations on the user's WaX project for the agent, each recorded so a turn's changes can be reviewed and
// undone: { id, kind: 'create'|'edit'|'delete'|'move', path, from?, before, after }.
import { lib, create as createScript, remove as removeScript, openTab, addFolder } from './store.svelte.js';
import { pathOf, resolve } from './bundle.js';

let changes = null;
let seq = 0;
// The agent starts a list per turn; every change made through this module lands in it.
export const collect = (list) => (changes = list);

const clean = (p) => String(p ?? '').trim().replace(/\\/g, '/').replace(/^\/+|\/+$/g, '').replace(/\/{2,}/g, '/');
const split = (p) => {
  const i = p.lastIndexOf('/');
  return i < 0 ? { folder: '', name: p } : { folder: p.slice(0, i), name: p.slice(i + 1) };
};
export const find = (path) => {
  const p = clean(path);
  return lib.data.scripts.find((s) => pathOf(s) === p) ?? lib.data.scripts.find((s) => pathOf(s).toLowerCase() === p.toLowerCase()) ?? lib.data.scripts.find((s) => s.name === p);
};
function ensureFolder(folder) {
  if (folder && !lib.data.folders.includes(folder)) addFolder(folder);
}
function record(c) {
  const entry = { id: ++seq, ...c };
  if (!changes) return entry;
  // Several edits to one file in a turn read as one change, from the first "before" to the last "after".
  const prev = changes.find((x) => x.path === entry.path && (x.kind === 'edit' || x.kind === 'create') && entry.kind === 'edit');
  if (prev) prev.after = entry.after;
  else changes.push(entry);
  return entry;
}

export function write(path, code) {
  const p = clean(path);
  if (!p) throw new Error('a path is required');
  code = String(code ?? '');
  const f = find(p);
  if (f) {
    const before = f.code;
    if (before === code) return `${p} is unchanged.`;
    f.code = code;
    f.updated = Date.now();
    record({ kind: 'edit', path: pathOf(f), before, after: code });
    return `Wrote ${pathOf(f)} (${code.split('\n').length} lines).`;
  }
  const { folder, name } = split(p);
  ensureFolder(folder);
  const s = createScript({ name, code, folder, open: false });
  record({ kind: 'create', path: pathOf(s), before: null, after: code });
  return `Created ${pathOf(s)} (${code.split('\n').length} lines).`;
}

// Exact find/replace edits, applied in order. Each `find` must occur once (or set all: true).
export function edit(path, edits = []) {
  const f = find(path);
  if (!f) throw new Error(`no project file ${clean(path)}; use list_project_files`);
  let code = f.code;
  edits.forEach((e, i) => {
    const needle = String(e.find ?? '');
    if (!needle) throw new Error(`edit ${i + 1}: "find" is empty`);
    const count = code.split(needle).length - 1;
    if (!count) throw new Error(`edit ${i + 1}: the text to find isn't in ${pathOf(f)} (read the file again; whitespace must match)`);
    if (count > 1 && !e.all) throw new Error(`edit ${i + 1}: the text occurs ${count} times in ${pathOf(f)}; include more surrounding lines or set all: true`);
    code = e.all ? code.split(needle).join(String(e.replace ?? '')) : code.replace(needle, () => String(e.replace ?? ''));
  });
  if (code === f.code) return `${pathOf(f)} is unchanged.`;
  const before = f.code;
  f.code = code;
  f.updated = Date.now();
  record({ kind: 'edit', path: pathOf(f), before, after: code });
  return `Edited ${pathOf(f)} (${edits.length} change${edits.length === 1 ? '' : 's'}).`;
}

export function del(path) {
  const f = find(path);
  if (!f) throw new Error(`no project file ${clean(path)}`);
  const p = pathOf(f);
  removeScript(f.id);
  record({ kind: 'delete', path: p, before: f.code, after: null });
  return `Deleted ${p}.`;
}

export function move(path, to) {
  const f = find(path);
  if (!f) throw new Error(`no project file ${clean(path)}`);
  const dest = clean(to);
  if (!dest) throw new Error('a destination path is required');
  if (find(dest) && find(dest) !== f) throw new Error(`${dest} already exists`);
  const from = pathOf(f);
  const { folder, name } = split(dest);
  ensureFolder(folder);
  f.folder = folder;
  f.name = name;
  f.updated = Date.now();
  record({ kind: 'move', path: dest, from, before: f.code, after: f.code });
  return `Moved ${from} to ${dest}.`;
}

export function open(path) {
  const f = find(path);
  if (!f) throw new Error(`no project file ${clean(path)}`);
  openTab(f.id);
  return `Opened ${pathOf(f)} in the editor.`;
}

// Puts one recorded change back.
export function undo(c) {
  if (c.kind === 'create') {
    const f = find(c.path);
    if (f) removeScript(f.id);
  } else if (c.kind === 'delete') {
    const { folder, name } = split(c.path);
    ensureFolder(folder);
    createScript({ name, code: c.before, folder, open: false });
  } else if (c.kind === 'move') {
    const f = find(c.path);
    if (f) Object.assign(f, split(c.from));
  } else {
    const f = find(c.path);
    if (f) (f.code = c.before), (f.updated = Date.now());
  }
}

// A checker problem's 1-based line: editor problems carry `line`, the checker's own `from: [line, column]` (0-based).
export const lineOf = (p) => p.line ?? (Array.isArray(p.from) ? p.from[0] + 1 : 1);

// Type-checker problems minus "unknown require" on lines whose require names a project file: those resolve at
// run time through the bundle (lib/wax/bundle.js), which the checker can't see.
export function projectAware(problems, code, path) {
  const lines = String(code ?? '').split('\n');
  return problems.filter((p) => {
    if (!/require/i.test(p.message)) return true;
    const text = lines[lineOf(p) - 1] ?? '';
    const m = /\brequire\s*(?:\(\s*)?(["'])([^"'\n]+)\1/.exec(text);
    return !(m && resolve(m[2], path ?? ''));
  });
}
