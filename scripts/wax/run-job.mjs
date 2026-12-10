// WaX fallback runner: combine a user script with the explorer bootstrap, compile it to a Roblox
// Source blob, and patch the served InExperience.rbxm (slot 674 = DevConsole.Signal).
//
// The engine loads this module on join; the user script runs first (inside pcall, so its return
// does not skip the bootstrap) and the explorer bootstrap then installs the DEX channel. The
// player is reloaded by the caller. This is the verified a18 execution path until the seamless
// native job loader is complete.
import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, copyFileSync, existsSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..', '..');
const WAX = process.env.WAX_ROOT || '/home/davidc/wax';
const LUAU = join(WAX, 'toolchain/luau-src/build/luau-compile');
const BCENCODE = join(WAX, 'tools/bcencode.py');
const RBXMPATCH = join(WAX, 'tools/rbxmpatch.py');
const EXPLORER = join(WAX, 'tools/explorer_bootstrap.lua');
const SLOT = 674;

const CACHE = process.env.WAX_CACHE || join(ROOT, '.cache', 'wax');
const TMP = join(CACHE, 'tmp');
const BASE = join(CACHE, 'InExperience.explorer.rbxm');

// The served overlay differs by environment: the dev tree keeps it under public/, a production
// build copies it into dist/games, and the relay host serves it from dist/engine/a18wax.
const SERVED = [
  join(ROOT, 'public/games/roblox/player/engine/a18wax'),
  join(ROOT, 'dist/games/roblox/player/engine/a18wax'),
  join(ROOT, 'dist/engine/a18wax'),
].filter((p) => existsSync(p));

function sh(cmd, args) {
  return execFileSync(cmd, args, { stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 8 << 20 });
}

function digest(file, algo) {
  return createHash(algo).update(readFileSync(file)).digest('hex');
}

// Readers may be streaming the engine while we patch; swap the file in with rename so they never
// see a half-written rbxm.
function replaceFile(path, data) {
  const tmp = `${path}.tmp-${process.pid}`;
  writeFileSync(tmp, data);
  renameSync(tmp, path);
}

function ensureBase() {
  mkdirSync(TMP, { recursive: true });
  if (existsSync(BASE)) return;
  // The overlay currently holds the pristine explorer build; take a copy as the patch base.
  for (const dir of SERVED) {
    const p = join(dir, 'ExtraContent/models/InExperience/InExperience.rbxm');
    if (existsSync(p)) { copyFileSync(p, BASE); return; }
  }
  throw new Error('no InExperience.rbxm to use as the patch base');
}

export function runJob(source) {
  if (typeof source !== 'string' || !source.length) throw new Error('empty source');
  if (source.length > 2_000_000) throw new Error('source is too large');
  ensureBase();
  mkdirSync(TMP, { recursive: true });

  const explorer = readFileSync(EXPLORER, 'utf8');
  const combined = `pcall(function()\n${source}\nend)\n${explorer}\n`;
  const luaPath = join(TMP, 'job.lua');
  const luac = join(TMP, 'job.luac');
  const enc = join(TMP, 'job.enc');
  writeFileSync(luaPath, combined);
  const luacData = sh(LUAU, ['--binary', '-O2', '-g0', luaPath]);
  writeFileSync(luac, luacData);
  sh('python3', [BCENCODE, luac, enc]);

  const out = join(TMP, 'InExperience.rbxm');
  sh('python3', [RBXMPATCH, 'replace', BASE, String(SLOT), enc, out]);

  const patchedData = readFileSync(out);
  let patched = 0;
  for (const dir of SERVED) {
    const target = join(dir, 'ExtraContent/models/InExperience/InExperience.rbxm');
    if (!existsSync(target)) continue;
    // Swap the rbxm, then keep the three integrity/metadata files consistent with it: the
    // fsindex length, the blake2b-512 checksum, and the OTA patch config's md5.
    replaceFile(target, patchedData);
    chmodSync(target, 0o644);
    const idx = join(dir, 'WebClient.fsindex.txt');
    if (existsSync(idx)) {
      const text = readFileSync(idx, 'latin1').replace(/(InExperience\/InExperience\.rbxm\t)\d+/, `$1${patchedData.length}`);
      replaceFile(idx, Buffer.from(text, 'latin1'));
      chmodSync(idx, 0o644);
    }
    const checksum = join(dir, 'ExtraContent/models/InExperience/InExperience_checksum');
    if (existsSync(checksum)) { writeFileSync(checksum, digest(target, 'blake2b512')); chmodSync(checksum, 0o644); }
    const config = join(dir, 'content/configs/InExperiencePatchConfig/InExperiencePatchConfig.json');
    if (existsSync(config)) {
      const json = JSON.parse(readFileSync(config, 'utf8'));
      json.LocalAssetHash = digest(target, 'md5');
      writeFileSync(config, JSON.stringify(json));
      chmodSync(config, 0o644);
    }
    patched++;
  }
  if (!patched) throw new Error('no served a18wax overlay found');
  return { ok: true, size: patchedData.length, targets: patched, bytes: readFileSync(enc).length };
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const source = process.argv.slice(2).join(' ') || "warn('FALLBACKOK', tostring(game))";
  try {
    console.log(JSON.stringify(runJob(source)));
  } catch (e) {
    console.error(String(e && e.message || e));
    process.exit(1);
  }
}
