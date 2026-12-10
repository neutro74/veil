// Downloads the self-hosted games into public/games/ (and EmulatorJS into public/emulatorjs/).
//
// Everything large lives outside git: this script fetches the official Eaglercraft offline zips, the
// Eaglercraft 1.6.4 modpack archives (extracting only the one self-contained offline HTML we ship),
// EmulatorJS and its cores, and the ROMs for the emulated classics. Large HTML games
// are split into 8 MiB parts with a small loader, so the CDN never has to serve one giant file and the
// player can show real download progress.
//
// Re-running is cheap: a finished game with a matching meta.json is skipped unless GAMES_FORCE=1.
// Usage: node scripts/vendor-games.mjs [--only=<id>] [--no-modpacks] [--force]
import { existsSync, mkdirSync, readFileSync, writeFileSync, rmSync, renameSync, createReadStream, createWriteStream, readdirSync, openSync, readSync, closeSync, statSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { deflateRawSync } from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Readable } from 'node:stream';
import { pipeline } from 'node:stream/promises';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const OUT = join(root, 'public', 'games');
const EJS = join(root, 'public', 'emulatorjs');
const CACHE = join(root, '.cache', 'games');
const PART = 8 * 1024 * 1024;

const argv = new Set(process.argv.slice(2));
const only = [...argv].find((a) => a.startsWith('--only='))?.slice(7);
const force = argv.has('--force');
const noModpacks = argv.has('--no-modpacks');

const EJS_BASE = 'https://cdn.emulatorjs.org/stable/data/';
const ROM_BASE = 'https://raw.githubusercontent.com/AlexBlackmore/ROMs/master/';

// ---------------------------------------------------------------------------------------------------------
// Manifest

const EAGLER = [
  {
    id: 'mc-263',
    name: 'Minecraft 26.3',
    url: 'https://cdn.eaglercraft.net/objects/dl/26.3/eaglercraft26-3-6eda6918.zip',
    sha256: 'a7eae2ee828c31a99dba3b498a5652874faaf5c5a2cae7b9a29ca6992ab3f27d',
    entry: 'eaglercraft26-3.html',
  },
  {
    id: 'mc-188',
    name: 'Minecraft 1.8.8',
    url: 'https://cdn.eaglercraft.net/objects/dl/1.8.8/eaglercraft1-8-wasm-62da5f39.zip',
    sha256: 'fe49c8ab0855aad1538f887f0e9bd3318cbf114ac7678f2cb58698605e0b84ba',
    entry: 'eaglercraft1-8-wasm.html',
  },
  {
    id: 'mc-1122',
    name: 'Minecraft 1.12.2',
    url: 'https://cdn.eaglercraft.net/objects/dl/1.12.2/eaglercraft1-12-wasm-62da5f39.zip',
    sha256: '5cc262c397de8cd8b3b13ecdda663c3282452efa7259596210ba3acbca1685e4',
    entry: 'eaglercraft1-12-wasm.html',
  },
  {
    id: 'mc-152',
    name: 'Minecraft 1.5.2',
    url: 'https://cdn.eaglercraft.net/objects/dl/1.5.2/Eaglercraft_1.5.2-sp2.01_Offline.zip',
    sha256: '85d77967522db1a6cb9a23911ce0d90c9674f4c7ee539e88ba06cc6fd1ed30bd',
    entry: 'Offline_Download_Version.html',
  },
];

