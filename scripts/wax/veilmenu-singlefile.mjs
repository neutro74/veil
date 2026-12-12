// Bundles src/lib/wax/veilmenu/**/*.luau into one Luau script. The menu's real project is split into files
// and gets type-checked; this single-file copy trades that for being pastable anywhere (WaX's Run, an executor).
//
// Usage: node scripts/wax/veilmenu-singlefile.mjs [out.luau]
// Default output: dist/VeilMenu.luau
import fs from 'node:fs';
import path from 'node:path';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = join(ROOT, 'src', 'lib', 'wax', 'veilmenu');
const OUT = process.argv[2] || join(ROOT, 'dist', 'VeilMenu.luau');

const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((x) => (x.isDirectory() ? walk(path.join(d, x.name)) : [path.join(d, x.name)]));
const files = walk(SRC)
  .filter((f) => f.endsWith('.luau'))
  .map((f) => ({ rel: path.relative(SRC, f).replace(/\.luau$/, ''), code: fs.readFileSync(f, 'utf8') }))
  .sort((a, b) => a.rel.localeCompare(b.rel));

let out = `--!nocheck
-- Veil Menu (single-file build). Run it in WaX; RightShift opens and closes the menu.
-- (The real project in your WaX library is split into files and fully type-checked; this copy is one file,
-- so the checker is off for it.)
local MODULES = {}
local CACHE = {}
local function resolve(from, spec)
	local parts = {}
	for seg in from:gmatch("[^/]+") do parts[#parts + 1] = seg end
	parts[#parts] = nil
	for seg in spec:gmatch("[^/]+") do
		if seg == ".." then parts[#parts] = nil elseif seg ~= "." then parts[#parts + 1] = seg end
	end
	return table.concat(parts, "/")
end
local function load(name)
	local cached = CACHE[name]
	if cached ~= nil then return cached end
	local fn = MODULES[name]
	if not fn then error("Veil Menu: no module " .. name, 2) end
	local value = fn(function(spec) return load(resolve(name, spec)) end)
	CACHE[name] = value
	return value
end
`;

for (const f of files) {
  // WaX's Run reads require("...") strings as project files; inside this one file they're modules, so use
  // another name.
  const body = f.code.replace(/^--!(strict|nonstrict|nocheck)\s*$/m, '').replace(/^export type /gm, 'type ').replace(/\brequire\(/g, 'import_(');
  out += `\nMODULES[${JSON.stringify(f.rel)}] = function(import_)\n${body}\nend\n`;
}
out += `\nreturn load("main")\n`;

// ASCII only: older WaX builds measured source in characters, not bytes, and cut multi-byte text short.
out = out.replace(/[^\x00-\x7f]/gu, (ch) => `\\u{${ch.codePointAt(0).toString(16)}}`);

fs.mkdirSync(path.dirname(OUT), { recursive: true });
fs.writeFileSync(OUT, out);
console.log(`wax: Veil Menu single file, ${files.length} modules, ${out.length} bytes -> ${OUT}`);
