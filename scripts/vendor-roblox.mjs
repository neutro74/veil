// Vendors Roblox's official Web Play client (the WebClientApp Emscripten build) behind the
// webblox static host, into public/games/roblox/. The engine is ~234 MB, so it is built on disk
// and public/games/ is ignored by git, like the other vendored games. Run once per checkout; a
// built tree is reused. `--force` rebuilds.
//
// Roblox pins the engine version itself (engine/pin.json). webblox only provides the host page,
// the COI service worker, the Wisp networking and the launcher.
import { execFileSync } from 'node:child_process';
import { copyFileSync, cpSync, existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const TARGET = join(ROOT, 'public', 'games', 'roblox');
const CACHE = join(ROOT, '.cache', 'roblox');
const REPO = 'https://github.com/elithebest222-gg/ro26.git';
const COMMIT = '3d4cebb7bf5ec18de9989117a8565971c0a5277e';
const force = process.argv.includes('--force');

if (process.env.GAMES_SKIP && !force) {
  console.log('roblox: skipped (GAMES_SKIP)');
  process.exit(0);
}
const built = join(TARGET, 'player', 'engine.json');
const patchFile = join(ROOT, 'scripts', 'roblox', 'veil.patch');

// The built tree is reused across checkouts, but the page's relay and the perf overlay come from this
// build, not from the engine: write them on every run, including an "up to date" one.
const WISP = (process.env.VITE_WISP || '').trim();
function postBuild() {
  // Veil's player integration (WaX host channel, relay-aware SW, engine metadata and flags) is
  // tracked under scripts/roblox/player and copied over the freshly built webblox tree. The
  // upstream build regenerates player/, so without this a --force rebuild would drop the channel.
  const overrides = join(ROOT, 'scripts', 'roblox', 'player');
  if (existsSync(join(TARGET, 'player')) && existsSync(overrides)) {
    for (const f of ['index.html', 'sw.js', 'boot.js', 'engine.json']) {
      const src = join(overrides, f);
      if (existsSync(src)) copyFileSync(src, join(TARGET, 'player', f));
    }
    const eng = join(overrides, 'engine');
    if (existsSync(eng)) cpSync(eng, join(TARGET, 'player', 'engine'), { recursive: true, force: true });
    // The engine runs on the flags pinned for its engine.json version. Without them it falls back to Roblox's
    // live flags (pa30 shipped that way: the version was bumped and its flags folder never made). Carry the
    // newest pinned set forward to a version that has none.
    try {
      const { clientVersionUpload: ver } = JSON.parse(readFileSync(join(overrides, 'engine.json'), 'utf8'));
      const want = join(TARGET, 'player', 'engine', ver, 'flags', 'WebClientApp.json');
      if (ver && !existsSync(want) && existsSync(eng)) {
        const have = readdirSync(eng)
          .map((d) => join(eng, d, 'flags', 'WebClientApp.json'))
          .filter((p) => existsSync(p))
          .sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs)[0];
        if (!have) throw new Error('no pinned flags to carry forward');
        mkdirSync(dirname(want), { recursive: true });
        copyFileSync(have, want);
        console.warn(`roblox: ${ver} had no pinned flags; copied ${have.split('/').slice(-3, -2)[0]}'s`);
      }
    } catch (err) {
      console.warn('roblox: pinned flags check failed:', err.message);
    }
  }
  const perf = join(ROOT, 'scripts', 'roblox-perf.js');
  if (existsSync(perf) && existsSync(join(TARGET, 'player'))) {
    copyFileSync(perf, join(TARGET, 'player', 'perf.js'));
    const idx = join(TARGET, 'player', 'index.html');
    let html = readFileSync(idx, 'utf8');
    if (!html.includes('perf.js')) {
      html = html.replace('</body>', '<script src="perf.js"></script>\n</body>');
      writeFileSync(idx, html);
    }
  }
  // A published copy is served from the CDN, not from the relay's host; tell the player where Veil's
  // relay is so sign-in, the network worker and the HTTPS carry path use it instead of the CDN.
  const tag = WISP ? `<script>globalThis.__VEIL_WISP__=${JSON.stringify(WISP)};</script>` : '';
  for (const f of ['index.html', 'browser.html', 'player/index.html']) {
    const p = join(TARGET, f);
    if (!existsSync(p)) continue;
    let html = readFileSync(p, 'utf8');
    html = html.replace(/<script>globalThis\.__VEIL_WISP__=[^<]*<\/script>\n?/g, '');
    if (tag && !html.includes('__VEIL_WISP__')) html = html.replace(/<head[^>]*>/, `$&\n\t\t${tag}`);
    writeFileSync(p, html);
  }
}

postBuild();
if (existsSync(built) && !force && statSync(built).mtimeMs > statSync(patchFile).mtimeMs) {
  console.log('roblox: up to date');
  process.exit(0);
}

function run(cmd, args, opts = {}) {
  execFileSync(cmd, args, { cwd: CACHE, stdio: 'inherit', ...opts });
}

mkdirSync(dirname(CACHE), { recursive: true });
if (!existsSync(join(CACHE, '.git'))) {
  run('git', ['clone', '--quiet', '--filter=blob:none', REPO, CACHE], { cwd: ROOT });
} else {
  run('git', ['fetch', '--quiet', 'origin', COMMIT], { cwd: CACHE });
}
run('git', ['checkout', '--quiet', COMMIT]);

// Veil's changes to webblox live in one patch over the pinned commit: the default relay is Veil's
// own keyed /wisp/, the player's service worker registration retries, software WebGPU adapters are
// refused, a Performance profile (Chromebook / balanced / high) sets engine flags and the render
// scale, and the page carries Veil's look. Edit the clone (.cache/roblox), then from it, so new files and the
// fonts are included and deletions stay in: git ls-files --others --exclude-standard -z src | xargs -0 git add -N
//   && git diff --binary > ../../scripts/roblox/veil.patch; git reset -q
const PATCH = join(ROOT, 'scripts', 'roblox', 'veil.patch');
run('git', ['reset', '--quiet', '--hard']);
run('git', ['clean', '--quiet', '-fd', 'src']);
run('git', ['apply', '--whitespace=nowarn', PATCH]);
// Veil's own HTTPS transport (CarriedWebSocket), for networks that stall WebSockets; veil-socket.js
// steers the relay's WebSockets to it when Veil has picked HTTPS. Its tunnel import is unused here.
writeFileSync(
  join(CACHE, 'src', 'js', 'lib', 'veil-http.js'),
  readFileSync(join(ROOT, 'scripts', 'templates', 'http-transport.js'), 'utf8').replace("new URL('../{{libcurl}}', import.meta.url).href", "'data:text/javascript,'"),
);

// Veil's typeface, for Veilblox's skin (css/veilblox.css).
mkdirSync(join(CACHE, 'src', 'fonts'), { recursive: true });
for (const [pkg, name] of [['geist', 'geist'], ['geist-mono', 'geist-mono']])
  copyFileSync(join(ROOT, 'node_modules', '@fontsource-variable', pkg, 'files', `${pkg}-latin-wght-normal.woff2`), join(CACHE, 'src', 'fonts', `${name}.woff2`));
run('npm', ['ci', '--no-audit', '--no-fund']);
console.log('roblox: building webblox with the pinned engine…');
run(process.execPath, [join(CACHE, 'scripts', 'build.mjs'), '--engine', 'local', '--out', TARGET]);
postBuild();
console.log('roblox: built ' + TARGET);