// Each archive carries several builds. The single-file WASM-GC legacy build is the best balance of speed
// and browser support; only that one file is extracted.
const MODPACKS = [
  { id: 'mc-mod-ultimate', name: 'Minecraft 1.6.4 Ultimate', file: 'ultimate.zip', sha1: '89f0256be4803bb0f930a46fadb03971da22973a' },
  { id: 'mc-mod-magic', name: 'Minecraft 1.6.4 Magic', file: 'magic.zip', sha1: '8b4709f1831cd189b47f74e5a514eb777470a43a' },
  { id: 'mc-mod-tech', name: 'Minecraft 1.6.4 Tech', file: 'tech.zip', sha1: '28cfb388781c67fff3a182f6d87d116d970750c7' },
  { id: 'mc-mod-skyfactory', name: 'Minecraft 1.6.4 SkyFactory', file: 'skyfactory.zip', sha1: '10de263eab3c711b0bb03711a3718cfb46e65958' },
  { id: 'mc-mod-explore', name: 'Minecraft 1.6.4 Explore', file: 'explore.zip', sha1: 'c8c7146b4056c588613b40d998e4e18f6ead969b' },
  { id: 'mc-mod-lite', name: 'Minecraft 1.6.4 Lite', file: 'lite.zip', sha1: '48ebd7f997d8ace4ebcf547933b11dec1f43e198' },
  { id: 'mc-mod-vanilla', name: 'Minecraft 1.6.4 Vanilla', file: 'vanilla.zip', sha1: '6785d4d6326d76133fe8754360f21c5bc52d1f2c' },
];

const EJS_FILES = [
  'loader.js',
  'emulator.min.js',
  'emulator.min.css',
  'version.json',
  'localization/en-US.json',
  'cores/cores.json',
  'compression/extract7z.js',
  'compression/extractzip.js',
  'compression/libunrar.js',
  'compression/libunrar.wasm',
];

const CORES = ['fceumm', 'snes9x', 'mupen64plus_next', 'gambatte', 'mgba'];

// The first emulation batch: nine games that matter, across five systems. The ROMs are raw files, not
// archives, so EmulatorJS never needs the compression workers for them.
const EMU = [
  { id: 'emu-nes-smb3', name: 'Super Mario Bros. 3', system: 'nes', ext: 'nes', rom: 'nes/Super%20Mario%20Bros.%203%20(USA).nes' },
  { id: 'emu-nes-zelda', name: 'The Legend of Zelda', system: 'nes', ext: 'nes', rom: 'nes/Legend%20of%20Zelda,%20The%20(USA).nes' },
  { id: 'emu-snes-smw', name: 'Super Mario World', system: 'snes', ext: 'sfc', rom: 'snes/Super%20Mario%20World%20(USA).sfc' },
  { id: 'emu-snes-alttp', name: 'A Link to the Past', system: 'snes', ext: 'sfc', rom: 'snes/Legend%20of%20Zelda,%20The%20-%20A%20Link%20to%20the%20Past%20(USA).sfc' },
  { id: 'emu-snes-metroid', name: 'Super Metroid', system: 'snes', ext: 'sfc', rom: 'snes/Super%20Metroid%20(Japan,%20USA)%20(En,Ja).sfc' },
  { id: 'emu-n64-sm64', name: 'Super Mario 64', system: 'n64', ext: 'n64', rom: 'n64/Super%20Mario%2064%20(USA).n64' },
  { id: 'emu-n64-oot', name: 'Ocarina of Time', system: 'n64', ext: 'n64', rom: 'n64/Legend%20of%20Zelda,%20The%20-%20Ocarina%20of%20Time%20(USA)%20(Rev%20B).n64' },
  { id: 'emu-gb-tetris', name: 'Tetris', system: 'gb', ext: 'gb', rom: 'gb/Tetris%20(World)%20(Rev%20A).gb' },
  { id: 'emu-gba-emerald', name: 'Pokémon Emerald', system: 'gba', ext: 'gba', rom: 'gba/Pokemon%20-%20Emerald%20Version%20(USA,%20Europe).gba' },
];

// ---------------------------------------------------------------------------------------------------------
// Helpers

const hashFile = (path, alg) =>
  new Promise((resolve, reject) => {
    const h = createHash(alg);
    createReadStream(path)
      .on('data', (d) => h.update(d))
      .on('end', () => resolve(h.digest('hex')))
      .on('error', reject);
  });

async function matches(path, { sha256, sha1 }) {
  if (!existsSync(path)) return false;
  if (sha256) return (await hashFile(path, 'sha256')) === sha256;
  if (sha1) return (await hashFile(path, 'sha1')) === sha1;
  return true;
}

