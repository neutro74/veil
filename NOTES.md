# Veil Games — self-hosted ports, notes

Target: `src/lib/gamebox.js`, `src/components/shards/Games.svelte`, `public/play/index.html`,
`scripts/vendor-games.mjs`, `server/art.mjs`, `scripts/templates/sw.js`.

## Build / verify

```sh
npm run vendor:games        # first run downloads into public/games and public/emulatorjs
npm run check:headers       # Document-Isolation-Policy fix is in public/sw.js
GAMES_SKIP=1 npm run build  # build without re-running the vendor step
npm start                   # RELAY_KEY=testkey, then http://127.0.0.1:8790
```

`public/games/` and `public/emulatorjs/` are gitignored; they are generated into `dist` and therefore
into the `cdn` build repo. The main repo stays small.

## Eaglercraft (self-hosted, chunked, same-origin)

The official offline zips are downloaded by `scripts/vendor-games.mjs`, checksum-verified, and split
into 8 MiB parts with a loader at `public/games/<id>/index.html`. The loader fetches the parts, makes a
Blob and navigates to it. The game runs same-origin, so its own WebSockets to the public Eagler relays
are untouched.

| Card | Source zip | SHA-256 | HTML bytes |
| --- | --- | --- | --- |
| Minecraft 26.3 | `cdn.eaglercraft.net/objects/dl/26.3/eaglercraft26-3-6eda6918.zip` | `a7eae2ee828c31a99dba3b498a5652874faaf5c5a2cae7b9a29ca6992ab3f27d` | 79,422,309 |
| Minecraft 1.8.8 | `.../1.8.8/eaglercraft1-8-wasm-62da5f39.zip` | `fe49c8ab0855aad1538f887f0e9bd3318cbf114ac7678f2cb58698605e0b84ba` | 16,767,120 |
| Minecraft 1.12.2 | `.../1.12.2/eaglercraft1-12-wasm-62da5f39.zip` | `5cc262c397de8cd8b3b13ecdda663c3282452efa7259596210ba3acbca1685e4` | 23,086,806 |
| Minecraft 1.5.2 | `.../1.5.2/Eaglercraft_1.5.2-sp2.01_Offline.zip` | `85d77967522db1a6cb9a23911ce0d90c9674f4c7ee539e88ba06cc6fd1ed30bd` | 23,536,015 |

The launcher's current 26.3 build is used; 26.2 is not shipped because 26.3 is present. Eaglercraft's
1.8 line is 1.8.8 (there is no 1.8.9 build).

**Multiplayer verified:** from the self-hosted loader, opening Multiplayer on 1.8.8 produced
`wss://relay.eaglercraft.net/`, `wss://arch.mc/` and a Hypixel relay socket. 1.12.2 and 26.3 use the
same client path; 26.3 has first-run profile/usename dialogs that need a click before the server list.

## Eaglercraft 1.6.4 modpacks

Source: `archive.org/download/eagler-modpack-1.6.4-first-snapshot/<pack>.zip`. Only
`wasm_gc_legacy_offline/Eaglercraft_WASM-GC_Legacy_Offline.html` is extracted (fallback:
`javascript_offline/Eaglercraft_Offline.html`); the 60–330 MiB zips are deleted after extraction.

Packs: Ultimate, Magic, Tech, SkyFactory, Explore, Lite, Vanilla. SHA-1s are in
`scripts/vendor-games.mjs` and come from the archive metadata.

Verified: the Vanilla build loads in the player and reaches the "press any key to enable sound" splash.

## Skate 3

`https://skate.aaddpp.lol` is a WebGPU build of the open-source `SK8-ENGINE/skate-3-rust-engine`.
`scripts/vendor-games.mjs` mirrors the engine (`index.html`, the JS modules, `pkg/skate3rust*.js/wasm`)
into `public/games/skate3/`. The game data stays on `gamedata.xposed.wtf`; it is ~2.4 GB and is not
mirrored.

Verified: the engine loads from Veil's origin and renders the fan-game disclaimer; the page title and
canvas are correct. WebGPU is required.

**Known gap:** Skate 3's multiplayer is a WebSocket to `/net` on the page's host. The engine is served
from the static CDN, so there is no `/net` relay there. A relay needs either a server-side `/net`
endpoint plus serving the engine from the relay host, or a patched `net.js` pointing at the relay.
Do not claim Skate multiplayer until that is wired and tested.

## Emulated classics (EmulatorJS + ROMs)

Self-hosted from `cdn.emulatorjs.org/stable/data/` plus the ROMs. Files:
`public/emulatorjs/{loader.js,emulator.min.js,emulator.min.css,version.json,cores/,compression/}`.
Cores: `fceumm` (NES), `snes9x` (SNES), `mupen64plus_next` (N64), `gambatte` (GB/GBC), `mgba` (GBA).
The standard and `-legacy` core files are both shipped; `EJS_threads=false` avoids needing COOP/COEP
for the emulator frame.

ROM source: `github.com/AlexBlackmore/ROMs` (raw files). Only the listed files are downloaded.

| Card | System | ROM |
| --- | --- | --- |
| Super Mario Bros. 3 | NES | `nes/Super Mario Bros. 3 (USA).nes` |
| The Legend of Zelda | NES | `nes/Legend of Zelda, The (USA).nes` |
| Super Mario World | SNES | `snes/Super Mario World (USA).sfc` |
| A Link to the Past | SNES | `snes/Legend of Zelda, The - A Link to the Past (USA).sfc` |
| Super Metroid | SNES | `snes/Super Metroid (Japan, USA) (En,Ja).sfc` |
| Super Mario 64 | N64 | `n64/Super Mario 64 (USA).n64` |
| Ocarina of Time | N64 | `n64/Legend of Zelda, The - Ocarina of Time (USA) (Rev B).n64` |
| Tetris | GB | `gb/Tetris (World) (Rev A).gb` |
| Pokémon Emerald | GBA | `gba/Pokemon - Emerald Version (USA, Europe).gba` |

Verified in the player: NES, SNES, GB, GBA and N64 all start and render; N64 reaches the SM64 file
select, SNES reaches the SMW title screen. EmulatorJS's local co-op works through its controller
mapping; there is no netplay server configured.

## Art

- Steam games keep the Pi's Steam art (`server/art.mjs`), now with a 1-hour miss TTL and a startup
  cleanup of `.missing` files. Terraria's cover/hero/logo all return 200 from Steam; the stale miss
  was the breakage.
- New ports use `public/covers/`: 600×900 cards and 1920×620 hero banners generated from the real
  box art (libretro thumbnails), Eaglercraft's official version art, the Skate 3 wordmark, and a dirt
  texture for the modpacks. `eaglercraft-logo.png` is the wordmark.
