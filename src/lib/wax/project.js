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

// The read tool numbers lines ("12| code"); models often paste that prefix into find/replace. Strip it when every
// non-empty line carries it.
const NUMBERED = /^\s*\d+\| ?/;
function unnumber(text) {
  const lines = text.split('\n');
  const body = lines.filter((l) => l.trim());
  return body.length && body.every((l) => NUMBERED.test(l)) ? lines.map((l) => l.replace(NUMBERED, '')).join('\n') : text;
}
const indentOf = (l) => /^[\t ]*/.exec(l)[0];

// When `find` matches only with different indentation (spaces for tabs, one level off), find the one block of lines
// whose trimmed text matches and re-indent `replace` to the file's indentation. Returns null unless exactly one.
function looseReplace(code, needle, replacement) {
  const want = needle.replace(/\n+$/, '').split('\n');
  while (want.length && !want[0].trim()) want.shift();
  if (!want.length) return null;
  const lines = code.split('\n');
  const hits = [];
  for (let i = 0; i + want.length <= lines.length && hits.length < 2; i++) {
    let ok = true;
    for (let j = 0; j < want.length && ok; j++) ok = lines[i + j].trim() === want[j].trim();
    if (ok) hits.push(i);
  }
  if (hits.length !== 1) return null;
  const at = hits[0];
  const fileBase = indentOf(lines[at]);
  const modelBase = indentOf(want[0]);
  // Indentation units: a tab, or the smallest step of spaces used.
  const unitOf = (ls, base) => {
    if (ls.some((l) => l.trim() && indentOf(l).slice(base.length).includes('\t'))) return '\t';
    const steps = ls.filter((l) => l.trim()).map((l) => indentOf(l).length - base.length).filter((n) => n > 0);
    return steps.length ? ' '.repeat(Math.min(...steps)) : '\t';
  };
  const modelUnit = unitOf([...want, ...replacement.split('\n')], modelBase);
  const fileUnit = lines.some((l) => /^\t/.test(l)) ? '\t' : unitOf(lines, '');
  const reindent = (l) => {
    if (!l.trim()) return '';
    const ind = indentOf(l);
    const rest = ind.startsWith(modelBase) ? ind.slice(modelBase.length) : ind.replace(/^[\t ]*/, '');
    const tabs = (rest.match(/\t/g) || []).length;
    const spaces = (rest.match(/ /g) || []).length;
    const levels = tabs + (modelUnit === '\t' ? Math.round(spaces / 4) : Math.round(spaces / modelUnit.length));
    return fileBase + fileUnit.repeat(levels) + l.slice(ind.length);
  };
  const out = replacement.replace(/\n+$/, '').split('\n').map(reindent);
  return { code: [...lines.slice(0, at), ...out, ...lines.slice(at + want.length)].join('\n'), line: at + 1, size: out.length };
}

// The edited region with line numbers, so the agent sees the file as it now is without reading it again.
function around(code, first, count) {
  const lines = code.split('\n');
  const from = Math.max(0, first - 4);
  const to = Math.min(lines.length, first - 1 + count + 3);
  const w = String(to).length;
  return lines.slice(from, to).map((l, i) => `${String(from + i + 1).padStart(w)}| ${l}`).join('\n');
}

// Find/replace edits, applied in order. Each `find` must occur once (or set all: true). Exact text first; then the
// same text without pasted line numbers; then the one block that matches ignoring indentation.
export function edit(path, edits = []) {
  const f = find(path);
  if (!f) throw new Error(`no project file ${clean(path)}; use list_project_files`);
  let code = f.code;
  const shown = [];
  const notes = [];
  edits.forEach((e, i) => {
    let needle = String(e.find ?? '');
    let replacement = String(e.replace ?? '');
    if (!needle) throw new Error(`edit ${i + 1}: "find" is empty`);
    let count = code.split(needle).length - 1;
    if (!count) {
      const n2 = unnumber(needle);
      if (n2 !== needle && code.includes(n2)) {
        needle = n2;
        replacement = unnumber(replacement);
        count = code.split(needle).length - 1;
        notes.push(`edit ${i + 1}: ignored the pasted line numbers`);
      }
    }
    if (!count) {
      const loose = looseReplace(code, unnumber(needle), unnumber(replacement));
      if (!loose) throw new Error(`edit ${i + 1}: the text to find isn't in ${pathOf(f)}, not even ignoring indentation (read the file again and copy the lines exactly, without the line numbers)`);
      code = loose.code;
      shown.push([loose.line, loose.size]);
      notes.push(`edit ${i + 1}: matched ignoring indentation; the replacement was re-indented to the file's`);
      return;
    }
    if (count > 1 && !e.all) throw new Error(`edit ${i + 1}: the text occurs ${count} times in ${pathOf(f)}; include more surrounding lines or set all: true`);
    const at = code.indexOf(needle);
    code = e.all ? code.split(needle).join(replacement) : code.slice(0, at) + replacement + code.slice(at + needle.length);
    if (!e.all) shown.push([code.slice(0, at).split('\n').length, replacement.split('\n').length]);
  });
  if (code === f.code) return `${pathOf(f)} is unchanged.`;
  const before = f.code;
  f.code = code;
  f.updated = Date.now();
  record({ kind: 'edit', path: pathOf(f), before, after: code });
  const views = shown.slice(0, 4).map(([line, size]) => around(code, line, size)).join('\n…\n');
  return `Edited ${pathOf(f)} (${edits.length} change${edits.length === 1 ? '' : 's'}; now ${code.split('\n').length} lines).${notes.length ? '\n' + notes.join('\n') : ''}${views ? `\nThe changed lines as they are now:\n${views}` : ''}`;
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