async function download(url, dest, { sha256, sha1, optional = false, label = url, force = false } = {}) {
  mkdirSync(dirname(dest), { recursive: true });
  if (!force && (await matches(dest, { sha256, sha1 }))) return dest;
  if (existsSync(dest)) rmSync(dest, { force: true });
  console.log(`  get ${label}`);
  try {
    const r = await fetch(url, {
      redirect: 'follow',
      headers: { 'user-agent': 'veil-vendor/1.0' },
      signal: AbortSignal.timeout(30 * 60 * 1000),
    });
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const tmp = `${dest}.part`;
    await pipeline(Readable.fromWeb(r.body), createWriteStream(tmp));
    if (sha256 || sha1) {
      if (!(await matches(tmp, { sha256, sha1 }))) {
        rmSync(tmp, { force: true });
        throw new Error('checksum mismatch');
      }
    }
    renameSync(tmp, dest);
    return dest;
  } catch (e) {
    if (optional) {
      console.warn(`  skip ${label}: ${e.message}`);
      return null;
    }
    throw new Error(`${label}: ${e.message}`);
  }
}

function unzipEntry(zip, entry) {
  try {
    return execFileSync('unzip', ['-p', zip, entry], { maxBuffer: 512 * 1024 * 1024 });
  } catch (e) {
    throw new Error(`unzip ${entry}: ${e.message}`);
  }
}

const escHtml = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);

// The game HTML is stored raw-deflated and split into parts (z-000, z-001, ...). School filters read downloads:
// a part that was plain Eaglercraft HTML (served by GitHub as text/plain) was recognised and blocked. Deflated,
// a part has no header and no readable text, and the download is 25-60% smaller. The loader names no game
// either; Veil's player shows the name. Each part's size is checked, so a filter's block page in its place is
// reported as such instead of breaking the game.
const FORMAT = 'z1';
const partName = (i) => `z-${String(i).padStart(3, '0')}`;

