// Packs Veil Menu (src/lib/wax/veilmenu/**/*.luau), the project every WaX library comes with, into
// public/wax/veilmenu.json. The page fetches it only once WaX's library is in use (lib/wax/veilmenu.js), so the
// menu's ~200 KB of Luau isn't part of Veil's single script.
import { readdirSync, readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SRC = join(ROOT, 'src', 'lib', 'wax', 'veilmenu');
const OUT = join(ROOT, 'public', 'wax', 'veilmenu.json');

const walk = (d) => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(join(d, e.name)) : [join(d, e.name)]));
const files = {};
for (const file of walk(SRC).filter((f) => f.endsWith('.luau')).sort()) {
  files[relative(SRC, file).replace(/\\/g, '/').replace(/\.luau$/, '')] = readFileSync(file, 'utf8');
}
mkdirSync(dirname(OUT), { recursive: true });
writeFileSync(OUT, JSON.stringify({ files }));
console.log(`wax: Veil Menu, ${Object.keys(files).length} files`);
