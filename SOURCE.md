# Source games (HL2DM, CS:S, TF2) — findings and plan

This is the separate track for the Steam/Source games. It is not part of the browser-native game
library, and it does not install anything on the relay host by itself.

## What the existing browser Source client can do

`hl2`, `ep1`, `ep2` and `lostcoast` run through `gb-build`'s `runtime/engine-host.js`. That runtime:

- downloads the engine binaries and the game files from a pack manifest;
- sets `manifest.mod` as the game directory (`hl2` for all four current packs);
- runs the engine with `+map <map>` and an optional `+exec gamebox` cfg;
- includes `libserver.so` in the engine set, so the Source server library is present.

It does **not** contain a network transport. There is no WebSocket, WebRTC or UDP bridge in
`engine-host.js`, and the current packs only carry single-player `hl2/` content. There is no
`hl2mp` pack in `gb-build`'s `packs/index.json`.

I also pulled `libengine.so` and `libserver.so` out of the `hl2` pack and checked them. They contain
Source's netcode symbols and strings (`BBlockingUDPSocket`, `NET_CreateNetChannel`,
`IConnectionlessPacketHandler`, `+connect`, `connect %d.%d.%d.%d`), but no `WebSocket`, `ws://`,
`wss://` or `emscripten_websocket` strings. The netcode is compiled against the ordinary socket layer;
there is no browser transport compiled in. `libserver.so` being present is for local single-player /
listen-server logic, not a WebSocket listener.

So: the browser client can load Source and the single-player campaign. It cannot, as shipped,
connect to a dedicated server, and it has no HL2DM content.

## What HL2DM needs

1. **Content.** An `hl2mp` pack in the gb-build format: `hl2mp/` maps, materials, models, sounds,
   scripts and resource files, plus the shared `platform/` tree and the same engine binaries. The
   pack builder (`tools/pack.mjs`) lives in the gb-build repository, not here.
2. **A transport.** The Source client's netcode is UDP. A browser cannot open UDP, so the client
   needs a WebSocket↔UDP bridge (or an Emscripten socket shim that speaks it) and a hook in the
   engine's network layer. HL2DM's engine is the same Source 2013 code as `hl2`; the wasm build
   would need that transport compiled in. This is the hard part, not the server install.
3. **A server.** `srcds_run -game hl2mp +map dm_lockdown +maxplayers 16`. That can run on the relay
   host, or on any box with the bandwidth; the browser client still needs the transport from (2).
4. **Host-in-browser.** Running the full Source server in a Web Worker is not realistic: it is a
   large native process with its own filesystem and timing model. The host's tab can be authoritative
   for Garry's Web because that engine is built for it; Source would need a separate server build.

## SteamCMD

`tools/steamcmd.sh` installs SteamCMD and one app. It is safe to read and does nothing until run.

```sh
tools/steamcmd.sh 232370                 # HL2DM dedicated server, default ~/steam/232370
tools/steamcmd.sh 232370 /srv/hl2dm      # explicit install dir
```

Known app ids:

| App | ID |
| --- | --- |
| Half-Life 2: Deathmatch (dedicated server) | 232370 |
| Half-Life 2: Deathmatch (client) | 320 |
| Counter-Strike: Source (dedicated server) | 232330 |
| Team Fortress 2 (dedicated server) | 232250 |
| Garry's Mod (dedicated server) | 4020 |

The HL2DM dedicated server is roughly 4.5 GB. Check `df -h` before installing; the browser library
already uses a few hundred MB and the modpack cache is transient.

Do not install or expose a server on the Pi without deciding on the transport first. A server that
no browser client can reach is not useful, and opening `srcds` ports to the internet has its own
security and abuse considerations.

## Correction: GMod and HL2DM use Garry's Web, not the gb-build client

The gb-build Source client above is single-player. GMod's working multiplayer is a different project:
Garry's Web statically recompiles the retail 32-bit Windows DLLs to WebAssembly, runs them in a JS host
with a D3D9→WebGL renderer, a virtual filesystem and Steam/Winsock shims, and connects players
peer-to-peer over WebRTC. The host's tab runs the game/server logic; the hub and Veil's relay only carry
signaling and messages. That is the model you described.

The local `~/garrys-wasm` tree already has an **Extended** edition. `tools/build-extended.mjs` copies
the CS:S/HL2/HL2:DM/DoD dedicated-server content from SteamCMD (`t232330`, `t232370`, `t232290`) and
`web/launcher.js` lists **HL2: Deathmatch** among the mounted games. `packs/extended/root` is the
15 GB content tree; `web/server.mjs` serves it under `game/ext/`.

What is missing to show it in Veil:

1. **Publish the extended Garry's Web build.** The public `v59` CDN is base-only; `game-ext-index.json`
   returns 404 there. Package/push the extended tree as a new `garrys-web` tag, then build Veil with
   `VITE_GARRYS_WEB_EXT=https://cdn.staticdelivr.com/gh/neutro74/garrys-web/<tag>/`. The card appears
   only when that variable is set (`gamebox.js`), and the player passes `edition=extended`.
2. **HL2DM content vs the HL2DM game mode.** The extended pack mounts HL2DM maps/models/weapons in
   Garry's Mod. It does not run the HL2DM `client.dll`/`server.dll`, so it is not the standalone HL2DM
   gamemode. True HL2DM needs those Windows client DLLs lifted with `tools/lift` and loaded by the same
   engine, plus the content. SteamCMD app 320 (Windows platform) is the client source; app 232370 is
   only the dedicated-server content.

The same lift/hub/WebRTC pipeline can carry CS:S, TF2 and other Source 2013 games once their DLLs and
content are lifted. CS:GO is Source 2 and is not part of this lifter's scope.