- Client fallbacks: a failed card image is removed and the title shows behind it; a failed hero logo
  falls back to the title; a failed hero background is removed. The card title overlay has a lower
  z-index than the cover, so covers are not double-labelled.

## Proxy header fix (CoolMathGames)

`scripts/templates/sw.js` now wraps both engine routes in `unisolate()`, which deletes
`Document-Isolation-Policy` from proxied responses. That header put the proxied frame in its own
agent cluster and broke sites that use it (spawn.co's game frame; the same class of breakage seen on
CoolMathGames). `npm run check:headers` asserts the built `public/sw.js` contains the fix.

## Source / HL2DM

See `SOURCE.md`. The short version: the current gb-build Source runtime has no network transport and
no `hl2mp` content, so HL2DM needs a transport and a pack before a server is useful. `tools/steamcmd.sh`
installs a dedicated server when that work starts.

## Known gaps

- Skate 3 multiplayer `/net` relay (above).
- Source/HL2DM transport and pack.
- Eaglercraft 26.3 and the 1.6.4 modpacks show first-run profile/warning dialogs; they are one-time,
  and no localStorage keys were guessed.
- Modpacks are a ~1.3 GB first-run download (only once; kept in `.cache/games` as extracted HTML).
- EmulatorJS netplay is not configured; local co-op works.
- The `#sound` overlay is hidden for frame games because the game owns its own audio context.

## Memory (2026-12-07)

Measured with a headless Playwright Chromium; the **blank baseline is ~989 MB** (12 processes,
SwiftShader), so absolute totals are inflated. Use deltas, not the total.

- **Real leak found:** `@mercuryworkshop/scramjet-controller`'s `Controller.frames` array only ever
  pushes (`createFrame`); it is never removed. Every tab and every engine switch left a `Frame`, its
  fetch handler and context behind for the life of the page. `attach()` now returns `dispose()` that
  splices the frame out, and `TabFrame`/`ProxyFrame` call it on destroy (including when the async
  attach resolves after destroy).
- **Discord:** the Apps Shard deliberately keeps the Discord iframe loaded “under everything” for
  notifications and calls. It is a full web app and can use several hundred MB. Added an explicit
  “Close and free memory” bar in the Apps launcher and an × on the Discord frame; `closeDiscord()`
  unmounts the iframe.
- After the fix, six light open/close tab cycles were flat: 1301 → 1278 → 1304 → 1316 → 1314 MB.
  There is no per-tab growth in that loop.
- Settings > Tabs now has **Sleep background tabs now**; the existing 10/30/60-minute idle sleep still
  unloads background tabs, which now also disposes their Scramjet frames.
- The app itself is roughly 300 MB over the blank Chromium baseline (Scramjet/UV wasm, service worker,
  app bundle). That is the cost of the in-tab proxy browser, not a leak.

## Skate 3 implementation notes

- The 59 MiB engine wasm is split into `pkg/wasm.part-000…007`, and `games/skate3/wasm-sw.js` (scope
  `/games/skate3/`) assembles it for `pkg/skate3rust_bg.wasm`. The module script waits for the worker
  to control the page before loading `main.js`.
- `localStorage['skate3-source-origin']` is set to the game directory before boot; the engine fetches
  `config.json`/`manifest.json` from there instead of the origin root. The site's user-specific
  `manifest.json` is replaced with `[]` (it caused a missing custom-character error).
- The Discord/Donate/Buy Me a Coffee links are stripped from the self-hosted page.
- Low-end devices (`hardwareConcurrency`/`deviceMemory` ≤ 4, or a coarse pointer) get
  `skate3-lite=on`, the game's Mobile Mode: lighter textures, no shadows, 75% scale, no background
  prefetch. Desktops keep full quality; the game's Graphics menu can change it.
- Headless verification stops at the game's “Unable to find a GPU” message because WebGPU is not
  available there. Engine load, pack ranges, wasm assembly and the menu path are verified.

## Chunked ROMs

`emu-n64-oot.n64` is 32 MiB, above a typical CDN per-file cap. The vendor splits it into four 8 MiB
parts; the wrapper fetches them, makes a Blob URL and gives that to EmulatorJS. The other ROMs are
under 20 MiB and stay direct.

## Modern web ports (2026-12-07)

These are static builds mirrored into `public/play/g/` and committed, so they run from Veil with no
third-party runtime. The play service worker provides COOP/COEP for the ones that ask for `coi=1`.

| Game | Source | Notes |
| --- | --- | --- |
| Superflight | `squidward5/superflight-webport` | Unity WebGL, runs from `/play/g/superflight/`. |
| Baldi's Basics: Birthday Bash | `woahhcrackers/BirthdayBashWeb` | Unity WebGL; its in-game GitHub button is part of the fan build. |
| Papers, Please | `dashiellbenton/ports` + `ports-data` | Removed the jsDelivr `<base>`; game.js/data load locally. |
| Toasterball | `dashiellbenton/ports/toasterball` | Removed the jsDelivr `<base>` and set `CDN_BASE=""`; uses `play.html`. |
| Mindustry | `khoichon.dev/mindustry-web/offlinemode/build` | Offline TeaVM build mirrored (HTML, mindustry.js, 700 assets). |

Not added: Cuphead (3.5 GB, current disk 7.8 GB free), Inscryption (1.4 GB; the filtered clone failed),
Celeste (source-only, needs an emsdk build), Stardew Valley (build repo gone). No HL2DM/CS:S/TF2 lifts.

The six extra retro emulated titles from the earlier batch were reverted; the nine curated emulated
classics remain.

## Roblox Web Play (2026-12-07)

Roblox now ships an official browser client: `WebClientApp`, an Emscripten/WebAssembly build of its
engine using JSPI, WebGPU (WebGL 2 fallback), WebAssembly threads and WebTransport. It is not a
stream and not an Android emulator; the Chromebook does the rendering. The card opens Roblox's
client home in a top-level tab, which is required: the player needs cross-origin isolation.

- Host: `webblox` (`elithebest222-gg/ro26`) at commit `3d4cebb7bf5ec18de9989117a8565971c0a5277e`.
- Engine pin: `WebClientApp` `0.749.0.7491426`, `version-aef21dbbee1e453e`, 104,059,139-byte
  `WebClient.wasm` split into 32 MiB parts, 2,913 content files / 130,308,845 bytes.
- Build: `scripts/vendor-roblox.mjs` → `public/games/roblox/` (ignored by git, like the other
  vendored games). The engine is copied locally; the player's service worker reassembles the wasm
  parts. `GAMES_SKIP=1` skips it; `--force` rebuilds.
