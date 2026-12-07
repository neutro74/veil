// Vendors Roblox's official Web Play client (the WebClientApp Emscripten build) behind the
// webblox static host, into public/games/roblox/. The engine is ~234 MB, so it is built on disk
// and public/games/ is ignored by git, like the other vendored games. Run once per checkout; a
// built tree is reused. `--force` rebuilds.
//
// Roblox pins the engine version itself (engine/pin.json). webblox only provides the host page,
// the COI service worker, the Wisp networking and the launcher.
import { execFileSync } from 'node:child_process';
import { copyFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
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
if (existsSync(join(TARGET, 'player', 'engine.json')) && !force) {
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

// Veil's own Wisp relay is same-origin and keyed by the signed-in session. The player and the
// launcher both read this setting; sign-in must go through a relay near the player.
const settings = join(CACHE, 'src', 'js', 'lib', 'settings.js');
let s = readFileSync(settings, 'utf8');
const oldWisp = `// A public Wisp server so the site works out of the box. Traffic to Roblox is TLS
// end-to-end (epoxy terminates TLS in the browser), so the Wisp server only relays
// encrypted bytes. Anyone can point this at their own server in Settings.
export const DEFAULT_WISP = "wss://wisp.mercurywork.shop/";`;
const newWisp = `// Veil's own Wisp relay is on this origin and uses the signed-in session as its key. Roblox
// traffic is TLS end-to-end (epoxy terminates TLS in the browser), so the relay only carries
// encrypted bytes. Without a Veil session, use this origin's /wisp/; Settings overrides it.
const VEIL_KEY = (() => { try { return localStorage.getItem("shroud:auth") || ""; } catch { return ""; } })();
export const DEFAULT_WISP = VEIL_KEY
  ? \`\${location.protocol === "https:" ? "wss:" : "ws:"}//\${location.host}/wisp/\${encodeURIComponent(VEIL_KEY)}/\`
  : \`\${location.protocol === "https:" ? "wss:" : "ws:"}//\${location.host}/wisp/\`;`;
if (!s.includes('VEIL_KEY')) {
  if (!s.includes(oldWisp)) throw new Error('webblox settings.js: Wisp default not found');
  s = s.replace(oldWisp, newWisp);
  writeFileSync(settings, s);
}

// The home page used to pre-register player/sw.js for the player's scope. The player registers its
// own worker; the duplicate is aborted when both tabs race, so drop it from the launcher.
const launcherJs = join(CACHE, 'src', 'js', 'launcher.js');
let lj = readFileSync(launcherJs, 'utf8');
lj = lj.replace('\tnavigator.serviceWorker.register("player/sw.js", { scope: "player/" }).catch(() => {});\n', '');
writeFileSync(launcherJs, lj);

// The player's own worker is the one that must install; a reload or a competing registration can
// abort it with AbortError. Retry a couple of times instead of failing the launch.
const playerBoot = join(CACHE, 'src', 'player', 'boot.js');
let pb = readFileSync(playerBoot, 'utf8');
pb = pb.replace(
  '\tawait navigator.serviceWorker.register("sw.js", { scope: "./" });',
  '\tfor (let i = 0; ; i++) {\n\t\ttry { await navigator.serviceWorker.register("sw.js", { scope: "./" }); break; }\n\t\tcatch (e) { if (e.name !== "AbortError" || i >= 2) throw e; await new Promise((r) => setTimeout(r, 300)); }\n\t}'
);
writeFileSync(playerBoot, pb);

// Keep the page's own branding but make the card land on Roblox, and do not send players to an
// external repository from inside Veil.
const home = join(CACHE, 'src', 'index.html');
let h = readFileSync(home, 'utf8');
h = h
  .replace('<title>ro26</title>', '<title>Roblox Web</title>')
  .replace('<span>ro26</span>', '<span>Roblox</span>')
  .replace('content="Play Roblox experiences in the browser from GN-MATH AND VEXO."', 'content="Play Roblox experiences in the browser."')
  .replace('href="https://github.com/elithebest222-gg/ro26#on-networks-that-block-roblox" target="_blank" rel="noopener noreferrer"', 'href="#"');
writeFileSync(home, h);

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
