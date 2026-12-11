// Veil WaX's analyser, off the page's thread: Luau's own type checker and linter, completions and hover types
// (public/wax/luau.wasm, scripts/wax/luau.cpp), Roblox's API docs, and StyLua for formatting.
// Messages: {id, op, ...} in, {id, result} or {id, error} out. Nothing here runs scripts.
import initStylua, { Config, formatCode, OutputVerification, IndentType, QuoteStyle, CallParenType, LuaVersion } from '@johnnymorganz/stylua/web';
import styluaWasm from '@johnnymorganz/stylua/stylua_lib_bg.wasm?url';
import { envelopeHex, fromHex } from './blob.js';

let api = null;
let docs = {};
let waxDocs = {};
let ready = null;
let formatter = null;
let module = null;

async function start(base) {
  const [{ default: Luau }, wasm, robloxDefs, docsJson, waxMd, executorDefs] = await Promise.all([
    import(/* @vite-ignore */ new URL('wax/luau.js', base).href),
    fetch(new URL('wax/luau.wasm', base)).then((r) => (r.ok ? r.arrayBuffer() : Promise.reject(new Error('luau.wasm ' + r.status)))),
    fetch(new URL('wax/roblox.json', base)).then((r) => (r.ok ? r.json() : Promise.reject(new Error('roblox.json ' + r.status)))),
    fetch(new URL('wax/docs.json', base)).then((r) => (r.ok ? r.json() : {})).catch(() => ({})),
    fetch(new URL('wax/wax-api.md', base)).then((r) => (r.ok ? r.text() : '')).catch(() => ''),
    // The executor API the game gives scripts (readfile, hookfunction, crypt…), so they aren't unknown globals.
    fetch(new URL('wax/executor.d.luau', base)).then((r) => (r.ok ? r.text() : '')).catch(() => ''),
  ]);
  const defs = robloxDefs + '\n' + executorDefs;
  const m = await Luau({ wasmBinary: wasm });
  module = m;
  const meta = JSON.parse(defs.slice(defs.indexOf('{'), defs.indexOf('\n')));
  const init = m.cwrap('wax_init', 'string', ['string', 'string', 'string']);
  const err = init(defs, meta.SERVICES.join('\n'), meta.CREATABLE_INSTANCES.join('\n'));
  if (err) throw new Error(err);
  docs = docsJson;
  waxDocs = parseWaxDocs(waxMd);
  api = {
    check: m.cwrap('wax_check', 'string', ['string']),
    complete: m.cwrap('wax_complete', 'string', ['string', 'number', 'number']),
    hover: m.cwrap('wax_hover', 'string', ['string', 'number', 'number']),
    mode: m.cwrap('wax_mode', null, ['number']),
    // Older builds of luau.wasm have no project support; checks then see requires as unknown.
    project: m._wax_project ? m.cwrap('wax_project', null, ['string']) : null,
    checkModule: m._wax_check_module ? m.cwrap('wax_check_module', 'string', ['string']) : null,
    compileHex: m.cwrap('wax_compile_hex', 'string', ['string', 'number']),
    compileErr: m.cwrap('wax_compile_err', 'string', []),
  };
}

// Roblox's docs use a little HTML; the editor shows plain text.
const plain = (s) => String(s || '').replace(/<code>(.*?)<\/code>/g, '`$1`').replace(/<[^>]+>/g, '').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&').trim();
function doc(symbol) {
  if (symbol && waxDocs[symbol]) return waxDocs[symbol];
  const d = symbol && docs[symbol];
  if (!d) return null;
  return { text: plain(d.d), link: d.l || null, params: (d.p || []).map(([n, t]) => [n, plain(t)]).filter(([, t]) => t), returns: (d.r || []).map(plain) };
}

// WaX's API docs (public/wax/wax-api.md): every backticked `name(args)` gets the line's description.
function parseWaxDocs(md) {
  const out = {};
  let section = '';
  for (const raw of String(md || '').split('\n')) {
    const line = raw.trim();
    if (line.startsWith('## ')) {
      section = line.slice(3).trim();
      continue;
    }
    if (!line.startsWith('- ')) continue;
    const found = [...line.matchAll(/`([A-Za-z_][\w.]*)(?:\(([^`]*)\))?`/g)].filter((m) => m[2] !== undefined || m[1].startsWith('wax.'));
    if (!found.length) continue;
    const calls = found.filter((m) => m[2] !== undefined);
    const plainText = line.slice(2).replace(/`([^`]*)`/g, '$1').replace(/\s+/g, ' ').trim();
    for (const m of found) {
      const name = m[1];
      if (!name || name.includes('/')) continue;
      const lead = new RegExp('^' + name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '(\\([^)]*\\))?\\s*[—:=-]?\\s*');
      const desc = calls.length > 1 ? section : plainText.replace(lead, '').replace(/^[\s,;]+/, '').trim() || section;
      const params = (m[2] || '').split(',').map((x) => x.trim()).filter(Boolean).map((x) => [x, '']);
      out[name] = { text: desc, params, returns: [], link: null, call: m[2] !== undefined };
    }
  }
  return out;
}