- Wisp: `src/js/lib/settings.js` is patched so the default relay is Veil's own
  `ws(s)://<host>/wisp/<shroud:auth>/`. The home and player both read it. This is what makes
  Roblox sign-in work: Roblox ties the session to the relay's location, and Veil's relay is on the
  player's own network.
- Verified on the Ryzen host: home/charts load over Veil's Wisp, the sign-in modal opens, the
  player reports `crossOriginIsolated: true`, the pinned engine starts, and an unauthenticated
  join reaches Roblox's `Not authorized … error 524` (expected without an account).
- Hardware: Roblox's stated Web Play floor is 6 GB RAM and a 4-core 64-bit CPU. The N4000/4 GB
  Chromebooks are below that. The client reads `navigator.deviceMemory` and
  `navigator.hardwareConcurrency`; emulating 4 GB/2 cores did not block the engine, but performance
  there is not verified. Settings can force WebGL 2 instead of WebGPU.

## GMod: local launcher, no Garry's Web chat (2026-12-07)

A cross-origin Garry's Web frame cannot become cross-origin isolated inside Veil's player: with COEP
the first CDN response is blocked before its service worker exists, and without COEP the frame stays
non-isolated. The v59 CDN also served a launcher whose `launcher.css` 404'd, so the old top-level route
ran the engine but showed no menu.

Fix: the launcher's `web/` assets are now hosted in `public/play/g/gweb/` (v59 web files extracted from
the manifest, `launcher.css` included), under a package-root service worker. The pinned v59 manifest
keeps `binaryBase` at the public `cdn` commit on raw.githubusercontent.com so the 40+ GB game payload
still streams on demand; `web/` entries were removed from the local manifest so the launcher is served
locally. The player now isolates the outer page and frames the same-origin launcher.

Verified:
- base: Garry's Mod main menu (`Start New Game`, `Find Multiplayer Game`, `Addons`, `Options`),
  `crossOriginIsolated: true`.
- extended: different menu background, `crossOriginIsolated: true`, `game-ext-index.json` 200 with
  `cstrike`, `dod`, `hl2`, `hl2mp`, `portal`, `ep2`, `episodic`, `lostcoast`, `garrysmod`,
  `wasm-addons`, `wasm-addons.json`.
- Garry's Web's social layer is gone from GMod, not just hidden: the Chat/Friends tabs are removed
  from the launcher's tab list, `ensureChat()`/the friends category are no longer created, the in-game
  `overlay.js` import is replaced with a null factory, the overlay/toast/voice CSS is hidden, and
  `Shift+Tab` is captured and blocked at the page. Chat tips are replaced. GMod's own in-game chat is
  untouched.

## More multiplayer (2026-12-07)

- **Rocket League** (`squidward5/rl-webport`): 62 MB mirrored under `public/play/g/rocketleague/`.
  Start screen verified; its matchmaker gateway (`rl-gw-…workers.dev/mm`) reports live population.
  Full match not verified in headless Chromium (SwiftShader OOM after ~4 minutes).
- **WebLiero**: mirrored `public/play/g/webliero/`; API and peer relay proxied same-origin by
  `server/index.mjs` (`/play/g/webliero/api/`, `/play/g/webliero/p2p/`). Joined a live Pro Mode
  server, ping 23 ms, FPS 60, and reached the in-game view. Missing base assets (`flags.png`,
  `keyboard-layout.svg`, `soundpacks/promode.zip`) were mirrored too.

## Large AI answers and Roblox performance page (2026-12-07)

The assistant's one-shot answers had a hard 8,192-token output limit and no truncation signal. A large
HTML page or source file that asked for the complete file simply ended mid-block; there was no error,
and the apply step could not find a closed fence. `server/ai.mjs` now watches `finish_reason`: when
DeepSeek stops for `length`, it carries the partial answer back as an assistant turn and asks for the
exact continuation, up to three extra rounds, in one continuous stream. If it is still truncated, the
server emits `{x:'length'}`; `aiquick.complete` reports it, the Code/HTML assistant refuses to apply
an incomplete answer, and offers a **Continue** button that appends another continuation. The main
Assistant marks the answer incomplete. `tests/ai-continue.mjs` verifies the two-call join with a mock
SSE stream; the live DeepSeek path was not tested in dev because no key is configured there.

The artificial input guards are now `MAX_MESSAGES=200` and `MAX_CHARS=4,000,000` (override with
`AI_MAX_MESSAGES` / `AI_MAX_CHARS`); the provider enforces the real context window. Output is still
8,192 tokens per call, with the continuation loop above.

Roblox performance page: `/roblox-test/` reports the browser's WebGPU/WebGL renderer,
`deviceMemory`, cores, WebTransport and Veil session, warns below Roblox's 6 GB / 4-core floor, and
opens the player with `?perf=1`. `scripts/roblox-perf.js` is copied into the vendored player by
`scripts/vendor-roblox.mjs`; it shows FPS, frame time, JS heap, RAM, cores and the renderer. In the
OpenCode desktop browser on this host it reports `ANGLE (AMD, AMD Radeon Graphics ...)`, 16 GB /
16 cores, no WebGPU adapter, and the Roblox engine loaded with COI true and drew at ~30 FPS on the
unauthenticated error screen. That is not an in-game benchmark.

The test page and player always use Veil's relay: `/wisp/<session>/` when `shroud:auth` is present,
and `/wisp/` on an open relay. The first run used the public Wisp because the in-app browser had no
`shroud:auth` and the page only set a relay when a key existed. With the fix, the player's saved
settings are `{"wispUrl":"ws://localhost:8790/wisp/"}` and it loads `Natural Disaster Survival`
through our relay; the engine still needs a signed-in Roblox account to complete the join.

The test page chooses a renderer from the adapter it actually sees: WebGPU on NVIDIA/Ampere, WebGL 2 on the AMD iGPU (or when WebGL is unavailable). The OpenCode desktop browser is pinned to `renderD128` (AMD, 2 GB); the RTX 3050 is `renderD129`. A headed system Chromium launched with `--ozone-platform=x11 --render-node-override=/dev/dri/renderD129 --use-angle=vulkan --enable-features=Vulkan,WebGPU --enable-unsafe-webgpu` reports `webgpu: "nvidia / ampere"`, confirming the dGPU path. Wayland + Vulkan is rejected by Chromium; that path must use XWayland (`--ozone-platform=x11`). The WebGPU device loss in the Roblox log was `VK_ERROR_OUT_OF_DEVICE_MEMORY` on the 2 GB iGPU; the `.wasm.br`/`.wasm.gz` 404s are normal fallbacks to the plain 104 MB `WebClient.wasm`.

