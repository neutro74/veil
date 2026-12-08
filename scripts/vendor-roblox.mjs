// Vendors Roblox's official Web Play client (the WebClientApp Emscripten build) behind the
// webblox static host, into public/games/roblox/. The engine is ~234 MB, so it is built on disk
// and public/games/ is ignored by git, like the other vendored games. Run once per checkout; a
// built tree is reused. `--force` rebuilds.
//
// Roblox pins the engine version itself (engine/pin.json). webblox only provides the host page,
// the COI service worker, the Wisp networking and the launcher.
import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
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
// scale, and the page carries Veil's look. Edit the clone, then `git diff > scripts/roblox/veil.patch`.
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
// The performance page opens the player with ?perf=1; keep the overlay next to it in every rebuild.
const perf = join(ROOT, 'scripts', 'roblox-perf.js');
if (existsSync(perf)) {
  copyFileSync(perf, join(TARGET, 'player', 'perf.js'));
  const idx = join(TARGET, 'player', 'index.html');
  let html = readFileSync(idx, 'utf8');
  if (!html.includes('perf.js')) {
    html = html.replace('</body>', '<script src="perf.js"></script>\n</body>');
    writeFileSync(idx, html);
  }
}
console.log('roblox: built ' + TARGET);
