// Readability passes for decompiled Luau. The Rust lifter recovers control flow and semantics;
// bytecode carries no names, so this layer names functions from their assignment sites and
// formats the result with StyLua. Every rename is conservative: a candidate name is only used
// when it does not already occur as an identifier in the output.
import { readFileSync } from 'node:fs';

const ident = /^[A-Za-z_][A-Za-z0-9_]*$/;
const reserved = new Set(('and break do else elseif end false for function if in local nil not or repeat return then true until while continue type export typeof').split(' '));

function identifiers(source) {
  const out = new Set();
  for (const m of source.matchAll(/\b[A-Za-z_][A-Za-z0-9_]*\b/g)) out.add(m[0]);
  return out;
}

function safeName(name, used) {
  if (!ident.test(name) || reserved.has(name) || used.has(name)) return null;
  return name;
}

// Identifiers that appear in code, not inside string literals or comments (a service named in a
// string does not block using that name for a local).
function codeIdentifiers(source) {
  const code = source
    .replace(/--\[\[[\s\S]*?\]\]|--[^\n]*/g, ' ')
    .replace(/"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'/g, ' ');
  return identifiers(code);
}

// Names like fn12/tbl4/func7 carry no information; recover a useful name from the assignment.
export function renameHeuristics(source) {
  const used = identifiers(source);
  const renames = new Map();

  // table.key = fn12  /  table["key"] = fn12
  for (const m of source.matchAll(/\b[A-Za-z_][A-Za-z0-9_]*\.([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(fn\d+|func\d+)\b/g)) {
    const [, key, old] = m;
    if (renames.has(old)) continue;
    const name = safeName(key, used);
    if (name) { renames.set(old, name); used.add(name); }
  }
  for (const m of source.matchAll(/\b[A-Za-z_][A-Za-z0-9_]*\["([A-Za-z_][A-Za-z0-9_]*)"\]\s*=\s*(fn\d+|func\d+)\b/g)) {
    const [, key, old] = m;
    if (renames.has(old)) continue;
    const name = safeName(key, used);
    if (name) { renames.set(old, name); used.add(name); }
  }

  // A table that receives several WaX/executor API names is the API table; give it that name.
  const apiKeys = new Set(('getgenv getrenv getreg getgc getrawmetatable setrawmetatable setreadonly '
    + 'getnamecallmethod hookfunction hookmetamethod getscriptbytecode getscriptclosure getscripthash '
    + 'decompile diagnose typecheck remotespy getconnections firesignal getinstances getnilinstances '
    + 'gethui readfile writefile listfiles makefolder isfile isfolder setclipboard request identifyexecutor '
    + 'getfpscap setfpscap getthreadidentity setthreadidentity iscclosure islclosure newcclosure').split(' '));
  const apiCounts = new Map();
  for (const m of source.matchAll(/\b([A-Za-z_][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)\s*=/g)) {
    if (apiKeys.has(m[2])) apiCounts.set(m[1], (apiCounts.get(m[1]) || 0) + 1);
  }
  for (const [old, n] of apiCounts) {
    if (n < 3 || renames.has(old) || used.has('api')) continue;
    if (!new RegExp('\\blocal\\s+' + old + '\\b').test(source) && !new RegExp('\\bfunction\\s*[A-Za-z_][A-Za-z0-9_]*\\s*\\([^)]*\\b' + old + '\\b').test(source)) continue;
    renames.set(old, 'api'); used.add('api');
  }
  // The packed native bindings from loadstring(native envelope).
  for (const m of source.matchAll(/\blocal\s+(pack\d+)\s*=\s*table\.pack\(/g)) {
    const old = m[1];
    if (!renames.has(old) && !used.has('native')) { renames.set(old, 'native'); used.add('native'); }
  }
  // The executor environment.
  for (const m of source.matchAll(/\blocal\s+([A-Za-z_]\w*)\s*=\s*getfenv\(0\)/g)) {
    const old = m[1];
    if (!renames.has(old) && !used.has('env')) { renames.set(old, 'env'); used.add('env'); }
  }

  // Known shapes for tables.
  const tableHints = [
    [/\.(signal|list)\b/, 'records'],
    [/\.(Url|Method|Headers|Body)\b/, 'request'],
    [/\.(StatusCode|Body)\b/, 'response'],
    [/\.(Name|ClassName)\b/, 'props'],
    [/\.(ok|error)\b/, 'result'],
  ];
  for (const [old] of source.matchAll(/\b(tbl\d+)\b/g)) {
    if (renames.has(old)) continue;
    const body = source.slice(source.indexOf('local ' + old), source.indexOf('local ' + old) + 1200);
    for (const [re, name] of tableHints) {
      if (!re.test(body)) continue;
      const safe = safeName(name, used);
      if (safe) { renames.set(old, safe); used.add(safe); }
      break;
    }
  }

  if (!renames.size) return source;
  return source.replace(/\b(fn\d+|func\d+|tbl\d+)\b/g, (m) => renames.get(m) || m);
}

// Name generated locals (v1, local_2, …) from the value they are assigned: services, instances,
// children and required modules. Only a name that is a valid identifier and not already in use.
export function nameLocals(source) {
  const used = codeIdentifiers(source);
  const renames = new Map();
  const generated = /^(?:v|l|local|var|tmp|temp)_?\d+$/i;
  const assign = /\blocal\s+([A-Za-z_][A-Za-z0-9_]*)\s*=\s*([^\n;]+)/g;
  for (const m of source.matchAll(assign)) {
    const [, old, rhs] = m;
    if (!generated.test(old) || renames.has(old)) continue;
    let candidate = null;
    let mm;
    if ((mm = /\bgame\s*:\s*GetService\s*\(\s*["']([A-Za-z_][A-Za-z0-9_]*)["']\s*\)/.exec(rhs))) candidate = mm[1];
    else if ((mm = /\bInstance\.new\s*\(\s*["']([A-Za-z_][A-Za-z0-9_]*)["']\s*\)/.exec(rhs))) candidate = mm[1];
    else if ((mm = /:(?:FindFirstChild|WaitForChild)\s*\(\s*["']([A-Za-z_][A-Za-z0-9_]*)["']\s*\)/.exec(rhs))) candidate = mm[1];
    else if ((mm = /\brequire\s*\(\s*["']([A-Za-z_][A-Za-z0-9_]*)["']\s*\)/.exec(rhs))) candidate = mm[1].split(/[\\/.]/).pop();
    if (!candidate) continue;
    const name = safeName(candidate, used);
    if (name) { renames.set(old, name); used.add(name); }
  }
  if (!renames.size) return source;
  return source.replace(/\b([A-Za-z_][A-Za-z0-9_]*)\b/g, (all, word) => renames.get(word) || all);
}

// table["Key"] -> table.Key when the key is a plain identifier (Luau allows dot access).
export function dotKeys(source) {
  return source.replace(/\b([A-Za-z_][A-Za-z0-9_]*)\["([A-Za-z_][A-Za-z0-9_]*)"\]/g,
    (all, obj, key) => (reserved.has(key) ? all : `${obj}.${key}`));
}

// local f = function(...) ... end  ->  local function f(...) ... end  (safe, single-line header)
export function functionDeclarations(source) {
  return source.replace(/local ([A-Za-z_][A-Za-z0-9_]*) = function\s*\(([^)]*)\)\s*\n/g, 'local function $1($2)\n');
}

// StyLua on the server; uses the same WASM as the editor's formatter.
let stylua = null;
async function loadStylua() {
  if (!stylua) stylua = await import('@johnnymorganz/stylua');
  return stylua;
}

export async function formatSource(source, options = {}) {
  const m = await loadStylua();
  const c = m.Config.new();
  c.indent_type = options.IndentType === 'tabs' ? m.IndentType.Tabs : m.IndentType.Spaces;
  c.indent_width = Math.max(1, Math.min(8, Number(options.IndentWidth ?? 4) || 4));
  c.column_width = Math.max(40, Math.min(240, Number(options.ColumnLimit ?? 100) || 100));
  c.call_parentheses = m.CallParenType.Always;
  c.collapse_simple_statement = m.CollapseSimpleStatement.Never;
  try {
    return m.formatCode(source, c, null, m.OutputVerification.None);
  } catch {
    return source;
  }
}

export async function postprocess(source, options = {}) {
  let out = String(source ?? '');
  if (options.SmartVariableRenamer !== false) out = nameLocals(out);
  if (options.DotKeys !== false) out = dotKeys(out);
  if (options.SmartVariableRenamer !== false) out = renameHeuristics(out);
  if (options.FunctionDeclarations !== false) out = functionDeclarations(out);
  if (options.Formatter) out = await formatSource(out, options.Formatter);
  return out.endsWith('\n') ? out : out + '\n';
}