Verified WebGL 2 on the RTX 3050: `DRI_PRIME=1 chromium-browser --user-data-dir=/tmp/roblox-nvidia-gl --ozone-platform=x11 --render-node-override=/dev/dri/renderD129 --ignore-gpu-blocklist 'http://localhost:8790/roblox-test/?nowebgpu=1'` selects `renderer: webgl`, skips the WebGPU probe, and the player shows `ANGLE (Mesa, zink Vulkan 1.4(NVIDIA GeForce RTX 3050 Laptop GPU (NVIDIA_PROPRIETARY)), OpenGL 4.6)`. The engine loaded, COI was true, and there was no SIGTRAP. The FPS reading during loading is not a gameplay benchmark. The X11 + `--use-angle=vulkan` WebGPU path SIGTRAPs Chromium 156 on this machine (coredump signal 5); avoid that flag combination for now.

## Veilblox: Chromebook frame rate, new UI (2026-12-08)

- **Saved quality level.** Roblox's frame-rate manager writes `frm.cfg` to the engine's OPFS
  (`rbx-storage-38/<hash>`): `# frm config 1`, a default level, a count, then `<placeId> <level>` lines
  (levels 1–21; `FStringFRMLockstepProfileOverride` maps 1→500 studs, 2→800, 3→1200, 4–12→1600). The
  next visit starts at the saved level. After a smooth session at home a Chromebook saved a high level for
  NDS; the next visits ran at 0.3 fps for minutes while the manager stepped down (it needs frames to
  measure). `boot.js` `capSavedQuality` lowers saved levels to the tier's `qualityCap` (low 3, balanced 8)
  before the engine starts; `?qualityCap=N|none` overrides. The perf overlay reports `quality`
  (`before`/`after`/`cap`/`saved`).
- **Low tier also sets** `FRMUseConstantFrameTimeTarget` + `FRMConstantFrameTimeTargetMs=20` (both F/DF
  spellings; not in the pinned set, so unverified that the engine reads them — check the overlay data).
- **The Xvfb/AMD harness is not a Chromebook.** CPUQuota=65% is under one core (a real N4000 is faster),
  and Dawn on X11 fails to import canvas memory after a while (black frames). Trust the overlay log
  (`run/funnel/data/roblox-perf.log`) from the real device; use the harness only for A/B on one setup.
  `pgrep -f`/`pkill -f` patterns kill the calling shell when the pattern is in its own command line.
- **Private servers** join through `/v1/join-private-game` (`accessCode` from the server list, `linkCode`
  from links); `?accessCode=`/`?linkCode=` on the player, passed through Veil's player URLs.
- **New Veilblox UI** (`src/js/vb/`, `css/vb.css`, entry `js/vb/main.js`): sidebar of Roblox's sections,
  pages for Home, Charts, Marketplace, item, Avatar editor, Inventory, Friends, Chat, Communities,
  community, Notifications, Robux, Trades, Profile, Search, experience; sheets for sign-in (quick code,
  password with 2-step, cookie), settings and purchases. The Weblox launcher (`launcher.js`, `home/*`) is
  gone; `browser.html` (roblox.com sign-in) still uses `app.css` + `veilblox.css`. roblox.com pages
  (sign-up, buy Robux, new trade) open in Veil's browser via `roblox-open`.
- Chat lists friends with no conversation yet as `id: null`; Veilblox keys them `new:<userId>` and creates
  the conversation on the first message. Notifications and opening a chat mark things read on the account.

## Release v0.56: StaticDelivr binaries, Roblox relay, games (2026-12-08)

**StaticDelivr does not serve binaries.** `cdn.staticdelivr.com/gh/...` returns HTTP 301 with no `Location`
header for png/jpg/webp/gif/wasm/bin/data/unityweb/mp4/n64/zip/glb/ogg/mp3/wav/webm (verified with curl and
Chromium: `fetch()` fails, `<img>` fails). Text/code and fonts (js/html/json/svg/css/woff2/ttf) return 200.
The workaround, already used by GameBox packs and GMod, is to fetch those files from
`raw.githubusercontent.com`. Raw returns `text/plain` + `nosniff` for text and `application/octet-stream`
for wasm, so the service worker must set the MIME type itself (`application/wasm` for `*.wasm*`, otherwise
the raw `content-type`).

- `scripts/templates/sw.js` (root): `fetchWithRaw` retries any 301 on `games/`, `emulatorjs/` and `play/`
  paths to raw. Images/wasm still use the direct `fromGitHub` path.
- `public/play/sw.js` (player): every same-origin request goes through `fetchWithRaw`, so the Unity ports,
  Mindustry, etc. get their `.data`/`.unityweb`/audio/video from raw.
- `public/games/skate3/wasm-sw.js` (generated by `scripts/vendor-games.mjs`): the 8 wasm parts are fetched
  from raw on the CDN; the worker is rewritten on every run, even when the parts already exist.
- `public/games/roblox/player/sw.js` (built from `scripts/roblox/veil.patch`): `fetchFile` retries 301s for
  engine files/parts from raw.
- GitHub limits (docs): hard block >100 MiB/file, warning >50 MiB, 2 GB per push; no LFS. Largest file here
  is 32 MiB (Roblox wasm parts), so the games fit. Raw's unauthenticated rate limit is a risk for asset-heavy
  games (Mindustry ~700 files) behind one school IP.

**Roblox relay on a CDN.** The player's default Wisp was built from the page host, so on StaticDelivr it
became `wss://cdn.staticdelivr.com/wisp/`. `scripts/vendor-roblox.mjs` now injects
`globalThis.__VEIL_WISP__` into `index.html`, `browser.html` and `player/index.html` on every run (not only
on a rebuild), from `VITE_WISP`. `settings.js`/`veil-socket.js` read it, so sign-in and the network worker
use the Pi's `/wisp/<key>/`, and the carried-HTTPS fallback recognises the relay. The rbxcdn mirror stays
off on the CDN (it requires same-origin); traffic goes through Wisp instead.

**Stale vendored metadata.** `public/games/skate3` had both the 61 MB wasm and its 8 parts, and the emulated
wrappers/meta were from the pre-split version (`emu-n64-oot` had a 32 MB ROM plus 4 parts and a non-chunked
loader). Removing the `meta.json` files and rerunning `vendor-games` fixed both: the Skate worker is back to
8 parts and the OOT ROM is served from 4 × 8 MiB parts. `installSkate` now counts existing parts instead of
requiring the source wasm.