function loaderHtml(total, sizes) {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Loading</title>
<style>
  :root { color-scheme: dark; }
  html, body { margin: 0; height: 100%; background: #0b0c10; color: #e9e9f1; font: 14px/1.4 ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif; }
  #w { height: 100%; display: grid; place-content: center; justify-items: center; gap: 14px; padding: 24px; text-align: center; }
  #t { width: min(320px, 70vw); height: 4px; border-radius: 99px; background: rgba(255,255,255,.12); overflow: hidden; }
  #b { display: block; width: 0; height: 100%; border-radius: inherit; background: #e9e9f1; transition: width .2s ease; }
  #p { color: #9c9eb0; font-variant-numeric: tabular-nums; }
  #e { display: none; max-width: 520px; color: #ffb4a8; line-height: 1.5; }
  .failed #t, .failed #p { display: none; }
  .failed #e { display: block; }
</style>
</head>
<body>
<div id="w">
  <div id="t"><i id="b"></i></div>
  <div id="p">0%</div>
  <div id="e"></div>
</div>
<script>
(() => {
  const SIZES = ${JSON.stringify(sizes)};
  const PACKED = SIZES.reduce((a, b) => a + b, 0);
  const TOTAL = ${total};
  const $ = (id) => document.getElementById(id);
  const post = (m) => { try { if (parent !== window) parent.postMessage(m, '*'); } catch {} };
  let done = 0;
  const fail = (e) => { document.body.classList.add('failed'); $('e').textContent = e.message || String(e); };
  const BLOCKED = 'Part of the game came back changed, so the network you are on (a school or work filter) is most likely blocking the download. Try again later or on another network.';
  // A part can fail now and then (a mirror resets the transfer); one lost part must not end the whole load.
  const part = async (i) => {
    let changed = false;
    for (let attempt = 1; ; attempt++) {
      try {
        const r = await fetch('z-' + String(i).padStart(3, '0'), { cache: attempt > 1 ? 'reload' : 'force-cache' });
        if (!r.ok) throw new Error('Download failed (part ' + (i + 1) + ', HTTP ' + r.status + ').');
        const b = await r.blob();
        if (b.size === SIZES[i]) return b;
        changed = true;
        throw new Error(BLOCKED);
      } catch (e) {
        if (attempt >= 4) throw changed ? new Error(BLOCKED) : e;
        await new Promise((res) => setTimeout(res, 700 * attempt));
      }
    }
  };
  (async () => {
    if (typeof DecompressionStream !== 'function') throw new Error('This browser is too old to open this game. Update Chrome and try again.');
    const chunks = [];
    for (let i = 0; i < SIZES.length; i++) {
      const b = await part(i);
      done += b.size;
      chunks.push(b);
      const pct = Math.min(99, Math.floor((done / PACKED) * 100));
      $('b').style.width = pct + '%';
      $('p').textContent = pct + '%';
      post({ veil: 'game-progress', done, total: PACKED });
    }
    const html = await new Response(new Blob(chunks).stream().pipeThrough(new DecompressionStream('deflate-raw'))).blob();
    if (html.size !== TOTAL) throw new Error(BLOCKED);
    post({ veil: 'game-ready' });
    $('b').style.width = '100%';
    $('p').textContent = '100%';
    location.replace(URL.createObjectURL(new Blob([html], { type: 'text/html' })));
  })().catch(fail);
})();
</script>
</body>
</html>`;
}

function installChunked(g, html) {
  const dir = join(OUT, g.id);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(dir, { recursive: true });
  const buf = Buffer.isBuffer(html) ? html : Buffer.from(html);
  const packed = deflateRawSync(buf, { level: 9 });
  const sizes = [];
  for (let i = 0; i < packed.length; i += PART) {
    const slice = packed.subarray(i, i + PART);
    writeFileSync(join(dir, partName(sizes.length)), slice);
    sizes.push(slice.length);
  }
  writeFileSync(join(dir, 'index.html'), loaderHtml(buf.length, sizes));
  writeFileSync(
    join(dir, 'meta.json'),
    JSON.stringify({ id: g.id, name: g.name, format: FORMAT, bytes: buf.length, sizes, source: g.url || g.file || '', built: Date.now() }, null, 1),
  );
  console.log(`  ${g.id}: ${sizes.length} parts, ${(buf.length / 1048576).toFixed(1)} MiB, ${(packed.length / 1048576).toFixed(1)} MiB packed`);
}

// Up to date: built in the current format with every part present. The loader page comes from this script, not
// the game, so it is rewritten on every run.
function chunkedCurrent(g) {
  const dir = join(OUT, g.id);
  const meta = join(dir, 'meta.json');
  if (force || !existsSync(meta)) return false;
  const m = JSON.parse(readFileSync(meta, 'utf8'));
  if (m.format !== FORMAT || !m.bytes || !Array.isArray(m.sizes) || !m.sizes.every((n, i) => existsSync(join(dir, partName(i))))) return false;
  writeFileSync(join(dir, 'index.html'), loaderHtml(m.bytes, m.sizes));
  console.log(`  ${g.id}: up to date`);
  return true;
}

async function installEagler(g) {
  if (chunkedCurrent(g)) return;
  mkdirSync(CACHE, { recursive: true });
  const cached = join(CACHE, `${g.id}.html`);
  let html;
  if (existsSync(cached) && !force) html = readFileSync(cached);
  else {
    const zip = join(CACHE, `${g.id}.zip`);
    await download(g.url, zip, { sha256: g.sha256, label: `${g.id}.zip` });
    html = unzipEntry(zip, g.entry);
    if (html.length < 1024 * 1024) throw new Error(`${g.id}: ${g.entry} looks too small`);
    writeFileSync(cached, html);
    rmSync(zip, { force: true });
  }
  installChunked(g, html);
}

async function installModpack(g) {
  if (chunkedCurrent(g)) return;
  mkdirSync(CACHE, { recursive: true });
  const cached = join(CACHE, `${g.id}.html`);
  let html;
  if (existsSync(cached) && !force) html = readFileSync(cached);
  else {
    const zip = join(CACHE, `${g.id}.zip`);
    await download(`https://archive.org/download/eagler-modpack-1.6.4-first-snapshot/${g.file}`, zip, {
      sha1: g.sha1,
      label: `${g.id}.zip`,
    });
    // Only the single-file WASM-GC legacy build ships; the archive's web folders and other builds are
    // discarded, and the 180-330 MiB zip goes away once its one file is out.
    try {
      html = unzipEntry(zip, 'wasm_gc_legacy_offline/Eaglercraft_WASM-GC_Legacy_Offline.html');
    } catch {
      html = unzipEntry(zip, 'javascript_offline/Eaglercraft_Offline.html');
    }
    if (html.length < 1024 * 1024) throw new Error(`${g.id}: offline HTML looks too small`);
    writeFileSync(cached, html);
    rmSync(zip, { force: true });
  }
  installChunked({ ...g, url: `https://archive.org/download/eagler-modpack-1.6.4-first-snapshot/${g.file}` }, html);
}

