// Builds Veil WaX's Luau analyser (scripts/wax/luau.cpp) to WebAssembly with Emscripten, and the Roblox type
// definitions and API docs it uses, into public/wax/. Needs emsdk (EMSDK, else ~/.emsdk). Run once; `--force`
// rebuilds. The compile is niced and runs on at most 4 cores.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync, copyFileSync } from 'node:fs';
import { cpus, homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const CACHE = join(ROOT, '.cache', 'wax');
const OUT = join(ROOT, 'public', 'wax');
const LUAU = 'https://github.com/luau-lang/luau.git';
const LUAU_COMMIT = '5d0e79e61d11ac01888802afabf2476d4e18a0f4';
const LSP = 'https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/';
const EMSDK = process.env.EMSDK || join(homedir(), '.emsdk');
const force = process.argv.includes('--force');

// Without Emscripten, keep what is already built; with nothing built, WaX still edits, just without checks.
if (!existsSync(join(EMSDK, 'upstream', 'emscripten', 'em++'))) {
  console.log(existsSync(join(OUT, 'luau.wasm')) ? 'wax: no emsdk, keeping the built analyser' : 'wax: no emsdk (set EMSDK); Veil WaX will run without Luau checks');
  process.exit(0);
}

// Without Emscripten, keep what is already built; with nothing built, WaX still edits, just without checks.
if (!existsSync(join(EMSDK, 'upstream', 'emscripten', 'em++'))) {
  console.log(existsSync(join(OUT, 'luau.wasm')) ? 'wax: no emsdk, keeping the built analyser' : 'wax: no emsdk (set EMSDK); Veil WaX will run without Luau checks');
  process.exit(0);
}
const jobs = String(Math.max(1, Math.min(4, cpus().length - 2)));

const run = (cmd, args, cwd = CACHE) => execFileSync('nice', ['-n', '15', cmd, ...args], { cwd, stdio: 'inherit', env: { ...process.env, EMSDK } });
mkdirSync(CACHE, { recursive: true });
mkdirSync(OUT, { recursive: true });

async function fetchTo(url, file) {
  if (existsSync(file) && !force) return;
  const r = await fetch(url);
  if (!r.ok) throw new Error(`${url}: ${r.status}`);
  writeFileSync(file, Buffer.from(await r.arrayBuffer()));
}

// Roblox's API: luau-lsp's definitions for ordinary scripts. Its first line carries the services and creatable
// classes, which the analyser uses to type game:GetService("Players") and Instance.new("Part").
await fetchTo(LSP + 'globalTypes.None.d.luau', join(CACHE, 'roblox.d.luau'));
await fetchTo(LSP + 'api-docs/en-us.json', join(CACHE, 'docs.json'));
await fetchTo(LSP + 'api-docs/luau-en-us.json', join(CACHE, 'luau-docs.json'));
// As JSON: StaticDelivr serves .json as text, and an unknown extension may come back as a binary 301.
writeFileSync(join(OUT, 'roblox.json'), JSON.stringify(readFileSync(join(CACHE, 'roblox.d.luau'), 'utf8')));

// Docs by symbol, trimmed to what the editor shows: the text, parameters' names and the link.
{
  const docs = { ...JSON.parse(readFileSync(join(CACHE, 'luau-docs.json'), 'utf8')), ...JSON.parse(readFileSync(join(CACHE, 'docs.json'), 'utf8')) };
  const keep = {};
  for (const [k, v] of Object.entries(docs)) {
    if (/\/(param|return)\/\d+$/.test(k) && !v.documentation) continue;
    const d = {};
    if (v.documentation) d.d = v.documentation;
    if (v.learn_more_link) d.l = v.learn_more_link;
    if (v.params?.length) d.p = v.params.filter((p) => p.name !== 'self').map((p) => [p.name, docs[p.documentation]?.documentation || '']);
    if (v.returns?.length) d.r = v.returns.map((r) => docs[r]?.documentation || '').filter(Boolean);
    if (Object.keys(d).length) keep[k] = d;
  }
  writeFileSync(join(OUT, 'docs.json'), JSON.stringify(keep));
}

// The analyser.
const wasm = join(OUT, 'luau.wasm');
if (!existsSync(wasm) || force) {
  const src = join(CACHE, 'luau');
  if (!existsSync(join(src, '.git'))) execFileSync('git', ['clone', '--quiet', '--filter=blob:none', LUAU, src], { stdio: 'inherit' });
  execFileSync('git', ['-C', src, 'checkout', '--quiet', LUAU_COMMIT], { stdio: 'inherit' });
  const emcmake = join(EMSDK, 'upstream', 'emscripten', 'emcmake');
  const emcc = join(EMSDK, 'upstream', 'emscripten', 'em++');
  const build = join(CACHE, 'build');
  run(emcmake, ['cmake', '-S', src, '-B', build, '-DCMAKE_BUILD_TYPE=Release', '-DLUAU_BUILD_CLI=OFF', '-DLUAU_BUILD_TESTS=OFF', '-DCMAKE_CXX_FLAGS=-fexceptions']);
  run('cmake', ['--build', build, '--target', 'Luau.Analysis', 'Luau.Compiler', 'Luau.VM', '-j', jobs]);
  const libs = ['Luau.Analysis', 'Luau.EqSat', 'Luau.Config', 'Luau.Compiler', 'Luau.Bytecode', 'Luau.VM', 'Luau.Ast', 'Luau.Common'].map((l) => join(build, `lib${l}.a`)).filter(existsSync);
  const inc = ['Analysis', 'Ast', 'Common', 'Config', 'EqSat', 'Compiler', 'VM'].flatMap((d) => ['-I', join(src, d, 'include')]);
  run(emcc, [
    '-O2', '-std=c++17', '-fexceptions', ...inc, join(ROOT, 'scripts', 'wax', 'luau.cpp'), ...libs,
    '-o', join(OUT, 'luau.js'),
    '-sMODULARIZE=1', '-sEXPORT_ES6=1', '-sENVIRONMENT=worker,web', '-sALLOW_MEMORY_GROWTH=1', '-sSTACK_SIZE=4MB', '-sINITIAL_MEMORY=64MB',
    '-sEXPORTED_FUNCTIONS=["_wax_init","_wax_check","_wax_complete","_wax_hover","_wax_mode","_wax_project","_wax_check_module","_wax_compile","_wax_compile_len","_wax_compile_err","_wax_compile_hex"]', '-sEXPORTED_RUNTIME_METHODS=["cwrap"]',
  ]);
}
console.log('wax: built ' + OUT);