**Art.** The 9 emulated hero banners were blurred/stretched covers; replaced with a dark gradient derived
from the box art and the sharp cover on the right (1920×620, no text — the featured carousel overlays the
title/description on the left). The Pi's Steam art was warmed for every appid so `library_hero.jpg`/`logo.png`
exist for the older Valve games and the web ports; the player previously passed no `art`/`banner` for web
ports with an appid (Superflight, Papers Please, Toasterball, Mindustry, Global Strike, Rocket League) and
therefore requested `/undefined`.

**Still open on a CDN copy:** WebLiero's same-origin `/play/g/webliero/api|p2p` endpoints need the relay
host; GMod's own launcher service workers need the same 301→raw fallback for the 146 launcher images;
Baldi and Rocket League still load some assets from jsDelivr/r2.dev rather than this repo; Skate 3
multiplayer still needs a `/net` relay. Steam emoticons remain on the Pi.

## v0.57: Skate 3 presentation (2026-12-08)

The user asked for the "fan game" wording to go. `installSkate()` now calls `stripSkateNotices()` after staging
the engine (so a rebuild keeps it): the page title/meta and loading tag are neutral, the boot screen says
`PORT CARVERTON` and "Skate 3 in your browser, on a Rust and WebGPU engine", the title subtitle is
`RUST ENGINE · WEBGPU`, the legal footer keeps only the contact, and the loading tip no longer calls it a fan
game. The card is `Web port` with no "fan-made"/"not EA" sentence. The engine is still the open-source
SK8-ENGINE and the data is the player's Skate 3 copy; `Black Box Park` is a level name and was left alone.

## v0.58: flaky GitHub raw, Veilblox relay key (2026-12-08)

**Games failing to load (Minecraft, Skate 3, chunked ROMs, anything split into parts).** raw.githubusercontent.com
now and then resets a transfer: about 1 in 40 files from a plain page, and 2 of 8 fresh Minecraft loads failed on
v0.57 (`ERR_CONNECTION_RESET` on one 8 MiB part). Nothing retried, so one lost part ended the whole load
("Failed to fetch"). The more parts, the likelier: 26.3 has 10, the modpacks more, Skate's wasm 8.

- Every StaticDelivr fallback now goes through `mirrored()`: raw, raw again, then jsDelivr's copy of the same tag
  (`cdn.jsdelivr.net/gh/<user>/<repo>@<tag>/`). The body is read in full inside the retry (a reset can come
  mid-transfer); files over 48 MiB stream instead. In: `scripts/templates/sw.js` (root), `public/play/sw.js`,
  Skate's `wasm-sw.js` (`writeSkateWorker` in `scripts/vendor-games.mjs`), the Roblox player `sw.js` (patch).
  jsDelivr serves GitHub files up to 20 MB, so Roblox's 32 MiB wasm parts only get the two raw tries.
- The Eaglercraft loader and the chunked-ROM wrapper retry each part 4 times. These pages, and Skate's worker, are
  now rewritten on every vendor run (they used to be written only on a fresh install, so fixes never shipped).
- Verified with a simulated published copy (Playwright routes: StaticDelivr 301s for binaries, raw resetting 35% of
  transfers, jsDelivr): MC 26.3/1.5.2/Vanilla modpack, Skate's 61,186,862-byte wasm and OoT's 4-part ROM all loaded
  in two rounds; 25 resets absorbed, 10 jsDelivr fallbacks.

**Veilblox "Couldn't reach Roblox through the Wisp server".** The relay was fine (valid key: Wisp handshake in
~270 ms over the public Funnel; HTTPS carry fine). Veilblox only read `shroud:auth`, but Veil's relay key is
`getKey() || settings.wispKey`, and its relay can be `settings.wisp`. With Veil on a Settings key (or a custom
relay) Veilblox connected with no key and got 401 on both transports. `settings.js` now reads `shroud:settings`
like Veil's `wispUrl()`; `veil-socket.js` treats every Veil relay host as carry-able, and the player's workers get
the relay host from the page (`setCarried(on, wispUrl)`). `Veilblox.svelte` reloads its home frame when Veil's
relay URL/key changes (sign-in, Settings), but not during a game. Verified: Settings key over WebSocket, with
WebSockets stalled (HTTPS carry), a custom relay address, and the player's join check on both transports.

**Testing from this machine:** `homelab.tail40e4e3.ts.net` resolves to the tailnet address (100.x), and Chromium's
Local Network Access then blocks the CDN page's requests to it. Launch Chromium with
`--host-resolver-rules=MAP homelab.tail40e4e3.ts.net 199.38.181.54` (a public Funnel address,
`dig @1.1.1.1`) to test the way a school Chromebook reaches the relay.

Skate 3's data host (`gamedata.xposed.wtf`) and its pack probing were fine; the game reaches its start screen in
~18 s on first visit (about 12 s of that is opening the seven packs).

## Removed: Skate 3 and WebLiero (2026-12-08)

Veil's catalog keeps only the real games (original code or files, even on a rebuilt engine or an unofficial
web port). Two were remakes and are gone:

- **Skate 3**: a fan engine written from scratch (`SK8-ENGINE/skate-3-rust-engine`) that borrowed the game's
  maps and art. Removed from `src/lib/gamebox.js`, the Games Shard lists, `scripts/vendor-games.mjs` (the
  install, the wasm-assembling worker and the notice-stripping) and `public/covers/`.
- **WebLiero**: a clone of Liero by its own description. Removed the mirror (`public/play/g/webliero/`), its
  covers, and the same-origin API and peer-relay proxy in `server/index.mjs` (`/play/g/webliero/api|p2p`).

Descriptions were checked against the builds. The 1.6.4 modpacks' mod lists come from each archive's
`javascript_web/classes.js.map` (archive.org item `eagler-modpack-1.6.4-first-snapshot`): "Vanilla" carries
NEI, Inventory Tweaks and Damage Indicators; Magic has no Ars Magica. Half-Life, Opposing Force and Blue Shift
are labelled Xash3D, Deltarune its Butterscotch runner, Rocket League an unofficial port (it ships the game's
own TAGame packages and maps).

## Veil WaX (Beta) (2026-12-09)

A Luau editor panel over a running Veilblox game: Veilblox Settings › "Enable Veil WaX (Beta)" (`webblox:settings`.wax,
in `scripts/roblox/veil.patch`), then Ctrl+Shift+X (changeable) or the WaX button by Leave. It is an editor only:
it never touches the player frame or the engine, and Run just says scripts don't run in games.

- Panel: `src/components/games/Wax.svelte`, parts in `src/components/games/wax/` (Editor, Library, Chat, Settings,
  InlineAsk, Menu, Code). Docked left/right (drag the inner edge) or floating (drag the title bar and edges);
  widens by the chat's width when the chat opens. Menus and notices draw inside the panel so they show over a
  full-screen game (`src/lib/wax/ui.svelte.js`).