function wordAt(code, line, column) {
  const text = String(code || '').split('\n')[line] ?? '';
  let s = Math.max(0, Math.min(column, text.length));
  let e = s;
  while (s > 0 && /[\w.:]/.test(text[s - 1])) s--;
  while (e < text.length && /[\w.:]/.test(text[e])) e++;
  return { word: text.slice(s, e), from: s, to: e };
}

function waxDoc(word) {
  if (!word) return null;
  if (waxDocs[word]) return waxDocs[word];
  const tail = word.split('.').pop();
  if (waxDocs[tail]) return waxDocs[tail];
  const colon = word.split(':').pop();
  return waxDocs[colon] ?? null;
}

// Luau's AutocompleteEntryKind: Property, Binding, Keyword, String, Type, Module, GeneratedFunction, RequirePath.
const KINDS = ['property', 'variable', 'keyword', 'text', 'type', 'namespace', 'function', 'text'];

async function format(code, { indent = 'tabs', width = 4 } = {}) {
  formatter ??= initStylua({ module_or_path: styluaWasm });
  await formatter;
  const c = Config.new();
  c.syntax = LuaVersion.Luau;
  c.indent_type = indent === 'spaces' ? IndentType.Spaces : IndentType.Tabs;
  c.indent_width = width;
  c.column_width = 120;
  c.quote_style = QuoteStyle.AutoPreferDouble;
  c.call_parentheses = CallParenType.Always;
  return formatCode(code, c, undefined, OutputVerification.None);
}

const OPS = {
  async init({ base }) {
    ready ??= start(base);
    await ready;
    return true;
  },
  async ready() {
    await ready;
    return true;
  },
  async check({ code, strict, project }) {
    await ready;
    api.mode(strict ? 1 : 0);
    setProject(project);
    return JSON.parse(api.check(code));
  },
  // Every project file at once, each with the types of the files it requires: { [path]: problems }.
  async checkProject({ project, paths, strict }) {
    await ready;
    api.mode(strict ? 1 : 0);
    setProject(project);
    const out = {};
    for (const path of paths) out[path] = api.checkModule ? JSON.parse(api.checkModule(path)) : [];
    return out;
  },
  async complete({ code, line, column }) {
    await ready;
    const list = JSON.parse(api.complete(code, line, column));
    const w = wordAt(code, line, column);
    const prefix = (w.word.split('.').pop() || '').split(':').pop();
    if (prefix && !w.word.includes('.')) {
      const have = new Set(list.map((e) => e.label));
      for (const [name, d] of Object.entries(waxDocs)) {
        if (!name.includes('.') && name.startsWith(prefix) && !have.has(name)) {
          list.push({ label: name, kind: 6, type: 'function', doc: name, parens: 1, insert: name, deprecated: false, wrongIndex: false, match: false });
        }
      }
    }
    return list.map((e) => ({
      label: e.label,
      kind: KINDS[e.kind] || 'property',
      luauKind: e.kind,
      type: e.type || '',
      doc: doc(e.doc),
      parens: e.parens || 0,
      insert: e.insert,
      deprecated: !!e.deprecated,
      wrongIndex: !!e.wrongIndex,
      match: !!e.match,
    }));
  },
  async hover({ code, line, column }) {
    await ready;
    let h = null;
    try {
      const r = api.hover(code, line, column);
      if (r) h = JSON.parse(r);
    } catch {}
    if (h?.doc) {
      const d = doc(h.doc);
      if (d) return { ...h, doc: d };
    }
    const w = wordAt(code, line, column);
    const d = waxDoc(w.word);
    if (!d) return h ? { ...h, doc: null } : null;
    return {
      type: d.call === false ? 'property' : 'function',
      name: w.word,
      doc: d,
      from: h?.from ?? [line, w.from],
      to: h?.to ?? [line, w.to],
    };
  },
  format: ({ code, indent, width }) => format(code, { indent, width }),
  // Compiles one script to the loadstring envelope hex the client runs.
  async compile({ code }) {
    await ready;
    // The length is in bytes: code.length counts UTF-16 units, so any non-ASCII character cut the end off.
    const hex = api.compileHex(code, new TextEncoder().encode(code).length);
    if (!hex) throw new Error(api.compileErr() || 'compile failed');
    return envelopeHex(fromHex(hex));
  },
};

// The project the checker resolves requires against (lib/wax/bundle.js projectData): sent with each check, applied
// only when it changed (the analyser re-checks just the files that did).
let lastProject = null;
function setProject(project) {
  if (project == null || project === lastProject || !api.project) return;
  lastProject = project;
  api.project(project);
}

self.onmessage = async ({ data }) => {
  const { id, op, ...args } = data;
  try {
    self.postMessage({ id, result: await OPS[op](args) });
  } catch (e) {
    self.postMessage({ id, error: String(e?.message || e) });
  }
};
