# Veil's webblox player overlay

These files are the integration layer over the pinned webblox build, copied into
`public/games/roblox/player/` by `postBuild()` in `scripts/vendor-roblox.mjs` on every run
(including the "up to date" path). They are tracked because `public/games/` is ignored build output.

- `index.html` — the page shell plus the WaX bridge: host -> Lua records go through the shared
  linear-memory ring at `0x60810000` (native `wax_take` in pack slot 163567), so the CoreGui
  TextBox and its keyboard focus are not used.
- `sw.js` — engine-file caching/version handling (paired with `engine.json`).
- `boot.js` — renderer/performance selection: hardware WebGPU is preferred and the auto
  performance tier reaches `high` (Chrome caps `deviceMemory` at 8, so the old check kept
  machines on the 1080p render scale).
- `engine.json`, `engine/<version>/flags/` — metadata for the engine served from the relay host.

When the upstream webblox pin is bumped, review the upstream `src/player/index.html` and
`scripts/build.mjs` output, then refresh these files; otherwise the overlay will mask upstream
page changes.