- State: `src/lib/wax/store.svelte.js`. Library (scripts, folders, tabs) is `syncedDoc('wax')`; panel prefs are
  `shroud:wax` in localStorage.
- Checker: Luau's own Analysis built to wasm (`scripts/wax/luau.cpp`, `scripts/wax/build-luau.mjs`, pinned commit,
  `npm run vendor:wax`, needs emsdk at ~/.emsdk or EMSDK) into `public/wax/` (ignored). Old solver, as luau-lsp
  runs Roblox's definitions (the new one reports "too complex"); `LuauTarjanChildLimit` raised to 15000 like
  luau-lsp. GetService/FindService, FindFirstChildWhichIsA/OfClass and Instance.new get their class from the
  string argument through our own magic functions; a 351-way overload or 377-way intersection in the
  definitions is too complex for the checker. Hover uses the autocomplete (strict) module.
- Definitions and docs come from luau-lsp (`globalTypes.None.d.luau`, `api-docs/*.json`); the definitions ship as
  `roblox.json` because StaticDelivr only serves known text types. wasm (ours and StyLua's) goes through the
  root service worker's raw fallback like every other `.wasm`.
- Worker: `src/lib/wax/luau.worker.js` (analyser + StyLua), client `analyzer.js`. CodeMirror pieces in
  `src/lib/wax/cm.js`: lint with "Fix with AI", typed completions with docs, hover, inline diff proposals
  (Tab/Esc), inline suggestions (off by default; each pause is a model call).
- Assistant: `src/lib/wax/ai.js` over `aiquick.complete` (Veil's model and keys). Ctrl+K edits in place; chat code
  blocks Apply (as a reviewed diff), Insert or New script; "Write with AI" makes a named script.
- Shared CodeMirror look moved to `src/lib/cmtheme.js`.

## Bug pass after v0.58 (2026-12-09)

Reports from Veil's chat: Murder Mystery 2 stuck at "Waiting for an available server" (only NDS seemed to load),
Minecraft "blocked" at school, music stopping, Rocket League, CS 1.6 servers.

- **Roblox: full specific servers.** Joining a friend (Friends/Home/profile Join, which follows them) or a row in
  "Friends' servers" sends `/v1/join-game-instance` for that exact server. A full one answers status 22 (5 when it
  has closed), and the engine polls every 2 s indefinitely, showing "Waiting for an available server". MM2 servers
  hold 12 and are nearly always full; NDS servers rarely are. `robloxnet.js` now waits 15 s in line
  (`FULL_SERVER_WAIT_MS`), or not at all for a closed server, then joins any server of the game. Statuses about
  the server (0, 1, 5, 6, 10, 22) no longer make it drop the web identity for Roblox/Darwin for the session.
  Verified with a full MM2 server, a closed one and a plain Play. The Pi and this host share one public IP, and
  plain `/v1/join-game` gave MM2/Adopt Me/Brookhaven/Doors a server at once, as web and as Darwin.
- **Minecraft blocked at school.** Each part was plain Eaglercraft HTML, served by GitHub as `text/plain` with
  "eagler" in its first bytes, and the loader's title named the game. Parts are now raw-deflated (`z-NNN`, format
  `z1` in meta.json; 23–60% smaller, no readable text), the loader names no game, checks each part's size and
  reports a filter's block page in place of a part. Needs `DecompressionStream('deflate-raw')` (Chrome 103+).
- **Music.** A failed YouTube piece mid-song ended the response short of its Content-Length, so playback stalled
  or the song was skipped. `pieces()` resumes from the byte reached (4 tries, fresh URL after the first); after
  headers the connection is destroyed instead of ended. The player resumes a song at its position on a network
  error (3 times) before skipping. Verified byte-identical with 30% of transfers cut.
- **Rocket League:** its matchmaker answers `{"error":"not allowed"}` to every origin but its own; card text
  says online matchmaking isn't available. **CS 1.6:** the default WebXash servers are dead; a server address is
  needed. **Baldi** logs jsDelivr 404s but loads.

## Pi server: app + engine + Wax endpoints (2026-12-10)
- The Funnel host `https://homelab.tail40e4e3.ts.net:8443` (→ `127.0.0.1:8790`) now serves the built app
  itself (`STATIC=1`, `DIST=/opt/shroud/dist`) and the a18 engine at `/engine/a18wax/` (248 MB, `.bak` files
  excluded). `engine.json` `cdnBase` is the absolute Funnel URL, so the same build also works from
  StaticDelivr once CORS is present.
- Static `sendFile` sends `access-control-allow-origin: *` and `cross-origin-resource-policy: cross-origin`
  so the CDN-hosted page can fetch the wasm/rbxm cross-origin.
- The deployed server is the working-tree `server/` (index.mjs + youtube.mjs), which imports `scripts/wax/*`;
  those plus `vendor/luau-decompiler` are shipped by `tools/deploy-pi.sh`. That script keeps `dist/` and
  `vendor/luau-decompiler/bin/` (the arm64 binary built on the Pi) across `--delete`, and writes the
  `STATIC=1`/`DIST` drop-in. The unit's `MemoryMax` is 1G (a 16 MB bytecode plus its
  `/tmp` output can exceed the old 512M cap).
- The Rust decompiler is built on the Pi (`cargo build --release`, aarch64) and installed at
  `vendor/luau-decompiler/bin/luau-decompiler-linux-arm64` (3,150,792 bytes, md5 f5112000…). `decompile.mjs`
  picks `linux-arm64` from `process.arch`.
- `service.mjs` now anchors `ROOT` to the module dir (not `process.cwd()`), because the unit runs in
  `/var/lib/shroud`; `docs.json` comes from `dist/wax/docs.json`. `typecheck` degrades cleanly (no
  `luau-analyze` on the Pi); `/wax/run` returns a clear 503 (no private `~/wax` toolchain, and `ProtectHome`).
- `ORIGINS` now lists the CDN plus the Funnel host with and without `:8443`; the Wisp upgrade rejects other
  WebSocket origins.
- Verified publicly: `/`, `/games/roblox/`, `/games/roblox/player/`, `engine.json`, flags (1,473,871 B),
  `docs.json`, wasm HEAD (103,930,397 B + CORS), rbxm (18,912,271 B), `POST /wax/decompile` returns source,
  `POST /wax/properties` returns names, `POST /wax/typecheck` reports `unavailable`.
- The shroud unit now sets `MemoryMax=1G` (a 16 MB bytecode plus its private `/tmp` output can exceed the old 512M cap).

## Proxy fixes: PolyTrack on kodub.com (2026-12-10)

