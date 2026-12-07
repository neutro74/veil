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
| CS 1.6: Global Strike | `wasm.rip/files/gstrike` | WebXash client; the shard's default servers are dead, so use **Add custom server** with a WebXash server. |

Not added: Cuphead (3.5 GB, current disk 7.8 GB free), Inscryption (1.4 GB; the filtered clone failed),
Celeste (source-only, needs an emsdk build), Stardew Valley (build repo gone). No HL2DM/CS:S/TF2 lifts.

The six extra retro emulated titles from the earlier batch were reverted; the nine curated emulated
classics remain.