function emuHtml(g, romPath, romParts = 0, romBytes = 0) {
  const config = `window.EJS_player = '#game';
window.EJS_core = ${JSON.stringify(g.system)};
window.EJS_pathtodata = '../../emulatorjs/';
window.EJS_gameName = ${JSON.stringify(g.name)};
window.EJS_startOnLoaded = true;
window.EJS_color = '#e9e9f1';
window.EJS_backgroundColor = '#000';
window.EJS_threads = false;
window.EJS_language = 'en-US';
window.EJS_disableDatabases = false;`;
  const load = romParts
    ? `<script>
(async () => {
  const PARTS = ${romParts}, TOTAL = ${romBytes};
  const chunks = [];
  let done = 0;
  // A part can fail now and then (a mirror resets the transfer); retry it rather than end the load.
  const part = async (i) => {
    for (let attempt = 1; ; attempt++) {
      try {
        const r = await fetch(${JSON.stringify(romPath)} + '.part-' + String(i).padStart(3, '0'), { cache: attempt > 1 ? 'reload' : 'force-cache' });
        if (!r.ok) throw new Error('ROM part ' + i + ': HTTP ' + r.status);
        return await r.blob();
      } catch (e) {
        if (attempt >= 4) throw e;
        await new Promise((res) => setTimeout(res, 700 * attempt));
      }
    }
  };
  for (let i = 0; i < PARTS; i++) {
    const b = await part(i);
    chunks.push(b);
    done += b.size;
    try { parent.postMessage({ veil: 'game-progress', done, total: TOTAL }, '*'); } catch {}
  }
  window.EJS_gameUrl = URL.createObjectURL(new Blob(chunks));
  const s = document.createElement('script');
  s.src = '../../emulatorjs/loader.js';
  document.body.append(s);
})().catch((e) => {
  document.body.innerHTML = '<pre style="color:#f88;padding:20px">' + e.stack + '</pre>';
});
</script>`
    : `<script>window.EJS_gameUrl = ${JSON.stringify(romPath)};</script>
<script src="../../emulatorjs/loader.js"></script>`;
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escHtml(g.name)}</title>
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}#game{width:100%;height:100%}</style>
</head>
<body>
<div id="game"></div>
<script>
${config}
</script>
${load}
</body>
</html>`;
}

async function installEmulator() {
  mkdirSync(EJS, { recursive: true });
  for (const f of EJS_FILES) {
    const optional = f.startsWith('localization/');
    await download(EJS_BASE + f, join(EJS, f), { optional, label: `emulatorjs/${f}` });
  }
  for (const core of CORES) {
    for (const variant of [`${core}-wasm.data`, `${core}-legacy-wasm.data`]) {
      await download(EJS_BASE + `cores/${variant}`, join(EJS, 'cores', variant), { label: `emulatorjs/cores/${variant}` });
    }
    await download(EJS_BASE + `cores/reports/${core}.json`, join(EJS, 'cores', 'reports', `${core}.json`), {
      optional: true,
      label: `emulatorjs/cores/reports/${core}.json`,
    });
  }
  console.log('  emulatorjs: core files staged');
}

async function installEmulated(g) {
  const dir = join(OUT, g.id);
  const romRel = `../../games/roms/${g.system}/${g.id}.${g.ext}`;
  const romOut = join(OUT, 'roms', g.system, `${g.id}.${g.ext}`);
  const part0 = `${romOut}.part-000`;
  const meta = join(dir, 'meta.json');
  if (!force && existsSync(meta) && existsSync(join(dir, 'index.html')) && (existsSync(romOut) || existsSync(part0))) {
    // The wrapper page comes from this script: keep it current on every run.
    const m = JSON.parse(readFileSync(meta, 'utf8'));
    writeFileSync(join(dir, 'index.html'), emuHtml(g, romRel, m.romParts || 0, m.romBytes || 0));
    console.log(`  ${g.id}: up to date`);
    return;
  }
  mkdirSync(dir, { recursive: true });
  if (!existsSync(romOut) && (force || !existsSync(part0))) {
    await download(ROM_BASE + g.rom, romOut, { label: `${g.id} ROM` });
  }
  let romParts = 0;
  let romBytes = 0;
  if (existsSync(romOut)) {
    const fd = openSync(romOut, 'r');
    const head = Buffer.alloc(16);
    readSync(fd, head, 0, 16, 0);
    closeSync(fd);
    if (/^<!doctype|^<html/i.test(head.toString('latin1'))) throw new Error(`${g.id}: ROM download is an HTML page, not a ROM`);
    const size = statSync(romOut).size;
    // Anything over a CDN's comfortable per-file size is split; the wrapper assembles a Blob URL for the
    // emulator, so the emulator still sees one ROM.
    if (size > 20 * 1024 * 1024) {
      const buf = readFileSync(romOut);
      rmSync(romOut, { force: true });
      for (let i = 0; i < buf.length; i += PART) {
        writeFileSync(`${romOut}.part-${String(romParts).padStart(3, '0')}`, buf.subarray(i, i + PART));
        romParts++;
      }
    } else {
      romBytes = size;
    }
  }
  if (!romBytes) {
    for (let i = 0; ; i++) {
      const part = `${romOut}.part-${String(i).padStart(3, '0')}`;
      if (!existsSync(part)) break;
      romBytes += statSync(part).size;
      romParts = i + 1;
    }
  }
  writeFileSync(join(dir, 'index.html'), emuHtml(g, romRel, romParts, romBytes));
  writeFileSync(
    join(dir, 'meta.json'),
    JSON.stringify({ id: g.id, name: g.name, system: g.system, rom: g.rom, romBytes, romParts, built: Date.now() }, null, 1),
  );
  console.log(`  ${g.id}: ${g.system} ROM staged${romParts ? ` (${romParts} parts)` : ''}`);
}

// ---------------------------------------------------------------------------------------------------------

(async () => {
  if (process.env.GAMES_SKIP === '1') {
    console.log('vendor-games: skipped (GAMES_SKIP=1)');
    return;
  }
  try {
    execFileSync('unzip', ['-v'], { stdio: 'ignore' });
  } catch {
    throw new Error('vendor-games: unzip is required');
  }
  mkdirSync(OUT, { recursive: true });

  console.log('vendor-games: EmulatorJS');
  await installEmulator();

  console.log('vendor-games: Eaglercraft');
  for (const g of EAGLER) if (!only || only === g.id) await installEagler(g);

  if (!noModpacks) {
    console.log('vendor-games: Eaglercraft 1.6.4 modpacks');
    for (const g of MODPACKS) if (!only || only === g.id) await installModpack(g);
  }

  console.log('vendor-games: emulated classics');
  for (const g of EMU) if (!only || only === g.id) await installEmulated(g);

  // A machine-readable list so the app can show sizes without guessing.
  const index = {};
  for (const dir of existsSync(OUT) ? readdirSync(OUT, { withFileTypes: true }) : []) {
    if (!dir.isDirectory() || dir.name === 'roms') continue;
    const m = join(OUT, dir.name, 'meta.json');
    if (existsSync(m)) index[dir.name] = JSON.parse(readFileSync(m, 'utf8'));
  }
  writeFileSync(join(OUT, 'index.json'), JSON.stringify(index, null, 1));
  console.log(`vendor-games: ${Object.keys(index).length} games in public/games`);
})().catch((e) => {
  console.error('vendor-games:', e.message);
  process.exit(1);
});