PolyTrack (`kodub.com/apps/polytrack`, game frame `app-polytrack.kodub.com`) failed in both engines, for three
separate reasons. Verified after the fixes by driving the car in each engine (72–73 km/h, timer running).

- **Scramjet rewriter drops the space after a keyword.** Minified `return(0,r.gn)(this,h,"f").postMessage(m)` was
  rewritten to `return$scramjet$wrappostmessage(...)`: one undefined identifier, and the `return` lost. Scramjet
  2.1.0 is the newest release, so `scripts/vendor.mjs` patches its copy (`PATCHES.scramjet`): the rewritten JS
  (string or bytes) gets the space back between a keyword and any `$scramjet$`/`$scramjet__` helper. The patch
  must match exactly once, so a Scramjet update that changes the code fails the build.
- **UV inside a proxied worker.** `uv-config.js` took the app folder from `self.location`, which in a proxied
  worker is `<app>/~/p/<encoded>`, so the prefix became `~/p/~/p/` and every URL decoded to nothing (PolyTrack's
  physics worker: "Failed to construct 'URL'"). It now cuts the worker's folder back to the app's. Affects any
  site that uses a web worker under UV.
- **Requests that skip the proxy.** CSS that a script adds to a `<style>` as a text node (webpack style-loader) is
  not rewritten by Scramjet, so PolyTrack's `@font-face` went straight to kodub (CORS error here; a school filter
  would block it). The root service worker (`scripts/templates/sw.js`) remembers which clients are proxied pages
  from their requests through an engine, and sends a later direct cross-origin request from one of them (not a
  navigation) through that page's engine.

## Removed: CS 1.6: Global Strike (2026-12-10)

The WebXash client loaded the game's files from its server, and every default server
(`schoolrocks.lwledu.hk/cs16/*`) no longer resolves, so it could not start without a server address. Removed from
`src/lib/gamebox.js`, the Games Shard's new list and the mirror (`public/play/g/gstrike/`).

## Server gaps closed (2026-12-10, later)
- **typecheck**: built `luau-analyze` for aarch64 on the Pi (`cmake -G Ninja`, 198 targets) and installed it at
  `/opt/shroud/vendor/luau/luau-analyze`; `service.mjs` now defaults it to `--mode=strict` and accepts
  `{strict:false}`. The same binary is built in the dev tree so local `waxService('/wax/typecheck')` works.
  Verified: `local x: number = "s"` → `TypeError: Expected this to be 'number', but got 'string'`.
- **/wax/run**: built `luau-compile` (arm64) and installed the runner under `/opt/shroud/wax`
  (`toolchain/luau-src/build/luau-compile`, `tools/{bcencode.py,rbxmpatch.py,explorer_bootstrap.lua}`).
  The unit sets `WAX_ROOT=/opt/shroud/wax`, `WAX_CACHE=/var/lib/shroud/wax-cache`, and
  `ReadWritePaths=/opt/shroud/dist/engine/a18wax`. `run-job.mjs` now finds `dist/engine/a18wax`, swaps the rbxm
  atomically (temp + rename, then chmod 0644 so UMask=0077 does not leave it 0600), and regenerates the three
  files that describe it: `WebClient.fsindex.txt` length, `InExperience_checksum` (blake2b-512), and
  `InExperiencePatchConfig.json` `LocalAssetHash` (md5). Verified by posting a job, checking md5/blake2b/fsindex
  all matched the patched rbxm, then restoring the pristine files (md5 d65cb960…, size 18,912,271).
  The client `runSource` path now drops the SW's cached `InExperience.rbxm` / fsindex / checksum / patch config
  before reloading, so the reload actually loads the patched module (the ~100 MB wasm stays cached).
- `tools/deploy-pi.sh` preserves `/vendor/luau`, `/vendor/luau-decompiler/bin`, and `/wax` across `--delete`
  (host-built binaries/toolchain), in addition to `dist/`.
- **Boot test against the Pi** (isolated Chrome on :9333, public Funnel URL): the app, service worker, engine
  config, `WasmPlayer.js`, `WebClient.js`, `WebClient.wasm`, fsindex, `InExperience.rbxm`, configs, fonts and
  shaders all loaded from the Pi; `window.Module` was live and the engine main loop was ticking. The join itself
  stopped at Roblox `Error Code: 524` because `/home/davidc/wax/.rbxsession` is now stale (Roblox rotates
  `.ROBLOSECURITY` on use); there is no fresh session in the test browser. This is a credential issue, not a
  serving one.

## Fresh Roblox session from Firefox + full join (2026-12-10)
- The test session lives in `/home/davidc/wax/.rbxsession`. Refresh it from Firefox's cookie DB:
  `~/.config/mozilla/firefox/fjfy4iwd.default-release/cookies.sqlite`, table `moz_cookies`,
  `host='.roblox.com' AND name='.ROBLOSECURITY'` (copy `cookies.sqlite` + `-wal` + `-shm` to a temp dir
  first; Firefox keeps the DB open). `https://users.roblox.com/v1/users/authenticated` confirmed
  `neutro74roblox` (id 1576611594).
- Roblox rotates `.ROBLOSECURITY` on use (the response carries a new `Set-Cookie`), so extract it
  immediately before a test and do not "validate" it with a separate request. After a run, take the
  rotated value back from the test browser's `webblox` IndexedDB (`kv` / `cookies`) instead of Firefox.
- Harness gotcha: the cookie jar is origin-scoped. Injecting it on `about:blank` writes an opaque-origin
  DB and the engine sees no session (join → `Error Code: 524`). Navigate to a same-origin page first
  (`.../games/roblox/player/__clear__`), write the `webblox` IndexedDB, then navigate to the player.
- **Full join verified against the Pi** (isolated Chrome, public Funnel URL): `WAXBOOT true`,
  `WAXINIT keys=244`, `WAXRUN true BOOTOK`, and RemoteSpy logged live
  `WAXREMOTE in RobloxReplicatedStorage... OnClientEvent` events. The app, WASM, rbxm and native job
  loader all came from the Pi.

## Curtain decoy gate + relay filtering (2026-12-10)
- Renamed port of Interstellar's Masqr, adapted to Veil's raw `node:http` server: `server/curtain.mjs`,
  decoy pages under `deploy/curtain/{blocked,maintenance}`, config `curtain.json` (gitignored) or
  `CURTAIN_CONFIG`. Off unless `enabled:true`/`CURTAIN=1`. Auth is an HMAC-SHA256 cookie
  (`expires.nonce.sig`, HttpOnly, SameSite=Lax, Secure behind the Funnel); the phrase is compared as
  SHA-256 with `timingSafeEqual` and the client script only receives its length.
- Endpoints while locked: `GET /__curtain.js`, `POST /__curtain/unlock`, `POST /__curtain/search`,
  `GET /__curtain/asset/<decoy>/...`. `/health` and `/wisp/*` stay reachable (the relay has its own key
  auth and is shared with the CDN build). Per-host `hosts[host] = {decoy, trigger, searchTrigger}`.
- Production test on the Pi (enable → restart): `/` served the decoy, `/__curtain.js` exposed only
  `n = 11`, wrong phrase 401, right phrase 200 + `Set-Cookie`, then `/` served the app; removing
  `curtain.json` and restarting restored the app. Config left **absent/disabled**.
- Relay filtering: `server/filtering.mjs` (adapted from Interstellar `src/filtering/*`) sets
  `wisp.options.dns_method` to an AdGuard-DNS-filter + optional Cloudflare Families policy and
  `allow_direct_ip=false`. Off unless `FILTER=1`; knobs `FILTER_ADS`, `FILTER_TRACKERS`,
  `FILTER_FAMILIES` (default on), `FILTER_FAIL_CLOSED` (default off), `FILTER_LIST`. The list loads in
  the background; blocked lookups close the stream (0.5.4 reports `NetworkError` rather than
  `HostBlocked` because `lookup_ip` is caught before `ServerStream.setup`). 15/15 unit checks pass.
- Attribution: `NOTICE` credits Interstellar (AGPL-3.0-or-later) for `server/curtain.mjs` and
  `server/filtering.mjs`; Veil remains AGPL-3.0-only. `tools/deploy-pi.sh` now stages `NOTICE` and
  preserves `/curtain.json` across `--delete`.
- Repeatable checks: `npm run check:curtain` (12 checks) and `npm run check:filtering` (15 checks); sources in
  `tests/curtain.mjs` and `tests/filtering.mjs`. Both pass.

## Enabled on the Pi (2026-12-10)
- Curtain is **on**: `/opt/shroud/curtain.json` (root:shroud, 0640), 30-day sessions, `blocked` decoy.
  `/health`, `/wisp/*`, `/engine/*` and `/wax/*` stay reachable (the CDN build and the shared engine use them);
  only the Pi-hosted app shell is gated. The trigger phrase lives only in that file, not in this repo.
- Relay filtering is **on** via `/etc/systemd/system/shroud.service.d/filter.conf`
  (`FILTER=1 FILTER_FAMILIES=1 FILTER_ADS=1 FILTER_TRACKERS=1`). At startup the AdGuard DNS list loaded
  74,531 ad and 127,638 tracker domains. Tune in that drop-in (`FILTER_FAMILIES=0`, etc.) and restart.
- Multi-Wisp fallback: `wispFallback` in settings, a Settings › Engine field plus per-relay health list;
  `prepare()` probes candidates in order and pins the first that answers. Current app build uploaded.

## Release v0.71: Veil Menu universal feature pass (2026-12-11)
- Added two sections: **Combat** (Aimbot, Triggerbot, Kill Aura, Hitbox Expander, Reach, Anti-Aim) and
  **Utility** (Animation, Voice Chat, Remote Spy, Macros, Tools, Chat Logs, Sounds, FPS Cap). Sidebar
  icons: crosshairs for Combat, three-sliders-horizontal for Utility.
- Infinity Yield 6.5-derived modules, adapted under MIT with `THIRD_PARTY.luau` attribution, fill out
  the rest: **Movement** Swim, Edge Jump and Follow (walk to, orbit, head sit, stare); **Player**
  Character (hip height, slope angle, no sit, frozen animations, reset/refresh), Anti-Kick and Join
  Logs; **Render** Part ESP and Hover Names; **World** Click Delete and Invisible Parts; **Utility**
  Tools, Chat Logs and Sounds.
- **Fling** is one Player module. Its variations are toggles in its own settings (Velocity, Touch,
  Orbit, CFrame, Spin, Hip height, Weld), with Power/For sliders; the player list has a per-player
  Fling button and an action flings everyone. `firetouchinterest` is tried with 3 args and then 2.
- **Aimbot** is camera-based (BindToRenderStep after the Camera module); settings cover bone
  (Head/Torso/Closest), FOV, range, line of sight, team check, target lock, smoothing, prediction,
  FOV circle and Hold/Toggle key. Triggerbot is separate and fires from the screen centre or mouse.
- **Animation** has 54 verified R15 KeyframeSequence presets (Roblox defaults plus catalog emotes; every
  ID was fetched from `assetdelivery.roblox.com` and checked for `KeyframeSequence`), an idempotent
  `rbxassetid://` normalizer, a custom-ID text field, speed, loop and priority. R6 characters ignore R15
  clips.
- **Voice Chat** changes only what a client can: `AudioDeviceInput.Volume`/`Muted`, and
  `AudioEmitter:SetDistanceAttenuation` for emitters in the `VoiceChat` group (Game/Long/Global). The
  "Turn on" action tries `VoiceChatService.EnableDefaultVoice`; the experience still owns that switch.
  "Check" uses `IsVoiceEnabledForUserIdAsync`.
- **Macros** record keyboard/mouse into three persisted slots (`m.data.slots`, saved by `Config`),
  replay through `keypress`/`keyrelease`/`mouse1press`/`mousemoverel`/`mousescroll`, with record/play
  keybinds and speed. Recording/clearing fires `Registry.Changed` so the config saves.
- **Remote Spy** starts/stops/clears/dumps `remotespy`; auto-starts only if its own setting asked, and
  stops on disable only if it was the one that started it.
- **FPS Cap** uses `setfpscap` and restores `getfpscap` on disable.
- **Avatar** sets the four Humanoid body scales, re-applies if the game resets height, and restores the
  captured originals on disable. **Freeze** holds a player's CFrame locally (optional Anchored) with
  pcall-guarded writes.
- UI: new `header` setting kind (section headings in a card) and `text` setting kind (TextBox, applies
  on Enter/blur). `Config` already persists both through the normal values table.
- `scripts/wax/veilmenu-singlefile.mjs` bundles the same 85 modules into one pastable `dist/VeilMenu.luau`.
- `tools/veil-test/launch.mjs` starts the local Veil server and Chromium (RTX 3050 flags, `--app`), creates
  or reuses a `waxtest` session, and injects the Vanilla `A5_O1` cookie for local Veilblox tests.
- Verification: every `src/lib/wax/veilmenu/**/*.luau` parses with `luau-compile --null`;
  `node scripts/wax/veilmenu.mjs` packs 85 files; `npx vite build` succeeds. Runtime behaviour was not
  launched here (no Roblox/client session in this pass).
